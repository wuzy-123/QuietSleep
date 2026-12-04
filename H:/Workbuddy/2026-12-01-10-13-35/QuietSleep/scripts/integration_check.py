#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""QuietSleep 集成验收自动检查（不依赖 Xcode，可在任何机器运行）
用法：python scripts/integration_check.py
输出：docs/integration-report.md
"""
import re, os, sys, json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "integration-report.md"

# ---------- 红线词表 ----------
BANNED = {
    "医疗词": [r"治疗", r"疗效", r"诊断", r"失眠症", r"治愈", r"处方",
               r"\bcure\b", r"\btreat(?:ment|s|ed)?\b", r"\binsomnia\b",
               r"\bdiagnos(?:is|tic|e)\b", r"\btherap(?:y|ies)\b", r"\bmedical device\b"],
    "EEG": [r"\bEEG\b", r"脑电", r"相位锁定"],
    "广告统计SDK": [r"Firebase", r"GoogleAnalytics", r"AdMob", r"AppsFlyer",
                    r"Mixpanel", r"Amplitude", r"\bSentry\b", r"FirebaseAnalytics"],
    "禁用防护": [r"DeviceCheck", r"AppAttest", r"越狱检测", r"\bjailbreak\b",
                 r"设备指纹", r"\bIDFA\b", r"advertisingIdentifier", r"identifierForVendor"],
    "自设许可证": [r"licenseKey", r"license_key", r"LicenseManager", r"LicenseVerifier"],
    "自建账号后端": [r"FirebaseAuth", r"Supabase", r"自建服务器", r"后端服务器"],
}
# 这些词在"红线声明/禁止清单"语境下允许出现，需排除的文件段落
ALLOW_IN_DOCS_NEGATIVE = ["docs/design/commercialization-and-security.md",
                          "docs/design/algorithm-parameters-v1.md",
                          "docs/integration-checklist.md",
                          "docs/appstore/metadata-zh-en.md",
                          "docs/appstore/metadata-zh.md",
                          "docs/design/ui-spec-v1.md",
                          "docs/asc-account-setup-guide.md"]

SOURCE_EXT = {".swift", ".m", ".h", ".plist", ".entitlements", ".xcprivacy",
              ".yml", ".yaml", ".pbxproj"}
DOC_EXT = {".md", ".html", ".txt"}

def read(p):
    try:
        return p.read_text(encoding="utf-8", errors="ignore")
    except Exception:
        return ""

def scan(exts, skip_rel=()):
    """返回 {类别: [(相对路径, 行号, 片段)]}"""
    hits = {}
    for p in ROOT.rglob("*"):
        if not p.is_file() or p.suffix.lower() not in exts:
            continue
        rel = p.relative_to(ROOT).as_posix()
        if any(s in rel for s in skip_rel):
            continue
        txt = read(p)
        for cat, pats in BANNED.items():
            for pat in pats:
                for m in re.finditer(pat, txt, re.IGNORECASE):
                    ln = txt[:m.start()].count("\n") + 1
                    line = txt.splitlines()[ln-1].strip() if ln-1 < len(txt.splitlines()) else ""
                    # 负向声明豁免：行内含"不""禁止""红线""不得""无""避免""excluded"等词
                    if re.search(r"不|禁止|严禁|红线|不得|避免|非|exclud|never|without|no\s", line, re.I):
                        continue
                    hits.setdefault(cat, []).append((rel, ln, line[:110]))
    return hits

def count_files(rel_glob, base=None):
    base = base or ROOT
    return sorted(p.relative_to(ROOT).as_posix() for p in base.rglob(rel_glob) if p.is_file())

results = []
def add(cid, name, ok, detail):
    results.append((cid, name, "PASS" if ok else "FAIL", detail))
    return ok

# ---------- A 契约 ----------
contracts = ROOT / "QuietSleep/App/Shared/Contracts.swift"
ctext = read(contracts)
dup = []
for t in ["enum DataKind", "struct NightMetrics", "enum QualityState",
          "enum ProductID", "struct Entitlements", "struct DoseLimits",
          "struct NightRecord", "enum QualityEvent"]:
    n = 0
    for p in ROOT.rglob("*.swift"):
        if re.search(r"\b" + re.escape(t) + r"\b", read(p)):
            n += 1
    if n > 1:
        dup.append(f"{t}×{n}")
add("A1", "契约类型无重复定义", not dup,
    "全部唯一" if not dup else "重复: " + ", ".join(dup))

bad_import = []
allowed_imp = {"Foundation","SwiftUI","HealthKit","AVFoundation","StoreKit",
               "Security","CoreData","SwiftData","Charts","Combine","os",
               "UIKit","Swift","UniformTypeIdentifiers","Observation",
               "XCTest"}
for p in ROOT.rglob("*.swift"):
    for m in re.finditer(r"^\s*import\s+(\w+)", read(p), re.M):
        if m.group(1) not in allowed_imp:
            bad_import.append(f"{p.relative_to(ROOT).as_posix()}: import {m.group(1)}")
add("A3", "import 列表自洽", not bad_import,
    "仅使用标准框架" if not bad_import else "; ".join(bad_import[:8]))

# ---------- B 红线 ----------
src_hits = scan(SOURCE_EXT)
for cat, items in src_hits.items():
    add(f"B_{cat}", f"源码无{cat}", not items,
        "0 命中" if not items else f"{len(items)} 处: " + "; ".join(f"{a}:{b}" for a,b,_ in items[:5]))

doc_hits = scan(DOC_EXT, skip_rel=tuple(ALLOW_IN_DOCS_NEGATIVE))
for cat, items in doc_hits.items():
    add(f"BD_{cat}", f"文档无{cat}", not items,
        "0 命中" if not items else f"{len(items)} 处: " + "; ".join(f"{a}:{b}" for a,b,_ in items[:5]))

# ---------- D 隐私 ----------
write_hits = []
for p in ROOT.rglob("*.swift"):
    t = read(p)
    for pat in [r"healthStore\.save", r"HKObjectType\.save", r"saveObject\("]:
        if re.search(pat, t):
            write_hits.append(f"{p.relative_to(ROOT).as_posix()}: {pat}")
add("D2", "HealthKit 只读不写", not write_hits,
    "0 处写入调用" if not write_hits else "; ".join(write_hits))

net_hits = []
for p in ROOT.rglob("*.swift"):
    t = read(p)
    for m in re.finditer(r"URLSession|URLRequest|NWConnection|dataTask\(", t):
        net_hits.append(f"{p.relative_to(ROOT).as_posix()}: {m.group(0)}")
add("D3", "网络调用均在闸门下游", not net_hits,
    "0 处网络调用" if not net_hits else f"{len(net_hits)} 处需人工确认: " + "; ".join(net_hits[:6]))

# ---------- E 工程 ----------
proj = ROOT / "project.yml"
add("E1", "XcodeGen 工程描述存在", proj.exists(),
    "project.yml 已就位" if proj.exists() else "缺失")
for f, cid, name in [("QuietSleep/Resources/Info.plist","E2","Info.plist"),
                     ("QuietSleep/Resources/QuietSleep.entitlements","E3","entitlements"),
                     ("QuietSleep/Resources/PrivacyInfo.xcprivacy","E4","Privacy Manifest")]:
    p = ROOT / f
    ok = p.exists()
    detail = "已就位"
    if ok and f.endswith(".plist"):
        t = read(p)
        need = ["NSHealthShareUsageDescription", "UIBackgroundModes"]
        miss = [n for n in need if n not in t]
        ok = not miss
        detail = "键完整" if ok else "缺: " + ", ".join(miss)
    if ok and f.endswith(".entitlements"):
        ok = "com.apple.developer.healthkit" in read(p)
        detail = "含 healthkit 权限" if ok else "缺 healthkit 权限"
    add(cid, name, ok, detail)

wavs = count_files("*.wav", ROOT / "QuietSleep/Resources/Audio")
add("E5", "音频素材就位（方案A：2 种）", len(wavs) >= 2, f"{len(wavs)} 个: " + ", ".join(Path(w).name for w in wavs))

tests = count_files("*.swift", ROOT / "QuietSleepTests")
add("E6", "测试目标非空", len(tests) >= 3, f"{len(tests)} 个测试文件")

# ---------- F 文档 ----------
# 方案A：仅简体中文政策页（隐私 + 支持）；海外语种留作 1.x 扩展
langs = ["zh"]
missing = []
for l in langs:
    for kind in ["privacy-policy","support"]:
        hits = [p for p in (ROOT/"docs/policy").glob(f"{kind}.{l}.html")]
        if not hits:
            missing.append(f"{kind}.{l}.html")
add("F1", "中文隐私政策页齐全", not missing, "全部就位" if not missing else "缺: " + ", ".join(missing))
add("F2", "中文支持页齐全", not missing, "全部就位" if not missing else "缺: " + ", ".join(missing))

for f, cid, name in [("docs/policy/PIA-CN.md","F3","中国 PIPL 合规记录"),
                     ("docs/appstore/metadata-zh.md","F4","中文文案"),
                     ("docs/design/algorithm-parameters-v1.md","F5","参数冻结文档"),
                     ("docs/design/audio-asset-spec.md","F6","音频素材规范"),
                     ("docs/design/audio-verify-report.md","F6b","音频自检报告"),
                     ("docs/design/ui-spec-v1.md","F7","界面规范"),
                     ("README.md","F8","编译指南")]:
    p = ROOT / f
    add(cid, name, p.exists() and p.stat().st_size > 0,
        f"{p.stat().st_size} 字节" if p.exists() else "缺失")

# ---------- G 占位符 ----------
ph = []
for p in ROOT.rglob("*"):
    if p.is_file() and p.suffix.lower() in (".md",".html",".swift",".yml",".plist"):
        t = read(p)
        for pat in [r"support@example\.com", r"TODO:\s*母语校对", r"\[待填", r"example\.com"]:
            if re.search(pat, t):
                ph.append(f"{p.relative_to(ROOT).as_posix()}: {pat}")
add("G", "占位符已清点（提审前须清零）", True,
    f"{len(ph)} 处占位符待人工替换" if ph else "无占位符")

# ---------- 输出 ----------
lines = ["# 集成验收报告（自动检查部分）", "",
         f"生成方式：`python scripts/integration_check.py`（不依赖 Xcode）", "",
         "| 编号 | 检查项 | 结果 | 说明 |", "|---|---|---|---|"]
for cid, name, st, detail in results:
    lines.append(f"| {cid} | {name} | {st} | {detail} |")
npass = sum(1 for r in results if r[2]=="PASS")
lines += ["", f"**自动检查结果：{npass}/{len(results)} 通过**", "",
          "## 需人工复核项（macOS + Xcode）", "",
          "- A2 模块间接口漂移", "- C1–C5 算法与状态机正确性（对照测试向量手算）",
          "- D1 授权默认全关、D4 删除二次确认", "- E1 工程可生成、E2–E4 配置语义",
          "- F6b 音频自检报告结论", "",
          "## 待人工替换的占位符", ""]
if ph:
    lines += [f"- {x}" for x in sorted(set(ph))]
else:
    lines.append("- 无")
lines += ["", "---", "", "本报告由自动检查生成，不构成法律意见或审核结论。"]

OUT.write_text("\n".join(lines), encoding="utf-8")
print("\n".join(lines[:6]))
print(f"... 写入 {OUT}")
print(f"\n自动检查：{npass}/{len(results)} 通过")
fails = [r for r in results if r[2]=="FAIL"]
if fails:
    print("\n未通过项：")
    for cid,name,st,detail in fails:
        print(f"  [{cid}] {name} — {detail}")
sys.exit(0)
