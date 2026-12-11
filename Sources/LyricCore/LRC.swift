import Foundation

/// Parses LRC and enhanced LRC (word timed) lyrics.
public enum LRC {

    public static func parse(_ text: String) -> [LyricLine] {
        var raw: [(start: Double, text: String)] = []

        for rawLine in text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }) {
            var line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            var stamps: [Double] = []
            while line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                let inside = String(line[line.index(after: line.startIndex)..<close])
                guard let ts = parseTimestamp(inside) else { break }
                stamps.append(ts)
                line = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
            }
            guard !stamps.isEmpty else { continue }
            let body = line
            for s in stamps { raw.append((s, body)) }
        }

        raw.sort { $0.start < $1.start }

        var lines: [LyricLine] = []
        for (index, entry) in raw.enumerated() {
            let nextStart = index + 1 < raw.count ? raw[index + 1].start : entry.start + 6
            let end = max(nextStart, entry.start + 0.4)
            var body = entry.text
            var words: [LyricWord] = []

            if body.contains("<") {
                let (clean, timings) = extractWordTimings(body)
                body = clean
                if !timings.isEmpty {
                    for (i, item) in timings.enumerated() {
                        let next = i + 1 < timings.count ? timings[i + 1].time : end
                        words.append(LyricWord(text: item.text, start: item.time, end: max(next, item.time + 0.08)))
                    }
                }
            }

            if body.isEmpty && words.isEmpty { continue }
            if words.isEmpty {
                words = makeWords(text: body, start: entry.start, end: end)
            }
            lines.append(LyricLine(text: body, start: entry.start, end: end, words: words))
        }
        return lines
    }

    public static func makeWords(text: String, start: Double, end: Double) -> [LyricWord] {
        let tokens = text.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard !tokens.isEmpty else { return [] }
        if tokens.count == 1 {
            return [LyricWord(text: tokens[0], start: start, end: max(end, start + 0.2))]
        }
        let totalWeight = tokens.reduce(0) { $0 + max($1.count, 1) }
        let span = max(end - start, 0.6)
        var cursor = start
        var out: [LyricWord] = []
        for token in tokens {
            let share = Double(max(token.count, 1)) / Double(totalWeight)
            let dur = max(span * share, 0.12)
            out.append(LyricWord(text: token, start: cursor, end: cursor + dur))
            cursor += dur
        }
        return out
    }

    /// Splits "hello <00:12.30>world <00:12.90>again" into words with times.
    static func extractWordTimings(_ body: String) -> (String, [(text: String, time: Double)]) {
        var timings: [(String, Double)] = []
        var buffer = ""
        var index = body.startIndex
        while index < body.endIndex {
            let ch = body[index]
            if ch == "<", let close = body[index...].firstIndex(of: ">") {
                let inside = String(body[body.index(after: index)..<close])
                if let ts = parseTimestamp(inside) {
                    let word = buffer.trimmingCharacters(in: .whitespaces)
                    if !word.isEmpty { timings.append((word, ts)) }
                    buffer = ""
                    index = body.index(after: close)
                    continue
                }
            }
            buffer.append(ch)
            index = body.index(after: index)
        }
        let tail = buffer.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty, !timings.isEmpty {
            timings.append((tail, timings[timings.count - 1].1 + 0.3))
        }
        let plain = timings.isEmpty ? body : timings.map(\.0).joined(separator: " ")
        return (plain, timings)
    }

    static func parseTimestamp(_ s: String) -> Double? {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: ":").map(String.init)
        guard (2...3).contains(parts.count), let minutes = Double(parts[0]) else { return nil }
        let secondsPart: String
        if parts.count == 3 {
            secondsPart = parts[1] + "." + parts[2].replacingOccurrences(of: ":", with: ".")
        } else {
            secondsPart = parts[1].replacingOccurrences(of: ":", with: ".")
        }
        guard let seconds = Double(secondsPart) else { return nil }
        return minutes * 60 + seconds
    }

    /// Fallback for plain (untimed) lyrics: spread lines evenly over the song.
    public static func timedFromPlain(_ plain: String, duration: Double) -> [LyricLine] {
        let rawLines = plain.split(whereSeparator: { $0 == "\n" }).map { String($0).trimmingCharacters(in: .whitespaces) }
        let texts = rawLines.filter { !$0.isEmpty }
        guard !texts.isEmpty else { return [] }
        let sungDuration = max(duration - 6, Double(texts.count) * 1.5)
        let step = sungDuration / Double(texts.count)
        var out: [LyricLine] = []
        for (i, text) in texts.enumerated() {
            let start = 3 + Double(i) * step
            let end = start + step
            out.append(LyricLine(text: text, start: start, end: end, words: makeWords(text: text, start: start, end: end)))
        }
        return out
    }
}
