import AppKit

func color(_ hex: Int, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func tile(_ rect: CGRect, _ radius: CGFloat, _ top: Int, _ bottom: Int,
          _ shadow: CGFloat, blur: CGFloat, dy: CGFloat, border: CGFloat = 5) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGraphicsContext.saveGraphicsState()
    let shade = NSShadow()
    shade.shadowOffset = .init(width: 0, height: dy)
    shade.shadowBlurRadius = blur
    shade.shadowColor = color(0x001341, alpha: shadow)
    shade.set()
    color(bottom).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(top), ending: color(bottom))!.draw(in: path, angle: -69)
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    color(0xffffff, alpha: 0.42).setStroke()
    path.lineWidth = border
    path.stroke()
    NSGraphicsContext.restoreGraphicsState()
}

func icon(pixels: Int) -> Data {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: image)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    tile(.init(x: 100, y: 100, width: 824, height: 824), 187, 0x21b4ff, 0x3042ce, 0.27, blur: 32, dy: -14)
    NSGraphicsContext.saveGraphicsState()
    ctx.cgContext.translateBy(x: 469, y: 555)
    ctx.cgContext.rotate(by: 0.15)
    tile(.init(x: -198, y: -210, width: 396, height: 438), 75, 0xccfff5, 0x51d5ff, 0.28, blur: 26, dy: -13)
    NSGraphicsContext.restoreGraphicsState()
    tile(.init(x: 365, y: 247, width: 400, height: 441), 76, 0xffffff, 0xdff1ff, 0.4, blur: 31, dy: -16)
    color(0x2366e8).setFill()
    NSBezierPath(roundedRect: .init(x: 444, y: 496, width: 242, height: 48), xRadius: 24, yRadius: 24).fill()
    NSBezierPath(roundedRect: .init(x: 444, y: 394, width: 156, height: 48), xRadius: 24, yRadius: 24).fill()
    NSGraphicsContext.restoreGraphicsState()
    return image.representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try icon(pixels: size * scale).write(to: output.appendingPathComponent(name))
    }
}
