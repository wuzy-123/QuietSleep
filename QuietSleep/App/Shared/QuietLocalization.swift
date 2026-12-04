// QuietSleep — 界面层本地化文案表（键 → 中文）
//
// 约定：
//   1. 所有文案通过 String(localized:) 取值，键为英文小写点分形式，与 G1/G2 的
//      7 语种 .strings 文件一一对应（G1 依据本表与 docs/design/ui-spec-v1.md 落地）。
//   2. 中文兜底值直接写在代码里，保证 .strings 尚未落地时界面也不会出现空串或裸键。
//   3. 严禁出现"治疗""疗效""诊断""失眠症""治愈""处方"等医疗词汇；
//      免责声明统一使用"非医疗器械""仅供放松，不替代医疗建议"的表述。
//
// 说明：默认不启用大段说明文案的逐字本地化翻译（G1/G2 负责 7 语种），
// 本文件只承担"键 → 中文"的可编译、可校对映射。

import Foundation

enum L {

    // MARK: - 通用

    static let appName = t("app.name", "静眠")
    static let appDisclaimerShort = t("app.disclaimer.short", "非医疗器械 · 仅供放松，不替代医疗建议")
    static let appTagline = t("app.tagline", "环境声掩蔽与放松助眠工具")
    static let confirm = t("common.confirm", "确定")
    static let cancel = t("common.cancel", "取消")
    static let close = t("common.close", "关闭")
    static let done = t("common.done", "完成")
    static let back = t("common.back", "返回")
    static let delete = t("common.delete", "删除")
    static let more = t("common.more", "更多")
    static let minutes = t("common.minutes", "分钟")
    static let hours = t("common.hours", "小时")
    static let saving = t("common.saving", "保存中…")
    static let loadFailed = t("common.load.failed", "本地数据读取失败")

    // MARK: - 分层同意

    static let consentTitle = t("consent.title", "数据授权")
    static let consentSubtitle = t("consent.subtitle", "默认全部关闭 · 仅在本机处理 · 可随时撤回")
    static let consentSectionTitle = t("consent.section.title", "逐项选择")
    static let consentSectionFooter = t("consent.section.footer", "未阅读说明书的项目无法开启。开关的更改在点击下方确认后才会生效。")
    static let consentManualButton = t("consent.manual.button", "说明书")
    static let consentManualTitle = t("consent.manual.title", "说明书")
    static let consentManualRead = t("consent.manual.read", "我已阅读")
    static let consentConfirmButton = t("consent.confirm.button", "点击同意")
    static func consentConfirmPending(_ count: Int) -> String {
        fmt("consent.confirm.pending", "点击同意（%d 项待确认）", count)
    }
    static let consentConfirmTitle = t("consent.confirm.dialog.title", "确认授权内容")
    static let consentConfirmMessage = t("consent.confirm.dialog.message", "确认后，系统仅会就下列项目请求读取权限；其余项目保持关闭，且不会上传。")
    static let consentConfirmAction = t("consent.confirm.dialog.action", "确认并生效")
    static let consentRevokeAll = t("consent.revoke.all", "撤回全部授权")
    static let consentRevokeTitle = t("consent.revoke.dialog.title", "撤回全部授权")
    static let consentRevokeMessage = t("consent.revoke.dialog.message", "撤回后不再读取任何健康数据，仅保留手动声景功能，已采集的本地记录可随时清除。确认撤回？")
    static let consentBadgePending = t("consent.badge.pending", "待确认")
    static let consentBadgeActive = t("consent.badge.active", "已生效")
    static let consentBadgeRead = t("consent.badge.read", "已阅读")
    static let consentNeedReadManual = t("consent.need.read.manual", "先看说明书再开启")
    static let consentManualWhat = t("consent.manual.what", "用途")
    static let consentManualSource = t("consent.manual.source", "来源")
    static let consentManualLocal = t("consent.manual.local", "处理")
    static let consentManualRetention = t("consent.manual.retention", "保留")
    static let consentManualRevoke = t("consent.manual.revoke", "撤回")
    static let consentPolicyButton = t("consent.policy.button", "查看《隐私与使用说明书》")
    static let consentPolicyTitle = t("consent.policy.title", "隐私与使用说明书")
    static let consentPolicyBody = t("consent.policy.body", """
    本应用默认不采集任何健康数据。你可逐项开启需要的数据类别，也可以随时全部撤回。
    1. 读取范围：仅从 iPhone 的「健康」App 读取你勾选的项目，App 自身不采集、不写回。
    2. 处理位置：全部计算在你的 iPhone 本机完成，App 不上传、不共享、不做云同步。
    3. 网络行为：App 默认离线。需要联网的功能（如在线更新、导出到外部服务）会逐次弹窗说明目的、字段与接收方，并由你确认后才执行。
    4. 保留期限：本地记录只保存在本机，你可随时删除单夜记录或清除全部。
    5. 撤回方式：随时在本页点击「撤回全部授权」，或在系统「健康」App 中调整 App 的数据访问。
    6. 产品性质：本应用是放松与环境声掩蔽工具，不是医疗器械、药品或诊疗工具，不用于疾病的判断、干预或缓解，不替代医生建议与药物。
    """)

