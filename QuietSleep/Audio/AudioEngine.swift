// 静眠 — 后台音频引擎（D2：后台音频播放）
//
// 设计要点：
//   1. 实现契约 `AudioOutputEngine`（Contracts.swift），由状态机/界面层消费；
//   2. `AVAudioSessionCategoryPlayback`：锁屏与静音开关下继续播放；
//      后台音频模式（UIBackgroundModes: audio）已在 Info.plist 声明；
//   3. 素材：粉噪/宽带掩蔽两个 WAV（Resources/Audio），循环播放；
//   4. 渐入渐出：消费 DoseController 的包络参数（10–20s 渐入、20–30s 渐出），
//      用定时器线性推进 `AVAudioPlayer.volume`，与 DoseController.fadeInGain/fadeOutGain 同公式；
//   5. 中断恢复：来电/闹钟中断后自动续播（AVAudioSession interruptionNotification），
//      蓝牙耳机断开/重连跟随系统路由（routeChangeNotification），恢复时维持原音量包络位置；
//   6. 不亮屏、不震动：播放期间不申请任何 UI 唤醒权限（纯音频会话）。

import Foundation
import AVFoundation

// MARK: - 音频引擎

/// 契约 `AudioOutputEngine` 的真实实现（AVAudioPlayer + 后台会话）。
///
/// 线程模型：`AVAudioPlayer` 与定时器均在本类内部串行管理；`execute` 从
/// 状态机/界面调用（主线程），内部不跨线程共享可变状态。
public final class AudioEngine: AudioOutputEngine {

    /// 共享实例（界面与状态机共用同一引擎）。
    public static let shared = AudioEngine()

    private var player: AVAudioPlayer?
    /// 渐入/渐出推进定时器。
    private var envelopeTimer: Timer?
    /// 包络目标增益（hold/fadeIn 后的稳态）。
    private var targetGain: Float = 0
    /// 渐出起点增益（渐出从当前实际增益线性归零）。
    private var fadeOutStartGain: Float = 0
    /// 当前播放素材名（nil = 未播放）。
    private(set) var currentAsset: String?

    /// 当前是否正在输出。
    public private(set) var isRunning = false

    private init() {
        configureSession()
        registerInterruptionObservers()
    }

    // MARK: 会话配置

    /// 配置音频会话：播放类别 + 后台模式 + 蓝牙自动切换。
    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            #if DEBUG
            print("[AudioEngine] 会话配置失败：\(error)")
            #endif
        }
    }

    // MARK: 播放控制

    /// 载入并循环播放指定素材（相对 Resources/Audio 的文件名）。
    public func play(_ asset: String) throws {
        guard player == nil || currentAsset != asset else { return }
        stopInternal()
        guard let url = assetURL(named: asset) else {
            throw AudioEngineError.assetNotFound(asset)
        }
        player = try AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1        // 无限循环（整夜播放）
        player?.volume = 0                 // 从静默渐入
        player?.prepareToPlay()
        player?.play()
        currentAsset = asset
        isRunning = true
    }

    /// 执行音频指令（契约入口）。
    public func execute(_ command: AudioCommand) throws {
        switch command.action {
        case .fadeIn(let duration, let gain):
            guard isRunning else { return }
            targetGain = gain
            runEnvelope(durationSeconds: duration) { [weak self] elapsed in
                self?.player?.volume = Float(max(elapsed / duration, 0) * Double(gain))
            }
        case .fadeOut(let duration):
            guard isRunning else { return }
            fadeOutStartGain = player?.volume ?? 0
            runEnvelope(durationSeconds: duration) { [weak self] elapsed in
                let start = self?.fadeOutStartGain ?? 0
                self?.player?.volume = Float(max(start * (1 - elapsed / duration), 0))
            }
        case .hold(let gain):
            targetGain = gain
            stopEnvelope()
            player?.volume = gain
        case .stop:
            stop()
        }
    }

    /// 停止并释放（契约入口）。
    public func stop() {
        stopInternal()
        isRunning = false
        currentAsset = nil
        targetGain = 0
    }

    // MARK: 内部

    private func stopInternal() {
        stopEnvelope()
        player?.stop()
        player = nil
    }

    /// 启动一个时长为 durationSeconds 的线性包络（渐入/渐出共用）。
    private func runEnvelope(durationSeconds: Double,
                             apply: @escaping (Double) -> Void) {
        stopEnvelope()
        let start = Date()
        envelopeTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            let elapsed = Date().timeIntervalSince(start)
            if elapsed >= durationSeconds {
                apply(durationSeconds)
                self?.stopEnvelope()
                if self?.player?.volume == 0 { self?.stop() }   // 渐出归零 → 结束
                return
            }
            apply(elapsed)
        }
        // 定时器须加入 common run loop（后台主线程模式下 Timer 默认不跑）。
        RunLoop.current.add(envelopeTimer!, forMode: .common)
    }

    private func stopEnvelope() {
        envelopeTimer?.invalidate()
        envelopeTimer = nil
    }

    /// 素材 URL（Resources/Audio 目录，随包资源）。
    /// XcodeGen 按源目录结构编入资源，兼容两种候选布局：
    ///   bundle/Resources/Audio/<name>  与  bundle/Audio/<name>
    private func assetURL(named name: String) -> URL? {
        let resource = Bundle.main.resourceURL
        let candidates = [
            resource?.appendingPathComponent("Resources/Audio").appendingPathComponent(name),
            resource?.appendingPathComponent("Audio").appendingPathComponent(name)
        ]
        for url in candidates.compactMap({ $0 }) where FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return nil
    }

    // MARK: 中断与路由

    /// 注册中断/路由观察（来电、闹钟、蓝牙切换）。
    private func registerInterruptionObservers() {
        let center = NotificationCenter.default

        center.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
    }

    /// 中断（来电/闹钟）：暂停 → 恢复后续播（维持包络位置）。
    @objc private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            player?.pause()
        case .ended:
            // 恢复播放（系统已自动恢复，此处兜底续播；包络位置由 volume 保持）。
            player?.play()
        default:
            break
        }
    }

    /// 路由变化（蓝牙断开/重连）：跟随系统新路由，无需重建会话。
    @objc private func handleRouteChange(_ note: Notification) {
        // 播放状态与音量包络不受影响（系统自动切换输出路由）。
        // 此处保留钩子供后续"耳机断开提示"扩展。
    }
}

// MARK: - 错误

extension AudioEngine {
    /// 音频引擎错误。
    public enum AudioEngineError: Error, LocalizedError {
        case assetNotFound(String)
        public var errorDescription: String? {
            switch self {
            case .assetNotFound(let name):
                return "音频素材未找到：\(name)"
            }
        }
    }
}
