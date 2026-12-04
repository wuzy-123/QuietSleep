# AlgorithmTestVectors.md

> 基线引擎（BaselineEngine）与入睡检测（OnsetDetector）测试向量
> 版本 v1.0 · 供 macOS 侧 XCTest 对照
> 用例数：10 组

---

## 测试用例总览

| 编号 | 类别 | 覆盖范围 |
|------|------|----------|
| TC-01 | 正常基线 | 7 夜完整数据，基线就绪 |
| TC-02 | 不足基线 | 5 夜，基线不可用 |
| TC-03 | 缺失字段 | 某夜心率缺失，维度不可用 |
| TC-04 | 离群值 | 某夜心率极端离群，中位数稳健 |
| TC-05 | 边界-心率下降 | 心率恰等于阈值，不满足严格小于 |
| TC-06 | 边界-活动量 | 活动量恰高于阈值，不满足低活动 |
| TC-07 | 边界-呼吸率 | 呼吸率恰等于阈值，不满足下降 |
| TC-08 | 三条件全满足 | 入睡检测判定为 suspectedAsleep |
| TC-09 | 仅活动量满足 | 入睡检测判定为 activityNotLow |
| TC-10 | 干预窗口边界 | 90 分钟恰好 vs 91 分钟过期 |

---

## TC-01：正常 7 夜基线（心率维度）

### 输入

7 夜心率样本（每夜 1 个样本）：

| 夜 | heartRate |
|----|-----------|
| 1  | 60        |
| 2  | 62        |
| 3  | 59        |
| 4  | 61        |
| 5  | 63        |
| 6  | 60        |
| 7  | 62        |

`BaselineEngine(nights: [...], configuration: .init(trackedKinds: [.heartRate]))`

### 算式推导

**Step 1 — 收集所有样本**

```
values = [60, 62, 59, 61, 63, 60, 62]
```

**Step 2 — 排序**

```
sorted = [59, 60, 60, 61, 62, 62, 63]
```

**Step 3 — 中位数（奇数个 7，取第 4 个）**

```
median = sorted[7/2] = sorted[3] = 61
```

**Step 4 — MAD（中位绝对偏差）**

偏差：
```
|59-61|=2, |60-61|=1, |60-61|=1, |61-61|=0, |62-61|=1, |62-61|=1, |63-61|=2
```

排序偏差：
```
[0, 1, 1, 1, 1, 2, 2]
```

MAD（奇数个 7，取第 4 个）：
```
MAD = sorted_dev[7/2] = sorted_dev[3] = 1
```

**Step 5 — 基线参数**

```
restingHeartRate = 61
restingHeartRateMAD = 1
```

`baseline.isReady == true`（7 ≥ 7）

### 期望输出

```
BaselineReport:
  baseline.restingHeartRate = 61
  baseline.restingHeartRateMAD = 1
  baseline.nightCount = 7
  baseline.isReady = true
```

---

## TC-02：不足 7 夜基线

### 输入

5 夜心率样本：

| 夜 | heartRate |
|----|-----------|
| 1  | 60        |
| 2  | 62        |
| 3  | 59        |
| 4  | 61        |
| 5  | 63        |

`BaselineEngine(nights: [...], configuration: .init(trackedKinds: [.heartRate]))`

### 算式推导

```
nightCount = 5
requiredNightCount = 7
isReady = (5 >= 7) = false
remainingNights = max(0, 7-5) = 2
```

### 期望输出

```
BaselineReport:
  baseline.nightCount = 5
  baseline.isReady = false
  baseline.remainingNights = 2
```

---

## TC-03：缺失字段（心率维度不可用）

### 输入

7 夜数据，第 3 夜 heartRate 为空数组：

| 夜 | heartRate | activity | respiratoryRate |
|----|-----------|----------|-----------------|
| 1  | [60]      | [50]     | [15]            |
| 2  | [62]      | [48]     | [16]            |
| 3  | []        | [52]     | [14]            |
| 4  | [61]      | [49]     | [15]            |
| 5  | [63]      | [47]     | [17]            |
| 6  | [60]      | [51]     | [15]            |
| 7  | [62]      | [48]     | [16]            |

### 算式推导

**心率维度样本收集**（跳过第 3 夜空数组）：

```
heartSamples = [60, 62, 61, 63, 60, 62]  // 6 个样本
```

```
median = 61  // 同 TC-01
mad = 1
sampleCount = 6
isAvailable = (6 >= 7) = false
remainingNights = max(0, 7-6) = 1
```

**活动量维度**（7 夜均有数据，全部可用）：

```
activitySamples = [50, 48, 52, 49, 47, 51, 48]
sorted = [47, 48, 48, 49, 50, 51, 52]
median = 49
deviations = [2, 1, 3, 0, 2, 2, 3]
sorted_dev = [0, 1, 2, 2, 2, 3, 3]
mad = 2  // 第 4 个
isAvailable = (7 >= 7) = true
```

### 期望输出

```
BaselineReport:
  heartRate: isAvailable=false, remainingNights=1
  activity:  isAvailable=true
  respiratoryRate: isAvailable=true
  baseline.isReady = false  // 任一必需维度不可用
```

---

## TC-04：离群值处理

### 输入

7 夜数据，第 3 夜心率极端离群（1000）：

| 夜 | heartRate |
|----|-----------|
| 1  | 60        |
| 2  | 62        |
| 3  | 1000      |
| 4  | 61        |
| 5  | 63        |
| 6  | 60        |
| 7  | 62        |

### 算式推导

**收集所有样本并排序**

```
values = [60, 62, 1000, 61, 63, 60, 62]
sorted = [60, 60, 61, 62, 62, 63, 1000]
```

**中位数**（7 个，取第 4 个）：

