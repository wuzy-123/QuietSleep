# 静眠（QuietSleep）个人信息保护影响评估（PIA）记录

**文档编号**：PIA-CN-2026-001
**评估对象**：静眠（QuietSleep）iOS App v1.0.0
**评估日期**：2026-12-03
**评估依据**：《中华人民共和国个人信息保护法》（以下简称"PIPL"）第 55 条、第 56 条；《网络安全标准实践指南——个人信息保护影响评估》通行要素
**文档性质**：内部合规记录，不构成法律意见（见第 9 节声明）

---

## 1. 评估基本信息

| 项目 | 内容 |
|---|---|
| 评估对象 | 静眠（QuietSleep）iOS App，版本 1.0.0（iOS 17.0+，SwiftUI） |
| 运营方 | 静眠开发团队（个人开发者，无企业主体时的署名口径以 App Store Connect 填报为准） |
| 评估日期 | 2026-12-03 |
| 评估类型 | 处理敏感个人信息前的必要影响评估（PIPL 第 55 条） |
| 触发情形 | 本应用拟通过 HealthKit 读取六类健康数据，其中睡眠分析、心率、心率变异性、呼吸率、手腕温度均属医疗健康类敏感个人信息（PIPL 第 28 条），处理前必须开展影响评估 |
| 评估结论 | 通过（附条件，见第 8 节） |
| 关联文档 | 《静眠隐私政策》（docs/policy/privacy-policy.zh.html，v1.0.0，生效日期 2026-12-03）；App Store 中文区填报文案（docs/appstore/metadata-zh.md）；支持与帮助页（docs/policy/support.zh.html） |

**评估范围说明**：本应用为"默认离线、无账号、无后端"架构，不存在共享、委托处理、跨境传输等情形（PIPL 第 23、38–40 条相关场景在架构上不发生），故本评估不涉及对外提供与出境专项分析，仅覆盖本机处理链路。

---

## 2. 数据盘点表

数据类别枚举定义于 `QuietSleep/App/Shared/Contracts.swift` 的 `DataKind`（六类，逐项独立授权）。敏感属性判定依据 PIPL 第 28 条"医疗健康"范畴。

| # | 数据类别（DataKind） | 敏感属性 | 收集方式 | 存储位置 | 保留期限 |
|---|---|---|---|---|---|
| 1 | 睡眠分析（sleepAnalysis，睡眠时长与阶段） | 敏感（医疗健康） | HealthKit **只读**，不写回 | SwiftData 写入应用沙盒（本机加密）；派生指标聚合于 `NightMetrics`/`NightRecord` | 随 App 数据长期留存于本机；用户可单夜删除或全部清除，卸载即全部删除 |
| 2 | 心率（heartRate） | 敏感（医疗健康） | HealthKit 只读，分钟级序列 | 同上；分钟级序列存于 `NightMetrics.heartRate` | 同上 |
| 3 | 心率变异性（hrv） | 敏感（医疗健康） | HealthKit 只读 | 同上（趋势研判派生值） | 同上 |
| 4 | 呼吸率（respiratoryRate） | 敏感（医疗健康） | HealthKit 只读，分钟级序列 | 同上；存于 `NightMetrics.respiratoryRate` | 同上 |
| 5 | 手腕温度（wristTemperature） | 敏感（医疗健康） | HealthKit 只读 | 同上（趋势研判派生值） | 同上 |
| 6 | 活动量（activity，移动能力/低活动判定） | 敏感（医疗健康） | HealthKit 只读，分钟级序列 | 同上；存于 `NightMetrics.activity` | 同上 |

**存储与密钥托管细节**：

