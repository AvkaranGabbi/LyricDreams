import Foundation

/// Writes the current session to disk so the screen saver (which runs in its
/// own process, outside the app) can draw the same lyrics on the lock screen.
public enum SessionStore {
    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("LyricDreams", isDirectory: true)
    }

    public static var fileURL: URL { directory.appendingPathComponent("session.json") }

    public static func write(_ session: Session) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(session)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Session file is best effort.
        }
    }

    public static func read() -> Session? {
        guard let data = try? Data(contentsOf: fileURL),
              let session = try? JSONDecoder().decode(Session.self, from: data) else { return nil }
        return session
    }

    /// Places the screen saver may be able to read, newest first. Savers run
    /// in Apple's sandbox, so most of these fail there; the app also serves
    /// the session on localhost for exactly that reason.
    public static var extraPaths: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var out: [URL] = []
        for id in ["com.apple.ScreenSaver.Engine", "com.apple.ScreenSaver.Engine.legacyScreenSaver"] {
            out.append(home.appendingPathComponent("Library/Containers/\(id)/Data/Library/Application Support/LyricDreams/session.json"))
        }
        out.append(URL(fileURLWithPath: "/Users/Shared/LyricDreams/session.json"))
        return out
    }

    /// Newest readable session file, from any of the places we write or read.
    public static func loadNewest() -> Session? {
        var best: (Session, Date)?
        for url in [fileURL] + extraPaths {
            guard let data = try? Data(contentsOf: url),
                  let session = try? JSONDecoder().decode(Session.self, from: data) else { continue }
            let date = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
                ?? .distantPast
            if best == nil || date > best!.1 { best = (session, date) }
        }
        return best?.0
    }

    /// Seconds since the app last wrote the session file.
    public static func fileAge() -> TimeInterval {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let date = attrs[.modificationDate] as? Date else { return .greatestFiniteMagnitude }
        return Date().timeIntervalSince(date)
    }

    public static func isFresh(_ session: Session) -> Bool {
        let age = Date().timeIntervalSince(session.anchor)
        return session.isPlaying ? age < 6 : age < 900
    }
}

/// Settings that persist between launches.
public enum SettingsStore {
    private static let key = "LyricDreams.settings.v1"

    public static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public static func save(_ settings: AppSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
