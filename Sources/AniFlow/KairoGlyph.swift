import SwiftUI
import AppKit

struct KairoGlyph: Shape {
    var mascot: MenuMascot = .toast
    func path(in rect: CGRect) -> Path {
        Path(MascotPaths.scaled(mascot, in: rect, width: 5))
    }
    static func statusImage(_ mascot: MenuMascot = .toast, frame: Int = 0) -> NSImage {
        let image = NSImage(size: NSSize(width: 21, height: 21), flipped: true) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            cg.saveGState()
            if frame > 0 {
                let phase = Double(frame) * .pi / 4
                cg.translateBy(x: rect.midX, y: rect.midY)
                switch mascot {
                case .toast, .bear:
                    break
                case .books:
                    break
                case .film:
                    cg.rotate(by: 0.15 * sin(phase))
                case .flame:
                    cg.rotate(by: 0.12 * sin(phase))
                    cg.scaleBy(x: 1, y: 1 + 0.08 * sin(phase))
                }
                cg.translateBy(x: -rect.midX, y: -rect.midY)
            }
            cg.addPath(MascotPaths.scaled(mascot, in: rect.insetBy(dx: 1, dy: 1), width: 6, frame: frame))
            cg.setFillColor(NSColor.black.cgColor); cg.fillPath()
            cg.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }
}
