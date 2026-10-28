import Foundation
import CryptoKit

/// Mac.apk itself: the fork with the PlayStation fixes, kept current with
/// upstream by scripts/psparty_autoupdate.sh (the same script the LaunchAgent
/// runs every 3 hours). PS Party only asks it first, so a launch never waits
/// for a build that is not needed.
enum MacApkUpdate {
    enum Check {
        case upToDate
        case available(String)   // the script's own one-line description
        case conflict            // upstream collides with the fixes; needs a human
        case unavailable(String) // script missing or failed
    }

    static func check() -> Check {
        guard FileManager.default.fileExists(atPath: MacApk.updaterScript.path) else {
            return .unavailable("Update-Skript fehlt (\(MacApk.updaterScript.path))")
        }
        // PS Party asks BEFORE it opens the PS App. If a Mac.apk app is open
        // anyway (started by hand), the script reports it and an install
        // waits rather than closing it.
        let r = Shell.run(URL(fileURLWithPath: "/bin/bash"), [MacApk.updaterScript.path, "--check"])
        let out = r.output
        if out.contains("conflicts") { return .conflict }
        if out.contains("would wait") { return .available("wartet, bis Mac.apk-Apps geschlossen sind") }
        if let line = out.split(separator: "\n").last(where: { $0.hasPrefix("would ") }) {
            return .available(String(line))
        }
        if out.contains("up to date") { return .upToDate }
        return .unavailable(out.split(separator: "\n").last.map(String.init) ?? "Exit \(r.status)")
    }

    /// Merges upstream, builds and installs (about ten minutes). True when
    /// the installed commit changed.
    static func install() -> Bool {
        let state = MacApk.updaterScript
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("installed-commit")
        let before = try? String(contentsOf: state, encoding: .utf8)
        let r = Shell.run(URL(fileURLWithPath: "/bin/bash"), [MacApk.updaterScript.path])
        let after = try? String(contentsOf: state, encoding: .utf8)
        return r.succeeded && after != nil && after != before
    }
}

/// The PS App's current version on Google Play. The store page embeds it as
/// [[["26.10.0"]] (the same field the open-source play-scraper libraries
/// read). Updating itself goes through Aurora Store inside Mac.apk, because
/// only Aurora can fetch the APK from Play, and Mac.apk asks for Touch ID on
/// every store install by design.
enum PSAppUpdate {
    static let storeURL = URL(string: "https://play.google.com/store/apps/details?id=\(MacApk.psAppPackage)&hl=en&gl=US")!

    static func latestVersion() async -> String? {
        var req = URLRequest(url: storeURL, timeoutInterval: 20)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8),
              let m = html.firstMatch(of: #/\[\[\["(\d+(?:\.\d+)+)"\]\]/#) else { return nil }
        return String(m.1)
    }
}

/// Aurora Store comes from F-Droid. A newer build is downloaded, checked
/// against the SHA-256 in F-Droid's signed index, and installed through
/// Mac.apk's own install helper (the same path as installing an APK by hand).
enum AuroraUpdate {
    struct Latest { let versionName: String; let versionCode: Int }

    static func latest() async -> Latest? {
        let url = URL(string: "https://f-droid.org/api/v1/packages/\(MacApk.auroraPackage)")!
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = root["suggestedVersionCode"] as? Int,
              let pkgs = root["packages"] as? [[String: Any]],
              let name = pkgs.first(where: { $0["versionCode"] as? Int == code })?["versionName"] as? String
        else { return nil }
        return Latest(versionName: name, versionCode: code)
    }

    enum Failure: Error, CustomStringConvertible {
        case download, hashUnknown, hashMismatch, install(String)
        var description: String {
            switch self {
            case .download: return "Download von F-Droid fehlgeschlagen"
            case .hashUnknown: return "Prüfsumme nicht im F-Droid-Index gefunden"
            case .hashMismatch: return "Prüfsumme stimmt nicht, nicht installiert"
            case .install(let m): return "Installation fehlgeschlagen: \(m)"
            }
        }
    }

    static func install(_ latest: Latest) async throws {
        let apkURL = URL(string: "https://f-droid.org/repo/\(MacApk.auroraPackage)_\(latest.versionCode).apk")!
        let indexURL = URL(string: "https://f-droid.org/repo/index-v2.json")!
        guard let (apk, _) = try? await URLSession.shared.data(from: apkURL), !apk.isEmpty else { throw Failure.download }
        guard let (index, _) = try? await URLSession.shared.data(from: indexURL),
              let root = try? JSONSerialization.jsonObject(with: index) as? [String: Any],
              let pkgs = root["packages"] as? [String: Any],
              let pkg = pkgs[MacApk.auroraPackage] as? [String: Any],
              let versions = pkg["versions"] as? [String: Any],
              let entry = versions.values.compactMap({ $0 as? [String: Any] }).first(where: {
                  (($0["manifest"] as? [String: Any])?["versionCode"] as? Int) == latest.versionCode
              }),
              let expected = (entry["file"] as? [String: Any])?["sha256"] as? String
        else { throw Failure.hashUnknown }
        let actual = SHA256.hash(data: apk).map { String(format: "%02x", $0) }.joined()
        guard actual == expected.lowercased() else { throw Failure.hashMismatch }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("psparty-aurora-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("\(MacApk.auroraPackage)_\(latest.versionCode).apk")
        try apk.write(to: file)
        let r = Shell.run(MacApk.installHelper, ["install", "--apk", file.path, "--source", "gui", "--json"])
        guard r.succeeded, r.output.contains("\"status\":\"success\"") else {
            throw Failure.install(r.output.split(separator: "\n").last.map(String.init) ?? "Exit \(r.status)")
        }
    }
}
