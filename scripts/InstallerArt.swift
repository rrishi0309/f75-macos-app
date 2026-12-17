import AppKit

let size = NSSize(width: 580, height: 324)
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1160, pixelsHigh: 648,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
image.size = size
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)!
NSGradient(starting: NSColor(srgbRed: 0.86, green: 0.96, blue: 0.95, alpha: 1),
    ending: NSColor(srgbRed: 0.91, green: 0.94, blue: 0.99, alpha: 1))!
    .draw(in: NSRect(origin: .zero, size: size), angle: -65)
let title = NSAttributedString(string: "Drag F75 to Applications", attributes: [
    .font: NSFont.systemFont(ofSize: 23, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0.10, green: 0.18, blue: 0.25, alpha: 1)])
title.draw(at: NSPoint(x: (580 - title.size().width) / 2, y: 250))
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 252, y: 151))
arrow.line(to: NSPoint(x: 328, y: 151))
arrow.move(to: NSPoint(x: 311, y: 168))
arrow.line(to: NSPoint(x: 328, y: 151))
arrow.line(to: NSPoint(x: 311, y: 134))
arrow.lineWidth = 5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor(srgbRed: 0, green: 0.53, blue: 0.45, alpha: 1).setStroke()
arrow.stroke()
NSGraphicsContext.current = nil
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
