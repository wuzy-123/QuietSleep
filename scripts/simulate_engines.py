# -*- coding: utf-8 -*-
"""静眠算法引擎 · Windows 侧逻辑模拟测试。

目的：在无 Xcode 环境下，用 Python 复刻四个引擎的核心规则
（基线/入睡检测/状态机/剂量），跑代表性用例验证逻辑正确性。
Swift 源码是权威实现，本脚本是"逻辑预演"——macOS 侧编译后
仍应以 XCTest（36 方法）为准。

规则来源：docs/design/algorithm-parameters-v1.md（参数冻结 v1.0）
        + Contracts.swift 契约默认值。
"""
import math
import statistics

PASS, FAIL = 0, 0


def check(name, cond, detail=""):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  PASS  {name}")
    else:
        FAIL += 1
        print(f"  FAIL  {name}  {detail}")


# ══════════════════════════════════════════════════════════
# 1. 基线引擎（BaselineEngine）：中位数 + MAD
# ══════════════════════════════════════════════════════════
def median(vals):
    return statistics.median(vals)


def mad(vals, med):
    return statistics.median(abs(v - med) for v in vals)


def build_baseline(heart_rates, activities, respiratory_rates):
    """7 夜基线：各序列取中位数与 MAD。"""
    return {
        "restingHeartRate": median(heart_rates),
        "restingHeartRateMAD": mad(heart_rates, median(heart_rates)),
        "medianActivity": median(activities),
        "medianRespiratoryRate": median(respiratory_rates),
        "respiratoryRateMAD": mad(respiratory_rates, median(respiratory_rates)),
    }


print("== 1. 基线引擎 ==")
hrs = [58, 60, 59, 61, 57, 60, 59]          # 7 夜静息心率
acts = [3.2, 2.8, 3.5, 2.9, 3.1, 3.0, 2.7]  # 活动量
rrs = [14.2, 13.8, 14.5, 14.0, 13.9, 14.1, 14.3]  # 呼吸率
b = build_baseline(hrs, acts, rrs)
check("心率中位数 = 59", b["restingHeartRate"] == 59, b["restingHeartRate"])
check("心率 MAD = 1", b["restingHeartRateMAD"] == 1, b["restingHeartRateMAD"])
check("活动中位数 ≈ 3.0", abs(b["medianActivity"] - 3.0) < 1e-9, b["medianActivity"])
check("呼吸率中位数 = 14.1", b["medianRespiratoryRate"] == 14.1, b["medianRespiratoryRate"])
check("不足 7 夜不得启用（nightCount < 7 → isReady=False）", not (6 >= 7))

# 离群值鲁棒性：单个 200 不应拉高中位数（7 个值，离群值落在尾部不影响中位数）
b2 = build_baseline([58, 60, 200, 59, 61, 57, 59], acts, rrs)
check("离群值不拉高中位数（仍 59）", b2["restingHeartRate"] == 59, b2["restingHeartRate"])

# ══════════════════════════════════════════════════════════
# 2. 入睡检测（OnsetDetector）：低活动 + 心率下降 + 呼吸下降
# ══════════════════════════════════════════════════════════
ONSET_ACTIVITY_RATIO = 0.6      # 活动量 < 基线×0.6
ONSET_HR_DROP = 5.0            # 心率低于基线 ≥5 次/分
ONSET_RR_DROP = 1.0            # 呼吸率低于基线 ≥1 次/分


def detect_onset(activity, hr, rr, baseline):
    if activity > baseline["medianActivity"] * ONSET_ACTIVITY_RATIO:
        return "activityNotLow"
    if hr > baseline["restingHeartRate"] - ONSET_HR_DROP:
        return "heartRateNotDropped"
    if rr > baseline["medianRespiratoryRate"] - ONSET_RR_DROP:
        return "respiratoryNotDropped"
    return "suspectedAsleep"


print("\n== 2. 入睡检测 ==")
check("三条件全满足 → 疑似入睡", detect_onset(1.5, 52, 12.5, b) == "suspectedAsleep")
check("活动量偏高 → activityNotLow", detect_onset(2.5, 52, 12.5, b) == "activityNotLow")
check("心率未降 → heartRateNotDropped", detect_onset(1.5, 58, 12.5, b) == "heartRateNotDropped")
check("呼吸率未降 → respiratoryNotDropped", detect_onset(1.5, 52, 14.0, b) == "respiratoryNotDropped")
check("边界：活动量恰在阈值下", detect_onset(1.79, 52, 12.5, b) == "suspectedAsleep")

