import SwiftUI

/// The widgets as the extension draws them, on a wallpaper: started with
/// «-demo -widgets», for screenshots (mockups/widgets.png).
struct WidgetGallery: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.snapshot
        let list = Prefs.arranged(s.devices(), ownID: s.own?.host.id)
        let by = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                caption("Маленький")
                HStack(spacing: 22) {
                    box(158, 158) { SmallGridWidgetView(devices: list) }
                    box(158, 158) { SmallSingleWidgetView(device: s.ownDevice) }
                }
                caption("Средний").padding(.top, 12)
                box(338, 158) { MediumWidgetView(devices: list) }
                caption("Большой").padding(.top, 12)
                box(338, 354) { LargeWidgetView(devices: list, updated: s.syncedAt).padding(16) }
                caption("Экран блокировки").padding(.top, 12)
                HStack(spacing: 12) {
                    LockCircularView(device: s.ownDevice).frame(width: 72, height: 72)
                    LockCircularView(device: by["demo-airpods"] ?? list.dropFirst().first).frame(width: 72, height: 72)
                    LockRectView(devices: Array(list.dropFirst()))
                        .padding(.horizontal, 12)
                        .frame(width: 170, height: 72)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.14)))
                }
            }
            .padding(26)
            .frame(maxWidth: .infinity)
        }
        .background(Wallpaper().ignoresSafeArea())
    }

    private func caption(_ s: String) -> some View {
        Text(s).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
    }

    private func box<C: View>(_ w: CGFloat, _ h: CGFloat, @ViewBuilder _ c: () -> C) -> some View {
        c().frame(width: w, height: h)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.glass))
    }
}

struct Wallpaper: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1A2658), Color(hex: 0x462A78), Color(hex: 0x843868)],
                           startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0x5A78FF, alpha: 0.35)).frame(width: 320).blur(radius: 70).offset(x: -110, y: -170)
            Circle().fill(Color(hex: 0xFF6E96, alpha: 0.28)).frame(width: 300).blur(radius: 70).offset(x: 120, y: 260)
        }
    }
}
