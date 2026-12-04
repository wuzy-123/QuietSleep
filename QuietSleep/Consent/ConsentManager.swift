// QuietSleep — 分层同意的持久化与状态管理
//
// 设计要点：
//   1. 默认全部关闭：首次进入时 committed 与 draft 均为空集。
//   2. 分层（逐项）：6 类数据各自独立开关，互不影响，可随时单独关闭。
//   3. 防误触三件套：
//      a) 必须先点开该项「说明书」并确认已阅读，该项开关才可开启（不能直接拨开）。
//      b) 开关的更改只写入 draft（草稿），不会立刻生效；顶部「点击同意」总按钮
//         显式展示待确认项数量，点击后还需二次确认弹窗才会提交。
//      c) 「撤回全部授权」走二次确认，且立即生效、清空本地留存的授权记录。
//   4. 持久化介质：**Keychain**（而非 UserDefaults）。理由：授权记录属于用户健康隐私的
//      关键同意凭证，UserDefaults 是明文 plist、会被 iTunes/Finder 备份带走，
//      且不符合《个人信息保护法》对敏感个人信息单独存储与可撤回的要求；
//      Keychain 具备硬件加密、且可通过 kSecAttrAccessible 控制解锁时机。
//      存放项：service = "com.jingmian.sleep.consent"，account = "layered-consent-v1"，
//      accessible = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
//      （首次解锁后可用，保证夜间后台任务可读取；ThisDeviceOnly 保证不随备份迁移到其他设备）。
//
// 本文件只依赖 Contracts.swift 中已定义的类型，不引用其他模块的内部实现。

import Foundation
import Security
import Combine

// MARK: - 授权记录载荷（Keychain 中存放的 JSON）

struct ConsentPayload: Codable, Equatable {
    /// 用户已确认生效的授权集合。
    var granted: Set<DataKind>
    /// 用户已阅读过说明书的类别（防误触状态机的一部分，需持久化）。
    var readManuals: Set<DataKind>
    /// 是否完成过一次总确认（用于首启流程判定）。
    var hasConfirmed: Bool
    /// 记录最后一次变更时间，便于留痕与客服排查。
    var updatedAt: Date
    /// 同意文本版本号：文案变更后需要重新提示用户。
    var policyVersion: String

    static let currentPolicyVersion = "1.0.0"

    static let empty = ConsentPayload(
        granted: [],
        readManuals: [],
        hasConfirmed: false,
        updatedAt: Date(),
        policyVersion: currentPolicyVersion
    )
}

// MARK: - Keychain 存储

enum ConsentStoreError: Error, LocalizedError {
    case unexpectedStatus(OSStatus)
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .unexpectedStatus(let status):
            return "Keychain 操作失败（OSStatus \(status)）"
        case .encodingFailed:
            return "授权记录编码失败"
        }
    }
}

/// Keychain 通用密码项读写。授权记录属敏感同意凭证，单独封装以便审计与测试替换。
struct KeychainConsentStore {
    static let service = "com.jingmian.sleep.consent"
    static let account = "layered-consent-v1"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    /// 写入授权记录。
    static func save(_ payload: ConsentPayload) throws {
        let data = try JSONEncoder().encode(payload)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }

        if updateStatus == errSecItemNotFound {
            var insert = baseQuery
            insert.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(insert as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw ConsentStoreError.unexpectedStatus(addStatus)
            }
            return
        }

        throw ConsentStoreError.unexpectedStatus(updateStatus)
    }

    /// 读取授权记录；不存在时返回 nil（视为"未同意"）。
    static func load() -> ConsentPayload? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let payload = try? JSONDecoder().decode(ConsentPayload.self, from: data)
        else { return nil }
        return payload
    }

    /// 删除授权记录（撤回全部后调用，确保不留残余）。
    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}

// MARK: - 同意管理器

/// 分层同意管理器：管理「已生效」「草稿」两套状态，并负责 Keychain 持久化。
///
/// 使用方（NightModeView / SettingsView / RootView）只读取 `committed`，
/// 永远不要直接读 `draft`。
///
/// 并发约定：本类的可变状态只在主线程读写（同步方法由 UI 触发，
/// 异步方法标注 @MainActor 以保证 `await` 之后仍在主线程落地）。
/// 标注 `@unchecked Sendable` 是为了让 View 内 `Task { await … }` 的 @Sendable 闭包
/// 能安全捕获本对象（Swift 6 严格并发下必需）。
final class ConsentManager: ObservableObject, @unchecked Sendable {

    // MARK: 已生效状态

    /// 用户已确认生效的授权。这是 App 真正使用的集合。
    @Published private(set) var committed: ConsentState

