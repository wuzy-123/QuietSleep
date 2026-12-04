# 技术栈优化与开源复用评估 —— 静眠 / QuietSleep

版本：v1.0
日期：2026-12-03
编制：WorkBuddy
基线：《单区压缩测算与对比》v1.0 的方案A（仅中国大陆·保留全功能）
性质：技术选型与资源测算，不构成法律意见。

---

## 0. 结论速览

| 问题 | 答案 |
|---|---|
| 用更优技术栈能省多少？ | **省 11h / ¥13.20**（Core Data→SwiftData 6h、Combine→@Observable 3h、仅简中本地化 2h） |
| 从 GitHub 摘开源源码能省多少？ | **净收益 -1.5h，为负，不采用** |
| 最终总费用 | ¥266.41 → **¥253.21**（较原方案全球版 ¥328.98 降 **23.0%**） |
| 第三方依赖数量 | **0**（保持不变） |
| 真实上线日历 | 28 天 → **约 27 天**（关键路径 AI 段 4.4 → 3.9 天） |

**一句话：技术栈优化有真收益（而且零成本零风险），开源复用在这个项目里是负收益——因为最值得复用的模块恰好也是最不该复用的模块。**

---

## 1. 开源候选实证核查

逐一读取仓库 README 与 LICENSE 原文（非依据 GitHub 标签推断）。

| 仓库 | ★ | 许可证 | 依赖 | 网络 | 裁定 |
|---|---|---|---|---|---|
| `codybrom/Blankie` | 413 | MIT（源码） | 音频素材为「各种开放许可」另见 credits；名称/logo/图标为保留权利商标 | 宣称 no ads/subscriptions/accounts/tracking | **仅作参考** |
| `DanielJamesTronca/SleepChartKit` | 251 | MIT | SPM 单包，自身零第三方依赖 | 无网络调用 | **核算后否决** |
| `ennioma/arek` | 947 | MIT | CocoaPods/Carthage/SPM；依赖 PMAlertController | 无网络 | **否决** |
| `StanfordBDHG/HealthGPT` | 1964 | MIT | Spezi 框架 + SpeziLLM + SpeziLLMLocal(Llama3 8B) | ❌ 上传 OpenAI | **直接否决** |

> ★ 数为首次检索缓存值——GitHub API 随后触发未认证限流（60 次/小时），后续核查改用网页路径完成。

---

## 2. 逐一裁定与理由

### ① HealthGPT —— 直接否决

README Disclaimer 原文：

> "Aggregated HealthKit data for the past 14 days will be uploaded to OpenAI."

它把 14 天健康数据上传 OpenAI 做 LLM 查询。本 App 的唯一核心承诺是**「数据不离开手机」**，引入即自毁卖点，且触及 PIPL 敏感个人信息出境风险。连带 Spezi 框架体系一并排除。

### ② arek —— 表面合适，实则踩坑

MIT 干净，但四个问题：

- **版本代差**：README 明确写 "AREK is a **Swift 4.2** and **Xcode 10** compatible project"，与本项目 Swift 5.9+ / iOS 17+ 目标不匹配，改造等于重写。
- **破坏零依赖**：默认依赖 `PMAlertController`（CocoaPods），引入即引入第二个第三方依赖。
- **功能错配**：它做的是「权限弹窗 UI 包装 + 重问频率控制」。而本产品的「分层同意（逐项开关 + 说明书 + 撤回）」是 PIPL 合规设计的核心资产，必须按自有交互实现；系统权限弹窗本身由 iOS 呈现，无需第三方包装。
- **权限绑定**：库作者自己警告 "It includes HealthKit in your project, so if you do this without using HealthKit, your app will be rejected"——引入即绑定 HealthKit 权限，丧失按需开关的灵活性。

### ③ Blankie —— 源码可用，素材不可用

定位与本 App 高度重叠（环境声混音器 + 睡眠 + 定时器 + 无广告无账号无追踪），是**最有参考价值的竞品级开源实现**。但其许可证结构对我们不适用：

- 音频素材是「各种开放许可」(various open licenses)，与 MIT 分离，逐个素材的授权链条需单独核查，商用再分发风险不可控。
- 名称、logo、app 图标是 © Cody Bromley 保留权利的商标，MIT 不覆盖，不能复用。

→ 不引入其代码与素材；**作为产品与实现参考阅读价值极高**。

### ④ SleepChartKit —— 唯一技术意义上干净的候选，仍否决

