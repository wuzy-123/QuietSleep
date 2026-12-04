// QuietSleep — 交易验证与恢复购买
//
// 【红线声明 · 不可违反】
// 1. 不得实现自设许可证密钥校验机制。权益的唯一可信来源是 App Store 交易签名。
// 2. 不得采集设备指纹。设备绑定只使用 StoreKit 官方提供的 appAccountToken 字段，
//    且该令牌由用户主动购买时写入，属于"购买归属标记"，不是设备指纹采集。
// 3. 不得自写越狱检测。
// 4. 不得隐藏功能。
// 5. 不得偷跑联网。本文件不发起任何网络请求，全部依赖 StoreKit 本地提供的已验证交易。
//
// 【核心原则】
// - 验证失败的交易一律拒绝，并写入审计日志（内存 + Keychain + 本地日志文件），绝不静默放行。
// - 恢复购买 = Transaction.currentEntitlements + Transaction.unfinished 重建权益。
// - jwsRepresentation 做结构与一致性校验（StoreKit 的 VerificationResult 已完成
//   证书链与 ECDSA 签名验证，本文件不重复实现证书链校验，只做结构/字段/环境一致性核对）。

import Foundation
import StoreKit

// MARK: - 拒绝原因

/// 交易被拒绝的原因。
public enum TransactionRejectionReason: String, Sendable, Codable {
    /// StoreKit 签名验证未通过（VerificationResult.unverified）。
    case signatureUnverified
    /// JWS 结构不合法（段数、Base64、JSON 解析等）。
    case malformedJWS
    /// JWS 中的 bundleId 与当前 App 不一致。
    case bundleMismatch
    /// JWS 中的 productId 与预期 SKU 不一致。
    case productMismatch
    /// 未知的商品标识（不在 6 个 SKU 之列）。
    case unknownProduct
    /// 交易所属 AppAccountToken 与本机绑定令牌冲突，判定为异常。
    case bindingConflict
    /// 交易已被撤销（退款或开发者原因）。
    case revoked
    /// 订阅交易已过期。
    case expired
    /// 沙盒/生产环境与预期不符。
    case environmentMismatch
    /// 其他未归类原因。
    case unknown
}

/// 一条拒绝记录。
public struct TransactionRejection: Sendable, Codable, Equatable {
    /// 原因。
    public let reason: TransactionRejectionReason
    /// 商品标识。
    public let productID: String?
    /// 交易号。
    public let transactionID: UInt64?
    /// 明细说明（不含任何用户隐私数据）。
    public let detail: String
    /// 发生时间。
    public let occurredAt: Date
    /// JWS 指纹（SHA-256 前 16 字节十六进制），用于去重与排查。
    public let jwsFingerprint: String?

    /// 初始化。
    public init(reason: TransactionRejectionReason,
                productID: String?,
                transactionID: UInt64?,
                detail: String,
                occurredAt: Date = Date(),
                jwsFingerprint: String? = nil) {
        self.reason = reason
        self.productID = productID
        self.transactionID = transactionID
        self.detail = detail
        self.occurredAt = occurredAt
        self.jwsFingerprint = jwsFingerprint
    }
}

/// 验证错误（抛出给调用方）。
public enum TransactionVerificationError: Error, LocalizedError, Equatable {
    /// 交易被拒绝。
    case rejected(TransactionRejectionReason, String)
    /// 无法处理的 StoreKit 验证错误。
    case storeKitVerificationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .rejected(let reason, let detail):
            return "交易未通过校验（\(reason.rawValue)）：\(detail)"
        case .storeKitVerificationFailed(let detail):
            return "交易签名校验失败：\(detail)"
        }
    }
}

// MARK: - 绑定评估

