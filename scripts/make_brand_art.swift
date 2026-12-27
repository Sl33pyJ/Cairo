import AppKit
import CoreGraphics

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let w = 1280, h = 640
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
let cg = context.cgContext
let space = CGColorSpaceCreateDeviceRGB()
func c(_ n: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255, blue: CGFloat(n & 255)/255, alpha: a)
}
let gradient = CGGradient(colorsSpace: space, colors: [c(0x282c34), c(0x151719), c(0x08090a)] as CFArray, locations: [0,0.55,1])!
cg.drawLinearGradient(gradient, start: CGPoint(x: 0,y: 640), end: CGPoint(x: 1200,y: 0), options: [])
for i in 0..<38 {
    let path = CGMutablePath()
    for x in stride(from: 650, through: 1320, by: 4) {
        let f = CGFloat(x)
        let y = CGFloat(i)*9 + 65 + sin(f*0.006 + CGFloat(i)*0.065)*75
        if x == 650 { path.move(to: CGPoint(x: f,y: y)) } else { path.addLine(to: CGPoint(x: f,y: y)) }
    }
    cg.addPath(path); cg.setStrokeColor(c(0xc5cbd6, 0.08 + CGFloat(i%4)*0.025)); cg.setLineWidth(1); cg.strokePath()
}
cg.saveGState()
cg.translateBy(x: 850, y: 485); cg.scaleBy(x: 3, y: -3)
cg.addPath(CairoEmblemPath.make()); cg.setFillColor(c(0xe4e7ed)); cg.drawPath(using: .eoFill)
cg.restoreGState()
func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, _ x: CGFloat, _ y: CGFloat) {
    (s as NSString).draw(at: CGPoint(x: x,y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}
text("C A I R O   /   M A C O S", 16, .semibold, .lightGray, 70, 530)
text("Cairo", 108, .heavy, .white, 64, 290)
text("A personal anime library for Mac.", 28, .medium, .lightGray, 72, 235)
text("DISCOVER   /   ORGANIZE   /   WATCH", 15, .semibold, .gray, 72, 96)
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: output)