    /// 已阅读过说明书的类别。开关未阅读项时会被拒绝（防误触）。
    @Published private(set) var readManuals: Set<DataKind>

    /// 是否完成过一次总确认。RootView 用它判定首次启动流程。
    @Published private(set) var hasConfirmed: Bool

    /// 系统「健康」App 实际授予读取权限的类别（由 HealthDataReading 回传）。
    /// 与用户意愿取交集后才是真正可读取的数据。
    @Published private(set) var systemAuthorized: Set<DataKind> = []

    // MARK: 草稿状态（未生效）

    /// 待确认的授权草稿。开关操作只改这里。
    @Published private(set) var draft: ConsentState

    // MARK: 过程状态

    /// 正在向系统请求健康数据授权。
    @Published private(set) var isRequestingSystemAuth = false

    /// 最近一次操作结果提示（成功/部分失败/失败）。
    @Published private(set) var notice: ConsentNotice?

    /// 存储层是否可用（Keychain 异常时降级为"不持久化"并提示）。
    @Published private(set) var isPersistenceHealthy = true

    /// 健康数据读取封装；为空时表示系统层不可用（例如设备不支持），
    /// 此时只保留用户意愿层，不发起系统授权。
    private let healthReader: HealthDataReading?

    private let store: ConsentPersisting

    // MARK: 初始化

    /// - Parameters:
    ///   - healthReader: 健康数据读取封装，可为 nil（离线/不支持时降级）。
    ///   - store: 授权记录存储实现，默认写入 Keychain。测试可注入内存实现。
    init(healthReader: HealthDataReading? = nil, store: ConsentPersisting = KeychainConsentStoreAdapter()) {
        self.healthReader = healthReader
        self.store = store

        let payload = store.load() ?? .empty
        self.committed = ConsentState(granted: payload.granted)
        self.readManuals = payload.readManuals
        self.hasConfirmed = payload.hasConfirmed
        self.draft = ConsentState(granted: payload.granted)
    }

    // MARK: 查询

    /// 某一类数据是否已生效授权。
    func isCommitted(_ kind: DataKind) -> Bool { committed.isGranted(kind) }

    /// 某一类数据在草稿中是否被打开。
    func isDrafted(_ kind: DataKind) -> Bool { draft.isGranted(kind) }

    /// 某一类数据的说明书是否已阅读。
    func hasReadManual(_ kind: DataKind) -> Bool { readManuals.contains(kind) }

    /// 草稿与已生效状态是否存在差异。
    var hasPendingChanges: Bool { draft.granted != committed.granted }

    /// 待确认项数量（顶部按钮上的角标）。
    var pendingCount: Int {
        draft.granted.subtracting(committed.granted).count
            + committed.granted.subtracting(draft.granted).count
    }

    /// 已被"待确认"的新增项。
    var newlyEnabled: Set<DataKind> { draft.granted.subtracting(committed.granted) }

    /// 已被"待撤回"的项。
    var newlyDisabled: Set<DataKind> { committed.granted.subtracting(draft.granted) }

    /// 实际可读取的数据：用户意愿 ∩ 系统已授权。无系统层时退化为用户意愿。
    var readableKinds: Set<DataKind> {
        guard healthReader != nil else { return committed.granted }
        return committed.granted.intersection(systemAuthorized)
    }

    /// 摘要文案所需的计数。
    var committedCount: Int { committed.granted.count }

    /// 入睡检测所需的最小数据组合是否齐备。
    var onsetDetectionReady: Bool { committed.onsetDetectionReady }

    // MARK: 草稿编辑（未生效）

    /// 用户在同意页打开某一项的说明书。
    /// 阅读确认后才允许该开关可用。
    func markManualRead(_ kind: DataKind) {
        guard !readManuals.contains(kind) else { return }
        readManuals.insert(kind)
        persist()
    }

    /// 切换草稿中的某一项。
    /// - Returns: 是否成功（未阅读说明书时拒绝开启，返回 false）。
    @discardableResult
    func setDraft(_ kind: DataKind, allowed: Bool) -> Bool {
        // 防误触：未阅读说明书的项不允许开启。关闭永远允许（撤回应随时可行）。
        if allowed && !readManuals.contains(kind) { return false }
        draft.set(kind, allowed)
        return true
    }

    /// 进入同意页时把草稿重置为已生效状态，避免上次遗留的草稿造成误解。
    func resetDraftToCommitted() {
        draft = ConsentState(granted: committed.granted)
    }

    /// 放弃未生效的改动。
    func discardDraft() {
        draft = ConsentState(granted: committed.granted)
    }

    // MARK: 提交（生效）

