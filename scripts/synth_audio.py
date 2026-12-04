#!/usr/bin/env python3
"""
QuietSleep 音频素材合成脚本
生成:
  - pink-noise.wav       粉噪声 (FFT 1/f 法, -3dB/octave)
  - broadband-mask.wav   宽带掩蔽音 (粉噪 + 雨声包络调制)

参数: 22050Hz / 16bit / 单声道 / 180s
      RMS 归一化到 -18dBFS, 峰值 ≤ -3dBFS
      首尾交叉淡化 (loop crossfade) 实现无缝循环
"""

import wave
import numpy as np
import os
import math
import json

# ======================== 配置 ========================
SR = 22050                 # 采样率 Hz
BIT_DEPTH = 16             # 位深
CHANNELS = 1               # 声道数
DURATION_SEC = 180.0       # 时长 s
TARGET_RMS_DBFS = -18.0    # RMS 目标 dBFS
PEAK_LIMIT_DBFS = -3.0     # 峰值上限 dBFS
LOOP_FADE_SEC = 0.3        # 循环拼接点交叉淡化时长 s

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(SCRIPT_DIR)
AUDIO_DIR = os.path.join(ROOT, "QuietSleep", "Resources", "Audio")
DOCS_DIR = os.path.join(ROOT, "docs", "design")
os.makedirs(AUDIO_DIR, exist_ok=True)
os.makedirs(DOCS_DIR, exist_ok=True)


# ======================== 工具函数 ========================

def db2lin(db):
    """dBFS → 线性值"""
    return 10.0 ** (db / 20.0)


def to_wav(path, data_float):
    """写入 16bit 单声道 WAV"""
    data_clipped = np.clip(data_float, -1.0, 1.0)
    data_int = (data_clipped * 32767.0).astype('<i2')
    with wave.open(path, 'wb') as wf:
        wf.setnchannels(CHANNELS)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(data_int.tobytes())


def normalize_rms(data, target_db):
    """按 RMS 归一化到目标电平"""
    rms = np.sqrt(np.mean(data ** 2))
    if rms < 1e-10:
        return data, 0.0, 1.0
    target_lin = db2lin(target_db)
    gain = target_lin / rms
    return data * gain, rms, gain


def enforce_peak_limit(data, limit_db):
    """若峰值超过限制, 进一步降低增益"""
    peak = np.max(np.abs(data))
    if peak <= 0:
        return data
    peak_lin = db2lin(limit_db)
    if peak > peak_lin:
        return data * (peak_lin / peak)
    return data


