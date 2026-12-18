// Uygulama simgesini üretir (1024x1024 PNG = icon_512x512@2x.png).
// Derleyip çalıştırın:
//   swiftc scripts/make_icon.swift -o /tmp/make_icon && /tmp/make_icon [çıktı.png]
// Diğer boyutlar bu görselden sips ile türetilir:
//   sips -z 512 512 icon_512x512@2x.png --out icon_512x512.png

import AppKit
import Foundation

let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "Nexora/Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png"

let pixelSize = 1024
let size = NSSize(width: pixelSize, height: pixelSize)

guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: pixelSize,
    pixelsHigh: pixelSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Bitmap oluşturulamadı\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

let bounds = NSRect(origin: .zero, size: size)
let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 24, dy: 24), xRadius: 220, yRadius: 220)

let gradient = NSGradient(colors: [
    NSColor(srgbRed: 0.16, green: 0.40, blue: 0.95, alpha: 1),
    NSColor(srgbRed: 0.36, green: 0.62, blue: 0.98, alpha: 1)
])!
gradient.draw(in: shape, angle: -90)

// İnce iç ışık
NSColor.white.withAlphaComponent(0.18).setStroke()
let highlight = NSBezierPath(roundedRect: bounds.insetBy(dx: 26, dy: 26), xRadius: 218, yRadius: 218)
highlight.lineWidth = 4
highlight.stroke()

// Beyaz SF Symbol (maske ile boyanır)
let configuration = NSImage.SymbolConfiguration(pointSize: 560, weight: .semibold)
if let symbol = NSImage(systemSymbolName: "gauge.with.dots.needle.50percent", accessibilityDescription: nil)?
    .withSymbolConfiguration(configuration) {
    let symbolSize = symbol.size
    let target = NSRect(
        x: (size.width - symbolSize.width) / 2,
        y: (size.height - symbolSize.height) / 2,
        width: symbolSize.width,
        height: symbolSize.height
    )
    let mask = NSImage(size: symbolSize)
    mask.lockFocus()
    NSColor.white.set()
    NSRect(origin: .zero, size: symbolSize).fill()
    symbol.draw(in: NSRect(origin: .zero, size: symbolSize), from: .zero, operation: .destinationIn, fraction: 1)
    mask.unlockFocus()
    mask.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1)
}

NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("PNG üretilemedi\n", stderr)
    exit(1)
}
try png.write(to: URL(fileURLWithPath: outputPath))
print("Yazıldı: \(outputPath)")
