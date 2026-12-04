//
//  DoseControllerTests.swift
//  QuietSleepTests — C4：剂量硬上限与包络单元测试
//
//  对应测试向量文档：docs/design/StateMachineTestVectors.md
//  覆盖 DC-01 ~ DC-03 + 软开关不得突破硬上限 + 到限自动关闭
//  参数冻结表：docs/design/algorithm-parameters-v1.md（P-10 ~ P-13, P-17 ~ P-18）
//

import XCTest
@testable import QuietSleep

final class DoseControllerTests: XCTestCase {

    private let t0 = Date()

    private func minute(_ n: Int) -> Date {
        t0.addingTimeInterval(Double(n) * 60.0)
    }

    // MARK: - DC-01：单次剂量上限 45 分钟

    /// 连续 recordMinutes(1) 45 次不触限，第 46 次触限返回 true。
    func test_dose_singleSessionCap_45min() {
        let controller = DoseController()
        XCTAssertTrue(controller.tryStartSession(at: minute(0)))

        // 前 45 次：每次 +1 分钟，不触限
        for i in 1...45 {
            let reached = controller.recordMinutes(1, at: minute(i))
            XCTAssertFalse(reached, "第 \(i) 次不应触限")
        }
        XCTAssertEqual(controller.sessionMinutes, 45)
        XCTAssertEqual(controller.nightlyTotalMinutes, 45)

        // 第 46 次：45+1 > 45 → 触限
        let reached = controller.recordMinutes(1, at: minute(46))
        XCTAssertTrue(reached, "第 46 次应触限")
        XCTAssertEqual(controller.sessionMinutes, 45) // capped = 0，不增
    }

    // MARK: - DC-02：全夜剂量上限 240 分钟

    /// 使用放宽单次上限的自定义 limits，使全夜上限先触发；第 240 次 recordMinutes 返回 true。
    func test_dose_nightlyCap_240min() {
        // 单次上限设为 300（高于全夜 240），使全夜上限先触发
        let limits = DoseLimits(maxSingleSessionMinutes: 300, maxNightlyMinutes: 240)
        let controller = DoseController(limits: limits)
        XCTAssertTrue(controller.tryStartSession(at: minute(0)))

        // 前 239 次：每次 +1 分钟，不触限
        for i in 1...239 {
            let reached = controller.recordMinutes(1, at: minute(i))
            XCTAssertFalse(reached, "第 \(i) 次不应触限")
        }
        XCTAssertEqual(controller.nightlyTotalMinutes, 239)

        // 第 240 次：nightlyTotal 达到 240 → 触限
        let reached = controller.recordMinutes(1, at: minute(240))
        XCTAssertTrue(reached, "第 240 次应触限")
        XCTAssertEqual(controller.nightlyTotalMinutes, 240)
    }

    // MARK: - DC-03：渐入渐出包络

    /// fadeInGain / fadeOutGain 边界值与 clamp 行为。
    func test_dose_fadeEnvelope() {
        let controller = DoseController() // 默认 fadeIn=15, fadeOut=25

        // 渐入增益 gain = clamp(elapsed / 15, 0, 1)
        XCTAssertEqual(controller.fadeInGain(elapsedSeconds: 0), 0.0, accuracy: 0.001)
        XCTAssertEqual(controller.fadeInGain(elapsedSeconds: 5), 0.333, accuracy: 0.01)
        XCTAssertEqual(controller.fadeInGain(elapsedSeconds: 10), 0.667, accuracy: 0.01)
        XCTAssertEqual(controller.fadeInGain(elapsedSeconds: 15), 1.0, accuracy: 0.001)
        XCTAssertEqual(controller.fadeInGain(elapsedSeconds: 20), 1.0, accuracy: 0.001) // 超范围 clamp
        XCTAssertEqual(controller.fadeInGain(elapsedSeconds: 30), 1.0, accuracy: 0.001)

        // 渐出增益 gain = clamp((1 - elapsed) / 25, 0, 1)
        XCTAssertEqual(controller.fadeOutGain(elapsedSeconds: 0), 0.04, accuracy: 0.001)
        XCTAssertEqual(controller.fadeOutGain(elapsedSeconds: 15), 0.4, accuracy: 0.01)
        XCTAssertEqual(controller.fadeOutGain(elapsedSeconds: 20), 0.2, accuracy: 0.01)
        XCTAssertEqual(controller.fadeOutGain(elapsedSeconds: 25), 0.0, accuracy: 0.001)
        XCTAssertEqual(controller.fadeOutGain(elapsedSeconds: 30), 0.0, accuracy: 0.001) // 负值 clamp
        XCTAssertEqual(controller.fadeOutGain(elapsedSeconds: 60), 0.0, accuracy: 0.001)
    }