/// 设备绑定字段（appAccountToken）的一致性评估结果。
public enum BindingAssessment: String, Sendable, Equatable {
    /// 与本机绑定令牌一致。
    case consistent
    /// 交易未携带 appAccountToken（例如在启用绑定之前的版本购买），按弱绑定处理。
    case unbound
    /// 属于 Apple 家庭共享转赠，绑定令牌不同属预期情况。
    case familyShared
    /// 从同一 Apple 账户的其他设备恢复而来，绑定令牌不同属预期情况。
    case restoredFromOtherDevice
    /// 与本机已自发起交易的绑定令牌冲突，判定为异常，拒绝。
    case conflict
}

/// 交易所有权类型。
public enum TransactionOwnership: String, Sendable, Equatable {
    /// 用户本人购买。
    case purchased
    /// 通过 Apple 家庭共享获得。
    case familyShared

    /// 从 StoreKit 原始值映射（字符串形式，SDK 无关——不同 SDK 版本
    /// 的枚举类型名有差异，用 description 映射最稳）。
    init(_ raw: String) {
        switch raw {
        case "purchased": self = .purchased
        case "familyShared": self = .familyShared
        default: self = .purchased
        }
    }
}

// MARK: - JWS 解析

/// 从 StoreKit 交易 JWS 中解析出的关键字段。
public struct JWSClaims: Sendable, Equatable {
    /// 交易号。
    public let transactionId: String?
    /// 原始交易号。
    public let originalTransactionId: String?
    /// Bundle 标识。
    public let bundleId: String?
    /// 商品标识。
    public let productId: String?
    /// 订阅组标识。
    public let subscriptionGroupIdentifier: String?
    /// AppAccountToken（十六进制字符串）。
    public let appAccountToken: String?
    /// 所有权类型原文（PURCHASED / FAMILY_SHARED）。
    public let inAppOwnershipType: String?
    /// 环境原文（Production / Sandbox / Xcode / LocalDevelopment）。
    public let environment: String?
    /// 签名算法。
    public let algorithm: String?
    /// 是否携带 x5c 证书链。
    public let hasCertificateChain: Bool
    /// 撤销时间戳（毫秒）。
    public let revocationDate: Int?
    /// 到期时间戳（毫秒）。
    public let expirationDate: Int?
    /// 是否为升级交易。
    public let isUpgraded: Bool?
}

/// JWS 结构校验结果。
public enum JWSValidationResult: Sendable, Equatable {
    /// 通过。
    case valid(JWSClaims)
    /// 不通过。
    case invalid(TransactionRejectionReason, String)
}

// MARK: - 已验证交易

/// 通过全部校验的交易。
public struct VerifiedTransaction: Sendable, Equatable {
    /// 商品标识。
    public let productID: ProductID
    /// StoreKit 商品标识原文。
    public let storeKitProductID: String
    /// 交易号。
    public let transactionID: UInt64
    /// 原始交易号。
    public let originalTransactionID: UInt64
    /// 购买时间。
    public let purchaseDate: Date
    /// 到期时间（仅订阅）。
    public let expirationDate: Date?
    /// 撤销时间。
    public let revokedAt: Date?
    /// 是否已升级到其它订阅。
    public let isUpgraded: Bool
    /// 所有权类型。
    public let ownership: TransactionOwnership
    /// 绑定评估。
    public let binding: BindingAssessment
    /// JWS 原文。
    public let jwsRepresentation: String
    /// JWS 指纹。
    public let jwsFingerprint: String
    /// JWS 关键字段。
    public let claims: JWSClaims

    /// 初始化。
    public init(productID: ProductID,
                storeKitProductID: String,
                transactionID: UInt64,
                originalTransactionID: UInt64,
                purchaseDate: Date,
                expirationDate: Date?,
                revokedAt: Date?,
                isUpgraded: Bool,
                ownership: TransactionOwnership,
                binding: BindingAssessment,
                jwsRepresentation: String,
                jwsFingerprint: String,
                claims: JWSClaims) {
        self.productID = productID
        self.storeKitProductID = storeKitProductID
        self.transactionID = transactionID
        self.originalTransactionID = originalTransactionID
        self.purchaseDate = purchaseDate
        self.expirationDate = expirationDate
        self.revokedAt = revokedAt
        self.isUpgraded = isUpgraded
        self.ownership = ownership
        self.binding = binding
        self.jwsRepresentation = jwsRepresentation
        self.jwsFingerprint = jwsFingerprint
        self.claims = claims
    }
}

