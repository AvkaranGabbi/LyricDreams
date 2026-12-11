import Foundation

public struct FlatWord: Sendable {
    public let text: String
    public let start: Double
    public let end: Double
    public let index: Int
}

public struct LineState: Sendable {
    public var sung: Int = 0
    public var active: Int? = nil
    public var fill: Double = 0
    public var isCurrent: Bool = false
}

public struct LyricTimeline: Sendable {
    public let lines: [LyricLine]
    public let flatWords: [FlatWord]

    public init(lines: [LyricLine]) {
        self.lines = lines
        var flat: [FlatWord] = []
        var i = 0
        for line in lines {
            for w in line.words {
                flat.append(FlatWord(text: w.text, start: w.start, end: w.end, index: i))
                i += 1
            }
        }
        self.flatWords = flat
    }

    public var isEmpty: Bool { lines.isEmpty }

    /// Index of the line that is currently being sung.
    public func index(at t: Double) -> Int {
        guard !lines.isEmpty else { return -1 }
        if t < lines[0].start { return -1 }
        var lo = 0
        var hi = lines.count - 1
        var result = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].start <= t {
                result = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return result
    }

    /// Global index of the word being sung right now, or -1.
    public func wordIndex(at t: Double) -> Int {
        guard !flatWords.isEmpty else { return -1 }
        if t < flatWords[0].start { return -1 }
        var lo = 0
        var hi = flatWords.count - 1
        var result = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if flatWords[mid].start <= t {
                result = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return result
    }

    public func state(line index: Int, at t: Double, current: Bool) -> LineState {
        guard lines.indices.contains(index) else { return LineState() }
        let line = lines[index]
        var st = LineState()
        st.isCurrent = current
        guard current else {
            st.sung = t >= line.start ? line.words.count : 0
            return st
        }
        for (j, w) in line.words.enumerated() {
            if t >= w.end {
                st.sung = j + 1
            } else if t >= w.start {
                st.active = j
                st.fill = clamp((t - w.start) / max(w.end - w.start, 0.01), 0, 1)
            }
        }
        if st.active == nil && st.sung < line.words.count {
            st.sung = min(st.sung, line.words.count)
        }
        return st
    }

    /// Fraction between the current line and the next one, 0...1, eased.
    public func scroll(at t: Double) -> (index: Int, fraction: Double) {
        let i = index(at: t)
        guard lines.indices.contains(i) else {
            return (max(i, 0), 0)
        }
        let start = lines[i].start
        let next = i + 1 < lines.count ? lines[i + 1].start : lines[i].end
        let span = max(next - start, 0.35)
        let f = clamp((t - start) / span, 0, 1)
        // Linear flow with a gentle wave. The speed never reaches zero, so the
        // lines keep rising when one line ends and the next one starts.
        let eased = f - sin(2 * .pi * f) / (2 * .pi) * 0.35
        return (i, clamp(eased, 0, 1))
    }

    public static let demoLines: [LyricLine] = {
        let texts: [(String, Double)] = [
            ("Lyrics that move with the music", 0.6),
            ("Falling through a fisheye lens", 4.2),
            ("Every word is lit as it is sung", 7.6),
            ("Lines rise and waves roll over", 11.2),
            ("Stars connect one word to the next", 14.8),
            ("Words fly in from far away", 18.6),
            ("Dust drifts past your eyes", 22.0),
            ("Make it yours in the settings", 25.4),
            ("Colors, fonts, spacing and speed", 28.8),
            ("LyricDreams, reading the room", 32.4),
        ]
        var out: [LyricLine] = []
        for (i, item) in texts.enumerated() {
            let start = item.1
            let end = start + (i + 1 < texts.count ? texts[i + 1].1 - start : 4)
            out.append(LyricLine(text: item.0, start: start, end: end,
                                 words: LRC.makeWords(text: item.0, start: start, end: end)))
        }
        return out
    }()
}
