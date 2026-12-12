import AppKit
import SwiftUI
import LyricCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = PlayerModel()
    private var overlay: OverlayController!
    private var glow: EdgeGlowController!
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem!
    private var writerTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay = OverlayController(model: model)
        glow = EdgeGlowController(model: model)
        model.onLevelChange = { [weak self] _ in
            self?.overlay.applyLevel()
            self?.glow.update()
        }

        setupStatusItem()
        overlay.show()
        glow.update()
        model.start()

        SessionStore.write(model.session)
        SessionServer.shared.update(model.session)
        let beat = glow.beat
        SessionServer.shared.beatAge = { beat.age }
        SessionServer.shared.start()
        writerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let session = self.model.session
                SessionStore.write(session)
                SessionServer.shared.update(session)
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stop()
        writerTask?.cancel()
    }

    // MARK: - Menu bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "LyricDreams")
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        rebuildMenu()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    private func rebuildMenu() {
        guard let menu = statusItem.menu else { return }
        menu.removeAllItems()

        let track = model.session.track
        let idle = model.status.isEmpty ? "Nothing playing" : model.status
        let header = NSMenuItem(title: track.isReal ? "\(track.title) — \(track.artist)" : idle,
                                action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let showItem = NSMenuItem(title: "Show lyrics", action: #selector(toggleVisible), keyEquivalent: "")
        showItem.target = self
        showItem.state = model.isVisible ? .on : .off
        menu.addItem(showItem)

        let glowItem = NSMenuItem(title: "Edge light", action: #selector(toggleGlow), keyEquivalent: "")
        glowItem.target = self
        glowItem.state = model.settings.edgeLight.enabled ? .on : .off
        menu.addItem(glowItem)

        let effectsItem = NSMenuItem(title: "Effect", action: nil, keyEquivalent: "")
        let effectsMenu = NSMenu()
        for effect in LyricEffect.allCases {
            let item = NSMenuItem(title: effect.title, action: #selector(selectEffect(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = effect.rawValue
            item.state = model.settings.effect == effect ? .on : .off
            effectsMenu.addItem(item)
        }
        effectsItem.submenu = effectsMenu
        menu.addItem(effectsItem)

        let demoItem = NSMenuItem(title: "Demo lyrics", action: #selector(toggleDemo), keyEquivalent: "")
        demoItem.target = self
        demoItem.state = model.demoMode ? .on : .off
        menu.addItem(demoItem)

        let reloadItem = NSMenuItem(title: "Reload lyrics", action: #selector(reloadLyrics), keyEquivalent: "r")
        reloadItem.target = self
        menu.addItem(reloadItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let saverItem = NSMenuItem(title: "Open Screen Saver settings (lock screen)…", action: #selector(openSaverSettings), keyEquivalent: "")
        saverItem.target = self
        menu.addItem(saverItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit LyricDreams", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    @objc private func toggleVisible() {
        model.setVisible(!model.isVisible)
        if model.isVisible { overlay.show() }
    }

    @objc private func toggleGlow() {
        model.settings.edgeLight.enabled.toggle()
    }

    @objc private func selectEffect(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let effect = LyricEffect(rawValue: raw) else { return }
        model.settings.effect = effect
    }

    @objc private func toggleDemo() {
        model.demoMode.toggle()
        if model.demoMode {
            let demo = Session.demo(settings: model.settings)
            SessionStore.write(demo)
        }
    }

    @objc private func reloadLyrics() {
        LyricsCacheWipe.wipe()
        model.reloadLyrics()
    }

    @objc private func openSaverSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 560),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered,
                                  defer: false)
            window.title = "LyricDreams"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsRoot(model: model, beat: glow.beat))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

enum LyricsCacheWipe {
    static func wipe() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LyricDreams/Lyrics", isDirectory: true)
        guard let dir else { return }
        try? FileManager.default.removeItem(at: dir)
    }
}
