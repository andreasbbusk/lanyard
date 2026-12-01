import SwiftUI
import LanyardCore

/// The settings, look and repo list, shared by the menu bar panel and the settings window.
@MainActor enum AppState {
    static var demo = false
    static let store: RepoStore = {
        if demo { return Demo.store() }
        let store = RepoStore(settings: Config())
        store.refresh()
        return store
    }()
    static let appearance: Appearance = {
        if demo { return Appearance(defaults: UserDefaults(suiteName: "lanyard-demo")!) }
        let appearance = Appearance()
        appearance.handOverColors(to: store.settings)
        return appearance
    }()
}

struct LanyardApp: App {
    @StateObject private var store = AppState.store
    @StateObject private var config = AppState.store.settings
    @StateObject private var appearance = AppState.appearance

    var body: some Scene {
        MenuBarExtra {
            MenuView().modifier(Shared(store: store, config: config, appearance: appearance))
        } label: {
            Image(nsImage: menuBarIcon(alert: store.hasVisibleMismatch))
                .accessibilityLabel("Lanyard")
        }
        .menuBarExtraStyle(.window)

        Window("Lanyard Settings", id: "settings") {
            SettingsView().modifier(Shared(store: store, config: config, appearance: appearance))
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .commands {
            CommandGroup(replacing: .appSettings) { OpenSettingsButton() }
        }
    }
}

/// Hands the shared objects and the theme to a scene's root view.
private struct Shared: ViewModifier {
    let store: RepoStore
    let config: Config
    let appearance: Appearance

    func body(content: Content) -> some View {
        content
            .modifier(Themed())
            .environmentObject(store)
            .environmentObject(config)
            .environmentObject(appearance)
    }
}

/// Opens the settings window and brings it forward; a menu bar app has to activate itself.
struct OpenSettingsButton: View {
    @Environment(\.openWindow) private var openWindow
    var title = "Settings…"

    var body: some View {
        Button(title) {
            NSApp.activate()
            openWindow(id: "settings")
        }
        .keyboardShortcut(",")
    }
}

@main
enum Main {
    @MainActor static func main() {
        let args = CommandLine.arguments
        AppState.demo = args.contains("--demo")
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Snapshot.write(to: args[i + 1])
            exit(Snapshot.fontsRegistered ? 0 : 1)
        }
        // Build the shared state, including its one-off migrations, before SwiftUI's first update:
        // publishing changes while SwiftUI creates the scenes aborts the app.
        _ = AppState.store
        _ = AppState.appearance
        LanyardApp.main()
    }
}
