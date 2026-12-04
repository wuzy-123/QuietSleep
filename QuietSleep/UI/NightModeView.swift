// QuietSleep — 夜间模式启动页
//
// 目标（E2）：显示当前时间、授权状态摘要、一键启动；界面必须低亮度。
//
// 低亮度做法（不要靠"看起来深"就够，这里是逐条落实的）：
//   1. 背景用接近黑的 #0C1014 / #141A20，不使用任何大面积浅色。
//   2. 主文字用 #C9D2DA 而非纯白，次级文字 #8D99A4，弱提示 #626E79。
//   3. 唯一的强调色是低饱和月夜蓝 #4C7BA6，且只出现在细描边与小面积元素上。
//   4. 主按钮不做大面积实心填充，改为深底 + 细描边 + 文字为主，避免强光斑。
//   5. 时间字号大但字重轻（.light），避免笔画粗重造成的高对比。
//   6. 不使用任何红色系；警示语义一律用琥珀色 #A87C55。

import SwiftUI
import Combine

// MARK: - 夜间模式启动页

struct NightModeView: View {
    @ObservedObject var consent: ConsentManager
    @ObservedObject var baselineProvider: BaselineProvidingBox
    @ObservedObject var session: SessionController
    @ObservedObject var dose: DoseSettings

    /// 一键启动。
    var onStart: () -> Void = {}
    /// 退出夜间模式（回到主界面）。
    var onExit: (() -> Void)?
    /// 打开趋势页。
    var onOpenTrends: (() -> Void)?
    /// 打开设置页。
    var onOpenSettings: (() -> Void)?

    /// 隐藏所有次要入口（用于真正的全屏夜间场景，只留启动与退出）。
    var showsSecondaryActions: Bool = true

    @State private var now = Date()

    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            backgroundLayer

            ScrollView {
                VStack(spacing: 28) {
                    timeBlock
                    statusBlock
                    startBlock
                    if showsSecondaryActions { secondaryActions }
                    disclaimerLine
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 36)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .onReceive(clock) { date in
            now = date
        }
    }

    // MARK: 背景

