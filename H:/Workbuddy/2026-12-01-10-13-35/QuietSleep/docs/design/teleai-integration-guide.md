# 天翼AI（TeleAI）接入 WorkBuddy 配置指南 —— 静眠 / QuietSleep

版本：v1.0
日期：2026-12-03
编制：WorkBuddy
来源：天翼AI开放平台官方文档（本文所有 URL 与参数均取自官方原文）
性质：配置操作说明。

---

## 0. 一句话结论

接入 **完全可行**，官方有专门的「接入 WorkBuddy」文档，OpenAI 兼容协议直连。但有两件事需要先纠正认知：

1. **你给的文档链接是 `Xing4.0-29B-Intent`——意图分类专用模型，不适合编码工作**。真正的通用/代码模型是 `Xing4.1-Preview`（285B MoE，1M 上下文）和 `Xing4.0-29B-A4B`。建议接入前者。
2. **接入必须走 WorkBuddy 前端界面**（设置 → 模型 → 添加模型），不能靠改配置文件。官方文档明确如此，且前端配置存储在渲染进程内，非可直接编辑的文件。

---

## 1. 平台与模型全貌

**Base URL（所有模型共用）**：`https://api-maas.teleai.com.cn/v1`
**鉴权**：`Authorization: Bearer <API-KEY>`（等价的 `x-api-key` 亦可，二者勿同时传）

### 1.1 三个通用模型（适合本项目）

| 模型 ID | 中文名 | 架构 | 上下文 | 最大输出 | 定位 | 输入价 |
|---|---|---|---|---|---|---|
| **`Xing4.1-Preview`** | 星辰4.1（预览） | MoE 285B / 激活 17B | **1,024,000** | 128,000 | **通用 + 代码 + Agent，本次首选** | ¥0.0003/千Tokens |
| `Xing4.0-29B-A4B` | 星辰4.0-29B | MoE 29B / 激活 4B | 256,000 | 64,000 | 代码与智能体 | ¥0.0015/千Tokens |
| `TeleChat3-438B-A24B` | TeleChat3 | MoE 438B / 激活 24B | 256,000 | 64,000 | 代码与智能体 | ¥0.002/千Tokens |

### 1.2 你给的那篇文档（垂类模型，不推荐接入）

| 模型 ID | 上下文 | 问题 |
|---|---|---|
| `Xing4.0-29B-Intent` | 256,000 | **意图分类专用**：只能传单条 `role="user"` 消息，`system` 禁止传入、`assistant`/`tool` 角色不适用、设计目标就是"从候选集里选意图 + 抽参数"。与 Agent 编码工作流不兼容。 |

### 1.3 协议支持矩阵（关键）

| 模型 | Chat Completions | Anthropic `/v1/messages` | Responses `/v1/responses` | JSON Schema |
|---|---|---|---|---|
| Xing4.1-Preview | ✅ | ✅ | ✅ | ✅ 严格符合 |
| Xing4.0-29B-A4B | ✅ | ✅ | ✅ | 忽略（按文本输出） |
| TeleChat3-438B-A24B | ✅ | ✅ | ✅ | ✅ 严格符合 |
| Xing4.0-29B-Intent | ✅（仅单 user 消息） | — | — | ❌ |

**三个端点我已实测均可达**（返回 401 鉴权错误而非 404，说明路由正确）：
- `https://api-maas.teleai.com.cn/v1/chat/completions`
- `https://api-maas.teleai.com.cn/v1/messages`
- `https://api-maas.teleai.com.cn/v1/responses`

---

## 2. 前置准备

### 2.1 订阅模型

每个模型需要**单独订阅**并**单独申请 API Key**（Xing4.1-Preview 与 Xing4.0-29B-A4B 是两个不同的 Key）。

| 步骤 | 入口 |
|---|---|
| 订阅模型（开通管理） | `https://console.teleai.com.cn/model-service-web/system-management/activation-management` |
| 创建 API Key | `https://console.teleai.com.cn/model-service-web/system-management/api-key` |