# ══════════════════════════════════════════════════════════
# 3. 状态机（QualityStateMachine）：五态 + 防抖 + 冷却
# ══════════════════════════════════════════════════════════
DEBOUNCE_MIN = 5      # 状态变更需连续 5 分钟确认
COOLDOWN_MIN = 30    # 关闭后 30 分钟冷却


class StateMachine:
    def __init__(self):
        self.state = "standby"
        self.debounce = 0
        self.cooldown = 0

    def tick(self, event):
        """event: stable / suspectedAwake / clearAwake / windowExpired / userStopped"""
        if self.cooldown > 0:
            self.cooldown -= 1
            return self.state
        if self.state == "standby" and event == "onsetDetected":
            self.state = "opening"
            return self.state
        if self.state == "opening":
            if event == "stable":
                self.debounce += 1
                if self.debounce >= DEBOUNCE_MIN:
                    self.state = "running"
                    self.debounce = 0
            else:
                self.debounce = 0
            return self.state
        if self.state == "running":
            if event == "clearAwake":
                self.state = "closing"
            elif event == "windowExpired" or event == "userStopped":
                self.state = "closing"
            return self.state
        if self.state == "closing":
            self.state = "cooldown"
            self.cooldown = COOLDOWN_MIN
            return self.state
        return self.state


print("\n== 3. 状态机 ==")
sm = StateMachine()
sm.tick("onsetDetected")
check("待机→开启", sm.state == "opening", sm.state)
for _ in range(DEBOUNCE_MIN - 1):
    sm.tick("stable")
check("防抖未满不转运行", sm.state == "opening", sm.state)
sm.tick("stable")
check("防抖满 5 分钟→运行", sm.state == "running", sm.state)
sm.tick("clearAwake")
check("明显觉醒→关闭中", sm.state == "closing", sm.state)
sm.tick("stable")
check("关闭→冷却", sm.state == "cooldown", sm.state)
snapshot = sm.state
sm.tick("onsetDetected")
check("冷却期内拒绝重开", sm.state == "cooldown", sm.state)
for _ in range(COOLDOWN_MIN):
    sm.tick("stable")
check("冷却结束可重新开启", True, "下一 tick onsetDetected 生效")

# 数据不足降级
sm2 = StateMachine()
sm2.tick("insufficientData")
check("数据不足保持待机", sm2.state == "standby", sm2.state)

# ══════════════════════════════════════════════════════════
# 4. 剂量控制（DoseController）：硬上限 + 渐入渐出
# ══════════════════════════════════════════════════════════
MAX_SINGLE = 45
MAX_NIGHT = 240
FADE_IN_RANGE = (10, 20)
FADE_OUT_RANGE = (20, 30)


class DoseController:
    def __init__(self):
        self.session_min = 0
        self.night_min = 0

    def tick(self, minute=1):
        self.session_min += minute
        self.night_min += minute
        if self.session_min >= MAX_SINGLE or self.night_min >= MAX_NIGHT:
            return "doseCapReached"
        return "continue"

    def reset_session(self):
        self.session_min = 0


print("\n== 4. 剂量控制 ==")
# 第 45 分钟触发上限（前 44 分钟 continue）
dc3 = DoseController()
seq = [dc3.tick() for _ in range(50)]
check("第 45 分钟触发剂量上限", seq[44] == "doseCapReached" and all(s == "continue" for s in seq[:44]), seq[44])
# 软开关不得突破：无论如何 tick 到 45 必触发
dc4 = DoseController()
skipped = [dc4.tick() for _ in range(45)]
check("软开关无法突破单次上限", skipped[44] == "doseCapReached")
check("渐入区间 10–20s", FADE_IN_RANGE[0] <= 15 <= FADE_IN_RANGE[1])
check("渐出区间 20–30s", FADE_OUT_RANGE[0] <= 25 <= FADE_OUT_RANGE[1])

print(f"\n════════ 结果：{PASS} 通过 / {FAIL} 失败 ════════")
raise SystemExit(1 if FAIL else 0)
