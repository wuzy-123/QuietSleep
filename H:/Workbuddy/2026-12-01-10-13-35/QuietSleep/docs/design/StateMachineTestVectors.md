# StateMachineTestVectors.md

> 状态机（QualityStateMachine）+ 剂量控制器（DoseController）测试向量
> 版本 v1.0 · 供 macOS 侧 XCTest 对照
> 用例数：17 组

---

## 测试用例总览

| 编号 | 覆盖范围 | 关键断言 |
|------|----------|----------|
| SM-01 | standby→opening 防抖转换 | 防抖 N 分钟后才迁移 |
| SM-02 | opening→running 防抖转换 | 同上 |
| SM-03 | 运行态-稳定事件 | 连续 stable 记录 |
| SM-04 | 运行态-疑似觉醒 | suspectedAwake 记录 |
| SM-05 | 运行态-明显觉醒 | clearAwake 记录 |
| SM-06 | 窗口结束→关闭 | windowExpired 触发 closing |
| SM-07 | 剂量到限→关闭 | doseCapReached 触发 closing |
| SM-08 | 用户结束→关闭 | userStopped 触发 closing |
| SM-09 | 防抖-单分钟抖动不触发 | 中途取消，不迁移 |
| SM-10 | 防抖-连续 N 分钟触发 | 稳定计数到 0 迁移 |
| SM-11 | 冷却期拒绝重新开启 | cooldown 内 userStart 被拒 |
| SM-12 | 冷却期结束后恢复 | cooldown 过期后可重新启动 |
| SM-13 | 数据不足降级 | insufficientData 事件而非误判 |
| SM-14 | 完整周期-standby→cooldown→standby | 全链路 |
| DC-01 | 单次剂量上限 45min | 第 46 次记录触发 cap |
| DC-02 | 全夜剂量上限 240min | 第 241 次记录触发 cap |
| DC-03 | 渐入渐出包络 | fadeInGain / fadeOutGain 边界值 |

---

## SM-01：standby→opening 防抖转换

### 配置

```
debounceMinutes = 3, cooldownMinutes = 5
```

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 0 | `userStart(at: T0)` | standby→待确认 | pendingDebounce[opening]=3 |
| 1 | `tick(at: T0+60s)` | 无变化 | pendingDebounce[opening]=2 |
| 2 | `tick(at: T0+120s)` | 无变化 | pendingDebounce[opening]=1 |
| 3 | `tick(at: T0+180s)` | →opening | pendingDebounce=0，迁移，emit onsetDetected |

### 算式推导

```
t=0:  pendingDebounce = {opening: 3}
t=1:  pendingDebounce = {opening: 2}
t=2:  pendingDebounce = {opening: 1}
t=3:  pendingDebounce = {opening: 0} → 执行迁移
      transition: standby→opening, event=.onsetDetected
```

### 期望输出

```
currentState = .opening
eventLog = [.onsetDetected]
transitionLog = [{from:.standby, to:.opening, event:.onsetDetected, at:T0+180s}]
```

---

## SM-02：opening→running 防抖转换

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 0 | `onsetDetected(at: T0)` | 待确认 | pendingDebounce[running]=3 |
| 1 | `tick(at: T0+60s)` | 无变化 | pendingDebounce[running]=2 |
| 2 | `tick(at: T0+120s)` | 无变化 | pendingDebounce[running]=1 |
| 3 | `tick(at: T0+180s)` | →running | pendingDebounce=0，迁移，emit onsetDetected |

### 期望输出

```
currentState = .running
eventLog = [.onsetDetected, .onsetDetected]
transitionLog = [
  {from:.standby, to:.opening, event:.onsetDetected, at:T0+180s},
  {from:.opening, to:.running, event:.onsetDetected, at:T0+240s}
]
```

---

## SM-03：运行态-稳定事件序列

### 前置

SM-02 结束时 currentState = .running

### 时间线

| 分钟 | 操作 | eventLog | transitionLog |
|------|------|----------|---------------|
| 4 | `processMinuteEvaluation(.stable, at: T0+240s)` | +.stable | 无 |
| 5 | `processMinuteEvaluation(.stable, at: T0+300s)` | +.stable | 无 |
| 6 | `processMinuteEvaluation(.stable, at: T0+360s)` | +.stable | 无 |

