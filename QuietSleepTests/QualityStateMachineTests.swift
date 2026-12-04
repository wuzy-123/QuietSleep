//
//  QualityStateMachineTests.swift
//  QuietSleepTests — C3：质量研判状态机单元测试
//
//  对应测试向量文档：docs/design/StateMachineTestVectors.md
//  覆盖 SM-01 ~ SM-14
//  参数冻结表：docs/design/algorithm-parameters-v1.md（P-14 ~ P-16）
//

import XCTest
@testable import QuietSleep

final class QualityStateMachineTests: XCTestCase {

    // MARK: - 辅助

    private let t0 = Date()

    private func minute(_ n: Int) -> Date {
        t0.addingTimeInterval(Double(n) * 60.0)
    }

    /// 默认配置：debounce=3, cooldown=5。
    private func makeMachine() -> QualityStateMachine {
        QualityStateMachine(configuration: .init(debounceMinutes: 3, cooldownMinutes: 5))
    }

    // MARK: - SM-01：standby→opening 防抖转换

    func test_stateMachine_standbyToOpening_debounce() {
        var sm = makeMachine()
        XCTAssertTrue(sm.userStart(at: minute(0)))
        sm.tick(at: minute(1)) // pending → 2
        sm.tick(at: minute(2)) // pending → 1
        XCTAssertEqual(sm.currentState, .standby) // 第 2 分钟仍未迁移
        sm.tick(at: minute(3)) // pending → 0 → 迁移
        XCTAssertEqual(sm.currentState, .opening)
        XCTAssertEqual(sm.eventLog, [.onsetDetected])
        XCTAssertEqual(sm.transitionLog.count, 1)
        XCTAssertEqual(sm.transitionLog.first?.from, .standby)
        XCTAssertEqual(sm.transitionLog.first?.to, .opening)
        XCTAssertEqual(sm.transitionLog.first?.event, .onsetDetected)
    }

    // MARK: - SM-02：opening→running 防抖转换

