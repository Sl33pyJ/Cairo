import AppKit
import CoreGraphics

// Run with MascotPaths.swift and this file compiled as main.swift.
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fm = FileManager.default
let iconset = root.appendingPathComponent("Cairo.iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
func svgPath(_ path: CGPath) -> String {
    var parts: [String] = []
    func point(_ p: CGPoint) -> String { "\(p.x) \(p.y)" }
    path.applyWithBlock { ptr in
        let e = ptr.pointee
        switch e.type {
        case .moveToPoint: parts.append("M " + point(e.points[0]))
        case .addLineToPoint: parts.append("L " + point(e.points[0]))
        case .addQuadCurveToPoint: parts.append("Q " + point(e.points[0]) + " " + point(e.points[1]))
        case .addCurveToPoint: parts.append("C " + point(e.points[0]) + " " + point(e.points[1]) + " " + point(e.points[2]))
        case .closeSubpath: parts.append("Z")
        @unknown default: break
        }
    }
    return parts.joined(separator: " ")
}
for mascot in MenuMascot.allCases {
    let svg = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
      <path d="\(svgPath(MascotPaths.path(mascot)))" fill="none" stroke="currentColor" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>
    </svg>
    """
    try svg.write(to: root.appendingPathComponent(mascot.rawValue.lowercased() + ".svg"), atomically: true, encoding: .utf8)
}
func draw(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let bg = NSBezierPath(roundedRect: NSRect(x: 55, y: 55, width: 914, height: 914), xRadius: 205, yRadius: 205)
    NSColor(calibratedWhite: 0.12, alpha: 1).setFill(); bg.fill()
    NSColor(calibratedWhite: 0.72, alpha: 0.4).setStroke(); bg.lineWidth = 3; bg.stroke()
    cg.translateBy(x: 0, y: 1024); cg.scaleBy(x: 10.24, y: -10.24)
    cg.addPath(MascotPaths.path(.toast))
    cg.setStrokeColor(NSColor(red: 1, green: 0.82, blue: 0.62, alpha: 1).cgColor)
    cg.setLineWidth(4.5); cg.setLineCap(.round); cg.setLineJoin(.round); cg.strokePath()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        try draw(size * scale).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
