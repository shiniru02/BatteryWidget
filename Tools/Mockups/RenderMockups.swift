// Renders design mockups with real SF Symbols and SF Pro.
// Usage (macOS 14+):  swift Tools/Mockups/RenderMockups.swift mockups
// Writes widgets.png, app.png, mac.png into the given folder.

import SwiftUI
import AppKit

// MARK: - Theme

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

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

    static func level(_ p: Int) -> Color {
        p <= 10 ? red : (p <= 20 ? orange : green)
    }
}

/// First SF Symbol name that exists on this macOS (names differ between SF Symbols versions).
func sym(_ names: String...) -> String {
    for n in names where NSImage(systemSymbolName: n, accessibilityDescription: nil) != nil { return n }
    return "questionmark.circle"
}

// MARK: - Data

struct Dev: Identifiable {
    let id: String
    var symbol: String
    var name: String
    var full: String
    var pct: Int
    var charging = false
    var note: String
    var stale = false

    var color: Color { stale ? T.level(pct).opacity(0.5) : T.level(pct) }
    var textColor: Color { stale ? T.sec : T.txt }
}

let S_IPHONE = sym("iphone")
let S_IPAD = sym("ipad")
let S_MAC = sym("laptopcomputer")
let S_AIRPODS = sym("airpods.pro", "airpodspro", "airpods")
let S_CASE = sym("airpods.pro.chargingcase.wireless", "airpodspro.chargingcase.wireless", "airpods.chargingcase")
let S_LEFT = sym("airpod.pro.left", "airpodpro.left", "airpod.left")
let S_RIGHT = sym("airpod.pro.right", "airpodpro.right", "airpod.right")
let S_MOUSE = sym("magicmouse", "computermouse")
let S_KEYBOARD = sym("keyboard")

let iphone = Dev(id: "iphone", symbol: S_IPHONE, name: "iPhone", full: "iPhone 16 Pro Max", pct: 86, charging: true, note: "заряжается")
let mac = Dev(id: "mac", symbol: S_MAC, name: "MacBook", full: "MacBook Air", pct: 72, note: "2 мин назад")
let airpods = Dev(id: "airpods", symbol: S_AIRPODS, name: "AirPods", full: "AirPods Pro", pct: 60, note: "Л 64 · П 60 · кейс 90")
let ipad = Dev(id: "ipad", symbol: S_IPAD, name: "iPad", full: "iPad Air", pct: 14, note: "1 ч назад", stale: true)
let mouse = Dev(id: "mouse", symbol: S_MOUSE, name: "Мышь", full: "Magic Mouse", pct: 55, note: "2 мин назад")
let keyboard = Dev(id: "kb", symbol: S_KEYBOARD, name: "Клавиатура", full: "Magic Keyboard", pct: 88, note: "2 мин назад")
let allDevices = [iphone, mac, airpods, ipad, mouse, keyboard]
let four = [iphone, mac, airpods, ipad]

// MARK: - Building blocks

struct Ring<Center: View>: View {
    var pct: Int
    var color: Color
    var width: CGFloat
    @ViewBuilder var center: () -> Center

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.22), lineWidth: width)
            Circle()
                .trim(from: 0, to: CGFloat(pct) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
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
                Capsule().fill(color).frame(width: max(height, g.size.width * CGFloat(pct) / 100))
            }
        }
        .frame(height: height)
    }
}

struct BoltBadge: View {
    var size: CGFloat = 9
    var body: some View {
        Image(systemName: "bolt.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(T.green)
            .padding(size * 0.35)
            .background(Circle().fill(Color(hex: 0x16181F)))
    }
}

struct DeviceRing: View {
    var d: Dev
    var diameter: CGFloat
    var width: CGFloat
    var symbolSize: CGFloat

