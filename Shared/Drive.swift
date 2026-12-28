import CryptoKit
import Foundation

/// The Google sign-in's keys.
struct GoogleToken: Codable, Equatable, Sendable {
    var access: String
    var refresh: String
    var expires: Date

    /// Renewed a little ahead, so it never runs out on the way.
    func isFresh(at now: Date = Date()) -> Bool { now < expires.addingTimeInterval(-120) }

    /// The answer of the token page. A renewal usually carries no refresh
    /// token: the old one goes on.
    static func parse(_ data: Data, keeping old: String?, now: Date = Date()) -> GoogleToken? {
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let access = j["access_token"] as? String,
              let refresh = (j["refresh_token"] as? String) ?? old else { return nil }
        let life = (j["expires_in"] as? Double) ?? (j["expires_in"] as? Int).map(Double.init) ?? 3600
        return GoogleToken(access: access, refresh: refresh, expires: now.addingTimeInterval(life))
    }
}

struct DriveError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

/// The OAuth client made in Google Cloud (type iOS, so it has no secret).
/// Its ID is in Info.plist («GoogleClientID», set in project.yml).
enum GoogleClient {
    private static let suffix = ".apps.googleusercontent.com"
    static let scope = "https://www.googleapis.com/auth/drive.appdata"

    static var id: String? { valid(Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String) }

    static func valid(_ s: String?) -> String? {
        let id = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return id.hasSuffix(suffix) && id.count > suffix.count ? id : nil
    }

    /// Where Google returns to: the ID read backwards, as it asks of iOS apps.
    static func scheme(_ id: String) -> String { "com.googleusercontent.apps." + id.dropLast(suffix.count) }
    static func redirect(_ id: String) -> String { scheme(id) + ":/oauth2redirect" }

    static func form(_ params: [(String, String)], url: String = "https://oauth2.googleapis.com/token") -> URLRequest {
        var req = URLRequest(url: URL(string: url)!, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var ok = CharacterSet.alphanumerics
        ok.insert(charactersIn: "-._~")
        req.httpBody = Data(params.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: ok) ?? "")" }
            .joined(separator: "&").utf8)
        return req
    }

    static func reason(_ data: Data, _ status: Int) -> String {
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return (j?["error_description"] as? String) ?? (j?["error"] as? String) ?? "ошибка \(status)"
    }
}

/// The saved sign-in, shared by the app and its widgets, renewed when it
/// runs out. Asked several times at once, it is renewed once.
actor Tokens {
    static let shared = Tokens()
    private static let file = "google.json"

    private var renewing: Task<GoogleToken, Error>?

    nonisolated static var saved: GoogleToken? { Shared.read(GoogleToken.self, file) }
    nonisolated static var isConnected: Bool { saved != nil }
    nonisolated static func save(_ t: GoogleToken?) { Shared.write(t, file) }

    func access(refused: String? = nil) async throws -> String {
        guard let t = Self.saved else { throw DriveError(status: 401, message: "Нужен вход в Google") }
        if t.isFresh(), t.access != refused { return t.access }
        if let renewing { return try await renewing.value.access }
        let task = Task { try await Self.renew(t) }
        renewing = task
        defer { renewing = nil }
        return try await task.value.access
    }

    private static func renew(_ old: GoogleToken) async throws -> GoogleToken {
        guard let id = GoogleClient.id else { throw DriveError(status: 0, message: "Вход в Google не настроен") }
        let (data, response) = try await URLSession.shared.data(for: GoogleClient.form([
            ("grant_type", "refresh_token"), ("client_id", id), ("refresh_token", old.refresh),
        ]))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // Signed out meanwhile: the answer is nobody's.
        guard saved?.refresh == old.refresh else { throw CancellationError() }
        if status == 200, let t = GoogleToken.parse(data, keeping: old.refresh) {
            save(t)
            return t
        }
        // Only Google's plain refusal ends the sign-in; a fault of the
        // network or the server does not.
        if GoogleClient.reason(data, status) == "invalid_grant"
            || ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String == "invalid_grant" {
            log("Google: вход больше не действует")
            save(nil)
        }
        throw DriveError(status: status, message: "Google не продлил вход (\(GoogleClient.reason(data, status)))")
    }
}

/// A file in the app's hidden folder on Google Drive.
struct DriveFile: Equatable, Sendable, Codable {
    var id: String
    var name: String
    var md5: String
    var modified: String
}

/// Requests to the app's hidden folder (drive.appdata): the app sees nothing
/// else on the user's Drive.
struct DriveAPI: Sendable {
    private static let files = "https://www.googleapis.com/drive/v3/files"
    private static let uploads = "https://www.googleapis.com/upload/drive/v3/files"
    private static let fields = "id,name,md5Checksum,modifiedTime"

    func list() async throws -> [DriveFile] {
        var all: [DriveFile] = [], next: String?
        repeat {
            var c = URLComponents(string: Self.files)!
            c.queryItems = [URLQueryItem(name: "spaces", value: "appDataFolder"), URLQueryItem(name: "pageSize", value: "1000"),
                            URLQueryItem(name: "fields", value: "nextPageToken,files(\(Self.fields))")]
            if let next { c.queryItems?.append(URLQueryItem(name: "pageToken", value: next)) }
            let j = try Self.object(try await call(URLRequest(url: c.url!)))
            all += ((j["files"] as? [[String: Any]]) ?? []).compactMap(Self.file)
            next = j["nextPageToken"] as? String
        } while next != nil
        return all
    }

