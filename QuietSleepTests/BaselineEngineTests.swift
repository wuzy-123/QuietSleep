//
//  BaselineEngineTests.swift
//  QuietSleepTests — C1：7 夜个人基线计算单元测试
//
//  对应测试向量文档：docs/design/AlgorithmTestVectors.md
//  覆盖 TC-01 ~ TC-04（基线引擎部分）
//  参数冻结表：docs/design/algorithm-parameters-v1.md（P-01 ~ P-02）
//

import XCTest
@testable import QuietSleep

final class BaselineEngineTests: XCTestCase {

    // MARK: - 辅助构造

    /// 构造单夜的 NightMetrics，每类指标最多一个样本（落在夜窗口中点）。
    /// - Parameters:
    ///   - day: 夜序号（1 起），用于生成不重叠的夜窗口。
    ///   - heartRate / activity / respiratoryRate: 该夜各指标的代表值；nil 表示该夜该指标缺失。
    private func makeNight(day: Int,
                           heartRate: Double? = nil,
                           activity: Double? = nil,
                           respiratoryRate: Double? = nil) -> NightMetrics {
        let cal = Calendar.current
        let base = cal.date(byAdding: .day, value: day - 1, to: Date())!
        let start = cal.date(byAdding: .hour, value: 22, to: base)!
        let end = cal.date(byAdding: .hour, value: 6, to: base.addingTimeInterval(24 * 3600))!
        let mid = start.addingTimeInterval(4 * 3600) // 夜窗口中点
        return NightMetrics(
            nightStart: start,
            nightEnd: end,
            heartRate: heartRate.map { [TimedValue(date: mid, value: $0)] } ?? [],
            activity: activity.map { [TimedValue(date: mid, value: $0)] } ?? [],
            respiratoryRate: respiratoryRate.map { [TimedValue(date: mid, value: $0)] } ?? []
        )
    }

    /// 将 7 夜的 (heartRate, activity, respiratoryRate) 三元组数组转为 NightMetrics 数组。
    private func makeNights(_ triples: [(Double?, Double?, Double?)]) -> [NightMetrics] {
        triples.enumerated().map { day, triple in
            makeNight(day: day + 1,
                      heartRate: triple.0,
                      activity: triple.1,
                      respiratoryRate: triple.2)
        }
    }

    // MARK: - TC-01：正常 7 夜基线（心率维度）

    /// 7 夜完整数据，基线就绪；中位数与 MAD 计算正确。
    func test_baseline_sevenNights_normal() {
        // 输入：7 夜心率 [60, 62, 59, 61, 63, 60, 62]
        let nights = makeNights([
            (60, nil, nil), (62, nil, nil), (59, nil, nil),
            (61, nil, nil), (63, nil, nil), (60, nil, nil), (62, nil, nil)
        ])
        let engine = BaselineEngine(
            nights: nights,
            configuration: .init(trackedKinds: [.heartRate])
        )
        let report = engine.compute(computedAt: Date())

        // 排序后 [59, 60, 60, 61, 62, 62, 63]，中位数 = 61
        XCTAssertEqual(report.baselineParameters.restingHeartRate, 61, accuracy: 0.001)
        // 偏差排序 [0, 1, 1, 1, 1, 2, 2]，MAD = 1
        XCTAssertEqual(report.baselineParameters.restingHeartRateMAD, 1, accuracy: 0.001)
        XCTAssertEqual(report.baseline.nightCount, 7)
        XCTAssertTrue(report.isReady)
        XCTAssertEqual(report.remainingNights, 0)

        // 心率维度统计
        let hrStats = report.statistics[.heartRate]
        XCTAssertEqual(hrStats?.sampleCount, 7)
        XCTAssertEqual(hrStats?.median ?? -1, 61, accuracy: 0.001)
        XCTAssertEqual(hrStats?.mad ?? -1, 1, accuracy: 0.001)
        XCTAssertTrue(hrStats?.isAvailable ?? false)
    }

    // MARK: - TC-02：不足 7 夜基线