    /// 系统未授予某类权限时的提示。
    static func consentSystemDenied(_ names: [String]) -> String {
        fmt("consent.notice.system", "系统未授予：%@（已自动关闭）", names.joined(separator: "、"))
    }

    static let consentSystemError = t("consent.notice.error", "系统授权未完成，已按你勾选的项目保存，可稍后在系统「健康」App 中调整。")
    static let consentStorageFailed = t("consent.notice.storage", "授权记录写入本机安全存储失败，请重试；否则重启后设置可能不保留。")

    // MARK: - 数据类别

    /// 数据类别名称。键直接取自 `DataKind.displayNameKey`（Contracts.swift 定义），
    /// 保证 G1/G2 的 .strings 与契约键完全一致。
    static func kindName(_ kind: DataKind) -> String {
        switch kind {
        case .sleepAnalysis:    return t(kind.displayNameKey, "睡眠数据（时长与阶段）")
        case .heartRate:        return t(kind.displayNameKey, "心率")
        case .hrv:              return t(kind.displayNameKey, "心率变异性")
        case .respiratoryRate:  return t(kind.displayNameKey, "呼吸率")
        case .wristTemperature: return t(kind.displayNameKey, "手腕温度")
        case .activity:         return t(kind.displayNameKey, "活动量")
        }
    }

    /// 该类数据的用途说明（中性描述，不含医疗含义）。
    static func kindPurpose(_ kind: DataKind) -> String {
        switch kind {
        case .sleepAnalysis:
            return t("consent.kind.sleep.purpose", "用于在本地生成本夜的睡眠结构与趋势曲线。")
        case .heartRate:
            return t("consent.kind.heart.purpose", "用于观察夜间心率是否趋于平稳，作为声景开启时机的参考。")
        case .hrv:
            return t("consent.kind.hrv.purpose", "用于观察夜间节律的稳定程度，仅作趋势参考。")
        case .respiratoryRate:
            return t("consent.kind.respiratory.purpose", "用于观察呼吸是否放缓，作为声景开启时机的参考。")
        case .wristTemperature:
            return t("consent.kind.temperature.purpose", "用于观察夜间体温节律的平缓变化。")
        case .activity:
            return t("consent.kind.activity.purpose", "用于判断身体是否已处于静止状态。")
        }
    }

    /// 说明书中的采集方式说明。
    static let kindSource = t("consent.manual.source", "来源：iPhone「健康」App 中已有的记录，App 只读取、不新增、不修改。")
    static let kindLocalOnly = t("consent.manual.local", "处理：仅在你的 iPhone 本机计算，结果不出机。")
    static let kindRevoke = t("consent.manual.revoke", "撤回：随时在本页关闭该项，或点击「撤回全部授权」。")
    static let kindRetention = t("consent.manual.retention", "保留：本地保存，可随时删除单夜记录或清除全部。")

    // MARK: - 夜间模式

    static let nightTitle = t("night.title", "夜间模式")
    static let nightSubtitle = t("night.subtitle", "界面已降低亮度，适合睡前操作")
    static let nightStart = t("night.start", "启动")
    static let nightStop = t("night.stop", "结束本次")
    static let nightExit = t("night.exit", "退出夜间模式")
    static func nightConsentSummary(_ count: Int) -> String {
        fmt("night.consent.summary", "已授权 %d 项数据", count)
    }
    static let nightConsentNone = t("night.consent.none", "未授权任何数据 · 仅手动声景")
    static func nightBaselinePending(_ nights: Int) -> String {
        fmt("night.baseline.pending", "基线未建立，还需 %d 夜", nights)
    }
    static let nightBaselineReady = t("night.baseline.ready", "个人基线已就绪")
    static let nightBaselineReadyDetail = t("night.baseline.ready.detail", "已基于你最近 7 夜的记录建立个人参考区间。")
    static let nightBaselineHint = t("night.baseline.hint", "连续记录 7 夜后才会启用自动调节；在此之前可手动使用。")
    static func nightStateHint(_ stateName: String) -> String {
        fmt("night.state.hint", "当前状态：%@", stateName)
    }
    static let nightOpenTrends = t("night.open.trends", "查看睡眠趋势")
    static let nightOpenSettings = t("night.open.settings", "授权与设置")
    static let nightRunning = t("night.running", "声景运行中")
    static let nightIdle = t("night.idle", "尚未启动")