    var body: some View {
        Ring(pct: d.pct, color: d.color, width: width) {
            Image(systemName: d.symbol)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(d.textColor)
        }
        .frame(width: diameter, height: diameter)
        .overlay(alignment: .topTrailing) {
            if d.charging { BoltBadge(size: diameter * 0.17).offset(x: diameter * 0.1, y: -diameter * 0.1) }
        }
    }
}

struct IconBubble: View {
    var d: Dev
    var size: CGFloat = 34
    var body: some View {
        Image(systemName: d.symbol)
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(d.stale ? T.sec : d.color)
            .frame(width: size, height: size)
            .background(Circle().fill(d.color.opacity(0.16)))
    }
}

struct Wallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A2658), Color(hex: 0x462A78), Color(hex: 0x843868)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0x5A78FF, alpha: 0.35)).frame(width: 320).blur(radius: 70).offset(x: -110, y: -170)
            Circle().fill(Color(hex: 0xFF6E96, alpha: 0.28)).frame(width: 300).blur(radius: 70).offset(x: 120, y: 260)
        }
    }
}

func caption(_ s: String) -> some View {
    Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
}

// MARK: - Widgets

struct WidgetBox<Content: View>: View {
    var w: CGFloat
    var h: CGFloat
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .frame(width: w, height: h)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.glass))
    }
}

struct SmallGridWidget: View {
    var body: some View {
        WidgetBox(w: 158, h: 158) {
            VStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { r in
                    HStack(spacing: 20) {
                        ForEach(0..<2, id: \.self) { c in
                            let d = four[r * 2 + c]
                            VStack(spacing: 4) {
                                DeviceRing(d: d, diameter: 44, width: 4.5, symbolSize: 17)
                                Text("\(d.pct)%").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                    .foregroundStyle(d.textColor)
                            }
                        }
                    }
                }
            }
        }
    }
}

struct SmallSingleWidget: View {
    var body: some View {
        WidgetBox(w: 158, h: 158) {
            VStack(spacing: 8) {
                Ring(pct: iphone.pct, color: T.green, width: 9) {
                    VStack(spacing: 0) {
                        Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(T.green)
                        Text("86").font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(.white)
                        Text("%").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.sec)
                    }
                }
                .frame(width: 92, height: 92)
                Label("iPhone", systemImage: S_IPHONE)
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
            }
        }
    }
}

struct MediumWidget: View {
    var body: some View {
        WidgetBox(w: 338, h: 158) {
            HStack(spacing: 0) {
                ForEach(four) { d in
                    VStack(spacing: 6) {
                        DeviceRing(d: d, diameter: 56, width: 5.5, symbolSize: 21)
                        Text("\(d.pct)%").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(d.textColor)
                        Text(d.name).font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10)
        }
    }
}

struct LargeRow: View {
    var d: Dev
    var body: some View {
        HStack(spacing: 12) {
            IconBubble(d: d, size: 34)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(d.full).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white)
                    Text(d.note).font(.system(size: 11)).foregroundStyle(d.stale ? T.muted : T.sec)
                    Spacer(minLength: 4)
                    if d.charging {
                        Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(T.green)
                    }
                    Text("\(d.pct)%").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(d.textColor)
                }
                Bar(pct: d.pct, color: d.color)
            }
        }
    }
}

struct LargeWidget: View {
    var body: some View {
        WidgetBox(w: 338, h: 354) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Устройства").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    Spacer()
                    Text("обновлено 13:40").font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
                }
                ForEach(allDevices) { LargeRow(d: $0) }
            }
            .padding(16)
        }
    }
}

struct LockCircular: View {
    var d: Dev
    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.14))
            Circle().trim(from: 0, to: 0.75)
                .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(8)
            Circle().trim(from: 0, to: 0.75 * CGFloat(d.pct) / 100)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(8)
            VStack(spacing: 1) {
                Image(systemName: d.symbol).font(.system(size: 14, weight: .semibold))
                Text("\(d.pct)").font(.system(size: 13, weight: .bold)).monospacedDigit()
            }
            .foregroundStyle(.white)
        }
        .frame(width: 72, height: 72)
    }
}

struct LockRect: View {
    var body: some View {
        VStack(spacing: 7) {
            ForEach([mac, airpods, ipad]) { d in
                HStack(spacing: 8) {
                    Image(systemName: d.symbol).font(.system(size: 12, weight: .semibold)).frame(width: 18)
                    Bar(pct: d.pct, color: .white, height: 5, track: .white.opacity(0.3))
                    Text("\(d.pct)%").font(.system(size: 12, weight: .semibold)).monospacedDigit().frame(width: 36, alignment: .trailing)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .frame(width: 170, height: 72)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.14)))
    }
}

