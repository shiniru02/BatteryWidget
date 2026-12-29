import CoreBluetooth
import Foundation

/// AirPods and Beats tell everyone nearby their charge over Bluetooth LE
/// (Apple's «proximity pairing» message), even while connected to an iPhone
/// or iPad. The Mac listens for a few seconds every minute; a message is
/// taken only for a model the Mac has paired (AirPods pair to every device
/// on the Apple Account), so strangers' AirPods are not shown.
final class BudsScanner: NSObject, CBCentralManagerDelegate, @unchecked Sendable {
    /// What one message says: 0…100 in steps of 10; nil when not known.
    struct Heard: Sendable {
        var product: String   // «0x2027», as system_profiler writes it
        var left: Int?, right: Int?, box: Int?
        var leftCharging = false, rightCharging = false, boxCharging = false
        var rssi: Int
        var at: Date
    }

    static let shared = BudsScanner()
    private let lock = NSLock()
    private var heard: [String: Heard] = [:]
    private var manager: CBCentralManager?
    private let queue = DispatchQueue(label: "buds-scanner")

    /// Starts the round of listening: 10 s now, then every minute.
    func start() {
        queue.async {
            guard self.manager == nil else { return }
            self.manager = CBCentralManager(delegate: self, queue: self.queue)
        }
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in BudsScanner.shared.listen() }
    }

    private func listen() {
        queue.async {
            guard let m = self.manager, m.state == .poweredOn, !m.isScanning else { return }
            m.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            self.queue.asyncAfter(deadline: .now() + 10) { m.stopScan() }
        }
    }

    /// The newest message per model, from the last 3 minutes.
    func recent(now: Date = Date()) -> [String: Heard] {
        lock.lock(); defer { lock.unlock() }
        return heard.filter { now.timeIntervalSince($0.value.at) < 180 }
    }

    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn { listen() }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData a: [String: Any], rssi: NSNumber) {
        guard let d = a[CBAdvertisementDataManufacturerDataKey] as? Data, let h = Self.parse(d, rssi: rssi.intValue) else { return }
        lock.lock(); defer { lock.unlock() }
        // The nearest of the same model wins: a stranger's are usually farther.
        if let old = heard[h.product], Date().timeIntervalSince(old.at) < 30, old.rssi > h.rssi + 10 { return }
        heard[h.product] = h
    }

    /// Apple manufacturer data: 4C 00, type 07, length, prefix, model (2 bytes,
    /// little-endian), status, buds (two 4-bit levels), charging flags + case
    /// level. Levels 0…10 mean 0…100 %, 15 means unknown.
    static func parse(_ raw: Data, rssi: Int, now: Date = Date()) -> Heard? {
        let d = [UInt8](raw)
        guard d.count >= 10, d[0] == 0x4C, d[1] == 0x00, d[2] == 0x07, rssi < 0, rssi > -90 else { return nil }
        let product = String(format: "0x%02x%02x", d[6], d[5])
        func level(_ n: UInt8) -> Int? { n <= 10 ? Int(n) * 10 : nil }
        let flip = (d[7] >> 4) & 0x2 == 0
        let hi = d[8] >> 4, lo = d[8] & 0xF
        let flags = d[9] >> 4
        var h = Heard(product: product, rssi: rssi, at: now)
        h.left = level(flip ? hi : lo)
        h.right = level(flip ? lo : hi)
        h.box = level(d[9] & 0xF)
        h.leftCharging = flags & (flip ? 0x2 : 0x1) != 0
        h.rightCharging = flags & (flip ? 0x1 : 0x2) != 0
        h.boxCharging = flags & 0x4 != 0
        guard h.left != nil || h.right != nil || h.box != nil else { return nil }
        return h
    }
}
