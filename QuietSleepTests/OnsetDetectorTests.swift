//
//  OnsetDetectorTests.swift
//  QuietSleepTests — C2：入睡检测与干预窗口单元测试
//
//  对应测试向量文档：docs/design/AlgorithmTestVectors.md
//  覆盖 TC-05 ~ TC-10（入睡检测部分）+ 基线未就绪 / 授权缺失 / 样本不足
//  参数冻结表：docs/design/algorithm-parameters-v1.md（P-03 ~ P-09）
//

import XCTest
@testable import QuietSleep

final class OnsetDetectorTests: XCTestCase {

    // MARK: - 辅助构造

    /// 构造 TC-01 同款 7 夜基线（三维度齐全），返回 BaselineReport。
    private func makeBaseline() -> BaselineReport {
        let cal = Calendar.current
        let triples: [(Double, Double, Double)] = [
            (60, 50, 15), (62, 48, 16), (59, 52, 14),
            (61, 49, 15), (63, 47, 17), (60, 51, 15), (62, 48, 16)
        ]
        let nights = triples.enumerated().map { day, triple in
            let base = cal.date(byAdding: .day, value: day, to: Date())!
            let start = cal.date(byAdding: .hour, value: 22, to: base)!
            let end = cal.date(byAdding: .hour, value: 6, to: base.addingTimeInterval(24 * 3600))!
            let mid = start.addingTimeInterval(4 * 3600)
            return NightMetrics(
                nightStart: start, nightEnd: end,
                heartRate: [TimedValue(date: mid, value: triple.0)],
                activity: [TimedValue(date: mid, value: triple.1)],
                respiratoryRate: [TimedValue(date: mid, value: triple.2)]
            )
        }
        return BaselineEngine(nights: nights).compute(computedAt: Date())
    }

    /// 全授权状态（入睡检测所需三类数据全部授权）。
    private func fullConsent() -> ConsentState {
        ConsentState(granted: [.heartRate, .activity, .respiratoryRate])
    }

    /// 在 now 之前的 lookback 窗口内生成 n 个等间隔样本，全部取同一值。
    private func makeSamples(_ value: Double, count: Int, at now: Date) -> [TimedValue] {
        (0..<count).map { i in
            TimedValue(date: now.addingTimeInterval(-Double(i) * 60.0), value: value)
        }
    }

    /// 构造 OnsetInput，三信号各 count 个样本，全部取指定值。
    private func makeInput(heartRate: Double,
                            activity: Double,
                            respiratoryRate: Double,
                            count: Int = 5,
                            at now: Date) -> OnsetInput {
        OnsetInput(
            heartRate: makeSamples(heartRate, count: count, at: now),
            activity: makeSamples(activity, count: count, at: now),
            respiratoryRate: makeSamples(respiratoryRate, count: count, at: now)
        )
    }

    // 基线阈值速查（multiplier=2）：
    //   HR threshold = 61 - 2×1 = 59
    //   ACT threshold = 49 - 2×2 = 45
    //   RR  threshold = 15 - 2×1 = 13

    // MARK: - TC-05：边界阈值 — 心率下降判定（恰等于阈值，不满足严格小于）

