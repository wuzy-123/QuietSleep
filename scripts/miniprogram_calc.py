#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""静眠 · 微信小程序版资源测算（方案M）

口径与 scenario_compare.py 完全一致：
  - 1 天 = 24h 连续 Agent 工作，单 Agent 有效系数 0.62
  - token 按任务类型每工时密度线性插值
  - 计价 MiniMax M2.5 1M 上下文档：输入 ¥2.4/M、输出 ¥24/M
  - 方案A（仅大陆·聚焦）为对比基线

硬前提：微信小程序无 HealthKit API，自动睡眠数据采集不可用，
核心数据管线降级为「手动睡眠录入」。
"""
import json, math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

DENSITY = {
    "code":  (2_600_000/9.4, 210_000/9.4),
    "test":  (2_200_000/8.7, 170_000/8.7),
    "doc":   (1_200_000/6.7,  90_000/6.7),
    "asset": (1_000_000/10.0, 60_000/10.0),
    "ext":   (  600_000/9.2,  40_000/9.2),
}
IN_PRICE, OUT_PRICE = 2.4, 24.0
AGENT_EFF = 0.62
PER_AGENT_DAY_H = 24 * AGENT_EFF

def T(tid, name, phase, h, deps, kind, domain, note=""):
    return dict(id=tid, name=name, phase=phase, h=h, deps=deps, kind=kind,
                domain=domain, note=note)

AI, MAC = "agent", "mac"

# ════════════════════════════════════════════════════════════════
# 方案 M：微信小程序版（大陆单区 · 手动睡眠录入 · 虚拟支付）
# ════════════════════════════════════════════════════════════════
PM = [
 # ── A 需求/合规 ──
 T("A1","需求冻结与范围确认（定位改为轻量助眠工具）","A",4,(),"doc",AI),
 T("A2","合规边界与免责文案定稿（禁功效宣称）","A",5,("A1",),"doc",AI),
 T("A3","小程序注册·企业认证·备案启动","A",4,("A1",),"ext",MAC,"日历墙：注册1-2天，备案1-3周"),
 # ── B 数据层（HealthKit → 手动录入 + 云数据库）──
 T("B1","小程序工程初始化与云环境开通","B",4,("A3",),"ext",MAC),
 T("B2","数据模型设计与云表结构","B",8,("A1",),"code",AI,"较方案A +2h：SwiftData→云表"),
 T("B3","本地缓存与云端加密存储","B",10,("B2",),"code",AI,"较方案A +2h：密钥与加密迁移到服务端"),
 T("B4","手动睡眠录入与校验","B",6,("B1","B3"),"code",AI,"替代 HealthKit 封装（12h→6h），硬阻断的替代方案"),
 # ── C 算法层（平台无关，工时不变）──
 T("C1","7 夜基线计算","C",12,("B2",),"code",AI),
 T("C2","入睡检测与干预窗口","C",10,("C1",),"code",AI),
 T("C3","质量研判状态机","C",16,("C2",),"code",AI),
 T("C4","剂量硬上限与渐入渐出","C",8,("C3",),"code",AI),
 T("C5","算法单测与参数冻结","C",10,("C3","C4"),"test",AI),
 # ── D 音频层（AVAudioSession → BackgroundAudioManager）──
 T("D1","粉噪/掩蔽音素材处理（2种）","D",5,("A2",),"asset",AI),
 T("D2","后台音频播放（BackgroundAudioManager）","D",8,("B1",),"code",MAC,"较方案A −4h：小程序后台音频能力更受限但实现更简单"),
 T("D3","渐入渐出与音量自适应","D",8,("D2","C4"),"code",MAC),
 T("D4","后台音频中断与恢复验证","D",5,("D3",),"test",MAC,"较方案A −1h：无锁屏控件，改为中断恢复"),
 # ── E UI 层（SwiftUI → WXML/WXSS，重写但单页更快）──
 T("E1","隐私协议与授权页","E",7,("B4",),"code",AI,"较方案A −3h"),
 T("E2","夜间模式启动页","E",4,("E1",),"code",AI),
 T("E3","播放控制页与状态可视化","E",7,("C3","D3"),"code",AI),
 T("E4","睡眠趋势页（手动数据）","E",6,("B3",),"code",AI),
 T("E5","设置页","E",6,("E1",),"code",AI),
 T("E6","小程序头像与卡片图","E",5,("D1","E3"),"asset",AI,"较方案A −1h：无需 5 张商店截图"),
 # ── F 支付（StoreKit → 微信虚拟支付）──
 T("F1","虚拟支付道具与购买页（3 SKU）","F",8,("A2","E5"),"code",AI,"较方案A −3h：买断¥45/月¥12/年¥98"),
 T("F2","服务端订单验证与发货回调","F",7,("F1",),"code",AI,"较方案A −2h：幂等与查单兜底"),
 T("F4","代码混淆与接口签名","F",5,("B3","F2"),"code",AI,"较方案A −1h：无完整性自检，改为接口签名"),
 T("F5","虚拟支付沙盒与异常路径","F",6,("F2","F4"),"test",MAC,"较方案A −1h"),
 # ── G 文案/合规 ──
 T("G1","中文文案定稿与校对","G",4,("A2",),"doc",AI),
 T("G3","小程序隐私保护指引与类目资质","G",4,("A3",),"ext",AI,"替代 ASC 政策页；健康类目审核严，禁功效文案"),
 T("G4","个人信息保护合规记录","G",4,("G3",),"doc",AI,"替代 PIPL PIA"),
 T("G5","声景素材授权证明","G",2,("D1",),"doc",AI),
 # ── H 验证（TestFlight → 体验版真机）──
 T("H2","包体积与网络请求审计","H",4,("D4","F4"),"ext",MAC,"较方案A −2h：无抓包，改为包审计"),
 T("H3","微信真机兼容测试（安卓+iOS）","H",7,("E3","F5"),"ext",MAC,"较方案A −2h：微信双端真机"),
 T("H5","缺陷修复与回归","H",10,("H3",),"ext",MAC,"较方案A −4h：无 7 夜真实数据前置，回归面更小"),
 # ── I 上线（ASC → 小程序提审+备案）──
 T("I1","服务类目选择与备案填报","I",5,("G3","H5"),"ext",MAC,"备案为新的日历墙：1-3 周"),
 T("I2","虚拟支付道具配置与商户号","I",5,("I1","F5"),"ext",MAC,"较方案A −1h"),
 T("I3","审核备注与材料附件","I",3,("I2",),"doc",AI),
 T("I4","小程序提审与驳回应对","I",6,("I3",),"ext",MAC,"较方案A −4h：审核 1-3 天，可热修"),
 T("I5","发布与上线监控","I",3,("I4",),"ext",MAC),
 # ── N 小程序新增（原生版没有的工作）──
 T("N1","微信登录与用户身份","N",6,("B1",),"code",AI,"新增：openapi 登录态"),
 T("N2","云数据库与后端接口","N",8,("B2",),"code",AI,"新增：数据 CRUD、基线服务端计算"),
 T("N3","订阅消息与睡眠提醒","N",4,("N2",),"code",AI,"新增：一次性订阅消息"),
 T("N4","分享卡片与场景值配置","N",3,("N2",),"code",AI,"新增：分享到聊天"),
 T("N5","小程序备案材料准备","N",4,("A3",),"doc",AI,"新增：主体与负责人核验材料"),
]

# ── 方案A 基线（自 scenario_compare.py 摘录，同口径）──
PA = [
 T("A1","需求冻结与范围确认","A",4,(),"doc",AI), T("A2","合规边界与免责文案定稿","A",6,("A1",),"doc",AI),
 T("A3","开发者账号与工程前置","A",6,("A1",),"ext",MAC), T("B1","工程初始化与签名配置","B",6,("A3",),"ext",MAC),
 T("B2","数据模型设计","B",6,("A1",),"code",AI), T("B3","加密本地存储","B",8,("B2",),"code",AI),
 T("B4","HealthKit 授权与读取封装","B",12,("B1","B3"),"code",MAC),
 T("C1","7 夜基线计算","C",12,("B2",),"code",AI), T("C2","入睡检测与干预窗口","C",10,("C1",),"code",AI),
 T("C3","质量研判状态机","C",16,("C2",),"code",AI), T("C4","剂量硬上限与渐入渐出","C",8,("C3",),"code",AI),
 T("C5","算法单测与参数冻结","C",10,("C3","C4"),"test",AI),
 T("D1","粉噪/掩蔽音素材处理（2种）","D",5,("A2",),"asset",AI), T("D2","后台音频播放","D",12,("B1",),"code",MAC),
 T("D3","渐入渐出与音量自适应","D",8,("D2","C4"),"code",MAC), T("D4","锁屏/后台/打断恢复验证","D",6,("D3",),"test",MAC),
 T("E1","分层同意页","E",10,("B4",),"code",AI), T("E2","夜间模式启动页","E",5,("E1",),"code",AI),
 T("E3","播放控制页与状态可视化","E",9,("C3","D3"),"code",AI), T("E4","睡眠趋势页（简化曲线）","E",7,("B3",),"code",AI),
 T("E5","设置页","E",7,("E1",),"code",AI), T("E6","图标与 5 张中文截图排版","E",6,("D1","E3"),"asset",AI),
 T("F1","StoreKit 2 四 SKU 与购买页","F",11,("A2","E5"),"code",AI), T("F2","交易验证与恢复购买","F",9,("F1",),"code",AI),
 T("F3","家庭共享（仅原生买断）","F",6,("F1","F2"),"code",AI), T("F4","加密与完整性自检","F",6,("B3","F2"),"code",AI),
 T("F5","沙盒测试与异常路径","F",7,("F3","F4"),"test",MAC),
 T("G1","中文文案定稿与校对","G",5,("A2",),"doc",AI), T("G3","中文政策页上线（隐私+支持）","G",4,("A3",),"ext",AI),
 T("G4","中国 PIPL PIA 记录","G",5,("G3",),"doc",AI), T("G5","声景素材授权证明","G",2,("D1",),"doc",AI),
 T("H1","HealthKit 同步与只读验证","H",8,("B4",),"ext",MAC), T("H2","零上行抓包","H",6,("D4","F4"),"ext",MAC),
 T("H3","功能/兼容/性能测试","H",9,("E3","F5"),"ext",MAC), T("H4","TestFlight 7 夜真实数据","H",12,("H1","H3"),"ext",MAC),
 T("H5","缺陷修复与回归","H",14,("H4",),"ext",MAC),
 T("I1","ASC 元数据填报（仅简中）","I",5,("G3","H5"),"ext",MAC), T("I2","四内购 SKU 提交与截图","I",6,("I1","F5"),"ext",MAC),
 T("I3","中文审核备注与附件","I",4,("I2",),"doc",AI), T("I4","提审与审核沟通","I",10,("I3",),"ext",MAC),
 T("I5","发布与上线监控","I",4,("I4",),"ext",MAC),
]

# 方案A 日历墙（原口径）
WALL_A = {"A3":3, "G3":1, "H4":7, "I4":2, "I5":1}
# 方案M 日历墙：注册快、备案 1-3 周（可并行开发）、审核 1-3 天、发布 1 天
WALL_M = {"A3":2, "I4":3, "I5":1, "BEIAN":14}

def analyse(name, tasks, wall):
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
    tin, tout = ai_in+mac_in, ai_out+mac_out
    cost = tin/1e6*IN_PRICE + tout/1e6*OUT_PRICE

    # 关键路径（Agent 可交付部分）
    memo = {}
    def f(tid):
        if tid in memo: return memo[tid]
        best = (0, [])
        for d in by[tid]["deps"]:
            if d not in by: continue
            hh, p = f(d)
            if hh > best[0]: best = (hh, p)
        memo[tid] = (best[0]+by[tid]["h"], best[1]+[tid])
        return memo[tid]
    cp_len, cp_path = f("I5") if "I5" in by else f(tasks[-1]["id"])

    # 日历墙（外部真实天数）
    wall_h = sum(wall.get(t["id"], 0) for t in tasks if t["id"] in wall)
    wall_days = sum(wall.values()) if "BEIAN" not in wall else sum(v for k, v in wall.items() if k != "BEIAN") + wall["BEIAN"]
    # 关键路径内的墙任务才计入日历（备案可与开发并行）
    cp_ids = set(cp_path)
    cp_wall = sum(v for k, v in wall.items() if k in cp_ids)
    if "BEIAN" in wall:   # 备案挂靠在 A3 之后，与开发并行，不重复计入关键路径
        cp_wall = max(cp_wall, wall["BEIAN"])

    serial_days = cp_len / PER_AGENT_DAY_H
    return dict(name=name, tasks=len(tasks), total_h=total_h, ai_h=ai_h, mac_h=mac_h,
                tokens_in=tin, tokens_out=tout, cost=round(cost, 2),
                cp_len=cp_len, cp_path=cp_path, wall_days=wall_days,
                cp_wall=cp_wall, serial_days=round(serial_days, 1))

ra = analyse("方案A 原生App（仅大陆）", PA, WALL_A)
rm = analyse("方案M 微信小程序（手动录入）", PM, WALL_M)

out = dict(方案A=ra, 方案M=rm,
           对比=dict(
               工时差=rm["total_h"]-ra["total_h"],
               工时比=round(rm["total_h"]/ra["total_h"], 3),
               费用差=round(rm["cost"]-ra["cost"], 2),
               日历墙差=rm["cp_wall"]-ra["cp_wall"],
           ),
           方案M任务清单=PM)
(ROOT.parent / "miniprogram_calc.json").write_text(
    json.dumps(out, ensure_ascii=False, indent=2), encoding="utf-8")

print(f"方案A 原生App : {ra['total_h']:>4}h  ¥{ra['cost']:>7}  日历墙 {ra['cp_wall']}d  关键路径 {ra['cp_len']}h")
print(f"方案M 小程序  : {rm['total_h']:>4}h  ¥{rm['cost']:>7}  日历墙 {rm['cp_wall']}d  关键路径 {rm['cp_len']}h")
print(f"工时差: {rm['total_h']-ra['total_h']:+d}h ({rm['total_h']/ra['total_h']*100-100:+.1f}%)  "
      f"费用差: ¥{rm['cost']-ra['cost']:+.2f}  日历墙差: {rm['cp_wall']-ra['cp_wall']:+d}d")
print(f"\n方案M 关键路径: {' → '.join(rm['cp_path'])}")
print(f"方案A 关键路径: {' → '.join(ra['cp_path'])}")
