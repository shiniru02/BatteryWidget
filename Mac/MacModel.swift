import AppKit
import Observation
import ServiceManagement
import SwiftUI

@main
struct BatteryWidgetMacApp: App {
    @State private var model = MacModel.shared

    init() {
        if let i = CommandLine.arguments.firstIndex(of: "-render"), i + 1 < CommandLine.arguments.count {
            MenuRender.write(to: CommandLine.arguments[i + 1])
            exit(0)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView().environment(model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            MacSettingsView().environment(model).preferredColorScheme(.dark).tint(T.green)
        }
    }
}

struct MenuBarLabel: View {
    var model: MacModel
    var body: some View {
        if let d = model.menuBarDevice {
            Label {
                Text(pctText(d))
            } icon: {
                Image(systemName: d.symbol)
            }
            .labelStyle(.titleAndIcon)
        } else {
            Image(systemName: "battery.75percent")
        }
    }
}

@MainActor
@Observable
final class MacModel {
    static let shared = MacModel()

    private(set) var snapshot = SnapshotStore.load()
    private(set) var isRefreshing = false
    private(set) var release: Release?
    var updateStatus: String?
    var message: String?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var local: Timer?
    @ObservationIgnored private var checkedAt: Date?

    private init() {
        if Demo.isOn {
            snapshot = Demo.snapshot(host: .laptop)
            SnapshotStore.save(snapshot)
            if CommandLine.arguments.contains("-demoUpdate") { release = Release(version: "0.2", summary: "Новые виджеты и исправления") }
        } else if snapshot.demo {
            snapshot = Snapshot()
            SnapshotStore.save(snapshot)
        }
        if !snapshot.demo { BudsScanner.shared.start() }
        schedule()
        Task { await refresh() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in await MacModel.shared.refresh() }
        }
        if Prefs.notifyLow { Task { await LowBattery.askPermission() } }
    }

    var own: Device? { snapshot.ownDevice }
    var bluetooth: [Device] {
        let hidden = Prefs.hidden
        return (snapshot.own?.accessories ?? []).filter { !hidden.contains($0.id) }
    }
    var others: [Device] {
        let mine = Set((snapshot.own?.all ?? []).map(\.id))
        return Prefs.arranged(snapshot.devices(), ownID: nil).filter { !mine.contains($0.id) }
    }
    var allDevices: [Device] { snapshot.devices() }

    /// What the menu bar shows: the lowest level, this Mac, or a chosen device.
    var menuBarDevice: Device? {
        let all = snapshot.devices().filter { $0.level != nil && !Prefs.hidden.contains($0.id) }
        switch Prefs.menuBarDevice {
        case "lowest": return all.filter { !$0.isStale() }.min { ($0.level ?? 0) < ($1.level ?? 0) } ?? own
        case "self": return own
        case let id: return all.first { $0.id == id } ?? own
        }
    }

    var offered: Release? {
        guard let release, Releases.isNewer(release.version, than: Releases.current) else { return nil }
        return release
    }

    /// Drive every «Обновлять каждые»; the Mac's own battery every minute.
    func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: TimeInterval(Prefs.interval * 60), repeats: true) { _ in
            Task { @MainActor in await MacModel.shared.refresh() }
        }
        local?.invalidate()
        local = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            Task { @MainActor in MacModel.shared.readLocal() }
        }
    }

    private func readLocal() {
        guard !snapshot.demo, var own = snapshot.own else { return }
        own.host = MacSensors.host()
        snapshot.own = own
        SnapshotStore.save(snapshot)
        // AirPods heard nearby: shown at once, and sent when new ones appear.
        let before = Set(own.accessories.map(\.id))
        Task {
            let found = await Task.detached(priority: .utility) { MacSensors.bluetooth(via: own.host.name) }.value
            guard var now = self.snapshot.own else { return }
            now.accessories = found
            self.snapshot.own = now
            SnapshotStore.save(self.snapshot)
            if !Set(found.map(\.id)).subtracting(before).isEmpty { await self.refresh() }
        }
    }

    func refresh() async {
        guard !snapshot.demo, !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let report = await Task.detached(priority: .utility) { () -> Report in
            let host = MacSensors.host()
            return Report(host: host, accessories: MacSensors.bluetooth(via: host.name), app: Releases.current, formerIDs: Prefs.formerIDs)
        }.value
        GoogleAccount.shared.reload()
        snapshot = await Refresher.refresh(own: report)
        await checkUpdate()
    }

    func reloadSnapshot() { snapshot = SnapshotStore.load() }

    func checkUpdate(force: Bool = false) async {
        if snapshot.demo { return }
        if !force, let checkedAt, Date().timeIntervalSince(checkedAt) < 3600 { return }
        do {
            release = try await Releases.newest(beta: Prefs.beta)
            checkedAt = Date()
            if force {
                if let r = offered { askInstall(r) } else { message = "У вас последняя версия \(Releases.current)" }
            }
        } catch {
            if force { message = error.localizedDescription }
            log("Обновление: \(error.localizedDescription)")
        }
    }

    private func askInstall(_ r: Release) {
        let a = NSAlert()
        a.messageText = "Доступна версия \(r.title)"
        a.informativeText = r.summary + "\nУ вас \(Releases.current)."
        a.addButton(withTitle: "Установить")
        a.addButton(withTitle: "Позже")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { installUpdate() }
    }

    func installUpdate() {
        guard let r = offered else { return }
        MacUpdater.install(r) { [weak self] status in self?.updateStatus = status }
    }

    // MARK: Login item

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch { message = "Не получилось: \(error.localizedDescription)" }
        }
    }
}