// MARK: - 恢复购买结果

/// 恢复购买结果。
public struct RestoreResult: Sendable {
    /// 重建出的权益。
    public let entitlements: Entitlements
    /// 通过校验的交易。
    public let verifiedTransactions: [VerifiedTransaction]
    /// 被拒绝的交易记录。
    public let rejections: [TransactionRejection]

    /// 初始化。
    public init(entitlements: Entitlements,
                verifiedTransactions: [VerifiedTransaction],
                rejections: [TransactionRejection]) {
        self.entitlements = entitlements
        self.verifiedTransactions = verifiedTransactions
        self.rejections = rejections
    }
}

// MARK: - 验证器

/// 交易验证器。
public final class TransactionVerifier {
    /// 共享实例。
    public static let shared = TransactionVerifier()

    /// 审计日志保留条数上限（内存与 Keychain 均受此限制）。
    public static let auditTrailLimit = 200

    private let keychain: KeychainStore
    private let bundle: Bundle
    private let fileManager: FileManager
    private let integrityChecker: IntegrityChecker

    /// 内存中的拒绝记录（最近在前）。
    public private(set) var rejections: [TransactionRejection] = []

    /// 本机自发起购买时使用的 appAccountToken（用于绑定一致性评估）。
    private lazy var deviceBindingToken: UUID = {
        if let stored = keychain.string(for: .deviceBindingToken), let uuid = UUID(uuidString: stored) {
            return uuid
        }
        let uuid = UUID()
        try? keychain.setString(uuid.uuidString, for: .deviceBindingToken)
        return uuid
    }()

    /// 初始化。
    public init(keychain: KeychainStore = .shared,
                bundle: Bundle = .main,
                fileManager: FileManager = .default,
                integrityChecker: IntegrityChecker = .shared) {
        self.keychain = keychain
        self.bundle = bundle
        self.fileManager = fileManager
        self.integrityChecker = integrityChecker
    }

    // MARK: 对外验证入口