def apply_loop_crossfade(data, fade_sec, sr):
    """
    首尾交叉淡化:
      - 前 fade_n 样本 × sin(0→π/2)  (淡入)
      - 后 fade_n 样本 × cos(0→π/2)  (淡出)
    重叠区形成等功率交叉淡化, 消除循环拼接点咔哒声。
    """
    fade_n = int(fade_sec * sr)
    fade_n = min(fade_n, len(data) // 4)
    if fade_n < 2:
        return data
    t = np.linspace(0, math.pi / 2, fade_n)
    fade_in = np.sin(t)
    fade_out = np.cos(t)
    result = data.copy()
    result[:fade_n] *= fade_in
    result[-fade_n:] *= fade_out
    return result


def pink_noise_fft(n, sr, seed=42):
    """
    FFT 方法生成粉噪声 (1/f 谱特性, -3dB/octave)。
    原理: 白噪声 FFT 幅值恒定 → 乘以 1/|f| → 反 FFT 得粉噪。
    """
    rng = np.random.default_rng(seed)
    white = rng.standard_normal(n)
    spectrum = np.fft.fft(white)
    freqs = np.fft.fftfreq(n, 1.0 / sr)
    # 1/f 衰减 (幅值域)
    nonzero = np.abs(freqs) > 1.0
    spectrum[nonzero] /= np.abs(freqs[nonzero])
    spectrum[0] = 0.0  # DC 置零
    pink = np.real(np.fft.ifft(spectrum))
    pink = pink - np.mean(pink)  # 去均值
    return pink


def verify_wav(path):
    """
    读取 WAV 并计算自检指标:
      - 时长 / 采样率 / 声道 / 位深
      - RMS (dBFS)
      - 峰值 (dBFS)
      - 倍频程功率谱, 计算每倍频程衰减斜率 (dB/octave, 振幅)
    """
    with wave.open(path, 'rb') as w:
        nch = w.getnchannels()
        sw = w.getsampwidth()
        sr = w.getframerate()
        n = w.getnframes()
        raw = w.readframes(n)

    data = np.frombuffer(raw, dtype='<i2').astype(np.float64) / 32767.0
    if nch > 1:
        data = data.reshape(-1, nch)[:, 0]

    rms = np.sqrt(np.mean(data ** 2))
    peak = np.max(np.abs(data))
    rms_db = 20.0 * math.log10(max(rms, 1e-10))
    peak_db = 20.0 * math.log10(max(peak, 1e-10))

    # 频谱分析: 取前 10s 段
    analysis_sec = 10.0
    analysis_n = int(analysis_sec * sr)
    fft_n = min(1 << int(math.ceil(math.log2(analysis_n))), n)
    if fft_n < 2:
        fft_n = n
    segment = data[:fft_n]
    fft_data = np.fft.rfft(segment)
    freqs = np.fft.rfftfreq(fft_n, 1.0 / sr)
    power = np.abs(fft_data) ** 2

    # 倍频程划分 (Hz), 上限 = Nyquist
    nyquist = sr / 2
    band_defs = [
        (20, 40), (40, 80), (80, 160), (160, 320),
        (320, 640), (640, 1280), (1280, 2560), (2560, 5120),
        (5120, 10000), (10000, nyquist),
    ]
    bands = []
    for lo, hi in band_defs:
        mask = (freqs >= lo) & (freqs < hi)
        if np.any(mask):
            bands.append((lo, hi, float(np.sum(power[mask]))))

    # 每倍频程衰减斜率 (振幅, dB/octave)
    octave_slopes = []
    for i in range(1, len(bands)):
        prev_p = bands[i - 1][2]
        curr_p = bands[i][2]
        if prev_p > 0:
            octave_slopes.append(round(20.0 * math.log10(curr_p / prev_p), 2))

    return {
        'file': os.path.basename(path),
        'sr': sr,
        'nch': nch,
        'sampwidth': sw,
        'nframes': n,
        'duration': round(n / sr, 2),
        'rms_lin': round(float(rms), 6),
        'rms_db': round(float(rms_db), 2),
        'peak_lin': round(float(peak), 6),
        'peak_db': round(float(peak_db), 2),
        'bands': [(int(b[0]), int(b[1]), round(b[2], 2)) for b in bands],
        'octave_slopes': octave_slopes,
    }


# ======================== 主流程 ========================

def main():
    print("=" * 60)
    print("QuietSleep 音频素材合成")
    print(f"采样率={SR}Hz  时长={DURATION_SEC}s  "
          f"目标RMS={TARGET_RMS_DBFS}dBFS  峰值上限={PEAK_LIMIT_DBFS}dBFS")
    print("=" * 60)

    n_samples = int(DURATION_SEC * SR)

    # ---- 1. 粉噪声 ----
    print("\n[1/2] 生成粉噪声...")
    pink = pink_noise_fft(n_samples, SR, seed=42)
    pink, orig_rms, _ = normalize_rms(pink, TARGET_RMS_DBFS)
    pink = enforce_peak_limit(pink, PEAK_LIMIT_DBFS)
    pink = apply_loop_crossfade(pink, LOOP_FADE_SEC, SR)
    pink_path = os.path.join(AUDIO_DIR, "pink-noise.wav")
    to_wav(pink_path, pink)
    pink_info = verify_wav(pink_path)
    print(f"  时长={pink_info['duration']}s  采样率={pink_info['sr']}Hz  "
          f"RMS={pink_info['rms_db']}dBFS(目标{TARGET_RMS_DBFS})  "
          f"峰值={pink_info['peak_db']}dBFS(上限{PEAK_LIMIT_DBFS})")

    # ---- 2. 宽带掩蔽音 ----
    print("\n[2/2] 生成宽带掩蔽音...")
    rng2 = np.random.default_rng(123)
    pink2 = pink_noise_fft(n_samples, SR, seed=123)
    t = np.arange(n_samples) / SR
    # 雨声包络: 低频起伏 + 高频细节调制
    mod_low = 0.15 * np.sin(2 * np.pi * 0.12 * t) + 0.08 * np.sin(2 * np.pi * 0.07 * t)
    mod_high = 0.30 * np.sin(2 * np.pi * 0.35 * t) + 0.15 * np.sin(2 * np.pi * 0.21 * t)
    envelope = 1.0 + 0.40 * mod_low + 0.20 * mod_high
    # 高频纹理 (溪流/水花质感)
    high_noise = rng2.standard_normal(n_samples)
    high_filt = np.convolve(high_noise, np.ones(80) / 80, mode='same') * 0.5
    mask = pink2 * envelope + high_filt * 0.03
    mask, orig_rms2, _ = normalize_rms(mask, TARGET_RMS_DBFS)
    mask = enforce_peak_limit(mask, PEAK_LIMIT_DBFS)
    mask = apply_loop_crossfade(mask, LOOP_FADE_SEC, SR)
    mask_path = os.path.join(AUDIO_DIR, "broadband-mask.wav")
    to_wav(mask_path, mask)
    mask_info = verify_wav(mask_path)
    print(f"  时长={mask_info['duration']}s  采样率={mask_info['sr']}Hz  "
          f"RMS={mask_info['rms_db']}dBFS(目标{TARGET_RMS_DBFS})  "
          f"峰值={mask_info['peak_db']}dBFS(上限{PEAK_LIMIT_DBFS})")

    # ---- 保存验证数据 ----
    all_info = {
        'pink': pink_info,
        'mask': mask_info,
        'config': {
            'sr': SR,
            'bit_depth': BIT_DEPTH,
            'channels': CHANNELS,
            'duration': DURATION_SEC,
            'target_rms_dbfs': TARGET_RMS_DBFS,
            'peak_limit_dbfs': PEAK_LIMIT_DBFS,
            'loop_fade_sec': LOOP_FADE_SEC,
        },
    }
    with open(os.path.join(DOCS_DIR, 'verify-data.json'), 'w', encoding='utf-8') as f:
        json.dump(all_info, f, indent=2, ensure_ascii=False, default=str)

    print("\n" + "=" * 60)
    print("全部完成!")
    print(f"  粉噪: {pink_path}")
    print(f"  掩蔽: {mask_path}")
    print(f"  验证数据: {os.path.join(DOCS_DIR, 'verify-data.json')}")
    print("=" * 60)


if __name__ == '__main__':
    main()