    func test_stateMachine_openingToRunning_debounce() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3)) // → opening
        XCTAssertEqual(sm.currentState, .opening)

        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5)) // pending → 2
        sm.tick(at: minute(6)) // pending → 1
        sm.tick(at: minute(7)) // pending → 0 → 迁移
        XCTAssertEqual(sm.currentState, .running)
        XCTAssertEqual(sm.eventLog, [.onsetDetected, .onsetDetected])
        XCTAssertEqual(sm.transitionLog.count, 2)
        XCTAssertEqual(sm.transitionLog.last?.from, .opening)
        XCTAssertEqual(sm.transitionLog.last?.to, .running)
    }

    // MARK: - SM-03：运行态-稳定事件序列

    func test_stateMachine_running_stableEvents() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        sm.processMinuteEvaluation(.stable, at: minute(8))
        sm.processMinuteEvaluation(.stable, at: minute(9))
        sm.processMinuteEvaluation(.stable, at: minute(10))

        XCTAssertEqual(sm.currentState, .running)
        XCTAssertEqual(sm.eventLog, [.onsetDetected, .onsetDetected, .stable, .stable, .stable])
        XCTAssertEqual(sm.transitionLog.count, 2) // 无新增迁移
    }

    // MARK: - SM-04：运行态-疑似觉醒

    func test_stateMachine_running_suspectedAwake() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        sm.processMinuteEvaluation(.suspectedAwake, at: minute(8))
        sm.processMinuteEvaluation(.stable, at: minute(9))

        XCTAssertEqual(sm.currentState, .running)
        XCTAssertEqual(sm.eventLog.last, .stable)
        XCTAssertEqual(sm.eventLog.secondToLast, .suspectedAwake)
    }

    // MARK: - SM-05：运行态-明显觉醒

    func test_stateMachine_running_clearAwake() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        sm.processMinuteEvaluation(.clearAwake, at: minute(8))
        sm.processMinuteEvaluation(.stable, at: minute(9))

        XCTAssertEqual(sm.currentState, .running)
        XCTAssertEqual(sm.eventLog.last, .stable)
        XCTAssertEqual(sm.eventLog.secondToLast, .clearAwake)
    }

    // MARK: - SM-06：窗口结束→关闭

    func test_stateMachine_windowExpired_toClosing() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        sm.processMinuteEvaluation(.windowExpired, at: minute(8))
        XCTAssertEqual(sm.currentState, .closing)
        XCTAssertEqual(sm.eventLog.last, .windowExpired)

        sm.tick(at: minute(9)) // closing 1 tick → cooldown
        XCTAssertEqual(sm.currentState, .cooldown)
        XCTAssertEqual(sm.cooldownRemainingMinutes, 5)
        XCTAssertEqual(sm.transitionLog.last?.from, .closing)
        XCTAssertEqual(sm.transitionLog.last?.to, .cooldown)
    }

    // MARK: - SM-07：剂量到限→关闭

    func test_stateMachine_doseCapReached_toClosing() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        sm.handleDoseCapReached(at: minute(8))
        XCTAssertEqual(sm.currentState, .closing)
        XCTAssertEqual(sm.eventLog.last, .doseCapReached)

        sm.tick(at: minute(9))
        XCTAssertEqual(sm.currentState, .cooldown)
        XCTAssertEqual(sm.transitionLog.last?.from, .closing)
        XCTAssertEqual(sm.transitionLog.last?.to, .cooldown)
    }

    // MARK: - SM-08：用户结束→关闭

    func test_stateMachine_userStopped_toClosing() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        sm.userStopped(at: minute(8))
        XCTAssertEqual(sm.currentState, .closing)
        XCTAssertEqual(sm.eventLog.last, .userStopped)

        sm.tick(at: minute(9))
        XCTAssertEqual(sm.currentState, .cooldown)
    }

    // MARK: - SM-09：防抖-单分钟抖动不触发

    func test_stateMachine_debounce_singleJitter_noTransition() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1)) // pending → 2
        sm.userStopped(at: minute(2)) // cancelStart → pending 清空
        sm.tick(at: minute(3)) // 无 pending
        sm.tick(at: minute(4)) // 无 pending

        XCTAssertEqual(sm.currentState, .standby)
        XCTAssertEqual(sm.eventLog, [])
        XCTAssertEqual(sm.transitionLog, [])
    }

    // MARK: - SM-10：防抖-连续 N 分钟触发（与 SM-01 相同，验证稳定性）

    func test_stateMachine_debounce_continuousNMinutes_triggers() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))

        XCTAssertEqual(sm.currentState, .opening)
        XCTAssertEqual(sm.eventLog, [.onsetDetected])
    }

    // MARK: - SM-11：冷却期拒绝重新开启

    func test_stateMachine_cooldown_rejectsRestart() {
        var sm = makeMachine()
        // 快速进入 cooldown
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3)) // → opening
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running
        sm.processMinuteEvaluation(.windowExpired, at: minute(8)) // → closing
        sm.tick(at: minute(9)) // → cooldown
        XCTAssertEqual(sm.currentState, .cooldown)

        // 冷却期内 userStart 被拒
        XCTAssertFalse(sm.userStart(at: minute(10)))
        sm.tick(at: minute(11)) // pending 被冷却拦截，清空
        XCTAssertEqual(sm.currentState, .cooldown)
        XCTAssertEqual(sm.eventLog.filter { $0 == .onsetDetected }.count, 2) // 仅原始两次
        XCTAssertEqual(sm.transitionLog.filter { $0.to == .opening }.count, 1) // 无新增 standby→opening
    }

    // MARK: - SM-12：冷却期结束后恢复

    func test_stateMachine_cooldownEnds_canRestart() {
        var sm = makeMachine()
        // 进入 cooldown
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7))
        sm.processMinuteEvaluation(.windowExpired, at: minute(8))
        sm.tick(at: minute(9)) // → cooldown (remaining=5)

        // 冷却倒计时 5  ticks
        sm.tick(at: minute(10)) // remaining=4
        sm.tick(at: minute(11)) // remaining=3
        sm.tick(at: minute(12)) // remaining=2
        sm.tick(at: minute(13)) // remaining=1
        sm.tick(at: minute(14)) // remaining=0 → standby
        XCTAssertEqual(sm.currentState, .standby)

        // 冷却结束后可重新启动
        XCTAssertTrue(sm.userStart(at: minute(14)))
        sm.tick(at: minute(15)) // pending → 2
        sm.tick(at: minute(16)) // pending → 1
        sm.tick(at: minute(17)) // pending → 0 → opening
        XCTAssertEqual(sm.currentState, .opening)
    }

    // MARK: - SM-13：数据不足降级

    func test_stateMachine_insufficientData_degradation() {
        var sm = makeMachine()
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7)) // → running

        let transitionsBefore = sm.transitionLog.count
        sm.processMinuteEvaluation(.insufficientData, at: minute(8))

        XCTAssertEqual(sm.currentState, .running) // 不触发关闭
        XCTAssertEqual(sm.eventLog.last, .insufficientData)
        XCTAssertEqual(sm.transitionLog.count, transitionsBefore) // 无新增迁移
    }

    // MARK: - SM-14：完整周期 standby→opening→running→closing→cooldown→standby

    func test_stateMachine_fullCycle() {
        var sm = makeMachine()

        // standby → opening (防抖 3)
        sm.userStart(at: minute(0))
        sm.tick(at: minute(1))
        sm.tick(at: minute(2))
        sm.tick(at: minute(3))
        XCTAssertEqual(sm.currentState, .opening)

        // opening → running (防抖 3)
        sm.onsetDetected(at: minute(4))
        sm.tick(at: minute(5))
        sm.tick(at: minute(6))
        sm.tick(at: minute(7))
        XCTAssertEqual(sm.currentState, .running)

        // running 稳定
        sm.processMinuteEvaluation(.stable, at: minute(8))
        sm.processMinuteEvaluation(.stable, at: minute(9))

        // running 疑似觉醒
        sm.processMinuteEvaluation(.suspectedAwake, at: minute(10))

        // running → closing (windowExpired)
        sm.processMinuteEvaluation(.windowExpired, at: minute(11))
        XCTAssertEqual(sm.currentState, .closing)

        // closing → cooldown
        sm.tick(at: minute(12))
        XCTAssertEqual(sm.currentState, .cooldown)

        // cooldown → standby (5 ticks)
        sm.tick(at: minute(13))
        sm.tick(at: minute(14))
        sm.tick(at: minute(15))
        sm.tick(at: minute(16))
        sm.tick(at: minute(17))
        XCTAssertEqual(sm.currentState, .standby)

        // 验证事件序列
        XCTAssertEqual(sm.eventLog, [.onsetDetected, .onsetDetected, .stable, .stable, .suspectedAwake, .windowExpired, .stable, .stable, .stable, .stable, .stable])

        // 验证迁移序列
        XCTAssertEqual(sm.transitionLog.count, 5)
        XCTAssertEqual(sm.transitionLog[0].from, .standby)
        XCTAssertEqual(sm.transitionLog[0].to, .opening)
        XCTAssertEqual(sm.transitionLog[1].from, .opening)
        XCTAssertEqual(sm.transitionLog[1].to, .running)
        XCTAssertEqual(sm.transitionLog[2].from, .running)
        XCTAssertEqual(sm.transitionLog[2].to, .closing)
        XCTAssertEqual(sm.transitionLog[3].from, .closing)
        XCTAssertEqual(sm.transitionLog[3].to, .cooldown)
        XCTAssertEqual(sm.transitionLog[4].from, .cooldown)
        XCTAssertEqual(sm.transitionLog[4].to, .standby)
    }
}
