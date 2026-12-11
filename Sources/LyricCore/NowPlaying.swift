import Foundation
import AppKit

/// What Apple Music reports right now.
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

/// Reads Apple Music through its scripting interface.
/// AppleScript is the only supported route: direct MediaRemote reads were
/// blocked for third party apps in macOS 15.4.
///
/// The script runs through `/usr/bin/osascript` so that a stuck scripting
/// bridge can be killed by a timeout instead of freezing the app.
public final class MusicReader: @unchecked Sendable {
    private let lock = NSLock()
    private var failure: String?

    public init() {}

    /// The reason the last read failed, in words a user can act on.
    public var lastFailure: String? {
        lock.lock(); defer { lock.unlock() }
        return failure
    }

    private func setFailure(_ text: String?) {
        lock.lock(); failure = text; lock.unlock()
    }

    public var isMusicRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.apple.Music" }
    }

    private static let stateScript = """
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

    /// Blocking call. Run it off the main thread.
    public func read() -> NowPlayingSnapshot? {
        guard isMusicRunning else {
            setFailure(nil)
            return nil
        }

        let result = Self.runOSAScript(Self.stateScript)
        switch result {
        case .failure(let message):
            setFailure(Self.friendly(message))
            return nil
        case .success(let text):
            setFailure(nil)
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }

            let parts = trimmed.components(separatedBy: String(UnicodeScalar(31)!))
            guard parts.count >= 6 else {
                setFailure("Apple Music sent unexpected data")
                return nil
            }
            let title = parts[0].trimmingCharacters(in: .whitespaces)
            let artist = parts[1].trimmingCharacters(in: .whitespaces)
            let album = parts[2].trimmingCharacters(in: .whitespaces)
            let duration = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
            let position = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
            let state = parts[5].lowercased()
            let persistentID = parts.count > 6 ? parts[6] : ""

            var track = Track(title: title, artist: artist, album: album, duration: duration)
            if !persistentID.isEmpty { track.artworkPath = artworkPath(for: persistentID) }

            return NowPlayingSnapshot(
                track: track,
                position: position,
                isPlaying: state.contains("playing"),
                artwork: nil
            )
        }
    }

    /// Turns an AppleScript error into advice.
    private static func friendly(_ message: String) -> String {
        let flat = message.replacingOccurrences(of: "\n", with: " ")
        if flat.contains("-1743") || flat.lowercased().contains("not authorized") {
            return "Allow LyricDreams to control Music: System Settings › Privacy & Security › Automation, then restart the app"
        }
        if flat.contains("-600") {
            return "Apple Music is not responding. Quit and reopen Apple Music"
        }
        if flat.contains("-1728") {
            return "Apple Music has nothing loaded. Start a song"
        }
        return "Cannot read Apple Music: " + flat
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
            return .failure("Apple Music did not answer in time (-600)")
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

    /// Writes the album artwork of the current track to a file once per track.
    private func artworkPath(for id: String) -> String? {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("LyricDreams/Artwork", isDirectory: true)
        guard let dir else { return nil }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = id.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        let path = dir.appendingPathComponent("\(safe).png").path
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
