import AppIntents
import SwiftUI
import WidgetKit

@main
struct BatteryWidgetBundle: WidgetBundle {
    var body: some Widget {
        AllDevicesWidget()
        OneDeviceWidget()
    }
}

// MARK: - Data

struct BatteryEntry: TimelineEntry {
    var date: Date
    var snapshot: Snapshot
    /// The device picked in the widget's settings.
    var picked: String?

    var devices: [Device] { Prefs.arranged(snapshot.devices(now: date), ownID: snapshot.own?.host.id) }

    var one: Device? {
        let all = snapshot.devices(now: date)
        if let picked, let d = all.first(where: { $0.id == picked }) { return d }
        return snapshot.ownDevice ?? all.first
    }
}

enum Loader {
    static func placeholder() -> BatteryEntry {
        var s = Demo.snapshot()
        s.demo = true
        return BatteryEntry(date: Date(), snapshot: s)
    }

    /// The widgets' own round: this device's battery, then Drive.
    static func load(picked: String?) async -> BatteryEntry {
        let own = await MainActor.run { ThisPhone.report() }
        let s = await Refresher.refresh(own: own)
        WidgetBeat.save(s)
        return BatteryEntry(date: Date(), snapshot: s, picked: picked)
    }

    static func next() -> Date { Date().addingTimeInterval(TimeInterval(max(5, Prefs.interval) * 60)) }
}

struct AllProvider: TimelineProvider {
    func placeholder(in context: Context) -> BatteryEntry { Loader.placeholder() }

    func getSnapshot(in context: Context, completion: @escaping (BatteryEntry) -> Void) {
        if context.isPreview { completion(Loader.placeholder()); return }
        completion(BatteryEntry(date: Date(), snapshot: SnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BatteryEntry>) -> Void) {
        Task {
            let e = await Loader.load(picked: nil)
            completion(Timeline(entries: [e], policy: .after(Loader.next())))
        }
    }
}

// MARK: - The device picked in the widget's settings

struct DeviceEntity: AppEntity {
    var id: String
    var name: String

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Устройство"
    static let defaultQuery = DeviceQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DeviceQuery: EntityQuery {
    private func all() -> [DeviceEntity] {
        SnapshotStore.load().devices().map { DeviceEntity(id: $0.id, name: $0.title) }
    }

    func entities(for identifiers: [String]) async throws -> [DeviceEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [DeviceEntity] { all() }

    func defaultResult() async -> DeviceEntity? { all().first }
}

struct PickDeviceIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Устройство"
    static let description = IntentDescription("Какое устройство показывать")

    @Parameter(title: "Устройство")
    var device: DeviceEntity?
}

struct OneProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> BatteryEntry { Loader.placeholder() }

    func snapshot(for configuration: PickDeviceIntent, in context: Context) async -> BatteryEntry {
        if context.isPreview { return Loader.placeholder() }
        return BatteryEntry(date: Date(), snapshot: SnapshotStore.load(), picked: configuration.device?.id)
    }

    func timeline(for configuration: PickDeviceIntent, in context: Context) async -> Timeline<BatteryEntry> {
        let e = await Loader.load(picked: configuration.device?.id)
        return Timeline(entries: [e], policy: .after(Loader.next()))
    }
}

// MARK: - Widgets

struct AllDevicesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "all", provider: AllProvider()) { e in
            AllDevicesView(entry: e)
        }
        .configurationDisplayName("Все устройства")
        .description("Заряд iPhone, iPad, Mac, AirPods и мыши")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct AllDevicesView: View {
    @Environment(\.widgetFamily) private var family
    var entry: BatteryEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallGridWidgetView(devices: entry.devices, now: entry.date).refreshButton().widgetBackground()
        case .systemMedium:
            MediumWidgetView(devices: entry.devices, now: entry.date).refreshButton().widgetBackground()
        case .accessoryRectangular:
            LockRectView(devices: entry.devices).containerBackground(for: .widget) { Color.clear }
        default:
            LargeWidgetView(devices: entry.devices, now: entry.date).refreshButton().widgetBackground()
        }
    }
}

struct OneDeviceWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "one", intent: PickDeviceIntent.self, provider: OneProvider()) { e in
            OneDeviceView(entry: e)
        }
        .configurationDisplayName("Одно устройство")
        .description("Заряд одного устройства на экране блокировки")
        .supportedFamilies([.accessoryCircular])
    }
}

struct OneDeviceView: View {
    var entry: BatteryEntry

    var body: some View {
        LockCircularView(device: entry.one).containerBackground(for: .widget) { Color.clear }
    }
}

/// The small «обновить» in the corner: the widget's round again, now
/// (a button press does not spend the widget's update budget).
struct RefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Обновить"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { .result() }
}

extension View {
    func refreshButton() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                Button(intent: RefreshIntent()) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(T.sec)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .widgetAccentable()
                .offset(x: 12, y: -12)
            }
    }

    func widgetBackground() -> some View {
        containerBackground(for: .widget) { WidgetGlass() }
            .environment(\.colorScheme, .dark)
    }
}

/// The widget's background on the default home screen. iOS puts its own
/// opaque plate under any app's widget there (only Apple's are see-through),
/// so it is the plate's own dark colour. With the clear and tinted looks iOS
/// takes it off and draws its glass, as for «Аккумуляторы».
struct WidgetGlass: View {
    var body: some View { Color(hex: 0x111113) }
}
