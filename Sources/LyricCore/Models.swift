import Foundation
import SwiftUI
import AppKit

// MARK: - Color

public struct RGBAColor: Codable, Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    public var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    public var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    public init(color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .white
        self.init(Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent), Double(ns.alphaComponent))
    }
}

// MARK: - Track

public struct Track: Codable, Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var duration: Double
    public var artworkPath: String?

    public init(title: String = "", artist: String = "", album: String = "", duration: Double = 0, artworkPath: String? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artworkPath = artworkPath
    }

    public var signature: String {
        "\(title)|\(artist)|\(album)|\(Int(duration.rounded()))"
    }

    public var isReal: Bool { !title.isEmpty && title != "—" }
}

// MARK: - Lyrics

public struct LyricWord: Codable, Equatable, Sendable {
    public var text: String
    public var start: Double
    public var end: Double

    public init(text: String, start: Double, end: Double) {
        self.text = text; self.start = start; self.end = end
    }
}

public struct LyricLine: Codable, Equatable, Sendable {
    public var text: String
    public var start: Double
    public var end: Double
    public var words: [LyricWord]

    public init(text: String, start: Double, end: Double, words: [LyricWord] = []) {
        self.text = text
        self.start = start
        self.end = end
        self.words = words
    }
}

// MARK: - Settings

public enum LyricEffect: String, Codable, CaseIterable, Sendable {
    case fisheye, flythrough, constellation, lines, waves

    public var title: String {
        switch self {
        case .fisheye: return "Fish Eye"
        case .flythrough: return "Fly Through"
        case .constellation: return "Constellations"
        case .lines: return "Lines"
        case .waves: return "Waves"
        }
    }

    public var symbol: String {
        switch self {
        case .fisheye: return "circle.circle"
        case .flythrough: return "airplane"
        case .constellation: return "sparkles"
        case .lines: return "text.alignleft"
        case .waves: return "waveform.path"
        }
    }
}

public enum FontWeightOption: String, Codable, CaseIterable, Sendable {
    case regular, medium, semibold, bold, heavy, black

    public var title: String { rawValue.capitalized }

    public var weight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        }
    }
}

public enum BackgroundStyle: String, Codable, CaseIterable, Sendable {
    case clear, dim, gradient, artwork

    public var title: String {
        switch self {
        case .clear: return "None"
        case .dim: return "Dim"
        case .gradient: return "Gradient"
        case .artwork: return "Album art"
        }
    }
}

public enum Placement: String, Codable, CaseIterable, Sendable {
    case desktop, window

    // Settings saved by older versions may say "aboveAll". Treat it as desktop
    // so the rest of the saved settings still load.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Placement(rawValue: raw) ?? .desktop
    }

    public var title: String {
        switch self {
        case .desktop: return "On the desktop"
        case .window: return "Normal window"
        }
    }
}

public enum FlowDirection: String, Codable, CaseIterable, Sendable {
    case vertical, horizontal

    public var title: String {
        self == .vertical ? "Top to bottom" : "Left to right"
    }
}

public enum GlowStyle: String, Codable, CaseIterable, Sendable {
    case borders, corners

    public var title: String {
        self == .borders ? "Around the border" : "Corners only"
    }
}

public struct EdgeGlow: Codable, Equatable, Sendable {
    public var enabled = false
    public var style: GlowStyle = .borders
    public var thickness: Double = 18
    public var brightness: Double = 0.8
    public var color = RGBAColor(0.35, 0.65, 1.0)
    public var cornerLength: Double = 180
    public var bordersBeat = false
    public var cornersBeat = false

    public init() {}

    /// Whether the style now selected should pulse with the music.
    public var followsBeat: Bool { style == .borders ? bordersBeat : cornersBeat }
}

public struct AppSettings: Codable, Equatable, Sendable {
    // Effect
    public var effect: LyricEffect = .fisheye

    // Typography
    public var fontName: String = ""
    public var fontWeight: FontWeightOption = .heavy
    public var fontSize: Double = 48
    public var lineSpacing: Double = 150
    public var wordSpacing: Double = 12
    public var letterSpacing: Double = 0.5

    // Colors
    public var textColor: RGBAColor = RGBAColor(1, 1, 1, 0.95)
    public var highlightColor: RGBAColor = RGBAColor(1.0, 0.80, 0.35)
    public var upcomingOpacity: Double = 0.38
    public var glow: Double = 1.0

