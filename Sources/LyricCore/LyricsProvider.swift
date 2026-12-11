import Foundation

/// Fetches time synced lyrics from LRCLIB (free, no API key) and caches them on disk.
public final class LyricsProvider: @unchecked Sendable {
    public static let shared = LyricsProvider()

    private let session: URLSession
    private let cacheDirectory: URL
    private let queue = DispatchQueue(label: "lyricdreams.lyrics")

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = [
            "User-Agent": "LyricDreams/1.0 (macOS lyric overlay; https://lrclib.net)"
        ]
        session = URLSession(configuration: config)

        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheDirectory = base.appendingPathComponent("LyricDreams/Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    private struct Response: Decodable {
        var trackName: String?
        var artistName: String?
        var duration: Double?
        var instrumental: Bool?
        var plainLyrics: String?
        var syncedLyrics: String?
    }

    public func cachedLyrics(for track: Track) -> [LyricLine]? {
        let url = cacheURL(for: track)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([LyricLine].self, from: data)
    }

    public func lyrics(for track: Track) async -> [LyricLine] {
        if let cached = cachedLyrics(for: track), !cached.isEmpty { return cached }
        guard track.isReal else { return [] }

        if let result = await fetchExact(track) {
            save(result, for: track)
            return result
        }
        if let result = await search(track) {
            save(result, for: track)
            return result
        }
        return []
    }

    // MARK: - Network

    private func fetchExact(_ track: Track) async -> [LyricLine]? {
        var items = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
        ]
        if !track.album.isEmpty { items.append(URLQueryItem(name: "album_name", value: track.album)) }
        if track.duration > 1 { items.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))) }
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = items
        guard let url = comps.url else { return nil }
        guard let response: Response = await get(url) else { return nil }
        return convert(response, duration: track.duration)
    }

    private func search(_ track: Track) async -> [LyricLine]? {
        let cleanedTitle = track.title
            .replacingOccurrences(of: " (feat.", with: " (")
        var comps = URLComponents(string: "https://lrclib.net/api/search")!
        comps.queryItems = [URLQueryItem(name: "q", value: "\(cleanedTitle) \(track.artist)")]
        guard let url = comps.url else { return nil }
        guard let list: [Response] = await get(url) else { return nil }
        let scored = list.filter { ($0.syncedLyrics?.isEmpty == false) }
            .sorted { a, b in
                let da = abs((a.duration ?? 0) - track.duration)
                let db = abs((b.duration ?? 0) - track.duration)
                return da < db
            }
        guard let best = scored.first else { return nil }
        if track.duration > 5, let d = best.duration, abs(d - track.duration) > 25 { return nil }
        return convert(best, duration: track.duration)
    }

    private func get<T: Decodable>(_ url: URL) async -> T? {
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            return nil
        }
    }

    private func convert(_ response: Response, duration: Double) -> [LyricLine]? {
        if let synced = response.syncedLyrics, !synced.isEmpty {
            let lines = LRC.parse(synced)
            if !lines.isEmpty { return lines }
        }
        if let plain = response.plainLyrics, !plain.isEmpty {
            let total = response.duration ?? duration
            let lines = LRC.timedFromPlain(plain, duration: total > 0 ? total : 240)
            if !lines.isEmpty { return lines }
        }
        return nil
    }

    // MARK: - Cache

    private func cacheURL(for track: Track) -> URL {
        var hasher = Hasher()
        hasher.combine(track.signature)
        let name = String(UInt64(bitPattern: Int64(hasher.finalize())), radix: 16)
        return cacheDirectory.appendingPathComponent("\(name).json")
    }

    private func save(_ lines: [LyricLine], for track: Track) {
        guard let data = try? JSONEncoder().encode(lines) else { return }
        try? data.write(to: cacheURL(for: track), options: .atomic)
    }
}
