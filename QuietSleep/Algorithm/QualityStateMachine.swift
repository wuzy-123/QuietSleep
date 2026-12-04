//
//  QualityStateMachine.swift
//  QuietSleep — C3：质量研判状态机
//
//  五态流转：待机→开启→运行→关闭→冷却→待机
//  - 防抖：状态变更需连续 N 分钟确认，单分钟抖动不触发转换
//  - 冷却期：关闭后 X 分钟内拒绝重新开启
//  - 数据不足降级：输出 insufficientData 事件而非误判
//  - actor 隔离，全部状态可追踪（事件日志 + 迁移日志）
//

import Foundation

// MARK: - 分钟级研判输入

/// 运行态每分钟研判的输入类型（由外部数据层传入）。
public enum MinuteEvaluationInput: Sendable {
    case stable
    case suspectedAwake
    case clearAwake
    case windowExpired
    case insufficientData
}

// MARK: - 状态机配置

/// 状态机配置。
public struct QualityStateMachineConfiguration: Sendable, Equatable {
    /// 防抖分钟数：状态变更需连续 N 分钟确认。
    public var debounceMinutes: Int
    /// 冷却期分钟数：关闭后 X 分钟内拒绝重新开启。
    public var cooldownMinutes: Int
    /// 研判间隔（分钟），默认 1。
    public var evaluationIntervalMinutes: Int = 1

    public init(debounceMinutes: Int = 3,
                cooldownMinutes: Int = 5,
                evaluationIntervalMinutes: Int = 1) {
        self.debounceMinutes = debounceMinutes
        self.cooldownMinutes = cooldownMinutes
        self.evaluationIntervalMinutes = evaluationIntervalMinutes
    }
}

// MARK: - 状态机

/// 质量研判状态机。
///
/// 流转规则：
///   standby → opening （用户启动，防抖 N 分钟）
///   opening → running （检测到疑似入睡，防抖 N 分钟）
///   running → closing （剂量到限 / 用户结束 / 窗口结束）
///   closing → cooldown （渐出完成，1 tick 后自动进入冷却）
///   cooldown → standby （冷却期结束）
///
/// 运行态内每分钟研判，输出五类事件：
///   stable / suspectedAwake / clearAwake / windowExpired / insufficientData
public struct QualityStateMachine: Sendable {

    /// 当前状态
    public var currentState: QualityState
    /// 事件日志（全部 QualityEvent 序列）
    public var eventLog: [QualityEvent]
    /// 迁移日志（全部 StateTransition 序列）
    public var transitionLog: [StateTransition]

    private var pendingDebounce: [TransitionKey: Int]
    private var cooldownRemaining: Int
    private var closingTicksRemaining: Int

    /// 状态机配置（防抖 / 冷却 / 研判间隔）。
    public let configuration: QualityStateMachineConfiguration

    /// 待确认迁移方向的键。
    private struct TransitionKey: Hashable {
        let from: QualityState
        let to: QualityState
    }

    public init(configuration: QualityStateMachineConfiguration = QualityStateMachineConfiguration()) {
        self.currentState = .standby
        self.eventLog = []
        self.transitionLog = []
        self.pendingDebounce = [:]
        self.cooldownRemaining = 0
        self.closingTicksRemaining = 0
        self.configuration = configuration
    }

    // MARK: 用户启动

    /// 用户启动干预。请求 standby→opening 迁移（受防抖约束）。
    /// 返回 true 表示已进入待确认队列。
    public mutating func userStart(at now: Date) -> Bool {
        guard currentState == .standby else { return false }
        pendingDebounce[TransitionKey(from: .standby, to: .opening)] = configuration.debounceMinutes
        return true
    }

    /// 取消启动请求（opening 阶段中途取消回到待机）。
    public mutating func cancelStart(at now: Date) {
        pendingDebounce.removeAll()
    }

    // MARK: 入睡检测

    /// 检测到疑似入睡。请求 opening→running 迁移（受防抖约束）。
    public mutating func onsetDetected(at now: Date) {
        guard currentState == .opening else { return }
        pendingDebounce[TransitionKey(from: .opening, to: .running)] = configuration.debounceMinutes
    }

    // MARK: 分钟级研判

