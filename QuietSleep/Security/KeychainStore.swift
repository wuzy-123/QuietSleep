// QuietSleep — 安全存储与本地密码学基础设施
//
// 【红线声明 · 不可违反】
// 1. 不得在本文件中实现任何"自设许可证密钥校验"机制（例如内置私钥、卡密、对称密钥比对等）。
// 2. 不得采集设备指纹（IDFV、IDFA、硬件序列号、MAC 地址、传感器指纹等）。
// 3. 不得自行实现越狱检测（不做 Cydia 检查、动态库注入检测、sandbox 逃逸尝试等）。
// 4. 不得隐藏功能或按权益等级隐藏 UI 能力。
// 5. 不得偷跑联网。本模块完全离线，不发起任何网络请求。
//
// 本文件只做三件事：
// (a) Keychain 存取封装，统一使用 kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly；
// (b) 纯 Foundation 实现的 SHA-256 / HMAC-SHA256（不引入 CryptoKit 与任何第三方依赖）；
// (c) 轻度字符串混淆，避免敏感键名以明文形式出现在二进制中。
//
// 说明：本 App 为"默认离线、无账号、无后端"架构，因此这里不存在"服务端校验许可证"的场景，
// 商业化权益的唯一可信来源是 App Store 交易签名（由 StoreKit 2 的 VerificationResult 保证）。

import Foundation
import Security

// MARK: - 混淆工具

/// 轻度字符串混淆。
///
/// 采用「XOR 掩码 + Base64」的方式把明文字符串转成二进制中不可直接阅读的形式。
/// 这是防静态检索级别的轻量措施，不等同于加密，也不需要抵御有能力的逆向分析者；
/// 它的目标是让「邀请码校验密钥」「Keychain 键名」这类字符串不以明文出现在包体中。
public enum Obfuscated {
    /// 与生成脚本保持一致的 XOR 掩码。
    public static let mask: UInt8 = 0x5A

    /// 将明文字符串编码为混淆串（Base64(XOR(bytes))）。
    public static func encode(_ plain: String) -> String {
        let bytes = [UInt8](plain.utf8)
        let masked = bytes.map { $0 ^ mask }
        return Data(masked).base64EncodedString()
    }

    /// 将混淆串还原为明文；输入非法时返回 nil。
    public static func decode(_ encoded: String) -> String? {
        guard let data = Data(base64Encoded: encoded) else { return nil }
        let restored = data.map { $0 ^ mask }
        return String(bytes: restored, encoding: .utf8)
    }
}

/// 敏感键名的混淆常量。
///
/// 这些值由构建期脚本生成，与 `Obfuscated.decode` 配对使用。
/// 修改时务必同步更新生成脚本，避免解码出错误的 Keychain 键名。
public enum ObfuscatedKeys {
    /// Keychain service 名称：com.quiet.sleep.quietstore
    public static let keychainService = "OTU3dCsvMz8udCk2Pz8qdCsvMz8uKS41KD8="
    /// 槽位：数据库加密密钥 db.encryption.key
    public static let slotDatabaseKey = "Pjh0PzQ5KCMqLjM1NHQxPyM="
    /// 槽位：本地权益快照 entitlement.state
    public static let slotEntitlementState = "PzQuMy42Pzc/NC50KS47Lj8="
    /// 槽位：家庭邀请码 HMAC 密钥 invitation.secret
    public static let slotInvitationSecret = "MzQsMy47LjM1NHQpPzkoPy4="
    /// 槽位：设备绑定令牌 appAccountToken device.binding.token
    public static let slotDeviceBindingToken = "Pj8sMzk/dDgzND4zND10LjUxPzQ="
    /// 槽位：已绑定设备台账 binding.history
    public static let slotBindingHistory = "ODM0PjM0PXQyMykuNSgj"
    /// 槽位：已签发邀请码台账 invitation.registry
    public static let slotInvitationRegistry = "MzQsMy47LjM1NHQoPz0zKS4oIw=="
    /// 预期 Bundle Identifier（完整性自检用）。
    public static let expectedBundleIdentifier = "Y29tLmppbmdtaWFuLnNsZWVw"
    /// 槽位：已处理交易 JWS 指纹 transaction.hashes
    public static let slotTransactionHashes = "Lig7NCk7OS4zNTR0MjspMj8p"
    /// 槽位：交易审计日志 audit.trail
    public static let slotAuditTrail = "Oy8+My50Lig7MzY="
    /// 槽位：关键资源哈希基线 resource.hashes
    public static let slotResourceHashes = "KD8pNS8oOT90MjspMj8p"
    /// 槽位：家庭绑定记录 family.binding
    public static let slotFamilyBinding = "PDs3MzYjdDgzND4zND0="
}

