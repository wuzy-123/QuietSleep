// QuietSleep — 完整性自检
//
// 【红线声明 · 不可违反】
// 1. 不得实现自设许可证密钥校验机制。
// 2. 不得采集设备指纹。
// 3. 不得自写越狱检测。本文件刻意不做任何越狱/注入检测，只做"包体自身是否被篡改"的静态检查。
// 4. 不得隐藏功能。
// 5. 不得偷跑联网。本文件不发起任何网络请求，只读取本地包体与 Keychain。
//
// 【降级原则 · 关键】
// 任何异常都不得导致崩溃或闪退。检测到异常时返回降级结论（可用但受限），
// 由上层决定如何处理（例如暂停购买入口、保留已购权益），绝不在此直接终止进程。
//
// 【检查项】
// 1. Bundle Identifier 是否与预期一致（防止包体被改名重打包）。
// 2. 代码签名痕迹是否存在（_CodeSignature 目录 / embedded.mobileprovision）。
// 3. 关键资源（音频素材、String Catalog）的 SHA-256 是否与基线一致。
//
// 基线来源有两条：
// - 若包体内存在 IntegrityManifest.json，则以它为权威基线（构建期生成并随包发布）；
// - 否则使用"首次运行时信任"（TOFU）基线，存放在 Keychain 中。
// TOFU 无法覆盖"首次运行前即被篡改"的情形，这是无签名清单条件下的固有限制，
// 因此上线前建议随包发布 IntegrityManifest.json。

import Foundation

// MARK: - 结果模型

/// 自检结论。
public enum IntegrityStatus: Equatable, Sendable {
    /// 一切正常。
    case ok
    /// 发现异常，但不影响核心使用（例如关键资源缺失但权益链路完好）。
    case degraded(reason: IntegrityReason)
    /// 发现严重异常，进入只读模式（可继续使用既有数据，但禁止产生新的状态变更）。
    case readOnly(reason: IntegrityReason)

    /// 是否禁止写操作。
    public var isReadOnly: Bool {
        if case .readOnly = self { return true }
        return false
    }

    /// 是否为可用状态（任何非崩溃结论都算可用）。
    public var isUsable: Bool { true }
}

/// 自检异常原因。
public enum IntegrityReason: String, Equatable, Sendable {
    /// Bundle ID 与预期不符。
    case bundleIdentifierMismatch
    /// 代码签名痕迹缺失。
    case codeSignatureMissing
    /// 关键资源缺失。
    case resourceMissing
    /// 关键资源哈希与基线不符。
    case resourceHashMismatch
    /// 基线本身不可读（无法判定，但不应崩溃）。
    case baselineUnavailable
}

/// 自检报告。
public struct IntegrityReport: Equatable, Sendable {
    /// 结论。
    public let status: IntegrityStatus
    /// 检查时刻。
    public let checkedAt: Date
    /// 受检资源清单（相对路径 → 实际哈希）。
    public let checkedResources: [String: String]

    /// 初始化。
    public init(status: IntegrityStatus, checkedAt: Date, checkedResources: [String: String]) {
        self.status = status
        self.checkedAt = checkedAt
        self.checkedResources = checkedResources
    }
}

// MARK: - 关键资源清单

/// 需要参与完整性校验的资源。
///
/// 说明：这里只登记"内容一旦被改动就会破坏功能"的资源。
/// 音频素材路径需与 Xcode 工程中实际加入的 Audio 目录保持一致；
/// 若工程尚未落地这些资源，检查会得到 `.resourceMissing` 的降级结论，而不是崩溃。
public enum CriticalResources {
    /// String Catalog 与本地化资源的后缀候选。
    public static let stringCatalogExtensions = ["xcstrings", "strings", "stringsdict"]

    /// 音频素材后缀候选。
    public static let audioExtensions = ["caf", "wav", "m4a", "mp3", "aiff", "aif"]

    /// 相对路径前缀候选（与工程目录对应）。
    public static let audioDirectoryCandidates = ["Resources/Audio", "Audio", "Resources/Sounds"]

    /// 本地化目录候选。
    public static let localizationDirectoryCandidates = ["Localizable", "Resources/Localizable", "Resources/en.lproj"]

    /// 构建期生成的清单文件名。
    public static let manifestFileName = "IntegrityManifest.json"

    /// 清单中的键名约定。
    public static let manifestResourcesKey = "resources"
    /// 清单中的哈希算法标识。
    public static let manifestAlgorithmKey = "algorithm"
    /// 当前支持的算法标识。
    public static let manifestAlgorithmSHA256 = "sha256"
}