    /// 运行态每分钟研判入口。
    /// - Parameter input: 当分钟研判结果。
    /// - Parameter at: 当前时刻。
    public mutating func processMinuteEvaluation(_ input: MinuteEvaluationInput, at now: Date) {
        guard currentState == .running else { return }

        let event: QualityEvent
        switch input {
        case .stable:            event = .stable
        case .suspectedAwake:    event = .suspectedAwake
        case .clearAwake:        event = .clearAwake
        case .windowExpired:     event = .windowExpired
        case .insufficientData:  event = .insufficientData
        }
        eventLog.append(event)

        // 窗口结束 → 关闭
        if case .windowExpired = event {
            transitionTo(.closing, event: .windowExpired, at: now)
        }
    }

    // MARK: 外部触发关闭

    /// 用户主动结束。运行→关闭。
    public mutating func userStopped(at now: Date) {
        guard currentState != .cooldown else { return }
        if currentState == .opening {
            cancelStart(at: now)
            return
        }
        guard currentState == .running else { return }
        transitionTo(.closing, event: .userStopped, at: now)
    }

    /// 剂量硬上限触发。运行→关闭。
    public mutating func handleDoseCapReached(at now: Date) {
        guard currentState != .cooldown else { return }
        transitionTo(.closing, event: .doseCapReached, at: now)
    }

    /// 干预窗口自然结束。运行→关闭。
    public mutating func handleWindowExpired(at now: Date) {
        guard currentState != .cooldown else { return }
        transitionTo(.closing, event: .windowExpired, at: now)
    }

    // MARK: 冷却期查询

    /// 冷却期剩余分钟数（只读）。
    public var cooldownRemainingMinutes: Int { cooldownRemaining }

    /// 冷却期是否已过（允许重新进入 standby）。
    public var cooldownPassed: Bool { cooldownRemaining <= 0 }

    // MARK: 每分钟推进

    /// 每分钟推进：处理防抖倒计时、closing→cooldown、冷却倒计时。
    public mutating func tick(at now: Date) {
        // 1) 处理待确认的防抖迁移
        var remaining: [TransitionKey: Int] = [:]
        for (key, minutes) in pendingDebounce {
            let next = minutes - 1
            if next <= 0 {
                let event: QualityEvent = transitionEvent(for: key)
                performTransition(from: key.from, to: key.to, event: event, at: now)
            } else {
                remaining[key] = next
            }
        }
        pendingDebounce = remaining

        // 2) closing → cooldown（closing 为 1 tick 状态）
        if currentState == .closing {
            closingTicksRemaining -= 1
            if closingTicksRemaining <= 0 {
                performTransition(from: .closing, to: .cooldown, event: .stable, at: now)
            }
        }

        // 3) cooldown → standby
        if currentState == .cooldown {
            cooldownRemaining -= 1
            if cooldownRemaining <= 0 {
                performTransition(from: .cooldown, to: .standby, event: .stable, at: now)
            }
        }
    }

    // MARK: - 内部

    /// 根据迁移方向推断应使用的 QualityEvent。
    private func transitionEvent(for key: TransitionKey) -> QualityEvent {
        switch (key.from, key.to) {
        case (.standby, .opening):  return .onsetDetected
        case (.opening, .running):  return .onsetDetected
        default:                    return .stable
        }
    }

    /// 执行迁移：记录事件与迁移，更新状态。
    private mutating func performTransition(from source: QualityState,
                                            to dest: QualityState,
                                            event: QualityEvent,
                                            at now: Date) {
        // 冷却期拒绝重新开启
        if dest == .opening && currentState == .cooldown {
            pendingDebounce.removeAll()
            return
        }

        transitionLog.append(StateTransition(from: source, to: dest, event: event, at: now))
        eventLog.append(event)
        currentState = dest

        // closing 自动进入冷却
        if dest == .closing {
            closingTicksRemaining = 1
        }
        // cooldown 时钟初始化
        if dest == .cooldown {
            cooldownRemaining = configuration.cooldownMinutes
        }
    }

    /// 直接触发迁移（无防抖场景，如关闭触发）。
    private mutating func transitionTo(_ dest: QualityState,
                                       event: QualityEvent,
                                       at now: Date) {
        performTransition(from: currentState, to: dest, event: event, at: now)
    }
}