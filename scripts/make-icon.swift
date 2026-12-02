// Draws the app icon, the menu bar's 3×3 dot grid lit on Lanyard's dark ground, into Support/AppIcon.icns.
// Run from the repo root after changing the design: swift scripts/make-icon.swift
import AppKit

let ground = NSColor(red: 0.055, green: 0.055, blue: 0.063, alpha: 1)   // Palette dark ground
let led = NSColor(red: 0.86, green: 0.92, blue: 0.97, alpha: 1)        // the Mono LED

func png(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024  // drawn on Apple's 1024 grid: an 824 body with a 100 margin
    let body = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    ground.setFill()
    NSBezierPath(roundedRect: body, xRadius: 185 * s, yRadius: 185 * s).fill()
    let dot = 128 * s, step = 200 * s, origin = 512 * s - step - dot / 2
    for r in 0..<3 {
        for c in 0..<3 {
            let lit = r == c || r + c == 2  // the same X the menu bar draws at full strength
            let shadow = NSShadow()
            shadow.shadowColor = lit ? led.withAlphaComponent(0.6) : .clear
            shadow.shadowBlurRadius = 48 * s
            shadow.set()
            led.withAlphaComponent(lit ? 1 : 0.18).setFill()
            NSBezierPath(ovalIn: NSRect(x: origin + CGFloat(c) * step, y: origin + CGFloat(r) * step,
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
