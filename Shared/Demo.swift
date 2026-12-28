import Foundation

/// The mockups' devices: shown when the app is started with -demo, for
/// screenshots and the widget gallery.
enum Demo {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func snapshot(now: Date = Date(), host: DeviceKind = .iphone) -> Snapshot {
        let m2 = now.addingTimeInterval(-120)
        let iphone = Device(id: "demo-iphone", name: "iPhone", model: "iPhone 16 Pro Max", kind: .iphone, level: 86,
                            charging: true, updated: now)
        let mac = Device(id: "demo-mac", name: "MacBook", model: "MacBook Air", kind: .laptop, level: 72, updated: m2,
                         power: "От батареи · осталось 5 ч 10 мин")
        let airpods = Device(id: "demo-airpods", name: "AirPods Pro", kind: .airpodsPro, level: 60, updated: m2, via: "MacBook",
                             parts: [Part(kind: .left, level: 64),
                                     // -demoSplit: buds far apart, shown one by one.
                                     Part(kind: .right, level: ProcessInfo.processInfo.arguments.contains("-demoSplit") ? 31 : 60),
                                     Part(kind: .case, level: 90)])
        let mouse = Device(id: "demo-mouse", name: "Magic Mouse", kind: .mouse, level: 55, updated: m2, via: "MacBook")
        let keyboard = Device(id: "demo-kb", name: "Magic Keyboard", kind: .keyboard, level: 88, updated: m2, via: "MacBook")
        let ipad = Device(id: "demo-ipad", name: "iPad", model: "iPad Air", kind: .ipad, level: 14,
                          updated: now.addingTimeInterval(-3700))
        let macReport = Report(host: mac, accessories: [airpods, mouse, keyboard])
        var s = Snapshot()
        s.demo = true
        s.syncedAt = now
        switch host {
        case .laptop, .desktop:
            s.own = macReport
            s.others = [Report(host: iphone), Report(host: ipad)]
        default:
            s.own = Report(host: iphone)
            s.others = [macReport, Report(host: ipad)]
        }
        return s
    }

    /// The order of the mockups: iPhone, MacBook, AirPods, iPad, mouse, keyboard.
    static let order = ["demo-iphone", "demo-mac", "demo-airpods", "demo-ipad", "demo-mouse", "demo-kb"]
}
