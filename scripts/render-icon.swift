// Draws the 1024×1024 app icon and writes it as a PNG.
// Usage: swift scripts/render-icon.swift <output.png>
// Plain CoreGraphics shapes only (no SF Symbols: their license does not allow use in app icons).
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

/// Four-point sparkle with concave sides.
func sparkle(at center: CGPoint, radius: CGFloat, waist: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let c = center
    path.move(to: CGPoint(x: c.x, y: c.y + radius))
    path.addQuadCurve(to: CGPoint(x: c.x + radius, y: c.y), control: CGPoint(x: c.x + waist, y: c.y + waist))
    path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - radius), control: CGPoint(x: c.x + waist, y: c.y - waist))
    path.addQuadCurve(to: CGPoint(x: c.x - radius, y: c.y), control: CGPoint(x: c.x - waist, y: c.y - waist))
    path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + radius), control: CGPoint(x: c.x - waist, y: c.y + waist))
    path.closeSubpath()
    return path
}

guard let context = CGContext(
    data: nil, width: Int(canvas), height: Int(canvas), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { fatalError("Could not create drawing context") }

// macOS icon grid: 824 pt body centred on a 1024 pt canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Drop shadow under the body.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
context.addPath(shape)
context.setFillColor(color(0x2F6FE4))
context.fillPath()
context.restoreGState()

// Background gradient: cyan at the top to deep blue at the bottom.
context.saveGState()
context.addPath(shape)
context.clip()
let background = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [color(0x2FD4D0), color(0x2F7DE8), color(0x4B3FD6)] as CFArray,
    locations: [0, 0.55, 1]
)!
context.drawLinearGradient(background, start: CGPoint(x: 300, y: 924), end: CGPoint(x: 724, y: 100),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

// Soft light in the upper left for depth.
let glow = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)] as CFArray,
    locations: [0, 1]
)!
context.drawRadialGradient(glow, startCenter: CGPoint(x: 330, y: 800), startRadius: 0,
                           endCenter: CGPoint(x: 330, y: 800), endRadius: 560, options: [])
context.restoreGState()

// Sparkles: one large, two small.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x10206B, 0.35))
context.setFillColor(color(0xFFFFFF))
context.addPath(sparkle(at: CGPoint(x: 470, y: 460), radius: 270, waist: 34))
context.fillPath()
context.setFillColor(color(0xFFFFFF, 0.95))
context.addPath(sparkle(at: CGPoint(x: 728, y: 724), radius: 118, waist: 15))
context.fillPath()
context.setFillColor(color(0xFFFFFF, 0.85))
context.addPath(sparkle(at: CGPoint(x: 744, y: 296), radius: 72, waist: 10))
context.fillPath()
context.restoreGState()

guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
          URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("Could not create the PNG") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(output)") }
print("Wrote \(output)")
