// QuietSleep — 界面层共享色板与视觉基元
//
// 设计约束（贯穿全部界面）：
//   1. 深色为主、低亮度、低饱和；夜间使用时不刺眼。
//   2. 禁止大面积高饱和色，尤其禁止鲜红/亮橙等警戒色大面积铺陈。
//   3. 状态可辨但不喧哗：同一页面对比度以"能看清"为准，不追求"抓眼"。
//
// 色值说明：全部为 sRGB，十六进制即设计稿标注值，交付给 G3 政策页与 E6 截图时保持一致。

import SwiftUI

// MARK: - 色板

enum QuietPalette {

    /// 统一入口：十六进制色值 → SwiftUI Color。
    /// 使用静态方法而不是 Color 扩展，避免与并行开发的其他模块产生同名成员冲突。
    static func color(_ hex: UInt32, opacity: Double = 1) -> Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }

    // 背景层（由深到浅）
    static let bgBase = color(0x0C1014)        // 页面底色
    static let bgElevated = color(0x141A20)    // 抬升面 / 夜间模式底
    static let surface = color(0x1A2128)       // 卡片
    static let stroke = color(0x26303A)       // 分割线 / 描边
    static let grid = color(0x1F272F)          // 图表网格

    // 文字层（不使用纯白，最高 #C9D2DA）
    static let textPrimary = color(0xC9D2DA)
    static let textSecondary = color(0x8D99A4)
    static let textTertiary = color(0x626E79)

    // 强调色（月夜蓝，低饱和）
    static let accent = color(0x4C7BA6)
    static let accentMuted = color(0x2F4E68)

    // 语义色
    static let caution = color(0xA87C55)      // 注意（琥珀，替代刺眼橙红）
    static let destructive = color(0x8C5A52)  // 破坏性操作（砖红，仅用于小面积文字）

    // MARK: 状态机 → 颜色

    /// 五态映射：待机 / 开启中 / 运行中 / 关闭中 / 冷却期。
    /// 颜色按"亮度接近、色相可辨"的原则选取，避免运行时出现刺眼高亮。
    static func stateColor(_ state: QualityState) -> Color {
        switch state {
        case .standby:  return color(0x5D6A75)  // 冷灰
        case .opening:  return color(0x7B93A6)  // 淡青蓝
        case .running:  return color(0x6C9B84)  // 低饱和青绿
        case .closing:  return color(0x9C8568)  // 暖褐
        case .cooldown: return color(0x6A6E8A)  // 灰紫
        }
    }

    /// 状态机五态对应的 SF Symbol（空心、细线条，保持克制）。
    static func stateSymbol(_ state: QualityState) -> String {
        switch state {
        case .standby:  return "moon.zzz"
        case .opening:  return "speaker.wave.1"
        case .running:  return "speaker.wave.2"
        case .closing:  return "speaker.wave.1"
        case .cooldown: return "pause.circle"
        }
    }
}

// MARK: - 视觉基元

/// 统一的低亮度卡片外观。
struct QuietSurface: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(QuietPalette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(QuietPalette.stroke, lineWidth: 1)
            )
    }
}

extension View {
    /// 卡片样式（深色、低对比描边）。
    func quietSurface(padding: CGFloat = 16, radius: CGFloat = 16) -> some View {
        modifier(QuietSurface(padding: padding, radius: radius))
    }

    /// 页面底色。
    func quietBackground() -> some View {
        background(QuietPalette.bgBase.ignoresSafeArea())
    }
}
