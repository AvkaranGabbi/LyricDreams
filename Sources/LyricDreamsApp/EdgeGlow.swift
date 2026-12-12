import AppKit
import SwiftUI
import LyricCore

/// One click-through window per screen, kept above other windows.
@MainActor
final class EdgeGlowController {
    let beat = BeatMonitor()
    private let model: PlayerModel
    private var windows: [NSWindow] = []
    private var timer: Timer?
    private var drawn: EdgeGlow?
    private var activity: NSObjectProtocol?

    init(model: PlayerModel) {
        self.model = model
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.close()
                self?.update()
            }
        }

        // Listening can stop when the screen saver or lock screen comes up,
        // so start it afresh whenever that state changes.
        for name in ["com.apple.screensaver.didstart", "com.apple.screensaver.didstop",
                     "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(
                forName: Notification.Name(name), object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.beat.stop()
                    self?.update()
                }
            }
        }
    }

    func update() {
        let glow = model.settings.edgeLight
        keepAwake(glow.enabled && glow.followsBeat)
        guard glow.enabled else {
            close()
            beat.stop()
            return
        }

        if windows.isEmpty {
            windows = NSScreen.screens.map { makeWindow(on: $0) }
            drawn = nil
        }
        if drawn != glow {
            drawn = glow
            windows.forEach { ($0.contentView as? NSHostingView<EdgeGlowView>)?.rootView = EdgeGlowView(glow: glow) }
        }

        if glow.followsBeat {
            beat.start()
            startTimer()
        } else {
            beat.stop()
            timer?.invalidate()
            timer = nil
        }
        applyOpacity()
    }

    /// Stops macOS slowing the app down while the screen saver covers it.
    private func keepAwake(_ on: Bool) {
        if on, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Following the beat")
        } else if !on, let current = activity {
            ProcessInfo.processInfo.endActivity(current)
            activity = nil
        }
    }

    private func makeWindow(on screen: NSScreen) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.level = .statusBar
        window.contentView = NSHostingView(rootView: EdgeGlowView(glow: model.settings.edgeLight))
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        return window
    }

    private func startTimer() {
        guard timer == nil else { return }
        let new = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyOpacity() }
        }
        RunLoop.main.add(new, forMode: .common)
        timer = new
    }

    private func applyOpacity() {
        let glow = model.settings.edgeLight
        let level = glow.followsBeat ? 0.25 + 0.75 * beat.pulse : 1
        windows.forEach { $0.alphaValue = CGFloat(glow.brightness * level) }
    }

    private func close() {
        timer?.invalidate()
        timer = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }
}
