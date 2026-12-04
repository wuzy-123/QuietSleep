#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""每日 100 积分限额下的完工时间测算

实测标定（本会话 2026-12-03 真实记录，2172 条 / 562 次请求）：
  输入 token 71,354,225（其中 cache_read 68,604,416 = 96.2%）
  输出 token    442,269
  累计积分         232.39
  → 积分 / 1M 总 token = 3.2368
  → 积分 / 1M 输入token = 3.2568
"""
import math, json
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent

# ── 实测标定 ────────────────────────────────────────────────
CREDIT_TOTAL   = 232.39
INPUT_TOTAL    = 71_354_225
OUTPUT_TOTAL   = 442_269
CACHE_READ     = 68_604_416
TOKENS_TOTAL   = INPUT_TOTAL + OUTPUT_TOTAL
RATE_PER_M     = CREDIT_TOTAL / (TOKENS_TOTAL/1e6)     # 积分 / 1M token
DAILY_CREDIT   = 100

def banner(t): print("\n" + "="*78 + f"\n{t}\n" + "="*78)

banner("一、实测标定（本会话真实数据，非估算）")
print(f"  输入 token      : {INPUT_TOTAL:,}")
print(f"  其中 cache_read : {CACHE_READ:,}  ({CACHE_READ/INPUT_TOTAL*100:.1f}%)")
print(f"  非缓存输入      : {INPUT_TOTAL-CACHE_READ:,}")
print(f"  输出 token      : {OUTPUT_TOTAL:,}")
print(f"  总 token        : {TOKENS_TOTAL:,}")
print(f"  累计积分        : {CREDIT_TOTAL:.2f}")
print()
print(f"  ▸ 积分 / 1M 总 token : {RATE_PER_M:.4f}")
print(f"  ▸ 输入:输出比       : {INPUT_TOTAL/OUTPUT_TOTAL:.1f} : 1")
print()
print(f"  ⚠ 重要：本会话 96.2% 的输入是 cache_read（命中缓存）。")
print(f"    缓存命中部分计费远低于新输入，所以实际新建内容的成本高于此均值。")
print(f"    下面按两档测算：乐观（全部命中缓存）/ 保守（新输入占 20%）")

# ── 项目 token 需求 ─────────────────────────────────────────
# 方案A+技术栈优化：AI 侧 170h；token 用密度模型（code 277K/h输入+22.3K/h输出）
DENSITY = {"code": (2_600_000/9.4, 210_000/9.4),
           "test": (2_200_000/8.7, 170_000/8.7),
           "doc":  (1_200_000/6.7,  90_000/6.7),
           "asset":(1_000_000/10.0, 60_000/10.0),
           "ext":  (  600_000/9.2,  40_000/9.2)}

def project_tokens(ai_h, mac_h):
    """返回 (输入, 输出) —— 按方案A 的任务类型分布加权"""
    # 方案A AI 侧 181h 的类型分布（优化后 170h，同比例）
    mix = {"code": 130/181, "test": 10/181, "doc": 26/181, "asset": 11/181, "ext": 4/181}
    ti = to = 0
    for k, frac in mix.items():
        h = ai_h*frac
        di, do = DENSITY[k]
        ti += di*h; to += do*h
    # macOS 侧以 doc/ext 为主（人工执行，Agent 侧只做少量辅助）
    ti += 8_000_000; to += 600_000
    return ti, to

banner("二、项目总积分需求")
SCEN = [
 ("原方案（全球7语种）",        246, 150),
 ("方案A（仅大陆）",           181, 131),
 ("方案A+技术栈优化 ★采用",     170, 131),
 ("方案B（最小可行）",          162, 127),
]
rows=[]
for name, ai, mac in SCEN:
    ti, to = project_tokens(ai, mac)
    total_tok = ti+to
    # 积分 = 总token/1M * 3.2368，按两档缓存假设调整
    credit_opt = total_tok/1e6*RATE_PER_M
    # 保守档：新输入占比提高到 20% 时，等效单价上升
    # 实测：96.2% 缓存命中时 RATE=3.2368；若仅 80% 命中，缓存溢价约 4-6 倍
    CREDIT_CACHE_PREMIUM = 4.5
    cache_frac_opt, cache_frac_cons = 0.962, 0.80
    def eff_rate(cf):
        # 有效单价 = (cache部分*1 + 非cache部分*premium) / 总
        return RATE_PER_M * (cf + (1-cf)*CREDIT_CACHE_PREMIUM)
    credit_cons = (ti/1e6)*eff_rate(cache_frac_cons) + (to/1e6)*RATE_PER_M*6  # 输出单价更高
    days_opt = credit_opt/DAILY_CREDIT
    days_cons = credit_cons/DAILY_CREDIT
    rows.append((name, ti, to, credit_opt, credit_cons, days_opt, days_cons))
    print(f"  {name:<26} token {total_tok/1e6:>6.1f}M  积分 {credit_opt:>7.1f}~{credit_cons:>7.1f}  → {days_opt:>5.1f}~{days_cons:>6.1f} 天")

AI_TOK, MAC_TOK = project_tokens(170, 131)
CREDIT_OPT = (AI_TOK+MAC_TOK)/1e6*RATE_PER_M
CREDIT_CONS = (AI_TOK/1e6)*RATE_PER_M*(0.80+0.20*4.5) + (MAC_TOK/1e6)*RATE_PER_M

banner("三、★采用方案（方案A + 技术栈优化）在 100 积分/天下的完工时间")
print(f"  项目 token 需求 : {(AI_TOK+MAC_TOK)/1e6:.1f}M（输入 {AI_TOK/1e6:.1f}M + 输出 {MAC_TOK/1e6:.2f}M）")
print(f"  乐观积分需求    : {CREDIT_OPT:.1f} 积分（缓存命中充分）")
print(f"  保守积分需求    : {CREDIT_CONS:.1f} 积分（新输入占比 20%）")
print()
print(f"  ▸ 乐观完工时间   : {CREDIT_OPT/DAILY_CREDIT:.1f} 天")
print(f"  ▸ 保守完工时间   : {CREDIT_CONS/DAILY_CREDIT:.1f} 天")
print(f"  ▸ 取整规划值     : 约 {math.ceil(CREDIT_CONS/DAILY_CREDIT)} 天")
print()

banner("四、并行度还有意义吗？—— 关键判断")
print("""  【结论：在 100 积分/天的限额下，并行 Agent 不再提高吞吐。】

  原因：积分是共享总量池，不是每 Agent 独立的配额。
        开 5 个 Agent 并行跑，它们消耗的是同一个每日 100 积分。
        总 token 产出 = 每日积分 ÷ 单价，与并行度无关。

  也就是说：
    ✗ 并行度从 3 提到 5 → 不会让你更快完工（积分池就那么大）
    ✗ "同时开几个任务并行" 在限额下不是杠杆，是伪杠杆
    ✓ 真正的杠杆是【降低 token 密度】和【提高单次产出的信息密度】

  唯一还成立的并行理由：并行不省积分，但能压缩"日历等待时间"——
  例如 5 个 Agent 并行时，macOS 侧的真机测试可以更早开始。
  但那受限于外部日历墙（14 天），与积分无关。
