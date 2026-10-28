import AppKit

/// Everything PS Party needs to know about the local Mac.apk install: where
/// the apps are, which version of each is installed, and whether one is
/// running. Read from Mac.apk's own registry, so a PS App that Aurora updated
/// (new version, same bundle) is picked up without any bookkeeping here.
enum MacApk {
    static let psAppPackage = "com.scee.psxandroid"
    static let auroraPackage = "com.aurora.store"

    static let app = URL(fileURLWithPath: "/Applications/Mac.apk.app")
    static let installHelper = app.appendingPathComponent("Contents/bin/macapk-installhelper")
    private static let support = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support")
    static let registry = support.appendingPathComponent("Mac.apk/installed_apps.json")

    /// The auto-update checkout the LaunchAgent uses; outside ~/Documents so
    /// background processes may read it.
    static let updaterScript = support
        .appendingPathComponent("Mac.apk-PSParty/src/scripts/psparty_autoupdate.sh")
    static let updaterLog = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/macapk-psparty-update.log")

    struct InstalledApp {
        let package: String
        let versionName: String
        let bundle: URL
    }

    static func installed(_ package: String) -> InstalledApp? {
        guard let data = try? Data(contentsOf: registry),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let apps = root["apps"] as? [[String: Any]] else { return nil }
        let rows = apps.filter {
            $0["package"] as? String == package && ($0["state"] as? String ?? "installed") == "installed"
        }
        // Several versions can be registered; the highest one is current.
        guard let row = rows.max(by: {
            Version.isNewer(($1["versionName"] as? String) ?? "", than: ($0["versionName"] as? String) ?? "")
        }),
              let name = row["versionName"] as? String,
              let path = row["bundlePath"] as? String else { return nil }
        return InstalledApp(package: package, versionName: name, bundle: URL(fileURLWithPath: path))
    }

    static var isInstalled: Bool { FileManager.default.fileExists(atPath: app.path) }

    /// A Mac.apk app runs as its bundle's executable, so match the process
    /// list by path. NSWorkspace is no help here: the per-app stub execs the
    /// runtime, LaunchServices then lists the app with pid -1 and does not
    /// reliably post launch/terminate notifications for it.
    static func isRunning(_ bundle: URL) -> Bool {
        Shell.run(URL(fileURLWithPath: "/usr/bin/pgrep"),
                  ["-f", bundle.standardizedFileURL.path + "/Contents/MacOS/"]).succeeded
    }

    static func open(_ bundle: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: bundle, configuration: config)
    }
}

enum Version {
    /// "26.10.0" vs "26.9.1": numeric, component by component.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        let y = b.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }
}
