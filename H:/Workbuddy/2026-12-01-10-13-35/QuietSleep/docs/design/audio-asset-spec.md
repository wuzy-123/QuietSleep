# QuietSleep 音频素材规范

> 版本: v2.0 | 排期: 5h (D1) | 负责人: 音频工程师
> 生成方式: 程序化合成 (FFT 1/f 粉噪 + 调制叠加), 无外部素材依赖

---

## 1. 素材清单

| 素材名 | 用途 | 循环 |
|---|---|---|
| `pink-noise.wav` | 粉噪声掩蔽基底 | 是 (180s) |
| `broadband-mask.wav` | 宽带掩蔽声 (雨声/溪流感) | 是 (180s) |

---

## 2. 通用参数

| 参数 | 值 | 说明 |
|---|---|---|
| 采样率 (Sample Rate) | 22050 Hz | 满足人耳掩蔽频段需求, 文件体积可控 |
| 位深 (Bit Depth) | 16 bit | 标准 PCM, iOS AVAudioFile 原生支持 |
| 声道 (Channels) | 单声道 (Mono) | 睡眠掩蔽无需立体声, 省空间 |
| 时长 (Duration) | 180 秒 | 可循环播放一整夜, 足够长以覆盖整夜 |
| 循环拼接点处理 | 首尾交叉淡化 0.3s | sin/cos 等功率曲线, 消除循环咔哒声 |

---

## 3. 响度目标

| 指标 | 目标值 | 允许偏差 | 说明 |
|---|---|---|---|
| RMS | −18 dBFS | ±0.5 dBFS | 低响度定位, 睡前掩蔽不刺耳 |
| 峰值 (Peak) | ≤ −3 dBFS | 不超过 −3 dBFS | 防止削波失真 |

> RMS = −18 dBFS ≈ 0.126 线性值, 对应约 70 级听阈以下的舒适背景音。
> 峰值 ≤ −3 dBFS 确保 16bit 范围内无削波, 保留动态余量。

---

## 4. 素材来源声明

| 素材 | 合成方法 | 谱特性 |
|---|---|---|
| `pink-noise.wav` | FFT 1/f 法: 白噪声 FFT → 幅值 × 1/|f| → 反 FFT, DC 置零 | 振幅 −3 dB/octave (功率 −6 dB/octave) |
| `broadband-mask.wav` | 粉噪基底 + 低频包络调制 (0.07–0.35 Hz) + 高频纹理卷积滤波 | 宽带平坦, 受调制影响有起伏 |

- **无外部素材下载**: 全部程序化合成, 网络零依赖
- **可复现**: `scripts/synth_audio.py` 提供完整合成脚本, 指定随机种子
- **授权干净**: 纯代码生成, 无版权风险

---

## 5. 技术约束

- WAV 文件须能被标准解析器读取 (wave 模块验证通过)
- 循环拼接点须无咔哒声 (交叉淡化已实现)
- 不得触碰 `Algorithm/`、`UI/`、`Store/`、`Security/`、`docs/policy/`、`docs/appstore/` 目录

---

## 6. 复现方法

```bash
python scripts/synth_audio.py
```

脚本输出两个 WAV 文件至 `QuietSleep/Resources/Audio/`, 验证数据至 `docs/design/verify-data.json`。