- 夜间记录与趋势数据使用 SwiftData 保存在应用沙盒内，受 iOS 系统级沙盒隔离与文件加密保护（隐私政策第 4/5 节口径）。
- 数据库加密密钥为 32 字节随机密钥（`SecRandomCopyBytes` 生成），仅存于本机 Keychain 槽位 `db.encryption.key`，可访问性属性为 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`（首次解锁后可用，保证夜间后台任务可读；`ThisDeviceOnly` 保证不随 iTunes/Finder 备份迁移到其他设备）。实现见 `QuietSleep/Security/KeychainStore.swift` 的 `databaseEncryptionKey()` 与 `Slot.databaseKey`。
- 授权同意凭证（敏感同意记录）单独存放于 Keychain（service = `com.jingmian.sleep.consent`，account = `layered-consent-v1`），不使用明文 plist 的 UserDefaults。实现见 `QuietSleep/Consent/ConsentManager.swift` 的 `KeychainConsentStore`。
- 剂量上限等非敏感偏好使用系统设置（UserDefaults）保存在本机。
- 全部数据不出机：不上传、不云同步、不写回「健康」App、不提供给任何第三方。

---

## 3. 处理目的与必要性分析

### 3.1 处理目的

本应用是环境声掩蔽与放松助眠工具，**不是医疗器械**，不对任何健康状况作出判断或结论（PIPL 第 6 条目的限定：处理应与目的直接相关、采取对个人权益影响最小的方式）。六类数据的处理目的均为**本机计算**，结果不出机：

| 数据类别 | 处理目的（本机计算） | 是否参与入睡检测 |
|---|---|---|
| 睡眠分析 | 生成本夜的睡眠结构与趋势曲线 | 否 |
| 心率 | 观察夜间心率是否趋于平稳 | 是 |
| 心率变异性 | 观察夜间节律的稳定程度，仅作趋势参考 | 否 |
| 呼吸率 | 观察呼吸是否放缓 | 是 |
| 手腕温度 | 观察夜间体温节律的平缓变化 | 否 |
| 活动量 | 判断身体是否已处于静止状态 | 是 |

判定逻辑见 `Contracts.swift` 的 `DataKind.participatesInOnsetDetection`：仅活动量、心率、呼吸率参与入睡检测最小组合；其余三类仅供趋势展示。

### 3.2 必要性论证（最小必要原则）

1. **7 夜个人基线**：入睡检测与自适应声景需要以用户自身为参照的相对区间，而非绝对医学阈值。`PersonalBaseline`（`Contracts.swift`）要求连续 7 夜记录（`requiredNightCount = 7`）才生成个人基线（静息心率中位数与 MAD、活动量中位数、呼吸率中位数与 MAD），基线未就绪前不启用自动干预（`isReady` 判定）。心率、活动量、呼吸率是构成该基线的最小数据组合，三者缺一则入睡检测降级为手动模式。
2. **入睡检测**：`OnsetReason`（`Contracts.swift`）的四个未入睡原因（活动量未低、心率未降至基线区间、呼吸率未下降、数据不足/基线未就绪）表明：活动量、心率、呼吸率是判定"疑似入睡"的最小组合；睡眠分期、HRV、手腕温度不参与该判定，仅用于趋势页展示，故其必要性限于"用户主动查看趋势"这一可选功能。
3. **质量研判与剂量约束**：`QualityStateMachine` 与 `DoseLimits`（单次最长 45 分钟、全夜累计最长 240 分钟，渐入 10–20 秒、渐出 20–30 秒，干预窗口 0–90 分钟）仅消费上述最小组合，不扩大采集范围。
4. **粒度最小化**：六类数据各自独立开关（`ConsentState` 按 `Set<DataKind>` 管理），用户只开启所需类别；全部关闭时应用仍可作为纯手动声景工具使用，不读取任何健康数据。

### 3.3 为何不需要账号与云端

- 无账号体系：不注册、不登录，不收集邮箱、手机号或任何身份信息（PIPL 第 6 条最小必要：无身份信息即可完整使用全部功能）。
- 无自有服务器：不存在"数据在某服务器上"的架构可能；计算全部在本机完成。
- 无第三方 SDK：不含统计、追踪、广告与行为分析 SDK，不读取广告标识符（IDFA），无设备指纹采集（`KeychainStore.swift` 红线声明第 2 条明确禁止采集 IDFV/IDFA/序列号/MAC/传感器指纹）。
- 结论：账号、云端、第三方均非实现功能所必需，按最小必要原则一律不引入。

---

## 4. 同意机制（PIPL 第 29 条：敏感个人信息处理须取得单独同意）

### 4.1 分层逐项同意（默认全关）

实现见 `QuietSleep/Consent/ConsentManager.swift` 与 `QuietSleep/Consent/ConsentView.swift`：

1. **默认全部关闭**：首次启动时 `ConsentPayload.empty` 的 `granted` 为空集，6 类开关全部处于关闭状态。
2. **逐项单独同意**：每一类数据须先点开该项「说明书」并确认阅读（`markManualRead`），该项开关方可开启（`setDraft` 对未阅读项拒绝开启）；关闭则随时允许（撤回不应受阻）。
3. **草稿与生效分离**：开关更改只写入草稿（`draft`），不立即生效；点击「点击同意」总按钮（显式展示待确认项数量 `pendingCount`）并经二次确认弹窗后才提交生效（`confirmDraft`）。
4. **系统授权一致性**：先落盘用户意愿，再请求 HealthKit 系统授权；系统未授予的类别自动从已生效授权中移除并明确告知（`ConsentNotice.systemDenied`），保证界面与实际可读集合一致（`readableKinds` = 用户意愿 ∩ 系统授权）。

### 4.2 撤回机制

| 撤回方式 | 入口 | 实现 | 生效时点 |
|---|---|---|---|
| 单项撤回 | 「授权与隐私」逐项关闭 | `ConsentManager.revoke(_ kind:)`（ConsentManager.swift:336） | 即时生效，并调用 `HealthDataReading.revokeAuthorization(for:)` 通知系统层 |
| 一键撤回 | 「撤回全部授权」（二次确认） | `ConsentManager.revokeAll()`（ConsentManager.swift:320；入口见 ConsentView.swift:71、SettingsView.swift:66） | 二次确认后立即生效：清空生效授权与草稿、删除 Keychain 中授权记录（不留残余）、调用系统层撤回 |
| 系统层撤回 | 系统「健康」App 调整 | HealthKit 系统设置 | App 下次读取时按 `readableKinds` 交集自动降级 |

### 4.3 撤回后的数据处理

- **停止读取**：撤回后对应类别立即停止读取（`committed` 移除该项），对应功能自动降级（如入睡检测因数据缺失进入 `insufficientData`），不影响其他功能与手动声景功能。
- **可选删除**：撤回**不**自动删除已采集的本机记录（撤回授权与删除数据是两个独立动作，界面文案明确区分——SettingsView 撤回弹窗文案："已采集的本地记录可随时清除"）；用户可在趋势页执行「删除这一夜」「清除全部记录」或卸载应用彻底删除。
- **撤回留痕**：撤回动作不保留可识别个人的授权记录（`KeychainConsentStore.delete()` 物理删除条目）。

---

## 5. 安全措施

| 措施 | 说明 | 实现位置 |
|---|---|---|
| 本机加密存储 | 夜间记录与趋势数据存于应用沙盒（iOS 系统级沙盒隔离与文件加密），数据库加密密钥 32 字节随机生成、仅存本机 Keychain | `KeychainStore.swift`（`databaseEncryptionKey()`、`Slot.databaseKey`）；隐私政策第 5 节 |
| Keychain 密钥托管 | 同意凭证与加密密钥统一 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`：首次解锁后可用（保障夜间后台任务），`ThisDeviceOnly` 不随备份迁移到其他设备 | `KeychainStore.swift` 头部注释与 `set()`；`ConsentManager.swift` 的 `KeychainConsentStore` |
| 无网络默认 | App 默认离线运行；夜间模式（声景播放期间）全程不联网；TestFlight 构建经抓包验证夜间模式零网络请求 | 隐私政策第 1/7 节；metadata-zh.md 审核备注 |
| 联网确认闸门（五步流程） | 任何联网动作必须先经 `NetworkConsentGate`：① 弹窗说明目的（为什么联网）→ ② 说明涉及字段（发送哪些数据）→ ③ 说明接收方（发给谁）→ ④ 说明保存期限（对方保存多久）→ ⑤ 用户点击「允许」后才执行，不点击不执行 | `Contracts.swift` 的 `NetworkConsentGate`（`Request.purpose` / `Request.scopeDescription`）；隐私政策第 7 节 |
| 无第三方 SDK | 不含统计、追踪、广告与行为分析 SDK；不读取 IDFA；不采集设备指纹；不自设许可证密钥校验；不做越狱检测 | `KeychainStore.swift` 红线声明第 1–5 条；隐私政策第 6 节 |
| 只读承诺 | HealthKit 读取封装协议明确"App 绝不写入健康数据"，无写回路径 | `Contracts.swift` 的 `HealthDataReading` 协议注释 |
| 防误触与防误导 | 开关更改先进草稿、二次确认才生效；Keychain 写入失败时不静默（`isPersistenceHealthy = false` 并提示 `persistenceFailed`，避免"以为已同意、重启后失效"的误导状态） | `ConsentManager.swift` 的 `persist()` |
| 剂量硬上限 | 单次 45 分钟、全夜 240 分钟，任何软开关不得突破（安全设计，与隐私无直接关系但限制数据消费时长） | `Contracts.swift` 的 `DoseLimits` |