// MARK: - 自检器

/// 完整性自检器。
///
/// 使用方式：在 App 启动早期与进入购买流程前调用 `check()`，
/// 根据 `status` 决定是否进入只读模式或暂停购买。
public final class IntegrityChecker {
    /// 共享实例。
    public static let shared = IntegrityChecker()

    /// 预期 Bundle Identifier。
    ///
    /// 默认值与 `ObfuscatedKeys.expectedBundleIdentifier` 对应。
    /// 若工程实际使用的 Bundle ID 不同，可通过 Info.plist 的
    /// `ExpectedBundleIdentifier` 键覆盖，无需改动代码。
    public static let defaultExpectedBundleIdentifier = "com.quiet.sleep.quiet"

    /// Info.plist 覆盖键名。
    public static let expectedBundleIdentifierInfoKey = "ExpectedBundleIdentifier"

    private let keychain: KeychainStore
    private let fileManager: FileManager
    private let bundle: Bundle

    /// 初始化。
    public init(keychain: KeychainStore = .shared,
                fileManager: FileManager = .default,
                bundle: Bundle = .main) {
        self.keychain = keychain
        self.fileManager = fileManager
        self.bundle = bundle
    }

    /// 执行自检。任何内部错误都会被吞掉并转成降级结论。
    public func check() -> IntegrityReport {
        let now = Date()
        var actualHashes: [String: String] = [:]

        // 1. Bundle ID 检查。
        let bundleCheck = checkBundleIdentifier()
        if let failure = bundleCheck {
            return IntegrityReport(status: failure, checkedAt: now, checkedResources: actualHashes)
        }

        // 2. 代码签名痕迹检查。
        let signatureCheck = checkCodeSignaturePresence()
        if let failure = signatureCheck {
            return IntegrityReport(status: failure, checkedAt: now, checkedResources: actualHashes)
        }

        // 3. 关键资源哈希检查。
        let resourceCheck = checkCriticalResources()
        actualHashes = resourceCheck.actualHashes
        if let failure = resourceCheck.failure {
            return IntegrityReport(status: failure, checkedAt: now, checkedResources: actualHashes)
        }

        return IntegrityReport(status: .ok, checkedAt: now, checkedResources: actualHashes)
    }

    // MARK: Bundle ID

    private func checkBundleIdentifier() -> IntegrityStatus? {
        let expected = expectedBundleIdentifier
        guard let expected, !expected.isEmpty else {
            // 未配置预期值时跳过该项，不做无意义的降级。
            return nil
        }
        let actual = bundle.bundleIdentifier
        guard let actual else {
            return .readOnly(reason: .bundleIdentifierMismatch)
        }
        return actual == expected ? nil : .readOnly(reason: .bundleIdentifierMismatch)
    }

    /// 读取预期 Bundle Identifier。优先取 Info.plist 覆盖值。
    public var expectedBundleIdentifier: String? {
        if let override = bundle.object(forInfoDictionaryKey: IntegrityChecker.expectedBundleIdentifierInfoKey) as? String,
           !override.isEmpty {
            return override
        }
        guard let decoded = Obfuscated.decode(ObfuscatedKeys.expectedBundleIdentifier) else {
            return IntegrityChecker.defaultExpectedBundleIdentifier
        }
        return decoded
    }

    // MARK: 代码签名痕迹

    private func checkCodeSignaturePresence() -> IntegrityStatus? {
        let bundleURL = bundle.bundleURL
        let codeSignatureURL = bundleURL
            .appendingPathComponent("_CodeSignature", isDirectory: true)
            .appendingPathComponent("CodeResources", isDirectory: false)
        let provisioningURL = bundleURL
            .appendingPathComponent("embedded.mobileprovision", isDirectory: false)

        let hasCodeResources = fileManager.fileExists(atPath: codeSignatureURL.path)
        let hasProvisioning = fileManager.fileExists(atPath: provisioningURL.path)

        // 正式包（App Store）只有 CodeResources，调试包可能只有 mobileprovision，两者皆无则异常。
        if hasCodeResources || hasProvisioning {
            return nil
        }
        return .degraded(reason: .codeSignatureMissing)
    }

    // MARK: 关键资源哈希

    private struct ResourceCheckResult {
        var actualHashes: [String: String]
        var failure: IntegrityStatus?
    }

