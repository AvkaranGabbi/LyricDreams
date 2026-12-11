import AppKit
import SwiftUI
import LyricCore

struct OverlayRoot: View {
    @ObservedObject var model: PlayerModel

    var body: some View {
        LyricsStage(session: model.session)
            .opacity(model.isVisible ? 1 : 0)
    }
}

@MainActor
final class OverlayController {
    private let model: PlayerModel
    private var windows: [NSWindow] = []

    init(model: PlayerModel) {
        self.model = model
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuild() }
        }
    }

    func show() {
        rebuild()
    }

    func hide() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
    }

    func applyLevel() {
        let level = Self.level(for: model.settings.placement)
        windows.forEach {
            $0.level = level
            $0.ignoresMouseEvents = true
        }
    }

    static func level(for placement: Placement) -> NSWindow.Level {
        switch placement {
        case .aboveAll:
            return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)))
        case .desktop:
            return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
        case .window:
            return .normal
        }
    }

    private func rebuild() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()

        let level = Self.level(for: model.settings.placement)
        for screen in NSScreen.screens {
            let window = NSWindow(contentRect: screen.frame,
                                  styleMask: [.borderless],
                                  backing: .buffered,
                                  defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.isMovable = false
            window.animationBehavior = .none
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.level = level
            window.setFrame(screen.frame, display: true)
            window.contentView = NSHostingView(rootView: OverlayRoot(model: model))
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            windows.append(window)
        }
    }
}
