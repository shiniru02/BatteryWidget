import AuthenticationServices
import CryptoKit
import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Settings → Google Drive: sign-in for the app's own hidden folder. The app
/// sees only that folder, none of the user's files.
@MainActor
@Observable
final class GoogleAccount {
    static let shared = GoogleAccount()

    private(set) var isConnected = Tokens.isConnected
    private(set) var isAuthorizing = false
    var isSetUp: Bool { GoogleClient.id != nil }

    @ObservationIgnored private var session: ASWebAuthenticationSession?
    @ObservationIgnored private var anchor: Anchor?

    /// Seen again after the widgets or a renewal changed it.
    func reload() { isConnected = Tokens.isConnected }

    /// False when the user closed the sign-in page.
    func connect() async throws -> Bool {
        guard !isAuthorizing else { return false }
        guard let id = GoogleClient.id else { throw DriveError(status: 0, message: "Вход в Google не настроен в этой сборке") }
        isAuthorizing = true
        defer { isAuthorizing = false; session = nil; anchor = nil }
        let verifier = Self.random(64), state = Self.random(24)
        var page = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        page.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: id),
            URLQueryItem(name: "redirect_uri", value: GoogleClient.redirect(id)),
            URLQueryItem(name: "scope", value: GoogleClient.scope),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: Data(SHA256.hash(data: Data(verifier.utf8))).base64URL),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        let back: URL
        do {
            back = try await open(page.url!, scheme: GoogleClient.scheme(id))
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            return false
        }
        let code = try Self.code(from: back, state: state)
        let (data, response) = try await URLSession.shared.data(for: GoogleClient.form([
            ("grant_type", "authorization_code"), ("client_id", id), ("redirect_uri", GoogleClient.redirect(id)),
            ("code_verifier", verifier), ("code", code),
        ]))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let t = GoogleToken.parse(data, keeping: nil) else {
            throw DriveError(status: status, message: "Google не дал доступ (\(GoogleClient.reason(data, status)))")
        }
        Tokens.save(t)
        isConnected = true
        log("Google Drive: вход выполнен")
        return true
    }

    /// Signs out; this device's file is taken off Drive first.
    func disconnect() async {
        guard let t = Tokens.saved else { isConnected = false; return }
        await DriveSync.removeOwn(id: Prefs.deviceID)
        Tokens.save(nil)
        isConnected = false
        var snap = SnapshotStore.load()
        snap.others = []
        snap.syncedAt = nil
        SnapshotStore.save(snap)
        _ = try? await URLSession.shared.data(for: GoogleClient.form([("token", t.refresh)],
                                                                    url: "https://oauth2.googleapis.com/revoke"))
        log("Google Drive: отключён")
    }

    private func open(_ url: URL, scheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { c in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { back, error in
                if let back { c.resume(returning: back) } else {
                    c.resume(throwing: error ?? DriveError(status: 0, message: "Вход не завершён"))
                }
            }
            let a = Anchor()
            s.presentationContextProvider = a
            anchor = a
            session = s
            s.start()
        }
    }

    /// The code in the address Google came back with.
    static func code(from url: URL, state: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ n: String) -> String? { items.first { $0.name == n }?.value }
        guard value("state") == state else { throw DriveError(status: 0, message: "Ответ Google не от этого входа, попробуйте ещё раз") }
        if let e = value("error") {
            throw DriveError(status: 0, message: e == "access_denied" ? "Доступ к Google Drive не разрешён" : "Google: \(e)")
        }
        guard let code = value("code"), !code.isEmpty else { throw DriveError(status: 0, message: "Google не вернул код входа") }
        return code
    }

    private static func random(_ n: Int) -> String {
        var b = [UInt8](repeating: 0, count: n)
        _ = SecRandomCopyBytes(kSecRandomDefault, n, &b)
        return Data(b).base64URL
    }
}

private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            #if canImport(UIKit)
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows).first { $0.isKeyWindow } ?? ASPresentationAnchor()
            #else
            NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor()
            #endif
        }
    }
}