    private func checkCriticalResources() -> ResourceCheckResult {
        var actualHashes: [String: String] = [:]

        // 收集需要检查的相对路径。
        let candidates = collectCriticalResourcePaths()
        guard !candidates.isEmpty else {
            // 关键资源尚未随包落地：给出降级而非失败，同时不阻断使用。
            return ResourceCheckResult(actualHashes: actualHashes, failure: .degraded(reason: .resourceMissing))
        }

        var missing: [String] = []
        for relativePath in candidates {
            guard let data = readBundleData(relativePath: relativePath) else {
                missing.append(relativePath)
                continue
            }
            actualHashes[relativePath] = Digest.sha256Hex(data)
        }

        if !missing.isEmpty {
            return ResourceCheckResult(actualHashes: actualHashes, failure: .degraded(reason: .resourceMissing))
        }

        // 取基线并比对。
        guard let baseline = loadBaseline(expectedHashes: actualHashes) else {
            return ResourceCheckResult(actualHashes: actualHashes, failure: .degraded(reason: .baselineUnavailable))
        }

        for (path, hash) in actualHashes {
            if let expected = baseline[path], expected != hash {
                return ResourceCheckResult(actualHashes: actualHashes, failure: .readOnly(reason: .resourceHashMismatch))
            }
        }
        return ResourceCheckResult(actualHashes: actualHashes, failure: nil)
    }

    /// 收集包内关键资源的相对路径。
    private func collectCriticalResourcePaths() -> [String] {
        var results: [String] = []

        // 音频素材。
        for directory in CriticalResources.audioDirectoryCandidates {
            guard let contents = try? fileManager.contentsOfDirectory(
                at: bundle.bundleURL.appendingPathComponent(directory),
                includingPropertiesForKeys: nil
            ) else { continue }
            for url in contents where CriticalResources.audioExtensions.contains(url.pathExtension.lowercased()) {
                results.append(relativePath(for: url))
            }
        }

        // 本地化资源 / String Catalog。
        for directory in CriticalResources.localizationDirectoryCandidates {
            guard let contents = try? fileManager.contentsOfDirectory(
                at: bundle.bundleURL.appendingPathComponent(directory),
                includingPropertiesForKeys: nil
            ) else { continue }
            for url in contents where CriticalResources.stringCatalogExtensions.contains(url.pathExtension.lowercased()) {
                results.append(relativePath(for: url))
            }
        }

        // 去掉重复并保持稳定顺序。
        var seen = Set<String>()
        return results.filter { seen.insert($0).inserted }.sorted()
    }

    private func relativePath(for url: URL) -> String {
        let basePath = bundle.bundleURL.path
        let fullPath = url.path
        guard fullPath.hasPrefix(basePath) else { return url.lastPathComponent }
        var relative = String(fullPath.dropFirst(basePath.count))
        if relative.hasPrefix("/") { relative.removeFirst() }
        return relative
    }

    private func readBundleData(relativePath: String) -> Data? {
        let url = bundle.bundleURL.appendingPathComponent(relativePath)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try? Data(contentsOf: url)
    }

    // MARK: 基线

    /// 载入哈希基线。
    ///
    /// 优先使用包体内的 IntegrityManifest.json；不存在时使用 Keychain 中的 TOFU 基线，
    /// 若 TOFU 基线也没有，则以当前实际哈希建立基线并返回 nil（表示"暂无法比对"）。
    private func loadBaseline(expectedHashes: [String: String]) -> [String: String]? {
        if let manifest = readManifest() {
            return manifest
        }
        if let stored = keychain.codable([String: String].self, for: .resourceHashes), !stored.isEmpty {
            return stored
        }
        // 首次运行：建立 TOFU 基线。
        try? keychain.setCodable(expectedHashes, for: .resourceHashes)
        return nil
    }

    /// 读取包体内的构建期清单。
    private func readManifest() -> [String: String]? {
        guard let data = readBundleData(relativePath: CriticalResources.manifestFileName) else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            return nil
        }
        guard let resources = object[CriticalResources.manifestResourcesKey] as? [String: String] else {
            return nil
        }
        return resources
    }

    /// 写入构建期清单（供构建脚本或测试使用）。
    public func writeManifest(resources: [String: String]) throws {
        let object: [String: Any] = [
            CriticalResources.manifestAlgorithmKey: CriticalResources.manifestAlgorithmSHA256,
            CriticalResources.manifestResourcesKey: resources
        ]
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let url = bundle.bundleURL.appendingPathComponent(CriticalResources.manifestFileName)
        try data.write(to: url, options: .atomic)
    }
}
