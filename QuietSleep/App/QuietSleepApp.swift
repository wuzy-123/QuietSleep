// 静眠 — App 入口（@main + 根视图）
//
// 职责：
//   1. `@main` 入口：注册生命周期、注入共享单例；
//   2. 根视图：首次启动走分层同意（ConsentView），之后进主界面
//      （夜间模式/播放控制/趋势/设置四入口）；
//   3. 共享状态：ConsentManager（授权）、DoseSettings（剂量）、
//      SessionController（会话）——根视图持有，子视图注入。

import SwiftUI

// MARK: - App 入口

@main
struct QuietSleepApp: App {
    @State private var consent = ConsentManager()
    @State private var dose = DoseSettings()
    @State private var session: SessionController

    init() {
        // 属性初始器先于 self 运行，不能引用实例属性 dose；
        // 用 State 的指定初始值注入（dose 读取同一 UserDefaults，功能一致）。
        _session = State(initialValue: SessionController(
            driver: SimulatedQualitySession(dose: DoseSettings())
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                consent: consent,
                dose: dose,
                session: session
            )
        }
    }
}

// MARK: - 根视图

/// 主界面：四入口（夜间模式 / 播放控制 / 趋势 / 设置）。
///
/// 首次启动（同意未完成）先展示分层同意页；`ConsentManager.hasConfirmed`
/// 变为 true 后进入主界面。
struct RootView: View {
    @ObservedObject var consent: ConsentManager
    @ObservedObject var dose: DoseSettings
    @ObservedObject var session: SessionController

    var body: some View {
        if !consent.hasConfirmed {
            ConsentView(consent: consent)
        } else {
            MainTabView(consent: consent, dose: dose, session: session)
        }
    }
}

// MARK: - 主界面（Tab）

/// 四入口主界面。
struct MainTabView: View {
    @ObservedObject var consent: ConsentManager
    @ObservedObject var dose: DoseSettings
    @ObservedObject var session: SessionController

    var body: some View {
        TabView {
            NightModeEntryView(consent: consent, dose: dose, session: session)
                .tabItem { Label(L.nightTitle, systemImage: "moon.stars") }

            PlaybackView(session: session, dose: dose)
                .tabItem { Label(L.playbackTitle, systemImage: "waveform") }

            TrendsView()
                .tabItem { Label(L.trendsTitle, systemImage: "chart.xyaxis.line") }

            SettingsView(consent: consent, dose: dose, appVersion: "1.0.0")
                .tabItem { Label(L.settingsTitle, systemImage: "gearshape") }
        }
    }
}

// MARK: - 夜间模式入口

/// 夜间模式入口页：包装 NightModeView（全屏无 Tab），退出回到主界面。
///
/// 夜间模式是"睡前一键启动"的全屏界面；主界面 Tab 常驻底部，
/// 进入夜间模式时隐藏 Tab（全屏沉浸），退出后回到主界面。
struct NightModeEntryView: View {
    @ObservedObject var consent: ConsentManager
    @ObservedObject var dose: DoseSettings
    @ObservedObject var session: SessionController

    /// 夜间模式全屏页（进入时创建，退出时销毁）。
    @State private var nightMode: NightModeView?

    var body: some View {
        ZStack {
            if let nightMode {
                nightMode
                    .onDisappear { nightMode = nil }
            } else {
                // 入口态：主界面即夜间模式入口（Tab 页），启动按钮进入全屏。
                VStack(spacing: 24) {
                    Text(L.tabNight)
                        .font(.headline)
                        .foregroundStyle(QuietPalette.textPrimary)
                    Button {
                        nightMode = NightModeView(
                            consent: consent,
                            baselineProvider: BaselineProvidingBox(provider: LocalBaselineProvider()),
                            session: session,
                            dose: dose
                        )
                    } label: {
                        Text(L.nightModeStart)
                            .font(.headline)
                            .padding(.horizontal, 32)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
