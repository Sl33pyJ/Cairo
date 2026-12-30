import SwiftUI

/// Small original manga-inspired face for Cairo's anime destination.
struct AnimeMenuGlyph: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let sx = proxy.size.width / 24
                let sy = proxy.size.height / 24
                func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
                path.move(to: point(3, 10))
                path.addLines([point(6, 4), point(8, 7), point(12, 2), point(14, 6),
                               point(19, 3), point(21, 10), point(18, 9), point(17, 15)])
                path.move(to: point(4, 10))
                path.addLines([point(5, 16), point(9, 21), point(15, 21), point(19, 16), point(20, 10)])
                path.move(to: point(7, 13))
                path.addLine(to: point(10, 14))
                path.move(to: point(14, 14))
                path.addLine(to: point(17, 13))
                path.move(to: point(10, 18))
                path.addQuadCurve(to: point(14, 18), control: point(12, 19.5))
            }
            .stroke(.foreground, style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
