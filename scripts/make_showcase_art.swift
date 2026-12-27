import AppKit
import CoreGraphics

// Original fictional landscape for the public UI showcase.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let w = 1600, h = 700
let space = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ n: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255, blue: CGFloat(n & 255)/255, alpha: a)
}
func gradient(_ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
    ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
gradient([c(0x10192f), c(0x354968), c(0xbe847d), c(0xe4b49a)], CGPoint(x: 0,y: 700), CGPoint(x: 0,y: 0))
ctx.saveGState()
ctx.setFillColor(c(0xffe6c6))
ctx.fillEllipse(in: CGRect(x: 1100, y: 380, width: 155, height: 155))
ctx.restoreGState()
var seed: UInt64 = 471
func random() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1; return CGFloat((seed >> 33) & 0x7fffffff) / 2147483647 }
for _ in 0..<290 {
    let x = random()*1600, y = 410+random()*290, r = 0.5+random()*1.5
    ctx.setFillColor(c(0xffe6d3, 0.2+random()*0.55)); ctx.fillEllipse(in: CGRect(x: x,y: y,width: r,height: r))
}
func ridge(_ base: CGFloat, _ amp: CGFloat, _ color: Int, _ phase: CGFloat) {
    let p = CGMutablePath(); p.move(to: .zero)
    for x in stride(from: 0, through: 1600, by: 4) {
        let f = CGFloat(x)
        let y = base + amp * (sin(f*0.006+phase)*0.54 + sin(f*0.015+phase)*0.26 + sin(f*0.036)*0.10)
        p.addLine(to: CGPoint(x: f,y: y))
    }
    p.addLine(to: CGPoint(x: 1600,y: 0)); p.closeSubpath()
    ctx.addPath(p); ctx.setFillColor(c(color)); ctx.fillPath()
}
ridge(300, 100, 0x62667a, 1)
ridge(240, 85, 0x414b63, 3)
for x in stride(from: 0, through: 1600, by: 19) {
    let height = 20 + random()*85
    let y: CGFloat = 135
    ctx.setFillColor(c(0x303b53)); ctx.fill(CGRect(x: CGFloat(x),y: y,width: 14+random()*8,height: height))
    for j in 0..<4 {
        if random() > 0.34 {
            ctx.setFillColor(c(0xf6c999, 0.3+random()*0.55))
            ctx.fill(CGRect(x: CGFloat(x)+4,y: y+12+CGFloat(j)*14,width: 2,height: 5))
        }
    }
}
ridge(120, 45, 0x202c42, 0)
ridge(65, 38, 0x141e32, 2)
for _ in 0..<150 {
    let x = random()*1600, y = random()*700
    ctx.setStrokeColor(c(0xf6d8c8, 0.08)); ctx.setLineWidth(0.7)
    ctx.move(to: CGPoint(x: x,y: y)); ctx.addLine(to: CGPoint(x: x-5,y: y-15)); ctx.strokePath()
}
let image = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try image.representation(using: .png, properties: [:])!.write(to: out)
