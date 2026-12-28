import Foundation

/// The folder and settings the app and its widgets share (the app group on
/// iPhone and iPad; the app's own folder on a Mac).
enum Shared {
    static let group = "group.io.github.shiniru02.batterywidget"

    static let folder: URL = {
        #if os(iOS)
        if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) { return u }
        #endif
        let u = URL.applicationSupportDirectory.appendingPathComponent("BatteryWidget", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    static let defaults: UserDefaults = {
        #if os(iOS)
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil,
           let d = UserDefaults(suiteName: group) { return d }
        #endif
        return .standard
    }()

    static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    static func read<V: Decodable>(_ type: V.Type, _ name: String) -> V? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder.iso.decode(type, from: data)
    }

    static func write<V: Encodable>(_ value: V?, _ name: String) {
        let u = url(name)
        guard let value else { try? FileManager.default.removeItem(at: u); return }
        guard let data = try? JSONEncoder.iso.encode(value) else { return }
        #if os(iOS)
        // The widgets read it while the phone is locked.
        try? data.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: u, options: .atomic)
        #endif
    }
}

extension JSONEncoder {
    static let iso: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
}

extension JSONDecoder {
    static let iso: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

/// The settings (Настройки), one set for the app and its widgets.
enum Prefs {
    private static var d: UserDefaults { Shared.defaults }

    /// This device's own id on Drive: made once, kept.
    static var deviceID: String {
        if let id = d.string(forKey: "deviceID") { return id }
        let id = UUID().uuidString.lowercased()
        d.set(id, forKey: "deviceID")
        return id
    }

    /// Минуты между обновлениями.
    static var interval: Int {
        get { d.object(forKey: "interval") as? Int ?? 15 }
        set { d.set(newValue, forKey: "interval") }
    }
    static let intervals = [5, 15, 30, 60]

    /// The name the user gave this device; nil: the default.
    static var name: String? {
        get { d.string(forKey: "name").flatMap { $0.isEmpty ? nil : $0 } }
        set { d.set(newValue, forKey: "name") }
    }

    static var showSelf: Bool {
        get { d.object(forKey: "showSelf") as? Bool ?? true }
        set { d.set(newValue, forKey: "showSelf") }
    }

    /// The order of devices in the widgets: ids, the rest after them.
    static var order: [String] {
        get { d.stringArray(forKey: "order") ?? [] }
        set { d.set(newValue, forKey: "order") }
    }

    static var hidden: Set<String> {
        get { Set(d.stringArray(forKey: "hidden") ?? []) }
        set { d.set(Array(newValue).sorted(), forKey: "hidden") }
    }

    static var notifyLow: Bool {
        get { d.object(forKey: "notifyLow") as? Bool ?? true }
        set { d.set(newValue, forKey: "notifyLow") }
    }

    static var threshold: Int {
        get { d.object(forKey: "threshold") as? Int ?? 20 }
        set { d.set(newValue, forKey: "threshold") }
    }
    static let thresholds = [10, 15, 20, 30, 50]

    /// Devices already told about: a new note only after they charge again.
    static var notified: Set<String> {
        get { Set(d.stringArray(forKey: "notified") ?? []) }
        set { d.set(Array(newValue).sorted(), forKey: "notified") }
    }

    static var beta: Bool {
        get { d.bool(forKey: "beta") }
        set { d.set(newValue, forKey: "beta") }
    }

    /// The Mac's menu bar: «lowest» or a device id.
    static var menuBarDevice: String {
        get { d.string(forKey: "menuBarDevice") ?? "lowest" }
        set { d.set(newValue, forKey: "menuBarDevice") }
    }

    /// Devices in the widgets' order, without the hidden ones.
    static func arranged(_ list: [Device], ownID: String?) -> [Device] {
        let hidden = hidden
        let order = order
        let shown = list.filter { !hidden.contains($0.id) && ($0.id != ownID || showSelf) }
        return shown.enumerated().sorted { a, b in
            let ia = order.firstIndex(of: a.element.id) ?? Int.max
            let ib = order.firstIndex(of: b.element.id) ?? Int.max
            return ia != ib ? ia < ib : a.offset < b.offset
        }.map(\.element)
    }
}

enum SnapshotStore {
    static let file = "snapshot.json"

    static func load() -> Snapshot { Shared.read(Snapshot.self, file) ?? Snapshot() }
    static func save(_ s: Snapshot) { Shared.write(s, file) }
}

/// Short lines for the log (Console.app: subsystem io.github.shiniru02.batterywidget).
func log(_ s: String) {
    #if DEBUG
    print("[BatteryWidget] \(s)")
    #endif
    NSLog("[BatteryWidget] %@", s)
}
