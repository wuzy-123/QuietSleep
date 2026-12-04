//
//  OnsetDetector.swift
//  QuietSleep — C2：入睡检测与干预窗口
//
//  判定模型（三条同时成立才算「疑似入睡」）：
//    1. 低活动   ：当前活动量中位数 ≤ 个人活动量中位数 − k_act × MAD
//    2. 心率下降 ：当前心率中位数   < 个人静息心率中位数 − k_hr  × MAD
//    3. 呼吸率下降：当前呼吸率中位数 < 个人呼吸率中位数 − k_rr  × MAD
//
//  全部为「个人相对量」：阈值只由用户自己的中位数与 MAD 导出，
//  不存在任何绝对医学阈值（例如不会出现「心率 < 50 视为入睡」这类判断）。
//
//  缺失数据策略：
//  - 基线未建立          → .notAsleep(reason: .baselineNotReady)
//  - 授权缺失 / 样本不足 → .notAsleep(reason: .insufficientData)
//  绝不用默认值冒充真实数据。
//
//  干预窗口：
//  疑似入睡后 0–90 分钟（DoseLimits.interventionWindow）内才允许输出干预；
//  窗口外一律不允许（allowsIntervention == false）。
//

import Foundation

// MARK: - 输入

/// 一次入睡检测所需的分钟级原始序列快照。
public struct OnsetInput: Sendable {
    /// 分钟级心率序列
    public var heartRate: [TimedValue]
    /// 分钟级活动量序列
    public var activity: [TimedValue]
    /// 分钟级呼吸率序列
    public var respiratoryRate: [TimedValue]

    public init(heartRate: [TimedValue] = [],
                activity: [TimedValue] = [],
                respiratoryRate: [TimedValue] = []) {
        self.heartRate = heartRate
        self.activity = activity
        self.respiratoryRate = respiratoryRate
    }
}

// MARK: - 干预窗口状态

/// 干预窗口状态（相对疑似入睡锚点）。
public enum InterventionWindowState: Equatable, Sendable {
    /// 尚未出现疑似入睡锚点
    case notStarted
    /// 处于 0–90 分钟窗口内
    case inside(start: Date, end: Date)
    /// 已超出窗口
    case expired(start: Date, end: Date)
}

// MARK: - 快照（可解释性）

/// 一次评估时各信号的实际取值、阈值与样本数，便于日志与人工复核。
public struct OnsetSnapshot: Equatable, Sendable {
    public var heartRateCurrent: Double
    public var heartRateThreshold: Double
    public var heartRateSamples: Int
    public var activityCurrent: Double
    public var activityThreshold: Double
    public var activitySamples: Int
    public var respiratoryCurrent: Double
    public var respiratoryThreshold: Double
    public var respiratorySamples: Int

    public init(heartRateCurrent: Double, heartRateThreshold: Double, heartRateSamples: Int,
                activityCurrent: Double, activityThreshold: Double, activitySamples: Int,
                respiratoryCurrent: Double, respiratoryThreshold: Double, respiratorySamples: Int) {
        self.heartRateCurrent = heartRateCurrent
        self.heartRateThreshold = heartRateThreshold
        self.heartRateSamples = heartRateSamples
        self.activityCurrent = activityCurrent
        self.activityThreshold = activityThreshold
        self.activitySamples = activitySamples
        self.respiratoryCurrent = respiratoryCurrent
        self.respiratoryThreshold = respiratoryThreshold
        self.respiratorySamples = respiratorySamples
    }
}

// MARK: - 评估结果

/// 入睡检测的一次完整评估结果。
public struct OnsetEvaluation: Equatable, Sendable {
    /// 契约级结论
    public let result: OnsetDetectionResult
    /// 疑似入睡锚点（疑似入睡 / 手动跳过时给出）
    public let onsetDate: Date?
    /// 干预窗口状态
    public let window: InterventionWindowState
    /// 各信号取值与阈值
    public let snapshot: OnsetSnapshot?

    public init(result: OnsetDetectionResult,
                onsetDate: Date? = nil,
                window: InterventionWindowState = .notStarted,
                snapshot: OnsetSnapshot? = nil) {
        self.result = result
        self.onsetDate = onsetDate
        self.window = window
        self.snapshot = snapshot
    }

