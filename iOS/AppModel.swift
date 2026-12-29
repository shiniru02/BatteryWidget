import BackgroundTasks
import Observation
import SwiftUI
import UIKit

@main
struct BatteryWidgetApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if ProcessInfo.processInfo.arguments.contains("-widgets") { WidgetGallery() } else { HomeView() }
            }
            .environment(model)
            .preferredColorScheme(.dark)
            .tint(T.green)
        }
        .onChange(of: phase) { _, p in
            if p == .active { Task { await model.refresh() } }
            if p == .background { Background.schedule() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Background.register()
        return true
    }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var snapshot = SnapshotStore.load()
    private(set) var isRefreshing = false
    private(set) var release: Release?
    /// 0…1 while the new version is coming.
    private(set) var downloading: Double?
    var message: String?
    /// Set by «Проверить обновления» when a newer version is out: asks to install it.
    var found: Release?
    /// The version whose card was closed («Скрыть до следующей версии»).
    private var closed = Shared.defaults.string(forKey: "closedUpdate")
    @ObservationIgnored private var lastRefresh: Date?
    @ObservationIgnored private var checkedAt: Date?

    private init() {
        if Demo.isOn {
            snapshot = Demo.snapshot(host: ThisPhone.kind)
            SnapshotStore.save(snapshot)
            Prefs.order = Demo.order
            Refresher.reloadWidgets()
            if ProcessInfo.processInfo.arguments.contains("-demoUpdate") {
                release = Release(version: "0.2", summary: "Новые виджеты и исправления")
            }
        } else if snapshot.demo {
            snapshot = Snapshot()
            SnapshotStore.save(snapshot)
        }
        let center = NotificationCenter.default
        UIDevice.current.isBatteryMonitoringEnabled = true
        for n in [UIDevice.batteryLevelDidChangeNotification, UIDevice.batteryStateDidChangeNotification] {
            center.addObserver(forName: n, object: nil, queue: .main) { _ in
                Task { @MainActor in await AppModel.shared.batteryChanged() }
            }
        }
    }

    var own: Device? { snapshot.ownDevice }
    var others: [Device] {
        let ownID = own?.id
        return Prefs.arranged(snapshot.devices(), ownID: nil).filter { $0.id != ownID }
    }
    var allDevices: [Device] { snapshot.devices() }

    /// The card over the devices: a newer version that was not closed.
    var offered: Release? {
        guard let release, Releases.isNewer(release.version, than: Releases.current),
              release.version != closed else { return nil }
        return release
    }

    func closeOffer() {
        closed = release?.version
        Shared.defaults.set(closed, forKey: "closedUpdate")
    }

    func refresh(force: Bool = false) async {
        guard !snapshot.demo else { return }
        if !force, let lastRefresh, Date().timeIntervalSince(lastRefresh) < 20 { return }
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        lastRefresh = Date()
        GoogleAccount.shared.reload()
        snapshot = await Refresher.refresh(own: ThisPhone.report() ?? ownWithoutBattery())
        Refresher.reloadWidgets()
        await checkUpdate()
    }

    /// The simulator has no battery: the device is still sent, without a level.
    private func ownWithoutBattery() -> Report? {
        guard snapshot.own == nil || snapshot.own?.host.level == nil else { return nil }
        return Report(host: Device(id: Prefs.deviceID, name: Prefs.name ?? ThisPhone.defaultName, model: ThisPhone.model,
                                   kind: ThisPhone.kind, level: nil, updated: Date()), app: Releases.current,
                      formerIDs: Prefs.formerIDs)
    }

    private func batteryChanged() async {
        guard !snapshot.demo, let r = ThisPhone.report() else { return }
        snapshot.own = r
        SnapshotStore.save(snapshot)
        Refresher.reloadWidgets()
        // Drive hears of it at most once in two minutes.
        if let lastRefresh, Date().timeIntervalSince(lastRefresh) < 120 { return }
        await refresh()
    }

    /// The name or «show in widget» changed: seen at once.
    func settingsChanged() {
        if !snapshot.demo, let r = ThisPhone.report() ?? ownWithoutBattery() {
            snapshot.own = r
        } else if var own = snapshot.own {
            own.host.name = Prefs.name ?? ThisPhone.defaultName
            snapshot.own = own
        }
        SnapshotStore.save(snapshot)
        Refresher.reloadWidgets()
    }

    func reloadSnapshot() { snapshot = SnapshotStore.load() }

    // MARK: Updates

    func checkUpdate(force: Bool = false) async {
        if snapshot.demo { return }
        if !force, let checkedAt, Date().timeIntervalSince(checkedAt) < 600 { return }
        do {
            release = try await Releases.newest(beta: Prefs.beta)
            checkedAt = Date()
            if force {
                if let r = release, Releases.isNewer(r.version, than: Releases.current) {
                    closed = nil
                    Shared.defaults.removeObject(forKey: "closedUpdate")
                    found = r
                } else {
                    message = "У вас последняя версия \(Releases.current)"
                }
            }
        } catch {
            if force { message = error.localizedDescription }
            log("Обновление: \(error.localizedDescription)")
        }
    }

    /// The new .ipa, in the app's folder, for the share sheet (GBox and the like).
    func download() async throws -> URL {
        guard let release else { throw DriveError(status: 0, message: "Нет новой версии") }
        downloading = 0
        defer { downloading = nil }
        let (temp, response) = try await URLSession.shared.download(for: URLRequest(url: release.url, timeoutInterval: 120))
        defer { try? FileManager.default.removeItem(at: temp) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw DriveError(status: 0, message: "Файл не скачался") }
        let data = try Data(contentsOf: temp)
        guard release.size == 0 || data.count == release.size else {
            throw DriveError(status: 0, message: "Файл скачался с ошибкой, попробуйте ещё раз")
        }
        let place = URL.documentsDirectory.appendingPathComponent(Release.fileName)
        try data.write(to: place, options: .atomic)
        return place
    }
}

/// iOS wakes the app now and then to send the battery and bring the others.
enum Background {
    static let id = "io.github.shiniru02.batterywidget.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
            schedule()
            let work = Task { @MainActor in
                _ = await Refresher.refresh(own: ThisPhone.report())
                Refresher.reloadWidgets()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: id)
        r.earliestBeginDate = Date(timeIntervalSinceNow: TimeInterval(Prefs.interval * 60))
        try? BGTaskScheduler.shared.submit(r)
    }
}
