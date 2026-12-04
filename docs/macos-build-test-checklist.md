# macOS 编译与测试清单 —— 静眠 QuietSleep

> 适用：拿到 macOS + Xcode 后，从零到「编译通过 + 36 个测试全绿」的完整步骤。
> 依据：`README.md`（编译指南）、`project.yml`（工程配置）、`QuietSleepTests/`（4 个测试文件 36 方法）。
> 预计耗时：环境准备一次性约 20 分钟；首次编译 + 跑测试约 30–60 分钟（含修复）。

---

## 0. 前置确认（动手前 2 分钟）

- [ ] 代码已从 Windows 同步到 macOS（整个 `QuietSleep/` 目录，含 `project.yml`、`QuietSleep/`、`QuietSleepTests/`、`docs/`、`scripts/`）
- [ ] 有 Apple Developer 账号（个人账号即可，HealthKit 能力与提审必需；**仅编译可先用模拟器，无账号也能过编译**）
- [ ] 网络可用（首次需下载 Xcode 组件与 CocoaPods 无关的依赖——本项目零第三方依赖，只需 XcodeGen）

---

## 1. 环境准备（一次性）

```bash
# 1.1 确认 Xcode 已装且命令行工具指向它
xcode-select -p
# 期望输出：/Applications/Xcode.app/Contents/Developer
# 若不是：sudo xcode-select -s /Applications/Xcode.app

# 1.2 安装 XcodeGen（工程生成器）
brew install xcodegen
xcodegen --version    # 确认可用

# 1.3 同意许可协议（首次）
sudo xcodebuild -license accept
```

- [ ] `xcode-select -p` 指向 Xcode
- [ ] `xcodegen --version` 有输出版本号

---

## 2. 生成工程（1 分钟）

```bash
cd QuietSleep        # project.yml 所在的仓库根目录
xcodegen generate    # 生成 QuietSleep.xcodeproj
open QuietSleep.xcodeproj
```

- [ ] 生成成功，无报错
- [ ] Xcode 打开后左侧导航能看到 `QuietSleep` 与 `QuietSleepTests` 两个 target
- [ ] 源码树：`App/`（@main 入口 + RootView）、`App/Shared/`（契约+配色+文案）、`UI/`（5 页）、`Consent/`、`Algorithm/`（4 引擎）、`Audio/`（AudioEngine）、`Data/`（SwiftData）、`Store/`、`Security/`、`Resources/`（含 AppIcon 与 Audio 素材）

> 之后任何时候改了 `project.yml` 或增删源码文件，重新 `xcodegen generate` 即可（Xcode 会自动刷新，无需关闭）。

---

## 3. 编译（约 5–15 分钟，首次含索引）

**3.1 配置签名（HealthKit 能力必需）**

1. Xcode 顶部 scheme 选 **QuietSleep**
2. 左侧选 target `QuietSleep` → **Signing & Capabilities**
3. 勾选 **Automatically manage signing**，选你的 Team
4. 确认 **HealthKit** 能力已开启（entitlements 依赖它）

**3.2 编译**

- [ ] `Cmd+B` 编译通过，无红色错误
- [ ] 产物位置：`~/Library/Developer/Xcode/DerivedData/.../Build/Products/Debug-iphonesimulator/QuietSleep.app`

**3.3 编译失败的常见修法（按报错类型）**

| 报错特征 | 修法 |
|---|---|
| `cannot find protocol definition` / 类型未定义 | 检查是否漏同步 `App/Shared/Contracts.swift`（全部模块的唯一契约来源） |
| `HealthKit` 相关 entitlement 报错 | Signing & Capabilities 中 HealthKit 未开启，或 `QuietSleep.entitlements` 缺失 |
| `Multiple commands produce ...` | `project.yml` 的 sources 与 info/entitlements 路径重叠——确认 `Resources/Info.plist` 只被 `info.path` 引用一次 |
| `No such module 'SwiftData'/'Observation'` | 部署目标低于 iOS 17——`project.yml` 的 `IPHONEOS_DEPLOYMENT_TARGET` 应为 17.0 |
| `Ambiguous use of 'configuration'` 类编译错误 | 报告给我（Windows 侧无法预检的语法问题，按测试向量先行策略已尽量规避） |
| `Info.plist` 里 `UIBackgroundModes` 缺 `audio` | 后台播放必挂——确认 Info.plist 第 30 行附近有 `UIBackgroundModes` → `audio` |
| `AVAudioPlayer` 素材路径找不到 | AudioEngine 兼容 `Resources/Audio/` 与 `Audio/` 两种布局；模拟器上先跑一次播放冒烟 |

---

## 4. 跑测试（约 5–10 分钟）

**4.1 命令行（推荐，可留存日志）**

```bash
xcodebuild test -project QuietSleep.xcodeproj -scheme QuietSleep \
  -destination 'platform=iOS Simulator,name=iPhone 15'
```

**4.2 或 Xcode 内**：`Cmd+U`（或 Product → Test）

**4.3 期望结果**

- [ ] **36 个测试全部通过**（4 个文件）：
  - `BaselineEngineTests` —— 4 方法（基线计算 TC-01~04）
  - `OnsetDetectorTests` —— 10 方法（入睡检测 TC-05~10 + 降级场景）
  - `QualityStateMachineTests` —— 14 方法（五态转换/防抖/冷却 SM-01~14）
  - `DoseControllerTests` —— 8 方法（剂量硬上限/渐入渐出 DC-01~03）
- [ ] 失败用例对照 `docs/design/AlgorithmTestVectors.md` 与 `StateMachineTestVectors.md` 的期望输出排查（输入数据在测试文件内联，与向量文档一一对应）

**4.4 测试不通过的三种情况**

| 情况 | 处理 |
|---|---|
| 编译错误导致测试跑不起来 | 回到第 3 节修编译 |
| 断言失败（期望 vs 实际不符） | 对照测试向量文档：若**测试文件**写错→改测试；若**引擎源码**与向量文档不符→引擎有 bug，报告我改源码（向量文档是冻结基准） |
| HealthKit 模拟器限制 | 算法/状态机测试不依赖 HealthKit 真数据（输入内联构造），不应受此影响；若模拟器整体闪退属预期，改真机跑 |

---

## 5. 编译 + 测试通过后的衔接

- [ ] 真机运行冒烟：启动页 → 授权页（逐项同意）→ 手动声景路径播放（模拟器无 HealthKit，用手动路径验证音频与渐入渐出）
- [ ] 进入 README 第 5 节：ASC 导入 4 SKU（¥45/¥12/¥98/¥108，商品 ID 与 `ProductID` rawValue 一致）
- [ ] 尽早发 TestFlight 邀请（**卡 7 夜真实数据收集**，与后续开发并行）
- [ ] 部署政策页到 GitHub Pages → 实际 URL 填进 ASC「隐私政策网址」→ 提审

---

## 附：本次交付的测试资产（供核对）

| 文件 | 方法数 | 覆盖 |
|---|---|---|
| `QuietSleepTests/BaselineEngineTests.swift` | 4 | 7 夜基线计算 |
| `QuietSleepTests/OnsetDetectorTests.swift` | 10 | 入睡检测 + 降级 |
| `QuietSleepTests/QualityStateMachineTests.swift` | 14 | 五态状态机 |
| `QuietSleepTests/DoseControllerTests.swift` | 8 | 剂量硬上限 |

参数基准：`docs/design/algorithm-parameters-v1.md`（18 项，v1.0 冻结）。
红线自检（提审前）：`python scripts/integration_check.py` —— 当前 **20/20**。
