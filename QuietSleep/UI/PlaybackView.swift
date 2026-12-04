// QuietSleep — 播放控制页与状态可视化
//
// 目标（E3）：把状态机状态可视化（standby/opening/running/closing/cooldown
// 用不同颜色与文案），显示剂量剩余（单次 45 分钟 / 全夜 240 分钟已用多少），
// 提供暂停/结束按钮。
//
// 剂量计算口径（与 QualitySession.swift 中的 DoseUsage 一致，全 App 唯一定义）：
//   本次上限 = min(用户设置的单次上限, 45)   ← 硬上限不可突破
//   全夜上限 = min(用户设置的全夜上限, 240)   ← 硬上限不可突破
//   本次剩余 = 本次上限 - 本次已输出分钟数
//   全夜剩余 = 全夜上限 - 本夜累计已输出分钟数
//
// 视觉：状态用色取自 QuietPalette.stateColor，五色亮度接近、色相可辨；
// 进度条用低饱和填充，不使用鲜红；上限用尽时用琥珀色提示而非红色。

import SwiftUI

// MARK: - 播放控制页

struct PlaybackView: View {
    @ObservedObject var session: SessionController
    @ObservedObject var dose: DoseSettings

    /// 进入夜间模式（RootView 用来切到全屏无 Tab 的夜间界面）。
    var onEnterNightMode: (() -> Void)?

