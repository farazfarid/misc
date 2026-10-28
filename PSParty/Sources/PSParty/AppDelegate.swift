import AppKit
import ServiceManagement

/// PS Party: the menu-bar front door to the PlayStation App on Mac.apk.
/// On every start it brings Mac.apk (with the PlayStation fixes), Aurora
/// Store and the PS App up to date, then opens the PS App.
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum Phase: Equatable {
        case checking
        case updatingMacApk
        case updatingAurora
        case waitingForPSApp(String)   // Play version the user is updating to in Aurora
        case ready
        case failed(String)
    }

    private var statusItem: NSStatusItem!
    private var phase: Phase = .checking { didSet { refreshIcon() } }
    private var lastCheck: Date?
    private var updateTask: Task<Void, Never>?
    private var waitTimer: Timer?

    private let openOnStartKey = "openPSAppOnStart"
    private var openOnStart: Bool {
        get { UserDefaults.standard.object(forKey: openOnStartKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: openOnStartKey) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        Notifier.shared.setUp()

        // Mac.apk apps post no reliable launch/quit notifications (see
        // MacApk.isRunning), so the running icon follows a slow poll.
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refreshIcon() }
        refreshIcon()
        runUpdates(thenOpen: openOnStart)
    }

    // MARK: - Start sequence

    private func runUpdates(thenOpen: Bool) {
        guard updateTask == nil else { return }
        updateTask = Task { @MainActor in
            defer { updateTask = nil; lastCheck = Date() }
            guard MacApk.isInstalled, let ps = MacApk.installed(MacApk.psAppPackage) else {
                phase = .failed("Mac.apk oder die PS App ist nicht installiert")
                alert("Mac.apk oder die PS App ist nicht installiert. Installiere Mac.apk nach /Applications und die PS App darin.")
                return
            }
            phase = .checking

            async let macCheck = background { MacApkUpdate.check() }
            async let playVersion = PSAppUpdate.latestVersion()
            async let auroraLatest = AuroraUpdate.latest()

            // 1. Mac.apk first: an install restarts every Mac.apk app.
            switch await macCheck {
            case .available(let what) where !MacApk.isRunning(ps.bundle):
                phase = .updatingMacApk
                Notifier.shared.post("Mac.apk wird aktualisiert",
                                     "Neue Version mit PS-Fixes wird gebaut, das dauert etwa 10 Minuten.")
                NSLog("PS Party: Mac.apk update: %@", what)
                if await background({ MacApkUpdate.install() }) {
                    Notifier.shared.post("Mac.apk aktualisiert", "Die neue Version mit PS-Fixes ist installiert.")
                } else {
                    Notifier.shared.post("Mac.apk-Update fehlgeschlagen",
                                         "Die bisherige Version bleibt installiert. Klicke für das Log.",
                                         onClick: { NSWorkspace.shared.open(MacApk.updaterLog) })
                }
            case .conflict:
                Notifier.shared.post("Mac.apk-Update braucht Hilfe",
                                     "Die neue Mac.apk-Version kollidiert mit den PS-Fixes. Die bisherige Version bleibt.",
                                     onClick: { NSWorkspace.shared.open(MacApk.updaterLog) })
            case .unavailable(let why):
                NSLog("PS Party: Mac.apk update check unavailable: %@", why)
            default:
                break
            }

            // 2. Aurora Store from F-Droid.
            if let aurora = MacApk.installed(MacApk.auroraPackage),
               let latest = await auroraLatest,
               Version.isNewer(latest.versionName, than: aurora.versionName),
               !MacApk.isRunning(aurora.bundle) {
                phase = .updatingAurora
                do {
                    try await AuroraUpdate.install(latest)
                    Notifier.shared.post("Aurora Store aktualisiert", "Version \(latest.versionName) ist installiert.")
                } catch {
                    Notifier.shared.post("Aurora-Update fehlgeschlagen", "\(error)")
                }
            }

            // 3. The PS App: Aurora installs it (with Touch ID); we wait for it.
            if let current = MacApk.installed(MacApk.psAppPackage),
               let play = await playVersion,
               Version.isNewer(play, than: current.versionName),
               let aurora = MacApk.installed(MacApk.auroraPackage) {
                phase = .waitingForPSApp(play)
                MacApk.open(aurora.bundle)
                Notifier.shared.post("PS App \(play) ist da",
                                     "Aktualisiere sie in Aurora Store (Meine Apps → Updates). Danach startet sie von selbst.")
                waitForPSApp(play, thenOpen: thenOpen)
                return
            }

            phase = .ready
            if thenOpen { openPSApp() }
        }
    }

    /// Polls Mac.apk's registry until Aurora's install shows up (or 20 min).
    private func waitForPSApp(_ version: String, thenOpen: Bool) {
        let deadline = Date().addingTimeInterval(20 * 60)
        waitTimer?.invalidate()
        waitTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let now = MacApk.installed(MacApk.psAppPackage)?.versionName ?? ""
            if !Version.isNewer(version, than: now) {
                t.invalidate()
                self.phase = .ready
                Notifier.shared.post("PS App aktualisiert", "Version \(now) ist installiert.")
                if thenOpen { self.openPSApp() }
            } else if Date() > deadline {
                t.invalidate()
                self.phase = .ready
            }
        }
    }

    private func background<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async { cont.resume(returning: work()) }
        }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let status = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        if let lastCheck {
            let f = DateFormatter(); f.dateStyle = .none; f.timeStyle = .short
            let sub = NSMenuItem(title: "Zuletzt geprüft: \(f.string(from: lastCheck))", action: nil, keyEquivalent: "")
            sub.isEnabled = false
            menu.addItem(sub)
        }
        menu.addItem(.separator())

        let open = item(psAppRunning ? "PS App zeigen" : "PS App öffnen", #selector(openPSAppAction), key: "p")
        menu.addItem(open)
        if case .waitingForPSApp = phase {
            menu.addItem(item("Ohne Update starten", #selector(skipUpdate)))
        }
        let check = item("Nach Updates suchen", #selector(checkNow), key: "u")
        check.isEnabled = updateTask == nil
        menu.addItem(check)
        menu.addItem(item("Aurora Store öffnen", #selector(openAurora)))

        menu.addItem(.separator())
        let login = item("Beim Anmelden starten", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        let auto = item("PS App beim Start öffnen", #selector(toggleOpenOnStart))
        auto.state = openOnStart ? .on : .off
        menu.addItem(auto)
        menu.addItem(item("Update-Log anzeigen", #selector(showLog)))
        menu.addItem(.separator())
        menu.addItem(item("PS Party beenden", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private var psAppRunning: Bool {
        guard let ps = MacApk.installed(MacApk.psAppPackage) else { return false }
        return MacApk.isRunning(ps.bundle)
    }

    private var statusText: String {
        switch phase {
        case .checking: return "Suche nach Updates…"
        case .updatingMacApk: return "Mac.apk wird aktualisiert (ca. 10 Min.)…"
        case .updatingAurora: return "Aurora Store wird aktualisiert…"
        case .waitingForPSApp(let v): return "Warte auf PS App \(v) aus Aurora…"
        case .failed(let why): return "Fehler: \(why)"
        case .ready:
            let v = MacApk.installed(MacApk.psAppPackage)?.versionName ?? "?"
            return psAppRunning ? "PS App \(v) läuft" : "Bereit · PS App \(v)"
        }
    }

    private func refreshIcon() {
        let symbol: String
        switch phase {
        case .checking, .updatingMacApk, .updatingAurora, .waitingForPSApp: symbol = "arrow.triangle.2.circlepath"
        case .failed: symbol = "exclamationmark.triangle"
        case .ready: symbol = psAppRunning ? "gamecontroller.fill" : "gamecontroller"
        }
        statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "PS Party")
    }

    // MARK: - Actions

    private func openPSApp() {
        guard let ps = MacApk.installed(MacApk.psAppPackage) else { return }
        MacApk.open(ps.bundle)
    }

    @objc private func openPSAppAction() {
        if case .waitingForPSApp = phase { skipUpdate() } else { openPSApp() }
    }

    @objc private func skipUpdate() {
        waitTimer?.invalidate()
        phase = .ready
        openPSApp()
    }

    @objc private func checkNow() { runUpdates(thenOpen: false) }

    @objc private func openAurora() {
        if let aurora = MacApk.installed(MacApk.auroraPackage) { MacApk.open(aurora.bundle) }
        else { alert("Aurora Store ist nicht in Mac.apk installiert.") }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            alert("Anmeldeobjekt konnte nicht geändert werden: \(error.localizedDescription)")
        }
    }

    @objc private func toggleOpenOnStart() { openOnStart.toggle() }

    @objc private func showLog() {
        if FileManager.default.fileExists(atPath: MacApk.updaterLog.path) {
            NSWorkspace.shared.open(MacApk.updaterLog)
        } else {
            alert("Noch kein Update-Log vorhanden.")
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func alert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "PS Party"
        alert.informativeText = message
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