---

## 6. 个人权利保障（PIPL 第 44–47 条、第 15 条）

| 权利 | 实现路径 | 实现位置 |
|---|---|---|
| 知情与决定（是否同意） | 默认全关、逐项说明书、二次确认；隐私政策全文可在设置页随时查阅 | ConsentView.swift；隐私政策第 3、12 节 |
| 查询（查阅已采集数据） | 趋势页展示本机全部夜间记录（睡眠时长、稳定时段、主观评分）；授权状态可在「授权与隐私」查阅 | TrendsView.swift（`history.records`） |
| 复制（获取副本） | 趋势页「导出」将全部本地记录导出为 JSON 文件到本机「文件」App（`.fileExporter`，`contentType: .json`）；导出动作如涉及外部服务同样走联网确认闸门；导出完成后文件由用户掌控，App 不保留副本 | TrendsView.swift 的 `.fileExporter`（`history.exportDocument` / `exportFilename`）；隐私政策第 9 节 |
| 删除 | 趋势页「删除这一夜」（单记录二次确认）；「清除全部记录」（全部二次确认，不可恢复）；卸载应用即删除沙盒内全部数据；撤回全部授权时删除 Keychain 授权记录 | TrendsView.swift 的两个 `confirmationDialog`（`history.delete(record)` / `history.deleteAll()`，对应 `SleepDataStore.deleteNight(id:)` / `deleteAll()`，Contracts.swift:240–241）；ConsentManager.swift:329 |
| 撤回同意 | 见第 4.2 节；撤回后对应功能自动降级，不影响其他功能 | ConsentManager.swift:320–346 |
| 解释与投诉 | 通过支持页联系（见支持页 docs/policy/support.zh.html 联系我们栏目，提供设备型号、系统版本、App 版本即可受理；无在线客服工单系统，直接来信） | support.zh.html |