### 期望输出

```
currentState = .running
eventLog = [.onsetDetected, .onsetDetected, .stable, .stable, .stable]
transitionLog = [
  {from:.standby, to:.opening, event:.onsetDetected, at:T0+180s},
  {from:.opening, to:.running, event:.onsetDetected, at:T0+240s}
]
```

---

## SM-04：运行态-疑似觉醒

### 时间线

| 分钟 | 操作 | eventLog | transitionLog |
|------|------|----------|---------------|
| 4 | `processMinuteEvaluation(.suspectedAwake, at: T0+240s)` | +.suspectedAwake | 无 |
| 5 | `processMinuteEvaluation(.stable, at: T0+300s)` | +.stable | 无 |

### 期望输出

```
currentState = .running
eventLog = [..., .suspectedAwake, .stable]
```

---

## SM-05：运行态-明显觉醒

### 时间线

| 分钟 | 操作 | eventLog | transitionLog |
|------|------|----------|---------------|
| 4 | `processMinuteEvaluation(.clearAwake, at: T0+240s)` | +.clearAwake | 无 |
| 5 | `processMinuteEvaluation(.stable, at: T0+300s)` | +.stable | 无 |

### 期望输出

```
currentState = .running
eventLog = [..., .clearAwake, .stable]
```

---

## SM-06：窗口结束→关闭

### 前置

currentState = .running

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 4 | `processMinuteEvaluation(.windowExpired, at: T0+240s)` | →closing | emit .windowExpired |
| 5 | `tick(at: T0+300s)` | →cooldown | closing 1 tick 后自动进入冷却 |

### 算式推导

```
t=240s: processMinuteEvaluation(.windowExpired)
  → emit .windowExpired
  → transitionTo(.closing, event:.windowExpired)
  → performTransition: currentState = .closing, closingTicksRemaining=1, cooldownRemaining=5

t=300s: tick()
  → currentState == .closing, closingTicksRemaining=0
  → performTransition: .closing→.cooldown, event=.stable
  → currentState = .cooldown, cooldownRemaining=5

t=360s: tick()
  → cooldownRemaining=4
...
t=600s: tick()
  → cooldownRemaining=0
  → performTransition: .cooldown→.standby, event=.stable
```

### 期望输出（t=300s 时刻）

```
currentState = .cooldown
eventLog = [..., .windowExpired]
transitionLog = [..., {from:.running, to:.closing, event:.windowExpired, at:T0+240s},
                              {from:.closing, to:.cooldown, event:.stable, at:T0+300s}]
cooldownRemainingMinutes = 5
```

---

## SM-07：剂量到限→关闭

### 前置

currentState = .running

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 4 | `handleDoseCapReached(at: T0+240s)` | →closing | emit .doseCapReached |
| 5 | `tick(at: T0+300s)` | →cooldown | closing→cooldown |

### 期望输出

```
currentState = .cooldown (at t=300s)
eventLog = [..., .doseCapReached]
transitionLog = [..., {from:.running, to:.closing, event:.doseCapReached, at:T0+240s},
                              {from:.closing, to:.cooldown, event:.stable, at:T0+300s}]
```

---

## SM-08：用户结束→关闭

### 前置

currentState = .running

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 4 | `userStopped(at: T0+240s)` | →closing | emit .userStopped |
| 5 | `tick(at: T0+300s)` | →cooldown | closing→cooldown |

### 期望输出

```
currentState = .cooldown (at t=300s)
eventLog = [..., .userStopped]
transitionLog = [..., {from:.running, to:.closing, event:.userStopped, at:T0+240s},
                              {from:.closing, to:.cooldown, event:.stable, at:T0+300s}]
```

---

## SM-09：防抖-单分钟抖动不触发

### 配置

