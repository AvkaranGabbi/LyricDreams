import SwiftUI
import AppKit
import CoreText

// MARK: - Fonts

public extension AppSettings {
    func nsFont(size: Double? = nil) -> NSFont {
        let s = size ?? fontSize
        if !fontName.isEmpty, let font = NSFont(name: fontName, size: s) {
            return NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
        }
        let weight: NSFont.Weight
        switch fontWeight {
        case .regular: weight = .regular
        case .medium: weight = .medium
        case .semibold: weight = .semibold
        case .bold: weight = .bold
        case .heavy: weight = .heavy
        case .black: weight = .black
        }
        return NSFont.systemFont(ofSize: s, weight: weight)
    }
}

/// Width cache. Text metrics do not change between frames, so measure once.
final class TextMeasure {
    static let shared = TextMeasure()
    private var cache: [String: CGFloat] = [:]
    private let lock = NSLock()

    func width(_ text: String, font: NSFont, kern: CGFloat) -> CGFloat {
        let key = "\(font.fontName)|\(font.pointSize)|\(kern)|\(text)"
        lock.lock()
        if let hit = cache[key] { lock.unlock(); return hit }
        lock.unlock()

        let attrs: [NSAttributedString.Key: Any] = [.font: font, .kern: kern]
        let width = (text as NSString).size(withAttributes: attrs).width
        lock.lock()
        if cache.count > 4000 { cache.removeAll(keepingCapacity: true) }
        cache[key] = width
        lock.unlock()
        return width
    }
}

// MARK: - Glyph

struct Glyph {
    let text: String
    let width: CGFloat
    let height: CGFloat
}

// MARK: - Renderer

struct Renderer {
    let settings: AppSettings
    let timeline: LyricTimeline
    let size: CGSize
    let t: Double

    var font: NSFont { settings.nsFont() }
    var swiftFont: Font { Font(font) }
    var lineHeight: CGFloat { font.ascender - font.descender + font.leading }
    var kern: CGFloat { CGFloat(settings.letterSpacing) }

    var currentIndex: Int { timeline.index(at: t) }

    // MARK: Entry

    func draw(into ctx: inout GraphicsContext) {
        switch settings.effect {
        case .fisheye: drawFisheye(&ctx)
        case .flythrough: drawFlythrough(&ctx)
        case .constellation: drawConstellation(&ctx)
        case .lines: drawLines(&ctx)
        case .waves: drawWaves(&ctx)
        }
    }

    // MARK: Glyph helpers

    func glyphs(for line: LyricLine, font f: NSFont? = nil) -> [Glyph] {
        let f = f ?? font
        let k = kern
        let height = f.ascender - f.descender + f.leading
        return line.words.map { word in
            let width = TextMeasure.shared.width(word.text, font: f, kern: k)
            return Glyph(text: word.text, width: width, height: height)
        }
    }

    func totalWidth(_ glyphs: [Glyph]) -> CGFloat {
        guard !glyphs.isEmpty else { return 0 }
        let words = glyphs.reduce(0) { $0 + $1.width }
        return words + CGFloat(glyphs.count - 1) * CGFloat(settings.wordSpacing)
    }

    // MARK: Line drawing