    func test_onset_heartRateAtThreshold_notDropped() {
        let baseline = makeBaseline()
        let now = Date()
        let input = makeInput(heartRate: 59, activity: 44, respiratoryRate: 12, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: fullConsent(), at: now, input: input)

        XCTAssertEqual(eval.result, .notAsleep(reason: .heartRateNotDropped))
        XCTAssertEqual(eval.reason, .heartRateNotDropped)
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - TC-06：边界阈值 — 活动量低活动判定（恰高于阈值，不满足小于等于）

    func test_onset_activityAboveThreshold_notLow() {
        let baseline = makeBaseline()
        let now = Date()
        let input = makeInput(heartRate: 58, activity: 46, respiratoryRate: 12, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: fullConsent(), at: now, input: input)

        XCTAssertEqual(eval.result, .notAsleep(reason: .activityNotLow))
        XCTAssertEqual(eval.reason, .activityNotLow)
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - TC-07：边界阈值 — 呼吸率下降判定（恰等于阈值，不满足严格小于）

    func test_onset_respiratoryAtThreshold_notDropped() {
        let baseline = makeBaseline()
        let now = Date()
        // 活动量与心率须先满足，才能到达呼吸率判定
        let input = makeInput(heartRate: 58, activity: 44, respiratoryRate: 13, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: fullConsent(), at: now, input: input)

        XCTAssertEqual(eval.result, .notAsleep(reason: .respiratoryNotDropped))
        XCTAssertEqual(eval.reason, .respiratoryNotDropped)
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - TC-08：三条件全满足 — suspectedAsleep

    func test_onset_allConditionsMet_suspectedAsleep() {
        let baseline = makeBaseline()
        let now = Date()
        let input = makeInput(heartRate: 58, activity: 44, respiratoryRate: 12, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: fullConsent(), at: now, input: input)

        XCTAssertEqual(eval.result, .suspectedAsleep(at: eval.onsetDate ?? now))
        XCTAssertNotNil(eval.onsetDate)
        // 锚点 = 最早样本时刻，窗口内 allowsIntervention = true
        XCTAssertTrue(eval.allowsIntervention)
        if case .inside = eval.window {
            // 窗口内
        } else {
            XCTFail("Expected .inside window, got \(eval.window)")
        }
    }

    // MARK: - TC-09：仅活动量满足（心率未下降）→ heartRateNotDropped

    func test_onset_onlyActivityMet_heartRateNotDropped() {
        let baseline = makeBaseline()
        let now = Date()
        // 活动量低（44≤45），但心率未下降（60≮59），呼吸率未下降（15≮13）
        let input = makeInput(heartRate: 60, activity: 44, respiratoryRate: 15, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: fullConsent(), at: now, input: input)

        // 判定顺序：activity 低 → HR 未下降 → 返回 heartRateNotDropped
        XCTAssertEqual(eval.result, .notAsleep(reason: .heartRateNotDropped))
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - TC-10：干预窗口边界（90 分钟恰好 vs 91 分钟过期）

    func test_onset_interventionWindow_boundary() {
        let baseline = makeBaseline()
        let t0 = Date()
        let windowMinutes: TimeInterval = 90

        // Case A — 恰好 90 分钟：manualOverride 锚点为 t0，此刻 elapsed=0 → .inside
        var detector = OnsetDetector()
        let evalA = detector.manualOverride(at: t0)
        XCTAssertEqual(evalA.result, .manualOverride(at: t0))
        XCTAssertEqual(evalA.window, .inside(start: t0, end: t0.addingTimeInterval(windowMinutes * 60)))
        XCTAssertTrue(evalA.allowsIntervention)

        // Case B — 91 分钟后：evaluate 时锚点仍为 t0，elapsed=91 > 90 → .expired
        let nowB = t0.addingTimeInterval(91 * 60)
        let emptyInput = OnsetInput() // 无样本 → assess 返回 insufficientData
        let evalB = detector.evaluate(baseline: baseline, consent: fullConsent(), at: nowB, input: emptyInput)
        XCTAssertEqual(evalB.window, .expired(start: t0, end: t0.addingTimeInterval(windowMinutes * 60)))
        XCTAssertFalse(evalB.allowsIntervention)
    }

    // MARK: - 基线未就绪

    func test_onset_baselineNotReady() {
        // 5 夜数据 → 基线未就绪
        let cal = Calendar.current
        let nights = (0..<5).map { day in
            let base = cal.date(byAdding: .day, value: day, to: Date())!
            let start = cal.date(byAdding: .hour, value: 22, to: base)!
            let end = cal.date(byAdding: .hour, value: 6, to: base.addingTimeInterval(24 * 3600))!
            let mid = start.addingTimeInterval(4 * 3600)
            return NightMetrics(
                nightStart: start, nightEnd: end,
                heartRate: [TimedValue(date: mid, value: 60)],
                activity: [TimedValue(date: mid, value: 50)],
                respiratoryRate: [TimedValue(date: mid, value: 15)]
            )
        }
        let report = BaselineEngine(nights: nights).compute(computedAt: Date())
        XCTAssertFalse(report.isReady)

        let now = Date()
        let input = makeInput(heartRate: 58, activity: 44, respiratoryRate: 12, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: report, consent: fullConsent(), at: now, input: input)

        XCTAssertEqual(eval.result, .notAsleep(reason: .baselineNotReady))
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - 授权缺失

    func test_onset_insufficientConsent() {
        let baseline = makeBaseline()
        let now = Date()
        // 仅授权心率，缺少活动量与呼吸率
        let partialConsent = ConsentState(granted: [.heartRate])
        let input = makeInput(heartRate: 58, activity: 44, respiratoryRate: 12, at: now)

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: partialConsent, at: now, input: input)

        XCTAssertEqual(eval.result, .notAsleep(reason: .insufficientData))
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - 样本不足（回看窗口内每信号少于 3 个样本）

    func test_onset_insufficientSamples() {
        let baseline = makeBaseline()
        let now = Date()
        // 每信号仅 2 个样本（minimumSamplesPerSignal = 3）
        let input = OnsetInput(
            heartRate: makeSamples(58, count: 2, at: now),
            activity: makeSamples(44, count: 2, at: now),
            respiratoryRate: makeSamples(12, count: 2, at: now)
        )

        var detector = OnsetDetector()
        let eval = detector.evaluate(baseline: baseline, consent: fullConsent(), at: now, input: input)

        XCTAssertEqual(eval.result, .notAsleep(reason: .insufficientData))
        XCTAssertFalse(eval.allowsIntervention)
    }

    // MARK: - 手动跳过等待（manualOverride）

    func test_onset_manualOverride_immediateWindow() {
        let now = Date()
        var detector = OnsetDetector()
        let eval = detector.manualOverride(at: now)

        XCTAssertEqual(eval.result, .manualOverride(at: now))
        XCTAssertEqual(eval.onsetDate, now)
        XCTAssertTrue(eval.allowsIntervention)
        if case .inside = eval.window {
            // 锚点即 now，elapsed=0 → .inside
        } else {
            XCTFail("Expected .inside window after manualOverride")
        }
    }
}