    /// 未满足入睡条件时的原因（满足时为 nil）。
    public var reason: OnsetReason? {
        if case let .notAsleep(reason) = result { return reason }
        return nil
    }

    /// 是否允许输出干预。
    /// 必须同时满足：当前判定为疑似入睡 / 手动跳过，且处于干预窗口内。
    public var allowsIntervention: Bool {
        guard case .inside = window else { return false }
        switch result {
        case .suspectedAsleep(_), .manualOverride(_): return true
        case .notAsleep(_): return false
        }
    }
}

// MARK: - 检测器

/// 入睡检测器。
///
/// 使用方式：调用方以 `var` 持有本类型，调用 `evaluate(...)` 得到带窗口门控的结果。
/// 本类型为值类型且非线程安全（内部无锁），应在单一执行上下文内使用。
public struct OnsetDetector: Sendable {

    /// 检测器配置。所有阈值都是「个人相对量」的乘子，不含绝对医学阈值。
    public struct Configuration: Sendable, Equatable {
        /// 心率下降判定的 MAD 倍数
        public var heartRateMADMultiplier: Double
        /// 呼吸率下降判定的 MAD 倍数
        public var respiratoryRateMADMultiplier: Double
        /// 活动量下降判定的 MAD 倍数
        public var activityMADMultiplier: Double
        /// MAD 的相对下限比例（占个人中位数的比例）。
        /// 用于防止 MAD 退化为 0 时鲁棒区间过窄导致永远无法触发；
        /// 仍然只按个人自身中位数的比例放大，不引入绝对阈值。
        public var relativeMADFloorRatio: Double
        /// 回看窗口长度（分钟）：只使用 `now` 之前该窗口内的样本
        public var lookbackMinutes: Int
        /// 每个信号在回看窗口内所需的最少样本数
        public var minimumSamplesPerSignal: Int
        /// 干预窗口（疑似入睡后的分钟数区间），默认取 DoseLimits.interventionWindow（0–90）
        public var interventionWindowMinutes: ClosedRange<Int>

        public init(heartRateMADMultiplier: Double = 2.0,
                    respiratoryRateMADMultiplier: Double = 2.0,
                    activityMADMultiplier: Double = 2.0,
                    relativeMADFloorRatio: Double = 0.01,
                    lookbackMinutes: Int = 10,
                    minimumSamplesPerSignal: Int = 3,
                    interventionWindowMinutes: ClosedRange<Int> = DoseLimits().interventionWindow) {
            self.heartRateMADMultiplier = heartRateMADMultiplier
            self.respiratoryRateMADMultiplier = respiratoryRateMADMultiplier
            self.activityMADMultiplier = activityMADMultiplier
            self.relativeMADFloorRatio = relativeMADFloorRatio
            self.lookbackMinutes = lookbackMinutes
            self.minimumSamplesPerSignal = minimumSamplesPerSignal
            self.interventionWindowMinutes = interventionWindowMinutes
        }
    }

    /// 配置
    public var configuration: Configuration
    /// 疑似入睡锚点：首次判定疑似入睡的时刻。窗口以其为起点计算。
    public private(set) var suspectedOnsetDate: Date?