    /// 5 夜数据，基线不可用，还差 2 夜。
    func test_baseline_insufficientNights() {
        let nights = makeNights([
            (60, nil, nil), (62, nil, nil), (59, nil, nil),
            (61, nil, nil), (63, nil, nil)
        ])
        let engine = BaselineEngine(
            nights: nights,
            configuration: .init(trackedKinds: [.heartRate])
        )
        let report = engine.compute(computedAt: Date())

        XCTAssertEqual(report.baseline.nightCount, 5)
        XCTAssertFalse(report.isReady)
        XCTAssertEqual(report.remainingNights, 2)
        XCTAssertEqual(report.statistics[.heartRate]?.sampleCount, 5)
        XCTAssertFalse(report.statistics[.heartRate]?.isAvailable ?? true)
    }

    // MARK: - TC-03：缺失字段（心率维度不可用）

    /// 第 3 夜心率缺失，该维度样本数 6 < 7，标记不可用；活动量与呼吸率维度仍可用。
    func test_baseline_missingField() {
        let nights = makeNights([
            (60, 50, 15), (62, 48, 16), (nil, 52, 14),
            (61, 49, 15), (63, 47, 17), (60, 51, 15), (62, 48, 16)
        ])
        let engine = BaselineEngine(nights: nights) // 默认 trackedKinds = [.heartRate, .activity, .respiratoryRate]
        let report = engine.compute(computedAt: Date())

        // 心率维度：跳过第 3 夜，6 个样本
        let hrStats = report.statistics[.heartRate]
        XCTAssertEqual(hrStats?.sampleCount, 6)
        XCTAssertEqual(hrStats?.median ?? -1, 61, accuracy: 0.001)
        XCTAssertEqual(hrStats?.mad ?? -1, 1, accuracy: 0.001)
        XCTAssertFalse(hrStats?.isAvailable ?? true)
        XCTAssertEqual(hrStats?.remainingNights, 1)

        // 活动量维度：7 夜均有数据
        let actStats = report.statistics[.activity]
        XCTAssertEqual(actStats?.sampleCount, 7)
        XCTAssertEqual(actStats?.median ?? -1, 49, accuracy: 0.001)
        XCTAssertEqual(actStats?.mad ?? -1, 2, accuracy: 0.001)
        XCTAssertTrue(actStats?.isAvailable ?? false)

        // 呼吸率维度：7 夜均有数据
        let rrStats = report.statistics[.respiratoryRate]
        XCTAssertEqual(rrStats?.sampleCount, 7)
        XCTAssertTrue(rrStats?.isAvailable ?? false)

        // 整体基线就绪性：contributingNightCount = 7（第 3 夜仍贡献活动量与呼吸率）
        XCTAssertEqual(report.baseline.nightCount, 7)
        // 但入睡检测所需三维度未全部可用 → 语义上不可用于入睡检测
        XCTAssertFalse(report.isAvailable(for: [.heartRate, .activity, .respiratoryRate]))
    }

    // MARK: - TC-04：离群值处理

    /// 第 3 夜心率极端离群（1000），中位数与 MAD 仍稳健。
    func test_baseline_outlier() {
        let nights = makeNights([
            (60, nil, nil), (62, nil, nil), (1000, nil, nil),
            (61, nil, nil), (63, nil, nil), (60, nil, nil), (62, nil, nil)
        ])
        let engine = BaselineEngine(
            nights: nights,
            configuration: .init(trackedKinds: [.heartRate])
        )
        let report = engine.compute(computedAt: Date())

        // 排序 [60, 60, 61, 62, 62, 63, 1000]，中位数 = 62
        XCTAssertEqual(report.baselineParameters.restingHeartRate, 62, accuracy: 0.001)
        // 偏差排序 [0, 0, 1, 1, 2, 2, 938]，MAD = 1
        XCTAssertEqual(report.baselineParameters.restingHeartRateMAD, 1, accuracy: 0.001)
        XCTAssertEqual(report.baseline.nightCount, 7)
        XCTAssertTrue(report.isReady)
    }
}
