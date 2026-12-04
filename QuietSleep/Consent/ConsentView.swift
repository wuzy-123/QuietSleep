// QuietSleep — 分层同意页
//
// 交互要点（E1）：
//   1. 6 类数据逐项开关，默认全部关闭。
//   2. 每项必须先点开「说明书」并确认已阅读，该项开关才可开启（ConsensusManager 侧强制）。
//   3. 顶部「点击同意」为总确认按钮：开关的改动先进入草稿，未点总确认前不生效。
//      点总确认后弹出二次确认对话框，明示将要开启/关闭的项目。
//   4. 「撤回全部授权」为常驻入口，带二次确认。
//
// 视觉：深色低亮度；开关使用低饱和强调色；不使用鲜红，破坏性操作用砖红小字。

import SwiftUI

// MARK: - 分层同意页

struct ConsentView: View {
    @ObservedObject var consent: ConsentManager

    /// 正在查看说明书的类别（nil 表示未打开）。
    @State private var manualKind: ManualTarget?
    /// 总确认前的二次确认弹窗。
    @State private var showConfirmDialog = false
    /// 撤回全部授权的二次确认弹窗。
    @State private var showRevokeDialog = false
    /// 隐私与使用说明书弹窗。
    @State private var showPolicy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                confirmBar
                noticeArea
                kindList
                revokeArea
                footer
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
        }
        .quietBackground()
        .scrollIndicators(.hidden)
        .sheet(item: $manualKind) { target in
            ConsentManualSheet(kind: target.kind) {
                consent.markManualRead(target.kind)
            }
        }
        .sheet(isPresented: $showPolicy) {
            ConsentPolicySheet()
        }
        .confirmationDialog(
            L.consentConfirmTitle,
            isPresented: $showConfirmDialog,
            titleVisibility: .visible
        ) {
            if !consent.newlyEnabled.isEmpty {
                Button(L.consentConfirmAction) {
                    Task { await consent.confirmDraft() }
                }
            }
            Button(L.cancel, role: .cancel) { }
        } message: {
            Text(confirmMessage)
        }
        .confirmationDialog(
            L.consentRevokeTitle,
            isPresented: $showRevokeDialog,
            titleVisibility: .visible
        ) {
            Button(L.consentRevokeAll, role: .destructive) {
                Task { await consent.revokeAll() }
            }
            Button(L.cancel, role: .cancel) { }
        } message: {
            Text(L.consentRevokeMessage)
        }
        .onAppear {
            consent.resetDraftToCommitted()
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L.consentTitle)
                .font(.title2.weight(.semibold))
                .foregroundStyle(QuietPalette.textPrimary)

            Text(L.consentSubtitle)
                .font(.footnote)
                .foregroundStyle(QuietPalette.textSecondary)

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.caption)
                Text(L.appDisclaimerShort)
                    .font(.caption)
            }
            .foregroundStyle(QuietPalette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 顶部总确认按钮

    /// 总确认按钮：待确认项数量可见，未点击前草稿不生效。
    private var confirmBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                if consent.hasPendingChanges {
                    showConfirmDialog = true
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield")
                        .font(.body)
                    Text(confirmButtonTitle)
                        .font(.body.weight(.medium))
                    Spacer(minLength: 8)
                    if consent.pendingCount > 0 {
                        Text("\(consent.pendingCount)")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(QuietPalette.accentMuted))
                            .foregroundStyle(QuietPalette.textPrimary)
                    }
                }
                .foregroundStyle(QuietPalette.textPrimary)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(consent.hasPendingChanges ? QuietPalette.accentMuted : QuietPalette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(QuietPalette.stroke, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(!consent.hasPendingChanges || consent.isRequestingSystemAuth)
            .opacity(consent.hasPendingChanges ? 1 : 0.55)

            Text(L.consentSectionFooter)
                .font(.caption)
                .foregroundStyle(QuietPalette.textTertiary)
        }
        .quietSurface()
    }

    private var confirmButtonTitle: String {
        consent.pendingCount > 0
            ? L.consentConfirmPending(consent.pendingCount)
            : L.consentConfirmButton
    }

    /// 二次确认对话框的内容：明确列出将要开启与将要关闭的项目。
    private var confirmMessage: String {
        var parts: [String] = [L.consentConfirmMessage]
        if !consent.newlyEnabled.isEmpty {
            let names = consent.newlyEnabled.sorted { $0.rawValue < $1.rawValue }.map { L.kindName($0) }
            parts.append("将开启：" + names.joined(separator: "、"))
        }
        if !consent.newlyDisabled.isEmpty {
            let names = consent.newlyDisabled.sorted { $0.rawValue < $1.rawValue }.map { L.kindName($0) }
            parts.append("将关闭：" + names.joined(separator: "、"))
        }
        return parts.joined(separator: "\n")
    }

    // MARK: 提示区

    @ViewBuilder
    private var noticeArea: some View {
        if let notice = consent.notice {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.caption)
                Text(notice.text)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(QuietPalette.caution)
            .quietSurface(padding: 12)
        }
    }

    // MARK: 数据类别列表

    private var kindList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L.consentSectionTitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(QuietPalette.textSecondary)

            VStack(spacing: 0) {
                ForEach(Array(DataKind.allCases.enumerated()), id: \.element) { index, kind in
                    ConsentKindRow(
                        kind: kind,
                        isOn: consent.isDrafted(kind),
                        isEffective: consent.isCommitted(kind),
                        hasReadManual: consent.hasReadManual(kind),
                        isPending: consent.isDrafted(kind) != consent.isCommitted(kind),
                        onToggle: { newValue in
                            consent.setDraft(kind, allowed: newValue)
                        },
                        onOpenManual: {
                            manualKind = ManualTarget(kind: kind)
                        }
                    )
                    if index < DataKind.allCases.count - 1 {
                        Divider()
                            .overlay(QuietPalette.stroke)
                            .padding(.leading, 16)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(QuietPalette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(QuietPalette.stroke, lineWidth: 1)
            )
        }
    }

    // MARK: 撤回入口

    private var revokeArea: some View {
        Button {
            showRevokeDialog = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.backward.circle")
                    .font(.body)
                Text(L.consentRevokeAll)
                    .font(.body)
                Spacer(minLength: 0)
            }
            .foregroundStyle(QuietPalette.destructive)
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(QuietPalette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(QuietPalette.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(consent.committedCount == 0)
        .opacity(consent.committedCount == 0 ? 0.5 : 1)
    }

    // MARK: 页脚

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                showPolicy = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text")
                        .font(.footnote)
                    Text(L.consentPolicyButton)
                        .font(.footnote)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption)
                }
                .foregroundStyle(QuietPalette.accent)
            }
            .buttonStyle(.plain)

            Text(L.appDisclaimerShort)
                .font(.caption2)
                .foregroundStyle(QuietPalette.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 单项数据行

/// 6 类数据中的一行。
/// 防误触：未阅读说明书时开关不可用，且给出明确提示文案。
struct ConsentKindRow: View {
    let kind: DataKind
    let isOn: Bool
    let isEffective: Bool
    let hasReadManual: Bool
    let isPending: Bool
    let onToggle: (Bool) -> Void
    let onOpenManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(L.kindName(kind))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(QuietPalette.textPrimary)

                        if isPending {
                            Text(L.consentBadgePending)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(QuietPalette.accentMuted))
                                .foregroundStyle(QuietPalette.textSecondary)
                        } else if isEffective {
                            Text(L.consentBadgeActive)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(QuietPalette.accentMuted))
                                .foregroundStyle(QuietPalette.textSecondary)
                        }
                    }

                    Text(L.kindPurpose(kind))
                        .font(.caption)
                        .foregroundStyle(QuietPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                Toggle("", isOn: Binding(get: { isOn }, set: { onToggle($0) }))
                    .labelsHidden()
                    .tint(QuietPalette.accent)
                    .disabled(!hasReadManual)
            }

            HStack(spacing: 10) {
                Button {
                    onOpenManual()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: hasReadManual ? "doc.text" : "doc.badge.ellipsis")
                            .font(.caption)
                        Text(hasReadManual ? L.consentManualTitle : L.consentManualButton)
                            .font(.caption)
                    }
                    .foregroundStyle(hasReadManual ? QuietPalette.textSecondary : QuietPalette.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(QuietPalette.bgElevated)
                    )
                }
                .buttonStyle(.plain)

                if !hasReadManual {
                    Text(L.consentNeedReadManual)
                        .font(.caption2)
                        .foregroundStyle(QuietPalette.caution)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

// MARK: - 说明书弹窗

/// 说明书弹窗的目标包装（供 `.sheet(item:)` 使用）。
/// 不给 Contracts.swift 中的 `DataKind` 追加 Identifiable 一致性，
/// 避免与其他并行模块对同一类型的扩展产生重复声明。
struct ManualTarget: Identifiable {
    let kind: DataKind
    var id: String { kind.rawValue }
}
/// 单项数据的说明书。必须点击「我已阅读」才算完成阅读。
struct ConsentManualSheet: View {
    let kind: DataKind
    let onRead: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(L.kindName(kind))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(QuietPalette.textPrimary)

                    manualBlock(title: L.consentManualWhat, body: L.kindPurpose(kind))
                    manualBlock(title: L.consentManualSource, body: L.kindSource)
                    manualBlock(title: L.consentManualLocal, body: L.kindLocalOnly)
                    manualBlock(title: L.consentManualRetention, body: L.kindRetention)
                    manualBlock(title: L.consentManualRevoke, body: L.kindRevoke)

                    Text(L.appDisclaimerShort)
                        .font(.caption2)
                        .foregroundStyle(QuietPalette.textTertiary)
                        .padding(.top, 4)
                }
                .padding(20)
            }
            .quietBackground()
            .navigationTitle(L.consentManualTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.consentManualRead) {
                        onRead()
                        dismiss()
                    }
                    .tint(QuietPalette.accent)
                }
            }
            .toolbarBackground(QuietPalette.bgElevated, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(QuietPalette.bgBase)
    }

    private func manualBlock(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(QuietPalette.textSecondary)
            Text(body)
                .font(.callout)
                .foregroundStyle(QuietPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .quietSurface(padding: 14)
    }
}

// MARK: - 隐私与使用说明书弹窗

struct ConsentPolicySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(L.consentPolicyBody)
                        .font(.callout)
                        .foregroundStyle(QuietPalette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(L.appDisclaimerShort)
                        .font(.caption)
                        .foregroundStyle(QuietPalette.textTertiary)
                }
                .padding(20)
            }
            .quietBackground()
            .navigationTitle(L.consentPolicyTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L.close) { dismiss() }
                        .tint(QuietPalette.accent)
                }
            }
            .toolbarBackground(QuietPalette.bgElevated, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(QuietPalette.bgBase)
    }
}

// MARK: - 预览

#Preview("分层同意页 · 未确认") {
    ConsentView(consent: ConsentManager())
        .preferredColorScheme(.dark)
}

#Preview("分层同意页 · 已确认 3 项") {
    let manager = ConsentManager()
    manager.applyPreviewState(granted: [.activity, .heartRate, .respiratoryRate],
                              read: [.activity, .heartRate, .respiratoryRate])
    return ConsentView(consent: manager)
        .preferredColorScheme(.dark)
}
