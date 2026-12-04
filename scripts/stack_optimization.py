#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""开源复用与技术栈优化 —— 实证核查后的最终测算

实证核查（2026-12-03，逐一读仓库 README/LICENSE 原文）：
  Blankie      MIT(源码) / 素材另有许可 / 商标保留
  SleepChartKit  MIT / SPM / iOS 15+ / 无网络
  arek         MIT / CocoaPods+Carthage+SPM / 依赖 PMAlertController
  HealthGPT    MIT / Spezi 框架 / OpenAI 上传
"""
import json, math
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent

DENSITY = {"code": (2_600_000/9.4, 210_000/9.4),
           "test": (2_200_000/8.7, 170_000/8.7),
           "doc":  (1_200_000/6.7,  90_000/6.7),
           "asset":(1_000_000/10.0, 60_000/10.0),
           "ext":  (  600_000/9.2,  40_000/9.2)}
IN_PRICE, OUT_PRICE = 2.4, 24.0
BASE_COST, BASE_AI_H = 266.41, 181
BASE_AI_IN, BASE_AI_OUT = 44_504_098.9, 3_531_803.3

def cost(h, kind):
    i, o = DENSITY[kind]; return i*h, o*h
def banner(t): print("\n" + "="*78 + f"\n{t}\n" + "="*78)

banner("一、开源候选实证核查结果（逐仓库读 README/LICENSE 原文）")
CAND = [
 ("codybrom/Blankie","413★","MIT(源码)",
  "素材为『各种开放许可』另见 credits；名称/logo/图标为保留权利商标",
  "无网络(宣称 no ads/subscriptions/accounts/tracking)",
  "⚠ 素材授权与源码许可分离，商标不可复用"),
 ("DanielJamesTronca/SleepChartKit","251★","MIT",
  "SPM 单依赖，自身无第三方依赖",
  "无网络声明，纯 SwiftUI + HealthKit 框架",
  "✅ 许可证干净、依赖干净"),
 ("ennioma/arek","947★","MIT",
  "CocoaPods/Carthage/SPM 三种方式；依赖 PMAlertController(CocoaPods)",
  "无网络",
  "❌ 见下方致命问题"),
 ("StanfordBDHG/HealthGPT","1964★","MIT",
  "Spezi 框架 + SpeziLLM + SpeziLLMLocal(Llama3 8B)",
  "❌ 免责声明明写：过去14天聚合HealthKit数据会上传至 OpenAI",
  "❌ 直接否决"),
]
print(f"{'仓库':<34}{'★':>6}{'许可证':<14}{'依赖':<38}{'网络':<30}")
print("-"*124)
for n,s,l,dep,net,note in CAND:
    print(f"{n:<34}{s:>6}{l:<14}{dep[:36]:<38}{net[:28]:<30}")
print("  注：★ 数为首次检索时的缓存值（GitHub API 后续触发未认证限流 60次/小时）")

banner("二、四个候选的逐一裁定")

print("""
① HealthGPT —— 直接否决
   依据（README Disclaimer 原文）："Aggregated HealthKit data for the past 14 days
   will be uploaded to OpenAI."
   它把 14 天健康数据上传 OpenAI 做 LLM 查询。本 App 的唯一核心承诺是
   「数据不离开手机」，引入即自毁卖点，且触及 PIPL 敏感个人信息出境风险。
   → 不采用。连带 Spezi 框架体系也不引入。

② arek —— 表面合适，实则踩坑
   MIT 干净，但有三个问题：
   (a) 它是 Swift 4.2 / Xcode 10 时代的库，README 明确写
       "AREK is a Swift 4.2 and Xcode 10 compatible project"，
       与 Swift 5.9+ / iOS 17+ 目标不匹配，改造需重写而非适配。
   (b) 默认依赖 PMAlertController（CocoaPods），引入即引入第二个依赖，
       违背零依赖承诺。
   (c) 它做的是「权限弹窗 UI 包装 + 重问频率控制」，而本产品的
       「分层同意（逐项开关 + 说明书 + 撤回）」是 PIPL 合规设计的核心资产，
       必须按自有交互实现；系统权限弹窗本身由 iOS 呈现，无需第三方包装。
   (d) 库作者自己警告："It includes HealthKit in your project, so if you do
       this without using HealthKit, your app will be rejected" —— 引入即
       绑定 HealthKit 权限，丧失按需开关的灵活性。
   → 不采用。

