import SwiftUI

/// «Настройки» (mockups/app.png, right).
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var account = GoogleAccount.shared
    @State private var interval = Prefs.interval
    @State private var name = Prefs.name ?? ThisPhone.defaultName
    @State private var showSelf = Prefs.showSelf
    @State private var notifyLow = Prefs.notifyLow
    @State private var threshold = Prefs.threshold
    @State private var beta = Prefs.beta
    @State private var hiddenCount = Prefs.hidden.count
    @State private var askSignOut = false
    @State private var error: String?
    @State private var file: URL?

    /// Whether the widgets see the sign-in: their last round.
    private var widgetsText: (String, Bool) {
        if model.snapshot.demo { return ("видят всё", true) }
        guard let b = WidgetBeat.load() else { return ("нет ответа", false) }
        let time = b.at.formatted(date: .omitted, time: .shortened)
        if account.isConnected && !b.signedIn { return ("не видят вход · \(time)", false) }
        if b.error != nil { return ("ошибка · \(time)", false) }
        return ("\(time) · других: \(b.others)", account.isConnected)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Настройки").font(.system(size: 30, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 4)
                group("СИНХРОНИЗАЦИЯ") {
                    Button(action: googleTapped) {
                        Row(title: "Google Drive") {
                            Value(googleText, green: account.isConnected || model.snapshot.demo)
                        }
                    }
                    Sep()
                    NavigationLink {
                        Choice(title: "Обновлять каждые", options: Prefs.intervals, selection: $interval) { "\($0) мин" }
                    } label: {
                        Row(title: "Обновлять каждые") { Value("\(interval) мин"); Chevron() }
                    }
                    Sep()
                    Row(title: "Виджеты") { Value(widgetsText.0, green: widgetsText.1) }
                    if !widgetsText.1 && !model.snapshot.demo {
                        // What the app reaches; the empty widget shows its own.
                        Text(Shared.summary).font(.system(size: 11)).foregroundStyle(T.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16).padding(.bottom, 10).padding(.top, -4)
                    }
                }
                group("ЭТО УСТРОЙСТВО") {
                    NavigationLink { NameEditor(name: $name) } label: {
                        Row(title: "Название") { Value(name); Chevron() }
                    }
                    Sep()
                    Row(title: "Показывать в виджете") { Toggle("", isOn: $showSelf).labelsHidden() }
                }
                group("ВИДЖЕТ") {
                    NavigationLink { OrderEditor() } label: { Row(title: "Порядок устройств") { Chevron() } }
                    Sep()
                    NavigationLink { HiddenEditor(count: $hiddenCount) } label: {
                        Row(title: "Скрытые") { Value(hiddenCount == 0 ? "нет" : "\(hiddenCount)"); Chevron() }
                    }
                }
                group("УВЕДОМЛЕНИЯ") {
                    Row(title: "Низкий заряд у других") { Toggle("", isOn: $notifyLow).labelsHidden() }
                    Sep()
                    NavigationLink {
                        Choice(title: "Порог", options: Prefs.thresholds, selection: $threshold) { "\($0)%" }
                    } label: {
                        Row(title: "Порог") { Value("\(threshold)%"); Chevron() }
                    }
                }
                group("ОБНОВЛЕНИЯ") {
                    Row(title: "Версия") { Value("\(Releases.current) (\(Releases.build))") }
                    Sep()
                    Row(title: "Получать бета-обновления") { Toggle("", isOn: $beta).labelsHidden() }
                    Sep()
                    if let r = model.offered {
                        Button { install(r) } label: {
                            Row(title: "Установить \(r.title)", action: true) {
                                if model.downloading != nil { ProgressView() } else { Value("") }
                            }
                        }
                        .disabled(model.downloading != nil)
                    } else {
                        Button { Task { await model.checkUpdate(force: true) } } label: {
                            Row(title: "Проверить обновления", action: true) { EmptyView() }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(T.bg, for: .navigationBar)
        .toggleStyle(SwitchToggleStyle(tint: T.green))
        .onChange(of: interval) { _, v in Prefs.interval = v; Background.schedule(); Refresher.reloadWidgets() }
        .onChange(of: showSelf) { _, v in Prefs.showSelf = v; Refresher.reloadWidgets() }
        .onChange(of: notifyLow) { _, v in
            Prefs.notifyLow = v
            if v { Task { await LowBattery.askPermission() } }
        }
        .onChange(of: threshold) { _, v in Prefs.threshold = v; Prefs.notified = [] }
        .onChange(of: beta) { _, v in Prefs.beta = v; Task { await model.checkUpdate(force: true) } }
        .confirmationDialog("Отключить Google Drive?", isPresented: $askSignOut, titleVisibility: .visible) {
            Button("Отключить", role: .destructive) {
                Task { await account.disconnect(); model.reloadSnapshot(); Refresher.reloadWidgets() }
            }
        } message: { Text("Другие устройства перестанут видеть это") }
        .alert("Не получилось", isPresented: .constant(error != nil)) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        .alert(model.message ?? "", isPresented: .constant(model.message != nil)) {
            Button("OK") { model.message = nil }
        }
        .alert("Доступна версия \(model.found?.title ?? "")", isPresented: .constant(model.found != nil)) {
            Button("Скачать и установить") { if let r = model.found { model.found = nil; install(r) } }
            Button("Позже", role: .cancel) { model.found = nil }
        } message: {
            Text("\(model.found?.summary ?? "")\nУ вас \(Releases.current). Файл откроется в меню «Поделиться» — выберите GBox.")
        }
        .sheet(item: $file) { ShareSheet(url: $0) }
        .task {
            if Prefs.notifyLow { await LowBattery.askPermission() }
        }
    }

    /// Downloads the .ipa and opens the share sheet straight away (GBox installs it).
    private func install(_ r: Release) {
        Task {
            do { file = try await model.download() } catch { self.error = error.localizedDescription }
        }
    }

    private var googleText: String {
        if account.isAuthorizing { return "Вход…" }
        if account.isConnected || model.snapshot.demo { return "Подключено" }
        return account.isSetUp ? "Подключить" : "Не настроено"
    }

    private func googleTapped() {
        if account.isConnected { askSignOut = true; return }
        Task {
            do {
                if try await account.connect() { await model.refresh(force: true) }
            } catch { self.error = error.localizedDescription }
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(T.sec).padding(.leading, 16)
            VStack(spacing: 0) { rows() }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.card))
        }
    }
}