MIT、SPM 单包、零第三方依赖、纯 SwiftUI + HealthKit 框架、iOS 15+、无网络调用，含 HealthKit 睡眠分期转换与本地化支持。技术上完全干净。

但净收益核算为负：

```
E4 睡眠趋势页
  自研                                    7h
  复用成本：
    读懂源码架构（SleepChartView / SleepTimelineGraph / TimeSpanGenerator
      + 协议化 ColorProvider / DisplayNameProvider / DurationFormatter）  3h
    改造适配本项目数据模型
      （本项目是分钟级心率序列，非 HKCategorySample 睡眠分期，
        数据形态不同，需写转换层）                                        2h
    SPM 依赖集成 + 最低版本对齐（iOS 15 vs 本项目 17+）                   1h
    集成测试与视觉回归                                                1h
    许可证合规审查（保留 MIT 版权声明）                                0.5h
    隐私与供应链审查（确认零网络、零遥测）                              0.5h
    后续版本升级维护预留（1.x 每次升级需回归）                           0.5h
                                                          ─────────────
    复用总成本                                                     8.5h

  净收益 = 7h − 8.5h = −1.5h   ❌
```

**根本原因**：本项目 E4 要的不是「睡眠分期时间轴」，而是「每夜心率曲线 + 干预输出时段叠加 + 剂量统计」。SleepChartKit 画的是 HealthKit 睡眠分期的横向时间轴，两者视觉形态与数据语义都不同——复用后仍要写自己的图表层，只是多背一个依赖。

---

## 3. 通用判据（下次选型可直接套用）

| 判据 | 判定 | 理由 |
|---|---|---|
| 1. 是否与产品差异化强耦合？ | 强耦合 → 自研 | 7夜基线/状态机/剂量约束/分层同意是你的卖点与合规责任，开源实现改造成本常接近重写，还要背许可证义务 |
| 2. 是否污染「零依赖纯本地」承诺？ | 会 → 不用 | 为省 3h 引入含 Analytics 的库，等于用营销承诺换 3 小时工时 |
| 3. 是否是标准化外围工具？ | 是 → 优先复用 | 图表渲染/日期格式化/键盘等实现成熟、接口稳定，改造范围小 |
| 4. 许可证能否商业闭源分发？ | GPL/AGPL → 不可用 | Copyleft 会传染整个 App；MIT/Apache/BSD 可用但需保留版权声明 |

**补充判据 5（本项目实测新增）：数据形态是否匹配？**
即使库本身干净，如果它的数据模型与本项目不同（如睡眠分期 vs 分钟级心率序列），适配层成本会吃掉全部收益。**先比数据形态，再比代码质量。**

---

## 4. 技术栈优化 —— 真正的收益来源

### 4.1 持久层：Core Data → SwiftData（省 6h，风险低）

**依据**：SwiftData 的三条选型判断线——部署目标 iOS 17+、无需复杂迁移、纯 SwiftUI——本项目**三条全中**，是新项目的标准答案。

省掉的具体内容：
- `.xcdatamodeld` 二进制模型文件的编辑与版本管理（Xcode 里可视化编辑，二进制 diff 极难合并）
- `NSManagedObject` 子类样板代码与 `@NSManaged` 属性声明
- 手写 `NSFetchRequest` + `NSPredicate` 拼接
- `NSPersistentContainer` 容器与 `viewContext` 管理样板

改为 `@Model` 宏 + `ModelContainer` + SwiftUI `@Query` 直接绑定。

**已知的 SwiftData 限制（本项目适配良好）**：

| 限制 | 本项目是否受影响 |
|---|---|
| 不支持 `NSCompoundPredicate` | 不受影响——查询都是单条件（按夜、按时间范围） |
| 不支持模型子类化 | 不受影响——无继承层次 |
| 不支持 `NSFetchedResultsController` | 不受影响——用 `@Query` |
| 性能略慢于 Core Data | 可接受——数据量极小（每晚几十个点） |
| 迁移仅支持轻量 | 可接受——V1 首发，无历史迁移；上架后版本迭代时再启用 `VersionedSchema` |

**迁移成本为零**：存储层（B2/B3）尚未动工，此刻正是零成本决策点。

### 4.2 状态管理：Combine → `@Observable`（省 3h，风险低）

- 去掉 `ObservableObject` 薄包装类与 `@Published` 包装
- Observation 框架依赖追踪更精确，SwiftUI 刷新粒度更细
- 少一层 Combine 依赖
- 现有代码中 `ConsentManager` 等 5 处 `ObservableObject` 可直接改造