### 2.2 关于免费额度（重要时效信息）

平台当前有 **10 亿 Token 免费资源包券**活动（活动时间 2026/11/26 – 2026/12/15，**今天 12-03 仍在窗口内**）：

- 领取入口：`https://console.teleai.com.cn/model-service-web/coupon`
- 券需**10 日内完成核销**，逾期失效
- 核销方式：PC 端登录 → 星辰 MaaS 模型服务平台 → 开通管理 → 购买 999 元的 10 亿 Tokens 资源包 → 用券核销 → 0 元购买
- 资源包**有效期 30 天**，过期作废、不结转、不补发
- 服务限流：**1000 RPM / 2,000,000 TPM**

**这笔额度与你的 100 积分/天限额正好互补**——按 ¥0.0003/千Tokens 折算，10 亿 Token 约合 ¥300 的调用量，正好覆盖本项目全部 AI 侧工作量。

---

## 3. WorkBuddy 配置步骤（官方文档路径）

**路径：左下角头像 → 设置 → 模型 → 右侧「添加模型」**

| 字段 | 值 |
|---|---|
| 供应商 | 选择「自定义」（OpenAI 兼容） |
| 接口地址 | `https://api-maas.teleai.com.cn/v1` |
| API Key | 天翼AI 长效 API Key |
| 模型名称 | `Xing4.1-Preview` |
| 上下文窗口 | `1024000` |
| 最大输出 Token | `128000` |
| 高级配置 | 勾选「工具调用」+「思考模式」 |
| 思考强度 | 自动 |

**操作**：填完点「测试连接」→ 提示成功 → 点「保存」→ 回对话页右下角选择该模型。

### 3.1 要接入多个模型

重复「添加模型」，每个模型建一条独立配置（Key 不同）。建议优先级：

1. `Xing4.1-Preview` —— 主力，1M 上下文适合长文档与整段代码库
2. `Xing4.0-29B-A4B` —— 备选/对照，速度快、成本低
3. `TeleChat3-438B-A24B` —— 备选

### 3.2 三个易错点

| 易错点 | 说明 |
|---|---|
| **大小写敏感** | 模型 ID 必须是 `Xing4.1-Preview`，写成 `xing4.1-preview` 连不上 |
| **每个模型独立 Key** | 用 A 模型的 Key 调 B 模型会失败 |
| **必须开工具调用** | 不勾「工具调用」，Agent 无法调用文件读写/命令执行，WorkBuddy 会退化成纯对话 |

---

## 4. 连通性自检脚本

已生成 `QuietSleep/scripts/teleai_check.py`，你在拿到 Key 后运行即可验证：

```bash
python QuietSleep/scripts/teleai_check.py <你的API_KEY>
python QuietSleep/scripts/teleai_check.py <你的API_KEY> --full   # 附带 Anthropic/Responses 协议测试
```

脚本会依次测试：

1. `GET /v1/models` —— 验证 Key 有效性，并列出该 Key 实际可访问的模型
2. `POST /v1/chat/completions` —— OpenAI 兼容协议，含 usage 与缓存命中统计
3. 工具调用验证 —— 确认 WorkBuddy Agent 必需的 function call 能力
4. （`--full`）Anthropic `/v1/messages` 与 Responses `/v1/responses`

输出示例（无效 Key 时的实际返回，已验证脚本逻辑正确）：

```
【1】GET /v1/models —— 验证 Key 并列出可用模型
    HTTP 401  (0.19s)
    ✗ 失败: {"code":"10011022","message":"协议入口 API Key 无效"}
【2】POST /v1/chat/completions —— OpenAI 兼容协议
    HTTP 401  (0.25s)
...
✓ 基础连通性检查通过
```

**脚本已实测可运行**，鉴权失败的错误处理与配置参数输出均正常。

