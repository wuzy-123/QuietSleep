# algorithm-parameters-v1.md

> 算法参数冻结文档 v1.0
> 全部阈值 / 窗口 / 时长参数一览，供 macOS 侧 XCTest 对照
> 版本 v1.0 · 冻结日期：2026-12-03

---

## 参数总览

| # | 参数名 | 所属组件 | 值 | 类型 | 来源依据 |
|---|--------|----------|-----|------|----------|
| P-01 | requiredNightCount | Contracts | 7 | Int | 7 夜个人基线，满 7 夜才启用自动干预 |
| P-02 | trackedKinds (默认) | BaselineEngine | [.heartRate, .activity, .respiratoryRate] | [DataKind] | 入睡检测所需最小三信号组合 |
| P-03 | heartRateMADMultiplier | OnsetDetector | 2.0 | Double | 双倍 MAD 作为心率下降阈值系数 |
| P-04 | respiratoryRateMADMultiplier | OnsetDetector | 2.0 | Double | 双倍 MAD 作为呼吸率下降阈值系数 |
| P-05 | activityMADMultiplier | OnsetDetector | 2.0 | Double | 双倍 MAD 作为活动量低活动阈值系数 |
| P-06 | relativeMADFloorRatio | OnsetDetector | 0.01 | Double | MAD 退化为 0 时按中位数 1% 取下限，防止鲁棒区间过窄 |
| P-07 | lookbackMinutes | OnsetDetector | 10 | Int | 回看窗口长度（分钟），仅使用 now 前 10 分钟样本 |
| P-08 | minimumSamplesPerSignal | OnsetDetector | 3 | Int | 每个信号回看窗口内最少样本数 |
| P-09 | interventionWindow (默认) | DoseLimits | 0...90 | ClosedRange<Int> | 疑似入睡后 0–90 分钟允许干预 |
| P-10 | maxSingleSessionMinutes | DoseLimits | 45 | Int | 单次干预最长 45 分钟 |
| P-11 | maxNightlyMinutes | DoseLimits | 240 | Int | 全夜累计最长 4 小时（240 分钟） |
| P-12 | fadeInRange | DoseLimits | 10...20 | ClosedRange<Double> | 渐入时长秒数区间 |
| P-13 | fadeOutRange | DoseLimits | 20...30 | ClosedRange<Double> | 渐出时长秒数区间 |
| P-14 | debounceMinutes (默认) | QualityStateMachine | 3 | Int | 状态变更防抖分钟数 |
| P-15 | cooldownMinutes (默认) | QualityStateMachine | 5 | Int | 关闭后冷却期分钟数 |
| P-16 | evaluationIntervalMinutes (默认) | QualityStateMachine | 1 | Int | 运行态研判间隔（分钟） |
| P-17 | fadeInSeconds (默认) | FadeEnvelopeConfiguration | 15 | Double | 渐入时长（秒），取 [10,20] 范围内中值 |
| P-18 | fadeOutSeconds (默认) | FadeEnvelopeConfiguration | 25 | Double | 渐出时长（秒），取 [20,30] 范围内中值 |

---

## P-01：requiredNightCount = 7

| 属性 | 值 |
|------|-----|
| 所属类型 | `PersonalBaseline.requiredNightCount` |
| 值 | `7` |
| 来源依据 | 个人基线需积累 7 夜数据才能建立可靠分布；少于 7 夜基线不可信，自动干预不可启用 |
| 版本 | v1.0 |
| 可变性 | 冻结，后续版本不得修改 |

---

## P-02：trackedKinds 默认 = [.heartRate, .activity, .respiratoryRate]

| 属性 | 值 |
|------|-----|
| 所属类型 | `BaselineEngine.Configuration.trackedKinds` |
| 值 | `[.heartRate, .activity, .respiratoryRate]` |
| 来源依据 | 入睡检测三条件所需的最小信号组合：心率下降、活动量降低、呼吸率下降 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-03 ~ P-05：MAD 倍数（均为 2.0）

| 参数 | heartRate | respiratoryRate | activity |
|------|-----------|-----------------|----------|
| MAD 倍数 | 2.0 | 2.0 | 2.0 |
| 判定条件 | `current < median - 2×MAD` | `current < median - 2×MAD` | `current <= median - 2×MAD` |
| 来源依据 | 双倍 MAD 构造鲁棒下界，兼顾灵敏度与抗离群；2× 是平衡异常检测与误报的经验值 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-06：relativeMADFloorRatio = 0.01

| 属性 | 值 |
|------|-----|
| 所属类型 | `OnsetDetector.Configuration.relativeMADFloorRatio` |
| 值 | `0.01` |
| 来源依据 | 当 MAD 退化为 0（所有样本完全相同）时，鲁棒区间变为 median-0=median，无法检测下降。此时按 `median × 1%` 取下限，保证区间始终可触发 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-07：lookbackMinutes = 10

| 属性 | 值 |
|------|-----|
| 所属类型 | `OnsetDetector.Configuration.lookbackMinutes` |
| 值 | `10` |
| 来源依据 | 回看最近 10 分钟样本计算当前中位数；兼顾响应速度与噪声过滤 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-08：minimumSamplesPerSignal = 3

