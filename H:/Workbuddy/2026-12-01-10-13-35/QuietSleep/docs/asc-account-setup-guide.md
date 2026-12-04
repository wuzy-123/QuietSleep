# 提审前账号配置逐步指南 —— 静眠 QuietSleep

> 适用：从「还没有开发者账号」或「账号未激活」到「ASC 全部配好、可以点提交审核」。
> 本项目参数：Bundle ID `com.jingmian.sleep` · 名称「静眠」· 支持邮箱 `2225456274@qq.com` · 政策页 `https://wuzy-123.github.io/`
> 预计操作时间：账号注册审核 1–3 个工作日（可并行做其他配置）；ASC 填报约 1–2 小时。
> 规则按 2026 年 Apple 官方口径整理；官方页面为准。

---

## 第一阶段 · Apple Developer 账号（个人，¥688/年）

### 1.1 开始前准备（5 分钟）

| 项 | 要求 |
|---|---|
| 设备 | 一台**全程不换**的 iPhone/iPad（登录 iCloud，开锁屏密码/Face ID）——中途换设备会被判异常锁定 |
| Apple 账户 | 已开启双重认证；姓名/地址/电话与身份证一致（**法定姓名，不能用昵称**——它会成为商店里的"销售方"） |
| App | App Store 下载 **Apple Developer App**（最新版） |
| 付款 | Apple 账户绑定的支付宝/微信/银行卡（**不能用 Apple 账户余额**） |

> 中国大陆个人开发者**必须用 Apple Developer App 注册，网页注册基本通不过**。个人账号**无需邓白氏编码**（那是企业账号的门槛）。

### 1.2 注册七步（App 内）

1. 打开 **Apple Developer App** → 「账户」标签页 → 用你的 Apple 账户登录
2. 阅读《Apple Developer 协议》→「同意」→「**现在注册**」→ 查看权益 → 继续
3. 填写身份：名字、姓氏（**英文字母输入**）、**身份证号**、手机号
4. **自拍人脸核验**：脸部完整清晰入框 → 拍摄 → 确认
5. 地址用英文填写（现居地即可）→ 实体类型选「**个人**」
6. 同意《Apple Developer Program 许可协议》
7. 确认订阅 →「**以每年 ¥688 续订**」→ 付款

### 1.3 等待激活

- 付款成功即收到收据邮件；**审核 1–3 个工作日**（个人账号先交钱再审，极少电话回访）
- 激活标志：收到欢迎邮件 / Developer App 里「账户」页显示会员状态为 Active
- ⚠️ 注册全程**不要换设备、不要异地登录**；填完提交后信息不可改

---

## 第二阶段 · 开发者后台：注册 Bundle ID（10 分钟）

账号激活后（开发者网站 developer.apple.com 登录同一 Apple 账户）：

1. 进入 **Certificates, Identifiers & Profiles**（证书、标识与描述文件）
2. 左侧 **Identifiers** → 右上角 **+**
3. 选 **App IDs** → 继续
4. 填写：
   - Description：`QuietSleep`（内部名称，随意）
   - Bundle ID：选 **Explicit**（显式）→ 输入 `com.jingmian.sleep`
   - Capabilities：勾选 **HealthKit**（App 读写健康数据必需）
5. 继续 → 注册 → 完成

> ⚠️ Bundle ID 注册后**不可修改**，且必须与 Xcode 工程（`project.yml` 里的 `com.jingmian.sleep`）**逐字符一致**（大小写敏感）。

---

## 第三阶段 · App Store Connect 填报（约 1–2 小时）

登录 **appstoreconnect.apple.com**（同一 Apple 账户）。

### 3.1 创建 App 记录（5 分钟）

「我的 App」→ **+** → 新建 App：

| 字段 | 填什么 |
|---|---|
| 平台 | iOS |
| 名称 | 静眠（≤30 字符） |
| 副标题 | 环境声掩蔽与放松助眠工具（≤30 字符，以 metadata-zh.md 定稿为准） |
| 主要语言 | 简体中文 |
| **Bundle ID** | 选第二阶段注册的 `com.jingmian.sleep`（下拉应出现） |
| SKU | 内部编号随意，如 `QUIETSLEEP-001` |
| 用户访问权限 | Full |

### 3.2 App 信息（App Information）

