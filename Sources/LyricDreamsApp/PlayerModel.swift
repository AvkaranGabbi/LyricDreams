import AppKit
import Combine
import LyricCore

@MainActor
final class PlayerModel: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            SettingsStore.save(settings)
            rebuildSession()
            onLevelChange?(settings.placement)
        }
    }

    @Published private(set) var session: Session
    @Published private(set) var isVisible = true
    @Published private(set) var status = "Waiting for Apple Music or Spotify"
    @Published var demoMode = false {
        didSet {
            if demoMode {
                session = Session.demo(settings: settings)
            } else {
                rebuildSession()
            }
        }
    }

    var onLevelChange: ((Placement) -> Void)?

    private let reader = MusicReader()
    private let provider = LyricsProvider.shared
    private var lines: [LyricLine] = []
    private var track = Track()
    private var anchorDate = Date()
    private var anchorPosition: Double = 0
    private var isPlaying = true
    private var pollTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?

    init() {
        let loaded = SettingsStore.load()
        settings = loaded
        session = Session.empty(settings: loaded)
        rebuildSession()
    }

    func start() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let reader = self.reader
                let snapshot = await Task.detached(priority: .utility) { reader.read() }.value
                await MainActor.run { self.apply(snapshot) }
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        lyricsTask?.cancel()
    }

    func reloadLyrics() {
        lyricsTask?.cancel()
        guard track.isReal else { return }
        let current = track
        lyricsTask = Task { [weak self] in
            let result = await LyricsProvider.shared.lyrics(for: current)
            guard let self, !Task.isCancelled else { return }
            await MainActor.run {
                guard self.track.signature == current.signature else { return }
                self.lines = result
                self.status = result.isEmpty ? "No synced lyrics found" : "Synced lyrics loaded"
                self.rebuildSession()
            }
        }
    }

    func setVisible(_ visible: Bool) {
        isVisible = visible
    }

    // MARK: - Apply player state

    private func apply(_ snapshot: NowPlayingSnapshot?) {
        if demoMode {
            status = "Demo mode"
            return
        }
        guard let snapshot else {
            if !reader.isAnyPlayerRunning {
                status = "Open Apple Music or Spotify"
            } else if let failure = reader.lastFailure {
                status = failure
            } else {
                status = "Nothing is playing. Start a song"
            }
            rebuildSession()
            return
        }

        let newTrack = snapshot.track
        let trackChanged = newTrack.signature != track.signature

        if trackChanged {
            track = newTrack
            lines = provider.cachedLyrics(for: newTrack) ?? []
            anchorPosition = snapshot.position
            anchorDate = Date()
            isPlaying = snapshot.isPlaying
            status = lines.isEmpty ? "Fetching lyrics…" : "Synced lyrics loaded"
            rebuildSession()
            if lines.isEmpty { reloadLyrics() }
            return
        }

        // Same track: keep the clock smooth, correct only when it drifts.
        let predicted = session.position(at: Date())
        let drift = abs(predicted - snapshot.position)
        if drift > 0.6 || snapshot.isPlaying != isPlaying {
            anchorPosition = snapshot.position
            anchorDate = Date()
        }
        track.artworkPath = newTrack.artworkPath ?? track.artworkPath
        isPlaying = snapshot.isPlaying
        status = isPlaying ? "Playing" : "Paused"
        if settings.showTitle || true {
            rebuildSession()
        }
    }

    private func rebuildSession() {
        if demoMode { return }
        if !track.isReal {
            session = Session.empty(settings: settings, status: status)
            return
        }
        session = Session(track: track,
                          position: anchorPosition,
                          anchor: anchorDate,
                          isPlaying: isPlaying,
                          lines: lines,
                          settings: settings,
                          status: status)
    }
}