**便捷性说明**：上述权利实现均在 App 内三步以内可达（设置页 / 趋势页），无需账号、无需联系运营方即可完成查询、复制、删除、撤回；删除与撤回均有二次确认防误操作。

---

## 7. 风险评估

依据 PIPL 第 56 条，评估对个人权益的影响与安全风险，并说明保护措施的有效性。

| 风险项 | 风险描述 | 影响程度 | 缓解措施 | 剩余风险 |
|---|---|---|---|---|
| HealthKit 系统同步 | 健康原始数据由 Apple「健康」App 生态管理，可能随用户 iCloud 健康同步在用户自己的设备间流转；该链路由 iOS 系统控制，App 无法也不干预 | 中（系统层） | App 侧只读不写、不发起任何同步；派生数据只存本机且可随时删除；Keychain 凭证 `ThisDeviceOnly` 不迁移 | 低：用户可在系统「健康」App 管理本应用的数据访问与同步设置 |
| iOS 系统层风险 | 设备丢失、越狱、备份提取等系统层风险可能波及本机数据 | 中（系统层） | 沙盒隔离 + 文件加密 + Keychain 硬件加密；密钥不随备份迁移；无远程攻击面（默认零联网） | 低：App 自身不引入任何网络暴露面，剩余风险与系统整体安全水位一致 |
| 误授权 / 误操作 | 用户误开启某类数据或误删记录 | 低 | 默认全关；说明书阅读前置；草稿 + 二次确认；撤回随时可行；删除均有确认弹窗 | 极低 |
| 授权记录泄露 | 同意凭证若明文存储会被备份带走 | 低 | 同意凭证存 Keychain（硬件加密、`ThisDeviceOnly`），不存 UserDefaults 明文 plist | 极低 |
| 数据超范围使用 | 功能迭代中扩大数据用途 | 中（流程风险） | 隐私政策第 12 节：实质变更需应用内显著提示重新确认；本评估设定复评触发（见第 8 节） | 低：依赖版本发布流程执行复评 |
| 儿童信息 | 面向 18 周岁及以上用户，不主动收集未成年人信息 | 低 | 隐私政策第 11 节明确适用人群与未成年人口径 | 低 |

