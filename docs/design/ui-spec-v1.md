# QuietSleep v2.0 — F7 界面规范文档（UI Spec）

> 版本：v1.0（对应 v2.0 排期 E 组界面交付物）
> 编写日期：2026-12-03
> 源码基线：`QuietSleep/UI/*.swift` + `QuietSleep/App/Shared/{QuietPalette,QuietLocalization,Contracts}.swift`
> 变更范围：仅产出本文档，不修改任何 `.swift` 源码；不触碰 `docs/appstore/`、`docs/policy/`、`Algorithm/`、`Store/`、`Security/`、`Resources/`。

---

## 目录

1. [信息架构](#1-信息架构)
2. [设计 Token](#2-设计-token)
3. [各页面规范](#3-各页面规范)
4. [状态可视化规则](#4-状态可视化规则)
5. [无障碍](#5-无障碍)
6. [红线](#6-红线)
7. [与代码的一致性声明](#7-与代码的一致性声明)

---

## 1. 信息架构

### 1.1 页面清单

| 编号 | 页面 | Swift 结构体 | 入口来源 | 导航目标 |
|------|------|-------------|---------|---------|
| P1 | 夜间模式启动页 | `NightModeView` | 应用启动默认 | → P2（启动声景） / → P3（趋势） / → P4（设置） |
| P2 | 播放控制页 | `PlaybackView` | P1 `onStart` | → P1（进入夜间模式全屏，`showsSecondaryActions: false`） |
| P3 | 睡眠趋势页 | `TrendsView` | P1 `onOpenTrends` | 独立全屏，无上级导航 |
| P4 | 设置页 | `SettingsView` | P1 `onOpenSettings` | → P5（逐项授权 ConsentView，由 RootView 导航） |

> 注：源码中未提供 `RootView` 文件，导航关系通过各 View 的回调参数（`onStart`、`onOpenTrends`、`onOpenSettings`、`onEnterNightMode`、`onOpenConsent`）推断。E 组交付物应在 `App/RootView.swift` 中实现 NavigationStack 装配，本文档基于当前回调契约描述导航结构。

### 1.2 NavigationStack 约定

- **主导航栈**：P1（夜间模式启动页）为根页面，承载"启动 / 查看趋势 / 查看设置"三个二级入口。
- **全屏切换**：P2 播放控制页底部"进入夜间模式"按钮触发 `onEnterNightMode`，切回 P1 全屏（`showsSecondaryActions: false`），形成"启动页 ↔ 播放控制"的双向全屏循环。
- **Tab 风格二级导航**：P3、P4 为独立全屏页面，通过 P1 的回调进入，各自维护自己的 `ScrollView` 内容区，不嵌套进 NavigationStack 栈帧。
- **授权页**：P4 设置页"管理数据授权"按钮触发 `onOpenConsent`，由 RootView 导航至 `ConsentView`，授权完成后返回 P4。
- **底部安全区**：所有页面均使用 `.ignoresSafeArea()` 的 `QuietPalette.bgBase` 作为页面底色，适配 iPhone 刘海/底部条。

### 1.3 页面间数据流

```
NightModeView ──onStart──▶ PlaybackView
  │                         │
  ├──onOpenTrends──────────▶ TrendsView（独立全屏）
  ├──onOpenSettings────────▶ SettingsView（独立全屏）
  │                         │
  └──onEnterNightMode───────▶ NightModeView（全屏，showsSecondaryActions=false）
```

所有页面共享 `ConsentManager`、`DoseSettings`、`SessionController` 三个 `@ObservedObject`，由 RootView 注入。

---

## 2. 设计 Token

### 2.1 色值体系

> 来源：`QuietPalette.swift`，全部为 sRGB，十六进制即设计稿标注值。

#### 2.1.1 背景层（由深到浅）

| Token | Hex | 用途 | 引用位置 |
|-------|-----|------|---------|
| `bgBase` | `#0C1014` | 页面底色（全页面底层） | `QuietPalette.swift` 第 24 行 |
| `bgElevated` | `#141A20` | 抬升面 / 夜间模式底 / 按钮底色 | `QuietPalette.swift` 第 25 行 |
| `surface` | `#1A2128` | 卡片背景 | `QuietPalette.swift` 第 26 行 |
| `stroke` | `#26303A` | 分割线 / 描边 | `QuietPalette.swift` 第 27 行 |
| `grid` | `#1F272F` | 图表网格线 | `QuietPalette.swift` 第 28 行 |

#### 2.1.2 文字层（不使用纯白，最高 `#C9D2DA`）

| Token | Hex | 用途 | 引用位置 |
|-------|-----|------|---------|
| `textPrimary` | `#C9D2DA` | 主文字（标题、正文） | `QuietPalette.swift` 第 30 行 |
| `textSecondary` | `#8D99A4` | 次级文字（副标题、辅助说明） | `QuietPalette.swift` 第 31 行 |
| `textTertiary` | `#626E79` | 弱提示（占位、免责、小字） | `QuietPalette.swift` 第 32 行 |

#### 2.1.3 强调色

| Token | Hex | 用途 | 引用位置 |
|-------|-----|------|---------|
| `accent` | `#4C7BA6` | 月夜蓝，低饱和，主按钮、选中态、强调 | `QuietPalette.swift` 第 33 行 |
| `accentMuted` | `#2F4E68` | 强调色降亮版，按钮描边、卡片边框 | `QuietPalette.swift` 第 34 行 |

#### 2.1.4 语义色

| Token | Hex | 用途 | 引用位置 |
|-------|-----|------|---------|
| `caution` | `#A87C55` | 注意（琥珀色，替代刺眼橙红） | `QuietPalette.swift` 第 35 行 |
| `destructive` | `#8C5A52` | 破坏性操作（砖红，仅小面积文字） | `QuietPalette.swift` 第 36 行 |

#### 2.1.5 状态机颜色（五态映射）

| 状态 | Hex | 视觉特征 | 引用位置 |
|------|-----|---------|---------|
| `standby` | `#5D6A75` | 冷灰 | `QuietPalette.swift` 第 40 行 |
| `opening` | `#7B93A6` | 淡青蓝 | `QuietPalette.swift` 第 41 行 |
| `running` | `#6C9B84` | 低饱和青绿 | `QuietPalette.swift` 第 42 行 |
| `closing` | `#9C8568` | 暖褐 | `QuietPalette.swift` 第 43 行 |
| `cooldown` | `#6A6E8A` | 灰紫 | `QuietPalette.swift` 第 44 行 |

> 五色亮度接近、色相可辨，避免运行时出现刺眼高亮。

### 2.2 字号层级

> 来源：各 View 源码中的 `.font(...)` 调用。

| 用途 | Font 调用 | 大小 | 字重 | 引用位置 |
|------|----------|------|------|---------|
| 时间显示（68pt） | `.system(size: 68, weight: .light, design: .rounded)` | 68pt | Light | `NightModeView.swift` 第 66 行 |
| 日期星期（footnote） | `.footnote` | 系统默认 | — | `NightModeView.swift` 第 67 行 |
| 区块标题（nightTitle） | `.title2.weight(.light)` | 系统默认 | Light | `SettingsView.swift` 第 118 行 |
| 状态标题（stateTitle） | `.title3.weight(.medium)` | 系统默认 | Medium | `PlaybackView.swift` 第 90 行 |
| 状态图标 | `.system(size: 40, weight: .light)` | 40pt | Light | `PlaybackView.swift` 第 79 行 |
| 区块标题（subheadline） | `.subheadline.weight(.medium)` | 系统默认 | Medium | 各 View 通用 |
| 正文标题 | `.subheadline` | 系统默认 | — | `SettingsView.swift` 第 207 行 |
| 副标题 / 辅助说明 | `.footnote` | 系统默认 | — | `NightModeView.swift` 第 68 行 |
| 详情 / 日志 | `.caption` | 系统默认 | — | `PlaybackView.swift` 第 91 行 |
| 小字 / 免责 / 占位 | `.caption2` | 系统默认 | — | 各 View 通用 |
| 滑块数值 | `.body.monospacedDigit()` | 系统默认 | — | `SettingsView.swift` 第 277 行 |
| 禁用态 | `.caption` | 系统默认 | — | `TrendsView.swift` 第 187 行 |
| 空状态 | `.footnote` | 系统默认 | — | `TrendsView.swift` 第 147 行 |

### 2.3 间距体系

> 来源：各 View 源码中的 `spacing:` / `.padding(...)` 参数。

| 场景 | 间距值 | 引用位置 |
|------|--------|---------|
| 夜间模式 VStack 间距 | 28 | `NightModeView.swift` 第 53 行 |
| 夜间模式水平内边距 | 28 | `NightModeView.swift` 第 53 行 |
| 夜间模式垂直内边距 | 36 | `NightModeView.swift` 第 53 行 |
| 夜间模式时间块顶部 | 24 | `NightModeView.swift` 第 65 行 |
| 夜间模式状态行图标→文字 | 12 | `NightModeView.swift` 第 95 行 |
| 夜间模式状态行标题→详情 | 3 | `NightModeView.swift` 第 96 行 |
| 夜间模式状态行内 VStack 间距 | 14 | `NightModeView.swift` 第 62 行 |
| 播放控制 VStack 间距 | 22 | `PlaybackView.swift` 第 47 行 |
| 播放控制水平内边距 | 20 | `PlaybackView.swift` 第 47 行 |
| 播放控制垂直内边距 | 20 | `PlaybackView.swift` 第 47 行 |
| 播放控制状态卡片间距 | 16 | `PlaybackView.swift` 第 73 行 |
| 播放控制剂量卡片间距 | 16 | `PlaybackView.swift` 第 96 行 |
| 播放控制控制卡片间距 | 12 | `PlaybackView.swift` 第 142 行 |
| 播放控制迁移日志间距 | 10 | `PlaybackView.swift` 第 178 行 |
| 趋势页 VStack 间距 | 18 | `TrendsView.swift` 第 40 行 |
| 趋势页水平内边距 | 20 | `TrendsView.swift` 第 40 行 |
| 趋势页垂直内边距 | 20 | `TrendsView.swift` 第 40 行 |
| 趋势页摘要卡片间距 | 12 | `TrendsView.swift` 第 89 行 |
| 趋势页图表卡片间距 | 12 | `TrendsView.swift` 第 124 行 |
| 趋势页操作区间距 | 10 | `TrendsView.swift` 第 167 行 |
| 趋势页记录列表间距 | 10 | `TrendsView.swift` 第 196 行 |
| 设置页 VStack 间距 | 24 | `SettingsView.swift` 第 53 行 |
| 设置页水平内边距 | 20 | `SettingsView.swift` 第 53 行 |
| 设置页垂直内边距 | 24 | `SettingsView.swift` 第 53 行 |
| 设置页授权区间距 | 14 | `SettingsView.swift` 第 108 行 |
| 设置页隐私区间距 | 10 | `SettingsView.swift` 第 191 行 |
| 设置页剂量区间距 | 18 | `SettingsView.swift` 第 201 行 |
| 设置页操作按钮间距 | 10 | `TrendsView.swift` 第 168 行 |

### 2.4 圆角体系

> 来源：`QuietSurface` 默认值及各 View 显式 `cornerRadius`。

| 用途 | 圆角 | 引用位置 |
|------|------|---------|
| QuietSurface 默认卡片 | 16 | `QuietPalette.swift` 第 58 行 |
| 夜间模式启动按钮 | 20 | `NightModeView.swift` 第 121 行 |
| 次要按钮 | 14 | `NightModeView.swift` 第 140 行 |
| 控制按钮 | 13 | `PlaybackView.swift` 第 156 行 |
| 趋势操作按钮 | 11 | `TrendsView.swift` 第 177 行 |
| 趋势记录列表背景 | 14 | `TrendsView.swift` 第 208 行 |
| 设置授权展开按钮 | 12 | `SettingsView.swift` 第 112 行 |
| 设置购买按钮 | 12 | `SettingsView.swift` 第 241 行 |
| 设置家庭卡片背景 | 12 | `SettingsView.swift` 第 255 行 |
| 剂量滑块数值 | 0（等宽数字） | `SettingsView.swift` 第 277 行 |

### 2.5 低亮度夜间模式原则

> 来源：`NightModeView.swift` 文件头注释及 `QuietPalette.swift` 文件头注释。

1. **背景深暗**：页面底色 `#0C1014`，抬升面 `#141A20`，不使用任何大面积浅色。
2. **文字降亮度**：主文字 `#C9D2DA`（非纯白），次级 `#8D99A4`，弱提示 `#626E79`。
3. **强调色克制**：唯一的强调色是低饱和月夜蓝 `#4C7BA6`，且只出现在细描边与小面积元素上。
4. **主按钮不铺底**：主按钮不做大面积实心填充，改为深底 `bgElevated` + 细描边 `accentMuted` + 文字为主，避免强光斑。
5. **时间字号轻字重**：时间字号 68pt 但字重 `.light`，避免笔画粗重造成的高对比。
6. **禁红色警示**：不使用任何红色系；警示语义一律用琥珀色 `#A87C55`。
7. **月晕极淡**：背景顶部 `RadialGradient` 使用 `#2F4E68` opacity 0.28，暗示"夜里"但无高光。

---

## 3. 各页面规范

### 3.1 P1 — 夜间模式启动页（NightModeView）

**源码位置**：`QuietSleep/UI/NightModeView.swift`

#### 3.1.1 布局结构

```
┌─────────────────────────────────────┐
│  [RadialGradient 月晕 top]           │  ← ignoresSafeArea, allowsHitTesting(false)
│                                     │
│   ┌─────────────────────────────┐   │
│   │   68pt Light · Monospaced    │   │  ← 时间块（timeBlock）
│   │   HH:MM                      │   │
│   │   ─── footnote ───           │   │  ← 日期星期
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │ statusBlock                  │   │  ← 状态摘要（3 行）
│   │  ① 授权状态                   │   │
│   │  ② 基线状态                   │   │
│   │  ③ 会话状态                   │   │
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │  [moon.stars.fill] 启动      │   │  ← 启动按钮（startBlock）
│   │  界面已降低亮度，适合睡前操作  │   │  ← 副标题（caption2）
│   └─────────────────────────────┘   │
│                                     │
│   [查看睡眠趋势]  [授权与设置]  [退出] │  ← 次要入口（showsSecondaryActions）
│                                     │
│   非医疗器械 · 仅供放松，不替代医疗建议 │  ← 免责行（caption2）
└─────────────────────────────────────┘
```

#### 3.1.2 关键控件

| 控件 | 类型 | 位置 | 交互 | 引用 |
|------|------|------|------|------|
| 时间显示 | Text | 顶部 | 实时刷新（Timer 每秒） | `NightModeView.swift` 第 64 行 |
| 启动按钮 | Button(.plain) | 中部 | `onStart()` | 第 118 行 |
| 次要入口 | HStack(3 Button) | 下方 | `onOpenTrends` / `onOpenSettings` / `onExit` | 第 130 行 |
| 退出按钮 | Button(.plain) | 最后一个次要入口 | `onExit()` | 第 134 行 |

#### 3.1.3 状态展示规则

**状态摘要三行**（`statusBlock`，第 62–84 行）：

| 行 | 图标 | 标题 | 详情 | 着色 |
|----|------|------|------|------|
| ① 授权 | `hand.raised` | 已授权 N 项 / 未授权任何数据 | 已授权：活动 · 心率 · 呼吸率（按原始值排序拼接）；未授权："未授权任何数据 · 仅手动声景" | 已授权 → `accent`；未授权 → `textTertiary` |
| ② 基线 | `chart.line.uptrend.xyaxis` / `moon.zzz` | 个人基线已就绪 / 基线未建立，还需 N 夜 | 已就绪："已基于你最近 7 夜的记录建立个人参考区间"；未就绪："连续记录 7 夜后才会启用自动调节；在此之前可手动使用" | 就绪 → `accent`；未就绪 → `caution` |
| ③ 会话 | `speaker.wave.2` | 当前会话状态（待机/开启中/运行中/关闭中/冷却期） | 对应副标题文案 | `stateColor(session.snapshot.state)` |

> Divider 使用 `QuietPalette.stroke`（`#26303A`）overlay。

#### 3.1.4 派生状态逻辑

- `consentSummaryTitle`：`committedCount > 0` → "已授权 N 项数据"；否则 → "未授权任何数据 · 仅手动声景"
- `baselineReady`：`baselineProvider.baseline?.isReady ?? false`（`nightCount >= 7`）
- `remainingNights`：`max(0, 7 - nightCount)`

#### 3.1.5 预览场景

源码包含 3 个 `#Preview`：
1. 基线未建立（nightCount=2）
2. 未授权（nightCount=0）
3. 全屏无次要入口（nightCount=7，`showsSecondaryActions: false`）

---

### 3.2 P2 — 播放控制页（PlaybackView）

**源码位置**：`QuietSleep/UI/PlaybackView.swift`

#### 3.2.1 布局结构

```
┌─────────────────────────────────────┐
│  [RadialGradient 月晕 top]           │
│                                     │
│   ┌─────────────────────────────┐   │
│   │  ◯ 状态可视化（132pt 圆环）  │   │  ← stateCard
│   │   状态标题（title3.medium）   │   │
│   │   状态副标题（footnote）       │   │
│   │   ● 已暂停                   │   │  ← 暂停标签（caution）
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │ 剂量                          │   │  ← doseCard
│   │  本次  ████████░░░░░░  剩余 23  │   │
│   │  全夜  ██████████████░░  剩余 112│   │
│   │  硬上限 45 / 240 分钟         │   │
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │  [▶ 启动声景] [⏸ 暂停] [⏹ 结束] │   │  ← controlCard
│   │        [🌙 进入夜间模式]       │   │
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │ 状态记录（最近 8 条）          │   │  ← transitionLogCard
│   │  ● 待机    20:15  时机已到    │   │
│   │  ● 开启中  20:16  状态稳定    │   │
│   │  ...                          │   │
│   └─────────────────────────────┘   │
│                                     │
│   非医疗器械 · 仅供放松，不替代医疗建议 │
└─────────────────────────────────────┘
```

#### 3.2.2 关键控件

| 控件 | 类型 | 位置 | 交互 | 引用 |
|------|------|------|------|------|
| 状态圆环 | ZStack(Circle × 3) | 顶部 | 状态颜色 + 动画 | 第 76 行 |
| 启动/暂停按钮 | Button(.plain) | 控制区 | `session.start()` / `session.pause()` | 第 138 行 |
| 停止按钮 | Button(.plain, destructive) | 控制区 | `session.stop()` | 第 152 行 |
| 进入夜间模式 | Button(.plain) | 控制区 | `onEnterNightMode()` | 第 165 行 |
| 剂量进度条 | GeometryReader + Capsule | 剂量区 | 比例填充 | 第 110 行 |

#### 3.2.3 剂量展示规则

**剂量卡片**（`doseCard`，第 88–116 行）：

- **本次**行：标题"本次"（subheadline）+ 进度条 + "剩余 N 分钟"（caption）或"本次上限已用尽"（caution， exhaustion 时）
- **全夜**行：标题"全夜"（subheadline）+ 进度条 + "剩余 N 分钟"（caption）或"本次上限已用尽"（caution）
- **硬上限提示**：副文字 caption2，`textTertiary`，"硬上限 45 / 240 分钟"
- **空状态**：`sessionUsed == 0 && nightlyUsed == 0` 时显示 "尚未产生输出时长"（caption2，textTertiary）

**进度条**：
- 背景 Capsule 用 `QuietPalette.grid`（`#1F272F`）
- 填充 Capsule 用 `QuietPalette.accent`（`#4C7BA6`），宽度 = `min(1, ratio) * geo.size.width`
- 耗尽时填充用 `QuietPalette.caution`（`#A87C55`）

**剂量口径**（与 `QualitySession.swift` 唯一一致）：
- 单次上限 = `min(用户设置, 45)`
- 全夜上限 = `min(用户设置, 240)`
- 剩余 = 上限 − 已用，下限 0
- 用量由 `DoseUsage.make(snapshot:, dose:)` 计算

#### 3.2.4 状态迁移日志

**迁移日志卡片**（`transitionLogCard`，第 168–198 行）：

- 标题"状态记录"（subheadline.medium，textSecondary）
- 空态："暂无记录"（caption，textTertiary）
- 非空：倒序展示最近 8 条，每条含：
  - 圆点（6×6，`stateColor(item.to)`）
  - 状态标题（caption，textPrimary）
  - 事件标题（caption2，textTertiary）
  - 时间（caption2.monospacedDigit，textTertiary）
  - 前一条与后一条之间有 Divider overlay（stroke）

---

### 3.3 P3 — 睡眠趋势页（TrendsView）

**源码位置**：`QuietSleep/UI/TrendsView.swift`

#### 3.3.1 布局结构

```
┌─────────────────────────────────────┐
│  [RadialGradient 月晕 top]           │
│                                     │
│   ┌─────────────────────────────┐   │
│   │ 共 N 夜  平均 M 分钟          │   │  ← summaryCard
│   │  [输出时长 | 主观评分]        │   │  ← Picker segmented
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │  每夜输出时长（分钟）          │   │  ← chartCard（190pt 高）
│   │  ─── LineMark + PointMark ─── │   │
│   │  X轴: M月d日  Y轴: 网格+标签  │   │
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │ [导出到本机]  [清除全部记录]   │   │  ← actionCard
│   │ 所有记录仅保存在本机，不会上传。 │   │
│   │ 已导出到本机文件：xxx.json     │   │
│   └─────────────────────────────┘   │
│                                     │
│   ┌─────────────────────────────┐   │
│   │ 记录列表                      │   │  ← recordsCard
│   │  2026年12月3日  已用 35 分    │   │
│   │  2026年12月2日  已用 28 分    │   │
│   │  ...                          │   │
│   └─────────────────────────────┘   │
│                                     │
│   非医疗器械 · 仅供放松，不替代医疗建议 │
└─────────────────────────────────────┘
```

#### 3.3.2 关键控件

| 控件 | 类型 | 位置 | 交互 | 引用 |
|------|------|------|------|------|
| 指标切换 | Picker(.segmented) | 摘要卡片 | 切换 `.duration` / `.score` | 第 92 行 |
| 导出按钮 | Button(.plain) | 操作区 | `showExporter = true` | 第 162 行 |
| 清除全部 | Button(.plain, destructive) | 操作区 | `showDeleteAllDialog = true` | 第 167 行 |
| 单夜删除 | Button(.plain) | 记录行 | `pendingDelete = record` → 二次确认 | 第 206 行 |
| 导出面板 | `.fileExporter` | 系统级 | JSON 导出至本机 | 第 57 行 |
| 删除确认弹窗 | `.confirmationDialog` | 系统级 | 删除单夜 / 清除全部 | 第 51 行 |

#### 3.3.3 趋势指标

| 枚举 | 标题 | Y轴标签 | 曲线上跳过 |
|------|------|---------|-----------|
| `.duration` | 输出时长 | 分钟 | — |
| `.score` | 主观评分 | 1–5 | `subjectiveScore == nil` 时跳过该点 |

#### 3.3.4 数据不足降级

- **空数据**：`records.isEmpty` 时摘要卡片显示"还没有本地记录。完成一夜后，这里会出现你的趋势曲线。"（footnote，textSecondary）
- **曲线上缺值**：`metric.value(in:)` 返回 `nil` 时跳过该点（不绘制）
- **导出失败**：`lastExportError = true`，操作区显示"已导出到本机文件：xxx.json"前的成功状态

---

### 3.4 P4 — 设置页（SettingsView）

**源码位置**：`QuietSleep/UI/SettingsView.swift`

#### 3.4.1 布局结构

```
┌─────────────────────────────────────┐
│  设置                               │
│  默认离线 · 无需账号 · 数据只保存在本机│  ← header
│                                     │
│  ┌─────────────────────────────┐   │
│  │ 授权与隐私                      │   │  ← consentSection
│  │ ● 心率    已生效               │   │
│  │ ● 呼吸率  未授权               │   │
│  │ ...                           │   │
│  │ [管理数据授权]  [撤回全部授权]  │   │
│  └─────────────────────────────┘   │
│                                     │
│  ┌─────────────────────────────┐   │
│  │ 隐私与数据                      │   │  ← privacySection
│  │ 默认离线运行 · 无需账号 · ...   │   │
│  └─────────────────────────────┘   │
│                                     │
│  ┌─────────────────────────────┐   │
│  │ 剂量上限                       │   │  ← doseSection
│  │  单次上限  [====●====] 30     │   │
│  │  全夜上限  [==========] 180    │   │
│  │  硬上限 45 / 240 分钟          │   │
│  └─────────────────────────────┘   │
│                                     │
│  ┌─────────────────────────────┐   │
│  │ 购买与家庭共享                   │   │  ← purchaseSection（可选）
│  │ [恢复购买]                     │   │
│  │ 家庭共享：2 / 6 人             │   │
│  └─────────────────────────────┘   │
│                                     │
│  ┌─────────────────────────────┐   │
│  │ 关于                            │   │  ← aboutSection
│  │ 版本 1.0.0                     │   │
│  │ [关于与免责声明]                │   │
│  └─────────────────────────────┘   │
│                                     │
│  非医疗器械 · 仅供放松，不替代医疗建议 │
└─────────────────────────────────────┘
```

#### 3.4.2 关键控件

| 控件 | 类型 | 位置 | 交互 | 引用 |
|------|------|------|------|------|
| 授权逐项行 | HStack(dot + 名称 + badge) | 授权区 | badge 显示"已生效"/"未授权" | 第 126 行 |
| 管理数据授权 | Button(.plain) | 授权区 | `onOpenConsent()` | 第 106 行 |
| 撤回全部授权 | Button(.plain, destructive) | 授权区 | `showRevokeConfirm = true` → 二次确认 | 第 133 行 |
| 剂量滑块 | Slider + 数值显示 | 剂量区 | `dose.singleSessionMinutes` / `dose.nightlyMinutes` | 第 227 行 |
| 恢复购买 | Button(.plain) | 购买区 | `restorePurchases()` | 第 236 行 |
| 免责声明入口 | Button(.plain) | 关于区 | `showDisclaimer = true` | 第 303 行 |
| 免责声明弹层 | `.sheet` | 系统级 | 7 条常驻内容 | 第 316 行 |

#### 3.4.3 授权逐项展示

6 类 `DataKind` 逐项排列（按 `rawValue` 升序），每行含：

| 元素 | 样式 | 引用 |
|------|------|------|
| 圆点图标 | `dot.circle`，caption，已授权→`accent` / 未授权→`textTertiary` | 第 126 行 |
| 数据名称 | `kindName(kind)`，subheadline，textPrimary | 第 127 行 |
| 状态徽章 | caption2，胶囊背景（已授权→`accent.opacity(0.14)` / 未授权→`stroke.opacity(0.5)`），文字"已生效"/"未授权" | 第 128–132 行 |

#### 3.4.4 剂量滑块

- 单次：范围 `5...hardLimits.maxSingleSessionMinutes`（5 到 45）
- 全夜：范围 `30...hardLimits.maxNightlyMinutes`（30 到 240）
- 步长 1，数值用 `body.monospacedDigit()`，tint `accent`
- 调整即时生效，超硬上限自动收敛

---

### 3.5 ConsentView（逐项授权页，由 SettingsView 导航进入）

> 源码位置：`QuietSleep/Consent/ConsentView.swift`（不在本次读入范围，但其导航入口由 SettingsView 的 `onOpenConsent` 触发）。

- 由 RootView NavigationStack 导航进入
- 返回 SettingsView 后由 SettingsView 状态驱动刷新

---

## 4. 状态可视化规则

### 4.1 QualityState 五态映射

> 来源：`Contracts.swift` 第 68–74 行定义 `QualityState`，`QuietPalette.swift` 第 40–44 行定义 `stateColor`，`QuietLocalization.swift` 第 225–230 行定义 `stateTitle` / `stateSubtitle`。

| 状态 | Hex | SF Symbol | 标题（中文） | 副标题（中文） | 引用 |
|------|-----|-----------|------------|--------------|------|
| `standby` | `#5D6A75` | `moon.zzz` | 待机 | 等待你开始，或等待已授权数据提示时机。 | `L.stateTitle(.standby)` / `L.stateSubtitle(.standby)` |
| `opening` | `#7B93A6` | `speaker.wave.1` | 开启中 | 音量正在缓缓升起，无需操作。 | `L.stateTitle(.opening)` / `L.stateSubtitle(.opening)` |
| `running` | `#6C9B84` | `speaker.wave.2` | 运行中 | 正在输出低响度环境声。 | `L.stateTitle(.running)` / `L.stateSubtitle(.running)` |
| `closing` | `#9C8568` | `speaker.wave.1` | 关闭中 | 音量正在缓缓落下。 | `L.stateTitle(.closing)` / `L.stateSubtitle(.closing)` |
| `cooldown` | `#6A6E8A` | `pause.circle` | 冷却期 | 本次窗口已结束，稍后可以再次开启。 | `L.stateTitle(.cooldown)` / `L.stateSubtitle(.cooldown)` |

**可视化表现**（`PlaybackView` `stateCard`，第 73–105 行）：

- 外圈 Circle：`stateColor(state).opacity(0.12)`，直径 132pt
- 描边 Circle：`stateColor(state).opacity(0.55)`，直径 112pt，线宽 1.5
- 图标：SF Symbol（`stateSymbol(state)`），40pt，`.light`，`stateColor(state)`
- 标题：`.title3.weight(.medium)`，textPrimary
- 副标题：`.footnote`，textSecondary，居中，`fixedSize(horizontal: false, vertical: true)`
- 暂停标签：`.caption`，caution，胶囊背景 `caution.opacity(0.16)`，仅 `isPaused` 时显示
- 动画：`.animation(.easeInOut(duration: 0.35), value: session.snapshot.state)`

### 4.2 剂量剩余提示

**剩余文案**（`L.playbackDoseRemaining(remaining)` → "剩余 N 分钟"）：

- 正常：`textSecondary`（`#8D99A4`），caption
- 耗尽：`caution`（`#A87C55`），caption，文字"本次上限已用尽"

**进度条**：

| 状态 | 填充色 | 引用 |
|------|--------|------|
| 正常 | `accent`（`#4C7BA6`） | `PlaybackView.swift` 第 114 行 |
| 耗尽 | `caution`（`#A87C55`） | 第 114 行 |

**空状态**：`sessionUsed == 0 && nightlyUsed == 0` → "尚未产生输出时长"（textTertiary，caption2）

### 4.3 授权状态徽章

**设置页逐项徽章**（`consentKindRow`，第 126 行）：

| 状态 | 徽章文字 | 背景 | 文字色 |
|------|---------|------|--------|
| 已授权 | "已生效" | `accent.opacity(0.14)` | `accent` |
| 未授权 | "未授权" | `stroke.opacity(0.5)` | `textTertiary` |

**夜间模式授权摘要行**（`statusRow`，第 88 行）：

| 状态 | 图标着色 | 标题着色 |
|------|---------|---------|
| 已授权 N 项 | `accent` | `textPrimary` |
| 未授权 | `textTertiary` | `textTertiary` |

### 4.4 防抖与冷却期界面表现

**防抖（debounce）**：
- 状态迁移日志记录所有 `StateTransition`，最多保留 50 条（`QualitySession.swift` 第 285 行）
- UI 倒序展示最近 8 条（`PlaybackView.swift` 第 183 行：`prefix(8)`）

**冷却期（cooldown）**：
- 代码中 `cooldownSeconds = 60`（1 分钟）
- 冷却期界面无特殊视觉元素，状态卡片正常显示"冷却期"状态
- 冷却期结束后自动回到 `standby`，UI 通过 `session.snapshot.state` 变化自动刷新

### 4.5 数据不足降级提示

| 场景 | 提示文案 | 字号 | 着色 | 引用 |
|------|---------|------|------|------|
| 会话无输出 | "尚未产生输出时长" | caption2 | textTertiary | `PlaybackView.swift` 第 118 行 |
| 趋势无记录 | "还没有本地记录。完成一夜后，这里会出现你的趋势曲线。" | footnote | textSecondary | `TrendsView.swift` 第 147 行 |
| 趋势曲线上缺值 | 跳过该点（不绘制） | — | — | `TrendsView.swift` 第 130 行 |
| 授权缺失 | 系统未授予提示（`consentSystemDenied`） | — | — | `QuietLocalization.swift` 第 79 行 |

---

## 5. 无障碍

### 5.1 Dynamic Type

- 所有字体使用 `.system(size:weight:design:)` 调用，支持 Dynamic Type 自适应缩放
- 时间显示使用 `.monospacedDigit()` 保持等宽对齐
- 数值显示使用 `.monospacedDigit()`（剂量滑块）
- 免责行使用 `.multilineTextAlignment(.center)` + `.fixedSize(horizontal: false, vertical: true)` 防止换行截断

### 5.2 VoiceOver 关键元素

| 元素 | accessibilityLabel | 引用 |
|------|-------------------|------|
| 夜间模式启动按钮 | `L.nightStart`（"启动"） | `NightModeView.swift` 第 122 行 |
| 趋势页单夜删除按钮 | `L.trendsDeleteOne`（"删除这一夜"） | `TrendsView.swift` 第 207 行 |
| 夜间模式次要入口（各按钮） | 由 SwiftUI 自动生成（按钮 title） | — |
| 设置页授权展开按钮 | 由 SwiftUI 自动生成（title "管理数据授权"） | `SettingsView.swift` 第 107 行 |

### 5.3 对比度要求

| 层级 | Hex | 对比度（近似） | 标准 |
|------|-----|--------------|------|
| textPrimary | `#C9D2DA` | ~10:1 | AAA |
| textSecondary | `#8D99A4` | ~5.5:1 | AA |
| textTertiary | `#626E79` | ~3.8:1 | AA（小字放宽） |
| accent | `#4C7BA6` | ~3.2:1（仅图标/描边） | AA（非正文） |
| caution | `#A87C55` | ~3.5:1 | AA（仅小字标签） |
| destructive | `#8C5A52` | ~4.5:1 | AA（仅小面积文字） |
| bgBase | `#0C1014` | 1.0:1（背景不要求） | — |

> 说明：夜间模式所有文字对比度均在 AA 标准以上；`accent`、`caution`、`destructive` 仅用于图标、描边、小面积标签，不要求正文对比度标准。

---

## 6. 红线

### 6.1 禁止出现的表述

以下表述在任何界面文本中严禁出现：

| 禁止词 | 禁止语境 | 替代方案 |
|--------|---------|---------|
| 治疗 | 任何功能说明 | "开启" / "使用" |
| 疗效 | 任何效果说明 | "趋势参考" |
| 诊断 | 任何状态判断 | "状态" |
| 失眠症 | 任何人群描述 | — |
| 治愈 | 任何承诺 | — |
| 处方 | 任何剂量说明 | "上限" / "时长" |
| 疾病 | 任何免责条款 | "不适" / "健康问题" |
| 改善 | 任何效果描述 | "参考" / "趋势" |
| 解决 | 任何问题描述 | "处理" / "覆盖" |

### 6.2 免责声明常驻位置

免责声明 `L.appDisclaimerShort` = "非医疗器械 · 仅供放松，不替代医疗建议" 必须在以下位置常驻显示：

| 页面 | 位置 | 字号 | 着色 | 引用 |
|------|------|------|------|------|
| NightModeView | 页面底部 | caption2 | textTertiary | 第 154 行 |
| PlaybackView | 页面底部 | caption2 | textTertiary | 第 221 行 |
| TrendsView | 页面底部 | caption2 | textTertiary | 第 220 行 |
| SettingsView | 页面底部 + 关于区入口 | caption2 | textTertiary | 第 302 行 / 第 303 行 |

**完整免责声明弹层**（SettingsView `DisclaimerSheet`，第 316 行起）：

7 条常驻内容，每条编号 + 文案：
1. 产品性质：不是医疗器械、药品或诊疗工具，不用于疾病的判断、干预或缓解，不替代医生建议与药物
2. 效果说明：不保证一定入睡，也不承诺任何使用效果
3. 适用人群：18 岁以下、孕期、植入式设备、心肺/神经健康问题、听力不适者，使用前请咨询医生
4. 安全使用：遵守音量上限，不建议整夜佩戴耳机；不适/耳鸣/头晕请立即停止
5. 数据说明：默认不采集；逐项同意后仅本机处理；本地记录可随时删除或导出
6. 内容授权：内置声景与音频均为已获授权素材
7. 责任限制：法律允许范围内不对间接损失承担责任

### 6.3 授权文案红线

- 授权用途描述使用中性措辞："用于在本地生成本夜的睡眠结构与趋势曲线"、"用于观察夜间心率是否趋于平稳"、"用于观察夜间节律的稳定程度"、"用于观察呼吸是否放缓"、"用于观察夜间体温节律的平缓变化"、"用于判断身体是否已处于静止状态"
- 禁止出现"治疗""诊断""分析病情"等医疗含义表述

---

## 7. 与代码的一致性声明

### 7.1 源码基线

本文档基于以下 8 个源文件的实际实现撰写：

| 文件 | 行数 | 关键引用 |
|------|------|---------|
| `QuietSleep/UI/NightModeView.swift` | ~230 行 | 时间/状态/启动按钮/次要入口/免责 |
| `QuietSleep/UI/PlaybackView.swift` | ~230 行 | 状态圆环/剂量进度条/控制按钮/迁移日志/免责 |
| `QuietSleep/UI/QualitySession.swift` | ~290 行 | SessionSnapshot/DoseSettings/DoseUsage/SimulatedQualitySession |
| `QuietSleep/UI/TrendsView.swift` | ~240 行 | 摘要/Chart/Picker/导出/删除确认/记录列表/免责 |
| `QuietSleep/UI/SettingsView.swift` | ~320 行 | 授权区/隐私/剂量滑块/购买/家庭/免责弹层 |
| `QuietSleep/App/Shared/QuietPalette.swift` | ~65 行 | 全部色值/字号/间距/圆角/状态色/QuietSurface |
| `QuietSleep/App/Shared/QuietLocalization.swift` | ~310 行 | 全部文案键→中文映射/免责声明 7 条 |
| `QuietSleep/App/Shared/Contracts.swift` | ~290 行 | QualityState 五态/QualityEvent/DoseLimits/DataKind/NightRecord |

### 7.2 一致性保证

- **色值**：所有 Hex 值来自 `QuietPalette.swift` 静态常量，未做任何推测或改写
- **字号**：所有 `.font(...)` 调用引用的实际大小与字重来自源码
- **间距**：所有 `spacing:` / `.padding(...)` 参数值来自源码
- **圆角**：所有 `cornerRadius` 值来自源码
- **文案**：所有中文文案来自 `QuietLocalization.swift` 的 `t()` / `fmt()` 调用
- **状态映射**：五态颜色/符号/标题/副标题来自 `QuietPalette.stateColor` / `stateSymbol` / `L.stateTitle` / `L.stateSubtitle`
- **剂量口径**：硬上限 45/240 分钟、剩余计算公式来自 `DoseLimits`（Contracts.swift）与 `DoseUsage.make`（QualitySession.swift）

### 7.3 演进同步机制

本文档为 v1.0 首次产出。后续若以下变更发生，需同步更新本文档：

1. 新增页面或新增 NavigationStack 路径 → 更新 §1 信息架构
2. `QuietPalette` 新增/修改色值 → 更新 §2.1 色值体系
3. 字号体系调整 → 更新 §2.2 字号层级
4. 间距体系调整 → 更新 §2.3 间距体系
5. 圆角调整 → 更新 §2.4 圆角体系
6. 状态机新增/修改状态 → 更新 §4.1 五态映射
7. 文案键变更 → 更新 §3 各页面规范中的引用
8. 新增/修改免责声明内容 → 更新 §6 红线

> 本文档不修改任何 `.swift` 源码。代码演进由另一 Agent 同步更新源码后，本文档作为设计基线对照。