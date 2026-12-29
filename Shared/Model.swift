import Foundation
import SwiftUI

enum DeviceKind: String, Codable, CaseIterable, Sendable {
    case iphone, ipad, laptop, desktop, airpods, airpodsPro, airpodsMax, headphones, mouse, keyboard, trackpad, other

    var symbol: String {
        switch self {
        case .iphone: sym("iphone")
        case .ipad: sym("ipad")
        case .laptop: sym("laptopcomputer")
        case .desktop: sym("desktopcomputer")
        case .airpods: sym("airpods.gen3", "airpods")
        case .airpodsPro: sym("airpods.pro", "airpodspro", "airpods")
        case .airpodsMax: sym("airpods.max", "airpodsmax", "headphones")
        case .headphones: sym("headphones")
        case .mouse: sym("magicmouse", "computermouse")
        case .keyboard: sym("keyboard")
        case .trackpad: sym("trackpad", "rectangle.and.hand.point.up.left")
        case .other: sym("battery.75percent")
        }
    }

    /// The word under a ring in the widgets, when the device has no name of its own.
    var shortName: String {
        switch self {
        case .iphone: "iPhone"
        case .ipad: "iPad"
        case .laptop: "MacBook"
        case .desktop: "Mac"
        case .airpods, .airpodsPro, .airpodsMax: "AirPods"
        case .headphones: "Наушники"
        case .mouse: "Мышь"
        case .keyboard: "Клавиатура"
        case .trackpad: "Трекпад"
        case .other: "Устройство"
        }
    }

    var isHost: Bool { [.iphone, .ipad, .laptop, .desktop].contains(self) }
    var hasBuds: Bool { [.airpods, .airpodsPro].contains(self) }
    /// «подключена», «подключены»…
    var connectedWord: String {
        switch self {
        case .mouse: "подключена"
        case .keyboard, .trackpad: "подключена"
        case .airpods, .airpodsPro, .airpodsMax, .headphones: "подключены"
        default: "подключено"
        }
    }
}

enum PartKind: String, Codable, Sendable {
    case left, right, `case`

    var title: String {
        switch self {
        case .left: "Левый"
        case .right: "Правый"
        case .case: "Кейс"
        }
    }

    /// «Л 64 · П 60 · кейс 90».
    var letter: String {
        switch self {
        case .left: "Л"
        case .right: "П"
        case .case: "кейс"
        }
    }

    func symbol(pro: Bool) -> String {
        switch self {
        case .left: pro ? sym("airpod.pro.left", "airpodpro.left", "airpod.left") : sym("airpod.gen3.left", "airpod.left")
        case .right: pro ? sym("airpod.pro.right", "airpodpro.right", "airpod.right") : sym("airpod.gen3.right", "airpod.right")
        case .case: pro ? sym("airpods.pro.chargingcase.wireless", "airpodspro.chargingcase.wireless", "airpods.chargingcase")
            : sym("airpods.gen3.chargingcase.wireless", "airpods.chargingcase.wireless", "airpods.chargingcase")
        }
    }
}

struct Part: Codable, Hashable, Sendable {
    var kind: PartKind
    var level: Int
}

/// One device with a battery: an iPhone, iPad, Mac, or something a Mac sees
/// over Bluetooth.
struct Device: Codable, Hashable, Identifiable, Sendable {
    var id: String
    /// The name the user gave it («iPhone»).
    var name: String
    /// What it is («iPhone 16 Pro Max»); nil when unknown.
    var model: String?
    var kind: DeviceKind
    /// 0…100; nil when the device has no battery or it was not read.
    var level: Int?
    var charging: Bool = false
    var updated: Date
    /// The Mac it was seen through, for Bluetooth devices.
    var via: String?
    var parts: [Part] = []
    /// A line about the power: «От батареи · осталось 5 ч 10 мин».
    var power: String?
    /// Only in the widgets: one bud or the case shown on its own.
    var icon: String?
    var short: String?

    /// The name the user gave it («ShiniruPad»); the model while the name
    /// is only the generic «iPhone» or «iPad».
    var title: String { Device.generic.contains(name) ? (model ?? name) : name }
    static let generic: Set<String> = ["", "iPhone", "iPad", "Mac", "MacBook"]
    var widgetName: String { short ?? (kind.isHost ? name : kind.shortName) }
    var symbol: String { icon ?? kind.symbol }
    var shownLevel: Int { level ?? 0 }

    /// Older than half an hour: shown dimmed.
    func isStale(_ now: Date = Date()) -> Bool { now.timeIntervalSince(updated) > 30 * 60 }

