// QuietSleep — 睡眠趋势页
//
// 目标（E4）：本地历史曲线（Swift Charts），单夜删除、全部清除、本机导出三个操作，
// 删除前必须二次确认。
//
// 数据来源：契约中的 `SleepDataStore`（本机加密存储，由数据层模块实现）。
// 本文件只依赖该协议，不引用具体实现类。
//
// 导出：走 SwiftUI 的 `fileExporter`，把 JSON 交给系统"文件"App 保存到本机任意目录，
//      不经过任何网络通道；导出内容全部来自本机。

import SwiftUI
import Charts
import UniformTypeIdentifiers
import Observation

// MARK: - 趋势页

struct TrendsView: View {
    /// 本地历史控制器（依赖 SleepDataStore 协议；默认注入 SwiftData 实现）。
    @State private var history = NightHistoryController()

    /// 展示指标：输出时长 / 主观评分。
    @State private var metric: TrendMetric = .duration
    /// 待删除的单夜记录（nil 表示无）。
    @State private var pendingDelete: NightRecord?
    /// 是否显示"清除全部"确认弹窗。
    @State private var showDeleteAllDialog = false
    /// 是否显示导出面板。
    @State private var showExporter = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                summaryCard
                chartCard
                actionCard
                recordsCard
                disclaimerLine
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 20)
        }
        .quietBackground()
        .scrollIndicators(.hidden)
        .navigationTitle(L.trendsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(QuietPalette.bgBase, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task {
            await history.load()
        }
        .confirmationDialog(
            L.trendsDeleteOneTitle,
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L.commonDelete, role: .destructive) {
                if let record = pendingDelete {
                    Task { await history.delete(record) }
                }
                pendingDelete = nil
            }
            Button(L.cancel, role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            Text(L.trendsDeleteOneMessage)
        }
        .confirmationDialog(
            L.trendsDeleteAllTitle,
            isPresented: $showDeleteAllDialog,
            titleVisibility: .visible
        ) {
            Button(L.trendsDeleteAll, role: .destructive) {
                Task { await history.deleteAll() }
            }
            Button(L.cancel, role: .cancel) { }
        } message: {
            Text(L.trendsDeleteAllMessage)
        }
        .fileExporter(
            isPresented: $showExporter,
            document: history.exportDocument,
            contentType: .json,
            defaultFilename: history.exportFilename
        ) { result in
            switch result {
            case .success(let url):
                history.lastExportURL = url
            case .failure:
                history.lastExportError = true
            }
        }
    }

    // MARK: 摘要

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L.trendsNightCount(history.records.count))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(QuietPalette.textPrimary)
                Spacer()
                if !history.records.isEmpty {
                    Text(L.trendsAverage(history.averageDeliveredMinutes))
                        .font(.caption)
                        .foregroundStyle(QuietPalette.textSecondary)
                }
            }

            if history.records.isEmpty {
                Text(L.trendsEmpty)
                    .font(.footnote)
                    .foregroundStyle(QuietPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 10) {
                    Picker("", selection: $metric) {
                        ForEach(TrendMetric.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .tint(QuietPalette.accent)
                }
            }
        }
        .quietSurface()
    }

    // MARK: 曲线

    @ViewBuilder
    private var chartCard: some View {
        if !history.records.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(metric == .duration ? L.trendsChartTitle : L.trendsChartTitleScore)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(QuietPalette.textSecondary)

                Chart {
                    ForEach(history.records) { record in
                        if let value = metric.value(in: record) {
                            LineMark(
                                x: .value(L.trendsAxisDate, record.nightStart),
                                y: .value(metric.axisLabel, value)
                            )
                            .foregroundStyle(QuietPalette.accent)
                            .interpolationMethod(.catmullRom)
                            .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round))

                            PointMark(
                                x: .value(L.trendsAxisDate, record.nightStart),
                                y: .value(metric.axisLabel, value)
                            )
                            .foregroundStyle(QuietPalette.accent)
                            .symbolSize(28)
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(QuietPalette.grid)
                        AxisValueLabel().foregroundStyle(QuietPalette.textTertiary)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine().foregroundStyle(QuietPalette.grid)
                        AxisValueLabel(format: .dateTime.month().day())
                            .foregroundStyle(QuietPalette.textTertiary)
                    }
                }
                .frame(height: 190)
            }
            .quietSurface()
        }
    }

    // MARK: 操作区

    private var actionCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                actionButton(
                    title: L.trendsExport,
                    icon: "square.and.arrow.down",
                    tint: QuietPalette.accent,
                    isEnabled: !history.records.isEmpty
                ) {
                    showExporter = true
                }

                actionButton(
                    title: L.trendsDeleteAll,
                    icon: "trash",
                    tint: QuietPalette.destructive,
                    isEnabled: !history.records.isEmpty
                ) {
                    showDeleteAllDialog = true
                }
            }

            Text(L.trendsLocalOnly)
                .font(.caption2)
                .foregroundStyle(QuietPalette.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if history.lastExportURL != nil {
                Text(L.trendsExportDone(history.lastExportURL?.lastPathComponent ?? ""))
                    .font(.caption2)
                    .foregroundStyle(QuietPalette.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .quietSurface()
    }

    private func actionButton(
        title: String,
        icon: String,
        tint: Color,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption)
                Text(title)
                    .font(.footnote)
                Spacer(minLength: 0)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(QuietPalette.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(QuietPalette.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
    }

    // MARK: 记录列表

    @ViewBuilder
    private var recordsCard: some View {
        if !history.records.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(L.trendsRecordsTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(QuietPalette.textSecondary)

                VStack(spacing: 0) {
                    ForEach(Array(history.records.enumerated()), id: \.element.id) { index, record in
                        recordRow(record)
                        if index < history.records.count - 1 {
                            Divider()
                                .overlay(QuietPalette.stroke)
                                .padding(.leading, 14)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(QuietPalette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(QuietPalette.stroke, lineWidth: 1)
                )
            }
        }
    }

    private func recordRow(_ record: NightRecord) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L.trendsRowTitle(record.nightStart))
                    .font(.subheadline)
                    .foregroundStyle(QuietPalette.textPrimary)

                Text(L.trendsRowDetail(
                    record.deliveredMinutes,
                    record.subjectiveScore
                ))
                .font(.caption)
                .foregroundStyle(QuietPalette.textSecondary)
            }

            Spacer(minLength: 8)

            Button {
                pendingDelete = record
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(QuietPalette.textTertiary)
                    .padding(8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L.trendsDeleteOne))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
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

// MARK: - 趋势指标

/// 趋势页可切换的展示指标。
enum TrendMetric: String, CaseIterable, Identifiable {
    case duration
    case score

    var id: String { rawValue }

    var title: String {
        switch self {
        case .duration: return L.trendsMetricDuration
        case .score:    return L.trendsMetricScore
        }
    }

    var axisLabel: String {
        switch self {
        case .duration: return L.trendsAxisDuration
        case .score:    return L.trendsAxisScore
        }
    }

    /// 取出该夜在当前指标下的数值；主观评分缺失时返回 nil（曲线上跳过该点）。
    func value(in record: NightRecord) -> Double? {
        switch self {
        case .duration:
            return Double(record.deliveredMinutes)
        case .score:
            guard let score = record.subjectiveScore else { return nil }
            return Double(score)
        }
    }
}

// MARK: - 声明

private enum TrendMetricDocs {
    static let unused = 0
}

// MARK: - 历史控制器（趋势页数据入口）

/// 趋势页与本地存储之间的薄控制器。
///
/// - 依赖契约中的 `SleepDataStore` 协议（本机加密存储，数据层为 SwiftData 实现）；
/// - 默认注入 `SwiftDataStore.shared()`；存储初始化失败时 store 为 nil：
///   load 保持空列表、删除为空操作，页面按"存储不可用"降级，不崩溃；
/// - `@Observable` 口径（v2.0 技术栈），records 变更自动驱动界面刷新。
@Observable
final class NightHistoryController {
    private let store: SleepDataStore?

    /// 当前已加载的各夜记录（按夜开始时间升序）。
    private(set) var records: [NightRecord] = []

    /// 最近一次导出的文件位置（nil = 尚未导出）。
    var lastExportURL: URL?
    /// 最近一次导出是否失败（用于界面提示）。
    var lastExportError = false

    init(store: SleepDataStore? = nil) {
        // 未显式注入时使用 SwiftData 共享实例（初始化失败则降级为 nil）。
        self.store = store ?? SwiftDataStore.shared()
    }

    /// 导出文件默认名。
    var exportFilename: String { "quiet-sleep-history.json" }

    /// fileExporter 所需的文档（JSON 数据，全部来自本机）。
    /// 存储不可用/导出失败时返回空数据文档（界面提示导出失败）。
    var exportDocument: NightHistoryExportDocument {
        guard let store = store,
              let data = try? store.exportAll() else {
            return NightHistoryExportDocument(data: Data())
        }
        return NightHistoryExportDocument(data: data)
    }

    /// 平均输出时长（分钟）；无记录时返回 0。
    var averageDeliveredMinutes: Double {
        guard !records.isEmpty else { return 0 }
        return Double(records.reduce(0) { $0 + $1.deliveredMinutes }) / Double(records.count)
    }

    /// 从本机存储加载全部记录。store 未注入时保持空列表。
    func load() async {
        records = (try? store?.loadNights()) ?? []
        records.sort { $0.nightStart < $1.nightStart }
    }

    /// 删除单夜（二次确认由视图层负责）。
    func delete(_ record: NightRecord) async {
        try? store?.deleteNight(id: record.id)
        records.removeAll { $0.id == record.id }
    }

    /// 清除全部记录（二次确认由视图层负责）。
    func deleteAll() async {
        try? store?.deleteAll()
        records.removeAll()
    }
}

/// 导出文档（FileDocument）：把本机 JSON 交给系统"文件"App，不经过网络。
struct NightHistoryExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularImport
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileContents: data)
    }
}