    // MARK: - 播放控制

    static let playbackTitle = t("playback.title", "播放控制")
    static let playbackDoseSection = t("playback.dose.section", "剂量")
    static let playbackDoseSession = t("playback.dose.session", "本次")
    static let playbackDoseNight = t("playback.dose.night", "全夜")
    static let playbackDoseHard = t("playback.dose.hard", "硬上限 %d 分钟")
    static func playbackDoseHardNote(_ single: Int, _ nightly: Int) -> String {
        fmt("playback.dose.hard.note", "硬上限 %d / %d 分钟", single, nightly)
    }
    static func playbackDoseRemaining(_ minutes: Int) -> String {
        fmt("playback.dose.remaining", "剩余 %d 分钟", minutes)
    }
    static func playbackDoseUsed(_ minutes: Int) -> String {
        fmt("playback.dose.used", "已用 %d 分钟", minutes)
    }
    static func playbackDoseCap(_ cap: Int) -> String {
        fmt("playback.dose.cap", "上限 %d 分钟", cap)
    }
    static let playbackDoseExhausted = t("playback.dose.exhausted", "本次上限已用尽")
    static let playbackLogTitle = t("playback.log.title", "状态记录")
    static let playbackEmptyLog = t("playback.log.empty", "暂无记录")
    static let playbackStart = t("playback.start", "启动声景")
    static let playbackPause = t("playback.pause", "暂停")
    static let playbackResume = t("playback.resume", "继续")
    static let playbackStop = t("playback.stop", "结束")
    static let playbackEnterNight = t("playback.enter.night", "进入夜间模式")
    static let playbackPaused = t("playback.paused", "已暂停")
    static let playbackNoDose = t("playback.dose.none", "尚未产生输出时长")

    static func stateTitle(_ state: QualityState) -> String {
        switch state {
        case .standby:  return t("playback.state.standby", "待机")
        case .opening:  return t("playback.state.opening", "开启中")
        case .running:  return t("playback.state.running", "运行中")
        case .closing:  return t("playback.state.closing", "关闭中")
        case .cooldown: return t("playback.state.cooldown", "冷却期")
        }
    }

    static func stateSubtitle(_ state: QualityState) -> String {
        switch state {
        case .standby:  return t("playback.state.standby.sub", "等待你开始，或等待已授权数据提示时机。")
        case .opening:  return t("playback.state.opening.sub", "音量正在缓缓升起，无需操作。")
        case .running:  return t("playback.state.running.sub", "正在输出低响度环境声。")
        case .closing:  return t("playback.state.closing.sub", "音量正在缓缓落下。")
        case .cooldown: return t("playback.state.cooldown.sub", "本次窗口已结束，稍后可以再次开启。")
        }
    }

    static func eventTitle(_ event: QualityEvent) -> String {
        switch event {
        case .onsetDetected:     return t("playback.event.onset", "时机已到")
        case .stable:            return t("playback.event.stable", "状态稳定")
        case .suspectedAwake:    return t("playback.event.suspected", "疑似清醒")
        case .clearAwake:        return t("playback.event.awake", "确认清醒")
        case .windowExpired:     return t("playback.event.expired", "窗口结束")
        case .insufficientData:  return t("playback.event.insufficient", "数据不足")
        case .userStopped:       return t("playback.event.user", "手动结束")
        case .doseCapReached:    return t("playback.event.cap", "达到剂量上限")
        }
    }

    // MARK: - 睡眠趋势

    static let trendsTitle = t("trends.title", "睡眠趋势")
    static let trendsMetricDuration = t("trends.metric.duration", "输出时长")
    static let trendsMetricScore = t("trends.metric.score", "主观评分")
    static let trendsChartTitle = t("trends.chart.title", "每夜输出时长（分钟）")
    static let trendsChartTitleScore = t("trends.chart.title.score", "每夜主观评分（1–5）")
    static let trendsEmpty = t("trends.empty", "还没有本地记录。完成一夜后，这里会出现你的趋势曲线。")
    static let trendsDeleteOne = t("trends.delete.one", "删除这一夜")
    static let trendsDeleteOneTitle = t("trends.delete.one.title", "删除这一夜的记录？")
    static let trendsDeleteAll = t("trends.delete.all", "清除全部记录")
    static let trendsDeleteAllTitle = t("trends.delete.all.title", "清除全部本地记录？")
    static let trendsDeleteAllMessage = t("trends.delete.all.message", "将删除本机保存的全部夜间记录，且无法恢复。此操作不可撤销。")
    static let trendsExport = t("trends.export", "导出到本机")
    static func trendsExportDone(_ name: String) -> String {
        fmt("trends.export.done", "已导出到本机文件：%@", name)
    }
    static let trendsExportFailed = t("trends.export.failed", "导出失败，请稍后再试")
    static let trendsLocalOnly = t("trends.local.only", "所有记录仅保存在本机，不会上传。")
    static func trendsNightCount(_ nights: Int) -> String {
        fmt("trends.night.count", "共 %d 夜", nights)
    }
    static func trendsAverage(_ minutes: Int) -> String {
        fmt("trends.average", "平均 %d 分钟", minutes)
    }
    static let trendsDeleteConfirmHint = t("trends.delete.hint", "删除前需要确认")