    func color(_ now: Date = Date()) -> Color {
        let c = level.map(T.level) ?? T.sec
        return isStale(now) ? c.opacity(0.5) : c
    }

    func textColor(_ now: Date = Date()) -> Color { isStale(now) ? T.sec : T.txt }

    func part(_ k: PartKind) -> Int? { parts.first { $0.kind == k }?.level }

    /// «Л 64 · П 60 · кейс 90».
    var partsLine: String {
        parts.map { "\($0.kind.letter) \($0.level)" }.joined(separator: " · ")
    }
}

/// What one iPhone, iPad or Mac writes to Google Drive: itself and, for a
/// Mac, what it sees over Bluetooth.
struct Report: Codable, Hashable, Sendable {
    var format = 1
    var host: Device
    var accessories: [Device] = []
    var app: String?
    /// Ids this device had before (a reinstall made a new one): their old
    /// reports on Drive are not shown.
    var formerIDs: [String]?

    var all: [Device] { [host] + accessories }
}

/// All that the app and the widgets show, kept in the shared folder.
struct Snapshot: Codable, Sendable {
    /// This device and what it sees itself.
    var own: Report?
    /// The other devices, as they wrote to Drive.
    var others: [Report] = []
    var syncedAt: Date?
    var syncError: String?
    /// Sample data for screenshots (the app was started with -demo).
    var demo = false

    var ownDevice: Device? { own?.host }

    /// Every device, this one first, then what it sees, then the others;
    /// a week-old report is left out.
    func devices(now: Date = Date()) -> [Device] {
        var seen = Set<String>()
        var list: [Device] = []
        let former = Set(((own.map { [$0] } ?? []) + others).flatMap { $0.formerIDs ?? [] })
        let fresh = others.filter { now.timeIntervalSince($0.host.updated) < 7 * 86400 && !former.contains($0.host.id) }
            .sorted { $0.host.updated > $1.host.updated }
        for d in (own?.all ?? []) + fresh.flatMap(\.all) where !seen.contains(d.id) {
            // A Bluetooth device seen by two Macs: the newest wins.
            if let i = list.firstIndex(where: { $0.id == d.id }), list[i].updated >= d.updated { continue }
            seen.insert(d.id)
            list.append(d)
        }
        return list
    }
}

// MARK: - Widgets

extension Array where Element == Device {
    /// As in the system «Аккумуляторы» widget: AirPods split into the left
    /// bud, the right bud and the case; both buds as one when their levels
    /// are about the same.
    func splittingBuds() -> [Device] {
        flatMap { d -> [Device] in
            guard !d.parts.isEmpty else { return [d] }
            let pro = d.kind == .airpodsPro
            var out: [Device] = []
            func item(_ suffix: String, _ level: Int, _ icon: String, _ short: String, _ title: String) -> Device {
                var x = d
                x.id = d.id + suffix
                x.level = level
                x.icon = icon
                x.short = short
                x.name = title
                x.model = title
                x.parts = []
                return x
            }
            let l = d.part(.left), r = d.part(.right)
            if let l, let r, abs(l - r) <= 10 {
                out.append(item("", Swift.min(l, r), d.kind.symbol, d.kind.shortName, d.title))
            } else {
                if let l { out.append(item("-left", l, PartKind.left.symbol(pro: pro), "Левый", "\(d.title) — левый")) }
                if let r { out.append(item("-right", r, PartKind.right.symbol(pro: pro), "Правый", "\(d.title) — правый")) }
            }
            if let c = d.part(.case) {
                out.append(item("-case", c, PartKind.case.symbol(pro: pro), "Кейс", "Футляр «\(d.title)»"))
            }
            return out
        }
    }
}

// MARK: - Text

enum Ago {
    /// «сейчас», «2 мин назад», «1 ч назад», «3 д назад».
    static func text(_ date: Date, now: Date = Date()) -> String {
        let s = max(0, now.timeIntervalSince(date))
        if s < 60 { return "сейчас" }
        if s < 3600 { return "\(Int(s / 60)) мин назад" }
        if s < 86400 { return "\(Int(s / 3600)) ч назад" }
        return "\(Int(s / 86400)) д назад"
    }

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

extension Device {
    /// The grey line under the name: «заряжается», «2 мин назад», «через MacBook · 2 мин назад».
    func note(_ now: Date = Date(), showVia: Bool = true) -> String {
        if charging, !isStale(now) { return "заряжается" }
        let ago = Ago.text(updated, now: now)
        if let via, showVia { return "через \(via) · \(ago)" }
        return ago
    }
}
