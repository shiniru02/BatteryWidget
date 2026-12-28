import Foundation
import Security

/// The folder and settings the app and its widgets share (the app group on
/// iPhone and iPad; the app's own folder on a Mac).
///
/// Installed through GBox and the like, the app is signed anew: the group
/// may be renamed (its new name is in the profile installed with the app)
/// or missing. Without a group the app and the widgets keep their files in
/// the keychain group they share; without that too, each keeps its own,
/// and the widgets cannot see the sign-in («Связь с виджетами» in Settings).
enum Shared {
    static let group = "group.io.github.shiniru02.batterywidget"

    /// How the app and the widgets reach each other here.
    enum Link: String { case group, keychain, none, mac }

    private static let groupFolder: URL? = {
        #if os(iOS)
        let fm = FileManager.default
        for id in groupCandidates() {
            guard let u = fm.containerURL(forSecurityApplicationGroupIdentifier: id) else { continue }
            // A container is given for any name on some systems: it must take a file.
            let probe = u.appendingPathComponent(".probe")
            if (try? Data().write(to: probe)) != nil { try? fm.removeItem(at: probe); return u }
        }
        #endif
        return nil
    }()

    #if os(iOS)
    private static let vault: Vault? = groupFolder == nil ? Vault.find() : nil
    #endif

    static var link: Link {
        #if os(iOS)
        if groupFolder != nil { return .group }
        return vault != nil ? .keychain : .none
        #else
        return .mac
        #endif
    }

    static let folder: URL = {
        if let groupFolder { return groupFolder }
        let u = URL.applicationSupportDirectory.appendingPathComponent("BatteryWidget", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    static let defaults: SharedSettings = {
        #if os(iOS)
        if groupFolder != nil, let d = UserDefaults(suiteName: group) { return SharedSettings(d) }
        if let vault { return SharedSettings(vault) }
        #endif
        return SharedSettings(.standard)
    }()

    static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }

    static func read<V: Decodable>(_ type: V.Type, _ name: String) -> V? {
        #if os(iOS)
        if let vault {
            guard let data = vault.read(name) else { return nil }
            return try? JSONDecoder.iso.decode(type, from: data)
        }
        #endif
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder.iso.decode(type, from: data)
    }

    static func write<V: Encodable>(_ value: V?, _ name: String) {
        #if os(iOS)
        if let vault {
            vault.write(value.flatMap { try? JSONEncoder.iso.encode($0) }, name)
            return
        }
        #endif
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

    #if os(iOS)
    /// Ours first, then the groups in the installed profile that start with
    /// ours (shortest first), then any other group there.
    private static func groupCandidates() -> [String] {
        let listed = Profile.entitlements?["com.apple.security.application-groups"] as? [String] ?? []
        var list = [group]
        list += listed.filter { $0.hasPrefix(group) && $0 != group }.sorted { $0.count < $1.count }
        list += listed.filter { !$0.hasPrefix(group) }
        return list
    }
    #endif
}

/// The settings store: UserDefaults, or a property list in the keychain
/// group when the app and the widgets share no folder.
final class SharedSettings: @unchecked Sendable {
    private let d: UserDefaults?
    #if os(iOS)
    private let vault: Vault?
    private static let item = "settings.plist"
    #endif

    init(_ d: UserDefaults) {
        self.d = d
        #if os(iOS)
        vault = nil
        #endif
    }

    #if os(iOS)
    init(_ v: Vault) { d = nil; vault = v }

    private func all() -> [String: Any] {
        guard let data = vault?.read(Self.item) else { return [:] }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] ?? [:]
    }
    #endif

    func object(forKey k: String) -> Any? {
        if let d { return d.object(forKey: k) }
        #if os(iOS)
        return all()[k]
        #else
        return nil
        #endif
    }

    func set(_ value: Any?, forKey k: String) {
        if let d { d.set(value, forKey: k); return }
        #if os(iOS)
        var a = all()
        a[k] = value
        vault?.write(try? PropertyListSerialization.data(fromPropertyList: a, format: .binary, options: 0), Self.item)
        #endif
    }

    func removeObject(forKey k: String) { set(nil, forKey: k) }
    func string(forKey k: String) -> String? { object(forKey: k) as? String }
    func stringArray(forKey k: String) -> [String]? { object(forKey: k) as? [String] }
    func bool(forKey k: String) -> Bool { object(forKey: k) as? Bool ?? false }
}

#if os(iOS)
/// The entitlements of the profile installed with this bundle.
enum Profile {
    static let entitlements: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex)
        else { return nil }
        let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil)
        return (plist as? [String: Any])?["Entitlements"] as? [String: Any]
    }()
}

/// Small files in a keychain group shared by the app and the widgets.
struct Vault: Sendable {
    let accessGroup: String
    private static let service = "io.github.shiniru02.batterywidget.shared"

    /// A group from the profile that the widgets' profile has too: a team
    /// wildcard («TEAM.*») first. Tried with a test item before use.
    static func find() -> Vault? {
        let listed = Profile.entitlements?["keychain-access-groups"] as? [String] ?? []
        var names: [String] = []
        for g in listed where g.hasSuffix("*") { names.append(String(g.dropLast()) + "io.github.shiniru02.batterywidget.shared") }
        for g in listed where !g.hasSuffix("*") && g.hasSuffix("io.github.shiniru02.batterywidget") { names.append(g) }
        for name in names {
            let v = Vault(accessGroup: name)
            if v.works() { return v }
        }
        return nil
    }

    private func works() -> Bool {
        let probe = Data("ok".utf8)
        write(probe, ".probe")
        defer { write(nil, ".probe") }
        return read(".probe") == probe
    }

    private func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Self.service,
         kSecAttrAccount as String: name, kSecAttrAccessGroup as String: accessGroup]
    }

    func read(_ name: String) -> Data? {
        var q = query(name)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    func write(_ data: Data?, _ name: String) {
        let q = query(name)
        guard let data else { SecItemDelete(q as CFDictionary); return }
        let set: [String: Any] = [kSecValueData as String: data,
                                  kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        if SecItemUpdate(q as CFDictionary, set as CFDictionary) == errSecItemNotFound {
            SecItemAdd(q.merging(set) { $1 } as CFDictionary, nil)
        }
    }
}
#endif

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
    private static var d: SharedSettings { Shared.defaults }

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

/// The widgets' last round, as they left it for the app to show.
struct WidgetBeat: Codable, Sendable {
    static let file = "widget.json"
    var at: Date
    var signedIn: Bool
    var others: Int
    var error: String?

    static func load() -> WidgetBeat? { Shared.read(WidgetBeat.self, file) }
    static func save(_ s: Snapshot) {
        Shared.write(WidgetBeat(at: Date(), signedIn: Tokens.isConnected, others: s.others.count, error: s.syncError), file)
    }
}
