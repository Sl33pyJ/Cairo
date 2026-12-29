import CoreGraphics

enum MenuMascot: String, CaseIterable, Identifiable {
    case toast = "Toast", bear = "Bear", books = "Books", film = "Film", flame = "Flame"
    var id: String { rawValue }
}

// Original line drawings in a 100 × 100 coordinate space, with the origin at top left.
enum MascotPaths {
    static func path(_ mascot: MenuMascot, frame: Int = 0) -> CGPath {
        let p = CGMutablePath()
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func curve(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) {
            p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a, y: b), control2: CGPoint(x: c, y: d))
        }
        func dot(_ x: CGFloat, _ y: CGFloat) {
            if frame == 3 || frame == 4 {
                move(x - 2, y); line(x + 2, y)
            } else {
                move(x, y); line(x + 0.01, y)
            }
        }
        switch mascot {
        case .toast:
            move(25, 82); line(75, 82)
            curve(81, 75, 79, 82, 81, 79); line(81, 43)
            curve(88, 31, 86, 40, 88, 36)
            curve(50, 16, 86, 20, 70, 16)
            curve(12, 31, 30, 16, 14, 20)
            curve(19, 43, 12, 36, 14, 40); line(19, 75)
            curve(25, 82, 19, 79, 21, 82); p.closeSubpath()
            dot(38, 48); dot(62, 48)
            move(43, 58); curve(57, 58, 46, 65, 54, 65)
        case .bear:
            move(24, 35)
            curve(20, 19, 15, 30, 13, 22)
            curve(36, 23, 26, 13, 33, 17)
            curve(64, 23, 45, 19, 55, 19)
            curve(80, 19, 67, 17, 74, 13)
            curve(76, 35, 87, 22, 85, 30)
            curve(85, 56, 83, 41, 85, 48)
            curve(50, 80, 85, 72, 70, 80)
            curve(15, 56, 30, 80, 15, 72)
            curve(24, 35, 15, 48, 17, 41); p.closeSubpath()
            dot(36, 46); dot(64, 46)
            move(45, 54); curve(55, 54, 47, 51, 53, 51)
            curve(50, 59, 54, 57, 52, 59); curve(45, 54, 48, 59, 46, 57)
            move(50, 59); curve(42, 63, 49, 64, 45, 65)
            move(50, 59); curve(58, 63, 51, 64, 55, 65)
        case .books:
            for (index, bounds) in [CGRect(x: 20, y: 22, width: 13, height: 58),
                                    CGRect(x: 40, y: 18, width: 13, height: 62),
                                    CGRect(x: 60, y: 22, width: 13, height: 58)].enumerated() {
                let book = CGMutablePath()
                book.addRect(bounds)
                let phase = max(0, min(1, (Double(frame) - Double(index)) / 6))
                let fall = sin(phase * .pi)
                let transform = CGAffineTransform(translationX: bounds.midX, y: 80)
                    .rotated(by: (index == 1 ? -1 : 1) * 0.32 * fall)
                    .translatedBy(x: -bounds.midX, y: -80 - 12 * fall)
                p.addPath(book, transform: transform)
            }
        case .flame:
            move(51, 14)
            curve(75, 43, 55, 30, 75, 30)
            curve(80, 57, 78, 40, 80, 49)
            curve(50, 84, 80, 74, 67, 84)
            curve(20, 57, 33, 84, 20, 74)
            curve(35, 29, 20, 44, 30, 36)
            curve(41, 46, 34, 39, 38, 44)
            curve(51, 14, 49, 37, 54, 25); p.closeSubpath()
            move(50, 73); curve(60, 59, 57, 71, 62, 66)
            curve(49, 48, 57, 55, 52, 52); curve(40, 62, 47, 55, 39, 58)
            curve(50, 73, 41, 68, 45, 72)
        case .film:
            p.addRoundedRect(in: CGRect(x: 15, y: 22, width: 70, height: 56), cornerWidth: 7, cornerHeight: 7)
            move(29, 22); line(29, 78); move(71, 22); line(71, 78)
            for y: CGFloat in [35, 50, 65] { move(15, y); line(29, y); move(71, y); line(85, y) }
        }
        return p
    }
    static func scaled(_ mascot: MenuMascot, in rect: CGRect, width: CGFloat = 5, frame: Int = 0) -> CGPath {
        let outline = path(mascot, frame: frame).copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 10)
        var transform = CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 100, y: rect.height / 100)
        return outline.copy(using: &transform)!
    }
}
