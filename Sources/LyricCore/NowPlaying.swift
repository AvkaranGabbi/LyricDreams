import Foundation
import AppKit

/// The players LyricDreams can follow.
public enum PlayerSource: CaseIterable, Sendable {
    case appleMusic, spotify

    public var name: String { self == .appleMusic ? "Apple Music" : "Spotify" }
    var scriptName: String { self == .appleMusic ? "Music" : "Spotify" }
    var bundleID: String { self == .appleMusic ? "com.apple.Music" : "com.spotify.client" }

    public var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }
}

/// What the active player reports right now.
public struct NowPlayingSnapshot: Sendable {
    public var track: Track
    public var position: Double
    public var isPlaying: Bool
    public var artwork: Data?

    public init(track: Track, position: Double, isPlaying: Bool, artwork: Data? = nil) {
        self.track = track
        self.position = position
        self.isPlaying = isPlaying
        self.artwork = artwork
    }
}

/// Reads Apple Music and Spotify through their scripting interfaces.
/// AppleScript is the only supported route: direct MediaRemote reads were
/// blocked for third party apps in macOS 15.4.
///
/// The script runs through `/usr/bin/osascript` so that a stuck scripting
/// bridge can be killed by a timeout instead of freezing the app.
public final class MusicReader: @unchecked Sendable {
    private let lock = NSLock()
    private var failure: String?
    private var activeSource: PlayerSource = .appleMusic

    public init() {}

    /// The reason the last read failed, in words a user can act on.
    public var lastFailure: String? {
        lock.lock(); defer { lock.unlock() }
        return failure
    }

    private func setFailure(_ text: String?) {
        lock.lock(); failure = text; lock.unlock()
    }

    public var isAnyPlayerRunning: Bool {
        PlayerSource.allCases.contains { $0.isRunning }
    }

    private var lastSource: PlayerSource {
        get { lock.lock(); defer { lock.unlock() }; return activeSource }
        set { lock.lock(); activeSource = newValue; lock.unlock() }
    }

    private static let musicScript = """
    set sep to (ASCII character 31)
    tell application "Music"
        if player state is stopped then return ""
        set tr to current track
        set tn to name of tr
        set ar to artist of tr
        set al to album of tr
        set du to duration of tr
        set pp to player position
        set ps to (player state as text)
        try
            set pid to persistent ID of tr
        on error
            set pid to ""
        end try
        return tn & sep & ar & sep & al & sep & (du as text) & sep & (pp as text) & sep & ps & sep & pid
    end tell
    """

    // Spotify gives duration in milliseconds, but position in seconds.
    private static let spotifyScript = """
    set sep to (ASCII character 31)
    tell application "Spotify"
        if player state is stopped then return ""
        set tr to current track
        set tn to name of tr
        set ar to artist of tr
        set al to album of tr
        set du to duration of tr
        set pp to player position
        set ps to (player state as text)
        set pid to id of tr
        try
            set au to artwork url of tr
        on error
            set au to ""
        end try
        return tn & sep & ar & sep & al & sep & (du as text) & sep & (pp as text) & sep & ps & sep & pid & sep & au
    end tell
    """

    /// Blocking call. Run it off the main thread.
    /// A player that is playing wins. Otherwise the last one used is shown.
    public func read() -> NowPlayingSnapshot? {
        let last = lastSource
        let order = [last] + PlayerSource.allCases.filter { $0 != last }
        var paused: (PlayerSource, NowPlayingSnapshot)?
        var error: String?

        for source in order where source.isRunning {
            let script = source == .appleMusic ? Self.musicScript : Self.spotifyScript
            switch Self.runOSAScript(script) {
            case .failure(let message):
                error = error ?? Self.friendly(message, source)
            case .success(let text):
                guard let snapshot = parse(text, source: source) else { continue }
                if snapshot.isPlaying {
                    lastSource = source
                    setFailure(nil)
                    return snapshot
                }
                if paused == nil { paused = (source, snapshot) }
            }
        }

        if let (source, snapshot) = paused {
            lastSource = source
            setFailure(nil)
            return snapshot
        }
        setFailure(error)
        return nil
    }

    private func parse(_ text: String, source: PlayerSource) -> NowPlayingSnapshot? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.components(separatedBy: String(UnicodeScalar(31)!))
        guard parts.count >= 6 else { return nil }

        let id = parts.count > 6 ? parts[6] : ""
        if id.hasPrefix("spotify:ad:") { return nil }