```
debounceMinutes = 3
```

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 0 | `userStart(at: T0)` | standby→待确认 | pendingDebounce[opening]=3 |
| 1 | `tick(at: T0+60s)` | 无变化 | pendingDebounce[opening]=2 |
| 2 | `userStopped(at: T0+120s)` | 无变化 | cancelStart，pendingDebounce 清空 |
| 3 | `tick(at: T0+180s)` | 无变化 | 无 pending，不迁移 |
| 4 | `tick(at: T0+240s)` | 无变化 | 同上 |

### 算式推导

```
t=0:  pendingDebounce = {opening: 3}
t=1:  pendingDebounce = {opening: 2}
t=2:  userStopped() → cancelStart() → pendingDebounce = {}
t=3:  tick() → 无 pending，不迁移
t=4:  tick() → 无 pending，不迁移
```

### 期望输出

```
currentState = .standby   // 从未进入 opening
eventLog = []             // 无 onsetDetected
transitionLog = []        // 无任何迁移
```

---

## SM-10：防抖-连续 N 分钟触发

### 配置

```
debounceMinutes = 3
```

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 0 | `userStart(at: T0)` | standby→待确认 | pendingDebounce[opening]=3 |
| 1 | `tick(at: T0+60s)` | 无变化 | pendingDebounce[opening]=2 |
| 2 | `tick(at: T0+120s)` | 无变化 | pendingDebounce[opening]=1 |
| 3 | `tick(at: T0+180s)` | →opening | pendingDebounce=0，迁移 |

### 期望输出

```
currentState = .opening
eventLog = [.onsetDetected]
```

与 SM-01 相同，验证连续 N 分钟满足防抖条件。

---

## SM-11：冷却期拒绝重新开启

### 配置

```
debounceMinutes = 3, cooldownMinutes = 5
```

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 0-3 | SM-01~03 完整流程 | →cooldown | 冷却期开始，cooldownRemaining=5 |
| 4 | `userStart(at: T0+240s)` | 无变化 | pendingDebounce[opening]=3，但被冷却拦截 |
| 5 | `tick(at: T0+300s)` | 无变化 | 迁移被冷却检查拒绝，pendingDebounce 清空 |

### 算式推导

```
t=240s: userStart() → pendingDebounce = {opening: 3}
t=300s: tick() → 处理 pending:
  → next = 3-1 = 2 > 0 → remaining = {opening: 2}
  → 但 performTransition 检查: dest==.opening 且 currentState==.cooldown
  → pendingDebounce.removeAll() → 不迁移
  → currentState 仍为 .cooldown
```

### 期望输出

```
currentState = .cooldown
eventLog = []   // 无 onsetDetected（被冷却拦截）
transitionLog = []  // 无 standby→opening 迁移
```

---

## SM-12：冷却期结束后恢复

### 配置

```
debounceMinutes = 3, cooldownMinutes = 5
```

### 时间线

| 分钟 | 操作 | 状态变化 | 说明 |
|------|------|----------|------|
| 0-3 | SM-01~03 完整流程 | →cooldown | cooldownRemaining=5 |
| 4 | `tick(at: T0+240s)` | →standby | cooldownRemaining=4 |
| 5 | `tick(at: T0+300s)` | →standby | cooldownRemaining=3 |
| 6 | `tick(at: T0+360s)` | →standby | cooldownRemaining=2 |
| 7 | `tick(at: T0+420s)` | →standby | cooldownRemaining=1 |
| 8 | `tick(at: T0+480s)` | →standby | cooldownRemaining=0 → .standby |
| 9 | `userStart(at: T0+480s)` | standby→待确认 | pendingDebounce[opening]=3 |
| 10 | `tick(at: T0+540s)` | →opening | pendingDebounce=0，迁移 |

### 算式推导

```
t=240s: tick() → cooldownRemaining=4, currentState=.cooldown
t=300s: tick() → cooldownRemaining=3
t=360s: tick() → cooldownRemaining=2
t=420s: tick() → cooldownRemaining=1
t=480s: tick() → cooldownRemaining=0 → .standby
t=480s: userStart() → pendingDebounce={opening:3}
t=540s: tick() → pendingDebounce=0 → .opening
```

### 期望输出

