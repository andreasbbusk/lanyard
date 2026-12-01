import SwiftUI
import LanyardCore

/// The colours of one theme. Views read it from the environment as `ink`.
struct Palette {
    var ground: Color       // panel and window background
    var card: Color         // grouped rows in settings
    var raised: Color       // hover
    var rule: Color
    var text: Color
    var muted: Color
    var unlit: Color        // LED off
    var warn: Color         // owner mismatch, errors
    var work: Color
    var personal: Color
    var glow: Double        // LED bloom strength, 0 = off
    var isDark: Bool

    func lit(_ account: Account) -> Color { account == .work ? work : personal }

    /// Neutral marks that aren't about one account, such as the selected sidebar item.
    var control: Color { isDark ? Color(white: 0.78) : Color(white: 0.2) }

    static func make(dark: Bool, work: LEDColor, personal: LEDColor, glow: Bool) -> Palette {
        dark
            ? Palette(ground: Color(red: 0.055, green: 0.055, blue: 0.063), card: .white.opacity(0.04),
                      raised: .white.opacity(0.045), rule: .white.opacity(0.08), text: Color(white: 0.93),
                      muted: Color(white: 0.56), unlit: .white.opacity(0.12),
                      warn: Color(red: 1.0, green: 0.36, blue: 0.31),
                      work: work.onDark, personal: personal.onDark, glow: glow ? 0.35 : 0, isDark: true)
            : Palette(ground: Color(red: 0.957, green: 0.949, blue: 0.933), card: .white,
                      raised: .black.opacity(0.045), rule: .black.opacity(0.08), text: Color(white: 0.09),
                      muted: Color(white: 0.42), unlit: .black.opacity(0.08),
                      warn: Color(red: 0.82, green: 0.18, blue: 0.13),
                      work: work.onLight, personal: personal.onLight, glow: glow ? 0.22 : 0, isDark: false)
    }

    static let standard = make(dark: true, work: .white, personal: .amber, glow: true)
}

/// The LED colours an account can light up in. Each has a dark- and a light-ground version.
enum LEDColor: String, CaseIterable, Identifiable {
    case white, amber, green, cyan, violet, pink
    var id: String { rawValue }
    /// `white` is stored as before but shown as Mono: it is white on dark and graphite on light.
    var name: String { self == .white ? "Mono" : rawValue.capitalized }

    var onDark: Color {
        switch self {
        case .white: Color(red: 0.86, green: 0.92, blue: 0.97)
        case .amber: Color(red: 1.0, green: 0.69, blue: 0.13)
        case .green: Color(red: 0.36, green: 1.0, blue: 0.55)
        case .cyan: Color(red: 0.31, green: 0.82, blue: 1.0)
        case .violet: Color(red: 0.70, green: 0.56, blue: 1.0)
        case .pink: Color(red: 1.0, green: 0.42, blue: 0.68)
        }
    }

    /// Deeper versions that hold contrast on the light ground; white becomes graphite.
    var onLight: Color {
        switch self {
        case .white: Color(red: 0.17, green: 0.20, blue: 0.25)
        case .amber: Color(red: 0.86, green: 0.50, blue: 0.0)
        case .green: Color(red: 0.05, green: 0.60, blue: 0.27)
        case .cyan: Color(red: 0.0, green: 0.52, blue: 0.75)
        case .violet: Color(red: 0.42, green: 0.27, blue: 0.85)
        case .pink: Color(red: 0.86, green: 0.17, blue: 0.47)
        }
    }
}

enum Theme: String, CaseIterable, Identifiable {
    case system, dark, light
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

enum Density: String, CaseIterable, Identifiable {
    case comfortable, compact
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
}

/// Per-Mac look preferences. Stored in the app's UserDefaults, not git config: they don't affect git.
@MainActor final class Appearance: ObservableObject {
    private let defaults: UserDefaults
    @Published var theme: Theme { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    @Published var workColor: LEDColor { didSet { defaults.set(workColor.rawValue, forKey: "workColor") } }
    @Published var personalColor: LEDColor { didSet { defaults.set(personalColor.rawValue, forKey: "personalColor") } }
    @Published var glow: Bool { didSet { defaults.set(glow, forKey: "glow") } }
    @Published var density: Density { didSet { defaults.set(density.rawValue, forKey: "density") } }
    @Published var showBranch: Bool { didSet { defaults.set(showBranch, forKey: "showBranch") } }
    @Published var showEmails: Bool { didSet { defaults.set(showEmails, forKey: "showEmails") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .dark
        workColor = LEDColor(rawValue: defaults.string(forKey: "workColor") ?? "") ?? .white
        personalColor = LEDColor(rawValue: defaults.string(forKey: "personalColor") ?? "") ?? .amber
        glow = defaults.object(forKey: "glow") as? Bool ?? true
        density = Density(rawValue: defaults.string(forKey: "density") ?? "") ?? .comfortable
        showBranch = defaults.object(forKey: "showBranch") as? Bool ?? true
        showEmails = defaults.object(forKey: "showEmails") as? Bool ?? true
    }

    func reset() {
        theme = .dark; workColor = .white; personalColor = .amber
        glow = true; density = .comfortable; showBranch = true; showEmails = true
    }

    /// The scheme to draw in: the chosen theme, or the system's when the theme is System.
    func scheme(system: ColorScheme) -> ColorScheme {
        switch theme { case .system: system; case .dark: .dark; case .light: .light }
    }

    func palette(system: ColorScheme) -> Palette {
        .make(dark: scheme(system: system) == .dark, work: workColor, personal: personalColor, glow: glow)
    }
}

extension EnvironmentValues {
    @Entry var ink: Palette = .standard
    @Entry var density: Density = .comfortable
}

/// Applies the appearance below: palette, density, and the matching scheme for native controls.
struct Themed: ViewModifier {
    @EnvironmentObject var appearance: Appearance
    @Environment(\.colorScheme) private var system

    func body(content: Content) -> some View {
        let palette = appearance.palette(system: system)
        content
            .environment(\.ink, palette)
            .environment(\.density, appearance.density)
            .environment(\.colorScheme, appearance.scheme(system: system))
            // Controls keep the system accent: an on switch must read as on, and account colours mark accounts only.
    }
}

/// The mismatch red, used where no palette is around (the menu bar icon).
let alertRed = Color(red: 1.0, green: 0.36, blue: 0.31)

extension Font {
    /// Geist ships in `Support/Fonts` and is registered through `ATSApplicationFontsPath`.
    static func geist(_ size: CGFloat, medium: Bool = false) -> Font {
        .custom(medium ? "Geist-Medium" : "Geist-Regular", size: size)
    }
    static func mono(_ size: CGFloat, medium: Bool = false) -> Font {
        .custom(medium ? "GeistMono-Medium" : "GeistMono-Regular", size: size)
    }
}