// MARK: - Rows

struct Row<A: View>: View {
    var title: String
    var action = false
    @ViewBuilder var accessory: () -> A

    var body: some View {
        HStack {
            Text(title).font(.system(size: 15, weight: action ? .medium : .regular))
                .foregroundStyle(action ? T.green : .white)
            Spacer()
            accessory()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct Value: View {
    var text: String
    var green = false
    init(_ text: String, green: Bool = false) { self.text = text; self.green = green }
    var body: some View { Text(text).font(.system(size: 15)).foregroundStyle(green ? T.green : T.sec) }
}

struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted)
    }
}

struct Sep: View {
    var body: some View { Rectangle().fill(T.sep).frame(height: 0.5).padding(.leading, 16) }
}

// MARK: - Pages

struct Choice<V: Hashable>: View {
    var title: String
    var options: [V]
    @Binding var selection: V
    var text: (V) -> String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List(options, id: \.self) { o in
            Button {
                selection = o
                dismiss()
            } label: {
                HStack {
                    Text(text(o)).foregroundStyle(.white)
                    Spacer()
                    if o == selection { Image(systemName: "checkmark").foregroundStyle(T.green) }
                }
            }
            .listRowBackground(T.card)
        }
        .scrollContentBackground(.hidden)
        .background(T.bg)
        .navigationTitle(title)
    }
}

struct NameEditor: View {
    @Binding var name: String
    @State private var text = ""

    var body: some View {
        List {
            Section {
                TextField(ThisPhone.defaultName, text: $text)
                    .submitLabel(.done)
                    .listRowBackground(T.card)
            } footer: {
                Text("Так это устройство подписано в виджетах и на других устройствах.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(T.bg)
        .navigationTitle("Название")
        .onAppear { text = Prefs.name ?? "" }
        .onDisappear {
            let t = text.trimmingCharacters(in: .whitespaces)
            Prefs.name = t.isEmpty ? nil : t
            name = Prefs.name ?? ThisPhone.defaultName
            AppModel.shared.settingsChanged()
        }
    }
}

struct OrderEditor: View {
    @Environment(AppModel.self) private var model
    @State private var list: [Device] = []

    var body: some View {
        List {
            Section {
                ForEach(list) { d in
                    Label(d.title, systemImage: d.symbol).foregroundStyle(.white).listRowBackground(T.card)
                }
                .onMove { from, to in
                    list.move(fromOffsets: from, toOffset: to)
                    Prefs.order = list.map(\.id)
                    model.reloadSnapshot()
                    Refresher.reloadWidgets()
                }
            } footer: {
                Text("Первые четыре видны в маленьком и среднем виджетах.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(T.bg)
        .navigationTitle("Порядок")
        .onAppear {
            let hidden = Prefs.hidden
            list = Prefs.arranged(model.allDevices, ownID: nil).filter { !hidden.contains($0.id) }
        }
    }
}

struct HiddenEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var count: Int
    @State private var hidden = Prefs.hidden

    var body: some View {
        List {
            Section {
                ForEach(model.allDevices) { d in
                    Toggle(isOn: Binding(get: { !hidden.contains(d.id) }, set: { on in
                        if on { hidden.remove(d.id) } else { hidden.insert(d.id) }
                        Prefs.hidden = hidden
                        count = hidden.count
                        model.reloadSnapshot()
                        Refresher.reloadWidgets()
                    })) {
                        Label(d.title, systemImage: d.symbol).foregroundStyle(.white)
                    }
                    .listRowBackground(T.card)
                }
            } footer: {
                Text("Выключенные не видны в виджетах и в списке.")
            }
        }
        .toggleStyle(SwitchToggleStyle(tint: T.green))
        .scrollContentBackground(.hidden)
        .background(T.bg)
        .navigationTitle("Скрытые")
    }
}