**结论**：在上述缓解措施下，本应用处理敏感个人信息对个人权益的影响为**低**，安全风险为**低至中**（剩余风险集中于 HealthKit 系统同步与 iOS 系统层，均非 App 处理链路可控范围，且用户可在系统设置中自行管理）。

---

## 8. 结论

### 8.1 评估通过条件

本次评估结论为**通过**，以以下条件持续成立为前提：

1. 六类数据保持逐项独立授权、默认全关的同意机制；
2. 数据处理保持"只读 HealthKit、本机计算、本机加密存储、不出机"的架构不变；
3. 联网确认闸门（`NetworkConsentGate` 五步流程）与"夜间模式零联网"承诺持续成立；
4. 查询、复制、删除、撤回四类权利入口持续可达；
5. 隐私政策与支持页与实际实现保持一致。

### 8.2 复评触发条件

出现下列任一情形时，须在处理前重新开展影响评估并更新本文档：

- **版本更新**：App 版本更新涉及数据类别、用途、保存方式变更（新增数据类别、扩大读取范围、变更存储介质）；
- **功能变更**：新增联网功能、新增第三方 SDK、新增账号体系或后端服务、新增数据导出/共享通道、同意流程结构变更；
- **政策变更**：隐私政策实质变更（数据类别或用途变化，需应用内显著提示重新确认）；
- **评估周期**：距上次评估满 12 个月例行复评。

---

## 9. 声明

本文档为静眠开发团队的**内部合规记录**，用于支撑《个人信息保护法》第 55/56 条项下处理敏感个人信息前的必要评估留档。本文档不构成法律意见，不替代执业律师的专业判断；涉及具体法律义务的最终口径，以届时有效的法律法规与监管要求为准。联系与支持渠道以支持与帮助页（docs/policy/support.zh.html）公布的渠道为准。

---

**文档记录**

| 项 | 值 |
|---|---|
| 版本 | v1.0（首版） |
| 编制 | 合规文档工程师（自动化产出） |
| 评估对象版本 | 静眠 1.0.0 |
| 评估日期 | 2026-12-03 |
| 下次复评 | 触发条件见 8.2 节；例行复评不晚于 2027-12-03 |
