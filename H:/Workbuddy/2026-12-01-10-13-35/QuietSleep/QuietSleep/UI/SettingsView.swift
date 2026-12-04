// QuietSleep — 设置页
//
// 目标（E5/G3）：集中承载五类入口——
//   1. 授权管理：6 类 DataKind 逐项状态展示 + 进入逐项授权页 + 撤回全部；
//   2. 剂量上限：单次 / 全夜软上限调整（受 DoseLimits 硬上限 45 / 240 分钟约束）；
//   3. 免责声明：常驻入口，随时可读；
//   4. 恢复购买：走 PurchaseManaging 协议（StoreKit 交易核验由 Store 模块负责）；
//   5. 家庭共享：Apple 原生共享机制说明（上限 6 人，无邀请码）。
//
// 视觉：沿用 QuietPalette 夜间低亮度配色——深色底、低饱和月夜蓝强调、
// 破坏性操作仅小面积砖红文字；不做大面积实心填充。
//
// 文案：全部走 L.t("key", "中文") 兜底模式；已存在的键优先复用
// （QuietLocalization.swift 的 settings.* 段），新增键直接以兜底形式调用。

import SwiftUI

// MARK: - 设置页

struct SettingsView: View {
    @ObservedObject var consent: ConsentManager
    @ObservedObject var dose: DoseSettings

    /// 购买管理器（Store 模块注入）；为 nil 时隐藏购买相关区块（预览/降级场景）。
    var purchases: PurchaseManaging? = nil

    /// 打开逐项授权页（由 RootView 导航到 ConsentView）。
    var onOpenConsent: (() -> Void)?

    /// 当前版本号（由 App 注入；未注入时显示占位）。
    var appVersion: String = "1.0.0"

    // MARK: 交互状态

    @State private var showDisclaimer = false
    @State private var showRevokeConfirm = false
    @State private var isRestoring = false
    @State private var restoreMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header