        func number(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        var duration = number(parts[3])
        if source == .spotify { duration /= 1000 }

        var track = Track(title: parts[0].trimmingCharacters(in: .whitespaces),
                          artist: parts[1].trimmingCharacters(in: .whitespaces),
                          album: parts[2].trimmingCharacters(in: .whitespaces),
                          duration: duration)
        if !id.isEmpty {
            switch source {
            case .appleMusic: track.artworkPath = artworkPath(for: id)
            case .spotify: track.artworkPath = spotifyArtworkPath(for: id, url: parts.count > 7 ? parts[7] : "")
            }
        }

        return NowPlayingSnapshot(track: track,
                                  position: number(parts[4]),
                                  isPlaying: parts[5].lowercased().contains("playing"),
                                  artwork: nil)
    }

    /// Turns an AppleScript error into advice.
    private static func friendly(_ message: String, _ source: PlayerSource) -> String {
        let flat = message.replacingOccurrences(of: "\n", with: " ")
        let name = source.name
        if flat.contains("-1743") || flat.lowercased().contains("not authorized") {
            return "Allow LyricDreams to control \(source.scriptName): System Settings › Privacy & Security › Automation, then restart the app"
        }
        if flat.contains("-600") {
            return "\(name) is not responding. Quit and reopen \(name)"
        }
        if flat.contains("-1728") {
            return "\(name) has nothing loaded. Start a song"
        }
        return "Cannot read \(name): " + flat
    }

    // MARK: - Process helper

    private enum ScriptResult {
        case success(String)
        case failure(String)
    }

    private static func runOSAScript(_ source: String, timeout: TimeInterval = 6) -> ScriptResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]

        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err

        do {
            try process.run()
        } catch {
            return .failure("osascript did not start: \(error.localizedDescription)")
        }

        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        if done.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            return .failure("The player did not answer in time (-600)")
        }

        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        let outText = String(data: outData, encoding: .utf8) ?? ""
        let errText = String(data: errData, encoding: .utf8) ?? ""

        if process.terminationStatus == 0 {
            return .success(outText)
        }
        let message = errText.isEmpty ? outText : errText
        return .failure(message.isEmpty ? "osascript failed with code \(process.terminationStatus)" : message)
    }

    // MARK: - Artwork

    private func artworkFile(_ id: String, _ ext: String) -> String? {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LyricDreams/Artwork", isDirectory: true)
        guard let dir else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = id.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return dir.appendingPathComponent("\(safe).\(ext)").path
    }

    /// Spotify hands out a web address for the cover, so download it once per track.
    private func spotifyArtworkPath(for id: String, url: String) -> String? {
        guard let path = artworkFile(id, "jpg") else { return nil }
        if FileManager.default.fileExists(atPath: path) { return path }
        guard let remote = URL(string: url), remote.scheme == "https",
              let data = try? Data(contentsOf: remote),
              (try? data.write(to: URL(fileURLWithPath: path), options: .atomic)) != nil
        else { return nil }
        return path
    }

    /// Writes the album artwork of the current track to a file once per track.
    private func artworkPath(for id: String) -> String? {
        guard let path = artworkFile(id, "png") else { return nil }
        if FileManager.default.fileExists(atPath: path) { return path }

        // Base64 keeps the raw artwork safe across the text pipe.
        let script = """
        tell application "Music"
            try
                set t to current track
                if (count of artworks of t) is 0 then return ""
                set d to raw data of artwork 1 of t
            on error
                return ""
            end try
        end tell
        set f to (POSIX file "\(path)")
        set fh to open for access f with write permission
        set eof fh to 0
        write d to fh
        close access fh
        return "ok"
        """
        switch Self.runOSAScript(script, timeout: 8) {
        case .success:
            return FileManager.default.fileExists(atPath: path) ? path : nil
        case .failure:
            return nil
        }
    }
}

// MARK: - Artwork loading

@MainActor
public final class ArtworkCache {
    public static let shared = ArtworkCache()
    private var cache: [String: NSImage] = [:]
    private var order: [String] = []

    public func image(path: String?) -> NSImage? {
        guard let path, !path.isEmpty else { return nil }
        if let hit = cache[path] { return hit }
        guard let img = NSImage(contentsOfFile: path) else { return nil }
        cache[path] = img
        order.append(path)
        if order.count > 6 {
            let old = order.removeFirst()
            cache[old] = nil
        }
        return img
    }
}
