import AppKit
import CoreGraphics

let output = CommandLine.arguments[1]
let sizes = [16, 32, 128, 256, 512]
func draw(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    func color(_ n: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(red: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255, blue: CGFloat(n & 255)/255, alpha: a)
    }
    let body = NSBezierPath(roundedRect: NSRect(x: 54, y: 54, width: 916, height: 916), xRadius: 210, yRadius: 210)
    cg.saveGState()
    body.addClip()
    let gradient = NSGradient(colors: [color(0x292929), color(0x151515), color(0x0d0d0d)])!
    gradient.draw(in: body, angle: -55)
    cg.restoreGState()
    color(0xc8c8c8, 0.35).setStroke(); body.lineWidth = 3; body.stroke()
    // Match the calligraphic Kairo glyph used in the app.
    cg.saveGState()
    cg.translateBy(x: 0, y: 1024)
    cg.scaleBy(x: 10.24, y: -10.24)
    cg.addPath(CairoEmblemPath.make())
    cg.clip(using: .evenOdd)
    let colors = [color(0xf5f5f5).cgColor, color(0xc6c6c6).cgColor, color(0x777777).cgColor] as CFArray
    let fill = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.48, 1])!
    cg.drawLinearGradient(fill, start: CGPoint(x: 20, y: 12), end: CGPoint(x: 85, y: 88), options: [])
    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
let fm = FileManager.default
try fm.createDirectory(atPath: output, withIntermediateDirectories: true)
for size in sizes {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        try draw(size * scale).write(to: URL(fileURLWithPath: "\(output)/icon_\(size)x\(size)\(suffix).png"))
    }
}