struct WidgetsSheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            caption("Маленький")
            HStack(spacing: 22) { SmallGridWidget(); SmallSingleWidget() }
            caption("Средний").padding(.top, 12)
            MediumWidget()
            caption("Большой").padding(.top, 12)
            LargeWidget()
            caption("Экран блокировки").padding(.top, 12)
            HStack(spacing: 12) { LockCircular(d: iphone); LockCircular(d: airpods); LockRect() }
        }
        .padding(26)
        .frame(width: 390)
        .background(Wallpaper())
    }
}

// MARK: - iPhone app

struct StatusBar: View {
    var body: some View {
        HStack {
            Text("13:40").font(.system(size: 15, weight: .semibold))
            Spacer()
            Image(systemName: "battery.75percent").font(.system(size: 15))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 32)
        .padding(.top, 16)
    }
}

struct RoundButton: View {
    var symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 36, height: 36)
            .background(Circle().fill(T.card2))
    }
}

struct UpdateBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 26)).foregroundStyle(T.green)
            VStack(alignment: .leading, spacing: 2) {
                Text("Доступна версия 0.2").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text("Новые виджеты и исправления").font(.system(size: 12)).foregroundStyle(T.sec)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Text("Обновить").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0x08200F))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(T.green))
        }
        .padding(.vertical, 14).padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0x162E24)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0x285C42), lineWidth: 1))
    }
}

struct HeroCard: View {
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("ЭТОТ IPHONE").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.sec)
                Text(iphone.full).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("86").font(.system(size: 52, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Text("%").font(.system(size: 20, weight: .semibold)).foregroundStyle(T.sec)
                }
                Label("Заряжается · обновлено сейчас", systemImage: "bolt.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(T.sec)
            }
            Spacer()
            DeviceRing(d: Dev(id: "h", symbol: S_IPHONE, name: "", full: "", pct: 86, note: ""),
                       diameter: 96, width: 10, symbolSize: 36)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
    }
}

struct Tile: View {
    var d: Dev
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                IconBubble(d: d, size: 32)
                Spacer()
                Text("\(d.pct)%").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(d.textColor)
            }
            Spacer(minLength: 8)
            Text(d.full).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
            Text(d.note).font(.system(size: 11.5)).foregroundStyle(d.stale ? T.muted : T.sec).padding(.top, 2)
            Bar(pct: d.pct, color: d.color).padding(.top, 10)
        }
        .padding(14)
        .frame(height: 112)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
    }
}

struct AirPodsTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBubble(d: airpods, size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AirPods Pro").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                    Text("через MacBook · 2 мин назад").font(.system(size: 11.5)).foregroundStyle(T.sec)
                }
            }
            HStack {
                part(S_LEFT, "Левый", 64)
                Spacer()
                part(S_RIGHT, "Правый", 60)
                Spacer()
                part(S_CASE, "Кейс", 90)
            }
            .padding(.horizontal, 8)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
    }

    func part(_ s: String, _ name: String, _ p: Int) -> some View {
        HStack(spacing: 8) {
            Ring(pct: p, color: T.green, width: 3.5) {
                Image(systemName: s).font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(p)%").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                Text(name).font(.system(size: 11)).foregroundStyle(T.sec)
            }
        }
    }
}

struct PhoneMain: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StatusBar()
            HStack {
                Text("Заряд").font(.system(size: 32, weight: .bold))
                Spacer()
                RoundButton(symbol: "arrow.clockwise")
                RoundButton(symbol: "slider.horizontal.3")
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            VStack(spacing: 14) {
                UpdateBanner()
                HeroCard()
                HStack {
                    Text("ДРУГИЕ УСТРОЙСТВА").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(T.sec)
                    Spacer()
                }
                .padding(.horizontal, 6)
                .padding(.top, 6)
                HStack(spacing: 14) { Tile(d: mac); Tile(d: ipad) }
                HStack(spacing: 14) { Tile(d: mouse); Tile(d: keyboard) }
                AirPodsTile()
            }
            .padding(.horizontal, 16)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath")
                Text("Google Drive · синхронизировано 13:40")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(T.sec)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 30)
        }
        .phoneFrame(top: Color(hex: 0x10281E))
    }
}