    private var backgroundLayer: some View {
        ZStack {
            QuietPalette.bgBase.ignoresSafeArea()

            // 顶部极淡的月晕：低亮度、无高光，只暗示"夜里"。
            RadialGradient(
                colors: [
                    QuietPalette.color(0x2F4E68, opacity: 0.28),
                    QuietPalette.color(0x2F4E68, opacity: 0.0)
                ],
                center: .top,
                startRadius: 10,
                endRadius: 320
            )
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    // MARK: 时间

    private var timeBlock: some View {
        VStack(spacing: 8) {
            Text(now, format: .dateTime.hour().minute())
                .font(.system(size: 68, weight: .light, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(QuietPalette.textPrimary)
                .opacity(0.92)

            Text(now, format: .dateTime.month().day().weekday(.wide))
                .font(.footnote)
                .foregroundStyle(QuietPalette.textTertiary)
        }
        .padding(.top, 24)
    }

    // MARK: 状态摘要

    private var statusBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            statusRow(
                icon: "hand.raised",
                title: consentSummaryTitle,
                detail: consentSummaryDetail,
                tint: consent.committedCount > 0 ? QuietPalette.accent : QuietPalette.textTertiary
            )

            Divider().overlay(QuietPalette.stroke)

            statusRow(
                icon: baselineReady ? "chart.line.uptrend.xyaxis" : "moon.zzz",
                title: baselineTitle,
                detail: baselineDetail,
                tint: baselineReady ? QuietPalette.accent : QuietPalette.caution
            )

            Divider().overlay(QuietPalette.stroke)

            statusRow(
                icon: "speaker.wave.2",
                title: L.nightStateHint(L.stateTitle(session.snapshot.state)),
                detail: L.stateSubtitle(session.snapshot.state),
                tint: QuietPalette.stateColor(session.snapshot.state)
            )
        }
        .quietSurface()
    }

    private func statusRow(icon: String, title: String, detail: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(tint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(QuietPalette.textPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(QuietPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 启动

    private var startBlock: some View {
        Button {
            onStart()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "moon.stars.fill")
                    .font(.title3)
                    .foregroundStyle(QuietPalette.accent)
                Text(L.nightStart)
                    .font(.title3.weight(.light))
                    .foregroundStyle(QuietPalette.textPrimary)
                Text(L.nightSubtitle)
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(QuietPalette.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(QuietPalette.accentMuted, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(L.nightStart))
    }

    // MARK: 次要入口

    @ViewBuilder
    private var secondaryActions: some View {
        HStack(spacing: 14) {
            if let onOpenTrends {
                secondaryButton(title: L.nightOpenTrends, icon: "chart.xyaxis.line", action: onOpenTrends)
            }
            if let onOpenSettings {
                secondaryButton(title: L.nightOpenSettings, icon: "slider.horizontal.3", action: onOpenSettings)
            }
            if let onExit {
                secondaryButton(title: L.nightExit, icon: "xmark", action: onExit)
            }
        }
    }

    private func secondaryButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.footnote)
                Text(title)
                    .font(.caption2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .foregroundStyle(QuietPalette.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(QuietPalette.bgElevated.opacity(0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(QuietPalette.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: 声明

    private var disclaimerLine: some View {
        Text(L.appDisclaimerShort)
            .font(.caption2)
            .foregroundStyle(QuietPalette.textTertiary)
            .multilineTextAlignment(.center)
            .padding(.top, 8)
    }

    // MARK: 派生状态

    private var consentSummaryTitle: String {
        consent.committedCount > 0
            ? L.nightConsentSummary(consent.committedCount)
            : L.nightConsentNone
    }

    private var consentSummaryDetail: String {
        if consent.committedCount == 0 {
            return L.consentSubtitle
        }
        let names = consent.committed.granted
            .sorted { $0.rawValue < $1.rawValue }
            .map { L.kindName($0) }
        return names.joined(separator: " · ")
    }

    private var baselineReady: Bool {
        baselineProvider.baseline?.isReady ?? false
    }

    private var baselineTitle: String {
        baselineReady ? L.nightBaselineReady : L.nightBaselinePending(remainingNights)
    }

    private var baselineDetail: String {
        baselineReady
            ? L.nightBaselineReadyDetail
            : L.nightBaselineHint
    }

    /// 距离 7 夜基线满还需要几夜。
    private var remainingNights: Int {
        let count = baselineProvider.baseline?.nightCount ?? 0
        return max(0, PersonalBaseline.requiredNightCount - count)
    }
}

// MARK: - 可观察包装

/// `BaselineProviding` 是只读协议，SwiftUI 需要可观察对象才能刷新，
/// 因此用这个薄包装把协议实现转成 ObservableObject。
final class BaselineProvidingBox: ObservableObject {
    @Published private(set) var baseline: PersonalBaseline?

    private let provider: BaselineProviding

    init(provider: BaselineProviding) {
        self.provider = provider
        self.baseline = provider.baseline
    }

    /// 刷新（算法层更新基线后调用）。
    func refresh() {
        baseline = provider.baseline
    }
}

// MARK: - 会话控制器包装

/// 把 `QualitySessionControlling` 协议包装成可观察对象，供 SwiftUI 订阅。
final class SessionController: ObservableObject {
    @Published private(set) var snapshot = SessionSnapshot()

    private let driver: QualitySessionControlling

    init(driver: QualitySessionControlling) {
        self.driver = driver
        self.snapshot = driver.snapshot
        driver.onSnapshot = { [weak self] newSnapshot in
            self?.snapshot = newSnapshot
        }
    }

    func start() { driver.start() }
    func pause() { driver.pause() }
    func resume() { driver.resume() }
    func stop() { driver.stop() }
}

// MARK: - 预览

#Preview("夜间模式 · 基线未建立") {
    let dose = DoseSettings()
    let provider = LocalBaselineProvider(nightCount: 2)
    let consent = ConsentManager()
    consent.applyPreviewState(granted: [.activity, .heartRate, .respiratoryRate],
                              read: [.activity, .heartRate, .respiratoryRate])
    return NightModeView(
        consent: consent,
        baselineProvider: BaselineProvidingBox(provider: provider),
        session: SessionController(driver: SimulatedQualitySession(dose: dose)),
        dose: dose
    )
    .preferredColorScheme(.dark)
}

#Preview("夜间模式 · 未授权") {
    let dose = DoseSettings()
    return NightModeView(
        consent: ConsentManager(),
        baselineProvider: BaselineProvidingBox(provider: LocalBaselineProvider(nightCount: 0)),
        session: SessionController(driver: SimulatedQualitySession(dose: dose)),
        dose: dose
    )
    .preferredColorScheme(.dark)
}

#Preview("夜间模式 · 全屏无次要入口") {
    let dose = DoseSettings()
    let provider = LocalBaselineProvider(nightCount: 7)
    return NightModeView(
        consent: ConsentManager(),
        baselineProvider: BaselineProvidingBox(provider: provider),
        session: SessionController(driver: SimulatedQualitySession(dose: dose)),
        dose: dose,
        showsSecondaryActions: false
    )
    .preferredColorScheme(.dark)
}
