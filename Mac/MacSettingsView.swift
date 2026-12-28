import SwiftUI

/// Настройки on the Mac: the same groups as on iPhone.
struct MacSettingsView: View {
    @Environment(MacModel.self) private var model
    @State private var account = GoogleAccount.shared
    @State private var interval = Prefs.interval
    @State private var name = Prefs.name ?? ""
    @State private var menuBar = Prefs.menuBarDevice
    @State private var notifyLow = Prefs.notifyLow
    @State private var threshold = Prefs.threshold
    @State private var beta = Prefs.beta
    @State private var hidden = Prefs.hidden
    @State private var atLogin = false
    @State private var error: String?

    var body: some View {
        Form {
            Section("Синхронизация") {
                LabeledContent("Google Drive") {
                    if account.isConnected {
                        HStack {
                            Text("Подключено").foregroundStyle(T.green)
                            Button("Отключить") { Task { await account.disconnect(); model.reloadSnapshot() } }
                        }
                    } else {
                        Button(account.isAuthorizing ? "Вход…" : (account.isSetUp ? "Подключить" : "Не настроено")) {
                            Task {
                                do { if try await account.connect() { await model.refresh() } } catch { self.error = error.localizedDescription }
                            }
                        }
                        .disabled(account.isAuthorizing || !account.isSetUp)
                    }
                }
                Picker("Обновлять каждые", selection: $interval) {
                    ForEach(Prefs.intervals, id: \.self) { Text("\($0) мин").tag($0) }
                }
            }
            Section("Это устройство") {
                TextField("Название", text: $name, prompt: Text(MacSensors.kind == .laptop ? "MacBook" : "Mac"))
                Picker("В строке меню", selection: $menuBar) {
                    Text("Самый низкий заряд").tag("lowest")
                    Text("Этот Mac").tag("self")
                    ForEach(model.allDevices.filter { $0.id != model.own?.id }) { Text($0.title).tag($0.id) }
                }
                Toggle("Открывать при входе", isOn: $atLogin)
            }
            Section("Скрытые") {
                if model.allDevices.isEmpty { Text("Устройств пока нет").foregroundStyle(T.sec) }
                ForEach(model.allDevices) { d in
                    Toggle(isOn: Binding(get: { !hidden.contains(d.id) }, set: { on in
                        if on { hidden.remove(d.id) } else { hidden.insert(d.id) }
                        Prefs.hidden = hidden
                        model.reloadSnapshot()
                    })) { Label(d.title, systemImage: d.symbol) }
                }
            }
            Section("Уведомления") {
                Toggle("Низкий заряд у других", isOn: $notifyLow)
                Picker("Порог", selection: $threshold) {
                    ForEach(Prefs.thresholds, id: \.self) { Text("\($0)%").tag($0) }
                }
            }
            Section("Обновления") {
                LabeledContent("Версия", value: "\(Releases.current) (\(Releases.build))")
                Toggle("Получать бета-обновления", isOn: $beta)
                HStack {
                    Button("Проверить обновления") { Task { await model.checkUpdate(force: true) } }
                    if let r = model.offered {
                        Button("Установить \(r.version)") { model.installUpdate() }.disabled(model.updateStatus != nil)
                    }
                    if let s = model.updateStatus { Text(s).foregroundStyle(T.sec) }
                }
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .frame(width: 460, height: 560)
        .onAppear { atLogin = model.opensAtLogin }
        .onChange(of: interval) { _, v in Prefs.interval = v; model.schedule() }
        .onChange(of: name) { _, v in
            let t = v.trimmingCharacters(in: .whitespaces)
            Prefs.name = t.isEmpty ? nil : t
        }
        .onChange(of: menuBar) { _, v in Prefs.menuBarDevice = v; model.reloadSnapshot() }
        .onChange(of: atLogin) { _, v in if v != model.opensAtLogin { model.opensAtLogin = v } }
        .onChange(of: notifyLow) { _, v in Prefs.notifyLow = v; if v { Task { await LowBattery.askPermission() } } }
        .onChange(of: threshold) { _, v in Prefs.threshold = v; Prefs.notified = [] }
        .onChange(of: beta) { _, v in Prefs.beta = v; Task { await model.checkUpdate(force: true) } }
        .onDisappear { Task { await model.refresh() } }
        .alert("Не получилось", isPresented: .constant(error != nil)) { Button("OK") { error = nil } } message: { Text(error ?? "") }
        .alert(model.message ?? "", isPresented: .constant(model.message != nil)) { Button("OK") { model.message = nil } }
    }
}
