// QuietSleep — 跨模块共享契约（Parallel Contract v1）
// 本文件是并行开发时各模块之间唯一的接口来源。
// 所有模块只允许依赖本文件定义的类型与协议，不得跨模块直接引用内部实现。

import Foundation

// MARK: - 授权粒度

/// 最小采集粒度：每一类数据独立授权，默认全部关闭，可随时撤回。
public enum DataKind: String, CaseIterable, Codable, Sendable {
    case sleepAnalysis      // 睡眠分期
    case heartRate          // 心率
    case hrv                // 心率变异性
    case respiratoryRate    // 呼吸率
    case wristTemperature   // 手腕温度
    case activity           // 活动量/移动能力（用于低活动判定）

    public var displayNameKey: String {
        switch self {
        case .sleepAnalysis:    return "consent.kind.sleep"
        case .heartRate:        return "consent.kind.heart"
        case .hrv:              return "consent.kind.hrv"
        case .respiratoryRate:  return "consent.kind.respiratory"
        case .wristTemperature: return "consent.kind.temperature"
        case .activity:         return "consent.kind.activity"
        }
    }

    /// 该类数据是否参与"入睡检测"所需的最小组合判定。
    public var participatesInOnsetDetection: Bool {
        switch self {
        case .activity, .heartRate, .respiratoryRate: return true
        case .sleepAnalysis, .hrv, .wristTemperature: return false
        }
    }
}

/// 分层同意状态：用户对每一类数据的授权决定。
public struct ConsentState: Codable, Equatable, Sendable {
    public private(set) var granted: Set<DataKind>

    public init(granted: Set<DataKind> = []) {
        self.granted = granted
    }

    public func isGranted(_ kind: DataKind) -> Bool { granted.contains(kind) }
    public mutating func set(_ kind: DataKind, _ allowed: Bool) {
        if allowed { granted.insert(kind) } else { granted.remove(kind) }
    }
    /// 撤销全部授权（"撤回全部"入口）。
    public mutating func revokeAll() { granted.removeAll() }
    /// 用于入睡检测的必要数据是否齐备。
    public var onsetDetectionReady: Bool {
        DataKind.allCases.filter { $0.participatesInOnsetDetection }.allSatisfy { granted.contains($0) }
    }
}

// MARK: - 夜间会话与指标

/// 单夜的指标快照（由 HealthKit 读取结果聚合而成）。
public struct NightMetrics: Codable, Equatable, Sendable {
    public var nightStart: Date
    public var nightEnd: Date
    /// 分钟级心率序列
    public var heartRate: [TimedValue]
    /// 分钟级活动量
    public var activity: [TimedValue]
    /// 分钟级呼吸率
    public var respiratoryRate: [TimedValue]

    public init(nightStart: Date,
                nightEnd: Date,
                heartRate: [TimedValue] = [],
                activity: [TimedValue] = [],
                respiratoryRate: [TimedValue] = []) {
        self.nightStart = nightStart
        self.nightEnd = nightEnd
        self.heartRate = heartRate
        self.activity = activity
        self.respiratoryRate = respiratoryRate
    }
}

public struct TimedValue: Codable, Equatable, Sendable {
    public let date: Date
    public let value: Double
    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

/// 7 夜个人基线。算法版本必须冻结并写入 `algorithmVersion`。
public struct PersonalBaseline: Codable, Equatable, Sendable {
    public static let requiredNightCount = 7
    public static let currentAlgorithmVersion = "1.0.0"

    public var baseline: BaselineParameters
    public var nightCount: Int
    public var algorithmVersion: String
    public var computedAt: Date

    public init(baseline: BaselineParameters,
                nightCount: Int,
                algorithmVersion: String = PersonalBaseline.currentAlgorithmVersion,
                computedAt: Date) {
        self.baseline = baseline
        self.nightCount = nightCount
        self.algorithmVersion = algorithmVersion
        self.computedAt = computedAt
    }

