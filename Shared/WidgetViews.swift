import SwiftUI

/// The widgets' faces (mockups/widgets.png). The widget extension shows
/// them; the app shows them too in its gallery (-widgets) for screenshots.

struct EmptyWidgetNote: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "battery.75percent").font(.system(size: 22, weight: .medium)).foregroundStyle(T.sec)
            Text("Откройте приложение").font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
                .multilineTextAlignment(.center)
        }
    }
}

struct SmallGridWidgetView: View {
    var devices: [Device]
    var now = Date()

    var body: some View {
        let four = Array(devices.prefix(4))
        if four.isEmpty { EmptyWidgetNote() } else {
            VStack(spacing: 10) {
                ForEach(0..<(four.count + 1) / 2, id: \.self) { r in
                    HStack(spacing: 20) {
                        ForEach(four[(r * 2)..<min(r * 2 + 2, four.count)]) { d in
                            VStack(spacing: 4) {
                                DeviceRing(d: d, diameter: 44, width: 4.5, symbolSize: 17, now: now)
                                Text(pctText(d)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                                    .foregroundStyle(d.textColor(now))
                            }
                        }
                    }
                }
            }
        }
    }
}

struct SmallSingleWidgetView: View {
    var device: Device?
    var now = Date()

    var body: some View {
        if let d = device {
            VStack(spacing: 8) {
                Ring(pct: d.shownLevel, color: d.color(now), width: 9) {
                    VStack(spacing: 0) {
                        if d.charging {
                            Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(T.green)
                        }
                        Text(d.level.map(String.init) ?? "—")
                            .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(d.textColor(now))
                        Text("%").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.sec)
                    }
                }
                .frame(width: 92, height: 92)
                Label(d.widgetName, systemImage: d.symbol)
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec).lineLimit(1)
            }
        } else { EmptyWidgetNote() }
    }
}

struct MediumWidgetView: View {
    var devices: [Device]
    var now = Date()

    var body: some View {
        let four = Array(devices.prefix(4))
        if four.isEmpty { EmptyWidgetNote() } else {
            HStack(spacing: 0) {
                ForEach(four) { d in
                    VStack(spacing: 6) {
                        DeviceRing(d: d, diameter: 56, width: 5.5, symbolSize: 21, now: now)
                        Text(pctText(d)).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(d.textColor(now))
                        Text(d.widgetName).font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec).lineLimit(1)
                    }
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
            IconBubble(d: d, size: 34, now: now)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(d.title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                    Text(d.parts.isEmpty ? d.note(now, showVia: false) : d.partsLine).font(.system(size: 11))
                        .foregroundStyle(d.isStale(now) ? T.muted : T.sec).lineLimit(1)
                    Spacer(minLength: 4)
                    if d.charging {
                        Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(T.green)
                    }
                    Text(pctText(d)).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(d.textColor(now))
                }
                Bar(pct: d.shownLevel, color: d.color(now))
            }
        }
    }
}

struct LargeWidgetView: View {
    var devices: [Device]
    var updated: Date?
    var now = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Устройства").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Spacer()
                if let updated {
                    Text("обновлено \(Ago.time(updated))").font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
                }
            }
            .padding(.bottom, 12)
            if devices.isEmpty {
                Spacer()
                EmptyWidgetNote().frame(maxWidth: .infinity)
                Spacer()
            } else {
                ForEach(Array(devices.prefix(6).enumerated()), id: \.element.id) { i, d in
                    if i > 0 { Spacer(minLength: 6) }
                    LargeWidgetRow(d: d, now: now)
                }
                if devices.count < 6 { Spacer(minLength: 0) }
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
            ForEach(devices.prefix(3)) { d in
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