③ Blankie —— 源码可用，素材不可用
   定位与本 App 高度重叠（环境声混音器 + 睡眠 + 定时器 + 无广告无账号无追踪），
   是最有参考价值的"竞品级开源实现"，MIT 源码可读可借鉴。
   但其许可证结构对我们不适用：
   (a) 音频素材是「各种开放许可」(various open licenses)，与 MIT 分离，
       逐个素材的授权链条需单独核查，商用再分发风险不可控。
   (b) 名称、logo、app 图标是 © Cody Bromley 保留权利的商标，
       MIT 不覆盖，不能复用。
   → 不引入其代码与素材；作为【产品与实现参考】阅读价值极高。

④ SleepChartKit —— 唯一技术意义上干净的候选
   MIT、SPM 单包、零第三方依赖、纯 SwiftUI + HealthKit 框架、iOS 15+、
   无网络调用、含 HealthKit 睡眠分期转换与本地化支持。
   与本 App 的需求高度吻合：睡眠分期时间轴 + 图例 + 阶段配色可配置。
   → 候选采纳，但需做一次净收益核算（见下）。
""")

banner("三、复用 vs 自研：净收益核算（SleepChartKit）")
print("""  E4 睡眠趋势页（方案A 口径）
    自研路径：7h  —— Swift Charts + LineMark/PointMark 绘制每夜心率/输出时长曲线
    复用路径需付出的 7 项成本：
      读懂源码架构（SleepChartView/SleepTimelineGraph/TimeSpanGenerator/
        协议化 ColorProvider、DisplayNameProvider、DurationFormatter）  3h
      改造适配本项目数据模型（本项目是分钟级心率序列，非 HKCategorySample
        睡眠分期，两者的数据形态不同，需要写转换层）                    2h
      SPM 依赖集成 + 最低版本对齐（iOS 15 vs 本项目 17+）              1h
      集成测试与视觉回归                                           1h
      许可证合规审查（保留 MIT 版权声明，写入 NOTICE/致谢）           0.5h
      隐私与供应链审查（确认零网络调用、零遥测）                     0.5h
      后续版本升级维护预留（1.x 每次升级需回归）                      0.5h
      ────────────────────────────────────────────────────
      复用总成本 = 8.5h

    净收益 = 7h − 8.5h = −1.5h  ❌ 负收益
""")
print("""  为什么负收益：本项目 E4 需要的不是"睡眠分期时间轴"，而是
  「每夜心率曲线 + 干预输出时段叠加 + 剂量统计」。
  SleepChartKit 画的是 HealthKit 睡眠分期的横向时间轴，
  两者视觉形态与数据语义都不同 —— 复用后仍要写自己的图表层，
  只是多背一个依赖。
