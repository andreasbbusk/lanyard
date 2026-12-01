import SwiftUI
import LanyardCore

extension Account {
    /// 5×7 LED glyph, one string per row; `#` is a lit dot.
    var glyph: [String] {
        self == .work
            ? ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"]
            : ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."]
    }
}
