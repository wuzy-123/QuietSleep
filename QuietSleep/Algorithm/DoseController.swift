//
//  DoseController.swift
//  QuietSleep — C4：剂量硬上限与包络
//
//  硬约束：单次 ≤45 分钟、全夜 ≤4 小时，任何软开关不得突破（DoseLimits 默认值）。
//  渐入渐出包络：10–20s 渐入、20–30s 渐出（DoseLimits 默认值）。
//  跨夜累计持久化接口（配合 SwiftData 层）。
//  剂量到限自动触发关闭事件。
//

import Foundation

// MARK: - 包络配置

/// 渐入渐出时长配置（均在 DoseLimits 范围内，不可越界）。
public struct FadeEnvelopeConfiguration: Sendable, Equatable {
    /// 渐入时长（秒），范围 [10, 20]。
    public var fadeInSeconds: Double
    /// 渐出时长（秒），范围 [20, 30]。
    public var fadeOutSeconds: Double

    public init(fadeInSeconds: Double = 15,
                fadeOutSeconds: Double = 25) {
        let limits = DoseLimits()
        precondition(fadeInSeconds >= limits.fadeInRange.lowerBound &&
                     fadeInSeconds <= limits.fadeInRange.upperBound,
                     "fadeInSeconds must be within \(limits.fadeInRange)")
        precondition(fadeOutSeconds >= limits.fadeOutRange.lowerBound &&
                     fadeOutSeconds <= limits.fadeOutRange.upperBound,
                     "fadeOutSeconds must be within \(limits.fadeOutRange)")
        self.fadeInSeconds = fadeInSeconds
        self.fadeOutSeconds = fadeOutSeconds
    }
}

// MARK: - 跨夜持久化状态

/// 剂量累计持久化状态。
public struct DoseStatePersist: Codable, Equatable, Sendable {
    /// 全夜累计分钟数
    public var nightlyTotalMinutes: Int
    /// 最近一次会话分钟数
    public var lastSessionMinutes: Int
    /// 最近一次会话开始时间
    public var lastSessionStart: Date?
    /// 最近一次夜开始时间
    public var lastNightStart: Date?

    public init(nightlyTotalMinutes: Int = 0,
                lastSessionMinutes: Int = 0,
                lastSessionStart: Date? = nil,
                lastNightStart: Date? = nil) {
        self.nightlyTotalMinutes = nightlyTotalMinutes
        self.lastSessionMinutes = lastSessionMinutes
        self.lastSessionStart = lastSessionStart
        self.lastNightStart = lastNightStart
    }
}

// MARK: - 剂量控制器

/// 剂量硬上限控制器。
///
/// 职责：
///   - 强制单次 ≤45 分钟、全夜 ≤240 分钟（DoseLimits 默认值）；
///   - 计算渐入/渐出音量包络；
///   - 跨夜累计持久化；
///   - 到限时回调通知状态机触发关闭。
public struct DoseController {

    /// 剂量约束（不可修改默认值，硬编码）。
    public let limits: DoseLimits
    /// 包络配置。
    public let envelope: FadeEnvelopeConfiguration
    /// 存储接口（SwiftData 层注入）。
    public let store: SleepDataStore?
    /// 到限回调（由状态机侧设置）。
    public var onDoseCapReached: ((Date) -> Void)?

    private var nightlyTotalMinutes: Int
    private var sessionMinutes: Int
    private var sessionStart: Date?
    private var lastNightStart: Date?

    public init(limits: DoseLimits = DoseLimits(),
                envelope: FadeEnvelopeConfiguration = FadeEnvelopeConfiguration(),
                store: SleepDataStore? = nil) {
        self.limits = limits
        self.envelope = envelope
        self.store = store
        self.onDoseCapReached = nil
        self.nightlyTotalMinutes = 0
        self.sessionMinutes = 0
        self.sessionStart = nil
        self.lastNightStart = nil
    }

    // MARK: 会话控制

    /// 开始新夜：重置全夜累计与会话。
    public mutating func startNewNight(at now: Date) {
        nightlyTotalMinutes = 0
        sessionMinutes = 0
        sessionStart = now
        lastNightStart = now
    }

    /// 尝试开启新会话（在全夜累计未达上限时）。
    /// - Returns: 是否允许开启。
    public mutating func tryStartSession(at now: Date) -> Bool {
        guard nightlyTotalMinutes < limits.maxNightlyMinutes else { return false }
        guard sessionStart == nil else { return false }
        sessionStart = now
        return true
    }

    /// 记录已消耗分钟数。
    /// - Returns: true 表示触达到限（应触发关闭）。
    public mutating func recordMinutes(_ minutes: Int, at now: Date) -> Bool {
        guard let start = sessionStart else { return false }
        let elapsed = Int(max(0, now.timeIntervalSince(start) / 60.0))
        let actual = min(minutes, max(0, elapsed))

        // 单次硬上限
        if sessionMinutes + actual > limits.maxSingleSessionMinutes {
            let capped = limits.maxSingleSessionMinutes - sessionMinutes
            sessionMinutes += capped
            nightlyTotalMinutes += capped
            sessionStart = now
            notifyCapReached()
            return true
        }

        sessionMinutes += actual
        nightlyTotalMinutes += actual

        // 全夜硬上限
        if nightlyTotalMinutes >= limits.maxNightlyMinutes {
            sessionStart = nil
            notifyCapReached()
            return true
        }

        return false
    }

    // MARK: 包络计算

    /// 渐入增益：elapsed 秒内的线性包络 [0, 1]。
    /// - Formula: gain = clamp(elapsed / fadeInSeconds, 0, 1)
    public func fadeInGain(elapsedSeconds: Double) -> Float {
        let duration = envelope.fadeInSeconds
        return Float(min(max(elapsedSeconds / duration, 0), 1))
    }

    /// 渐出增益：elapsed 秒内的线性包络 [0, 1]。
    /// - Formula: gain = clamp((1 - elapsed) / fadeOutSeconds, 0, 1)
    public func fadeOutGain(elapsedSeconds: Double) -> Float {
        let duration = envelope.fadeOutSeconds
        return Float(min(max((1 - elapsedSeconds) / duration, 0), 1))
    }

    // MARK: 持久化

    /// 持久化当前剂量状态到存储层。
    public func persist(at now: Date) throws {
        guard let store = store else { return }
        let record = NightRecord(
            nightStart: lastNightStart ?? now,
            nightEnd: now,
            transitions: [],
            deliveredMinutes: nightlyTotalMinutes,
            createdAt: now
        )
        try store.saveNight(record)
    }

    /// 从存储层加载持久化的剂量状态。
    public func load() throws -> DoseStatePersist? {
        guard let store = store else { return nil }
        let nights = try store.loadNights()
        let sorted = nights.sorted { $0.nightStart < $1.nightStart }
        guard let latest = sorted.last else { return nil }
        return DoseStatePersist(
            nightlyTotalMinutes: latest.deliveredMinutes,
            lastSessionMinutes: 0,
            lastSessionStart: nil,
            lastNightStart: latest.nightStart
        )
    }

    // MARK: - 内部

    private func notifyCapReached() {
        if let cb = onDoseCapReached {
            cb(Date())
        }
    }
}