    /// 只有满 7 夜才允许启用自动干预。
    public var isReady: Bool { nightCount >= Self.requiredNightCount }
}

/// 基线参数集合（全部为个人相对量，不使用绝对医学阈值）。
public struct BaselineParameters: Codable, Equatable, Sendable {
    /// 静息心率中位数（次/分）
    public var restingHeartRate: Double
    /// 静息心率 MAD（中位绝对偏差），用于构造鲁棒区间
    public var restingHeartRateMAD: Double
    /// 夜间活动量中位数
    public var medianActivity: Double
    /// 呼吸率中位数
    public var medianRespiratoryRate: Double
    /// 呼吸率 MAD
    public var respiratoryRateMAD: Double

    public init(restingHeartRate: Double,
                restingHeartRateMAD: Double,
                medianActivity: Double,
                medianRespiratoryRate: Double,
                respiratoryRateMAD: Double) {
        self.restingHeartRate = restingHeartRate
        self.restingHeartRateMAD = restingHeartRateMAD
        self.medianActivity = medianActivity
        self.medianRespiratoryRate = medianRespiratoryRate
        self.respiratoryRateMAD = respiratoryRateMAD
    }
}

// MARK: - 决策结果

/// 入睡检测结果。
public enum OnsetDetectionResult: Equatable, Sendable {
    /// 尚未满足入睡条件
    case notAsleep(reason: OnsetReason)
    /// 疑似入睡，允许进入干预窗口
    case suspectedAsleep(at: Date)
    /// 用户手动跳过等待，立即进入干预窗口
    case manualOverride(at: Date)
}

public enum OnsetReason: String, Codable, Sendable {
    case insufficientData        // 授权缺失或数据不足
    case baselineNotReady        // 7 夜基线未建立
    case activityNotLow          // 活动量未低于基线阈值
    case heartRateNotDropped     // 心率未低于基线区间
    case respiratoryNotDropped   // 呼吸率未下降
}

/// 质量研判状态机的五态。
public enum QualityState: String, Codable, Sendable {
    case standby        // 待机：等待入睡
    case opening        // 开启中：渐入播放
    case running        // 运行中：正常输出
    case closing        // 关闭中：渐出播放
    case cooldown       // 冷却期：本次窗口结束，等待下一窗口
}

/// 触发状态迁移的原因，用于可解释性与日志。
public enum QualityEvent: Equatable, Sendable, Codable {
    case onsetDetected
    case stable           // 持续稳定
    case suspectedAwake   // 疑似觉醒
    case clearAwake       // 明显觉醒
    case windowExpired    // 干预窗口结束
    case insufficientData // 数据不足
    case userStopped
    case doseCapReached   // 剂量硬上限触发
}

/// 状态机的一次迁移记录。
public struct StateTransition: Codable, Equatable, Sendable {
    public let from: QualityState
    public let to: QualityState
    public let event: QualityEvent
    public let at: Date
}

// MARK: - 剂量约束

/// 剂量硬上限：任何软开关不得突破。
public struct DoseLimits: Codable, Equatable, Sendable {
    /// 单次干预最长 45 分钟
    public var maxSingleSessionMinutes: Int = 45
    /// 全夜累计最长 4 小时
    public var maxNightlyMinutes: Int = 240
    /// 渐入时长（秒）区间
    public var fadeInRange: ClosedRange<Double> = 10...20
    /// 渐出时长（秒）区间
    public var fadeOutRange: ClosedRange<Double> = 20...30
    /// 干预窗口：疑似入睡后 0–90 分钟
    public var interventionWindow: ClosedRange<Int> = 0...90

    public init() {}
}

// MARK: - 音频

/// 音频输出指令（由状态机下发给音频层）。
public struct AudioCommand: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case fadeIn(duration: Double, gain: Float)
        case fadeOut(duration: Double)
        case stop
        case hold(gain: Float)
    }
    public let action: Action
    public init(action: Action) { self.action = action }
}

/// 音频引擎协议（真实实现与测试替身共用）。
public protocol AudioOutputEngine: AnyObject {
    /// 当前是否正在输出
    var isRunning: Bool { get }
    /// 执行音频指令
    func execute(_ command: AudioCommand) throws
    /// 停止并释放
    func stop()
}

// MARK: - 本地存储

/// 本地加密存储接口（Core Data 实现，测试用内存实现）。
public protocol SleepDataStore: AnyObject {
    func saveNight(_ record: NightRecord) throws
    func loadNights() throws -> [NightRecord]
    func deleteNight(id: UUID) throws
    func deleteAll() throws
    func exportAll() throws -> Data
}