- **类别**：工具（Utilities）或健康与生活（Health & Fitness）——**不要选医疗类**
- **年龄分级**：「设置年龄分级」→ 按问卷如实勾（答"不收集数据"相关项时按实际：无账号、无追踪、不收集 IDFA）
- **出口合规**（中国大陆 App 必填）：按实际如实勾选
- **支持 URL**：`https://wuzy-123.github.io/`（支持页）
- **隐私政策网址**：`https://wuzy-123.github.io/privacy-policy.zh.html`（**部署 Pages 后填实际地址**）
- **版权**：`© 2026 <你的法定姓名>`

### 3.3 App 隐私（App Privacy）—— 隐私营养标签

逐项如实勾（本项目实际情况）：

| 数据类型 | 是否收集 | 用途 |
|---|---|---|
| 健康与健身数据（睡眠/心率/HRV/呼吸/体温） | ✅（仅用户同意后） | App 功能 |
| 联系人、标识符（IDFA 等） | ❌ | — |
| 使用数据/诊断数据 | ❌ | — |

> 原则：**只勾实际发生的**。本项目无账号、无广告、无统计 SDK——除"健康数据（同意后）"外全部否。HealthKit 数据按 Apple 规则在隐私标签里如实声明"经用户同意收集"。

### 3.4 审核信息（App Review Information）—— 审核员唯一可见

| 字段 | 填什么 |
|---|---|
| **审核联系邮箱** | `2225456274@qq.com`（**与政策页邮箱一致**——审核问询回信走这里） |
| 电话 | 你的手机号 |
| 备注（Note） | 粘贴 `docs/appstore/metadata-zh.md` 第 6 节审核备注全文（无账号无需演示账号；TestFlight 邀请说明已含） |
| 演示账号 | **不适用**（App 无账号体系，备注里已说明审核员无需注册） |

### 3.5 价格与销售范围（Monetization）

- **价格**：基准地区选中国大陆（CNY），按 metadata-zh.md 定稿（买断 ¥45 / 月 ¥12 / 年 ¥98 / 家庭 ¥108）
- **销售范围**：方案A 只勾**中国大陆**（其余地区不勾）
- **税务类别**：个人开发者选"个人"（Individual）按提示完成

### 3.6 内购 4 SKU（Features → 内购项目）

逐个创建（商品 ID 必须与代码枚举 rawValue 完全一致）：

| ASC 商品 ID | 类型 | 价格 | 备注 |
|---|---|---|---|
| `com.jingmian.sleep.lifetime` | 非消耗型（买断） | ¥45 | 个人终身 |
| `com.jingmian.sleep.monthly` | 自动续订订阅 | ¥12 | 配订阅产品页与条款文案 |
| `com.jingmian.sleep.yearly` | 自动续订订阅 | ¥98 | 同上 |
| `com.jingmian.sleep.family` | 非消耗型（买断） | ¥108 | **勾选 Family Sharing（家庭共享）** |

> 审核状态先存"准备提交"；TestFlight 阶段无需正式上架。

### 3.7 截图与元数据（Version 页）

- 截图：5 张中文截图（iPhone 尺寸，按当期 App Store 规格）——用模拟器/真机实际界面截取，排版见 `docs/appstore/metadata-zh.md` 第 7 节文案
- 描述/关键词/推广文本：粘贴 metadata-zh.md 第 3/4 节定稿
- 版本说明：粘贴第 5 节
- 发布方式：**手动发布**（选"手动发布此版本"）

---

## 第四阶段 · 提审前最终核对（对照打勾）

- [ ] 开发者账号已激活（Developer App 显示 Active）
- [ ] Bundle ID `com.jingmian.sleep` 已注册且含 HealthKit 能力
- [ ] ASC App 记录已建，Bundle ID 下拉能选到它
- [ ] 隐私政策网址已部署可访问（Pages 上线后填实际地址）
- [ ] App Privacy 隐私标签已填（仅健康数据-同意后）
- [ ] 年龄分级问卷已提交
- [ ] 审核联系邮箱 = `2225456274@qq.com`
- [ ] 4 SKU 已建，商品 ID 与代码 `ProductID` rawValue 一致
- [ ] 家庭 SKU 已勾 Family Sharing
- [ ] 销售范围仅中国大陆
- [ ] 5 张截图 + 描述/关键词/推广文本/版本说明已填
- [ ] 红线自检：`python scripts/integration_check.py` → 20/20
- [ ] TestFlight 抓包确认夜间模式零上行（"夜间模式全程不联网"宣称）
- [ ] 全部勾完 →「**提交至 App 审核**」按钮亮起 → 提交

> 审核周期官方称 48 小时，实际 1–3 天；被拒不慌——常见驳回（信息不足/功能过简/隐私问题）按 README 第 8 节与 metadata-zh.md 自检表整改后重新提交，次数不限。