    /// Draws one lyric line. `place` can move, scale and rotate each word.
    func drawLine(index i: Int,
                  center: CGPoint,
                  scale: CGFloat,
                  rotation: CGFloat,
                  xStretch: CGFloat = 1,
                  alpha: Double,
                  ctx: inout GraphicsContext,
                  place: ((Int, CGPoint) -> (CGPoint, CGFloat, CGFloat))? = nil) {
        guard timeline.lines.indices.contains(i), alpha > 0.01 else { return }
        let line = timeline.lines[i]
        let isCurrent = i == currentIndex
        let state = timeline.state(line: i, at: t, current: isCurrent)
        let gs = glyphs(for: line)
        guard !gs.isEmpty else { return }

        let gap = CGFloat(settings.wordSpacing)
        let width = totalWidth(gs)
        var x = center.x - width * scale * 0.5

        for (j, g) in gs.enumerated() {
            let wordCenter = CGPoint(x: x + g.width * scale * 0.5, y: center.y)
            x += (g.width + gap) * scale

            var point = wordCenter
            if xStretch != 1 {
                point.x = center.x + (point.x - center.x) * xStretch
            }
            var wordScale = scale
            var wordRotation = rotation
            if let place {
                (point, wordScale, wordRotation) = place(j, point)
            }
            drawWord(g, at: point, scale: wordScale, rotation: wordRotation,
                     wordIndex: j, state: state, alpha: alpha, ctx: &ctx)
        }
    }

    func drawWord(_ g: Glyph,
                  at point: CGPoint,
                  scale: CGFloat,
                  rotation: CGFloat,
                  wordIndex j: Int,
                  state: LineState,
                  alpha: Double,
                  ctx: inout GraphicsContext) {
        guard alpha > 0.01, scale > 0.01 else { return }

        var baseColor = settings.textColor.color
        var fillColor: Color? = nil
        var fillProgress: Double = 0
        var glowAmount: Double = 0
        var opacity = alpha

        if j < state.sung {
            baseColor = settings.highlightColor.color
        } else if j == state.active {
            baseColor = settings.textColor.color
            fillColor = settings.highlightColor.color
            fillProgress = state.fill
            glowAmount = settings.glow
        } else {
            baseColor = settings.textColor.color.opacity(settings.upcomingOpacity)
        }

        if state.isCurrent && j == state.active {
            opacity = alpha
        }

        var c = ctx
        c.translateBy(x: point.x, y: point.y)
        if rotation != 0 { c.rotate(by: .radians(rotation)) }
        if scale != 1 { c.scaleBy(x: scale, y: scale) }
        c.opacity = opacity

        let base = Text(g.text).font(swiftFont).kerning(kern).foregroundStyle(baseColor)

        if glowAmount > 0.02 {
            var glow = c
            glow.addFilter(.blur(radius: CGFloat(6 + 14 * glowAmount)))
            glow.opacity = opacity * 0.85
            let glowText = Text(g.text).font(swiftFont).kerning(kern)
                .foregroundStyle(settings.highlightColor.color)
            glow.draw(glowText, at: .zero, anchor: .center)
            glow.draw(glowText, at: .zero, anchor: .center)
        }

        c.draw(base, at: .zero, anchor: .center)

        if let fillColor, fillProgress > 0.001 {
            var filled = c
            let reveal = CGRect(x: -g.width / 2,
                                y: -g.height,
                                width: g.width * CGFloat(fillProgress),
                                height: g.height * 2.2)
            filled.clip(to: Path(reveal))
            filled.draw(Text(g.text).font(swiftFont).kerning(kern).foregroundStyle(fillColor),
                        at: .zero, anchor: .center)
        }
    }

    // MARK: Effects

