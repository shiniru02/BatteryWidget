// Draws the app icon (1024×1024): a green battery ring with a bolt.
// Usage: swift Tools/Icon/MakeIcon.swift out.png
import SwiftUI
import AppKit

struct Icon: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.07, green: 0.18, blue: 0.13), Color(red: 0.04, green: 0.05, blue: 0.06)],
                           startPoint: .top, endPoint: .bottom)
            Circle().stroke(Color(red: 0.2, green: 0.83, blue: 0.44).opacity(0.22), lineWidth: 90).padding(190)
            Circle().trim(from: 0, to: 0.78)
                .stroke(Color(red: 0.2, green: 0.83, blue: 0.44), style: StrokeStyle(lineWidth: 90, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(190)
            Image(systemName: "bolt.fill").font(.system(size: 300, weight: .bold)).foregroundStyle(.white)
        }
        .frame(width: 1024, height: 1024)
    }
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
MainActor.assumeIsolated {
    let r = ImageRenderer(content: Icon())
    r.scale = 1
    let rep = NSBitmapImageRep(cgImage: r.cgImage!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
}