    // Stage
    public var background: BackgroundStyle = .clear
    public var dimOpacity: Double = 0.45
    public var gradientTop: RGBAColor = RGBAColor(0.05, 0.04, 0.12)
    public var gradientBottom: RGBAColor = RGBAColor(0.02, 0.02, 0.06)
    public var artworkBlur: Double = 90
    public var focusY: Double = 0.5
    public var placement: Placement = .desktop
    public var maxFPS: Double = 60
    public var showTitle: Bool = true

    // Motion
    public var motionSpeed: Double = 1.0
    public var vibration: Double = 1.0

    // Fish eye
    public var fisheyeBulge: Double = 0.45

    // Fly through
    public var flyZoom: Double = 0.9
    public var flyTilt: Double = 1.0
    public var dustCount: Double = 45
    public var dustOpacity: Double = 0.55

    // Constellation
    public var constellationKeep: Double = 5
    public var constellationFade: Double = 3
    public var constellationLineWidth: Double = 1.5
    public var constellationLinks: Bool = true

    // Lines
    public var direction: FlowDirection = .vertical

    // Waves
    public var waveAmplitude: Double = 55
    public var waveLength: Double = 520

    // Edge light. Optional so that older saved settings still load.
    public var edgeGlow: EdgeGlow?
    public var edgeLight: EdgeGlow {
        get { edgeGlow ?? EdgeGlow() }
        set { edgeGlow = newValue }
    }

    public init() {}

    public func font(size: Double? = nil) -> Font {
        let s = size ?? fontSize
        if fontName.isEmpty {
            return .system(size: s, weight: fontWeight.weight)
        }
        return .custom(fontName, size: s).weight(fontWeight.weight)
    }

    public static let fonts: [String] = {
        let names = NSFontManager.shared.availableFontFamilies
        return names.sorted()
    }()
}

// MARK: - Session

public struct Session: Codable, Equatable, Sendable {
    public var track: Track
    public var position: Double
    public var anchor: Date
    public var isPlaying: Bool
    public var lines: [LyricLine]
    public var settings: AppSettings
    public var status: String
    public var loop: Bool

    public init(track: Track, position: Double, anchor: Date = Date(), isPlaying: Bool, lines: [LyricLine], settings: AppSettings, status: String = "", loop: Bool = false) {
        self.track = track
        self.position = position
        self.anchor = anchor
        self.isPlaying = isPlaying
        self.lines = lines
        self.settings = settings
        self.status = status
        self.loop = loop
    }

    public func position(at date: Date) -> Double {
        guard isPlaying else { return position }
        var p = position + date.timeIntervalSince(anchor)
        p = max(0, p)
        if loop {
            let len = max(track.duration, (lines.last?.end ?? 0) + 2, 1)
            p = p.truncatingRemainder(dividingBy: len)
        } else if track.duration > 0 {
            p = min(p, track.duration)
        }
        return p
    }

    public var timeline: LyricTimeline { LyricTimeline(lines: lines) }

    /// Nothing playing yet: no words, only a message.
    public static func empty(settings: AppSettings = AppSettings(), status: String = "") -> Session {
        Session(track: Track(), position: 0, isPlaying: false, lines: [], settings: settings, status: status)
    }

    public static func demo(settings: AppSettings = AppSettings()) -> Session {
        Session(
            track: Track(title: "LyricDreams", artist: "Demo", album: "Reading the room", duration: 40),
            position: 0,
            isPlaying: true,
            lines: LyricTimeline.demoLines,
            settings: settings,
            status: "Demo mode",
            loop: true
        )
    }
}

// MARK: - Math helpers

@inline(__always) public func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }

@inline(__always) public func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
    guard edge1 != edge0 else { return x < edge0 ? 0 : 1 }
    let t = clamp((x - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)
}

@inline(__always) public func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

/// Deterministic hash to pseudo random [0, 1).
@inline(__always) public func hash01(_ n: Int, _ salt: Int = 0) -> Double {
    var x = UInt64(bitPattern: Int64(n)) &* 0x9E3779B97F4A7C15
    x = x &+ UInt64(bitPattern: Int64(salt))
    x ^= x >> 30
    x = x &* 0xBF58476D1CE4E5B9
    x ^= x >> 27
    x = x &* 0x94D049BB133111EB
    x ^= x >> 31
    return Double(x % 100_000) / 100_000.0
}

@inline(__always) public func hash11(_ n: Int, _ salt: Int = 0) -> Double { hash01(n, salt) * 2 - 1 }