    /// The words are the ball. They sit on its surface at a latitude each, so
    /// they grow in the middle of the ball, wrap round with it and slip away
    /// past the rim. Long lines wrap onto a second latitude, which keeps the
    /// text large instead of squeezing the whole line onto one band.
    private func drawFisheye(_ ctx: inout GraphicsContext) {
        let (rawIndex, frac) = timeline.scroll(at: t)
        let lineIndex = max(rawIndex, 0)
        let bulge = max(settings.fisheyeBulge, 0)

        let radius = min(size.width, size.height) * 0.50
        let cx = size.width / 2
        let cy = clamp(size.height * settings.focusY,
                       radius * 1.02,
                       size.height - radius * 1.02)

        let (rows, starts) = fisheyeRows(radius: radius)
        guard !rows.isEmpty, starts.indices.contains(lineIndex) else { return }
        // Move across the real band gap, so a line that wraps onto two bands
        // does not make the ball jump when the next line starts.
        let nextStart = starts.indices.contains(lineIndex + 1) ? starts[lineIndex + 1] : rows.count
        let gapBands = max(nextStart - starts[lineIndex], 1)
        let rowPos = Double(starts[lineIndex]) + frac * Double(gapBands)

        // Lines sit one latitude apart. Wider gaps make the words bigger.
        let spacing = max(min(settings.lineSpacing * 1.25, Double(radius) * 0.34), 84)
        let reach = Int(Double(radius) / spacing * 1.5) + 2

        // A faint rim makes the ball read as a ball.
        if bulge > 0.02 {
            var rim = ctx
            rim.opacity = min(0.16, 0.10 * bulge)
            rim.stroke(Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius,
                                              width: radius * 2, height: radius * 2)),
                       with: .color(settings.textColor.color), lineWidth: 1)
        }

        var ball = ctx
        ball.clip(to: Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius,
                                             width: radius * 2, height: radius * 2)))

        let gap = CGFloat(settings.wordSpacing)
        let target = Int(rowPos.rounded())

        for r in (target - reach)...(target + reach) {
            guard rows.indices.contains(r) else { continue }
            let row = rows[r]

            let ny = (Double(r) - rowPos) * spacing / Double(radius)
            guard abs(ny) < 0.92 else { continue }
            let angle = ny * .pi / 2
            let yBase = cy + CGFloat(sin(angle)) * radius
            let halfChord = radius * CGFloat(cos(angle))   // half width of this band
            guard halfChord > 26 else { continue }

            let p = max(0, 1 - ny * ny)
            let wanted = CGFloat(1 + bulge * p * 0.55)
            let fit = (halfChord * 1.92) / max(row.width, 1)
            let scale = min(wanted, max(fit, wanted * 0.55))
            let lineAlpha = 1 - smoothstep(0.56, 0.92, abs(ny))
            guard lineAlpha > 0.01 else { continue }

            let isCurrent = row.line == rawIndex
            let state = timeline.state(line: row.line, at: t, current: isCurrent)
            var dx = -row.width * scale * 0.5

            for (j, g) in row.glyphs.enumerated() {
                let centerDX = dx + g.width * scale * 0.5
                dx += (g.width + gap) * scale

                // Words past the rim have rolled round the back of the ball.
                let q = centerDX / halfChord
                guard abs(q) < 0.995 else { continue }
                let facing = sqrt(1 - q * q)

                let x = cx + centerDX
                let y = yBase + (cy - yBase) * (1 - CGFloat(pow(facing, 0.75))) * 0.5
                // Words tilt as the surface turns away from you.
                let rotation = CGFloat(asin(clamp(Double(q), -1, 1))) * 0.5
                let wordScale = scale * CGFloat(0.58 + 0.42 * facing)
                let alpha = lineAlpha * Double(pow(facing, 0.45))

                drawWord(g, at: CGPoint(x: x, y: y), scale: wordScale, rotation: rotation,
                         wordIndex: row.first + j, state: state, alpha: alpha, ctx: &ball)
            }
        }
    }

    /// One band of the ball: a run of words from one lyric line.
    private struct FisheyeRow {
        let line: Int
        let first: Int      // index of the first word in its line
        let glyphs: [Glyph]
        let width: CGFloat
    }

    /// Splits every line into bands that fit the widest part of the ball, so
    /// the words stay large. `starts[i]` is the first band of lyric line i.
    private func fisheyeRows(radius: CGFloat) -> ([FisheyeRow], [Int]) {
        let f = settings.nsFont(size: settings.fontSize * 1.2)
        let maxWidth = radius * 1.84
        let gap = CGFloat(settings.wordSpacing)
        var rows: [FisheyeRow] = []
        var starts: [Int] = []

        for (li, line) in timeline.lines.enumerated() {
            starts.append(rows.count)
            var bucket: [Glyph] = []
            var first = 0
            var width: CGFloat = 0
            for (j, g) in glyphs(for: line, font: f).enumerated() {
                let add = (bucket.isEmpty ? 0 : gap) + g.width
                if !bucket.isEmpty && width + add > maxWidth {
                    rows.append(FisheyeRow(line: li, first: first, glyphs: bucket, width: width))
                    bucket = [g]
                    first = j
                    width = g.width
                } else {
                    width += add
                    bucket.append(g)
                }
            }
            if !bucket.isEmpty {
                rows.append(FisheyeRow(line: li, first: first, glyphs: bucket, width: width))
            }
        }
        return (rows, starts)
    }

    /// Word by word fly through: each word starts small and deep inside the
    /// screen, moves towards you and leaves past the left or the right edge.
    private func drawFlythrough(_ ctx: inout GraphicsContext) {
        let zoom = CGFloat(settings.flyZoom)
        let cx = size.width / 2
        let cy = size.height * settings.focusY

        drawDust(&ctx)

        let words = timeline.flatWords
        guard !words.isEmpty else { return }
        let sounding = timeline.wordIndex(at: t)
        let from = max(sounding - 3, 0)
        let to = min(sounding + 12, words.count - 1)
        guard from <= to else { return }

        let f = font
        let k = kern

        for idx in from...to {
            let word = words[idx]
            let dur = max(word.end - word.start, 0.22)
            let flight = max(dur + 1.9, 2.8)
            let middle = word.start + dur * 0.5
            let u = (t - middle) / flight + 0.5     // 0 far … 1 gone past the edge
            guard u > 0, u < 1 else { continue }

            // Speed up as the word comes near, like a real approach.
            let near = CGFloat(pow(u, 2.2))
            let dir: CGFloat = hash01(idx, 61) < 0.5 ? -1 : 1
            // Grow on the way in, but stop before the word fills the screen.
            let scale = zoom * (0.36 + 1.55 * near)
            let alpha = smoothstep(0, 0.30, u) * (1 - smoothstep(0.70, 0.98, u))
            guard alpha > 0.01 else { continue }

            var state = LineState()
            state.isCurrent = true
            if t >= word.end {
                state.sung = 1
            } else if t >= word.start {
                state.active = 0
                state.fill = clamp((t - word.start) / dur, 0, 1)
            }

            // Stays close to the middle, then runs out past the top or the
            // bottom edge. Each word leaves at its own place along that edge.
            let startX = cx + dir * CGFloat(0.03 + 0.10 * near) * size.width
                + CGFloat(hash11(idx, 7)) * size.width * 0.02
            let exitX = size.width * CGFloat(0.06 + 0.88 * hash01(idx, 61))
            let x = startX + (exitX - startX) * near
            let exitY = (hash01(idx, 71) < 0.5 ? -0.10 : 1.10) * size.height
            let y = cy + (exitY - cy) * near

            let vib = CGFloat(settings.vibration) * 2.2
            let jx = CGFloat(sin(t * 6.3 + Double(idx) * 1.7)) * vib
            let jy = CGFloat(cos(t * 5.1 + Double(idx) * 1.3)) * vib * 0.7
            let tilt = (-dir * near * 0.14
                + CGFloat(sin(t * 0.8 + Double(idx))) * 0.02) * CGFloat(settings.flyTilt)

            let width = TextMeasure.shared.width(word.text, font: f, kern: k)
            let glyph = Glyph(text: word.text, width: width, height: lineHeight)

            drawWord(glyph,
                     at: CGPoint(x: x + jx, y: y + jy),
                     scale: scale,
                     rotation: tilt,
                     wordIndex: 0,
                     state: state,
                     alpha: alpha,
                     ctx: &ctx)
        }
    }

    private func drawDust(_ ctx: inout GraphicsContext) {
        let count = Int(settings.dustCount)
        guard count > 0 else { return }
        let cx = size.width / 2
        let cy = size.height * settings.focusY
        let maxDepth = 16.0

        for k in 0..<count {
            let seedZ = hash01(k, 91)
            let motion = (seedZ + t * 0.045).truncatingRemainder(dividingBy: 1.0)
            let d = 0.6 + (1.0 - motion) * maxDepth
            let scale = 1.0 / d
            let x = cx + hash11(k, 5) * size.width * 0.62 * scale
            let y = cy + hash11(k, 6) * size.height * 0.62 * scale
            guard x > -20, x < size.width + 20, y > -20, y < size.height + 20 else { continue }

            let radius = CGFloat(min(0.6 + 2.0 * scale, 7))
            let alpha = Double(settings.dustOpacity) * 0.8 * (1 - smoothstep(maxDepth * 0.6, maxDepth, d)) * smoothstep(0.45, 1.8, d)
            guard alpha > 0.01 else { continue }
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            var c = ctx
            c.opacity = alpha
            c.fill(Path(ellipseIn: rect), with: .color(settings.textColor.color))
        }
    }

    private func drawConstellation(_ ctx: inout GraphicsContext) {
        guard !timeline.flatWords.isEmpty else { return }
        var current = timeline.wordIndex(at: t)
        if current < 0 { current = -1 }
        let keep = max(2, Int(settings.constellationKeep))
        let fadeWords = max(1, Int(settings.constellationFade))

        let last = min(max(current, 0), timeline.flatWords.count - 1)
        let first = max(0, last - keep + 1)
        guard current >= 0 else { return }

        // Connection lines behind the words.
        if settings.constellationLinks {
            for k in stride(from: max(first, 1), through: last, by: 1) {
                let age = current - k
                guard age < fadeWords else { continue }
                let alpha = (1 - Double(age) / Double(fadeWords)) * 0.75
                let a = starPoint(k - 1)
                let b = starPoint(k)
                var c = ctx
                c.opacity = alpha
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                c.stroke(path, with: .color(settings.highlightColor.color),
                         lineWidth: CGFloat(settings.constellationLineWidth))
            }
        }

        for k in first...last {
            let word = timeline.flatWords[k]
            let age = current - k
            let appear = clamp((t - word.start) / 0.28, 0, 1)
            let appearScale = 1.18 - 0.18 * (appear * appear * (3 - 2 * appear))
            let fade = 1 - Double(age) / Double(keep)
            guard fade > 0.02 else { continue }
            let alpha = fade * appear
            let isCurrent = age == 0
            let g = Glyph(text: word.text,
                          width: TextMeasure.shared.width(word.text, font: font, kern: kern),
                          height: lineHeight)

            var point = starPoint(k)
            if isCurrent {
                point.x += sin(t * 1.4) * 3
                point.y += cos(t * 1.1) * 3
            }
            let wordState = isCurrent
                ? LineState(sung: 0, active: 0, fill: 0.999, isCurrent: true)
                : LineState(sung: 1, active: nil, fill: 0, isCurrent: false)
            drawWord(g, at: point,
                     scale: CGFloat(appearScale) * (isCurrent ? 1.12 : 1), // current word pops
                     rotation: 0,
                     wordIndex: 0,
                     state: wordState,
                     alpha: alpha, ctx: &ctx)
        }
    }

    private func starPoint(_ k: Int) -> CGPoint {
        let x = 0.10 + hash01(k, 1) * 0.80
        let y = 0.16 + hash01(k, 2) * 0.66
        return CGPoint(x: x * size.width, y: y * size.height)
    }

    private func drawLines(_ ctx: inout GraphicsContext) {
        if settings.direction == .vertical {
            drawVerticalLines(&ctx)
        } else {
            drawHorizontalLines(&ctx)
        }
    }

    private func drawVerticalLines(_ ctx: inout GraphicsContext) {
        let (rawIndex, frac) = timeline.scroll(at: t)
        let pos = Double(max(rawIndex, 0)) + frac
        let cy = size.height * settings.focusY
        let spacing = max(settings.lineSpacing, 30)

        for i in (rawIndex - 4)...(rawIndex + 4) {
            guard timeline.lines.indices.contains(i) else { continue }
            let y = cy + (Double(i) - pos) * spacing
            let dist = abs(y - cy) / (size.height * 0.5)
            let alpha = 1 - smoothstep(0.5, 1.05, dist)
            guard alpha > 0.01 else { continue }
            let scale: CGFloat = i == rawIndex ? 1.0 : 0.84
            drawLine(index: i,
                     center: CGPoint(x: size.width / 2, y: y),
                     scale: scale,
                     rotation: 0,
                     alpha: alpha,
                     ctx: &ctx)
        }
    }

    private func drawHorizontalLines(_ ctx: inout GraphicsContext) {
        let ci = timeline.index(at: t)
        guard ci >= 0, timeline.lines.indices.contains(ci) else { return }
        let line = timeline.lines[ci]
        let state = timeline.state(line: ci, at: t, current: true)
        let gs = glyphs(for: line)
        guard !gs.isEmpty else { return }

        let gap = CGFloat(settings.wordSpacing)
        // Find the x position (from the line's left edge) that should sit in the centre.
        var focus: CGFloat = 0
        var cursor: CGFloat = 0
        for (j, g) in gs.enumerated() {
            if j == (state.active ?? max(state.sung - 1, 0)) {
                focus = cursor + g.width / 2
                break
            }
            cursor += g.width + gap
        }
        let width = totalWidth(gs)
        let target = size.width / 2
        let shift = min(max(target - focus, size.width / 2 - width), target)

        var x = shift
        let cy = size.height * settings.focusY

        for (j, g) in gs.enumerated() {
            let px = x + g.width / 2
            x += g.width + gap
            let dist = abs(px - target) / (size.width * 0.5)
            let alpha = 1 - smoothstep(0.55, 1.05, dist)
            drawWord(g, at: CGPoint(x: px, y: cy), scale: 1, rotation: 0,
                     wordIndex: j, state: state, alpha: max(alpha, 0.12), ctx: &ctx)
        }
    }

    private func drawWaves(_ ctx: inout GraphicsContext) {
        let (rawIndex, frac) = timeline.scroll(at: t)
        let pos = Double(max(rawIndex, 0)) + frac
        let cy = size.height * settings.focusY
        let spacing = max(settings.lineSpacing, 30) * 1.22
        let amp = CGFloat(settings.waveAmplitude)
        let waveLength = max(settings.waveLength, 120)
        let speed = settings.motionSpeed

        for i in (rawIndex - 3)...(rawIndex + 3) {
            guard timeline.lines.indices.contains(i) else { continue }
            let y = cy + (Double(i) - pos) * spacing
            if abs(y - cy) > size.height * 0.55 { continue }
            let isCurrent = i == rawIndex
            let phase = Double(i) * 1.9 + t * speed * 1.3
            let alpha = 1 - smoothstep(0.45, 1.0, abs(y - cy) / (size.height * 0.5))

            drawLine(index: i,
                     center: CGPoint(x: size.width / 2, y: y),
                     scale: isCurrent ? 1.0 : 0.86,
                     rotation: 0,
                     alpha: alpha,
                     ctx: &ctx) { _, point in
                let k = Double(point.x / waveLength) * 2 * .pi + phase
                let offset = sin(k) * amp * (isCurrent ? 1 : 0.26)
                let slope = cos(k) * amp * (2 * .pi / Double(waveLength)) * (isCurrent ? 1 : 0.26)
                return (CGPoint(x: point.x, y: point.y + offset),
                        isCurrent ? 1.0 : 0.76,
                        CGFloat(atan(slope) * 0.9))
            }
        }
    }
}