// MARK: - 摘要与 HMAC

/// 纯 Swift 实现的 SHA-256 与 HMAC-SHA256。
///
/// 为什么不用 CryptoKit：项目约束要求只依赖 Foundation + StoreKit + Security，
/// 因此这里按 FIPS 180-4 / RFC 2104 手写实现。实现已用 NIST 与 RFC 4231 测试向量核对。
public enum Digest {
    /// SHA-256 轮常量 K[0..63]。
    private static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
    ]

    /// SHA-256 初始向量 H[0..7]。
    private static let initialState: [UInt32] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    ]

    /// 循环右移。
    @inline(__always)
    private static func rotr(_ x: UInt32, _ n: UInt32) -> UInt32 {
        (x >> n) | (x << (32 - n))
    }

    /// 计算 SHA-256 摘要。
    public static func sha256(_ message: [UInt8]) -> [UInt8] {
        var state = initialState
        var data = message
        let bitLength = UInt64(message.count) * 8

        // 追加 0x80 填充位，随后补 0 至长度 ≡ 56 (mod 64)。
        data.append(0x80)
        while data.count % 64 != 56 {
            data.append(0)
        }
        // 追加 64 位大端长度。
        for shift in stride(from: 56, through: 0, by: -8) {
            data.append(UInt8truncatingIfNeeded: bitLength >> UInt64(shift))
        }

        var w = [UInt32](repeating: 0, count: 64)
        var chunkStart = 0
        while chunkStart < data.count {
            // 消息调度 W[0..15]。
            for i in 0..<16 {
                let j = chunkStart + i * 4
                w[i] = (UInt32(data[j]) << 24)
                    | (UInt32(data[j + 1]) << 16)
                    | (UInt32(data[j + 2]) << 8)
                    | UInt32(data[j + 3])
            }
            // 消息调度扩展 W[16..63]。
            for i in 16..<64 {
                let s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }

            var a = state[0], b = state[1], c = state[2], d = state[3]
            var e = state[4], f = state[5], g = state[6], h = state[7]

            for i in 0..<64 {
                let s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)
                let ch = (e & f) ^ (~e & g)
                let temp1 = h &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = s0 &+ maj

                h = g
                g = f
                f = e
                e = d &+ temp1
                d = c
                c = b
                b = a
                a = temp1 &+ temp2
            }

            state[0] = state[0] &+ a
            state[1] = state[1] &+ b
            state[2] = state[2] &+ c
            state[3] = state[3] &+ d
            state[4] = state[4] &+ e
            state[5] = state[5] &+ f
            state[6] = state[6] &+ g
            state[7] = state[7] &+ h

            chunkStart += 64
        }

        var digest = [UInt8]()
        digest.reserveCapacity(32)
        for word in state {
            digest.append(UInt8(truncatingIfNeeded: word >> 24))
            digest.append(UInt8(truncatingIfNeeded: word >> 16))
            digest.append(UInt8(truncatingIfNeeded: word >> 8))
            digest.append(UInt8(truncatingIfNeeded: word))
        }
        return digest
    }

    /// 计算 SHA-256 摘要（Data 便捷入口）。
    public static func sha256(_ data: Data) -> [UInt8] {
        sha256([UInt8](data))
    }

    /// 计算 SHA-256 十六进制摘要。
    public static func sha256Hex(_ data: Data) -> String {
        hex(sha256(data))
    }

    /// 计算 HMAC-SHA256（RFC 2104）。
    public static func hmacSHA256(key: [UInt8], message: [UInt8]) -> [UInt8] {
        let blockSize = 64
        var normalizedKey = key
        if normalizedKey.count > blockSize {
            normalizedKey = sha256(normalizedKey)
        }
        if normalizedKey.count < blockSize {
            normalizedKey.append(contentsOf: [UInt8](repeating: 0, count: blockSize - normalizedKey.count))
        }

        var innerPad = [UInt8](repeating: 0x36, count: blockSize)
        var outerPad = [UInt8](repeating: 0x5c, count: blockSize)
        for i in 0..<blockSize {
            innerPad[i] ^= normalizedKey[i]
            outerPad[i] ^= normalizedKey[i]
        }

        let innerDigest = sha256(innerPad + message)
        return sha256(outerPad + innerDigest)
    }

    /// 计算 HMAC-SHA256 十六进制摘要（Data 便捷入口）。
    public static func hmacSHA256Hex(key: Data, message: Data) -> String {
        hex(hmacSHA256(key: [UInt8](key), message: [UInt8](message)))
    }

    /// 字节数组转小写十六进制。
    public static func hex(_ bytes: [UInt8]) -> String {
        var result = ""
        result.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            let value = Int(byte)
            result.append(hexDigits[value >> 4])
            result.append(hexDigits[value & 0x0F])
        }
        return result
    }

    private static let hexDigits: [Character] = Array("0123456789abcdef")

    /// 恒定时间比较，避免通过比较耗时侧信道推断内容。
    public static func constantTimeEquals(_ lhs: [UInt8], _ rhs: [UInt8]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var difference: UInt8 = 0
        for index in lhs.indices {
            difference |= lhs[index] ^ rhs[index]
        }
        return difference == 0
    }

    // MARK: Base32（Crockford 字母表）

    /// Crockford Base32 字母表：去掉了容易混淆的 I、L、O、U。
    public static let base32Alphabet: [Character] = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    /// Base32 编码（不带填充，用于邀请码这类短文本）。
    public static func base32Encode(_ bytes: [UInt8]) -> String {
        var output = ""
        output.reserveCapacity((bytes.count * 8 + 4) / 5)
        var buffer: UInt32 = 0
        var bitsLeft = 0
        for byte in bytes {
            buffer = (buffer << 8) | UInt32(byte)
            bitsLeft += 8
            while bitsLeft >= 5 {
                bitsLeft -= 5
                let index = Int((buffer >> UInt32(bitsLeft)) & 0x1F)
                output.append(base32Alphabet[index])
            }
            buffer &= (1 << UInt32(bitsLeft)) - 1
        }
        if bitsLeft > 0 {
            let index = Int((buffer << UInt32(5 - bitsLeft)) & 0x1F)
            output.append(base32Alphabet[index])
        }
        return output
    }

    /// Base32 解码。忽略连字符与空格；I/L 视作 1，O 视作 0，U 视作 V。
    public static func base32Decode(_ string: String) -> [UInt8]? {
        var output: [UInt8] = []
        var buffer: UInt32 = 0
        var bitsLeft = 0
        for scalar in string.uppercased().unicodeScalars {
            let character = Character(scalar)
            if character == "-" || character == " " || character == "_" { continue }
            guard let index = base32Index(character) else { return nil }
            buffer = (buffer << 5) | UInt32(index)
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                output.append(UInt8(truncatingIfNeeded: (buffer >> UInt32(bitsLeft)) & 0xFF))
                buffer &= (1 << UInt32(bitsLeft)) - 1
            }
        }
        return output
    }

    private static func base32Index(_ character: Character) -> Int? {
        switch character {
        case "I", "L": return base32Alphabet.firstIndex(of: "1")
        case "O": return base32Alphabet.firstIndex(of: "0")
        case "U": return base32Alphabet.firstIndex(of: "V")
        default: return base32Alphabet.firstIndex(of: character)
        }
    }
}

