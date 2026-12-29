#if os(iOS)
import UIKit

/// This iPhone or iPad: its battery as iOS tells it.
enum ThisPhone {
    static var kind: DeviceKind { UIDevice.current.userInterfaceIdiom == .pad ? .ipad : .iphone }
    static var genericName: String { kind == .ipad ? "iPad" : "iPhone" }
    /// The name from the system's settings where iOS gives it (it gives
    /// only «iPhone» or «iPad» to most apps), else that.
    @MainActor static var defaultName: String { UIDevice.current.name.isEmpty ? genericName : UIDevice.current.name }
    /// iOS did not say the name and the user has not given one.
    @MainActor static var needsName: Bool { Prefs.name == nil && Device.generic.contains(defaultName) }

    /// A fresh report, or nil where iOS does not say (the simulator).
    @MainActor
    static func report(now: Date = Date()) -> Report? {
        let dev = UIDevice.current
        dev.isBatteryMonitoringEnabled = true
        let raw = dev.batteryLevel
        guard raw >= 0 else { return nil }
        let level = Int((raw * 100).rounded())
        let charging = dev.batteryState == .charging || (dev.batteryState == .full)
        let host = Device(id: Prefs.deviceID, name: Prefs.name ?? defaultName, model: model, kind: kind,
                          level: level, charging: charging, updated: now,
                          power: dev.batteryState == .full ? "Заряжен" : nil)
        return Report(host: host, app: Releases.current, formerIDs: Prefs.formerIDs)
    }

    /// «iPhone 16 Pro Max» from the hardware's code; nil when unknown.
    static var model: String? {
        var code = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
        if code == nil {
            var info = utsname()
            uname(&info)
            code = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
        return code.flatMap { models[$0] }
    }

    private static let models: [String: String] = [
        "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max", "iPhone14,4": "iPhone 13 mini",
        "iPhone14,5": "iPhone 13", "iPhone14,6": "iPhone SE", "iPhone14,7": "iPhone 14", "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro", "iPhone15,3": "iPhone 14 Pro Max", "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus", "iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max",
        "iPhone17,1": "iPhone 16 Pro", "iPhone17,2": "iPhone 16 Pro Max", "iPhone17,3": "iPhone 16",
        "iPhone17,4": "iPhone 16 Plus", "iPhone17,5": "iPhone 16e",
        "iPad13,16": "iPad Air", "iPad13,17": "iPad Air", "iPad14,8": "iPad Air", "iPad14,9": "iPad Air",
        "iPad14,10": "iPad Air", "iPad14,11": "iPad Air", "iPad15,3": "iPad Air", "iPad15,4": "iPad Air",
        "iPad15,5": "iPad Air", "iPad15,6": "iPad Air",
        "iPad14,1": "iPad mini", "iPad14,2": "iPad mini", "iPad16,1": "iPad mini", "iPad16,2": "iPad mini",
        "iPad13,18": "iPad", "iPad13,19": "iPad", "iPad15,7": "iPad", "iPad15,8": "iPad",
        "iPad16,3": "iPad Pro", "iPad16,4": "iPad Pro", "iPad16,5": "iPad Pro", "iPad16,6": "iPad Pro",
        "iPad14,3": "iPad Pro", "iPad14,4": "iPad Pro", "iPad14,5": "iPad Pro", "iPad14,6": "iPad Pro",
    ]
}
#endif