                consentSection
                privacySection
                doseSection
                if let purchases { purchaseSection }
                aboutSection
                disclaimerLine
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .quietBackground()
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showDisclaimer) {
            DisclaimerSheet(appVersion: appVersion)
        }
        .confirmationDialog(
            L.t("settings.revoke.title", "撤回全部授权"),
            isPresented: $showRevokeConfirm
        ) {
            Button(L.t("settings.revoke.action", "确认撤回"), role: .destructive) {
                Task { await consent.revokeAll() }
            }
            Button(L.cancel, role: .cancel) {}
        } message: {
            Text(L.t("settings.revoke.message",
                     "撤回后不再读取任何健康数据，仅保留手动声景功能。已采集的本地记录可随时清除。"))
        }
    }

    // MARK: 标题

    private var header: some View {
        VStack(spacing: 6) {
            Text(L.settingsTitle)
                .font(.title2.weight(.light))
                .foregroundStyle(QuietPalette.textPrimary)
            Text(L.t("settings.subtitle",
                     "默认离线 · 无需账号 · 数据只保存在本机"))
                .font(.footnote)
                .foregroundStyle(QuietPalette.textTertiary)
        }
        .padding(.top, 8)
    }

    // MARK: 授权与隐私

    private var consentSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(L.settingsConsentSection, icon: "lock.shield")

            // 6 类数据逐项状态
            ForEach(DataKind.allCases.sorted { $0.rawValue < $1.rawValue }, id: \.self) { kind in
                consentKindRow(kind)
            }

            if let onOpenConsent {
                Button {
                    onOpenConsent()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.right.and.arrow.down.forward")
                            .font(.footnote)
                        Text(L.settingsConsentValue)
                            .font(.subheadline)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .foregroundStyle(QuietPalette.textTertiary)
                    }
                    .foregroundStyle(QuietPalette.accent)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(QuietPalette.bgElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(QuietPalette.accentMuted, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            Button {
                showRevokeConfirm = true
            } label: {
                Text(L.consentRevokeAll)
                    .font(.caption)
                    .foregroundStyle(QuietPalette.destructive)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
        .quietSurface()
    }

    /// 单类数据的状态行：已授权（月夜蓝）/ 未授权（弱灰）。
    private func consentKindRow(_ kind: DataKind) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "dot.circle")
                .font(.caption)
                .foregroundStyle(consent.isCommitted(kind) ? QuietPalette.accent : QuietPalette.textTertiary)
                .frame(width: 18)

            Text(L.kindName(kind))
                .font(.subheadline)
                .foregroundStyle(QuietPalette.textPrimary)

            Spacer(minLength: 8)

            Text(consent.isCommitted(kind)
                 ? L.consentBadgeActive
                 : L.t("settings.consent.off", "未授权"))
                .font(.caption2)
                .foregroundStyle(consent.isCommitted(kind)
                                 ? QuietPalette.accent
                                 : QuietPalette.textTertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(consent.isCommitted(kind)
                              ? QuietPalette.accent.opacity(0.14)
                              : QuietPalette.stroke.opacity(0.5))
                )
        }
    }

    // MARK: 隐私与数据

    private var privacySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L.settingsPrivacy, icon: "doc.text")
            Text(L.settingsPrivacyBody)
                .font(.footnote)
                .foregroundStyle(QuietPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .quietSurface()
    }

    // MARK: 剂量上限

    private var doseSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                sectionTitle(L.settingsDoseSection, icon: "gauge")
                Spacer()
                Text(L.fmt("settings.dose.hard",
                           "硬上限 %d / %d 分钟，任何设置都不能突破。",
                           dose.hardLimits.maxSingleSessionMinutes,
                           dose.hardLimits.maxNightlyMinutes))
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
            }

            doseSlider(
                title: L.settingsDoseSession,
                value: dose.singleSessionMinutes,
                range: dose.singleRange
            ) { newValue in
                dose.singleSessionMinutes = newValue
                dose.persist()
            }

            doseSlider(
                title: L.settingsDoseNight,
                value: dose.nightlyMinutes,
                range: dose.nightlyRange
            ) { newValue in
                dose.nightlyMinutes = newValue
                dose.persist()
            }

            Text(L.t("settings.dose.note",
                     "调整后立即生效；超出硬上限的值会被自动收敛到上限内。"))
                .font(.caption2)
                .foregroundStyle(QuietPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .quietSurface()
    }

    /// 剂量滑块：深底细描边，数值用等宽数字，刻度不喧哗。
    private func doseSlider(title: String, value: Int, range: ClosedRange<Int>,
                            onChanged: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(QuietPalette.textPrimary)
                Spacer()
                Text("\(value)")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(QuietPalette.accent)
                Text(L.minutes)
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.textTertiary)
            }

            Slider(
                value: Binding(
                    get: { Double(value) },
                    set: { onChanged(Int($0.rounded())) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 1
            )
            .tint(QuietPalette.accent)
        }
    }

    // MARK: 购买与家庭共享

    private var purchaseSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(L.t("settings.purchase.title", "购买与家庭共享"), icon: "person.2")

            Button {
                restorePurchases()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.footnote)
                    Text(isRestoring
                         ? L.t("settings.restore.loading", "恢复中…")
                         : L.t("settings.restore.action", "恢复购买"))
                        .font(.subheadline)
                }
                .foregroundStyle(QuietPalette.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(QuietPalette.bgElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(QuietPalette.stroke, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(isRestoring)

            if let restoreMessage {
                Text(restoreMessage)
                    .font(.caption)
                    .foregroundStyle(QuietPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            familyCard
        }
        .quietSurface()
    }

    /// 家庭共享说明：原生机制、上限 6 人、无邀请码。
    private var familyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "house")
                    .font(.footnote)
                    .foregroundStyle(QuietPalette.accent)
                Text(L.t("settings.family.title", "家庭共享"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(QuietPalette.textPrimary)
            }

            Text(L.t("settings.family.body",
                     "家庭版走 Apple 原生家庭共享机制：购买后，同一家庭组的成员（最多 6 人）都可使用，无需邀请码，也不需要联网激活。"))
                .font(.footnote)
                .foregroundStyle(QuietPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(L.t("settings.family.note",
                     "家庭共享由 Apple 家庭组管理，成员变动请在系统「设置」中调整；本应用不收集任何家庭成员信息。"))
                .font(.caption2)
                .foregroundStyle(QuietPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(QuietPalette.bgElevated)
        )
    }

    // MARK: 关于

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(L.settingsAboutSection, icon: "info.circle")

            row(title: L.fmt(L.settingsVersion, "版本 %@", appVersion),
                value: nil)

            Button {
                showDisclaimer = true
            } label: {
                HStack {
                    Text(L.settingsDisclaimer)
                        .font(.subheadline)
                        .foregroundStyle(QuietPalette.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote)
                        .foregroundStyle(QuietPalette.textTertiary)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .quietSurface()
    }

    // MARK: 常驻声明

    private var disclaimerLine: some View {
        Text(L.appDisclaimerShort)
            .font(.caption2)
            .foregroundStyle(QuietPalette.textTertiary)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
    }

    // MARK: 区块标题

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(QuietPalette.textSecondary)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(QuietPalette.textSecondary)
        }
    }

    private func row(title: String, value: String?) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(QuietPalette.textPrimary)
            Spacer()
            if let value {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(QuietPalette.textSecondary)
            }
        }
    }

    // MARK: 恢复购买

    /// 走 PurchaseManaging 协议；Store 模块负责交易核验与权益落地。
    /// @MainActor：按钮回调在主线程触发，Task 继承 actor 隔离，
    /// 保证 isRestoring / restoreMessage 的写入始终在主线程。
    @MainActor
    private func restorePurchases() {
        guard let purchases else { return }
        isRestoring = true
        restoreMessage = nil
        Task {
            do {
                let entitlements = try await purchases.restorePurchases()
                restoreMessage = entitlementsSummary(entitlements)
            } catch {
                restoreMessage = L.t("settings.restore.failed",
                                     "恢复购买失败，请稍后重试")
            }
            isRestoring = false
        }
    }

    /// 权益摘要：买断/订阅状态 + 家庭人数。
    private func entitlementsSummary(_ entitlements: Entitlements) -> String {
        var active: [String] = []
        if entitlements.hasLifetime { active.append(L.t("entitlement.lifetime", "终身买断")) }
        if entitlements.hasYearly { active.append(L.t("entitlement.yearly", "年度订阅")) }
        if entitlements.hasMonthly { active.append(L.t("entitlement.monthly", "月度订阅")) }

        var text: String
        if active.isEmpty {
            text = L.t("settings.restore.none",
                       "未找到购买记录。请确认使用购买时的同一 Apple 账号登录。")
        } else {
            text = L.t("settings.restore.done", "已恢复：%@")
               .replacingOccurrences(of: "%@", with: active.joined(separator: " · "))
        }

        if entitlements.isFamilyPlan {
            text += "\n" + L.fmt("settings.family.members",
                                 "家庭共享：%d / %d 人",
                                 entitlements.familyMembers,
                                 entitlements.maxFamilyMembers)
        }
        return text
    }
}