```
currentState = .opening (at t=540s)
eventLog = [.onsetDetected]
transitionLog = [
  {from:.running, to:.closing, event:.windowExpired, at:T0+240s},
  {from:.closing, to:.cooldown, event:.stable, at:T0+300s},
  {from:.cooldown, to:.standby, event:.stable, at:T0+480s},
  {from:.standby, to:.opening, event:.onsetDetected, at:T0+540s}
]
```

---

## SM-13：数据不足降级

### 前置

currentState = .running

### 时间线

| 分钟 | 操作 | eventLog | transitionLog |
|------|------|----------|---------------|
| 4 | `processMinuteEvaluation(.insufficientData, at: T0+240s)` | +.insufficientData | 无（不触发 windowExpired→closing） |

### 算式推导

```
processMinuteEvaluation(.insufficientData):
  → event = .insufficientData
  → eventLog.append(.insufficientData)
  → case .windowExpired 不匹配 → 不调用 transitionTo
  → currentState 仍为 .running
```

### 期望输出

```
currentState = .running
eventLog = [..., .insufficientData]
transitionLog = [...]  // 无新增迁移
```

---

## SM-14：完整周期-standby→cooldown→standby

### 配置

```
debounceMinutes = 3, cooldownMinutes = 5
```

### 时间线（完整 15 分钟）

| 分钟 | 操作 | currentState | 事件 |
|------|------|-------------|------|
| 0 | `userStart()` | standby | pendingDebounce=3 |
| 1 | `tick()` | standby | pendingDebounce=2 |
| 2 | `tick()` | standby | pendingDebounce=1 |
| 3 | `tick()` | **opening** | onsetDetected |
| 4 | `onsetDetected()` | opening | pendingDebounce=3 |
| 5 | `tick()` | opening | pendingDebounce=2 |
| 6 | `tick()` | opening | pendingDebounce=1 |
| 7 | `tick()` | **running** | onsetDetected |
| 8 | `processMinuteEvaluation(.stable)` | running | stable |
| 9 | `processMinuteEvaluation(.stable)` | running | stable |
| 10 | `processMinuteEvaluation(.suspectedAwake)` | running | suspectedAwake |
| 11 | `processMinuteEvaluation(.windowExpired)` | **closing** | windowExpired |
| 12 | `tick()` | **cooldown** | stable |
| 13 | `tick()` | cooldown | stable |
| 14 | `tick()` | cooldown | stable |
| 15 | `tick()` | **standby** | stable |

### 期望输出

```
最终 currentState = .standby
eventLog = [onsetDetected×2, stable×2, suspectedAwake, windowExpired]
transitionLog = [
  standby→opening (onsetDetected),
  opening→running (onsetDetected),
  running→closing (windowExpired),
  closing→cooldown (stable),
  cooldown→standby (stable)
]
```

---

## DC-01：单次剂量上限 45 分钟

### 配置

```
DoseLimits(maxSingleSessionMinutes: 45, maxNightlyMinutes: 240)
```

### 算式推导

```
t=0:  tryStartSession() → true, sessionStart=T0
t=1:  recordMinutes(1, T0+60s) → sessionMinutes=1, nightlyTotal=1
t=2:  recordMinutes(1, T0+120s) → sessionMinutes=2
...
t=45: recordMinutes(1, T0+2700s) → sessionMinutes=45, nightlyTotal=45
t=46: recordMinutes(1, T0+2760s) → 45+1=46 > 45 → cap!
      capped = 45-45 = 0 → sessionMinutes=45, nightlyTotal=45
      return true (capReached)
```

### 期望输出

```
t=45: recordMinutes(1) → returns false, sessionMinutes=45
t=46: recordMinutes(1) → returns true (capReached)
      sessionStart = nil (会话关闭)
      onDoseCapReached 回调触发
```

---

## DC-02：全夜剂量上限 240 分钟

### 配置

```
DoseLimits(maxSingleSessionMinutes: 45, maxNightlyMinutes: 240)
```

### 算式推导

```
t=0:  startNewNight(T0) → nightlyTotal=0, sessionStart=T0
t=1:  recordMinutes(1) → nightlyTotal=1
...
t=45: recordMinutes(1) → nightlyTotal=45, sessionMinutes=45
      // 单次上限触发！sessionStart=nil, capReached
t=46-240: recordMinutes(1) → sessionStart=nil, returns false
t=241: recordMinutes(1) → sessionStart=nil → returns false
       // 全夜上限从未达到（因为单次已触发）
```

