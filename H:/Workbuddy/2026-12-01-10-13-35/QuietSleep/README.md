# 静眠 QuietSleep — macOS 侧编译指南

iOS App（SwiftUI，iOS 17.0+）。工程由 **XcodeGen** 以 `project.yml`（仓库根目录）生成，
不在仓库中提交 `.xcodeproj`（生成物随时可重建）。

```
QuietSleep/
├── project.yml                  # XcodeGen 工程配置（本指南的入口）
├── QuietSleep/                  # App 源码与资源
│   ├── App/                     # QuietSleepApp（@main 入口 + RootView + MainTabView）
│   ├── App/Shared/              # Contracts.swift（跨模块契约）、QuietPalette、QuietLocalization
│   ├── UI/                      # NightModeView / PlaybackView / QualitySession / TrendsView / SettingsView
│   ├── Consent/                 # ConsentManager（Keychain 持久化的分层同意）
│   ├── Algorithm/               # 基线 / 入睡检测 / 状态机 / 剂量四引擎
│   ├── Audio/                   # AudioEngine（后台音频播放 + 中断恢复）
│   ├── Data/                    # SwiftData 数据层（Models + SwiftDataStore）
│   ├── Store/ Security/         # 内购验证 / 防护模块
│   └── Resources/               # Info.plist、entitlements、PrivacyInfo.xcprivacy、Assets.xcassets（AppIcon）、Audio/
├── QuietSleepTests/             # 单元测试 target
└── docs/policy/                 # privacy-policy.zh.html、support.zh.html（自包含政策页）
```

## 1. 环境准备（一次性）

```bash
# Xcode 15+（含 iOS 17 SDK）
xcode-select -p          # 确认指向 Xcode
brew install xcodegen    # 工程生成器（或: sudo gem install xcodegen）
```

## 2. 生成并打开工程

```bash
cd QuietSleep            # 仓库根目录（project.yml 所在目录）
xcodegen generate        # 生成 QuietSleep.xcodeproj
open QuietSleep.xcodeproj
```

> 修改 `project.yml`、新增/删除源码文件后，重新执行 `xcodegen generate`（无需关闭 Xcode，
> Xcode 会自动刷新文件系统变更）。

## 3. 编译

1. Xcode 顶部 scheme 选择 **QuietSleep**。
2. 选好 Team（Signing & Capabilities 中勾选 **Automatically manage signing**）。
   - HealthKit 能力需要 Apple Developer 账号；无账号时可先在模拟器上编译（HealthKit
     在模拟器上不可用，但编译不受影响）。
3. `Cmd+B` 编译。产物：`~/Library/Developer/Xcode/DerivedData/.../Build/Products/Debug-iphonesimulator/QuietSleep.app`。

首次编译前确认：

- `project.yml` 的 `DEVELOPMENT_TEAM` 已填入你的 Team ID（或留空由 Xcode 自动选取）；
- `Resources/Info.plist` 与 `Resources/QuietSleep.entitlements` 存在且路径与
  `project.yml` 中 `info.path` / `entitlements.path` 一致；
- `Resources/PrivacyInfo.xcprivacy` 随 `QuietSleep/` 目录整体编入（隐私清单，App Store
  提审必需）。

## 4. 跑测试

```bash
# 命令行
xcodebuild test -project QuietSleep.xcodeproj -scheme QuietSleep \
  -destination 'platform=iOS Simulator,name=iPhone 15'
```

或 Xcode 内 `Cmd+U`。测试 target 为 **QuietSleepTests**（`bundle.unit-test`，已链接 App target）。

## 5. 导入 4 个内购 SKU（App Store Connect）

方案A（中国大陆·聚焦）：4 SKU，全部为静眠商品。

| ProductID（代码枚举） | ASC 商品 ID 建议        | 类型       | 价格  | 说明                     |
|---|---|---|---|---|
| `lifetimePersonal`  | `com.jingmian.sleep.lifetime`  | 买断 | ¥45 | 个人终身 |
| `monthlyPersonal`  | `com.jingmian.sleep.monthly`   | 订阅 | ¥12 | 个人月度 |
| `yearlyPersonal`   | `com.jingmian.sleep.yearly`    | 订阅 | ¥98 | 个人年度 |
| `lifetimeFamily`   | `com.jingmian.sleep.family`    | 买断 | ¥108 | 原生家庭共享（最多 6 人） |

在 App Store Connect → 功能 → 内购项目中逐个创建：

1. 商品 ID 与上表一致（`ProductID` 枚举的 rawValue 需与 ASC 商品 ID 匹配）；
2. 价格按上表设置（地区：中国大陆 CNY）；
3. `lifetimeFamily` 勾选 **Family Sharing（家庭共享）**；
4. 订阅商品（monthly/yearly）配置产品页与自动续订条款文案；
5. 审核状态下先保存为"准备提交"，TestFlight 阶段无需正式上架。

## 6. TestFlight

1. Xcode：`Product → Archive`（真机 Release 构建）→ Organizer → `Distribute App → App Store Connect → Upload`。
2. 或命令行：
   ```bash
   xcodebuild -project QuietSleep.xcodeproj -scheme QuietSleep \
     -configuration Release -destination 'generic/platform=iOS' archive \
     -archivePath build/QuietSleep.xcarchive
   xcodebuild -exportArchive -archivePath build/QuietSleep.xcarchive \
     -exportOptionsPlist ExportOptions.plist -exportPath build/Upload
   # 再用 altool / Transporter 上传 build/Upload/QuietSleep.ipa
   ```
3. ASC → 测试 → TestFlight，添加内部测试员（最多 100 人）或外部测试组；
4. 外部测试需 Beta 审核（首次约 1–2 天）；内部测试员即时可用。

## 7. 提审前检查清单

- [x] `docs/policy/privacy-policy.zh.html` 与 `support.zh.html` 中
      支持邮箱已替换为 `2225456274@qq.com`、Pages 地址为 `https://wuzy-123.github.io/`（2026-12-04 完成）；
      隐私政策 URL 已填入 ASC 的"隐私政策网址"栏；
- [ ] `Info.plist` 的 `NSHealthShareUsageDescription` 文案已定稿；
- [ ] 全 App 无医疗词（按 docs/appstore/metadata-zh.md 第 9 节禁词清单自检）；
      统一口径"非医疗器械 · 仅供放松，不替代医疗建议"；
- [ ] `PrivacyInfo.xcprivacy` 已随包（App Store 隐私标签页核对：健康数据—不关联/不追踪）；
- [ ] 后台音频模式（`UIBackgroundModes: audio`）与"锁屏播放"宣称一致；
- [ ] 4 SKU 已创建且 `ProductID` rawValue 与 ASC 商品 ID 一致；
- [ ] TestFlight 抓包确认夜间模式零上行（"夜间模式全程不联网"宣称）。

## 8. 常见问题

- **`xcodegen generate` 报 "Multiple commands produce ...`**：
  多为 `project.yml` 的 `sources` 与 `info`/`entitlements` 路径重叠。检查
  `QuietSleep/Resources/Info.plist` 只被 `info.path` 引用一次（本配置已按此约定）。
- **HealthKit 编译报错**：确认 Signing & Capabilities 中 HealthKit 已开启，且
  `QuietSleep.entitlements` 存在。
- **模拟器运行闪退**：HealthKit 在模拟器不可用，属预期；用真机或保持"仅手动声景"路径验证。
