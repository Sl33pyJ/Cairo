import CoreGraphics

// Original profile silhouette. Coordinates use a 100 × 100 top-left origin.
enum CairoEmblemPath {
    static func make() -> CGPath {
        let p = CGMutablePath()
        func m(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func q(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) {
            p.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: a, y: b))
        }
        m(17, 74)
        q(28, 54, 25, 68); q(24, 35, 22, 43)
        q(48, 16, 29, 19); q(74, 25, 64, 14)
        q(84, 37, 82, 30); q(74, 34, 79, 38)
        q(77, 43, 76, 38); q(84, 53, 80, 48)
        q(77, 57, 82, 56); q(70, 69, 77, 65)
        q(61, 71, 66, 72); q(70, 83, 61, 77)
        q(43, 78, 56, 85); q(27, 86, 34, 84)
        q(35, 68, 34, 78); q(17, 74, 26, 72)
        p.closeSubpath()
        // Eye and a tapered opening in the hair.
        m(64, 42); q(74, 43, 69, 40); q(68, 46, 72, 46); q(64, 42, 66, 45); p.closeSubpath()
        m(35, 57); q(52, 29, 38, 40); q(43, 49, 45, 37); q(35, 57, 40, 54); p.closeSubpath()
        return p
    }
}
