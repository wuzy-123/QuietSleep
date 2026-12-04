#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""天翼AI（TeleAI）接入 WorkBuddy —— 连通性与配置自检脚本

用法：
    python teleai_check.py <API_KEY>
    python teleai_check.py <API_KEY> --full    # 附带消耗少量 token 的实际生成测试

脚本会依次测试：
  1. /v1/models                模型列表（确认 Key 有效 + 该 Key 订阅了哪些模型）
  2. /v1/chat/completions      OpenAI 兼容协议
  3. /v1/messages              Anthropic 兼容协议（仅 --full）
  4. /v1/responses             Responses 协议（仅 --full）
并输出 WorkBuddy 前端应填写的完整配置参数。
"""
import sys, json, time, argparse
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError

BASE = "https://api-maas.teleai.com.cn/v1"

MODELS = [
    # (model_id, 中文名, 上下文, 最大输出, 定位)
    ("Xing4.1-Preview",   "星辰4.1（预览）",   "1,024,000", "128,000", "通用/代码/Agent，MoE 285B，本次首选"),
    ("Xing4.0-29B-A4B",   "星辰4.0-29B-A4B",  "256,000",   "64,000",  "代码与智能体，MoE 29B/激活4B"),
    ("TeleChat3-438B-A24B","TeleChat3-438B",  "256,000",   "64,000",  "代码与智能体，MoE 438B/激活24B"),
    ("Xing4.0-29B-Intent","星辰4.0-29B-Intent","256,000",  "64,000",  "意图分类专用，不适合通用编码"),
]

def call(path, key, payload=None, method="GET", extra_headers=None, timeout=45):
    url = BASE + path
    headers = {"Content-Type": "application/json",
               "Authorization": f"Bearer {key}"}
    if extra_headers:
        headers.update(extra_headers)
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = Request(url, data=data, headers=headers, method=method)
    t0 = time.time()
    try:
        with urlopen(req, timeout=timeout) as r:
            body = r.read().decode("utf-8", "replace")
            return r.status, body, time.time()-t0
    except HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        return e.code, body, time.time()-t0
    except URLError as e:
        return 0, f"网络错误: {e.reason}", time.time()-t0
    except Exception as e:
        return 0, f"异常: {type(e).__name__}: {e}", time.time()-t0

def short(s, n=220):
    return (s or "")[:n].replace("\n", " ")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("api_key")
    ap.add_argument("--full", action="store_true", help="附加实际生成测试（消耗 token）")
    args = ap.parse_args()
    key = args.api_key.strip()
    if not key:
        print("请提供 API Key"); sys.exit(2)

    print("="*74)
    print("天翼AI 接入 WorkBuddy —— 连通性自检")
    print("="*74)
    print(f"Base URL : {BASE}")
    print(f"API Key  : {key[:8]}...{key[-4:] if len(key)>12 else ''}  (长度 {len(key)})")
    print()

    ok_any = False
    results = []

    # 1) 模型列表
    print("【1】GET /v1/models —— 验证 Key 并列出可用模型")
    st, body, dt = call("/models", key)
    print(f"    HTTP {st}  ({dt:.2f}s)")
    if st == 200:
        ok_any = True
        try:
            d = json.loads(body)
            items = d.get("data") or []
            print(f"    ✓ Key 有效，该 Key 可访问 {len(items)} 个模型")
            avail = {m.get("id") for m in items}
            for mid, cn, ctx, out, pos in MODELS:
                mark = "✓" if mid in avail else "✗"
                print(f"      {mark} {mid:<24} {cn:<18} 上下文 {ctx:<11} 输出 {out:<9} {pos}")
            for m in items:
                if m.get("id") and m["id"] not in {x[0] for x in MODELS}:
                    print(f"      · {m['id']}  (未在文档清单中)")
        except Exception as e:
            print(f"    响应解析失败: {e}")
            print(f"    原文: {short(body)}")
    else:
        print(f"    ✗ 失败: {short(body)}")
    print()

    # 2) Chat Completions
    print("【2】POST /v1/chat/completions —— OpenAI 兼容协议")
    st, body, dt = call("/chat/completions", key, method="POST", payload={
        "model": "Xing4.1-Preview",
        "messages": [{"role": "user", "content": "回复两个字：连通"}],
        "max_completion_tokens": 32,
    })
    print(f"    HTTP {st}  ({dt:.2f}s)")
    if st == 200:
        ok_any = True
        try:
            d = json.loads(body)
            ch = d["choices"][0]
            u = d.get("usage", {})
            print(f"    ✓ 返回模型: {d.get('model')}")
            print(f"    ✓ 回复: {short(ch['message'].get('content'), 120)}")
            print(f"    ✓ 用量: 输入 {u.get('prompt_tokens')} / 输出 {u.get('completion_tokens')}"
                  f" / 总 {u.get('total_tokens')}")
            if u.get("prompt_tokens_details", {}).get("cached_tokens"):
                print(f"    · 缓存命中: {u['prompt_tokens_details']['cached_tokens']} tokens")
            if ch["message"].get("reasoning"):
                print("    · 含 reasoning 字段（深度思考开启）")
        except Exception as e:
            print(f"    解析失败: {e} | {short(body)}")
    else:
        print(f"    ✗ 失败: {short(body)}")
    print()

    # 3) 工具调用能力
    print("【3】工具调用能力验证（WorkBuddy Agent 必需）")
    st, body, dt = call("/chat/completions", key, method="POST", payload={
        "model": "Xing4.1-Preview",
        "messages": [{"role": "user", "content": "北京今天天气如何？请调用工具查询。"}],
        "tools": [{"type": "function", "function": {
            "name": "get_weather",
            "description": "查询指定城市天气",
            "parameters": {"type": "object", "properties": {"city": {"type": "string"}},
                           "required": ["city"]}}}],
        "max_completion_tokens": 256,
    })
    print(f"    HTTP {st}  ({dt:.2f}s)")
    if st == 200:
        ok_any = True
        try:
            d = json.loads(body)
            tc = d["choices"][0]["message"].get("tool_calls")
            if tc:
                print(f"    ✓ 工具调用正常: {tc[0]['function']['name']}({short(tc[0]['function']['arguments'], 80)})")
                print("    → 可在 WorkBuddy 勾选「工具调用」")
            else:
                print("    ⚠ 未返回 tool_calls（可能未开启工具调用，或该模型不支持）")
        except Exception as e:
            print(f"    解析失败: {e} | {short(body)}")
    else:
        print(f"    ✗ 失败: {short(body)}")
    print()

    if args.full:
        print("【4】Anthropic 协议 /v1/messages")
        st, body, dt = call("/messages", key, method="POST",
            extra_headers={"anthropic-version": "2023-06-01"},
            payload={"model": "Xing4.1-Preview", "max_tokens": 32,
                     "messages": [{"role": "user", "content": "回复两个字：连通"}]})
        print(f"    HTTP {st}  ({dt:.2f}s)  {short(body, 120) if st!=200 else '✓'}")
        print()
        print("【5】Responses 协议 /v1/responses")
        st, body, dt = call("/responses", key, method="POST",
            payload={"model": "Xing4.1-Preview", "max_output_tokens": 32,
                     "input": "回复两个字：连通"})
        print(f"    HTTP {st}  ({dt:.2f}s)  {short(body, 120) if st!=200 else '✓'}")
        print()

    print("="*74)
    print("WorkBuddy 前端配置参数（照抄）")
    print("="*74)
    print("""
  路径：左下角头像 → 设置 → 模型 → 右侧「添加模型」

  ┌────────────────┬──────────────────────────────────────────────┐
  │ 字段           │ 值                                          │
  ├────────────────┼──────────────────────────────────────────────┤
  │ 供应商         │ 选择「自定义」（OpenAI 兼容）                 │
  │ 接口地址       │ https://api-maas.teleai.com.cn/v1            │
  │ API Key        │ 你的天翼AI长效 API Key                        │
  │ 模型名称       │ Xing4.1-Preview                             │
  │ 上下文窗口     │ 1024000                                     │
  │ 最大输出 Token │ 128000                                      │
  │ 高级配置       │ 勾选「工具调用」+「思考模式」                │
  │ 思考强度       │ 自动                                        │
  └────────────────┴──────────────────────────────────────────────┘

  步骤：填完点「测试连接」→ 提示成功 → 点「保存」→ 回对话页右下角选该模型。

  重要提示：
   1. API Key 大小写敏感，模型 ID 也大小写敏感（Xing4.1-Preview 不能写成 xing4.1-preview）
   2. 每个模型需要单独申请自己的 API Key（Xing4.1-Preview 与 Xing4.0-29B-A4B 是两个 Key）
   3. 想多接入几个模型，就重复「添加模型」，每个模型建一条配置
""")
    if not ok_any:
        print("✗ 全部检查未通过 —— 请确认 API Key 是否已在控制台创建且对应模型已订阅（开通管理）")
        sys.exit(1)
    print("✓ 基础连通性检查通过")

if __name__ == "__main__":
    main()
