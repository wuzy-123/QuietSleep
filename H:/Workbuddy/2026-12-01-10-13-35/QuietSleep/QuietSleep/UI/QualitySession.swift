// QuietSleep — 界面层与算法层之间的接缝（UI 侧自有类型）
//
// 为什么需要这个文件：
//   Contracts.swift 只定义了 `QualityState` / `QualityEvent` / `StateTransition` /
//   `DoseLimits` 这些数据与协议，并没有给出"谁在驱动状态机"的实现。
//   算法模块（C3/C4）会实现真正的质量研判状态机，UI 不能跨模块直接引用其内部实现，
//   因此这里在 UI 层定义一个**协议接缝**：
//     - `QualitySessionControlling`：算法层实现它，UI 只依赖这个协议；
//     - `SimulatedQualitySession`：本模块内的确定性本地实现，供预览、
//       单元测试与"算法模块尚未接入"时使用，行为完全按 Contracts.swift 的
//       五态语义与硬上限执行；接入真算法后由 AppModel 注入替换。
//
// 剂量口径（唯一口径，所有页面共用）：
//   单次上限 = min(用户设置的单次上限, 硬上限 45 分钟)
//   全夜上限 = min(用户设置的全夜上限, 硬上限 240 分钟)
//   剩余     = 上限 - 已输出分钟数（下限 0）
//   用户的设置永远不会突破硬上限。

import Foundation
import Combine

// MARK: - 会话快照

/// 状态机在某一时刻的可视化快照。UI 只读这个结构，不关心谁在驱动它。
struct SessionSnapshot: Equatable {
    /// 当前状态机的五态之一。
    var state: QualityState = .standby
    /// 状态迁移日志（最近若干条，UI 倒序展示）。
    var transitions: [StateTransition] = []
    /// 本次窗口已输出分钟数。
    var sessionDeliveredMinutes: Int = 0
    /// 本夜累计已输出分钟数。
    var nightlyDeliveredMinutes: Int = 0
    /// 是否处于"暂停"（音频淡出但窗口未结束）。
    var isPaused: Bool = false
}

// MARK: - 接缝协议

/// 状态机驱动协议。算法模块实现它；UI 只通过它读取状态、发出指令。
///
/// 线程约定：所有方法与回调都在主线程触发（由 SwiftUI 的 UI 事件驱动）。
protocol QualitySessionControlling: AnyObject {
    /// 当前快照。
    var snapshot: SessionSnapshot { get }
    /// 快照变化回调（主线程触发）。
    var onSnapshot: ((SessionSnapshot) -> Void)? { get set }
    /// 开始一次窗口（standby/cooldown → opening）。
    func start()
    /// 暂停输出（opening/running → closing，音频淡出，窗口保留）。
    func pause()
    /// 继续输出（paused → opening）。
    func resume()
    /// 结束当前窗口并回到待机。
    func stop()
}

// MARK: - 剂量设置

/// 剂量软上限设置。硬上限由 `DoseLimits` 给出，任何用户设置都不得超过硬上限。
final class DoseSettings: ObservableObject {
    /// 硬上限（来自契约，不得突破）。
    let hardLimits: DoseLimits

    /// 用户设置的单次上限（分钟）。实际生效值会被钳制到硬上限内。
    @Published var singleSessionMinutes: Int {
        didSet {
            let clamped = clampedSingle(singleSessionMinutes)
            if clamped != singleSessionMinutes { singleSessionMinutes = clamped }
        }
    }

    /// 用户设置的全夜上限（分钟）。实际生效值会被钳制到硬上限内。
    @Published var nightlyMinutes: Int {
        didSet {
            let clamped = clampedNightly(nightlyMinutes)
            if clamped != nightlyMinutes { nightlyMinutes = clamped }
        }
    }

    private let defaults: UserDefaults

    init(hardLimits: DoseLimits = DoseLimits(), defaults: UserDefaults = .standard) {
        self.hardLimits = hardLimits
        self.defaults = defaults
        let storedSingle = defaults.integer(forKey: "dose.singleMinutes")
        let storedNightly = defaults.integer(forKey: "dose.nightlyMinutes")
        self.singleSessionMinutes = storedSingle > 0
            ? min(storedSingle, hardLimits.maxSingleSessionMinutes)
            : hardLimits.maxSingleSessionMinutes
        self.nightlyMinutes = storedNightly > 0
            ? min(storedNightly, hardLimits.maxNightlyMinutes)
            : hardLimits.maxNightlyMinutes
    }

