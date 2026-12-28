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

struct SmallGridWidgetView: View {
    var devices: [Device]
    var now = Date()

    var body: some View {
        let four = Array(devices.splittingBuds().prefix(4))
        if four.isEmpty { EmptyWidgetNote() } else {
            VStack(spacing: 10) {
                ForEach(0..<(four.count + 1) / 2, id: \.self) { r in
                    HStack(spacing: 20) {
                        ForEach(four[(r * 2)..<min(r * 2 + 2, four.count)]) { d in
                            VStack(spacing: 4) {
                                WidgetRing(d: d, diameter: 44, width: 4.5, symbolSize: 17, now: now)
                                Text(pctText(d)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                            .opacity(d.isStale(now) ? 0.55 : 1)
                        }
                    }
                }
            }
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
                        Text(pctText(d)).font(.system(size: 15, weight: .semibold)).monospacedDigit()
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

struct LargeWidgetRow: View {
    var d: Device
    var now = Date()

    var body: some View {
        HStack(spacing: 12) {
            WidgetRing(d: d, diameter: 34, width: 3.5, symbolSize: 14, now: now)
            Text(d.title).font(.system(size: 14, weight: .medium)).foregroundStyle(.white).lineLimit(1)
            Spacer(minLength: 4)
            Text(pctText(d)).font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
        }
        .opacity(d.isStale(now) ? 0.55 : 1)
    }
}

struct LargeWidgetView: View {
    var devices: [Device]
    var now = Date()

    var body: some View {
        let rows = Array(devices.splittingBuds().prefix(8))
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Spacer()
                EmptyWidgetNote().frame(maxWidth: .infinity)
                Spacer()
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, d in
                    if i > 0 { Spacer(minLength: 4) }
                    LargeWidgetRow(d: d, now: now)
                }
                if rows.count < 8 { Spacer(minLength: 0) }
            }
        }
        .padding(.vertical, 2)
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