    // MARK: - 软开关不得突破硬上限

    /// 单次上限触发后 sessionStart 非空，后续 tryStartSession 被拒。
    func test_dose_softSwitchCannotBreakHardCap() {
        let controller = DoseController()
        XCTAssertTrue(controller.tryStartSession(at: minute(0)))

        // 记录 45 分钟 → 单次触限
        for i in 1...45 {
            controller.recordMinutes(1, at: minute(i))
        }
        let reached = controller.recordMinutes(1, at: minute(46))
        XCTAssertTrue(reached)

        // 单次上限触发后 sessionStart 非空，tryStartSession 被拒
        XCTAssertFalse(controller.tryStartSession(at: minute(47)))
        XCTAssertEqual(controller.sessionMinutes, 45) // 不会突破 45
    }

    // MARK: - 到限自动关闭（回调触发）

    /// 单次到限触发 onDoseCapReached 回调。
    func test_dose_capReached_callbackFired() {
        let controller = DoseController()
        var callbackFired = false
        controller.onDoseCapReached = { _ in
            callbackFired = true
        }

        XCTAssertTrue(controller.tryStartSession(at: minute(0)))
        for i in 1...45 {
            controller.recordMinutes(1, at: minute(i))
        }
        // 第 46 次触限
        let reached = controller.recordMinutes(1, at: minute(46))
        XCTAssertTrue(reached)
        XCTAssertTrue(callbackFired, "onDoseCapReached 回调应触发")
    }

    // MARK: - startNewNight 重置累计

    /// startNewNight 后全夜累计与会话均重置。
    func test_dose_startNewNight_resetsAccumulation() {
        let controller = DoseController()
        XCTAssertTrue(controller.tryStartSession(at: minute(0)))
        for i in 1...45 {
            controller.recordMinutes(1, at: minute(i))
        }
        controller.recordMinutes(1, at: minute(46)) // 触限
        XCTAssertEqual(controller.nightlyTotalMinutes, 45)

        // 开始新夜 → 重置
        controller.startNewNight(at: minute(60))
        XCTAssertEqual(controller.nightlyTotalMinutes, 0)
        XCTAssertEqual(controller.sessionMinutes, 0)
    }

    // MARK: - 未开启会话时 recordMinutes 返回 false

    /// 未调用 tryStartSession 时 recordMinutes 直接返回 false。
    func test_dose_recordMinutes_noSession_returnsFalse() {
        let controller = DoseController()
        let reached = controller.recordMinutes(1, at: minute(0))
        XCTAssertFalse(reached)
    }

    // MARK: - 全夜上限触发后 sessionStart 置 nil

    /// 全夜上限触发后 sessionStart 置 nil，允许（理论上）下一夜重新开始。
    func test_dose_nightlyCap_resetsSessionStart() {
        let limits = DoseLimits(maxSingleSessionMinutes: 300, maxNightlyMinutes: 240)
        let controller = DoseController(limits: limits)
        XCTAssertTrue(controller.tryStartSession(at: minute(0)))
        for i in 1...240 {
            controller.recordMinutes(1, at: minute(i))
        }
        // 第 240 次触限，sessionStart 应被置 nil
        // 验证方式：再次 tryStartSession 应成功（sessionStart == nil）
        XCTAssertTrue(controller.tryStartSession(at: minute(241)))
    }
}