// MARK: - 免责声明弹层

/// 关于与免责声明：七条常驻内容，与 QuietLocalization 的 disclaimerItems 同源。
struct DisclaimerSheet: View {
    var appVersion: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L.disclaimerTitle)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(QuietPalette.textPrimary)

                    Text(L.fmt(L.settingsVersion, "版本 %@", appVersion))
                        .font(.caption2)
                        .foregroundStyle(QuietPalette.textTertiary)

                    ForEach(Array(L.disclaimerItems.enumerated()), id: \.offset) { index, item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(index + 1)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(QuietPalette.accent)
                            Text(item)
                                .font(.footnote)
                                .foregroundStyle(QuietPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 6)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .quietBackground()
            .scrollIndicators(.hidden)
            .navigationTitle(L.settingsDisclaimer)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L.done) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 预览

#Preview("设置 · 已授权 3 项 + 家庭版") {
    let consent = ConsentManager()
    consent.applyPreviewState(
        granted: [.activity, .heartRate, .respiratoryRate],
        read: [.activity, .heartRate, .respiratoryRate]
    )
    return SettingsView(
        consent: consent,
        dose: DoseSettings()
    )
    .preferredColorScheme(.dark)
}

#Preview("设置 · 未授权") {
    SettingsView(
        consent: ConsentManager(),
        dose: DoseSettings()
    )
    .preferredColorScheme(.dark)
}