""")

banner("四、开源复用总账")
REUSE_ROWS = [
 ("HealthGPT",      "MIT", "含 OpenAI 上传健康数据", "否决", 0, 0),
 ("arek",           "MIT", "Swift4.2时代/依赖PMAlertController/绑定HealthKit权限", "否决", 0, 0),
 ("Blankie",        "MIT", "素材许可分离+商标保留", "仅作参考", 0, 0),
 ("SleepChartKit",  "MIT", "零依赖零网络，但数据形态不匹配", "核算后否决", 8.5, -1.5),
 ("Keychain 封装",  "MIT", "Security API 本身已简洁", "不必引入", 2.0, 0),
 ("粉噪合成",       "MIT", "D1 纯 Python 已零依赖完成", "不必引入", 0, 0),
 ("7夜基线/状态机/剂量/分层同意", "—", "核心差异化，无合适候选且开源阈值不符合规要求", "必须自研", 0, 0),
]
print(f"{'候选':<34}{'许可':<6}{'关键理由':<52}{'裁定':<12}{'复用成本':>9}{'净省':>8}")
print("-"*124)
net = 0
for n,l,why,dec,rc,ns in REUSE_ROWS:
    net += ns
    print(f"{n[:32]:<34}{l:<6}{why[:50]:<52}{dec:<12}{rc:>8}h{ns:>+7}h")
print("-"*124)
print(f"{'开源复用净收益合计':<102}{net:>+7}h   → 不引入任何第三方依赖")

banner("五、技术栈优化（零第三方依赖，纯框架层）—— 真正的收益来源")
STACK = [
 ("持久层 Core Data → SwiftData", 6, "低",
  "iOS 17+ / 纯 SwiftUI / 新项目 / 模型简单 —— 正是 SwiftData 的最佳适用场景。"
  "省掉 .xcdatamodeld 二进制文件编辑、NSManagedObject 子类样板、手写 NSFetchRequest 拼接。"
  "存储层尚未动工，迁移成本为零。（注意 SwiftData 不支持 NSCompoundPredicate、"
  "不支持子类化 Model、性能略慢，但本项目查询简单、无版本化迁移需求，适配良好）"),
 ("状态管理 Combine → @Observable", 3, "低",
  "iOS 17+ Observation 框架。去掉 ObservableObject 薄包装类与 @Published 包装，"
  "依赖追踪更精确、SwiftUI 刷新粒度更细，少一层 Combine 依赖。"
  "现有 ConsentManager 等 5 处可直接改造。"),
 ("本地化仅简中 String Catalog", 2, "低",
  "随方案A 单区决策一并落地，非独立优化项。"),
]
ti = to = 0
for n, save, risk, why in STACK:
    i, o = cost(save, "code"); ti += i; to += o
    print(f"\n  ● {n}   省 {save}h   风险 {risk}")
    print(f"    {why}")
stack_cost = ti/1e6*IN_PRICE + to/1e6*OUT_PRICE
print(f"\n  技术栈优化合计：省 {sum(s[1] for s in STACK)}h，token 少 {ti/1e6:.2f}M 输入 + {to/1e3:.0f}K 输出，费用省 ¥{stack_cost:.2f}")

banner("六、最终汇总")
new_ai_h = BASE_AI_H - sum(s[1] for s in STACK)
new_in, new_out = BASE_AI_IN - ti, BASE_AI_OUT - to
new_cost = BASE_COST - stack_cost
print(f"{'指标':<26}{'方案A 原':>16}{'优化后':>16}{'变化':>14}")
print("-"*74)
print(f"{'AI 可交付工时':<26}{BASE_AI_H:>14}h{new_ai_h:>14}h{new_ai_h-BASE_AI_H:>+13}h")
print(f"{'总输入 token':<26}{BASE_AI_IN/1e6:>14.2f}M{new_in/1e6:>14.2f}M{(new_in-BASE_AI_IN)/1e6:>+12.2f}M")
print(f"{'总输出 token':<26}{BASE_AI_OUT/1e6:>14.2f}M{new_out/1e6:>14.2f}M{(new_out-BASE_AI_OUT)/1e6:>+12.2f}M")
print(f"{'总费用':<26}{BASE_COST:>13.2f}元{new_cost:>14.2f}元{new_cost-BASE_COST:>+12.2f}元")
print(f"{'降幅':<26}{'—':>16}{(1-new_cost/BASE_COST)*100:>13.1f}%")
print(f"{'第三方依赖数量':<26}{'0':>16}{'0':>16}{'0':>16}")
print()
print("  与原方案（全球7语种，¥328.98）对比：")
print(f"    总费用 ¥{BASE_COST:.2f} → ¥{new_cost:.2f} → ¥222.25（方案C攻code主体）")
print(f"    累计降幅 {(1-new_cost/328.98)*100:.1f}%（对原方案）")

banner("七、对真实上线日历的影响")
print("""  技术栈优化省下的 6h 中：
    B2 数据模型设计、B3 加密本地存储 → 在关键路径上 → 实际缩短关键路径
    E4 趋势页 → 非关键路径 → 不影响总时长
    E1/E5 状态管理改造 → 在关键路径上（E1→E5 是链上两环）→ 有小幅贡献

  预估：关键路径 AI 段 4.4 天 → 约 3.9 天
        真实上线日历 28 天 → 约 27 天

  再次强调总日历 = 关键路径AI段 + macOS段 + 14天外部日历墙。
  开源复用（净收益 -1.5h）与技术栈优化（-11h）都改变不了这个结构。
  真正的提速杠杆仍然是：
    ① 提前发 TestFlight 邀请，让 7 夜收集与编译重叠（省 5-7 天）
    ② 增加真机测试设备并行（省 2-3 天）
""")

json.dump({
 "candidates":[{"name":c[0],"stars":c[1],"license":c[2],"verdict":c[5]} for c in CAND],
 "reuse_net_hours": net, "reuse_decision": "不引入任何第三方依赖",
 "stack_save_hours": sum(s[1] for s in STACK),
 "stack_cost_saved": round(stack_cost,2),
 "new_ai_hours": new_ai_h, "new_total_cost": round(new_cost,2),
 "new_total_in": round(new_in), "new_total_out": round(new_out),
 "third_party_deps": 0,
}, open(ROOT/"docs"/"stack_optimization.json","w",encoding="utf-8"), ensure_ascii=False, indent=2)
print("\n[已写出] QuietSleep/docs/stack_optimization.json")
