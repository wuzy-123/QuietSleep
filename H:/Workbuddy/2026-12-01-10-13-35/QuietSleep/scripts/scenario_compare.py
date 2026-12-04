#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""三方案资源消耗对比：原方案(全球7语种) / 方案A(仅大陆·聚焦) / 方案B(仅大陆·最小可行)

统一口径：
  - 1 天 = 24h 连续 Agent 工作
  - token 按「任务类型每工时密度」线性插值（保证压缩后 token 真实下降）
  - 计价 MiniMax M2.5 1M 上下文档：输入 ¥2.4/M、输出 ¥24/M
"""
import json, math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# ── token 密度：每名义工时的 token（由原方案固定档标定，线性插值用）────────
DENSITY = {
    "code":  (2_600_000/9.4, 210_000/9.4),   # 代码：密度最高
    "test":  (2_200_000/8.7, 170_000/8.7),
    "doc":   (1_200_000/6.7,  90_000/6.7),
    "asset": (1_000_000/10.0, 60_000/10.0),
    "ext":   (  600_000/9.2,  40_000/9.2),   # 外部驱动：密度最低
}
IN_PRICE, OUT_PRICE = 2.4, 24.0
AGENT_EFF = 0.62
PER_AGENT_DAY_H = 24 * AGENT_EFF
CALENDAR_WALL = {"A3":3, "G3":1, "H4":7, "I4":2, "I5":1}

def T(tid, name, phase, h, deps, kind, domain):
    return dict(id=tid, name=name, phase=phase, h=h, deps=deps, kind=kind, domain=domain)

AI, MAC = "agent", "mac"

# ════════════════════════════════════════════════════════════════
# 方案 0：原方案 —— 全球上架 + 7 语种本地化 + 6 SKU + 家庭版
# ════════════════════════════════════════════════════════════════
P0 = [
 T("A1","需求冻结与范围确认","A",6,(),"doc",AI),
 T("A2","合规边界与免责文案定稿","A",8,("A1",),"doc",AI),
 T("A3","开发者账号与工程前置","A",6,("A1",),"ext",MAC),
 T("B1","工程初始化与签名配置","B",6,("A3",),"ext",MAC),
 T("B2","数据模型设计","B",8,("A1",),"code",AI),
 T("B3","加密本地存储","B",10,("B2",),"code",AI),
 T("B4","HealthKit 授权与读取封装","B",12,("B1","B3"),"code",MAC),
 T("C1","7 夜基线计算","C",12,("B2",),"code",AI),
 T("C2","入睡检测与干预窗口","C",10,("C1",),"code",AI),
 T("C3","质量研判状态机","C",16,("C2",),"code",AI),
 T("C4","剂量硬上限与渐入渐出","C",8,("C3",),"code",AI),
 T("C5","算法单测与参数冻结","C",10,("C3","C4"),"test",AI),
 T("D1","粉噪/掩蔽音素材处理","D",8,("A2",),"asset",AI),
 T("D2","后台音频播放","D",12,("B1",),"code",MAC),
 T("D3","渐入渐出与音量自适应","D",10,("D2","C4"),"code",MAC),
 T("D4","锁屏/后台/打断恢复验证","D",8,("D3",),"test",MAC),
 T("E1","分层同意页","E",10,("B4",),"code",AI),
 T("E2","夜间模式启动页","E",6,("E1",),"code",AI),
 T("E3","播放控制页与状态可视化","E",10,("C3","D3"),"code",AI),
 T("E4","睡眠趋势页","E",12,("B3",),"code",AI),
 T("E5","设置页","E",8,("E1",),"code",AI),
 T("E6","图标与 5 张截图排版","E",12,("D1","E3"),"asset",AI),
 T("F1","StoreKit 2 六 SKU 与购买页","F",14,("A2","E5"),"code",AI),
 T("F2","交易验证与恢复购买","F",10,("F1",),"code",AI),
 T("F3","家庭共享与家庭邀请码","F",12,("F1","F2"),"code",AI),
 T("F4","加密、混淆与完整性自检","F",10,("B3","F2"),"code",AI),
 T("F5","沙盒测试与异常路径","F",8,("F3","F4"),"test",MAC),
 T("G1","中英文案定稿与校对","G",8,("A2",),"doc",AI),
 T("G2","日韩法德西文案校对","G",8,("G1",),"doc",AI),
 T("G3","7 语种政策页上线","G",12,("G2","A3"),"ext",AI),
 T("G4","GDPR DPIA 与 PIA 记录","G",8,("G3",),"doc",AI),
 T("G5","声景素材授权证明","G",4,("D1",),"doc",AI),
 T("H1","HealthKit 同步与只读验证","H",8,("B4",),"ext",MAC),
 T("H2","零上行抓包","H",6,("D4","F4"),"ext",MAC),
 T("H3","功能/兼容/性能/耗电测试","H",12,("E3","F5"),"ext",MAC),
 T("H4","TestFlight 7 夜真实数据","H",14,("H1","H3"),"ext",MAC),
 T("H5","缺陷修复与回归","H",16,("H4",),"ext",MAC),
 T("I1","ASC 元数据填报","I",8,("G3","H5"),"ext",MAC),
 T("I2","六内购 SKU 提交与截图","I",8,("I1","F5"),"ext",MAC),
 T("I3","审核备注与附件","I",6,("I2",),"doc",AI),
 T("I4","提审与审核沟通","I",12,("I3",),"ext",MAC),
 T("I5","发布与上线监控","I",4,("I4",),"ext",MAC),
]

# ════════════════════════════════════════════════════════════════
# 方案 A：仅中国大陆 —— 保留全部产品功能
#   压缩点：7 语种→1 语种；政策页 14→2；DPIA 拆出 GDPR；6 SKU→4 SKU；
#           家庭订阅(邀请码弱校验)取消，保留原生家庭共享买断；音频 4→2；
#           ASC 只填 zh-Hans；截图只做中文
# ════════════════════════════════════════════════════════════════
PA = [
 T("A1","需求冻结与范围确认","A",4,(),"doc",AI),
 T("A2","合规边界与免责文案定稿","A",6,("A1",),"doc",AI),
 T("A3","开发者账号与工程前置","A",6,("A1",),"ext",MAC),
 T("B1","工程初始化与签名配置","B",6,("A3",),"ext",MAC),
 T("B2","数据模型设计","B",6,("A1",),"code",AI),
 T("B3","加密本地存储","B",8,("B2",),"code",AI),
 T("B4","HealthKit 授权与读取封装","B",12,("B1","B3"),"code",MAC),
 T("C1","7 夜基线计算","C",12,("B2",),"code",AI),
 T("C2","入睡检测与干预窗口","C",10,("C1",),"code",AI),
 T("C3","质量研判状态机","C",16,("C2",),"code",AI),
 T("C4","剂量硬上限与渐入渐出","C",8,("C3",),"code",AI),
 T("C5","算法单测与参数冻结","C",10,("C3","C4"),"test",AI),
 T("D1","粉噪/掩蔽音素材处理（2种）","D",5,("A2",),"asset",AI),
 T("D2","后台音频播放","D",12,("B1",),"code",MAC),
 T("D3","渐入渐出与音量自适应","D",8,("D2","C4"),"code",MAC),
 T("D4","锁屏/后台/打断恢复验证","D",6,("D3",),"test",MAC),
 T("E1","分层同意页","E",10,("B4",),"code",AI),
 T("E2","夜间模式启动页","E",5,("E1",),"code",AI),
 T("E3","播放控制页与状态可视化","E",9,("C3","D3"),"code",AI),
 T("E4","睡眠趋势页（简化曲线）","E",7,("B3",),"code",AI),
 T("E5","设置页","E",7,("E1",),"code",AI),
 T("E6","图标与 5 张中文截图排版","E",6,("D1","E3"),"asset",AI),
 T("F1","StoreKit 2 四 SKU 与购买页","F",11,("A2","E5"),"code",AI),
 T("F2","交易验证与恢复购买","F",9,("F1",),"code",AI),
 T("F3","家庭共享（仅原生买断）","F",6,("F1","F2"),"code",AI),
 T("F4","加密与完整性自检","F",6,("B3","F2"),"code",AI),
 T("F5","沙盒测试与异常路径","F",7,("F3","F4"),"test",MAC),
 T("G1","中文文案定稿与校对","G",5,("A2",),"doc",AI),
 T("G3","中文政策页上线（隐私+支持）","G",4,("A3",),"ext",AI),
 T("G4","中国 PIPL PIA 记录","G",5,("G3",),"doc",AI),
 T("G5","声景素材授权证明","G",2,("D1",),"doc",AI),
 T("H1","HealthKit 同步与只读验证","H",8,("B4",),"ext",MAC),
 T("H2","零上行抓包","H",6,("D4","F4"),"ext",MAC),
 T("H3","功能/兼容/性能测试","H",9,("E3","F5"),"ext",MAC),
 T("H4","TestFlight 7 夜真实数据","H",12,("H1","H3"),"ext",MAC),
 T("H5","缺陷修复与回归","H",14,("H4",),"ext",MAC),
 T("I1","ASC 元数据填报（仅简中）","I",5,("G3","H5"),"ext",MAC),
 T("I2","四内购 SKU 提交与截图","I",6,("I1","F5"),"ext",MAC),
 T("I3","中文审核备注与附件","I",4,("I2",),"doc",AI),
 T("I4","提审与审核沟通","I",10,("I3",),"ext",MAC),
 T("I5","发布与上线监控","I",4,("I4",),"ext",MAC),
]

# ════════════════════════════════════════════════════════════════
# 方案 B：仅中国大陆 + 最小可行（再砍家庭版、趋势页极简、防御精简）
# ════════════════════════════════════════════════════════════════
PB = [
 T("A1","需求冻结与范围确认","A",4,(),"doc",AI),
 T("A2","合规边界与免责文案定稿","A",6,("A1",),"doc",AI),
 T("A3","开发者账号与工程前置","A",6,("A1",),"ext",MAC),
 T("B1","工程初始化与签名配置","B",6,("A3",),"ext",MAC),
 T("B2","数据模型设计","B",5,("A1",),"code",AI),
 T("B3","加密本地存储","B",7,("B2",),"code",AI),
 T("B4","HealthKit 授权与读取封装","B",12,("B1","B3"),"code",MAC),
 T("C1","7 夜基线计算","C",12,("B2",),"code",AI),
 T("C2","入睡检测与干预窗口","C",10,("C1",),"code",AI),
 T("C3","质量研判状态机","C",16,("C2",),"code",AI),
 T("C4","剂量硬上限与渐入渐出","C",8,("C3",),"code",AI),
 T("C5","算法单测与参数冻结","C",10,("C3","C4"),"test",AI),
 T("D1","粉噪素材处理","D",5,("A2",),"asset",AI),
 T("D2","后台音频播放","D",12,("B1",),"code",MAC),
 T("D3","渐入渐出与音量自适应","D",8,("D2","C4"),"code",MAC),
 T("D4","锁屏/后台/打断恢复验证","D",6,("D3",),"test",MAC),
 T("E1","分层同意页","E",10,("B4",),"code",AI),
 T("E2","夜间模式启动页","E",5,("E1",),"code",AI),
 T("E3","播放控制页与状态可视化","E",8,("C3","D3"),"code",AI),
 T("E4","睡眠记录页（无图表，纯列表）","E",4,("B3",),"code",AI),
 T("E5","设置页（精简）","E",5,("E1",),"code",AI),
 T("E6","图标与 5 张中文截图排版","E",6,("D1","E3"),"asset",AI),
 T("F1","StoreKit 2 三 SKU 与购买页","F",8,("A2","E5"),"code",AI),
 T("F2","交易验证与恢复购买","F",9,("F1",),"code",AI),
 T("F4","Keychain 加密（无完整性自检）","F",4,("B3","F2"),"code",AI),
 T("F5","沙盒测试与异常路径","F",7,("F2","F4"),"test",MAC),
 T("G1","中文文案定稿与校对","G",5,("A2",),"doc",AI),
 T("G3","中文政策页上线（隐私+支持）","G",4,("A3",),"ext",AI),
 T("G4","中国 PIPL PIA 记录","G",5,("G3",),"doc",AI),
 T("G5","声景素材授权证明","G",2,("D1",),"doc",AI),
 T("H1","HealthKit 同步与只读验证","H",8,("B4",),"ext",MAC),
 T("H2","零上行抓包","H",6,("D4","F4"),"ext",MAC),
 T("H3","功能/兼容/性能测试","H",7,("E3","F5"),"ext",MAC),
 T("H4","TestFlight 7 夜真实数据","H",12,("H1","H3"),"ext",MAC),
 T("H5","缺陷修复与回归","H",12,("H4",),"ext",MAC),
 T("I1","ASC 元数据填报（仅简中）","I",5,("G3","H5"),"ext",MAC),
 T("I2","三内购 SKU 提交与截图","I",6,("I1","F5"),"ext",MAC),
 T("I3","中文审核备注与附件","I",4,("I2",),"doc",AI),
 T("I4","提审与审核沟通","I",10,("I3",),"ext",MAC),
 T("I5","发布与上线监控","I",4,("I4",),"ext",MAC),
]

def analyse(name, tasks, note=""):
    by = {t["id"]: t for t in tasks}
    total_h = sum(t["h"] for t in tasks)
    ai_tasks = [t for t in tasks if t["domain"] == AI]
    mac_tasks = [t for t in tasks if t["domain"] == MAC]
    ai_h = sum(t["h"] for t in ai_tasks)
    mac_h = sum(t["h"] for t in mac_tasks)

    def tok(ts):
        i = sum(DENSITY[t["kind"]][0]*t["h"] for t in ts)
        o = sum(DENSITY[t["kind"]][1]*t["h"] for t in ts)
        return i, o
    ai_in, ai_out = tok(ai_tasks)
    mac_in, mac_out = tok(mac_tasks)
    tot_in, tot_out = ai_in+mac_in, ai_out+mac_out

    # 关键路径
    memo = {}
    def cp(tid):
        if tid in memo: return memo[tid]
        best = (0, [])
        for d in by[tid]["deps"]:
            hh, p = cp(d)
            if hh > best[0]: best = (hh, p)
        memo[tid] = (best[0]+by[tid]["h"], best[1]+[tid])
        return memo[tid]
    cp_len, cp_path = cp("I5")
    cp_ai_h = sum(by[t]["h"] for t in cp_path if by[t]["domain"] == AI)
    cp_mac_h = sum(by[t]["h"] for t in cp_path if by[t]["domain"] == MAC)

    ai_serial = ai_h / PER_AGENT_DAY_H
    need = ai_h / (PER_AGENT_DAY_H * 7)
    wall = sum(CALENDAR_WALL.values())

    day_in = ai_in / ai_serial if ai_serial else 0
    day_out = ai_out / ai_serial if ai_serial else 0
    day_cost = day_in/1e6*IN_PRICE + day_out/1e6*OUT_PRICE

    return dict(
        name=name, note=note, n_tasks=len(tasks), total_h=total_h,
        ai_n=len(ai_tasks), ai_h=ai_h, mac_n=len(mac_tasks), mac_h=mac_h,
        ai_in=ai_in, ai_out=ai_out, mac_in=mac_in, mac_out=mac_out,
        tot_in=tot_in, tot_out=tot_out,
        cost_ai=ai_in/1e6*IN_PRICE + ai_out/1e6*OUT_PRICE,
        cost_mac=mac_in/1e6*IN_PRICE + mac_out/1e6*OUT_PRICE,
        cost_all=tot_in/1e6*IN_PRICE + tot_out/1e6*OUT_PRICE,
        ai_serial=ai_serial, need7=need,
        min_par=math.ceil(need), rec_par=math.ceil(need)+1, eng_par=math.ceil(need)+2,
        cp_len=cp_len, cp_path=cp_path, cp_ai_h=cp_ai_h, cp_mac_h=cp_mac_h,
        cp_ai_days=cp_ai_h/PER_AGENT_DAY_H, cp_mac_days=cp_mac_h/PER_AGENT_DAY_H,
        wall=wall, real_days=math.ceil(cp_ai_h/PER_AGENT_DAY_H)+math.ceil(mac_h/PER_AGENT_DAY_H)+wall,
        day_in=day_in, day_out=day_out, day_cost=day_cost,
        tasks_per_day=len(ai_tasks)/ai_serial if ai_serial else 0,
    )

R0 = analyse("方案0 原方案（全球7语种）", P0, "全球上架 / 7语种 / 6 SKU")
RA = analyse("方案A 仅大陆·保留全功能", PA, "1语种 / 4 SKU / 保留家庭买断")
RB = analyse("方案B 仅大陆·最小可行", PB, "1语种 / 3 SKU / 无家庭版")

def b(t): print("\n" + "="*78 + f"\n{t}\n" + "="*78)

b("一、三方案总览（统一口径：token 按工时线性插值）")
hdr = f"{'指标':<26}{'方案0 原方案':>20}{'方案A 仅大陆':>18}{'方案B 最小可行':>18}"
print(hdr); print("-"*82)
rows = [
 ("任务项数",              lambda r: f"{r['n_tasks']} 项"),
 ("名义总工时",            lambda r: f"{r['total_h']} 人时"),
 ("AI 可交付工时",          lambda r: f"{r['ai_h']}h ({r['ai_n']}项)"),
 ("macOS/真机侧工时",       lambda r: f"{r['mac_h']}h ({r['mac_n']}项)"),
 ("AI 侧串行工期(24h口径)", lambda r: f"{r['ai_serial']:.1f} 天"),
 ("7天所需并行度(理论)",     lambda r: f"{r['min_par']} 个"),
 ("推荐并行度",             lambda r: f"{r['rec_par']} 个"),
 ("工程建议并行度",          lambda r: f"{r['eng_par']} 个"),
 ("总输入 token",           lambda r: f"{r['tot_in']/1e6:.1f}M"),
 ("总输出 token",           lambda r: f"{r['tot_out']/1e6:.2f}M"),
 ("总费用",                lambda r: f"¥{r['cost_all']:.2f}"),
 ("AI 侧费用",              lambda r: f"¥{r['cost_ai']:.2f}"),
 ("单Agent日均token",       lambda r: f"{r['day_in']/1e6:.2f}M + {r['day_out']/1e3:.0f}K"),
 ("单Agent日均费用",         lambda r: f"¥{r['day_cost']:.2f}"),
 ("真实上线日历(天)",        lambda r: f"≈ {r['real_days']} 天"),
]
for name, fn in rows:
    print(f"{name:<26}{fn(R0):>20}{fn(RA):>18}{fn(RB):>18}")

b("二、压缩幅度（方案A / 方案B 相对原方案）")
print(f"{'指标':<24}{'原方案':>16}{'方案A':>14}{'降幅':>10}{'方案B':>14}{'降幅':>10}")
print("-"*88)
for name, key, fmt in [
    ("名义总工时","total_h","{:.0f}h"),
    ("AI 可交付工时","ai_h","{:.0f}h"),
    ("总输入 token","tot_in","{:.1f}M"),
    ("总输出 token","tot_out","{:.2f}M"),
    ("总费用","cost_all","¥{:.2f}"),
    ("AI 侧费用","cost_ai","¥{:.2f}"),
]:
    v0 = R0[key]; va = RA[key]; vb = RB[key]
    f = fmt.format
    print(f"{name:<24}{f(v0):>16}{f(va):>14}{(1-va/v0)*100:>9.1f}%{f(vb):>14}{(1-vb/v0)*100:>9.1f}%")

b("三、并行度需求变化")
for r in (R0, RA, RB):
    print(f"\n{r['name']}")
    print(f"  AI 可交付 {r['ai_h']}h ÷ (14.9h/天 × 7天) = {r['need7']:.2f}")
    print(f"  → 理论最小 {r['min_par']} 个 | 推荐 {r['rec_par']} 个 | 工程建议 {r['eng_par']} 个")
    print(f"  关键路径 AI 段 {r['cp_ai_h']}h = {r['cp_ai_days']:.1f} 天（并行度压不到这个数以下）")
    print(f"  单Agent日均 {r['day_in']/1e6:.2f}M 输入 + {r['day_out']/1e3:.0f}K 输出 ≈ ¥{r['day_cost']:.2f}")

b("四、不可压缩日历墙（三方案相同）")
for k, v in CALENDAR_WALL.items():
    print(f"  {k:<4} {v} 天")
print(f"  合计 {sum(CALENDAR_WALL.values())} 天 —— 与并行度、与方案压缩均无关")

b("五、方案A 具体压缩点（逐项对照）")
pm = {t["id"]: t for t in P0}
am = {t["id"]: t for t in PA}
print(f"{'任务':<34}{'原':>8}{'A':>8}{'变化':>10}  压缩理由")
notes = {
 "A1":"范围缩小，单区单语种","A2":"只做简中合规文案","B2":"单机型单语种，模型简化",
 "B3":"无需多档位/导出精简","D1":"音源 4→2 种","E2":"单页面简化","E3":"状态映射精简",
 "E4":"曲线简化，保留核心指标","E5":"去掉多语种/冗余项","E6":"仅简中截图",
 "F1":"6 SKU→4 SKU，取消家庭订阅","F2":"字段校验精简","F3":"只保留原生家庭共享买断",
 "F4":"去掉适度混淆（保留加密+自检）","G1":"只做中文文案","G3":"14 页→2 页",
 "G4":"GDPR DPIA 拆出，留待出海版","G5":"素材自证，简化","H3":"单机型聚焦","H4":"流程优化",
 "H5":"缺陷面变小","I1":"仅填 zh-Hans","I2":"4 个 SKU","I3":"仅中文","I4":"问询面变小",
}
for tid in am:
    if tid not in pm:
        print(f"{am[tid]['name'][:32]:<34}{'-':>8}{am[tid]['h']:>6}h{'新增':>10}  {notes.get(tid,'')}")
    elif pm[tid]["h"] != am[tid]["h"]:
        print(f"{am[tid]['name'][:32]:<34}{pm[tid]['h']:>6}h{am[tid]['h']:>6}h{am[tid]['h']-pm[tid]['h']:>+9}h  {notes.get(tid,'')}")
for tid in pm:
    if tid not in am:
        print(f"{pm[tid]['name'][:32]:<34}{pm[tid]['h']:>6}h{'取消':>8}  {notes.get(tid,'本方案不涉及')}")

b("六、方案B 相对方案A 的进一步压缩（代价明确）")
bm = {t["id"]: t for t in PB}
for tid in bm:
    if tid not in am:
        print(f"  取消 {am[tid]['name']}（{am[tid]['h']}h）")
    elif am[tid]["h"] != bm[tid]["h"]:
        print(f"  缩减 {bm[tid]['name']}：{am[tid]['h']}h → {bm[tid]['h']}h")
print("\n  代价：① 家庭版收入归零（¥108/¥30/¥238 三个 SKU 全撤）")
print("        ② 趋势页退化为纯列表，丢失心率曲线可视化")
print("        ③ 去掉完整性自检，防破解强度下降")
print("        ④ 保留 7 夜基线与质量状态机 —— 算法核心不砍")

b("七、出海增量的后续成本（先大陆，再出海不是永久放弃）")
print("  加 1 个外语语种的边际成本（主代码共享，纯增量）：")
print("    文案与政策页翻译 6h + 母语校对 4h + 截图本地化 3h = 13h/语种")
print("    5 语种全量 = 65h ≈ 4.4 AI 天 ≈ ¥55（按方案A 的 AI 侧密度）")
print("  → 出海是「按需加钱」而非「一次做全」，先大陆是合理的排序")

json.dump({
  "P0":R0,"PA":RA,"PB":RB,
  "density":DENSITY,
  "saved_A":{"h":R0['total_h']-RA['total_h'],"tok_in":R0['tot_in']-RA['tot_in'],
             "tok_out":R0['tot_out']-RA['tot_out'],"cost":R0['cost_all']-RA['cost_all']},
  "saved_B":{"h":R0['total_h']-RB['total_h'],"tok_in":R0['tot_in']-RB['tot_in'],
             "tok_out":R0['tot_out']-RB['tot_out'],"cost":R0['cost_all']-RB['cost_all']},
}, open(ROOT/"docs"/"scenario_compare.json","w",encoding="utf-8"), ensure_ascii=False, indent=2)
print("\n[已写出] QuietSleep/docs/scenario_compare.json")
