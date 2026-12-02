import AppKit
import SwiftUI

/// Menu bar glyph: the app icon's LED "L" on a 5×7 dot grid. The L burns red when any visible repo needs attention.
func menuBarIcon(alert: Bool) -> NSImage {
    let pitch: CGFloat = 2.2, dot: CGFloat = 1.8
    let image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in
        let left = (16 - pitch * 5) / 2, top = (16 - pitch * 7) / 2
        for (r, row) in LEDFont.glyph("L").enumerated() {
            for (c, cell) in row.enumerated() {
                let on = cell == "#"
                let color: NSColor = alert && on ? NSColor(alertRed) : .black
                color.withAlphaComponent(on ? 1 : 0.25).setFill()
                NSBezierPath(ovalIn: NSRect(x: left + CGFloat(c) * pitch + (pitch - dot) / 2,
                                            y: top + CGFloat(r) * pitch + (pitch - dot) / 2,
                                            width: dot, height: dot)).fill()
            }
        }
        return true
    }
    image.isTemplate = !alert  // template follows the menu bar's colour; the alert keeps its red
    return image
}
