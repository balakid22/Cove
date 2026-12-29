// Generate the app's original vector artwork at every native macOS icon size.
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let components = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: components + [alpha])!
}

func shape(inset: CGFloat = 0) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 512, y: 100))
    for i in 0..<4 {
        let t = CGAffineTransform(translationX: 512, y: 512)
            .rotated(by: CGFloat(i) * .pi / 2).translatedBy(x: -512, y: -512)
        p.addLine(to: CGPoint(x: 655, y: 100), transform: t)
        p.addCurve(to: CGPoint(x: 869, y: 155), control1: CGPoint(x: 771, y: 100),
                   control2: CGPoint(x: 823, y: 113), transform: t)
        p.addCurve(to: CGPoint(x: 924, y: 369), control1: CGPoint(x: 911, y: 201),
                   control2: CGPoint(x: 924, y: 253), transform: t)
        p.addLine(to: CGPoint(x: 924, y: 512), transform: t)
    }
    p.closeSubpath()
    var transform = CGAffineTransform(translationX: 512, y: 512)
        .scaledBy(x: 1 - inset / 412, y: 1 - inset / 412).translatedBy(x: -512, y: -512)
    return p.copy(using: &transform)!
}

func render(_ size: Int) -> Data {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: scale, y: -scale)
    func shade(_ colors: [CGColor], from start: CGPoint, to end: CGPoint) {
        ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!,
            start: start, end: end, options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func glow(_ rgb: Int, _ alpha: CGFloat, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        let center = CGPoint(x: x, y: y)
        let gradient = CGGradient(colorsSpace: space, colors: [color(rgb, alpha), color(rgb, 0)] as CFArray, locations: nil)!
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -15 * scale), blur: 23 * scale, color: color(0x010617, 0.34))
    ctx.addPath(shape())
    ctx.setFillColor(color(0x091729))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(shape())
    ctx.clip()
    shade([color(0x16304A), color(0x071522), color(0x031327)],
          from: CGPoint(x: 512, y: 98), to: CGPoint(x: 512, y: 910))
    glow(0x08AAC0, 0.33, 120, 160, 609)
    glow(0x2469FD, 0.4, 830, 851, 475)
    glow(0x0689B6, 0.35, 240, 710, 406)
    ctx.addPath(shape(inset: 5))
    ctx.setLineWidth(9)
    ctx.replacePathWithStrokedPath()
    ctx.saveGState()
    ctx.clip()
    shade([color(0xD1FFFE, 0.48), color(0xC3F8FF, 0.02), color(0xB6CBFF, 0.24)],
          from: CGPoint(x: 512, y: 100), to: CGPoint(x: 512, y: 922))
    ctx.restoreGState()

    let waves = [[0xAFFFF0,0x51F7D1,0x47F3E1], [0x65FCD3,0x2DDBF1,0x57CFFF], [0x30E1E6,0x36ACFF,0x7793FF]]
    for i in 0..<3 {
        let y = CGFloat(i - 1) * 149 + 512
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 249, y: y + 36))
        p.addCurve(to: CGPoint(x: 512, y: y), control1: CGPoint(x: 354, y: y + 36),
                   control2: CGPoint(x: 389, y: y - 118))
        p.addCurve(to: CGPoint(x: 775, y: y - 36), control1: CGPoint(x: 635, y: y + 118),
                   control2: CGPoint(x: 670, y: y - 36))
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setLineWidth(size <= 32 ? 85 : 76)
        ctx.setLineCap(.round)
        ctx.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0x000C20, 0.54))
        ctx.setStrokeColor(color(waves[i][1]))
        ctx.strokePath()
        ctx.addPath(p)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        shade(waves[i].map { color($0) }, from: CGPoint(x: 220, y: y - 20), to: CGPoint(x: 820, y: y + 52))
        if size > 32 {
            ctx.addPath(p)
            ctx.setLineWidth(70)
            ctx.replacePathWithStrokedPath()
            ctx.setStrokeColor(color(0xFFFFFF, 0.21))
            ctx.setLineWidth(6)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for factor in 1...2 {
        let suffix = factor == 2 ? "@2x" : ""
        let path = output.appending(path: "icon_\(points)x\(points)\(suffix).png")
        try render(points * factor).write(to: path)
    }
}
