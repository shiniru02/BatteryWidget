import SwiftUI

/// «Заряд»: this device on top, the others below (mockups/app.png, left).
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var account = GoogleAccount.shared
    @State private var shared: URL?
    @State private var error: String?
    @State private var askName = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { t in
                content(now: t.date)
            }
            .background(alignment: .top) {
                LinearGradient(colors: [Color(hex: 0x10281E), T.bg], startPoint: .top, endPoint: .init(x: 0.5, y: 0.36))
                    .frame(height: 900)
                    .ignoresSafeArea()
            }
            .background(T.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await model.refresh(force: true) }
        }
        .sheet(item: $shared) { ShareSheet(url: $0) }
        .alert("Не получилось", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
        // iOS gives most apps only «iPhone» or «iPad»: the name is asked once.
        .alert("Как назвать \(ThisPhone.kind == .ipad ? "этот iPad" : "этот iPhone")?", isPresented: $askName) {
            TextField(ThisPhone.genericName, text: $newName)
            Button("Готово") {
                let t = newName.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { Prefs.name = t; model.settingsChanged() }
            }
        } message: { Text("Так он будет подписан в виджетах на других устройствах.") }
        .task {
            if ThisPhone.needsName && !model.snapshot.demo && !Prefs.askedName {
                Prefs.askedName = true
                askName = true
            }
        }
    }

    private func content(now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                VStack(spacing: 14) {
                    if let r = model.offered { banner(r) }
                    if let own = model.own { HeroCard(d: own, now: now) }
                    othersSection(now: now)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                footer(now: now).padding(.top, 18).padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Заряд").font(.system(size: 32, weight: .bold))
            Spacer()
            Button { Task { await model.refresh(force: true) } } label: {
                RoundButton(symbol: "arrow.clockwise", spinning: model.isRefreshing)
            }
            .accessibilityLabel("Обновить")
            NavigationLink { SettingsView() } label: { RoundButton(symbol: "slider.horizontal.3") }
                .accessibilityLabel("Настройки")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .frame(maxWidth: 672)
        .frame(maxWidth: .infinity)
    }

    private func banner(_ r: Release) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill").font(.system(size: 26)).foregroundStyle(T.green)
            VStack(alignment: .leading, spacing: 2) {
                Text("Доступна версия \(r.version)").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(model.downloading != nil ? "Скачивается…" : r.summary)
                    .font(.system(size: 12)).foregroundStyle(T.sec).lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            Button {
                Task {
                    do { shared = try await model.download() } catch { self.error = error.localizedDescription }
                }
            } label: {
                Group {
                    if model.downloading != nil { ProgressView().tint(T.onGreen) } else { Text("Обновить") }
                }
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(T.onGreen)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(T.green))
            }
            .disabled(model.downloading != nil)
        }
        .padding(.vertical, 14).padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.bannerBg))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(T.bannerEdge, lineWidth: 1))
        .contextMenu {
            Button("Скрыть до следующей версии", systemImage: "eye.slash") { model.closeOffer() }
        }
    }

    @ViewBuilder
    private func othersSection(now: Date) -> some View {
        let others = model.others
        HStack {
            Text("ДРУГИЕ УСТРОЙСТВА").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(T.sec)
            Spacer()
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        if others.isEmpty {
            EmptyOthers(connected: account.isConnected)
        } else {
            let plain = others.filter { $0.parts.isEmpty }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(plain) { Tile(d: $0, now: now) }
            }
            ForEach(others.filter { !$0.parts.isEmpty }) { BudsTile(d: $0, now: now) }
        }
    }

    private func footer(now: Date) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.triangle.2.circlepath")
            if !account.isConnected, !model.snapshot.demo {
                Text("Google Drive не подключён")
            } else if let e = model.snapshot.syncError {
                Text("Google Drive · \(e)").foregroundStyle(T.orange).lineLimit(2)
            } else if let t = model.snapshot.syncedAt {
                Text("Google Drive · синхронизировано \(Ago.time(t))")
            } else {
                Text("Google Drive · ещё не синхронизировано")
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(T.sec)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Parts

struct RoundButton: View {
    var symbol: String
    var spinning = false

    /// The system turns the arrow about the circle it draws (the glyph's
    /// box is off its centre, so a plain rotation wobbles).
    @ViewBuilder private var icon: some View {
        let img = Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
        if #available(iOS 18, *) {
            img.symbolEffect(.rotate.byLayer, options: .repeat(.continuous), isActive: spinning)
        } else {
            img.rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(spinning ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: spinning)
        }
    }

    var body: some View {
        icon
            .frame(width: 36, height: 36)
            .background(Circle().fill(T.card2))
    }
}