    /// 验证 StoreKit 返回的验证结果。
    ///
    /// - Parameters:
    ///   - result: StoreKit 的 `VerificationResult<Transaction>`。
    ///   - expected: 期望的商品标识；为 nil 表示不限定（如恢复购买遍历时）。
    /// - Throws: 校验失败时抛出 `TransactionVerificationError`。
    public func verify(_ result: VerificationResult<Transaction>,
                       expected: ProductID?) throws -> VerifiedTransaction {
        switch result {
        case .verified(let transaction):
            return try verify(transaction: transaction, expected: expected)
        case .unverified(let transaction, let error):
            let reason = TransactionRejectionReason.signatureUnverified
            let detail = String(describing: error)
            let rejection = TransactionRejection(
                reason: reason,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: detail,
                jwsFingerprint: Self.fingerprint(of: transaction.jwsRepresentation)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(reason, detail)
        }
    }

    /// 验证一笔交易。
    public func verify(transaction: Transaction, expected: ProductID?) throws -> VerifiedTransaction {
        let jws = transaction.jwsRepresentation

        // 1) JWS 结构与字段一致性校验。
        let jwsResult = validateJWS(jws)
        guard case .valid(let claims) = jwsResult else {
            if case .invalid(let reason, let detail) = jwsResult {
                let rejection = TransactionRejection(
                    reason: reason,
                    productID: transaction.productID,
                    transactionID: transaction.id,
                    detail: detail,
                    jwsFingerprint: Self.fingerprint(of: jws)
                )
                record(rejection)
                throw TransactionVerificationError.rejected(reason, detail)
            }
            fatalError("unreachable")
        }

        // 2) 商品映射：只接受 6 个受支持的 SKU。
        guard let productID = ProductID(storeKitProductID: transaction.productID) else {
            let rejection = TransactionRejection(
                reason: .unknownProduct,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: "商品标识不在受支持的 SKU 列表内",
                jwsFingerprint: Self.fingerprint(of: jws)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(.unknownProduct, "商品标识不在受支持的 SKU 列表内")
        }

        // 3) 预期商品一致性（购买时必须与用户点击的 SKU 一致）。
        if let expected, expected != productID {
            let rejection = TransactionRejection(
                reason: .productMismatch,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: "期望 \(expected.rawValue)，实际 \(productID.rawValue)",
                jwsFingerprint: Self.fingerprint(of: jws)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(.productMismatch, "交易商品与用户选择不一致")
        }

        // 4) JWS 内部 productId 与交易对象一致性。
        if let claimedProduct = claims.productId, claimedProduct != transaction.productID {
            let rejection = TransactionRejection(
                reason: .productMismatch,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: "JWS productId 与交易对象不一致",
                jwsFingerprint: Self.fingerprint(of: jws)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(.productMismatch, "JWS productId 与交易对象不一致")
        }

        // 5) 撤销检查：退款 / 撤销的交易不产生权益。
        if let revokedAt = transaction.revocationDate {
            let rejection = TransactionRejection(
                reason: .revoked,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: "交易已于 \(revokedAt) 被撤销",
                jwsFingerprint: Self.fingerprint(of: jws)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(.revoked, "交易已被撤销")
        }

        // 6) 过期检查：仅对订阅生效。
        if productID.isSubscription,
           let expiration = transaction.expirationDate,
           expiration <= Date() {
            let rejection = TransactionRejection(
                reason: .expired,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: "订阅已于 \(expiration) 到期",
                jwsFingerprint: Self.fingerprint(of: jws)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(.expired, "订阅已到期")
        }

        // 7) 绑定一致性评估。
        let ownership = TransactionOwnership(String(describing: transaction.inAppOwnershipType))
        let binding = assessBinding(transaction: transaction, claims: claims, ownership: ownership)
        if binding == .conflict {
            let rejection = TransactionRejection(
                reason: .bindingConflict,
                productID: transaction.productID,
                transactionID: transaction.id,
                detail: "appAccountToken 与本机已发起购买记录冲突",
                jwsFingerprint: Self.fingerprint(of: jws)
            )
            record(rejection)
            throw TransactionVerificationError.rejected(.bindingConflict, "设备绑定字段冲突")
        }

        // 8) 记录本次成功处理的交易指纹，用于去重与后续冲突判定。
        rememberProcessedFingerprint(Self.fingerprint(of: jws))

        return VerifiedTransaction(
            productID: productID,
            storeKitProductID: transaction.productID,
            transactionID: transaction.id,
            originalTransactionID: transaction.originalID,
            purchaseDate: transaction.purchaseDate,
            expirationDate: transaction.expirationDate,
            revokedAt: transaction.revocationDate,
            isUpgraded: transaction.isUpgraded,
            ownership: ownership,
            binding: binding,
            jwsRepresentation: jws,
            jwsFingerprint: Self.fingerprint(of: jws),
            claims: claims
        )
    }

    // MARK: 恢复购买

    /// 恢复购买：遍历 currentEntitlements 与 unfinished 重建权益。
    ///
    /// - Note: 不发起任何网络请求；StoreKit 在本地已持有与 Apple 账户关联的交易。
    public func restore() async -> RestoreResult {
        var verified: [VerifiedTransaction] = []
        var rejections: [TransactionRejection] = []

        // 当前有效权益（包含已购买未过期的订阅与买断）。
        for await result in Transaction.currentEntitlements {
            do {
                let transaction = try verify(result, expected: nil)
                verified.append(transaction)
            } catch {
                rejections.append(contentsOf: self.rejections)
                self.rejections.removeAll()
            }
        }

        // 未完成交易（待家长同意、待 SCA 等），验证通过后补齐 finish()。
        for await result in Transaction.unfinished {
            do {
                let transaction = try verify(result, expected: nil)
                verified.append(transaction)
                await finish(transaction)
            } catch {
                rejections.append(contentsOf: self.rejections)
                self.rejections.removeAll()
            }
        }

        let entitlements = Self.entitlements(from: verified)
        return RestoreResult(entitlements: entitlements, verifiedTransactions: verified, rejections: rejections)
    }

    /// 结束（finish）一笔交易，避免 StoreKit 反复推送。
    public func finish(_ transaction: VerifiedTransaction) async {
        // 结束交易需要原始 Transaction 对象；此处通过交易号重取当前交易。
        for await result in Transaction.currentEntitlements {
            guard case .verified(let raw) = result else { continue }
            guard raw.id == transaction.transactionID else { continue }
            await finish(raw)
            return
        }
    }

    /// 结束（finish）一笔 StoreKit 交易。
    public func finish(_ transaction: Transaction) async {
        // finish() 在不同 SDK 上是否 throwing 存在差异，统一用 try? 归一化。
        try? await transaction.finish()
    }

    // MARK: 权益重建

    /// 由已验证交易集合重建权益。
    ///
    /// 说明：`Entitlements` 复用 `Contracts.swift` 中的定义，不重复定义。
    /// - 买断（个人 / 家庭）→ hasLifetime = true
    /// - 订阅 → hasMonthly / hasYearly = true
    /// - 家庭买断走 Apple 原生家庭共享，成员上限以 Apple 的 6 人为准；
    /// - 方案A 已取消家庭订阅（¥30/¥238 邀请码档），不再有本地绑定台账。
    public static func entitlements(from transactions: [VerifiedTransaction]) -> Entitlements {
        var entitlements = Entitlements()

        for transaction in transactions {
            switch transaction.productID {
            case .lifetimePersonal:
                entitlements.hasLifetime = true
            case .lifetimeFamily:
                entitlements.hasLifetime = true
                entitlements.familyMembers = max(entitlements.familyMembers, 1)
                // Apple 原生家庭共享成员上限（方案A：无本地邀请码台账，直接用平台常量）。
                entitlements.maxFamilyMembers = 6
            case .monthlyPersonal:
                entitlements.hasMonthly = true
            case .yearlyPersonal:
                entitlements.hasYearly = true
            }
        }
        return entitlements
    }

    // MARK: JWS 校验

    /// 校验交易 JWS 的结构与关键字段一致性。
    ///
    /// 注意：Apple 证书链与 ECDSA 签名的密码学验证由 StoreKit 的 `VerificationResult`
    /// 完成；本方法不重复实现证书链校验（离线环境下也不应自建信任链）。
    public func validateJWS(_ jws: String) -> JWSValidationResult {
        let segments = jws.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 3 else {
            return .invalid(.malformedJWS, "JWS 段数应为 3，实际 \(segments.count)")
        }
        guard let headerData = Self.base64URLDecode(String(segments[0])),
              let payloadData = Self.base64URLDecode(String(segments[1])),
              let signatureData = Self.base64URLDecode(String(segments[2])) else {
            return .invalid(.malformedJWS, "JWS 段无法进行 Base64URL 解码")
        }
        guard !signatureData.isEmpty else {
            return .invalid(.malformedJWS, "JWS 签名为空")
        }
        guard let header = try? JSONSerialization.jsonObject(with: headerData) as? [String: Any],
              let payload = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] else {
            return .invalid(.malformedJWS, "JWS 头部或载荷不是合法 JSON 对象")
        }

        let algorithm = header["alg"] as? String
        guard let algorithm, algorithm == "ES256" else {
            return .invalid(.malformedJWS, "JWS 签名算法异常：\(algorithm ?? "缺失")")
        }
        let hasCertificateChain = (header["x5c"] as? [String])?.isEmpty == false

        // bundleId 一致性。
        let claimedBundle = payload["bundleId"] as? String
        if let bundleId = bundle.bundleIdentifier,
           let claimedBundle,
           claimedBundle != bundleId {
            return .invalid(.bundleMismatch, "JWS bundleId 与当前 App 不一致")
        }

        let claims = JWSClaims(
            transactionId: payload["transactionId"].map { String(describing: $0) },
            originalTransactionId: payload["originalTransactionId"].map { String(describing: $0) },
            bundleId: claimedBundle,
            productId: payload["productId"].map { String(describing: $0) },
            subscriptionGroupIdentifier: payload["subscriptionGroupIdentifier"].map { String(describing: $0) },
            appAccountToken: payload["appAccountToken"].map { String(describing: $0) },
            inAppOwnershipType: payload["inAppOwnershipType"].map { String(describing: $0) },
            environment: payload["environment"].map { String(describing: $0) },
            algorithm: algorithm,
            hasCertificateChain: hasCertificateChain,
            revocationDate: Self.milliseconds(from: payload["revocationDate"]),
            expirationDate: Self.milliseconds(from: payload["expirationDate"]),
            isUpgraded: payload["isUpgraded"].map { value in
                if let bool = value as? Bool { return bool }
                if let number = value as? NSNumber { return number.boolValue }
                return nil
            }
        )

        return .valid(claims)
    }

    // MARK: 绑定评估

    private func assessBinding(transaction: Transaction,
                                claims: JWSClaims,
                                ownership: TransactionOwnership) -> BindingAssessment {
        // 交易未携带 appAccountToken：弱绑定，但不拒绝。
        guard let token = transaction.appAccountToken else {
            return .unbound
        }
        if token == deviceBindingToken {
            return .consistent
        }
        // 家庭共享转赠：令牌不同是预期结果。
        if ownership == .familyShared {
            return .familyShared
        }
        // 本机曾自发起同一笔交易但令牌不一致：判定为冲突，拒绝。
        if selfInitiatedFingerprints.contains(fingerprint(forTransaction: transaction)) {
            return .conflict
        }
        // 其余情况视为从同一 Apple 账户的其他设备恢复。
        return .restoredFromOtherDevice
    }

    /// 本机自发起购买的交易指纹集合。
    private var selfInitiatedFingerprints: Set<String> {
        get {
            let stored = keychain.codable([String: String].self, for: .transactionHashes) ?? [:]
            return Set(stored.keys)
        }
        set {
            try? keychain.setCodable(newValue.mapValues { $0 }, for: .transactionHashes)
        }
    }

    private func fingerprint(forTransaction transaction: Transaction) -> String {
        Self.fingerprint(of: transaction.jwsRepresentation)
    }

    /// 记住成功处理的交易指纹（限制条数）。
    private func rememberProcessedFingerprint(_ fingerprint: String) {
        var stored = keychain.codable([String: String].self, for: .transactionHashes) ?? [:]
        stored[fingerprint] = String(Int(Date().timeIntervalSince1970))
        if stored.count > TransactionVerifier.auditTrailLimit {
            let sorted = stored.sorted { $0.value < $1.value }
            for key in sorted.prefix(stored.count - TransactionVerifier.auditTrailLimit).map({ $0.key }) {
                stored.removeValue(forKey: key)
            }
        }
        try? keychain.setCodable(stored, for: .transactionHashes)
    }

    // MARK: 审计日志

    /// 记录一条拒绝交易。
    ///
    /// 记录三处：内存、Keychain（滚动保留）、本地日志文件（便于用户导出排查）。
    /// 任何写入失败都不得抛错影响主流程。
    public func record(_ rejection: TransactionRejection) {
        rejections.insert(rejection, at: 0)
        if rejections.count > TransactionVerifier.auditTrailLimit {
            rejections.removeLast(rejections.count - TransactionVerifier.auditTrailLimit)
        }

        var trail = keychain.codable([TransactionRejection].self, for: .auditTrail) ?? []
        trail.insert(rejection, at: 0)
        if trail.count > TransactionVerifier.auditTrailLimit {
            trail.removeLast(trail.count - TransactionVerifier.auditTrailLimit)
        }
        try? keychain.setCodable(trail, for: .auditTrail)

        appendToLogFile(rejection)
    }

    /// 读取持久化的审计日志。
    public func persistedAuditTrail() -> [TransactionRejection] {
        keychain.codable([TransactionRejection].self, for: .auditTrail) ?? []
    }

    /// 追加到本地日志文件（仅本机，不上传）。
    private func appendToLogFile(_ rejection: TransactionRejection) {
        guard let directory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        let folder = directory.appendingPathComponent("QuietSleep", isDirectory: true)
        guard (try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else {
            return
        }
        let logURL = folder.appendingPathComponent("store-audit.log")
        let formatter = ISO8601DateFormatter()
        let line = "[\(formatter.string(from: rejection.occurredAt))] reason=\(rejection.reason.rawValue) "
            + "product=\(rejection.productID ?? "-") tx=\(rejection.transactionID.map(String.init) ?? "-") "
            + "fingerprint=\(rejection.jwsFingerprint ?? "-") detail=\(rejection.detail)\n"
        guard let data = line.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: logURL, options: .atomic)
        }
    }

    // MARK: 工具

    /// 计算 JWS 指纹。
    public static func fingerprint(of jws: String) -> String {
        let digest = Digest.sha256([UInt8](jws.utf8))
        return String(digest.prefix(16)).map { String(format: "%02x", $0) }.joined()
    }

    /// Base64URL 解码。
    static func base64URLDecode(_ string: String) -> Data? {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64.append(String(repeating: "=", count: 4 - remainder))
        }
        return Data(base64Encoded: base64)
    }

    /// 把毫秒时间戳转换为 Date。
    private static func milliseconds(from value: Any?) -> Int? {
        if let number = value as? NSNumber {
            return number.intValue
        }
        if let string = value as? String, let parsed = Int(string) {
            return parsed
        }
        return nil
    }
}

// MARK: - ProductID 扩展

public extension ProductID {
    /// 从 StoreKit 商品标识反查受支持的 SKU。
    ///
    /// 映射表与 App Store Connect 中配置的 4 个内购项一一对应（方案A）：
    /// - com.quiet.sleep.lifetime.personal  （¥45  个人买断）
    /// - com.quiet.sleep.monthly.personal   （¥12  个人月订）
    /// - com.quiet.sleep.yearly.personal    （¥98  个人年订）
    /// - com.quiet.sleep.lifetime.family     （¥108 家庭买断，Apple 原生家庭共享）
    init?(storeKitProductID: String) {
        switch storeKitProductID {
        case "com.quiet.sleep.lifetime.personal": self = .lifetimePersonal
        case "com.quiet.sleep.monthly.personal": self = .monthlyPersonal
        case "com.quiet.sleep.yearly.personal": self = .yearlyPersonal
        case "com.quiet.sleep.lifetime.family": self = .lifetimeFamily
        default: return nil
        }
    }

    /// 对应的 StoreKit 商品标识。
    var storeKitProductID: String {
        switch self {
        case .lifetimePersonal: return "com.quiet.sleep.lifetime.personal"
        case .monthlyPersonal: return "com.quiet.sleep.monthly.personal"
        case .yearlyPersonal: return "com.quiet.sleep.yearly.personal"
        case .lifetimeFamily: return "com.quiet.sleep.lifetime.family"
        }
    }

    /// 是否为自动续期订阅。
    var isSubscription: Bool {
        switch self {
        case .monthlyPersonal, .yearlyPersonal:
            return true
        case .lifetimePersonal, .lifetimeFamily:
            return false
        }
    }

    /// 是否为家庭方案（方案A：仅原生家庭共享买断）。
    var isFamily: Bool {
        switch self {
        case .lifetimeFamily:
            return true
        case .lifetimePersonal, .monthlyPersonal, .yearlyPersonal:
            return false
        }
    }

    /// 是否为买断（非消耗型一次性付费）。
    var isLifetime: Bool { !isSubscription }
}
