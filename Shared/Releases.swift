import Foundation

/// A version on GitHub (shiniru02/BatteryWidget-releases, public: the code repo is private) with this platform's file.
struct Release: Equatable, Sendable {
    let version: String
    let url: URL
    let page: URL
    let size: Int
    let sha256: String?
    /// A test build: a pre-release on GitHub.
    let beta: Bool
    /// The first line of the release's text: «Новые виджеты и исправления».
    let summary: String

    #if os(iOS)
    static let fileName = "BatteryWidget.ipa"
    #else
    static let fileName = "BatteryWidget.dmg"
    #endif

    init?(_ j: [String: Any]) {
        guard j["draft"] as? Bool != true, let tag = j["tag_name"] as? String,
              let file = (j["assets"] as? [[String: Any]])?.first(where: { $0["name"] as? String == Self.fileName }),
              let url = (file["browser_download_url"] as? String).flatMap(URL.init(string:)), url.scheme == "https"
        else { return nil }
        version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        self.url = url
        page = (j["html_url"] as? String).flatMap(URL.init(string:)) ?? Releases.site
        size = file["size"] as? Int ?? 0
        sha256 = (file["digest"] as? String).flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil }
        beta = j["prerelease"] as? Bool == true
        summary = ((j["body"] as? String) ?? "").split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#*- ")) }
            .first { !$0.isEmpty } ?? "Новая версия"
    }

    /// «0.5» or «0.5 (тестовая)».
    var title: String { beta ? "\(version) (тестовая)" : version }

    init(version: String, summary: String) {
        self.version = version
        url = Releases.site
        page = Releases.site
        size = 0
        sha256 = nil
        beta = false
        self.summary = summary
    }
}

enum Releases {
    static let site = URL(string: "https://github.com/shiniru02/BatteryWidget-releases/releases")!
    private static let api = URL(string: "https://api.github.com/repos/shiniru02/BatteryWidget-releases/releases?per_page=30")!

    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }

    /// «0.10» is newer than «0.9», «0.2.1» than «0.2».
    static func isNewer(_ a: String, than b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedDescending
    }

    /// The newest version with this platform's file; test builds when
    /// «Получать бета-обновления» is on or a test build is installed.
    static func newest(beta: Bool) async throws -> Release? {
        var req = URLRequest(url: api, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let list = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw DriveError(status: status, message: status == 404 ? "Релизы не найдены" : "GitHub не ответил (\(status))")
        }
        let all = list.compactMap(Release.init)
        // A test build is installed: the next test builds are offered too.
        let onBeta = all.contains { $0.beta && $0.version == current }
        return all.filter { beta || onBeta || !$0.beta }.max { isNewer($1.version, than: $0.version) }
    }
}
