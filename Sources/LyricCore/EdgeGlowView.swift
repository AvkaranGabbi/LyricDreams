import SwiftUI

/// The light itself, shared by the app and the screen saver.
/// Beats only change its opacity.
public struct EdgeGlowView: View {
    let glow: EdgeGlow

    public init(glow: EdgeGlow) {
        self.glow = glow
    }

    public var body: some View {
        let width = CGFloat(glow.thickness)
        let shape = EdgeShape(style: glow.style, length: CGFloat(glow.cornerLength))
        ZStack {
            // Half of each stroke falls off screen, hence the doubled widths.
            shape.stroke(glow.color.color, style: StrokeStyle(lineWidth: width * 2, lineCap: .round))
                .blur(radius: width * 0.8)
            shape.stroke(glow.color.color, style: StrokeStyle(lineWidth: width * 0.6, lineCap: .round))
                .blur(radius: width * 0.15)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }
}

struct EdgeShape: Shape {
    let style: GlowStyle
    let length: CGFloat

    func path(in r: CGRect) -> Path {
        if style == .borders { return Path(r) }
        var p = Path()
        let l = min(length, min(r.width, r.height) / 2)
        let corners: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (r.minX, r.minY, 1, 1), (r.maxX, r.minY, -1, 1),
            (r.minX, r.maxY, 1, -1), (r.maxX, r.maxY, -1, -1)
        ]
        for (x, y, dx, dy) in corners {
            p.move(to: CGPoint(x: x + dx * l, y: y))
            p.addLine(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x, y: y + dy * l))
        }
        return p
    }
}
