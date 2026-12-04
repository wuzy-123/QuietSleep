#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""并行排期与 token 预算测算 v2：静眠 / QuietSleep
基准：1 天 = 24h 连续 Agent 工作。
核心命题：1 周内完成需要多少并行 Agent、消耗多少 token/任务/天。
"""
import json, math

TASKS = [
    ("A1","需求冻结与范围确认","A",6,(),"doc"),
    ("A2","合规边界与免责文案定稿","A",8,("A1",),"doc"),
    ("A3","开发者账号与工程前置","A",6,("A1",),"ext"),
    ("B1","工程初始化与签名配置","B",6,("A3",),"ext"),
    ("B2","数据模型设计","B",8,("A1",),"code"),
    ("B3","加密本地存储","B",10,("B2",),"code"),
    ("B4","HealthKit 授权与读取封装","B",12,("B1","B3"),"code"),
    ("C1","7 夜基线计算","C",12,("B2",),"code"),
    ("C2","入睡检测与干预窗口","C",10,("C1",),"code"),
    ("C3","质量研判状态机","C",16,("C2",),"code"),
    ("C4","剂量硬上限与渐入渐出","C",8,("C3",),"code"),
    ("C5","算法单测与参数冻结","C",10,("C3","C4"),"test"),
    ("D1","粉噪/掩蔽音素材处理","D",8,("A2",),"asset"),
    ("D2","后台音频播放","D",12,("B1",),"code"),
    ("D3","渐入渐出与音量自适应","D",10,("D2","C4"),"code"),
    ("D4","锁屏/后台/打断恢复验证","D",8,("D3",),"test"),
    ("E1","分层同意页","E",10,("B4",),"code"),
    ("E2","夜间模式启动页","E",6,("E1",),"code"),
    ("E3","播放控制页与状态可视化","E",10,("C3","D3"),"code"),
    ("E4","睡眠趋势页","E",12,("B3",),"code"),
    ("E5","设置页","E",8,("E1",),"code"),
    ("E6","图标与 5 张截图排版","E",12,("D1","E3"),"asset"),
    ("F1","StoreKit 2 六 SKU 与购买页","F",14,("A2","E5"),"code"),
    ("F2","交易验证与恢复购买","F",10,("F1",),"code"),
    ("F3","家庭共享与家庭邀请码","F",12,("F1","F2"),"code"),
    ("F4","加密、混淆与完整性自检","F",10,("B3","F2"),"code"),
    ("F5","沙盒测试与异常路径","F",8,("F3","F4"),"test"),
    ("G1","中英文案定稿与校对","G",8,("A2",),"doc"),
    ("G2","日韩法德西文案校对","G",8,("G1",),"ext"),
    ("G3","7 语种政策页上线","G",12,("G2","A3"),"ext"),
    ("G4","GDPR DPIA 与 PIA 记录","G",8,("G3",),"doc"),
    ("G5","声景素材授权证明","G",4,("D1",),"doc"),
    ("H1","HealthKit 同步与只读验证","H",8,("B4",),"ext"),
    ("H2","零上行抓包","H",6,("D4","F4"),"ext"),
    ("H3","功能/兼容/性能/耗电测试","H",12,("E3","F5"),"ext"),
    ("H4","TestFlight 7 夜真实数据","H",14,("H1","H3"),"ext"),
    ("H5","缺陷修复与回归","H",16,("H4",),"ext"),
    ("I1","ASC 元数据填报","I",8,("G3","H5"),"ext"),
    ("I2","六内购 SKU 提交与截图","I",8,("I1","F5"),"ext"),
    ("I3","审核备注与附件","I",6,("I2",),"doc"),
    ("I4","提审与审核沟通","I",12,("I3",),"ext"),
    ("I5","发布与上线监控","I",4,("I4",),"ext"),
]
BY_ID = {t[0]: t for t in TASKS}
TOTAL_H = sum(t[3] for t in TASKS)

# 任务可执行域：'agent' = Agent 可在当前环境产出全部交付物
#              'mac'   = 代码可写，但验证/签名/提交必须 macOS + 真机 + Apple 账号
EXEC_DOMAIN = {
    "A1":"agent","A2":"agent","A3":"mac","B1":"mac","B2":"agent","B3":"agent","B4":"mac",
    "C1":"agent","C2":"agent","C3":"agent","C4":"agent","C5":"agent",
    "D1":"agent","D2":"mac","D3":"mac","D4":"mac",
    "E1":"agent","E2":"agent","E3":"agent","E4":"agent","E5":"agent","E6":"agent",
    "F1":"agent","F2":"agent","F3":"agent","F4":"agent","F5":"mac",
    "G1":"agent","G2":"agent","G3":"agent","G4":"agent","G5":"agent",
    "H1":"mac","H2":"mac","H3":"mac","H4":"mac","H5":"mac",
    "I1":"mac","I2":"mac","I3":"agent","I4":"mac","I5":"mac",
}
# 外部日历墙：Agent 并行无法压缩的真实时间下限
CALENDAR_WALL = {
    "A3":3,    # Apple 开发者账号审核 + 实名 + 税务表
    "G3":1,    # 域名/托管生效
    "H4":7,    # TestFlight 满 7 夜真实睡眠数据
    "I4":2,    # App Review 首轮（首次提审常 1-3 天）
    "I5":1,    # 发布与灰度
}

TOKEN_PROFILE = {
    "doc":   (1_200_000,  90_000),
    "code":  (2_600_000, 210_000),
    "test":  (2_200_000, 170_000),
    "asset": (1_000_000,  60_000),
    "ext":   (  600_000,  40_000),
}
AGENT_EFF = 0.62          # 单 Agent 单日有效名义工时系数
PER_AGENT_DAY_H = 24 * AGENT_EFF
IN_PRICE, OUT_PRICE = 2.4, 24.0   # ¥/M token, MiniMax M2.5 1M 上下文档

def crit_path():
    memo = {}
    def f(tid):
        if tid in memo: return memo[tid]
        best = (0, [])
        for d in BY_ID[tid][4]:
            hh, p = f(d)
            if hh > best[0]: best = (hh, p)
        memo[tid] = (best[0] + BY_ID[tid][3], best[1] + [tid])
        return memo[tid]
    return f("I5")

CP_LEN, CP_PATH = crit_path()

def levels():
    lv, ch = {}, True
    while ch:
        ch = False
        for t in TASKS:
            if t[0] in lv: continue
            if all(d in lv for d in t[4]):
                lv[t[0]] = 0 if not t[4] else max(lv[d] for d in t[4]) + 1
                ch = True
    return lv
LV = levels()
WAVES = {}
for tid, l in LV.items(): WAVES.setdefault(l, []).append(tid)

# ── 可由 Agent 独立完成的部分 ────────────────────────────────
AGENT_TASKS = [t for t in TASKS if EXEC_DOMAIN[t[0]] == "agent"]
MAC_TASKS   = [t for t in TASKS if EXEC_DOMAIN[t[0]] == "mac"]
AGENT_H = sum(t[3] for t in AGENT_TASKS)
MAC_H   = sum(t[3] for t in MAC_TASKS)

def sum_tokens(tasks):
    i = sum(TOKEN_PROFILE[t[5]][0] for t in tasks)
    o = sum(TOKEN_PROFILE[t[5]][1] for t in tasks)
    return i, o

A_IN, A_OUT = sum_tokens(AGENT_TASKS)
M_IN, M_OUT = sum_tokens(MAC_TASKS)

def cost(i, o): return i/1e6*IN_PRICE + o/1e6*OUT_PRICE

# ── 关键路径（仅计 Agent 可做部分，外部墙单独叠加）────────────
cp_agent = [t for t in CP_PATH if EXEC_DOMAIN[t] == "agent"]
cp_agent_h = sum(BY_ID[t][3] for t in cp_agent)
cp_mac_h   = sum(BY_ID[t][3] for t in CP_PATH if EXEC_DOMAIN[t] == "mac")
wall_days = sum(CALENDAR_WALL.values())

def banner(t): print("\n" + "="*76 + f"\n{t}\n" + "="*76)

banner("一、工期基准换算（1 天 = 24h 连续 Agent 工作）")
print(f"名义总工时             : {TOTAL_H} 人时")
print(f"人制换算（8h/天）      : {TOTAL_H/8:.1f} 天")
print(f"Agent 连续换算（24h/天）: {TOTAL_H/24:.1f} 天")
print(f"单 Agent 有效吞吐      : {PER_AGENT_DAY_H:.1f} 名义工时/天（有效系数 {AGENT_EFF}）")
print(f"→ 单 Agent 串行工期    : {TOTAL_H/PER_AGENT_DAY_H:.1f} 天")
print(f"→ 其中 Agent 可独立产出: {AGENT_H} 人时（{len(AGENT_TASKS)} 项）= {AGENT_H/PER_AGENT_DAY_H:.1f} 天")
print(f"→ 需 macOS/真机/Apple  : {MAC_H} 人时（{len(MAC_TASKS)} 项）")

banner("二、依赖波次（并行可跑的层）")
for l in sorted(WAVES):
    ids = WAVES[l]
    h = sum(BY_ID[i][3] for i in ids)
    ag = sum(BY_ID[i][3] for i in ids if EXEC_DOMAIN[i] == "agent")
    print(f"W{l:<2} {len(ids):2d}项 {h:3d}h  (Agent可做 {ag:2d}h)  {', '.join(ids)}")

banner("三、关键路径分析 —— 为什么『1 周内完成』在数学上不成立")
print(f"关键路径（全链）        : {CP_LEN}h -> {' -> '.join(CP_PATH)}")
print(f"其中 Agent 可做段        : {cp_agent_h}h = {cp_agent_h/PER_AGENT_DAY_H:.1f} 天")
print(f"其中 macOS/真机段        : {cp_mac_h}h = {cp_mac_h/PER_AGENT_DAY_H:.1f} 天")
print(f"外部日历墙（不可压缩）    : {wall_days} 天  = " + ", ".join(f"{k}:{v}天" for k,v in CALENDAR_WALL.items()))
print()
print("结论 1：并行度无法缩短关键路径。关键路径是一条串行依赖链，")
print("        无论开几个 Agent，这条链本身就要 %.1f 天。" % (cp_agent_h/PER_AGENT_DAY_H))
print("结论 2：TestFlight 满 7 夜真实数据是 7 个日历夜的硬墙，")
print("        Apple Review 是外部机构时钟，两者都不是算力问题。")
print("结论 3：所以『1 周内完成』只在『Agent 可交付部分』这一层成立，")
print("        且必须开足并行度把 %d 天的串行量压进 7 天。" % (AGENT_H/PER_AGENT_DAY_H))

banner("四、压缩到 1 周所需并行度（仅 Agent 可交付部分）")
target_days = 7
need = AGENT_H / (PER_AGENT_DAY_H * target_days)
print(f"Agent 可交付总工时       : {AGENT_H}h")
print(f"单 Agent 单日有效工时    : {PER_AGENT_DAY_H:.1f}h")
print(f"7 天内需完成             : {need:.2f} Agent 并行")
print(f"→ 理论最小并行度         : {math.ceil(need)}")
print(f"→ 推荐并行度             : {math.ceil(need)+1}  (+1 吸收返工/集成回归)")
print(f"→ 工程建议并行度         : {math.ceil(need)+2}  (+1 集成验收 +1 机动)")
print()
print("逐波次校验（每层在 7 天窗口内完成所需 Agent 数）:")
for l in sorted(WAVES):
    h = sum(BY_ID[i][3] for i in WAVES[l] if EXEC_DOMAIN[i] == "agent")
    if h == 0: continue
    n = math.ceil(h / PER_AGENT_DAY_H)
    print(f"  W{l:<2} Agent可做 {h:2d}h -> 需 {n} Agent × {h/PER_AGENT_DAY_H:.1f} 天")

banner("五、Token 预算")
print(f"{'任务域':<14}{'项数':>5}{'工时':>8}{'输入token':>16}{'输出token':>14}{'费用':>10}")
for name, ts, i, o in [("Agent 可交付", AGENT_TASKS, A_IN, A_OUT),
                       ("macOS/真机侧", MAC_TASKS, M_IN, M_OUT)]:
    print(f"{name:<14}{len(ts):>5}{sum(t[3] for t in ts):>7}h{i:>16,}{o:>14,}{'¥%.2f'%cost(i,o):>10}")
print(f"{'合计':<14}{len(TASKS):>5}{TOTAL_H:>7}h{A_IN+M_IN:>16,}{A_OUT+M_OUT:>14,}{'¥%.2f'%cost(A_IN+M_IN,A_OUT+M_OUT):>10}")
print()
print("按任务类型:")
bt = {}
for t in TASKS:
    d = bt.setdefault(t[5], [0,0,0,0]); d[0]+=1; d[1]+=t[3]; d[2]+=TOKEN_PROFILE[t[5]][0]; d[3]+=TOKEN_PROFILE[t[5]][1]
for k in sorted(bt):
    c,h,i,o = bt[k]
    print(f"  {k:<6} {c:>2}项 {h:>4}h  输入 {i/1e6:>5.2f}M  输出 {o/1e3:>5.0f}K  ≈ ¥{cost(i,o):>5.2f}")

banner("六、token/任务 与 token/天")
print("单个任务（按类型基准）:")
for k in ["doc","code","test","asset","ext"]:
    i,o = TOKEN_PROFILE[k]
    print(f"  {k:<6} 输入 {i/1e6:.2f}M + 输出 {o/1e3:.0f}K = {i+o:>10,} token ≈ ¥{cost(i,o):>5.2f}")
print()
print("单个任务（按名义工时线性插值，code 为基准）:")
BASE_H = 9.4
for h in [4,6,8,10,12,14,16]:
    i = int(2_600_000*h/BASE_H); o = int(210_000*h/BASE_H)
    print(f"  {h:>2}h 任务: 输入 {i/1e6:.2f}M + 输出 {o/1e3:.0f}K = {i+o:>10,} ≈ ¥{cost(i,o):>5.2f}")
print()
days_serial = AGENT_H / PER_AGENT_DAY_H
day_in  = A_IN / days_serial
day_out = A_OUT / days_serial
print(f"单 Agent 日均（Agent 可交付口径）: 输入 {day_in/1e6:.2f}M + 输出 {day_out/1e3:.0f}K ≈ ¥{cost(day_in,day_out):.2f}/天")
print(f"单 Agent 日均可推进任务数        : {len(AGENT_TASKS)/days_serial:.2f} 项/天")
print()
A_RECO = math.ceil(need)+2
print(f"按推荐并行度 {A_RECO} Agent × 7 天:")
print(f"  团队日均 token : 输入 {day_in*A_RECO/1e6:.2f}M + 输出 {day_out*A_RECO/1e3:.0f}K ≈ ¥{cost(day_in*A_RECO,day_out*A_RECO):.2f}/天")
print(f"  每 Agent 日均   : 输入 {day_in/1e6:.2f}M + 输出 {day_out/1e3:.0f}K ≈ ¥{cost(day_in,day_out):.2f}/天")
print(f"  7 天合计       : 输入 {A_IN/1e6:.1f}M + 输出 {A_OUT/1e3:.0f}K ≈ ¥{cost(A_IN,A_OUT):.2f}")

banner("七、端到端真实日历（不可压缩部分叠加）")
print(f"Agent 可交付阶段          : {days_serial:.1f} 天（并行 {A_RECO} 后可压至 {max(1,math.ceil(days_serial/A_RECO))} 天，但受依赖链限制实际 {max(1,math.ceil(cp_agent_h/PER_AGENT_DAY_H))} 天）")
print(f"macOS 编译/真机/签名      : {MAC_H/PER_AGENT_DAY_H:.1f} 天")
print(f"外部日历墙（TestFlight+审核）: {wall_days} 天")
print(f"→ 真实最短上线日历         : ≈ {max(1,math.ceil(cp_agent_h/PER_AGENT_DAY_H)) + math.ceil(MAC_H/PER_AGENT_DAY_H) + wall_days} 天")
print(f"→ Agent 侧可交付           : {math.ceil(cp_agent_h/PER_AGENT_DAY_H)} 天（并行度已不再是瓶颈）")

json.dump({
  "total_hours":TOTAL_H, "agent_hours":AGENT_H, "mac_hours":MAC_H,
  "total_in":A_IN+M_IN, "total_out":A_OUT+M_OUT,
  "cost_all":round(cost(A_IN+M_IN,A_OUT+M_OUT),2),
  "cost_agent":round(cost(A_IN,A_OUT),2),
  "min_parallel_7d":math.ceil(need), "recommended_parallel":A_RECO,
  "cp_len":CP_LEN, "cp_path":CP_PATH,
  "cp_agent_h":cp_agent_h, "cp_agent_days":round(cp_agent_h/PER_AGENT_DAY_H,1),
  "wall_days":wall_days,
  "day_in_per_agent":round(day_in), "day_out_per_agent":round(day_out),
  "day_cost_per_agent":round(cost(day_in,day_out),2),
  "team_day_cost":round(cost(day_in*A_RECO,day_out*A_RECO),2),
  "waves":{str(k):WAVES[k] for k in sorted(WAVES)},
  "exec_domain":EXEC_DOMAIN, "calendar_wall":CALENDAR_WALL,
}, open("H:/Workbuddy/2026-12-01-10-13-35/QuietSleep/docs/schedule_calc.json","w",encoding="utf-8"), ensure_ascii=False, indent=2)
print("\n[已写出] QuietSleep/docs/schedule_calc.json")
