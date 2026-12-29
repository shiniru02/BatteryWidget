import Foundation
import Security

/// Where the app and its widgets keep their files: on iPhone and iPad every
/// app group and keychain group this process is signed with; on a Mac the
/// app's own folder.
///
/// Installed through GBox and the like, the app and the widgets are signed
/// anew: groups may be renamed, dropped, or given to one of them only, and
/// there may be no profile to read them from. So the groups are read from
/// the signature itself, every write goes to each one that works, and a
/// read takes the newest copy found in any of them: whatever group the two
/// still share carries the data.
enum Shared {
    static let group = "group.io.github.shiniru02.batterywidget"

    #if os(iOS)
    /// Working app group folders: ours first.
    private static let groupFolders: [URL] = {
        let fm = FileManager.default
        var out: [URL] = []
        for id in Signature.appGroups {
            guard let u = fm.containerURL(forSecurityApplicationGroupIdentifier: id) else { continue }
            // A container is given for any name on some systems: it must take a file.
            let probe = u.appendingPathComponent(".probe")
            if (try? Data().write(to: probe)) != nil { try? fm.removeItem(at: probe); out.append(u) }
        }
        return out
    }()

    /// Working keychain groups.
    static let vaults: [Vault] = Vault.all()
    #endif

    private static let ownFolder: URL = {
        let u = URL.applicationSupportDirectory.appendingPathComponent("BatteryWidget", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()

    private static var folders: [URL] {
        #if os(iOS)
        return groupFolders.isEmpty ? [ownFolder] : groupFolders
        #else
        return [ownFolder]
        #endif
    }

    static let defaults = SharedSettings()

    static func readData(_ name: String) -> Data? {
        var best: (Date, Data)?
        let fm = FileManager.default
        for f in folders {
            let u = f.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: u) else { continue }
            let at = (try? fm.attributesOfItem(atPath: u.path)[.modificationDate] as? Date) ?? .distantPast
            if best == nil || at > best!.0 { best = (at, data) }
        }
        #if os(iOS)
        if let (at, data) = Vault.newest(name), best == nil || at > best!.0 { best = (at, data) }
        #endif
        return best?.1
    }

    static func writeData(_ data: Data?, _ name: String) {
        for f in folders {
            let u = f.appendingPathComponent(name)
            guard let data else { try? FileManager.default.removeItem(at: u); continue }
            #if os(iOS)
            // The widgets read it while the phone is locked.
            try? data.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try? data.write(to: u, options: .atomic)
            #endif
        }
        #if os(iOS)
        if data == nil { Vault.deleteEverywhere(name) }
        for v in vaults { v.write(data, name) }
        #endif
    }

    static func read<V: Decodable>(_ type: V.Type, _ name: String) -> V? {
        readData(name).flatMap { try? JSONDecoder.iso.decode(type, from: $0) }
    }

    static func write<V: Encodable>(_ value: V?, _ name: String) {
        writeData(value.flatMap { try? JSONEncoder.iso.encode($0) }, name)
    }

    /// What this process can reach, for Settings and the empty widget:
    /// «группы 1 · ключи 2» and the names.
    static var summary: String {
        #if os(iOS)
        let g = groupFolders.count
        let k = vaults.map(\.accessGroup)
        return "группы \(g) · ключи \(k.count): " + k.map(Signature.short).joined(separator: ", ")
        #else
        return "Mac"
        #endif
    }
}

/// The settings, one property list for the app and its widgets.
final class SharedSettings: @unchecked Sendable {
    private static let item = "settings.plist"
    private static let keys = ["deviceID", "interval", "name", "showSelf", "order", "hidden", "notifyLow",
                               "threshold", "notified", "beta", "menuBarDevice", "closedUpdate"]

    private func all() -> [String: Any] {
        var a: [String: Any] = [:]
        if let data = Shared.readData(Self.item),
           let p = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] { a = p }
        // Before 0.3 they were in UserDefaults: a key missing here is taken
        // from there (the widgets may have saved the list before the app).
        var added = false
        for k in Self.keys where a[k] == nil && k != "deviceID" {
            if let v = Self.legacy(k) { a[k] = v; added = true }
        }
        if added { save(a) }
        return a
    }

    /// A value as 0.1–0.2 kept it.
    static func legacy(_ k: String) -> Any? {
        for d in [UserDefaults(suiteName: Shared.group), UserDefaults.standard].compactMap({ $0 }) {
            if let v = d.object(forKey: k) { return v }
        }
        return nil
    }

    private func save(_ a: [String: Any]) {
        Shared.writeData(try? PropertyListSerialization.data(fromPropertyList: a, format: .binary, options: 0), Self.item)
    }

    func object(forKey k: String) -> Any? { all()[k] }

    func set(_ value: Any?, forKey k: String) {
        var a = all()
        a[k] = value
        save(a)
    }

    func removeObject(forKey k: String) { set(nil, forKey: k) }
    func string(forKey k: String) -> String? { object(forKey: k) as? String }
    func stringArray(forKey k: String) -> [String]? { object(forKey: k) as? [String] }
    func bool(forKey k: String) -> Bool { object(forKey: k) as? Bool ?? false }
}