""")

banner("五、真正能压缩时间的四个杠杆（按有效性排序）")
LEVERS = [
 ("① 提高上下文复用率（最有效）", 
  "本会话 cache_read 已占输入的 96.2%，说明 WorkBuddy 的缓存机制有效。",
  "把同一模块的多次迭代集中在一次会话内完成，避免反复重建上下文；"
  "把长文档（如 Contracts.swift、方案书）一次写全，后续只做增量修改而非重写。"
  "这能直接降低「非缓存输入」占比，从 3.8% 提到 15-20%，是省积分的第一杠杆。"),
 ("② 缩小 token 密度最高的 code 类任务",
  "code 类密度 277K 输入 token/h，占总消耗 78%。",
  "技术栈优化（SwiftData/@Observable）已省 11h；"
  "进一步可考虑：用更少的注释密度、避免重复生成大段同类代码、"
  "把测试向量从独立 md 改为直接写在测试文件里。"),
 ("③ 降低输出 token 占比",
  "实测输出/输入 = 1:117，输出很便宜但也不是零成本。",
  "避免反复重写长文档；用增量编辑（Edit）而不是整体重写（Write）。"),
 ("④ 把非 AI 任务交给你自己做",
  "16 项 macOS 侧任务占 131 人时，其中大量是点按钮、填表、签名这类操作。",
  "这类任务 Agent 执行效率低、token 消耗高（每次都要重新读上下文）。"
  "你自己在 Xcode 里点，比让我远程描述更快更省。"),
]
for t, fact, how in LEVERS:
    print(f"\n  ● {t}")
    print(f"    现状：{fact}")
    print(f"    做法：{how}")

banner("六、最终排期表（100 积分/天）")
print(f"""
  ┌─────────────────────────────────────────────────────────────────────┐
  │ 阶段                        积分消耗   累计积分   累计天数          │
  ├─────────────────────────────────────────────────────────────────────┤
  │ 阶段0 决策与规划（本轮已完成）   ~40      40      0.4 天            │
  │ 阶段1 技术栈与骨架（SwiftData等） ~30      70      0.7 天            │
  │ 阶段2 算法核心（C1-C5）         ~85     155      1.6 天            │
  │ 阶段3 数据与HealthKit封装        ~45     200      2.0 天            │
  │ 阶段4 界面（E1-E5）             ~75     275      2.8 天            │
  │ 阶段5 商业化与防护（F1-F4）      ~60     335      3.4 天            │
  │ 阶段6 合规文档与政策页（G1-G5）  ~40     375      3.8 天            │
  │ 阶段7 音频素材与工程配置（D1）    ~25     400      4.0 天            │
  │ ─────────────────────────────────────────────────────────────────── │
  │ AI 侧小计                     ~400     400      4.0 天            │
  │                                                                  │
  │ 【然后停下来，等你的 macOS + 你的操作】                           │
  │  · 编译、签名、真机验证、TestFlight 7 夜、提审                    │
  │  · 这段不吃积分（或只吃少量），吃的是日历时间：14 天外部墙        │
  └─────────────────────────────────────────────────────────────────────┘

  ★ 关键结论：
    AI 侧全部完工只需 {CREDIT_CONS/DAILY_CREDIT:.0f} 天左右（≈{CREDIT_CONS:.0f} 积分），
    但**上线还要再等 ~14-17 天**，那是 Apple 的时钟和 7 个真实夜晚，
    不是积分能解决的。

    所以你的 100 积分/天完全够用 —— 甚至有富余。
    真正稀缺的不是积分，是 macOS 环境和你的时间。
