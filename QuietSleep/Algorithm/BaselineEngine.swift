//
//  BaselineEngine.swift
//  QuietSleep — C1：7 夜个人基线计算
//
//  设计约束（不可违反）：
//  1. 只使用「个人相对量」：中位数（median）+ MAD（中位绝对偏差）。
//     任何阈值都由用户自己的历史分布导出；本文件中不存在绝对医学阈值
//     （例如不会出现「心率 > 100 视为异常」这类判断）。
//  2. 有效夜数不足 7 夜时基线不可用（PersonalBaseline.isReady == false），
//     并对外报告还差几夜。
//  3. 某一夜某类指标缺失时，只跳过该夜的该类指标；剩余有效夜数不足时，
//     该维度标记为不可用，而不是崩溃或用默认值冒充真实数据。
//  4. 中位数偶数样本取中间两个值的算术平均；MAD = median(|x - median(x)|)。
//

import Foundation

// MARK: - 稳健统计工具

/// 中位数与 MAD 的唯一实现。
/// 基线计算与下游检测共用同一套口径，保证「基线」与「判定」使用同一定义。
public enum RobustStatistics {

    /// 中位数：偶数个样本取中间两个值的算术平均。
    /// - Parameter values: 样本集合，内部会剔除 NaN / 无穷值。
    /// - Returns: 中位数；输入为空或全部非有限值时返回 nil。
    public static func median(_ values: [Double]) -> Double? {
        let finite = values.filter { $0.isFinite }.sorted()
        guard !finite.isEmpty else { return nil }
        let count = finite.count
        if count % 2 == 1 {
            return finite[count / 2]
        }
        return (finite[count / 2 - 1] + finite[count / 2]) / 2.0
    }

    /// MAD（中位绝对偏差）：median(|x - center|)。
    /// - Parameters:
    ///   - values: 样本集合。
    ///   - center: 中心值，通常取同一批样本的中位数。
    /// - Returns: MAD；输入为空时返回 nil。
    public static func mad(_ values: [Double], about center: Double) -> Double? {
        let deviations = values.filter { $0.isFinite }.map { abs($0 - center) }
        return median(deviations)
    }
}

// MARK: - 单维度统计结果

/// 某一类指标在个人基线上的稳健统计量（全部为个人相对量）。
public struct MetricStatistics: Equatable, Sendable {
    /// 指标类别
    public let kind: DataKind
    /// 参与统计的有效夜数
    public let sampleCount: Int
    /// 各夜代表值的中位数
    public let median: Double
    /// 各夜代表值相对中位数的 MAD
    public let mad: Double
    /// 该维度可用所需的最少夜数
    public let requiredNightCount: Int

    public init(kind: DataKind,
                sampleCount: Int,
                median: Double,
                mad: Double,
                requiredNightCount: Int = PersonalBaseline.requiredNightCount) {
        self.kind = kind
        self.sampleCount = sampleCount
        self.median = median
        self.mad = mad
        self.requiredNightCount = requiredNightCount
    }

    /// 该维度是否达到可用门槛（有效夜数足够）。
    public var isAvailable: Bool { sampleCount >= requiredNightCount }

    /// 该维度距离可用还差几夜。
    public var remainingNights: Int { max(0, requiredNightCount - sampleCount) }

    /// 鲁棒下界：median - k * MAD。
    /// 该表达式只依赖用户自身分布，k 为无量纲的相对系数。
    public func lowerBound(madMultiplier: Double) -> Double {
        median - madMultiplier * mad
    }

    /// 鲁棒上界：median + k * MAD。
    public func upperBound(madMultiplier: Double) -> Double {
        median + madMultiplier * mad
    }
}

// MARK: - 基线报告

/// 基线计算结果：在契约的 `PersonalBaseline` 之外，附带各维度的可用性与缺口信息。
public struct BaselineReport: Equatable, Sendable {
    /// 契约规定的基线对象
    public let baseline: PersonalBaseline
    /// 各维度的稳健统计量
    public let statistics: [DataKind: MetricStatistics]
    /// 计算基线所需的最少夜数
    public let requiredNightCount: Int

    public init(baseline: PersonalBaseline,
                statistics: [DataKind: MetricStatistics],
                requiredNightCount: Int = PersonalBaseline.requiredNightCount) {
        self.baseline = baseline
        self.statistics = statistics
        self.requiredNightCount = requiredNightCount
    }

    /// 基线是否就绪（与契约 PersonalBaseline.isReady 一致）。
    public var isReady: Bool { baseline.isReady }

    /// 距离「整体基线可用」还差几夜。
    public var remainingNights: Int { max(0, requiredNightCount - baseline.nightCount) }

    /// 取某一维度的基线参数；该维度未被跟踪时返回 nil。
    public func parameters(for kind: DataKind) -> MetricStatistics? {
        statistics[kind]
    }

    /// 某一维度距离可用还差几夜。
    public func remainingNights(for kind: DataKind) -> Int {
        statistics[kind]?.remainingNights ?? requiredNightCount
    }