    /// 总确认按钮：把草稿提交为生效状态，并请求系统授权。
    ///
    /// 顺序很重要——先落盘用户意愿，再请求系统权限；
    /// 若系统部分拒绝，向用户明确说明哪些项被关闭。
    ///
    /// 注：跨 `await` 之后的写状态一律通过 `MainActor.run` 回到主线程，
    /// 保证 `@Published` 的发布在主线程发生（SwiftUI 订阅端要求）。
    func confirmDraft() async {
        await MainActor.run { isRequestingSystemAuth = true }

        let target = draft.granted
        await MainActor.run {
            committed = ConsentState(granted: target)
            hasConfirmed = true
            readManuals = readManuals.union(target)
            persist()
        }

        guard let healthReader, !target.isEmpty else {
            await MainActor.run {
                systemAuthorized = target
                notice = nil
                isRequestingSystemAuth = false
            }
            return
        }

        do {
            let granted = try await healthReader.requestAuthorization(for: target)
            let denied = target.subtracting(granted)
            let names = denied.sorted { $0.rawValue < $1.rawValue }.map { L.kindName($0) }
            await MainActor.run {
                systemAuthorized = granted
                if denied.isEmpty {
                    notice = nil
                } else {
                    notice = .systemDenied(names)
                    // 系统未授予的项不留在已生效授权里，避免界面与实际不一致。
                    var adjusted = committed
                    for kind in denied { adjusted.set(kind, false) }
                    committed = adjusted
                    var adjustedDraft = draft
                    for kind in denied { adjustedDraft.set(kind, false) }
                    draft = adjustedDraft
                    persist()
                }
                isRequestingSystemAuth = false
            }
        } catch {
            await MainActor.run {
                systemAuthorized = []
                notice = .systemError
                isRequestingSystemAuth = false
            }
        }
    }

    // MARK: 撤回

    /// 撤回全部授权：立即清空生效授权与草稿，并删除 Keychain 中的记录。
    func revokeAll() async {
        let previous = committed.granted
        await MainActor.run {
            committed = ConsentState()
            draft = ConsentState()
            hasConfirmed = false
            systemAuthorized = []
            persist()
        }
        KeychainConsentStore.delete()

        guard let healthReader, !previous.isEmpty else { return }
        try? await healthReader.revokeAuthorization(for: previous)
    }

    /// 仅撤回单项（设置页逐项关闭时的即时路径）。
    func revoke(_ kind: DataKind) async {
        await MainActor.run {
            var updated = committed
            updated.set(kind, false)
            committed = updated
            draft = ConsentState(granted: draft.granted.subtracting([kind]))
            persist()
        }
        guard let healthReader else { return }
        try? await healthReader.revokeAuthorization(for: [kind])
    }

    // MARK: 持久化

    private func persist() {
        let payload = ConsentPayload(
            granted: committed.granted,
            readManuals: readManuals,
            hasConfirmed: hasConfirmed,
            updatedAt: Date(),
            policyVersion: ConsentPayload.currentPolicyVersion
        )
        do {
            try store.save(payload)
            isPersistenceHealthy = true
        } catch {
            // 存不下去时不能静默：用户以为已同意，实际重启后失效，属于误导。
            isPersistenceHealthy = false
            notice = .persistenceFailed
        }
    }

    // MARK: 预览辅助

    /// 仅供 SwiftUI 预览使用：直接注入一份已生效状态，不写 Keychain。
    func applyPreviewState(granted: Set<DataKind>, read: Set<DataKind>) {
        committed = ConsentState(granted: granted)
        draft = ConsentState(granted: granted)
        readManuals = read
        hasConfirmed = true
        systemAuthorized = granted
    }
}

// MARK: - 存储抽象

/// 授权记录的持久化接口。生产实现为 Keychain，测试可注入内存实现。
protocol ConsentPersisting: AnyObject {
    func load() -> ConsentPayload?
    func save(_ payload: ConsentPayload) throws
}

/// 默认实现：Keychain。
final class KeychainConsentStoreAdapter: ConsentPersisting {
    func load() -> ConsentPayload? { KeychainConsentStore.load() }
    func save(_ payload: ConsentPayload) throws { try KeychainConsentStore.save(payload) }
}

// MARK: - 提示

enum ConsentNotice: Equatable {    /// 系统未授予某些类别（已自动关闭）。
    case systemDenied([String])
    /// 请求系统授权失败。
    case systemError
    /// 写入本机安全存储失败。
    case persistenceFailed

    var text: String {
        switch self {
        case .systemDenied(let names):
            return L.consentSystemDenied(names)
        case .systemError:
            return L.consentSystemError
        case .persistenceFailed:
            return L.consentStorageFailed
        }
    }
}