    static func trendsRowTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    /// 列表行详情：输出时长 + 主观评分（缺失时显示"未评分"）。
    static func trendsRowDetail(_ deliveredMinutes: Int, _ subjectiveScore: Int?) -> String {
        let scoreText = subjectiveScore.map { fmt("trends.row.score", "评分 %d", $0) }
            ?? t("trends.row.noscore", "未评分")
        return fmt("trends.row.detail", "输出 %d 分钟 · %@", deliveredMinutes, scoreText)
    }

    // MARK: - 设置

    static let settingsTitle = t("settings.title", "设置")
    static let settingsConsentSection = t("settings.consent.section", "授权与隐私")
    static let settingsConsentValue = t("settings.consent.value", "管理数据授权")
    static let settingsPrivacy = t("settings.privacy", "隐私与数据")
    static let settingsPrivacyBody = t("settings.privacy.body", "默认离线运行 · 无需账号 · 数据不上传。任何联网动作都会逐次弹窗说明目的、字段与接收方，并由你确认后才执行。")
    static let settingsDoseSection = t("settings.dose.section", "剂量上限")
    static let settingsDoseSession = t("settings.dose.session", "单次上限")
    static let settingsDoseNight = t("settings.dose.nightly", "全夜上限")
    static let settingsDoseHardNote = t("settings.dose.hard", "硬上限为 %d / %d 分钟，任何设置都不能突破。")
    static let settingsAboutSection = t("settings.about.section", "关于")
    static let settingsDisclaimer = t("settings.disclaimer", "关于与免责声明")
    static let settingsVersion = t("settings.version", "版本 %@")
    static let settingsResetBaseline = t("settings.baseline.reset", "重新建立个人基线")
    static let settingsResetBaselineNote = t("settings.baseline.reset.note", "清除当前基线计数，从下一夜重新累计 7 夜。")

    // MARK: - 免责声明

    static let disclaimerTitle = t("disclaimer.title", "关于与免责声明")
    static let disclaimerItems: [String] = [
        t("disclaimer.item.1", "产品性质：本应用是放松与环境声掩蔽工具，不是医疗器械、药品或诊疗工具，不用于疾病的判断、干预或缓解，不替代医生建议与药物。"),
        t("disclaimer.item.2", "效果说明：不保证一定入睡，也不承诺任何使用效果。夜间状态判断基于消费级传感器与算法，准确率有限，仅供趋势参考，个体反应差异较大。"),
        t("disclaimer.item.3", "适用人群：18 岁以下、孕期、装有心脏起搏器等植入式设备、有心肺或神经系统方面健康问题、听力不适者，使用前请咨询医生。"),
        t("disclaimer.item.4", "安全使用：请遵守音量上限，不建议整夜佩戴耳机；不要把设备放在枕头下或床上充电；出现不适、耳鸣或头晕请立即停止。"),
        t("disclaimer.item.5", "数据说明：所有健康数据默认不采集；经你逐项同意后仅在 iPhone 本机处理，默认不上传。本地记录可随时删除或导出。"),
        t("disclaimer.item.6", "内容授权：内置声景与音频均为已获授权素材。"),
        t("disclaimer.item.7", "责任限制：在法律允许范围内，本应用对间接损失不承担责任；依法不能免除的责任（包括人身损害、故意或重大过失、法定消费者权益）不予排除。")
    ]

    // MARK: - 工具

    /// 取本地化文案。缺少 .strings 条目时回退到内置中文，保证界面永远有可读文案。
    static func t(_ key: String, _ fallback: String) -> String {
        NSLocalizedString(key, value: fallback, comment: "")
    }

    /// 带占位符的本地化文案。
    static func fmt(_ key: String, _ fallback: String, _ args: CVarArg...) -> String {
        String(format: t(key, fallback), arguments: args)
    }
}
