import AppKit
import SwiftUI

/// Menu bar glyph: a 3×3 dot grid. The centre dot burns red when any visible repo's owner and account disagree.
func menuBarIcon(alert: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in
        for r in 0..<3 {
            for c in 0..<3 {
                let isCentre = r == 1 && c == 1
                let color: NSColor = alert && isCentre ? NSColor(alertRed) : .black
                color.withAlphaComponent(r == c || r + c == 2 || alert ? 1 : 0.35).setFill()
                NSBezierPath(ovalIn: NSRect(x: 1.5 + CGFloat(c) * 5, y: 1.5 + CGFloat(r) * 5, width: 3, height: 3)).fill()
            }
        }
        return true
    }
    image.isTemplate = !alert  // template follows the menu bar's colour; the alert keeps its red
    return image
}
