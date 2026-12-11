import AppKit
import Combine
import Darwin
import ScreenSaver
import SwiftUI

/// Asks the app for the current session on localhost. The screen saver runs
/// in Apple's sandboxed engine, which can use the network but cannot read the
/// app's files.
enum SessionFeed {
    static func fetch() -> Data? {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        var tv = timeval(tv_sec: 1, tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, size)
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, size)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = SessionServer.port.bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let connected = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard connected == 0 else { return nil }

        "GET\n".withCString { _ = send(fd, $0, 4, 0) }

        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 32 * 1024)
        while true {
            let n = read(fd, &buffer, buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data.isEmpty ? nil : data
    }
}

/// The screen saver clock. It keeps its own time, so the words keep moving
/// even when the app is closed or slow to answer.
final class SaverModel: ObservableObject {
    static let shared = SaverModel()

    @Published private(set) var session: Session
    @Published private(set) var now = Date()

    private var clock: Timer?
    private var poll: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "LyricDreams.SaverFeed")
    private var running = false

    private init() {
        session = SessionStore.loadNewest() ?? Session.empty()
    }

    func start() {
        guard !running else { return }
        running = true

        if let stored = SessionStore.loadNewest(), !stored.lines.isEmpty {
            session = stored
        } else {
            session = SessionStore.loadNewest() ?? session
        }

        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.now = Date() }
        }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer

        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: .milliseconds(500), leeway: .milliseconds(100))
        source.setEventHandler { [weak self] in
            guard let self else { return }
            if let data = SessionFeed.fetch(),
               let decoded = try? JSONDecoder().decode(Session.self, from: data) {
                DispatchQueue.main.async {
                    if self.session != decoded { self.session = decoded }
                }
            } else {
                DispatchQueue.main.async { self.useFile() }
            }
        }
        source.resume()
        poll = source
    }

    func stop() {
        running = false
        clock?.invalidate()
        clock = nil
        poll?.cancel()
        poll = nil
    }

    /// The app is not answering: use the last session file if it is fresh,
    /// otherwise hold the last real words still.
    private func useFile() {
        guard let stored = SessionStore.loadNewest() else { return }
        if SessionStore.isFresh(stored) {
            if session != stored { session = stored }
        } else if session.isPlaying {
            var frozen = session
            frozen.position = session.position(at: now)
            frozen.isPlaying = false
            session = frozen
        }
    }
}

struct SaverRoot: View {
    @ObservedObject private var model = SaverModel.shared

    var body: some View {
        LyricsStage(session: model.session, time: model.now)
    }
}

@objc(LyricDreamsSaverView)
public final class LyricDreamsSaverView: ScreenSaverView {
    private var hosting: NSHostingView<SaverRoot>?

    public override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        let host = NSHostingView(rootView: SaverRoot())
        host.frame = bounds
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        hosting = host
    }

    public override func startAnimation() {
        super.startAnimation()
        hosting?.frame = bounds
        SaverModel.shared.start()
    }

    public override func stopAnimation() {
        super.stopAnimation()
        SaverModel.shared.stop()
    }

    public override func animateOneFrame() {
        // SwiftUI drives the animation with its own timer.
    }

    public override var hasConfigureSheet: Bool { false }
}