struct SettingsRow: View {
    enum Accessory { case value(String, chevron: Bool, green: Bool = false), toggle(Bool), action }
    var title: String
    var accessory: Accessory

    var body: some View {
        HStack {
            if case .action = accessory {
                Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(T.green)
            } else {
                Text(title).font(.system(size: 15)).foregroundStyle(.white)
            }
            Spacer()
            switch accessory {
            case let .value(v, chevron, green):
                Text(v).font(.system(size: 15)).foregroundStyle(green ? T.green : T.sec)
                if chevron {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted)
                }
            case let .toggle(on):
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(on ? T.green : Color(hex: 0x3A3E48)).frame(width: 48, height: 29)
                    Circle().fill(.white).frame(width: 25, height: 25).padding(2)
                }
            case .action:
                EmptyView()
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
    }
}

struct SettingsGroup: View {
    var title: String
    var rows: [SettingsRow]
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(T.sec).padding(.leading, 16)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    if i > 0 { Rectangle().fill(T.sep).frame(height: 0.5).padding(.leading, 16) }
                    r
                }
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.card))
        }
    }
}

struct PhoneSettings: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StatusBar()
            VStack(alignment: .leading, spacing: 6) {
                Label("Заряд", systemImage: "chevron.left").font(.system(size: 16, weight: .medium)).foregroundStyle(T.green)
                Text("Настройки").font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
            }
            .padding(.horizontal, 20)
            VStack(spacing: 20) {
                SettingsGroup(title: "СИНХРОНИЗАЦИЯ", rows: [
                    .init(title: "Google Drive", accessory: .value("Подключено", chevron: false, green: true)),
                    .init(title: "Обновлять каждые", accessory: .value("15 мин", chevron: true)),
                ])
                SettingsGroup(title: "ЭТО УСТРОЙСТВО", rows: [
                    .init(title: "Название", accessory: .value("iPhone", chevron: true)),
                    .init(title: "Показывать в виджете", accessory: .toggle(true)),
                ])
                SettingsGroup(title: "ВИДЖЕТ", rows: [
                    .init(title: "Порядок устройств", accessory: .value("", chevron: true)),
                    .init(title: "Скрытые", accessory: .value("нет", chevron: true)),
                ])
                SettingsGroup(title: "УВЕДОМЛЕНИЯ", rows: [
                    .init(title: "Низкий заряд у других", accessory: .toggle(true)),
                    .init(title: "Порог", accessory: .value("20%", chevron: true)),
                ])
                SettingsGroup(title: "ОБНОВЛЕНИЯ", rows: [
                    .init(title: "Версия", accessory: .value("0.1 (1)", chevron: false)),
                    .init(title: "Получать бета-обновления", accessory: .toggle(false)),
                    .init(title: "Проверить обновления", accessory: .action),
                ])
            }
            .padding(.horizontal, 16)
            Spacer()
        }
        .phoneFrame(top: T.bg)
    }
}

extension View {
    func phoneFrame(top: Color) -> some View {
        self
            .frame(width: 390, height: 844, alignment: .top)
            .background(LinearGradient(colors: [top, T.bg], startPoint: .top, endPoint: .init(x: 0.5, y: 0.36)))
            .overlay(alignment: .bottom) {
                Capsule().fill(.white.opacity(0.9)).frame(width: 134, height: 5).padding(.bottom, 8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 46, style: .continuous).stroke(Color(hex: 0x3C404A), lineWidth: 1.5))
    }
}

struct AppSheet: View {
    var body: some View {
        HStack(spacing: 28) { PhoneMain(); PhoneSettings() }
            .padding(28)
            .background(Color(hex: 0x121419))
    }
}

