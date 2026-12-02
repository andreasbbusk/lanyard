// Draws the app icon, an amber LED "L" on Lanyard's dark ground, into Support/AppIcon.icns.
// Run from the repo root after changing the design: swift scripts/make-icon.swift
import AppKit

let ground = NSColor(red: 0.055, green: 0.055, blue: 0.063, alpha: 1)   // Palette dark ground
let amber = NSColor(red: 1.0, green: 0.69, blue: 0.13, alpha: 1)       // LEDColor.amber
let unlit = NSColor.white.withAlphaComponent(0.07)
let glyph = ["#....", "#....", "#....", "#....", "#....", "#....", "#####"]  // LEDFont's "L"

func png(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024  // drawn on Apple's 1024 grid: an 824 body with a 100 margin
    ground.setFill()
    NSBezierPath(roundedRect: NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s),
                 xRadius: 185 * s, yRadius: 185 * s).fill()
    let pitch = 92 * s, dot = pitch * 0.8
    let left = 512 * s - pitch * 2.5, top = 512 * s + pitch * 3.5
    for (r, row) in glyph.enumerated() {
        for (c, cell) in row.enumerated() {
            let on = cell == "#"
            let bloom = NSShadow()
            bloom.shadowColor = on ? amber.withAlphaComponent(0.7) : .clear
            bloom.shadowBlurRadius = pitch * 0.6
            bloom.set()
            (on ? amber : unlit).setFill()
            NSBezierPath(ovalIn: NSRect(x: left + CGFloat(c) * pitch + (pitch - dot) / 2,
                                        y: top - CGFloat(r + 1) * pitch + (pitch - dot) / 2,
                                        width: dot, height: dot)).fill()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try! png(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try! png(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", set.path, "-o", "Support/AppIcon.icns"]
try! iconutil.run()
iconutil.waitUntilExit()
precondition(iconutil.terminationStatus == 0, "iconutil failed")
print("Wrote Support/AppIcon.icns")
