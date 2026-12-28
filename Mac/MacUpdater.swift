import AppKit
import Foundation

/// Updates the Mac app from GitHub: BatteryWidget.dmg is downloaded, opened
/// (hdiutil attach), the app copied out (ditto), the image closed (hdiutil
/// detach), and the new app put in place of this one and started.
enum MacUpdater {
    @MainActor
    static func install(_ r: Release, status: @escaping @MainActor (String?) -> Void) {
        let target = Bundle.main.bundleURL
        guard target.pathExtension == "app", !target.path.contains("/AppTranslocation/") else {
            fail("Переместите BatteryWidget в «Программы» и повторите.", r, status); return
        }
        let fm = FileManager.default
        guard fm.isWritableFile(atPath: target.deletingLastPathComponent().path) else {
            fail("Нет прав на запись в \(target.deletingLastPathComponent().path).", r, status); return
        }
        status("Скачивается…")
        Task.detached {
            do {
                let stage = fm.temporaryDirectory.appendingPathComponent("BatteryWidgetUpdate-\(UUID().uuidString)")
                try fm.createDirectory(at: stage, withIntermediateDirectories: true)
                let (temp, response) = try await URLSession.shared.download(for: URLRequest(url: r.url, timeoutInterval: 180))
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw DriveError(status: 0, message: "Файл не скачался") }
                let dmg = stage.appendingPathComponent(Release.fileName)
                try fm.moveItem(at: temp, to: dmg)
                if r.size > 0, ((try? fm.attributesOfItem(atPath: dmg.path)[.size] as? Int) ?? 0) != r.size {
                    throw DriveError(status: 0, message: "Файл скачался с ошибкой")
                }
                await status("Распаковывается…")
                let newApp = try unpack(dmg, in: stage)
                try check(newApp)
                await MainActor.run {
                    status("Перезапуск…")
                    relaunch(newApp: newApp, target: target, stage: stage)
                }
            } catch {
                await MainActor.run { fail(error.localizedDescription, r, status) }
            }
        }
    }

    private static func unpack(_ dmg: URL, in stage: URL) throws -> URL {
        let mount = stage.appendingPathComponent("mount")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        guard shell("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-mountpoint", mount.path]) == 0 else {
            throw DriveError(status: 0, message: "Не удалось открыть образ обновления")
        }
        defer { _ = shell("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }
        let items = (try? FileManager.default.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)) ?? []
        guard let app = items.first(where: { $0.pathExtension == "app" }) else {
            throw DriveError(status: 0, message: "В образе нет приложения")
        }
        let copy = stage.appendingPathComponent(app.lastPathComponent)
        guard shell("/usr/bin/ditto", [app.path, copy.path]) == 0 else {
            throw DriveError(status: 0, message: "Не удалось скопировать приложение")
        }
        return copy
    }

    private static func check(_ app: URL) throws {
        guard let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier else {
            throw DriveError(status: 0, message: "Скачанный файл не похож на BatteryWidget")
        }
        _ = shell("/usr/bin/xattr", ["-dr", "com.apple.quarantine", app.path])
        guard shell("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) == 0 else {
            throw DriveError(status: 0, message: "Проверка подписи обновления не прошла")
        }
    }

    /// A small script waits for this app to quit, swaps the apps, starts the new one.
    @MainActor
    private static func relaunch(newApp: URL, target: URL, stage: URL) {
        let script = stage.appendingPathComponent("apply.sh")
        let text = """
        #!/bin/sh
        PID="$1"; NEW="$2"; TARGET="$3"; STAGE="$4"; BACKUP="$TARGET.update-backup.$$"
        i=0; while kill -0 "$PID" 2>/dev/null && [ "$i" -lt 75 ]; do sleep 0.2; i=$((i+1)); done
        rm -rf "$BACKUP"; [ -e "$TARGET" ] && mv "$TARGET" "$BACKUP"
        if mv "$NEW" "$TARGET" 2>/dev/null || /usr/bin/ditto "$NEW" "$TARGET"; then
          /usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null; rm -rf "$BACKUP"
        else
          rm -rf "$TARGET"; [ -e "$BACKUP" ] && mv "$BACKUP" "$TARGET"
        fi
        rm -rf "$STAGE"; /usr/bin/open -n "$TARGET"
        """
        do {
            try text.write(to: script, atomically: true, encoding: .utf8)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            p.arguments = ["-MPOSIX=setsid", "-e",
                           "my $pid = fork(); die $! unless defined $pid; exit 0 if $pid; setsid(); exec @ARGV or die $!",
                           "/bin/sh", script.path, String(ProcessInfo.processInfo.processIdentifier),
                           newApp.path, target.path, stage.path]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            try p.run()
            p.waitUntilExit()
            NSApp.terminate(nil)
        } catch {
            log("Обновление: \(error.localizedDescription)")
        }
    }

    @MainActor
    private static func fail(_ message: String, _ r: Release, _ status: @MainActor (String?) -> Void) {
        status(nil)
        log("Обновление не удалось: \(message)")
        let a = NSAlert()
        a.messageText = "Не удалось обновить BatteryWidget"
        a.informativeText = message
        a.addButton(withTitle: "Открыть GitHub")
        a.addButton(withTitle: "Закрыть")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(r.page) }
    }

    @discardableResult
    private static func shell(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