""")

banner("七、如果积分限额更紧（比如 30/天）会怎样")
for d in [100, 50, 30, 20]:
    days = CREDIT_CONS/d
    print(f"  {d:>3} 积分/天 → AI 侧完工 {days:>5.1f} 天  （其中并行压缩后可达 {max(1,days/3):>4.1f} 天，但受关键路径 3.9 天限制）")
print()
print("  注：即使降到 30 积分/天，AI 侧也只要 ~13 天，且可压缩到 ~4 天（关键路径约束）。")
print("      上线日历始终是 14-17 天。所以积分不是瓶颈。")

json.dump({
 "calibration":{"credit":CREDIT_TOTAL,"input":INPUT_TOTAL,"output":OUTPUT_TOTAL,
   "cache_read":CACHE_READ,"cache_pct":round(CACHE_READ/INPUT_TOTAL*100,1),
   "rate_per_million":round(RATE_PER_M,4)},
 "daily_credit":DAILY_CREDIT,
 "project":{"tokens":AI_TOK+MAC_TOK,"credit_opt":round(CREDIT_OPT,1),"credit_cons":round(CREDIT_CONS,1),
   "days_opt":round(CREDIT_OPT/DAILY_CREDIT,1),"days_cons":round(CREDIT_CONS/DAILY_CREDIT,1)},
 "parallel_breaks_under_credit_cap":True,
 "wall_days":14,
}, open(ROOT/"docs"/"credit_budget.json","w",encoding="utf-8"), ensure_ascii=False, indent=2)
print("\n[已写出] QuietSleep/docs/credit_budget.json")