    func download(_ id: String) async throws -> Data {
        try await call(URLRequest(url: URL(string: "\(Self.files)/\(id)?alt=media")!))
    }

    func delete(_ id: String) async throws {
        var req = URLRequest(url: URL(string: "\(Self.files)/\(id)")!)
        req.httpMethod = "DELETE"
        do { _ = try await call(req) } catch let e as DriveError where e.status == 404 {}
    }

    /// A new file, or new contents for the one with this id.
    func upload(_ name: String, _ data: Data, id: String?) async throws -> DriveFile {
        var req: URLRequest
        if let id {
            req = URLRequest(url: URL(string: "\(Self.uploads)/\(id)?uploadType=media&fields=\(Self.fields)")!)
            req.httpMethod = "PATCH"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = data
        } else {
            req = URLRequest(url: URL(string: "\(Self.uploads)?uploadType=multipart&fields=\(Self.fields)")!)
            req.httpMethod = "POST"
            let edge = "battery-\(UUID().uuidString)"
            req.setValue("multipart/related; boundary=\(edge)", forHTTPHeaderField: "Content-Type")
            let about = try JSONSerialization.data(withJSONObject: ["name": name, "parents": ["appDataFolder"]])
            var body = Data("--\(edge)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8)
            body += about
            body += Data("\r\n--\(edge)\r\nContent-Type: application/json\r\n\r\n".utf8)
            body += data
            body += Data("\r\n--\(edge)--".utf8)
            req.httpBody = body
        }
        guard let f = Self.file(try Self.object(try await call(req))) else {
            throw DriveError(status: 0, message: "Google Drive не подтвердил запись")
        }
        return f
    }

    private static func object(_ data: Data) throws -> [String: Any] {
        guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DriveError(status: 0, message: "Google Drive ответил непонятно")
        }
        return j
    }

    private static func file(_ j: [String: Any]) -> DriveFile? {
        guard let id = j["id"] as? String, let name = j["name"] as? String else { return nil }
        return DriveFile(id: id, name: name, md5: j["md5Checksum"] as? String ?? "", modified: j["modifiedTime"] as? String ?? "")
    }

    /// A refused key is renewed and the request sent once more.
    private func call(_ request: URLRequest) async throws -> Data {
        var refused: String?
        while true {
            let k = try await Tokens.shared.access(refused: refused)
            var req = request
            req.timeoutInterval = 20
            req.setValue("Bearer \(k)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) { return data }
            if status == 401, refused == nil { refused = k; continue }
            let why = (((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? [String: Any])?["message"] as? String
            throw DriveError(status: status, message: why ?? "Google Drive ответил ошибкой \(status)")
        }
    }
}

/// Each iPhone, iPad and Mac writes its own file «devices/<id>.json» and
/// reads the others'. Nobody writes another's file, so nothing clashes.
enum DriveSync {
    static let prefix = "devices/"
    private static let cacheFile = "drive-cache.json"

    private struct Cache: Codable {
        var ownID: String?
        /// name → md5 and the report it held.
        var files: [String: Entry] = [:]
        struct Entry: Codable { var md5: String; var report: Report }
    }

    /// Writes this device's report and brings the others'.
    static func run(own: Report) async throws -> [Report] {
        let api = DriveAPI()
        var cache = Shared.read(Cache.self, cacheFile) ?? Cache()
        let mine = prefix + own.host.id + ".json"
        let list = try await api.list()

        // An upload whose answer was lost leaves a twin: the newest stays.
        var byName: [String: DriveFile] = [:]
        for f in list.sorted(by: { $0.modified > $1.modified }) {
            if byName[f.name] == nil { byName[f.name] = f } else { try? await api.delete(f.id) }
        }

        let data = try JSONEncoder.iso.encode(own)
        let up = try await api.upload(mine, data, id: byName[mine]?.id ?? cache.ownID)
        cache.ownID = up.id

        var reports: [Report] = []
        var kept: [String: Cache.Entry] = [:]
        for f in byName.values where f.name.hasPrefix(prefix) && f.name != mine {
            if let c = cache.files[f.name], c.md5 == f.md5, !f.md5.isEmpty {
                kept[f.name] = c
                reports.append(c.report)
                continue
            }
            do {
                let r = try JSONDecoder.iso.decode(Report.self, from: try await api.download(f.id))
                kept[f.name] = Cache.Entry(md5: f.md5, report: r)
                reports.append(r)
            } catch {
                log("Drive: \(f.name) не прочитан — \(error.localizedDescription)")
            }
        }
        cache.files = kept
        Shared.write(cache, cacheFile)
        return reports
    }

    /// After sign-out: this device's file is taken off Drive.
    static func removeOwn(id: String) async {
        let api = DriveAPI()
        if let files = try? await api.list() {
            for f in files where f.name == prefix + id + ".json" { try? await api.delete(f.id) }
        }
        Shared.write(nil as Cache?, cacheFile)
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