struct HeroCard: View {
    var d: Device
    var now: Date

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(d.kind == .ipad ? "ЭТОТ IPAD" : "ЭТОТ IPHONE").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.sec)
                Text(d.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(d.level.map(String.init) ?? "—").font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(.white).monospacedDigit()
                    if d.level != nil {
                        Text("%").font(.system(size: 20, weight: .semibold)).foregroundStyle(T.sec)
                    }
                }
                Label(status, systemImage: d.charging ? "bolt.fill" : "battery.75percent")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(T.sec)
            }
            Spacer()
            DeviceRing(d: Device(id: "hero", name: "", kind: d.kind, level: d.level, updated: now),
                       diameter: 96, width: 10, symbolSize: 36, now: now)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
    }

    private var status: String {
        let ago = "обновлено " + Ago.text(d.updated, now: now)
        if d.level == nil { return "iOS не сообщает заряд" }
        if d.power == "Заряжен" { return "Заряжен · " + ago }
        return (d.charging ? "Заряжается · " : "От батареи · ") + ago
    }
}

struct Tile: View {
    var d: Device
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                IconBubble(d: d, size: 32, now: now)
                Spacer()
                if d.charging {
                    Image(systemName: "bolt.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(T.green)
                }
                Text(pctText(d)).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(d.textColor(now))
            }
            Spacer(minLength: 8)
            Text(d.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            Text(d.note(now)).font(.system(size: 11.5)).foregroundStyle(d.isStale(now) ? T.muted : T.sec)
                .lineLimit(1).padding(.top, 2)
            Bar(pct: d.shownLevel, color: d.color(now)).padding(.top, 10)
        }
        .padding(14)
        .frame(height: 112)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
    }
}

/// AirPods: each bud and the case.
struct BudsTile: View {
    var d: Device
    var now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBubble(d: d, size: 32, now: now)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                    Text(d.note(now)).font(.system(size: 11.5)).foregroundStyle(T.sec)
                }
            }
            HStack {
                ForEach(Array(d.parts.enumerated()), id: \.offset) { i, p in
                    if i > 0 { Spacer() }
                    part(p)
                }
            }
            .padding(.horizontal, 8)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
    }

    private func part(_ p: Part) -> some View {
        let c = d.isStale(now) ? T.level(p.level).opacity(0.5) : T.level(p.level)
        return HStack(spacing: 8) {
            Ring(pct: p.level, color: c, width: 3.5) {
                Image(systemName: p.kind.symbol(pro: d.kind == .airpodsPro))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(p.level)%").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                Text(p.kind.title).font(.system(size: 11)).foregroundStyle(T.sec)
            }
        }
    }
}

struct EmptyOthers: View {
    var connected: Bool
    @State private var account = GoogleAccount.shared
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: connected ? "laptopcomputer.and.iphone" : "arrow.triangle.2.circlepath")
                .font(.system(size: 22, weight: .medium)).foregroundStyle(T.green)
            Text(connected ? "Других устройств пока нет" : "Подключите Google Drive")
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            Text(connected ? "Поставьте приложение на Mac или iPad и войдите в тот же аккаунт."
                 : "Так \(ThisPhone.genericName) увидит Mac, \(ThisPhone.kind == .ipad ? "iPhone" : "iPad"), AirPods и мышь.")
                .font(.system(size: 12.5)).foregroundStyle(T.sec)
            if !connected {
                Button {
                    Task {
                        do {
                            if try await account.connect() { await AppModel.shared.refresh(force: true) }
                        } catch { self.error = error.localizedDescription }
                    }
                } label: {
                    Text(account.isAuthorizing ? "Вход…" : "Подключить")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(T.onGreen)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(Capsule().fill(T.green))
                }
                .padding(.top, 2)
            }
            if let error { Text(error).font(.system(size: 12)).foregroundStyle(T.orange) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    var url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