    /// 最近一次切换记录（用于动画与无障碍播报）。
    @State private var lastState: QualityState = .standby

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                stateCard
                doseCard
                controlCard
                transitionLogCard
                disclaimerLine
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
        }
        .quietBackground()
        .scrollIndicators(.hidden)
        .onAppear { lastState = session.snapshot.state }
        .onChange(of: session.snapshot.state) { newValue in
            lastState = newValue
        }
    }

    // MARK: 状态可视化

    private var stateCard: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(QuietPalette.stateColor(session.snapshot.state).opacity(0.12))
                    .frame(width: 132, height: 132)

                Circle()
                    .stroke(
                        QuietPalette.stateColor(session.snapshot.state).opacity(0.55),
                        lineWidth: 1.5
                    )
                    .frame(width: 112, height: 112)

                Image(systemName: QuietPalette.stateSymbol(session.snapshot.state))
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(QuietPalette.stateColor(session.snapshot.state))
            }
            .animation(.easeInOut(duration: 0.35), value: session.snapshot.state)

            VStack(spacing: 6) {
                Text(L.stateTitle(session.snapshot.state))
                    .font(.title3.weight(.medium))
                    .foregroundStyle(QuietPalette.textPrimary)

                Text(L.stateSubtitle(session.snapshot.state))
                    .font(.footnote)
                    .foregroundStyle(QuietPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if session.snapshot.isPaused {
                Text(L.playbackPaused)
                    .font(.caption)
                    .foregroundStyle(QuietPalette.caution)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(QuietPalette.caution.opacity(0.16)))
            }
        }
        .frame(maxWidth: .infinity)
        .quietSurface()
    }

    // MARK: 剂量

    private var doseCard: some View {
        let usage = DoseUsage.make(snapshot: session.snapshot, dose: dose)

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L.playbackDoseSection)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(QuietPalette.textSecondary)
                Spacer()
                Text(L.playbackDoseHardNote(dose.hardLimits.maxSingleSessionMinutes,
                                            dose.hardLimits.maxNightlyMinutes))
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
            }

            doseRow(
                title: L.playbackDoseSession,
                used: usage.sessionUsed,
                cap: usage.sessionCap,
                remaining: usage.sessionRemaining,
                ratio: usage.sessionRatio,
                exhausted: usage.sessionExhausted
            )

            Divider().overlay(QuietPalette.stroke)

            doseRow(
                title: L.playbackDoseNight,
                used: usage.nightlyUsed,
                cap: usage.nightlyCap,
                remaining: usage.nightlyRemaining,
                ratio: usage.nightlyRatio,
                exhausted: usage.nightlyExhausted
            )

            if usage.sessionUsed == 0 && usage.nightlyUsed == 0 {
                Text(L.playbackNoDose)
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
            }
        }
        .quietSurface()
    }

    private func doseRow(
        title: String,
        used: Int,
        cap: Int,
        remaining: Int,
        ratio: Double,
        exhausted: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(QuietPalette.textPrimary)
                Spacer()
                if exhausted {
                    Text(L.playbackDoseExhausted)
                        .font(.caption)
                        .foregroundStyle(QuietPalette.caution)
                } else {
                    Text(L.playbackDoseRemaining(remaining))
                        .font(.caption)
                        .foregroundStyle(QuietPalette.textSecondary)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(QuietPalette.grid)
                        .frame(height: 6)

                    Capsule()
                        .fill(exhausted ? QuietPalette.caution : QuietPalette.accent)
                        .frame(width: max(0, min(1, ratio)) * geo.size.width, height: 6)
                }
            }
            .frame(height: 6)

            HStack {
                Text(L.playbackDoseUsed(used))
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
                Spacer()
                Text(L.playbackDoseCap(cap))
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
            }
        }
    }

    // MARK: 控制按钮

    private var controlCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                if session.snapshot.isPaused {
                    controlButton(
                        title: L.playbackResume,
                        icon: "play.fill",
                        isPrimary: true,
                        action: { session.resume() }
                    )
                } else {
                    controlButton(
                        title: L.playbackStart,
                        icon: "play.fill",
                        isPrimary: true,
                        action: { session.start() }
                    )
                }

                controlButton(
                    title: L.playbackPause,
                    icon: "pause.fill",
                    isPrimary: false,
                    action: { session.pause() }
                )
            }

            controlButton(
                title: L.playbackStop,
                icon: "stop.fill",
                isPrimary: false,
                isDestructive: true,
                action: { session.stop() }
            )

            if let onEnterNightMode {
                Button {
                    onEnterNightMode()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "moon.zzz")
                            .font(.footnote)
                        Text(L.playbackEnterNight)
                            .font(.footnote)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(QuietPalette.accent)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .quietSurface()
    }

    private func controlButton(
        title: String,
        icon: String,
        isPrimary: Bool,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.footnote)
                Text(title)
                    .font(.subheadline)
                Spacer(minLength: 0)
            }
            .foregroundStyle(foreground(isPrimary: isPrimary, isDestructive: isDestructive))
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isPrimary ? QuietPalette.accentMuted : QuietPalette.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(
                        isDestructive ? QuietPalette.destructive.opacity(0.55) : QuietPalette.stroke,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func foreground(isPrimary: Bool, isDestructive: Bool) -> Color {
        if isDestructive { return QuietPalette.destructive }
        return isPrimary ? QuietPalette.textPrimary : QuietPalette.textSecondary
    }

    // MARK: 状态迁移日志

    private var transitionLogCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L.playbackLogTitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(QuietPalette.textSecondary)

            if session.snapshot.transitions.isEmpty {
                Text(L.playbackEmptyLog)
                    .font(.caption)
                    .foregroundStyle(QuietPalette.textTertiary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(session.snapshot.transitions.reversed().prefix(8).enumerated()), id: \.offset) { index, item in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(QuietPalette.stateColor(item.to))
                                .frame(width: 6, height: 6)

                            Text(L.stateTitle(item.to))
                                .font(.caption)
                                .foregroundStyle(QuietPalette.textPrimary)

                            Text(L.eventTitle(item.event))
                                .font(.caption2)
                                .foregroundStyle(QuietPalette.textTertiary)

                            Spacer(minLength: 8)

                            Text(item.at, format: .dateTime.hour().minute().second())
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(QuietPalette.textTertiary)
                        }
                        .padding(.vertical, 7)

                        if index < min(7, session.snapshot.transitions.count - 1) {
                            Divider()
                                .overlay(QuietPalette.stroke)
                        }
                    }
                }
            }
        }
        .quietSurface()
    }

    // MARK: 声明

    private var disclaimerLine: some View {
        Text(L.appDisclaimerShort)
            .font(.caption2)
            .foregroundStyle(QuietPalette.textTertiary)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
    }
}

// MARK: - 预览

#Preview("播放控制 · 待机") {
    let dose = DoseSettings()
    return PlaybackView(
        session: SessionController(driver: SimulatedQualitySession(dose: dose)),
        dose: dose
    )
    .preferredColorScheme(.dark)
}

#Preview("播放控制 · 运行中") {
    let dose = DoseSettings()
    let driver = SimulatedQualitySession(dose: dose)
    driver.start()
    return PlaybackView(
        session: SessionController(driver: driver),
        dose: dose
    )
    .preferredColorScheme(.dark)
}