| 属性 | 值 |
|------|-----|
| 所属类型 | `OnsetDetector.Configuration.minimumSamplesPerSignal` |
| 值 | `3` |
| 来源依据 | 每个信号至少 3 个样本才能计算可靠的中位数；太少样本中位数不稳定 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-09：interventionWindow = 0...90

| 属性 | 值 |
|------|-----|
| 所属类型 | `DoseLimits.interventionWindow` |
| 值 | `0...90` |
| 来源依据 | 疑似入睡后 0–90 分钟允许输出干预；超过 90 分钟认为入睡已稳定，不再干预 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-10：maxSingleSessionMinutes = 45

| 属性 | 值 |
|------|-----|
| 所属类型 | `DoseLimits.maxSingleSessionMinutes` |
| 值 | `45` |
| 来源依据 | 单次干预最长 45 分钟（30 分钟音频 + 15 分钟渐入渐出缓冲），超过则强制关闭 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-11：maxNightlyMinutes = 240

| 属性 | 值 |
|------|-----|
| 所属类型 | `DoseLimits.maxNightlyMinutes` |
| 值 | `240` |
| 来源依据 | 全夜累计干预最长 4 小时（240 分钟），超过则强制关闭并进入冷却 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-12：fadeInRange = 10...20

| 属性 | 值 |
|------|-----|
| 所属类型 | `DoseLimits.fadeInRange` |
| 值 | `10...20` |
| 来源依据 | 渐入时长 10–20 秒，过快有突兀感，过慢占用过多干预窗口 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-13：fadeOutRange = 20...30

| 属性 | 值 |
|------|-----|
| 所属类型 | `DoseLimits.fadeOutRange` |
| 值 | `20...30` |
| 来源依据 | 渐出时长 20–30 秒，与渐入对称，避免突然静音惊醒用户 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-14：debounceMinutes = 3

| 属性 | 值 |
|------|-----|
| 所属类型 | `QualityStateMachineConfiguration.debounceMinutes` |
| 值 | `3` |
| 来源依据 | 状态变更需连续 3 分钟确认，过滤单分钟抖动；3 分钟足够覆盖设备重启/网络延迟等异常 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-15：cooldownMinutes = 5

| 属性 | 值 |
|------|-----|
| 所属类型 | `QualityStateMachineConfiguration.cooldownMinutes` |
| 值 | `5` |
| 来源依据 | 关闭后 5 分钟冷却期，防止用户反复启停造成循环干预；5 分钟约等于 1 次完整干预时长 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-16：evaluationIntervalMinutes = 1

| 属性 | 值 |
|------|-----|
| 所属类型 | `QualityStateMachineConfiguration.evaluationIntervalMinutes` |
| 值 | `1` |
| 来源依据 | 运行态每分钟研判一次，平衡响应速度与计算开销 |
| 版本 | v1.0 |
| 可变性 | 冻结 |

---

## P-17：fadeInSeconds = 15

| 属性 | 值 |
|------|-----|
| 所属类型 | `FadeEnvelopeConfiguration.fadeInSeconds` |
| 值 | `15` |
| 来源依据 | 取 fadeInRange [10,20] 范围内中值 15 秒，保证渐入平滑且不浪费窗口 |
| 版本 | v1.0 |
| 可变性 | 冻结（取值须在 [10,20] 内） |

---

## P-18：fadeOutSeconds = 25

| 属性 | 值 |
|------|-----|
| 所属类型 | `FadeEnvelopeConfiguration.fadeOutSeconds` |
| 值 | `25` |
| 来源依据 | 取 fadeOutRange [20,30] 范围内中值 25 秒，与 fadeIn 15 秒合计 40 秒，不超过单次上限 45 分钟 |
| 版本 | v1.0 |
| 可变性 | 冻结（取值须在 [20,30] 内） |

---

## 判定公式速查

### 入睡三条件（OnsetDetector）

```
条件1 (低活动):   activityCurrent <= activityMedian - k_act × MAD_activity
条件2 (心率下降):  heartRateCurrent    < heartRateMedian    - k_hr  × MAD_heartRate
条件3 (呼吸率下降): respiratoryCurrent < respiratoryMedian - k_rr  × MAD_respiratoryRate

全部成立 → suspectedAsleep
```

### 鲁棒阈值（OnsetDetector）

```
effectiveMAD = max(MAD, |median| × relativeMADFloorRatio)
threshold    = median - k × effectiveMAD
```

### 状态机流转（QualityStateMachine）

```
standby --(userStart, 防抖N)--> opening --(onsetDetected, 防抖N)--> running
running --> closing --(1 tick)--> cooldown --(cooldownMinutes)--> standby
closing --> (冷却期内) 拒绝 opening 重新进入
```

### 剂量约束（DoseController）

```
单次:  sessionMinutes + elapsed <= maxSingleSessionMinutes (45)
全夜:  nightlyTotalMinutes + elapsed <= maxNightlyMinutes (240)
渐入:  gain = clamp(elapsed / fadeInSeconds, 0, 1)       // fadeInSeconds ∈ [10,20]
渐出:  gain = clamp((1 - elapsed) / fadeOutSeconds, 0, 1) // fadeOutSeconds ∈ [20,30]
```

---

## 版本变更记录

| 版本 | 日期 | 变更 |
|------|------|------|
| v1.0 | 2026-12-03 | 初始冻结：全部参数纳入管控 |