// Draws Resources/AppIcon.icns. Run from the project folder: swift tools/icon.swift
import AppKit

func draw(_ size: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: size / 1024); t.concat()

    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGradient(starting: NSColor(red: 0.20, green: 0.38, blue: 0.60, alpha: 1),
               ending: NSColor(red: 0.08, green: 0.17, blue: 0.31, alpha: 1))!.draw(in: tile, angle: -90)

    NSColor(red: 0.97, green: 0.98, blue: 1, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 292, y: 220, width: 440, height: 584), xRadius: 36, yRadius: 36).fill()

    let moon = NSBezierPath()
    moon.appendArc(withCenter: NSPoint(x: 512, y: 640), radius: 88, startAngle: 65, endAngle: 295)
    moon.appendArc(withCenter: NSPoint(x: 566, y: 640), radius: 81, startAngle: 259, endAngle: 101, clockwise: true)
    moon.close()
    NSColor(red: 0.13, green: 0.27, blue: 0.45, alpha: 1).setFill()
    moon.fill()

    NSColor(red: 0.60, green: 0.69, blue: 0.80, alpha: 1).setFill()
    for (y, width) in [(462, 300), (386, 300), (310, 190)] {
        NSBezierPath(roundedRect: NSRect(x: 362, y: y, width: width, height: 28), xRadius: 14, yRadius: 14).fill()
    }
    NSGraphicsContext.current!.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try draw(CGFloat(points)).write(to: set.appendingPathComponent("icon_\(points)x\(points).png"))
    try draw(CGFloat(points * 2)).write(to: set.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try p.run(); p.waitUntilExit()
if CommandLine.arguments.count > 1 { try draw(512).write(to: URL(fileURLWithPath: CommandLine.arguments[1])) }