```
median = sorted[3] = 62
```

**MAD**

偏差：
```
|60-62|=2, |60-62|=2, |61-62|=1, |62-62|=0, |62-62|=0, |63-62|=1, |1000-62|=938
```

排序偏差：
```
[0, 0, 1, 1, 2, 2, 938]
```

```
MAD = sorted_dev[3] = 1
```

**对比无离群值时**（去掉第 3 夜）：

```
values = [60, 62, 61, 63, 60, 62]
sorted = [60, 60, 61, 62, 62, 63]
median = (61+62)/2 = 61.5
mad = (0.5+1.5)/2 = 1.0
```

离群值使中位数从 61.5 微调至 62，但 MAD 保持不变（1.0）。中位数对离群值稳健。

### 期望输出

```
BaselineReport:
  restingHeartRate = 62
  restingHeartRateMAD = 1
  isReady = true
```

---

## TC-05：边界阈值 — 心率下降判定

### 背景

基线（TC-01）：median=61, MAD=1, multiplier=2

```
heartThreshold = 61 - 2 × 1 = 59
```

判定条件：`heartCurrent < heartThreshold`（严格小于）

### 输入

当前心率 = 59（恰等于阈值）

### 算式推导

```
heartRateDropped = 59 < 59 = false
```

### 期望输出

```
OnsetEvaluation:
  result = .notAsleep(reason: .heartRateNotDropped)
  allowsIntervention = false
```

---

## TC-06：边界阈值 — 活动量低活动判定

### 背景

基线（TC-01）：activity median=49, MAD=2, multiplier=2

```
activityThreshold = 49 - 2 × 2 = 45
```

判定条件：`activityCurrent <= activityThreshold`（小于等于）

### 输入

当前活动量 = 46（高于阈值 45）

### 算式推导

```
activityIsLow = 46 <= 45 = false
```

### 期望输出

```
OnsetEvaluation:
  result = .notAsleep(reason: .activityNotLow)
  allowsIntervention = false
```

---

## TC-07：边界阈值 — 呼吸率下降判定

### 背景

基线（TC-01）：respiratoryRate median=15, MAD=1, multiplier=2

```
respiratoryThreshold = 15 - 2 × 1 = 13
```

判定条件：`respiratoryCurrent < respiratoryThreshold`（严格小于）

### 输入

当前呼吸率 = 13（恰等于阈值）

### 算式推导

```
respiratoryRateDropped = 13 < 13 = false
```

### 期望输出

```
OnsetEvaluation:
  result = .notAsleep(reason: .respiratoryNotDropped)
  allowsIntervention = false
```

---

## TC-08：三条件全满足 — suspectedAsleep

### 背景

基线（TC-01）：
- HR threshold = 59, ACT threshold = 45, RR threshold = 13

### 输入

当前三信号同时低于阈值：

```
heartRateCurrent = 58  < 59  ✓
activityCurrent = 44   <= 45  ✓
respiratoryCurrent = 12 < 13  ✓
```

### 算式推导

```
heartRateDropped = 58 < 59 = true
respiratoryRateDropped = 12 < 13 = true
activityIsLow = 44 <= 45 = true
```

三条全部满足 → suspectedAsleep

### 期望输出

```
OnsetEvaluation:
  result = .suspectedAsleep(at: evidenceStart)
  allowsIntervention = true   // 需确认处于 0–90 分钟窗口内
```

---

## TC-09：仅活动量满足 — activityNotLow

### 输入

```
heartRateCurrent = 60  < 59  = false
activityCurrent = 44   <= 45  = true
respiratoryCurrent = 15 < 13  = false
```

### 算式推导

判定顺序（按代码逻辑）：

```
1. !activityIsLow → false（44<=45 为 true），跳过
2. !heartRateDropped → true（60<59 为 false），返回 .heartRateNotDropped
```

### 期望输出

```
OnsetEvaluation:
  result = .notAsleep(reason: .heartRateNotDropped)
  allowsIntervention = false
```

---

## TC-10：干预窗口边界

### 输入

干预窗口 = `DoseLimits().interventionWindow = 0...90`

**Case A — 恰好 90 分钟**

```
onsetDate = T0
now = T0 + 90 minutes
elapsedMinutes = 90

90 < 0 → false
90 > 90 → false
→ .inside
```

**Case B — 91 分钟**

```
now = T0 + 91 minutes
elapsedMinutes = 91

91 > 90 → true
→ .expired
```

### 期望输出

```
Case A (90 min):
  window = .inside(start: T0, end: T0+90min)
  allowsIntervention = true

Case B (91 min):
  window = .expired(start: T0, end: T0+90min)
  allowsIntervention = false
```

---

## 附录：测试数据速查表

### 基线数据（TC-01 ~ TC-04 共用）

```
Night 1: HR=[60]   ACT=[50]  RR=[15]
Night 2: HR=[62]   ACT=[48]  RR=[16]
Night 3: HR=[59]   ACT=[52]  RR=[14]  (TC-03 空)  (TC-04 = 1000)
Night 4: HR=[61]   ACT=[49]  RR=[15]
Night 5: HR=[63]   ACT=[47]  RR=[17]
Night 6: HR=[60]   ACT=[51]  RR=[15]
Night 7: HR=[62]   ACT=[48]  RR=[16]
```

### 阈值速查（multiplier=2）

```
HR threshold = 61 - 2×1 = 59
ACT threshold = 49 - 2×2 = 45
RR  threshold = 15 - 2×1 = 13
```

### 判定速查

```
条件1: activityCurrent <= 45     (低活动)
条件2: heartRateCurrent < 59     (心率下降)
条件3: respiratoryCurrent < 13   (呼吸率下降)
全部成立 → suspectedAsleep
```