    public init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
        self.suspectedOnsetDate = nil
    }

    /// 清除疑似入睡锚点（新一轮入睡前由状态机调用）。
    public mutating func reset() {
        suspectedOnsetDate = nil
    }

    // MARK: 有状态评估（推荐下游使用）

    /// 结合干预窗口的评估。
    /// - Parameters:
    ///   - baseline: 个人基线（C1 产出）。
    ///   - consent: 分层授权状态。
    ///   - now: 当前时刻。
    ///   - input: 分钟级原始序列。
    /// - Returns: 评估结果，含干预窗口与是否允许输出。
    public mutating func evaluate(baseline: BaselineReport,
                                  consent: ConsentState,
                                  at now: Date,
                                  input: OnsetInput) -> OnsetEvaluation {
        let assessment = assess(baseline: baseline, consent: consent, now: now, input: input)

        switch assessment.result {
        case .suspectedAsleep(_):
            // 锚点一经确立不再后移，保证干预窗口不会被「续期」
            if suspectedOnsetDate == nil {
                suspectedOnsetDate = assessment.evidenceStart
            }
            let anchor = suspectedOnsetDate ?? now
            return OnsetEvaluation(result: .suspectedAsleep(at: anchor),
                                   onsetDate: anchor,
                                   window: windowState(onset: anchor, now: now),
                                   snapshot: assessment.snapshot)

        case .notAsleep(_):
            let window: InterventionWindowState
            if let anchor = suspectedOnsetDate {
                window = windowState(onset: anchor, now: now)
            } else {
                window = .notStarted
            }
            return OnsetEvaluation(result: assessment.result,
                                   onsetDate: suspectedOnsetDate,
                                   window: window,
                                   snapshot: assessment.snapshot)

        case .manualOverride(_):
            return OnsetEvaluation(result: assessment.result,
                                   onsetDate: nil,
                                   window: .notStarted,
                                   snapshot: assessment.snapshot)
        }
    }

    // MARK: 无状态评估

    /// 仅依据当前数据与基线判断此刻是否满足入睡三条件，不涉及窗口门控。
    public func detect(baseline: BaselineReport,
                       consent: ConsentState,
                       at now: Date,
                       input: OnsetInput) -> OnsetEvaluation {
        let assessment = assess(baseline: baseline, consent: consent, now: now, input: input)
        switch assessment.result {
        case .suspectedAsleep:
            let anchor = assessment.evidenceStart
            return OnsetEvaluation(result: .suspectedAsleep(at: anchor),
                                   onsetDate: anchor,
                                   window: windowState(onset: anchor, now: now),
                                   snapshot: assessment.snapshot)
        case .notAsleep(_), .manualOverride(_):
            return OnsetEvaluation(result: assessment.result,
                                   onsetDate: nil,
                                   window: .notStarted,
                                   snapshot: assessment.snapshot)
        }
    }

    // MARK: 手动跳过等待

    /// 用户手动跳过等待，立即进入干预窗口。
    /// 不依赖任何健康数据，也不伪造检测结论；锚点即从此刻开始计时。
    public mutating func manualOverride(at now: Date) -> OnsetEvaluation {
        suspectedOnsetDate = now
        return OnsetEvaluation(result: .manualOverride(at: now),
                               onsetDate: now,
                               window: windowState(onset: now, now: now),
                               snapshot: nil)
    }

    // MARK: - 内部

    private struct Assessment {
        var result: OnsetDetectionResult
        var evidenceStart: Date
        var snapshot: OnsetSnapshot?
    }

    private func assess(baseline: BaselineReport,
                        consent: ConsentState,
                        now: Date,
                        input: OnsetInput) -> Assessment {
        // 1) 基线未建立
        guard baseline.isReady else {
            return Assessment(result: .notAsleep(reason: .baselineNotReady),
                              evidenceStart: now,
                              snapshot: nil)
        }

        // 2) 授权缺失（入睡检测依赖的三类数据必须全部授权）
        guard consent.onsetDetectionReady else {
            return Assessment(result: .notAsleep(reason: .insufficientData),
                              evidenceStart: now,
                              snapshot: nil)
        }

        // 3) 基线中任一必需维度不可用（例如该类指标的有效夜数不足）
        let requiredKinds: [DataKind] = [.activity, .heartRate, .respiratoryRate]
        guard baseline.isAvailable(for: requiredKinds) else {
            return Assessment(result: .notAsleep(reason: .insufficientData),
                              evidenceStart: now,
                              snapshot: nil)
        }

        guard let heartStats = baseline.statistics[.heartRate],
              let activityStats = baseline.statistics[.activity],
              let respiratoryStats = baseline.statistics[.respiratoryRate] else {
            return Assessment(result: .notAsleep(reason: .insufficientData),
                              evidenceStart: now,
                              snapshot: nil)
        }

        // 4) 清洗样本：丢弃非有限值与晚于 now 的样本（时钟漂移/未来数据），并按时间升序排列
        let windowStart = now.addingTimeInterval(-Double(configuration.lookbackMinutes) * 60)
        let heartSamples = cleaned(input.heartRate, now: now).filter { $0.date >= windowStart }
        let activitySamples = cleaned(input.activity, now: now).filter { $0.date >= windowStart }
        let respiratorySamples = cleaned(input.respiratoryRate, now: now).filter { $0.date >= windowStart }

        // 5) 样本量不足
        let minimum = configuration.minimumSamplesPerSignal
        guard heartSamples.count >= minimum,
              activitySamples.count >= minimum,
              respiratorySamples.count >= minimum else {
            return Assessment(result: .notAsleep(reason: .insufficientData),
                              evidenceStart: now,
                              snapshot: nil)
        }

        // 6) 当前值：窗口内样本的中位数（对离群点稳健）
        guard let heartCurrent = RobustStatistics.median(heartSamples.map(\.value)),
              let activityCurrent = RobustStatistics.median(activitySamples.map(\.value)),
              let respiratoryCurrent = RobustStatistics.median(respiratorySamples.map(\.value)) else {
            return Assessment(result: .notAsleep(reason: .insufficientData),
                              evidenceStart: now,
                              snapshot: nil)
        }

        // 7) 阈值：全部由个人中位数与 MAD 导出
        let heartThreshold = heartStats.median
            - configuration.heartRateMADMultiplier * effectiveMAD(heartStats)
        let respiratoryThreshold = respiratoryStats.median
            - configuration.respiratoryRateMADMultiplier * effectiveMAD(respiratoryStats)
        let activityThreshold = activityStats.median
            - configuration.activityMADMultiplier * effectiveMAD(activityStats)

        let snapshot = OnsetSnapshot(heartRateCurrent: heartCurrent,
                                     heartRateThreshold: heartThreshold,
                                     heartRateSamples: heartSamples.count,
                                     activityCurrent: activityCurrent,
                                     activityThreshold: activityThreshold,
                                     activitySamples: activitySamples.count,
                                     respiratoryCurrent: respiratoryCurrent,
                                     respiratoryThreshold: respiratoryThreshold,
                                     respiratorySamples: respiratorySamples.count)

        // 8) 三条判定
        let heartRateDropped = heartCurrent < heartThreshold
        let respiratoryRateDropped = respiratoryCurrent < respiratoryThreshold
        let activityIsLow = activityCurrent <= activityThreshold

        // 证据起点：三个信号同时有数据的最早时刻，作为疑似入睡锚点的保守下界
        let evidenceStart = max(max(heartSamples.first?.date ?? now,
                                    activitySamples.first?.date ?? now),
                                respiratorySamples.first?.date ?? now)

        if !activityIsLow {
            return Assessment(result: .notAsleep(reason: .activityNotLow),
                              evidenceStart: evidenceStart,
                              snapshot: snapshot)
        }
        if !heartRateDropped {
            return Assessment(result: .notAsleep(reason: .heartRateNotDropped),
                              evidenceStart: evidenceStart,
                              snapshot: snapshot)
        }
        if !respiratoryRateDropped {
            return Assessment(result: .notAsleep(reason: .respiratoryNotDropped),
                              evidenceStart: evidenceStart,
                              snapshot: snapshot)
        }

        return Assessment(result: .suspectedAsleep(at: evidenceStart),
                          evidenceStart: evidenceStart,
                          snapshot: snapshot)
    }

    /// 有效 MAD：至少按个人中位数的固定比例取一个下限，避免 MAD 退化为 0。
    private func effectiveMAD(_ stats: MetricStatistics) -> Double {
        max(stats.mad, abs(stats.median) * configuration.relativeMADFloorRatio)
    }

    /// 样本清洗：剔除非法值与未来时间戳，并按时间升序排列（处理乱序输入）。
    private func cleaned(_ samples: [TimedValue], now: Date) -> [TimedValue] {
        samples
            .filter { $0.value.isFinite && $0.date <= now }
            .sorted { $0.date < $1.date }
    }

    /// 计算干预窗口状态。
    private func windowState(onset: Date, now: Date) -> InterventionWindowState {
        let range = configuration.interventionWindowMinutes
        let end = onset.addingTimeInterval(Double(range.upperBound) * 60)
        let elapsedMinutes = now.timeIntervalSince(onset) / 60.0
        if elapsedMinutes < Double(range.lowerBound) {
            return .notStarted
        }
        if elapsedMinutes > Double(range.upperBound) {
            return .expired(start: onset, end: end)
        }
        return .inside(start: onset, end: end)
    }
}
