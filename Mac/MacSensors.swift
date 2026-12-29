import Foundation
import IOKit.ps

/// This Mac's own battery (IOKit) and what it sees over Bluetooth.
enum MacSensors {
    /// «MacBook Air», read once.
    static let model: String = {
        let out = run("/usr/sbin/system_profiler", ["SPHardwareDataType", "-json"])
        if let j = (try? JSONSerialization.jsonObject(with: out)) as? [String: Any],
           let hw = (j["SPHardwareDataType"] as? [[String: Any]])?.first,
           let name = hw["machine_name"] as? String { return name }
        return "Mac"
    }()

    static var kind: DeviceKind { model.contains("MacBook") ? .laptop : .desktop }

    /// The Mac itself: level, charging, and a line about the power.
    static func host(now: Date = Date()) -> Device {
        var d = Device(id: Prefs.deviceID, name: Prefs.name ?? Host.current().localizedName ?? (kind == .laptop ? "MacBook" : "Mac"), model: model,
                       kind: kind, level: nil, updated: now)
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return d }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cur = desc[kIOPSCurrentCapacityKey] as? Int, let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }
            d.level = Int((Double(cur) / Double(max) * 100).rounded())
            let onAC = desc[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            d.charging = desc[kIOPSIsChargingKey] as? Bool == true
            if onAC {
                let full = desc[kIOPSIsChargedKey] as? Bool == true || (d.level ?? 0) >= 100
                d.power = full ? "От сети · заряжен" : (d.charging ? "От сети · заряжается" : "От сети")
                if d.charging, let m = desc[kIOPSTimeToFullChargeKey] as? Int, m > 0 { d.power! += " · \(Self.hm(m))" }
            } else if let m = desc[kIOPSTimeToEmptyKey] as? Int, m > 0 {
                d.power = "От батареи · осталось \(Self.hm(m))"
            } else {
                d.power = "От батареи"
            }
        }
        return d
    }

    /// «5 ч 10 мин».
    static func hm(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? "\(h) ч \(m) мин" : "\(m) мин"
    }

    /// AirPods, mice, keyboards and trackpads connected now, with a level.
    static func bluetooth(now: Date = Date(), via: String) -> [Device] {
        let out = run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"])
        guard let j = (try? JSONSerialization.jsonObject(with: out)) as? [String: Any],
              let root = (j["SPBluetoothDataType"] as? [[String: Any]])?.first else { return [] }
        func entries(_ key: String) -> [(String, [String: Any])] {
            ((root[key] as? [[String: Any]]) ?? []).flatMap { $0.compactMap { k, v in (v as? [String: Any]).map { (k, $0) } } }
        }
        var list: [Device] = []
        for (name, v) in entries("device_connected") {
            if let d = device(name: name, v, now: now, via: via) { list.append(d) }
        }
        // AirPods connected to an iPhone or iPad: heard over Bluetooth LE.
        let heard = BudsScanner.shared.recent(now: now)
        var used = Set<String>()
        for (name, v) in entries("device_connected") + entries("device_not_connected") {
            guard let product = (v["device_productID"] as? String)?.lowercased(), let h = heard[product],
                  !used.contains(product) else { continue }
            var fake = v
            if let l = h.left { fake["device_batteryLevelLeft"] = "\(l)%" }
            if let r = h.right { fake["device_batteryLevelRight"] = "\(r)%" }
            if let c = h.box { fake["device_batteryLevelCase"] = "\(c)%" }
            guard var d = device(name: name, fake, now: now, via: via), !d.parts.isEmpty else { continue }
            used.insert(product)
            if list.contains(where: { $0.id == d.id && !$0.parts.isEmpty }) { continue }
            d.charging = h.leftCharging || h.rightCharging
            list.removeAll { $0.id == d.id }
            list.append(d)
        }
        return list.sorted { $0.name < $1.name }
    }

    static func device(name: String, _ v: [String: Any], now: Date, via: String) -> Device? {
        func pct(_ key: String) -> Int? {
            (v[key] as? String).flatMap { Int($0.trimmingCharacters(in: CharacterSet(charactersIn: "% "))) }
        }
        let left = pct("device_batteryLevelLeft"), right = pct("device_batteryLevelRight")
        let box = pct("device_batteryLevelCase"), main = pct("device_batteryLevelMain") ?? pct("device_batteryLevel")
        guard left != nil || right != nil || box != nil || main != nil else { return nil }
        let minor = (v["device_minorType"] as? String ?? "").lowercased()
        let apple = (v["device_vendorID"] as? String ?? "").lowercased() == "0x004c"
        let product = (v["device_productID"] as? String ?? "").lowercased()
        let lower = name.lowercased()
        let kind: DeviceKind
        if lower.contains("airpods max") || product == "0x200a" || product == "0x201f" { kind = .airpodsMax }
        else if left != nil || right != nil {
            let pro = lower.contains("pro") || ["0x200e", "0x2014", "0x2024", "0x2027"].contains(product)
            kind = apple || lower.contains("airpods") ? (pro ? .airpodsPro : .airpods) : .headphones
        } else if minor.contains("headphone") || minor.contains("headset") { kind = .headphones }
        else if minor.contains("mouse") { kind = .mouse }
        else if minor.contains("keyboard") { kind = .keyboard }
        else if minor.contains("trackpad") { kind = .trackpad }
        else { kind = .other }
        var parts: [Part] = []
        if let left { parts.append(Part(kind: .left, level: left)) }
        if let right { parts.append(Part(kind: .right, level: right)) }
        if let box, !parts.isEmpty { parts.append(Part(kind: .case, level: box)) }
        let buds = [left, right].compactMap { $0 }
        let level = buds.min() ?? main ?? box
        let address = (v["device_address"] as? String ?? name).lowercased().replacingOccurrences(of: ":", with: "")
        return Device(id: "bt-" + address, name: name, kind: kind, level: level, updated: now, via: via, parts: parts)
    }

    static func run(_ tool: String, _ args: [String]) -> Data {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return Data() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return data
    }
}