    /// 生效的单次上限（永不超过硬上限 45）。
    var effectiveSingleCap: Int { min(singleSessionMinutes, hardLimits.maxSingleSessionMinutes) }

    /// 生效的全夜上限（永不超过硬上限 240）。
    var effectiveNightlyCap: Int { min(nightlyMinutes, hardLimits.maxNightlyMinutes) }

    /// 设置页可选区间（不展示超过硬上限的选项）。
    var singleRange: ClosedRange<Int> { 5...hardLimits.maxSingleSessionMinutes }
    var nightlyRange: ClosedRange<Int> { 30...hardLimits.maxNightlyMinutes }

    /// 写回本机偏好（剂量设置不是敏感数据，无需 Keychain）。
    func persist() {
        defaults.set(effectiveSingleCap, forKey: "dose.singleMinutes")
        defaults.set(effectiveNightlyCap, forKey: "dose.nightlyMinutes")
    }

    private func clampedSingle(_ value: Int) -> Int {
        min(max(value, 5), hardLimits.maxSingleSessionMinutes)
    }

    private func clampedNightly(_ value: Int) -> Int {
        min(max(value, 30), hardLimits.maxNightlyMinutes)
    }
}

// MARK: - 剂量用量

/// 剂量用量的统一展示口径。
struct DoseUsage: Equatable {
    /// 生效的单次上限（分钟）。
    var sessionCap: Int
    /// 生效的全夜上限（分钟）。
    var nightlyCap: Int
    /// 本次已输出分钟数。
    var sessionUsed: Int
    /// 本夜累计已输出分钟数。
    var nightlyUsed: Int

    var sessionRemaining: Int { max(0, sessionCap - sessionUsed) }
    var nightlyRemaining: Int { max(0, nightlyCap - nightlyUsed) }
    var sessionRatio: Double { sessionCap > 0 ? min(1, Double(sessionUsed) / Double(sessionCap)) : 0 }
    var nightlyRatio: Double { nightlyCap > 0 ? min(1, Double(nightlyUsed) / Double(nightlyCap)) : 0 }
    var sessionExhausted: Bool { sessionRemaining == 0 }
    var nightlyExhausted: Bool { nightlyRemaining == 0 }

    /// 由快照与设置组合出用量（唯一口径的计算入口）。
    static func make(snapshot: SessionSnapshot, dose: DoseSettings) -> DoseUsage {
        DoseUsage(
            sessionCap: dose.effectiveSingleCap,
            nightlyCap: dose.effectiveNightlyCap,
            sessionUsed: snapshot.sessionDeliveredMinutes,
            nightlyUsed: snapshot.nightlyDeliveredMinutes
        )
    }
}

// MARK: - 本地实现（预览 / 算法未接入时）

/// 按契约语义实现的本地五态控制器：
///   standby → opening → running → closing → cooldown → standby
/// 触达上限时以 `.doseCapReached` 作为迁移原因。
///
/// 标记 `@unchecked Sendable`：内部可变状态只在主线程读写（Timer 回调在主线程），
/// 标注仅为满足 Swift 6 严格并发下 Timer 闭包的捕获要求。
final class SimulatedQualitySession: QualitySessionControlling, @unchecked Sendable {

    private(set) var snapshot = SessionSnapshot()
    var onSnapshot: ((SessionSnapshot) -> Void)?

    /// 渐入时长（秒），取契约 fadeInRange 的下界。
    private let fadeInSeconds: Double
    /// 渐出时长（秒），取契约 fadeOutRange 的下界。
    private let fadeOutSeconds: Double
    /// 冷却时长（秒）。
    private let cooldownSeconds: Double = 60

    /// 本夜在本次窗口之前已累计的分钟数（跨窗口累加）。
    private var nightBaseMinutes: Int = 0

    private var timer: Timer?
    /// 进入当前状态的时刻。
    private var stateEnteredAt: Date = Date()
    /// 本次窗口累计输出的秒数。
    private var runningSeconds: TimeInterval = 0
    /// 最近一次统计 running 秒数的时刻。
    private var lastTickAt: Date?

    private let dose: DoseSettings

