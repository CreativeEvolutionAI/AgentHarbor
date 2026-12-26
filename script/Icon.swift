import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[1])
for base in [16, 32, 128, 256, 512] {
  for scale in 1...2 {
    let side = base * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let factor = CGFloat(side) / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
    let tile = NSBezierPath(
      roundedRect: NSRect(x: 82, y: 82, width: 860, height: 860), xRadius: 194, yRadius: 194)
    NSGradient(
      starting: NSColor(srgbRed: 0.11, green: 0.12, blue: 0.48, alpha: 1),
      ending: NSColor(srgbRed: 0.39, green: 0.42, blue: 1, alpha: 1))!.draw(in: tile, angle: 70)
    for i in 0...2 {
      let y = CGFloat(328 + 144 * i)
      let shape = NSBezierPath()
      shape.move(to: NSPoint(x: 211, y: y))
      shape.line(to: NSPoint(x: 512, y: y + 147))
      shape.line(to: NSPoint(x: 813, y: y))
      shape.line(to: NSPoint(x: 512, y: y - 147))
      shape.close()
      shape.lineJoinStyle = .round
      shape.lineWidth = 42
      [NSColor.systemTeal, NSColor(srgbRed: 0.54, green: 0.87, blue: 1, alpha: 1), NSColor.white][i]
        .set()
      shape.fill()
      shape.stroke()
    }
    let mark = NSBezierPath()
    mark.move(to: NSPoint(x: 445, y: 680))
    mark.line(to: NSPoint(x: 515, y: 646))
    mark.line(to: NSPoint(x: 445, y: 612))
    mark.lineWidth = 32
    mark.lineCapStyle = .round
    mark.lineJoinStyle = .round
    NSColor(srgbRed: 0.23, green: 0.25, blue: 0.77, alpha: 1).set()
    mark.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let file = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: root.appendingPathComponent(file))
  }
}
