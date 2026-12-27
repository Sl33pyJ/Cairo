import SwiftUI
import AppKit

struct KairoGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CairoEmblemPath.make())
            .applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100))
            .applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }
    static func statusImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 19, height: 19), flipped: true) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            cg.addPath(KairoGlyph().path(in: rect).cgPath)
            cg.setFillColor(NSColor.black.cgColor); cg.drawPath(using: .eoFill)
            return true
        }
        image.isTemplate = true
        return image
    }
}

// A compact, custom-drawn wordmark with a diamond i-dot.
private struct CairoLetterforms: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        func m(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func l(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func q(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) {
            p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a, y: b))
        }
        m(19, 7); q(5, 8, 11, 3); q(4, 22, 0, 15); q(18, 24, 10, 29)
        m(37, 13); q(25, 12, 31, 8); q(24, 23, 20, 18); q(36, 20, 30, 27)
        m(37, 11); l(36, 24)
        m(45, 12); l(44, 24)
        m(45, 5); l(46, 6)
        m(53, 12); l(52, 24)
        m(53, 16); q(64, 11, 57, 9)
        m(78, 11); q(68, 15, 71, 8); q(70, 24, 65, 20)
        q(82, 19, 77, 27); q(78, 11, 84, 13)
        return p.applying(CGAffineTransform(scaleX: rect.width / 86, y: rect.height / 30))
            .applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }
}
struct CairoWordmark: View {
    var body: some View {
        CairoLetterforms()
            .stroke(style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            .frame(width: 86, height: 30)
            .accessibilityLabel("Cairo")
            .accessibilityAddTraits(.isStaticText)
    }
}