/// 一夜的完整记录。
public struct NightRecord: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public var nightStart: Date
    public var nightEnd: Date
    public var baseline: BaselineParameters?
    public var transitions: [StateTransition]
    /// 本夜实际输出总分钟数
    public var deliveredMinutes: Int
    /// 用户主观评分 1–5
    public var subjectiveScore: Int?
    public var createdAt: Date

    public init(id: UUID = UUID(),
                nightStart: Date,
                nightEnd: Date,
                baseline: BaselineParameters? = nil,
                transitions: [StateTransition] = [],
                deliveredMinutes: Int = 0,
                subjectiveScore: Int? = nil,
                createdAt: Date = Date()) {
        self.id = id
        self.nightStart = nightStart
        self.nightEnd = nightEnd
        self.baseline = baseline
        self.transitions = transitions
        self.deliveredMinutes = deliveredMinutes
        self.subjectiveScore = subjectiveScore
        self.createdAt = createdAt
    }
}

// MARK: - 健康数据读取

/// HealthKit 只读封装协议。App 绝不写入健康数据。
public protocol HealthDataReading: AnyObject {
    /// 请求授权（逐项）。返回用户实际授予的集合。
    func requestAuthorization(for kinds: Set<DataKind>) async throws -> Set<DataKind>
    /// 读取一夜指标；缺失字段返回空数组而非报错
    func readNight(from start: Date, to end: Date, kinds: Set<DataKind>) async throws -> NightMetrics
    /// 撤回指定数据类别的授权
    func revokeAuthorization(for kinds: Set<DataKind>) async throws
}

// MARK: - 商业化

/// 内购商品标识（与 App Store Connect 的 SKU 对应）。
///
/// 方案A（仅中国大陆·聚焦）：4 SKU。
/// - 个人三档：买断 ¥45 / 月 ¥12 / 年 ¥98
/// - 家庭一档：原生家庭共享买断 ¥108（走 Apple 家庭共享机制，无邀请码）
/// - 已砍：家庭订阅 ¥30/¥238 邀请码弱校验档（方案A 取消）
public enum ProductID: String, CaseIterable, Sendable {
    case lifetimePersonal      // ¥45
    case monthlyPersonal       // ¥12
    case yearlyPersonal        // ¥98
    case lifetimeFamily        // ¥108（原生家庭共享）
}

/// 用户当前拥有的权益。
///
/// 方案A：家庭权益只来自原生家庭共享买断（lifetimeFamily），
/// 家庭成员上限以 Apple 原生共享机制为准（6 人），无本地邀请码台账。
public struct Entitlements: Equatable, Sendable {
    public var hasLifetime: Bool = false
    public var hasMonthly: Bool = false
    public var hasYearly: Bool = false
    public var familyMembers: Int = 0
    public var maxFamilyMembers: Int = 6   // Apple 原生家庭共享上限

    public init() {}

    /// 是否具备使用核心功能的权益。
    public var canUseCoreFeature: Bool { hasLifetime || hasMonthly || hasYearly }
    /// 是否为家庭版用户（原生家庭共享买断）。
    public var isFamilyPlan: Bool { familyMembers > 0 }
}

public protocol PurchaseManaging: AnyObject {
    func currentEntitlements() async -> Entitlements
    func purchase(_ product: ProductID) async throws -> Bool
    func restorePurchases() async throws -> Entitlements
}

// MARK: - 联网闸门

/// 任何联网动作必须先经过此闸门，由用户逐次确认。
public actor NetworkConsentGate {
    public struct Request: Sendable {
        public let purpose: String
        public let scopeDescription: String
        public init(purpose: String, scopeDescription: String) {
            self.purpose = purpose
            self.scopeDescription = scopeDescription
        }
    }

    private var pending: Request?
    private var granted = false

    public init() {}

    /// 提交请求，等待用户确认。返回是否获准。
    public func request(_ request: Request, confirm: @Sendable (Request) async -> Bool) async -> Bool {
        pending = request
        let ok = await confirm(request)
        pending = nil
        granted = ok
        return ok
    }
}