    init(dose: DoseSettings, limits: DoseLimits = DoseLimits()) {
        self.dose = dose
        self.fadeInSeconds = limits.fadeInRange.lowerBound
        self.fadeOutSeconds = limits.fadeOutRange.lowerBound
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: 指令

    func start() {
        guard snapshot.state == .standby || snapshot.state == .cooldown else { return }
        snapshot.isPaused = false
        transition(to: .opening, event: .onsetDetected)
        startTicking()
    }

    func pause() {
        guard snapshot.state == .running || snapshot.state == .opening else { return }
        snapshot.isPaused = true
        transition(to: .closing, event: .stable)
    }

    func resume() {
        guard snapshot.isPaused else { return }
        snapshot.isPaused = false
        transition(to: .opening, event: .onsetDetected)
        startTicking()
    }

    func stop() {
        snapshot.isPaused = false
        transition(to: .closing, event: .userStopped)
    }

    // MARK: 内部

    private func transition(to newState: QualityState, event: QualityEvent) {
        let from = snapshot.state
        snapshot.state = newState
        snapshot.transitions.append(StateTransition(from: from, to: newState, event: event, at: Date()))
        if snapshot.transitions.count > 50 {
            snapshot.transitions.removeFirst(snapshot.transitions.count - 50)
        }
        stateEnteredAt = Date()
        lastTickAt = Date()
        publish()
    }

    private func startTicking() {
        guard timer == nil else { return }
        let newTimer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(newTimer, forMode: .common)
        timer = newTimer
    }

    private func tick() {
        let now = Date()
        let elapsedInState = now.timeIntervalSince(stateEnteredAt)

        switch snapshot.state {
        case .standby:
            lastTickAt = now

        case .opening:
            lastTickAt = now
            if elapsedInState >= fadeInSeconds {
                transition(to: .running, event: .stable)
            }

        case .running:
            if let last = lastTickAt {
                runningSeconds += now.timeIntervalSince(last)
            }
            lastTickAt = now
            let sessionCap = dose.effectiveSingleCap
            let nightlyCap = dose.effectiveNightlyCap
            let used = Int(runningSeconds / 60.0)
            let nightlyUsed = nightBaseMinutes + used
            if used >= sessionCap || nightlyUsed >= nightlyCap {
                // 触达上限：立即进入关闭流程。
                transition(to: .closing, event: .doseCapReached)
            } else {
                publish()
            }

        case .closing:
            lastTickAt = now
            if elapsedInState >= fadeOutSeconds {
                transition(to: .cooldown, event: .stable)
            }

        case .cooldown:
            lastTickAt = now
            if elapsedInState >= cooldownSeconds {
                // 本窗口结束，结算到"本夜已用"，回到待机等待下一个窗口。
                nightBaseMinutes += Int(runningSeconds / 60.0)
                runningSeconds = 0
                transition(to: .standby, event: .windowExpired)
            }
        }
    }

    private func publish() {
        let used = Int(runningSeconds / 60.0)
        snapshot.sessionDeliveredMinutes = used
        snapshot.nightlyDeliveredMinutes = nightBaseMinutes + used
        onSnapshot?(snapshot)
    }
}

// MARK: - 基线接缝

/// 个人基线的读取接缝。算法模块（C1）产出 `PersonalBaseline`，UI 只读。
protocol BaselineProviding: AnyObject {
    /// 当前基线；尚未建立时为 nil。
    var baseline: PersonalBaseline? { get }
}

/// 本地实现：用于预览与算法未接入时的占位。
final class LocalBaselineProvider: BaselineProviding {
    private(set) var baseline: PersonalBaseline?

    init(nightCount: Int = 0) {
        baseline = nightCount > 0 ? Self.makeBaseline(nightCount: nightCount) : nil
    }

    private static func makeBaseline(nightCount: Int) -> PersonalBaseline {
        PersonalBaseline(
            baseline: BaselineParameters(
                restingHeartRate: 58,
                restingHeartRateMAD: 3.5,
                medianActivity: 6,
                medianRespiratoryRate: 13.5,
                respiratoryRateMAD: 0.9
            ),
            nightCount: nightCount,
            computedAt: Date()
        )
    }

    /// 追加一夜记录（用于预览与调试）。
    func appendNight() {
        let next = (baseline?.nightCount ?? 0) + 1
        baseline = next >= PersonalBaseline.requiredNightCount ? Self.makeBaseline(nightCount: next) : nil
    }
}
