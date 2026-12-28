import AppKit
import SwiftUI

/// The panel under the menu bar icon (mockups/mac.png).
struct MenuView: View {
    @Environment(MacModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    var now = Date()

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("Заряд").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Spacer()
                if model.isRefreshing {
                    ProgressView().controlSize(.mini)
                } else if let t = model.snapshot.syncedAt ?? model.own?.updated {
                    Text("обновлено \(Ago.time(t))").font(.system(size: 11, weight: .medium)).foregroundStyle(T.sec)
                }
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)

            if let r = model.offered { update(r) }
            if let own = model.own { hero(own) }

            let bt = model.bluetooth
            if !bt.isEmpty {
                section("BLUETOOTH")
                ForEach(bt) { d in
                    if d.parts.isEmpty { MacRow(d: d, sub: d.kind.connectedWord, now: now) } else { budsRow(d) }
                }
            }
            let others = model.others
            divider()
            section("ДРУГИЕ УСТРОЙСТВА")
            if others.isEmpty {
                Text(GoogleAccount.shared.isConnected || model.snapshot.demo
                     ? "Поставьте приложение на iPhone или iPad"
                     : "Подключите Google Drive в настройках")
                    .font(.system(size: 12)).foregroundStyle(T.sec)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 6)
            } else {
                ForEach(others) { MacRow(d: $0, now: now) }
            }
            if let e = model.snapshot.syncError {
                Text("Google Drive: \(e)").font(.system(size: 11)).foregroundStyle(T.orange)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
            }
            divider()
            VStack(alignment: .leading, spacing: 2) {
                MenuButton(title: "Обновить сейчас", shortcut: "⌘R") { Task { await model.refresh() } }
                    .keyboardShortcut("r")
                MenuButton(title: "Настройки…", shortcut: "⌘,") {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                }
                .keyboardShortcut(",")
                MenuButton(title: "Выйти", shortcut: "⌘Q") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .padding(.horizontal, 6).padding(.vertical, 6)
        }
        .frame(width: 310)
        .background(Color(hex: 0x1E2027))
        .environment(\.colorScheme, .dark)
    }

    private func section(_ s: String) -> some View {
        Text(s).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(T.sec)
            .padding(.horizontal, 16).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func divider() -> some View {
        Rectangle().fill(T.sep).frame(height: 0.5).padding(.horizontal, 12).padding(.top, 4)
    }

    private func hero(_ d: Device) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconBubble(d: d, size: 32, now: now)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Этот Mac").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.sec)
                    Text(d.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                }
                Spacer()
                Text(pctText(d)).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
            if d.level != nil { Bar(pct: d.shownLevel, color: d.color(now)) }
            Text(d.power ?? (d.level == nil ? "Без батареи" : "")).font(.system(size: 10.5)).foregroundStyle(T.sec)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x2A2D36)))
        .padding(.horizontal, 10)
    }

    private func budsRow(_ d: Device) -> some View {
        HStack(spacing: 10) {
            Image(systemName: d.symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(d.color(now)).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                Text(d.kind.connectedWord).font(.system(size: 10.5)).foregroundStyle(T.sec)
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            ForEach(d.parts, id: \.kind) { p in
                HStack(spacing: 3) {
                    Image(systemName: p.kind.symbol(pro: d.kind == .airpodsPro)).font(.system(size: 11)).foregroundStyle(T.sec)
                    Text("\(p.level)").font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(p.level <= 20 ? T.level(p.level) : .white)
                }
            }
        }
        .padding(.horizontal, 14).frame(height: 38)
    }

    private func update(_ r: Release) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 20)).foregroundStyle(T.green)
            VStack(alignment: .leading, spacing: 1) {
                Text("Доступна версия \(r.version)").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                Text(model.updateStatus ?? r.summary).font(.system(size: 10.5)).foregroundStyle(T.sec).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { model.installUpdate() } label: {
                Text("Обновить").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(T.onGreen)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(T.green))
            }
            .buttonStyle(.plain)
            .disabled(model.updateStatus != nil)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.bannerBg))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(T.bannerEdge, lineWidth: 1))
        .padding(.horizontal, 10).padding(.bottom, 4)
    }
}

struct MacRow: View {
    var d: Device
    var sub: String? = nil
    var now: Date

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: d.symbol).font(.system(size: 15, weight: .medium))
                .foregroundStyle(d.isStale(now) ? T.sec : d.color(now)).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.title).font(.system(size: 13, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                Text(sub ?? d.note(now)).font(.system(size: 10.5)).foregroundStyle(d.isStale(now) ? T.muted : T.sec).lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Bar(pct: d.shownLevel, color: d.color(now)).frame(width: 54)
            HStack(spacing: 3) {
                if d.charging {
                    Image(systemName: "bolt.fill").font(.system(size: 10, weight: .bold)).foregroundStyle(T.green)
                }
                Text(pctText(d)).font(.system(size: 14, weight: .semibold)).monospacedDigit().foregroundStyle(d.textColor(now))
            }
            .frame(width: 52, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 38)
    }
}

struct MenuButton: View {
    var title: String
    var shortcut: String
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(shortcut).foregroundStyle(T.sec)
            }
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 5).fill(hover ? Color.white.opacity(0.1) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// «-demo -render <file.png>»: the panel drawn into a picture, for screenshots.
enum MenuRender {
    @MainActor
    static func write(to path: String) {
        let view = MenuView().environment(MacModel.shared)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0x3E424E), lineWidth: 1))
            .padding(20)
            .background(LinearGradient(colors: [Color(hex: 0x283460), Color(hex: 0x5C4078), Color(hex: 0x965A6E)],
                                       startPoint: .top, endPoint: .bottom))
            .environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let cg = r.cgImage,
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
    }
}