// MARK: - Mac menu bar

struct MacRow: View {
    var d: Dev
    var sub: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: d.symbol).font(.system(size: 15, weight: .medium))
                .foregroundStyle(d.stale ? T.sec : d.color).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.full).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                Text(sub ?? d.note).font(.system(size: 10.5)).foregroundStyle(d.stale ? T.muted : T.sec)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Bar(pct: d.pct, color: d.color).frame(width: 54)
            HStack(spacing: 3) {
                if d.charging {
                    Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(T.green)
                }
                Text("\(d.pct)%").font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(d.textColor)
            }
            .frame(width: 52, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }
}

struct MacMenu: View {
    func section(_ s: String) -> some View {
        Text(s).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(T.sec)
            .padding(.horizontal, 16).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("Заряд").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Spacer()
                Text("обновлено 13:40").font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    IconBubble(d: mac, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Этот Mac").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.sec)
                        Text("MacBook Air").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    }
                    Spacer()
                    Text("72%").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
                Bar(pct: 72, color: T.green)
                Text("От батареи · осталось 5 ч 10 мин").font(.system(size: 10.5)).foregroundStyle(T.sec)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x2A2D36)))
            .padding(.horizontal, 10)

            section("BLUETOOTH")
            HStack(spacing: 10) {
                Image(systemName: S_AIRPODS).font(.system(size: 15, weight: .medium)).foregroundStyle(T.green).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text("AirPods Pro").font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
                    Text("подключены").font(.system(size: 10.5)).foregroundStyle(T.sec)
                }
                Spacer()
                ForEach([(S_LEFT, 64), (S_RIGHT, 60), (S_CASE, 90)], id: \.0) { s, p in
                    HStack(spacing: 3) {
                        Image(systemName: s).font(.system(size: 11)).foregroundStyle(T.sec)
                        Text("\(p)").font(.system(size: 12.5, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    }
                }
            }
            .padding(.horizontal, 14).frame(height: 38)
            MacRow(d: mouse, sub: "подключена")
            MacRow(d: keyboard, sub: "подключена")
            Rectangle().fill(T.sep).frame(height: 0.5).padding(.horizontal, 12).padding(.top, 4)
            section("ДРУГИЕ УСТРОЙСТВА")
            MacRow(d: iphone)
            MacRow(d: ipad)
            Rectangle().fill(T.sep).frame(height: 0.5).padding(.horizontal, 12).padding(.top, 4)
            VStack(alignment: .leading, spacing: 8) {
                HStack { Text("Обновить сейчас"); Spacer(); Text("⌘R").foregroundStyle(T.sec) }
                Text("Настройки…")
                Text("Выйти")
            }
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(width: 310)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x1E2027)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0x3E424E), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }
}

struct MacSheet: View {
    var body: some View {
        VStack(alignment: .trailing, spacing: 8) {
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    Image(systemName: S_IPAD).font(.system(size: 12, weight: .semibold))
                    Text("14%").font(.system(size: 12.5, weight: .semibold))
                }
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.2)))
                Text("Пн 28 дек. 13:40").font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .frame(height: 26)
            .background(Color.black.opacity(0.35))
            MacMenu().padding(.trailing, 20).padding(.bottom, 28)
        }
        .frame(width: 460)
        .background(LinearGradient(colors: [Color(hex: 0x283460), Color(hex: 0x5C4078), Color(hex: 0x965A6E)],
                                   startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - Render

@MainActor
func render<V: View>(_ view: V, _ name: String, to dir: URL) {
    let r = ImageRenderer(content: view.environment(\.colorScheme, .dark))
    r.scale = 2
    guard let cg = r.cgImage,
          let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else {
        print("FAILED \(name)")
        return
    }
    let url = dir.appendingPathComponent(name)
    try? data.write(to: url)
    print("wrote \(url.path) \(cg.width)x\(cg.height)")
}

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "mockups")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
MainActor.assumeIsolated {
    render(WidgetsSheet(), "widgets.png", to: outDir)
    render(AppSheet(), "app.png", to: outDir)
    render(MacSheet(), "mac.png", to: outDir)
}