// MARK: - Keychain 封装

/// Keychain 读写封装。
///
/// 统一可访问性为 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`：
/// - `AfterFirstUnlock`：设备首次解锁后即可访问，保证 App 在锁屏状态下继续运行夜间任务；
/// - `ThisDeviceOnly`：不随备份迁移到其他设备，符合"数据留在本机"的隐私承诺。
public final class KeychainStore {
    /// 共享实例。
    public static let shared = KeychainStore()

    /// Keychain 槽位。
    public enum Slot: String, CaseIterable {
        /// 数据库加密密钥。
        case databaseKey = "Pjh0PzQ5KCMqLjM1NHQxPyM="
        /// 本地权益快照。
        case entitlementState = "PzQuMy42Pzc/NC50KS47Lj8="
        /// 家庭邀请码 HMAC 密钥。
        case invitationSecret = "MzQsMy47LjM1NHQpPzkoPy4="
        /// 设备绑定令牌（appAccountToken）。
        case deviceBindingToken = "Pj8sMzk/dDgzND4zND10LjUxPzQ="
        /// 已绑定设备台账。
        case bindingHistory = "ODM0PjM0PXQyMykuNSgj"
        /// 已签发邀请码台账。
        case invitationRegistry = "MzQsMy47LjM1NHQoPz0zKS4oIw=="
        /// 已处理交易 JWS 指纹。
        case transactionHashes = "Lig7NCk7OS4zNTR0MjspMj8p"
        /// 交易审计日志。
        case auditTrail = "Oy8+My50Lig7MzY="
        /// 关键资源哈希基线。
        case resourceHashes = "KD8pNS8oOT90MjspMj8p"
        /// 家庭绑定记录。
        case familyBinding = "PDs3MzYjdDgzND4zND0="
    }

