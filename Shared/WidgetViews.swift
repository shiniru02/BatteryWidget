import SwiftUI

/// The widgets' faces, close to the system «Аккумуляторы» widget: white
/// icons in rings, AirPods split into buds and case, an old device faded.
/// The widget extension shows them; the app shows them too in its gallery
/// (-widgets) for screenshots.

struct EmptyWidgetNote: View {
    var body: some View {
        // Without the sign-in it says what the widget reaches, to compare
        // with the line under «Виджеты» in the app's Settings.
        let lost = !Tokens.isConnected
        VStack(spacing: 6) {
            Image(systemName: "battery.75percent").font(.system(size: 22, weight: .medium)).foregroundStyle(T.sec)
            Text(lost ? "Нет связи с приложением" : "Откройте приложение")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
                .multilineTextAlignment(.center)
            if lost {
                Text(Shared.summary).font(.system(size: 8)).foregroundStyle(T.muted)
                    .multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.7)
            }
        }
    }
}

struct WidgetRing: View {
    var d: Device
    var diameter: CGFloat
    var width: CGFloat
    var symbolSize: CGFloat
    var now: Date

    var body: some View {
        // The item fades as a whole when old, so the ring keeps its color.
        var fresh = d
        fresh.updated = now
        return DeviceRing(d: fresh, diameter: diameter, width: width, symbolSize: symbolSize, now: now, grayTrack: true)
    }
}

/// Small: one device as a big ring and a big «86 %»; more as four rings,
/// as the system widget does.
struct SmallGridWidgetView: View {
    var devices: [Device]
    var now = Date()

    var body: some View {
        let list = devices.splittingBuds()
        let four = Array(list.prefix(4))
        if four.isEmpty { EmptyWidgetNote() } else if four.count == 1, let d = four.first {
            VStack(alignment: .leading, spacing: 0) {
                WidgetRing(d: d, diameter: 58, width: 6.5, symbolSize: 23, now: now)
                Spacer(minLength: 0)
                Text(widgetPct(d)).font(.system(size: 38, weight: .regular)).monospacedDigit()
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            }
            .opacity(d.isStale(now) ? 0.55 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                ForEach(0..<2, id: \.self) { r in
                    GridRow {
                        ForEach(0..<2, id: \.self) { c in
                            let i = r * 2 + c
                            if i < four.count {
                                WidgetRing(d: four[i], diameter: 50, width: 5.5, symbolSize: 19, now: now)
                                    .opacity(four[i].isStale(now) ? 0.55 : 1)
                            } else {
                                Circle().stroke(.white.opacity(0.16), lineWidth: 5.5).frame(width: 50, height: 50)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct MediumWidgetView: View {
    var devices: [Device]
    var now = Date()

    var body: some View {
        let four = Array(devices.splittingBuds().prefix(4))
        if four.isEmpty { EmptyWidgetNote() } else {
            HStack(spacing: 0) {
                ForEach(four) { d in
                    VStack(spacing: 6) {
                        WidgetRing(d: d, diameter: 56, width: 5.5, symbolSize: 21, now: now)
                        Text(widgetPct(d)).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(.white)
                        Text(d.widgetName).font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec).lineLimit(1)
                    }
                    .opacity(d.isStale(now) ? 0.55 : 1)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10)
        }
    }
}

/// «86 %», as the system widgets write it.
func widgetPct(_ d: Device) -> String { d.level.map { "\($0)\u{00A0}%" } ?? "—" }

/// A battery like the one in the status bar: filled to the level, a bolt
/// when charging.
struct BatteryGlyph: View {
    var d: Device
    var now = Date()

    var body: some View {
        let w: CGFloat = 25, h: CGFloat = 12
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .stroke(.white.opacity(0.4), lineWidth: 1)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(d.level.map(T.level) ?? T.sec)
                    .frame(width: max(2, (w - 4) * CGFloat(d.shownLevel) / 100))
                    .padding(2)
                    .widgetAccentable()
                if d.charging {
                    Image(systemName: "bolt.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: w, height: h)
            RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.4)).frame(width: 1.5, height: 4)
        }
    }
}

/// Large, as the system widget: six rows with thin lines between them,
/// the empty ones too.
struct LargeWidgetView: View {
    var devices: [Device]
    var now = Date()
    static let rows = 6

    var body: some View {
        let list = Array(devices.splittingBuds().prefix(Self.rows))
        if list.isEmpty { EmptyWidgetNote().frame(maxWidth: .infinity, maxHeight: .infinity) } else {
            VStack(spacing: 0) {
                ForEach(0..<Self.rows, id: \.self) { i in
                    HStack(spacing: 14) {
                        Group {
                            if i < list.count {
                                Image(systemName: list[i].symbol).font(.system(size: 18, weight: .regular))
                                    .foregroundStyle(.white)
                            } else { Color.clear }
                        }
                        .frame(width: 28)
                        ZStack(alignment: .bottom) {
                            if i < list.count {
                                let d = list[i]
                                HStack(spacing: 8) {
                                    Text(d.title).font(.system(size: 15)).foregroundStyle(.white).lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(widgetPct(d)).font(.system(size: 13)).monospacedDigit().foregroundStyle(.white)
                                    BatteryGlyph(d: d, now: now)
                                }
                                .frame(maxHeight: .infinity)
                            } else { Color.clear }
                            if i < Self.rows - 1 {
                                Rectangle().fill(.white.opacity(0.16)).frame(height: 0.5)
                                    .padding(.trailing, -16)
                            }
                        }
                    }
                    .opacity(i < list.count && list[i].isStale(now) ? 0.55 : 1)
                    .frame(maxHeight: .infinity)
                }
            }
            // The rows fill the widget from edge to edge, as in the system one.
            .padding(.vertical, -10)
        }
    }
}

struct LockCircularView: View {
    var device: Device?

    var body: some View {
        let pct = device?.shownLevel ?? 0
        ZStack {
            Circle().fill(.white.opacity(0.14))
            Circle().trim(from: 0, to: 0.75)
                .stroke(.white.opacity(0.3), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(8)
            Circle().trim(from: 0, to: 0.75 * CGFloat(pct) / 100)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(8)
            VStack(spacing: 1) {
                Image(systemName: device?.symbol ?? "battery.75percent").font(.system(size: 14, weight: .semibold))
                Text(device?.level.map(String.init) ?? "—").font(.system(size: 13, weight: .bold)).monospacedDigit()
            }
            .foregroundStyle(.white)
        }
    }
}

struct LockRectView: View {
    var devices: [Device]

    var body: some View {
        VStack(spacing: 7) {
            ForEach(devices.splittingBuds().prefix(3)) { d in
                HStack(spacing: 8) {
                    Image(systemName: d.symbol).font(.system(size: 12, weight: .semibold)).frame(width: 18)
                    Bar(pct: d.shownLevel, color: .white, height: 5, track: .white.opacity(0.3))
                    Text(pctText(d)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                        .frame(width: 36, alignment: .trailing)
                }
            }
        }
        .foregroundStyle(.white)
    }
}