**修正**：单次上限先触发，全夜上限不适用。要测试全夜上限，需不同场景：

```
// 场景：单次上限放宽或会话中断后重新开始
t=0:  startNewNight(T0)
t=1:  tryStartSession() → true
t=2-45: recordMinutes(1) → nightlyTotal=44, sessionMinutes=44
t=46: recordMinutes(1) → 单次 cap → capReached=true

// 要测试全夜上限，需多次会话：
t=0:  startNewNight(T0)
t=1:  tryStartSession() → true
t=2-45: recordMinutes(1) → nightlyTotal=44, sessionMinutes=44
t=46: recordMinutes(1) → 单次 cap → capReached
      // 会话关闭，nightlyTotal 保留 44
t=60: startNewNight(T0+3600s) → nightlyTotal=0 (新夜重置)
t=61: tryStartSession() → true
t=62-206: recordMinutes(1) → nightlyTotal=44+145=189, sessionMinutes=145
t=207: recordMinutes(1) → nightlyTotal=190, sessionMinutes=146
...
t=241: recordMinutes(1) → nightlyTotal=240 → capReached!
```

### 期望输出

```
单次上限: 第 46 次 recordMinutes 返回 true
全夜上限: 第 241 次 recordMinutes 返回 true（跨夜累计后达到）
```

---

## DC-03：渐入渐出包络

### 配置

```
DoseLimits():
  fadeInRange = 10...20
  fadeOutRange = 20...30
FadeEnvelopeConfiguration:
  fadeInSeconds = 15 (范围内中值)
  fadeOutSeconds = 25 (范围内中值)
```

### 算式推导

**渐入增益** `gain = clamp(elapsed / 15, 0, 1)`

| elapsed(s) | 计算 | gain |
|------------|------|------|
| 0 | 0/15 = 0 | 0.0 |
| 5 | 5/15 = 0.333 | 0.333 |
| 10 | 10/15 = 0.667 | 0.667 |
| 15 | 15/15 = 1.0 | 1.0 |
| 20 | 20/15 = 1.333 → clamp | 1.0 |
| 30 | 30/15 = 2.0 → clamp | 1.0 |

**渐出增益** `gain = clamp((1 - elapsed) / 25, 0, 1)`

| elapsed(s) | 计算 | gain |
|------------|------|------|
| 0 | 1/25 = 0.04 | 0.04 |
| 15 | 10/25 = 0.4 | 0.4 |
| 20 | 5/25 = 0.2 | 0.2 |
| 25 | 0/25 = 0 | 0.0 |
| 30 | -1/25 = -0.04 → clamp | 0.0 |
| 60 | -2.4 → clamp | 0.0 |

### 期望输出

```
fadeInGain(0) = 0.0
fadeInGain(15) = 1.0
fadeInGain(20) = 1.0  // 超范围 clamp

fadeOutGain(0) = 0.04
fadeOutGain(25) = 0.0
fadeOutGain(30) = 0.0  // 负值 clamp
```

---

## 附录：状态机配置速查

| 参数 | 默认值 | 说明 |
|------|--------|------|
| debounceMinutes | 3 | 防抖分钟数 |
| cooldownMinutes | 5 | 冷却期分钟数 |
| evaluationIntervalMinutes | 1 | 研判间隔（分钟） |

## 附录：DoseLimits 速查

| 参数 | 默认值 | 说明 |
|------|--------|------|
| maxSingleSessionMinutes | 45 | 单次干预最长分钟数 |
| maxNightlyMinutes | 240 | 全夜累计最长分钟数 |
| fadeInRange | 10...20 | 渐入秒数范围 |
| fadeOutRange | 20...30 | 渐出秒数范围 |
| interventionWindow | 0...90 | 干预窗口分钟数 |

## 附录：衰减/渐变公式

```
渐入:  gain = clamp(elapsed / fadeInSeconds, 0, 1)
渐出:  gain = clamp((1 - elapsed) / fadeOutSeconds, 0, 1)
```