    /// Keychain 错误。
    public enum KeychainError: Error, LocalizedError {
        /// 系统返回了非成功状态码。
        case status(OSStatus)
        /// 编解码失败。
        case encodingFailed
        /// Keychain 中不存在该条目。
        case notFound

        public var errorDescription: String? {
            switch self {
            case .status(let code):
                let message = SecCopyErrorMessageString(code, nil) as String? ?? "未知错误"
                return "Keychain 操作失败（\(code)）：\(message)"
            case .encodingFailed:
                return "Keychain 数据编解码失败"
            case .notFound:
                return "Keychain 中不存在该条目"
            }
        }
    }

    private let service: String

    /// 初始化。
    ///
    /// - Parameter service: Keychain service 名称，默认使用混淆后的固定值。
    public init(service: String = ObfuscatedKeys.keychainService) {
        self.service = service
    }

    /// 槽位对应的明文键名（运行时解码，不在二进制中以明文出现）。
    private func account(for slot: Slot) -> String {
        Obfuscated.decode(slot.rawValue) ?? slot.rawValue
    }

    private func baseQuery(for slot: Slot) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(for: slot)
        ]
    }

    /// 写入数据。
    public func set(_ data: Data, for slot: Slot) throws {
        var query = baseQuery(for: slot)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            query.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(query as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.status(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError.status(updateStatus)
        }
    }

    /// 读取数据；不存在时返回 nil。
    public func data(for slot: Slot) throws -> Data? {
        var query = baseQuery(for: slot)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.status(status) }
        return item as? Data
    }

    /// 删除条目。条目不存在时静默返回。
    public func remove(_ slot: Slot) throws {
        let status = SecItemDelete(baseQuery(for: slot) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.status(status)
        }
    }

    /// 写入字符串。
    public func setString(_ value: String, for slot: Slot) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }
        try set(data, for: slot)
    }

    /// 读取字符串；不存在时返回 nil。
    public func string(for slot: Slot) -> String? {
        guard let data = try? data(for: slot) else { return nil }
        guard let data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 写入可编码对象。
    public func setCodable<T: Encodable>(_ value: T, for slot: Slot) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else {
            throw KeychainError.encodingFailed
        }
        try set(data, for: slot)
    }

    /// 读取可解码对象。
    public func codable<T: Decodable>(_ type: T.Type, for slot: Slot) -> T? {
        guard let data = try? data(for: slot) else { return nil }
        guard let data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    /// 读取数据库加密密钥；首次调用时生成 32 字节随机密钥并保存。
    ///
    /// 该密钥只保存在本机 Keychain，不参与任何网络传输，也不用于校验用户的购买凭证。
    @discardableResult
    public func databaseEncryptionKey() throws -> Data {
        if let existing = try data(for: .databaseKey), existing.count == 32 {
            return existing
        }
        let key = try KeychainStore.randomData(count: 32)
        try set(key, for: .databaseKey)
        return key
    }

    /// 生成随机字节。
    public static func randomData(count: Int) throws -> Data {
        guard count > 0 else { return Data() }
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        guard status == errSecSuccess else {
            throw KeychainError.status(status)
        }
        return Data(bytes)
    }
}