### 4.3 本地化：仅简中 String Catalog（省 2h）

随方案A 的单区决策一并落地，非独立优化项。

### 4.4 汇总

| 指标 | 方案A 原 | 优化后 | 变化 |
|---|---|---|---|
| AI 可交付工时 | 181h | **170h** | **-11h** |
| 总输入 token | 44.50M | 41.46M | -3.04M |
| 总输出 token | 3.53M | 3.29M | -0.25M |
| **总费用** | ¥266.41 | **¥253.21** | **-¥13.20（-5.0%）** |
| 第三方依赖 | 0 | **0** | 不变 |

**与原方案（全球 7 语种）累计对比**：

```
¥328.98（原方案）
  → ¥266.41（单区压缩，-19.0%）
    → ¥253.21（技术栈优化，-5.0%）
      → 累计降幅 23.0%
```

---

## 5. 对上线日历的影响（务必看清结构）

```
总日历 = 关键路径AI段 + macOS/真机段 + 14天外部日历墙
        （TestFlight 7夜 + Apple Review 2天 + 开发者账号3天 + DNS 1天 + 发布1天）
```

技术栈优化省下的 11h 中：
- B2 数据模型、B3 加密存储 → **在关键路径上** → 实际缩短关键路径
- E1/E5 状态管理改造 → **在关键路径上**（E1→E5 是链上两环）→ 有小幅贡献
- E4 趋势页 → 非关键路径 → 不影响总时长

**预估**：关键路径 AI 段 4.4 天 → **约 3.9 天**，真实上线日历 28 天 → **约 27 天**。

开源复用（净收益 -1.5h）与技术栈优化（-11h）都改变不了这个结构。**真正的提速杠杆仍然是**：
1. **提前发 TestFlight 邀请**，让 7 夜收集与编译阶段重叠（省 5–7 天）
2. **增加真机测试设备并行**（省 2–3 天）

---

## 6. 最终决策清单

### 引入（附理由与许可证）

**零个第三方依赖。** 唯一"引入"的是 Apple 官方框架的用法调整（SwiftData / Observation），不是第三方库。

### 自研（附理由）

| 模块 | 理由 |
|---|---|
| 7 夜基线计算 | 核心差异化；开源阈值未必符合「只用个人相对量、禁绝对医学阈值」的合规要求 |
| 入睡检测 | 核心差异化；与 7 夜基线强耦合 |
| 质量研判状态机 + 剂量约束 | 核心差异化；剂量硬上限是对 App Review 的合规承诺 |
| 分层同意页 | PIPL 合规设计的核心资产，不可用通用权限库替代 |
| HealthKit 只读封装 | 「只读不写 + 逐项授权 + 缺失降级」是本产品特殊要求 |
| 睡眠趋势图 | 数据形态与 SleepChartKit 不匹配，复用净收益为负 |
| 音频素材 | 纯 Python 程序化生成，零依赖、版权归属清晰（无第三方授权风险） |
| Keychain 封装 | Security 框架 API 已足够简洁 |

### 保留为学习参考（不引入代码与素材）

| 仓库 | 参考价值 |
|---|---|
| **Blankie** | 定位最接近的竞品级开源实现（413★ MIT）。环境声混音、预设、锁屏联动、CarPlay/HomeView 集成的产品设计值得研读；其"无广告无账号无追踪"的定位表述也可借鉴。**但代码、音频素材、名称/logo 全部不可复用。** |

---

## 7. 已落盘

| 文件 | 用途 |
|---|---|
| `QuietSleep/scripts/stack_optimization.py` | 测算脚本（候选裁定 + 成本模型 + 汇总），改假设可重跑 |
| `QuietSleep/docs/stack_optimization.json` | 结构化结果 |

---

## 8. 下一步建议

正式实施时按此顺序调整：
1. **存储层动工前**确认用 SwiftData（不要先写 Core Data 再改）
2. **新建的 SwiftUI 视图**直接用 `@Observable`，不再写 `ObservableObject` + `@Published`
3. 保持零 `Package.swift` / `Podfile`——把它作为一条硬约束写进代码审查清单
4. 正式实施前，把《并行实施计划与Token预算》按方案A + 技术栈优化重写为 v2.0

---

**免责声明**：本评估基于 2026-12-03 的仓库状态与 README/LICENSE 原文。开源项目的许可证与依赖可能变更，正式引入前须再次核查。本文件不构成法律意见。
