import Foundation
import UserNotifications
#if canImport(WidgetKit)
import WidgetKit
#endif

/// One round: this device's fresh report, then Google Drive, then the
/// shared snapshot the app and the widgets show.
enum Refresher {
    static func refresh(own: Report?) async -> Snapshot {
        var s = SnapshotStore.load()
        if s.demo { return s }
        if let own { s.own = own }
        if Tokens.isConnected, let own = s.own {
            do {
                s.others = try await DriveSync.run(own: own)
                s.syncedAt = Date()
                s.syncError = nil
            } catch is CancellationError {
            } catch {
                s.syncError = error.localizedDescription
                log("Синхронизация: \(error.localizedDescription)")
            }
        } else if !Tokens.isConnected {
            s.syncError = nil
        }
        SnapshotStore.save(s)
        await LowBattery.check(s)
        return s
    }

    /// Tells the widgets that there is something new.
    static func reloadWidgets() {
        #if canImport(WidgetKit) && os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

/// «Низкий заряд у других»: one note when another device drops to the
/// threshold, the next only after it has charged above it again.
enum LowBattery {
    static func check(_ s: Snapshot) async {
        guard Prefs.notifyLow else { return }
        let ownID = s.own?.host.id
        let threshold = Prefs.threshold
        var notified = Prefs.notified
        let now = Date()
        var low: [Device] = []
        for d in s.devices(now: now) where d.id != ownID {
            guard let level = d.level, !d.isStale(now) else { continue }
            if level <= threshold, !d.charging {
                if !notified.contains(d.id) { low.append(d); notified.insert(d.id) }
            } else if level > threshold || d.charging {
                notified.remove(d.id)
            }
        }
        Prefs.notified = notified
        guard !low.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        for d in low {
            let c = UNMutableNotificationContent()
            c.title = "\(d.title): \(d.level ?? 0)%"
            c.body = "Пора зарядить"
            c.sound = .default
            try? await center.add(UNNotificationRequest(identifier: "low-\(d.id)", content: c, trigger: nil))
        }
    }

    static func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }
}