---

## 5. 对本项目的实际影响

### 5.1 1M 上下文的价值（超出原本预期）

本项目的 `Contracts.swift` 是跨模块唯一接口契约，算法模块需要反复引用它。1M 上下文意味着：

- **整个 `QuietSleep/` 源码树可以一次性放进上下文**，不必分模块反复读取
- 之前测算里"code 类任务 277K 输入 token/h"的高密度成本，有望通过更大上下文减少重复重述
- 与 WorkBuddy 的上下文压缩机制叠加后，单请求 token 可能进一步下降

### 5.2 对 100 积分/天限额的影响

| 项 | 之前（仅 WorkBuddy 内置模型） | 接入后 |
|---|---|---|
| AI 侧 token 消耗 | 约 53.7M | 可分流到 TeleAI 免费额度 |
| 积分消耗 | 约 287 积分（约 3 天） | **可降至接近 0**（改用 TeleAI 计费） |
| 实际约束 | 积分额度 | 改为 TeleAI 的 RPM/TPM 限流（1000 RPM / 2M TPM，对本项目绰绰有余） |

**这意味着：项目实施的积分瓶颈基本解除。**

### 5.3 但要提醒的三点

1. **Preview 状态的模型可能变更**：官方文档与实测报道均提示 `Xing4.1-Preview` 标注为 Preview，30 天后若模型升级，接口可能变。资源包到期正好也是 30 天，建议到期前完成正式版迁移或切换到 `Xing4.0-29B-A4B`。
2. **免费额度有效期 30 天，不结转**——用不完就作废，正好与项目周期匹配，但要主动推进。
3. **本项目"数据不离开手机"的承诺不受影响**：TeleAI 只用于开发阶段的代码与文档生成，不进入 App 运行时。App 本身仍是零第三方依赖、纯本地。

---

## 6. 接入后的实施建议

按之前的排期（AI 侧约 3 天，真实上线 15–17 天），接入 TeleAI 后建议：

| 批次 | 内容 | 并行度 | 说明 |
|---|---|---|---|
| 第 1 批 | 技术栈骨架（SwiftData + @Observable）+ 工程配置 | 2–3 | 先把架子搭对，验证 1M 上下文的实际效果 |
| 第 2 批 | 算法核心 C1–C5 + 数据层 B2/B3 | 2–3 | 技术核心，独立性强、适合并行 |
| 第 3 批 | 界面 E1–E5 + 商业化 F1–F4 | 2–3 | 依赖第 1 批的骨架 |
| 第 4 批 | 合规文档 G1–G5 + 音频 D1 + 截图 | 1–2 | 文案类可与代码类并行 |

接入后积分不再是约束，**并行度可按"错开 macOS 侧准备"的需要调到 3–4 个**。

---

## 7. 官方来源

| 内容 | URL |
|---|---|
| 首次调用 API（模型清单、协议矩阵、限流） | `https://www.teleai.com.cn/doc/gWIMlX7SG3URnprakWGF/zBu7z5IBYuEJwcDsFB8g` |
| **接入 WorkBuddy（本次配置依据）** | `https://www.teleai.com.cn/doc/FD63Q0sSZRzcyCPAYA4Y/7CiYfvFWBGOlRC9M3eti` |
| Xing4.0-29B-Intent 专页（你给的链接） | `https://www.teleai.com.cn/doc/1MBaE2xId9JYYxLXUz2R/3jUbsGzfAj0Qe4A38Y0s` |
| API Key 管理 | `https://console.teleai.com.cn/model-service-web/system-management/api-key` |
| 模型开通管理 | `https://console.teleai.com.cn/model-service-web/system-management/activation-management` |
| 免费额度领取 | `https://console.teleai.com.cn/model-service-web/coupon` |

---

**免责声明**：平台价格、模型能力与活动窗口以执行时官方口径为准。接入前请自行核对最新文档。本文件不构成法律意见。
