import SwiftUI
import LanyardCore

/// An account letter on a dim LED grid. On change it re-lights column by column.
struct DotMatrix: View {
    @Environment(\.ink) private var ink
    let account: Account
    var pitch: CGFloat = 4.4
    /// nil uses the theme's glow.
    var bloom: Double? = nil
    /// Hint of the letter a click would switch to, glowing faintly in the unlit dots.
    var ghost: Account? = nil
    @State private var litColumns = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { ctx, _ in
            let dot = pitch * 0.8
            let ghostGlyph = ghost?.glyph
            for (r, row) in account.glyph.enumerated() {
                for (c, cell) in row.enumerated() {
                    let rect = CGRect(x: CGFloat(c) * pitch, y: CGFloat(r) * pitch, width: dot, height: dot)
                    let on = cell == "#" && c < litColumns
                    let hinted = ghostGlyph.map { Array($0[r])[c] == "#" } ?? false
                    let color: Color = switch (on, hinted) {
                    case (true, true): ink.lit(account)
                    case (true, false): ink.lit(account).opacity(ghost == nil ? 1 : 0.55)  // fades where the next letter has no dot
                    case (false, true): ink.lit(ghost!).opacity(0.45)
                    case (false, false): ink.unlit
                    }
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .frame(width: pitch * 5, height: pitch * 7)
        .shadow(color: ink.lit(account).opacity(bloom ?? ink.glow), radius: 3)   // LED bloom
        .onChange(of: account) {
            guard !reduceMotion else { return }
            litColumns = 0
            Task { @MainActor in
                for c in 1...5 { try? await Task.sleep(for: .milliseconds(40)); litColumns = c }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(account.rawValue) account")
    }
}
