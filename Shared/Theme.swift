import SwiftUI
import WidgetKit
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

/// The colors of the mockups (mockups/*.png).
enum T {
    static let bg = Color(hex: 0x0A0C10)
    static let card = Color(hex: 0x181B21)
    static let card2 = Color(hex: 0x22262E)
    static let sep = Color(hex: 0x2C3039)
    static let txt = Color.white
    static let sec = Color(hex: 0x8E96A3)
    static let muted = Color(hex: 0x606773)
    static let green = Color(hex: 0x34D370)
    static let orange = Color(hex: 0xFF9F0A)
    static let red = Color(hex: 0xFF453A)
    static let glass = Color(hex: 0x16181F, alpha: 0.86)
    static let bannerBg = Color(hex: 0x162E24)
    static let bannerEdge = Color(hex: 0x285C42)
    static let onGreen = Color(hex: 0x08200F)
    static let toggleOff = Color(hex: 0x3A3E48)

    static func level(_ p: Int) -> Color {
        p <= 10 ? red : (p <= 20 ? orange : green)
    }
}

/// The first SF Symbol name this system knows (names differ between versions).
func sym(_ names: String...) -> String {
    for n in names {
        #if canImport(UIKit)
        if UIImage(systemName: n) != nil { return n }
        #else
        if NSImage(systemSymbolName: n, accessibilityDescription: nil) != nil { return n }
        #endif
    }
    return "battery.75percent"
}

// MARK: - Building blocks

struct Ring<Center: View>: View {
    var pct: Int
    var color: Color
    var width: CGFloat
    var track: Color? = nil
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(track ?? color.opacity(0.22), lineWidth: width)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(100, pct))) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // Tinted and clear home screens: the level takes the tint.
                .widgetAccentable()
            center()
        }
    }
}

struct Bar: View {
    var pct: Int
    var color: Color
    var height: CGFloat = 5
    var track: Color? = nil

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track ?? color.opacity(0.2))
                if pct > 0 {
                    Capsule().fill(color).frame(width: max(height, g.size.width * CGFloat(min(100, pct)) / 100))
                }
            }
        }
        .frame(height: height)
    }
}

struct BoltBadge: View {
    var size: CGFloat = 9
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        Image(systemName: "bolt.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(T.green)
            .widgetAccentable()
            .padding(size * 0.35)
            // A plate would turn into a white blot on a tinted home screen.
            .background(Circle().fill(mode == .fullColor ? Color(hex: 0x16181F) : .clear))
    }
}

struct DeviceRing: View {
    var d: Device
    var diameter: CGFloat
    var width: CGFloat
    var symbolSize: CGFloat
    var now = Date()
    /// The system widget's grey track; else a tint of the ring's color.
    var grayTrack = false

    var body: some View {
        Ring(pct: d.shownLevel, color: d.color(now), width: width, track: grayTrack ? .white.opacity(0.16) : nil) {
            Image(systemName: d.symbol)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(.white)
        }
        .frame(width: diameter, height: diameter)
        .overlay(alignment: .topTrailing) {
            if d.charging { BoltBadge(size: diameter * 0.17).offset(x: diameter * 0.1, y: -diameter * 0.1) }
        }
    }
}

struct IconBubble: View {
    var d: Device
    var size: CGFloat = 34
    var now = Date()
    var body: some View {
        Image(systemName: d.symbol)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(d.isStale(now) ? T.sec : d.color(now))
            .frame(width: size, height: size)
            .background(Circle().fill(d.color(now).opacity(0.16)))
    }
}

/// «86%», or «—» while the level is unknown.
func pctText(_ d: Device) -> String { d.level.map { "\($0)%" } ?? "—" }