    /// 某一维度是否可用（有效夜数达标）。
    public func isAvailable(_ kind: DataKind) -> Bool {
        statistics[kind]?.isAvailable ?? false
    }

    /// 指定的一组维度是否全部可用。
    public func isAvailable(for kinds: [DataKind]) -> Bool {
        kinds.allSatisfy { isAvailable($0) }
    }

    /// 契约 BaselineParameters（供下游直接取用）。
    public var baselineParameters: BaselineParameters { baseline.baseline }
}

// MARK: - 基线引擎

/// 7 夜个人基线计算引擎。
///
/// 计算口径：
/// - 每夜代表值 = 该夜该类指标的分钟级序列的中位数（对离群点稳健）；
/// - 维度中位数 = 各夜代表值的中位数；
/// - 维度 MAD = 各夜代表值相对该中位数的 MAD。
public struct BaselineEngine: Sendable {

    /// 引擎配置。
    public struct Configuration: Sendable, Equatable {
        /// 参与基线统计的指标维度。
        public var trackedKinds: [DataKind]

        public init(trackedKinds: [DataKind] = [.heartRate, .activity, .respiratoryRate]) {
            self.trackedKinds = trackedKinds
        }
    }

    /// 参与计算的夜间数据
    public let nights: [NightMetrics]
    /// 计算配置
    public let configuration: Configuration

    public init(nights: [NightMetrics], configuration: Configuration = Configuration()) {
        self.nights = nights
        self.configuration = configuration
    }

    // MARK: 计算

    /// 计算个人基线。
    /// - Parameter computedAt: 基线计算时间，写入 PersonalBaseline.computedAt。
    /// - Returns: 基线报告（含各维度可用性与缺口夜数）。
    public func compute(computedAt: Date = Date()) -> BaselineReport {
        let orderedNights = nights.sorted { $0.nightStart < $1.nightStart }

        // 每类指标收集「各夜代表值」
        var nightRepresentatives: [DataKind: [Double]] = [:]
        // 至少贡献一类有效数据的夜数
        var contributingNightCount = 0

        for night in orderedNights {
            var contributed = false
            for kind in configuration.trackedKinds {
                guard let representative = nightRepresentative(for: kind, in: night) else { continue }
                nightRepresentatives[kind, default: []].append(representative)
                contributed = true
            }
            if contributed { contributingNightCount += 1 }
        }

        // 各维度统计量
        var statistics: [DataKind: MetricStatistics] = [:]
        for kind in configuration.trackedKinds {
            let samples = nightRepresentatives[kind] ?? []
            let center = RobustStatistics.median(samples) ?? 0
            let deviation = RobustStatistics.mad(samples, about: center) ?? 0
            statistics[kind] = MetricStatistics(kind: kind,
                                               sampleCount: samples.count,
                                               median: center,
                                               mad: deviation)
        }

        // 契约参数（不可用维度的数值仅作占位，下游必须先检查 isAvailable）
        let heart = statistics[.heartRate]
        let activity = statistics[.activity]
        let respiratory = statistics[.respiratoryRate]
        let parameters = BaselineParameters(
            restingHeartRate: heart?.median ?? 0,
            restingHeartRateMAD: heart?.mad ?? 0,
            medianActivity: activity?.median ?? 0,
            medianRespiratoryRate: respiratory?.median ?? 0,
            respiratoryRateMAD: respiratory?.mad ?? 0
        )

        let baseline = PersonalBaseline(baseline: parameters,
                                       nightCount: contributingNightCount,
                                       computedAt: computedAt)

        return BaselineReport(baseline: baseline, statistics: statistics)
    }

    /// 只取契约基线对象的便捷入口。
    public func computeBaseline(computedAt: Date = Date()) -> PersonalBaseline {
        compute(computedAt: computedAt).baseline
    }

    // MARK: - 内部

    /// 某一夜某一类指标的代表值：该夜该类样本的中位数。
    /// 该夜该类指标为空时返回 nil（调用方跳过该夜的该类指标）。
    private func nightRepresentative(for kind: DataKind, in night: NightMetrics) -> Double? {
        let samples: [TimedValue]
        switch kind {
        case .heartRate:       samples = night.heartRate
        case .activity:        samples = night.activity
        case .respiratoryRate: samples = night.respiratoryRate
        default:               return nil
        }
        guard !samples.isEmpty else { return nil }

        // 优先使用落在夜窗口内的样本；若夜窗口不可信（起止时间异常）或过滤后为空，
        // 退回使用该夜的全部样本，避免因时间戳异常把真实数据整体丢弃。
        var usable = samples
        if night.nightEnd > night.nightStart {
            let inside = samples.filter { $0.date >= night.nightStart && $0.date <= night.nightEnd }
            if !inside.isEmpty { usable = inside }
        }

        let values = usable.compactMap { $0.value.isFinite ? $0.value : nil }
        return RobustStatistics.median(values)
    }
}