#if os(iOS)
/// The groups this process is signed with: read from its own signature
/// (GBox may leave no profile), else from the profile, plus ours.
enum Signature {
    static let entitlements: [String: Any] = {
        typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
        typealias Copy = @convention(c) (CFTypeRef, CFString, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFTypeRef>?
        var out: [String: Any] = [:]
        let h = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        if let c = dlsym(h, "SecTaskCreateFromSelf"), let v = dlsym(h, "SecTaskCopyValueForEntitlement") {
            let create = unsafeBitCast(c, to: Create.self)
            let copy = unsafeBitCast(v, to: Copy.self)
            if let task = create(nil)?.takeRetainedValue() {
                for k in ["com.apple.security.application-groups", "keychain-access-groups", "application-identifier"] {
                    out[k] = copy(task, k as CFString, nil)?.takeRetainedValue()
                }
            }
        }
        for (k, v) in Profile.entitlements ?? [:] where out[k] == nil { out[k] = v }
        return out
    }()

    static var appGroups: [String] {
        var list = [Shared.group]
        for g in entitlements["com.apple.security.application-groups"] as? [String] ?? [] where !list.contains(g) { list.append(g) }
        return list
    }

    static var keychainGroups: [String] { entitlements["keychain-access-groups"] as? [String] ?? [] }

    /// «ABCDE12345.*» → «ABCDE.*», a long name → its end.
    static func short(_ s: String) -> String {
        let parts = s.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0].count == 10 else { return s.count > 24 ? "…" + s.suffix(22) : s }
        let rest = parts[1].count > 18 ? "…" + parts[1].suffix(16) : parts[1]
        return parts[0].prefix(4) + "." + rest
    }
}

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

/// Small files in one keychain group.
struct Vault: Sendable {
    let accessGroup: String
    private static let service = "io.github.shiniru02.batterywidget.shared"

    /// Every group that takes a test item: the default one (where an item
    /// goes without a group), those in the signature as they are (a team
    /// wildcard «TEAM.*» too) and made from it, and the app groups.
    static func all() -> [Vault] {
        var names: [String] = []
        if let d = defaultGroup() { names.append(d) }
        for g in Signature.keychainGroups {
            names.append(g)
            if g.hasSuffix("*") { names.append(String(g.dropLast()) + service) }
        }
        names += Signature.appGroups
        var out: [Vault] = []
        for n in names where !out.contains(where: { $0.accessGroup == n }) {
            let v = Vault(accessGroup: n)
            if v.works() { out.append(v) }
        }
        return out
    }

    /// The group an item without one goes to.
    private static func defaultGroup() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: ".default", kSecValueData as String: Data(),
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
                                kSecReturnAttributes as String: true]
        var out: CFTypeRef?
        var status = SecItemAdd(q as CFDictionary, &out)
        if status == errSecDuplicateItem {
            var f: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: ".default"]
            SecItemDelete(f as CFDictionary)
            f = q
            status = SecItemAdd(f as CFDictionary, &out)
        }
        guard status == errSecSuccess else { return nil }
        return (out as? [String: Any])?[kSecAttrAccessGroup as String] as? String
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

    /// The newest copy in any group this process can read, the other
    /// side's groups included.
    static func newest(_ name: String) -> (Date, Data)? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: name, kSecMatchLimit as String: kSecMatchLimitAll,
                                kSecReturnAttributes as String: true, kSecReturnData as String: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let items = out as? [[String: Any]] else { return nil }
        return items.compactMap { i -> (Date, Data)? in
            guard let d = i[kSecValueData as String] as? Data else { return nil }
            return ((i[kSecAttrModificationDate as String] as? Date) ?? .distantPast, d)
        }.max { $0.0 < $1.0 }
    }

    static func deleteEverywhere(_ name: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: name]
        SecItemDelete(q as CFDictionary)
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

    /// This device's own id on Drive: made once, kept. The app's own first
    /// id (kept where 0.1–0.2 kept the settings) wins over one made later,
    /// which 0.3 could make anew; the other is remembered as former.
    static var deviceID: String {
        let now = d.string(forKey: "deviceID")
        #if os(iOS)
        let inApp = !Bundle.main.bundlePath.hasSuffix(".appex")
        #else
        let inApp = true
        #endif
        if inApp, let first = SharedSettings.legacy("deviceID") as? String, first != now {
            if let now { formerIDs = Array(Set(formerIDs + [now])).sorted() }
            d.set(first, forKey: "deviceID")
            return first
        }
        if let now { return now }
        let id = UUID().uuidString.lowercased()
        d.set(id, forKey: "deviceID")
        return id
    }

    /// The name was asked once already.
    static var askedName: Bool {
        get { d.bool(forKey: "askedName") }
        set { d.set(newValue, forKey: "askedName") }
    }

    static var formerIDs: [String] {
        get { d.stringArray(forKey: "formerIDs") ?? [] }
        set { d.set(newValue, forKey: "formerIDs") }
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
