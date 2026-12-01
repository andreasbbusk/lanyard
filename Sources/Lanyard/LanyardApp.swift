import AppKit
import Combine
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

/// Hands the shared objects and the theme to a window's root view.
struct Shared: ViewModifier {
    func body(content: Content) -> some View {
        content
            .modifier(Themed())
            .environmentObject(AppState.store)
            .environmentObject(AppState.store.settings)
            .environmentObject(AppState.appearance)
    }
}

/// Opens the settings window.
struct OpenSettingsButton: View {
    var title = "Settings…"

    var body: some View {
        Button(title) { SettingsWindow.shared.show() }
            .keyboardShortcut(",")
    }
}

// MARK: - Menu bar item and panel

/// Lanyard's menu bar item and its panel. Owned here rather than through SwiftUI's MenuBarExtra,
/// which can't be opened from code, so a click and the global hotkey share one toggle.
@MainActor final class StatusController: NSObject, NSWindowDelegate {
    static let shared = StatusController()
    private var item: NSStatusItem?
    private var panel: Panel?
    private var watch: AnyCancellable?

    func start() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.setAccessibilityLabel("Lanyard")
        self.item = item
        updateIcon()
        // The icon turns red when a visible repo needs attention.
        watch = AppState.store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.updateIcon() } }
    }

    private func updateIcon() {
        item?.button?.image = menuBarIcon(alert: AppState.store.hasVisibleMismatch)
    }

    @objc private func clicked() { toggle() }

    func toggle() {
        if let panel, panel.isVisible { close() } else { show() }
    }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        if let host = panel.contentView { panel.setContentSize(host.fittingSize) }
        place(panel)
        panel.makeKeyAndOrderFront(nil)
        item?.button?.highlight(true)
    }

    func close() {
        panel?.orderOut(nil)
        item?.button?.highlight(false)
    }

    private func makePanel() -> Panel {
        let panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 400),
                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.delegate = self
        let host = NSHostingView(rootView: MenuView().modifier(Shared()))
        host.wantsLayer = true
        host.layer?.cornerRadius = 10
        host.layer?.masksToBounds = true
        panel.contentView = host
        return panel
    }

    /// Under the menu bar item, kept on screen.
    private func place(_ panel: NSPanel) {
        guard let button = item?.button, let buttonWindow = button.window else { return }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = (buttonWindow.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        var x = anchor.midX - panel.frame.width / 2
        x = min(max(x, screen.minX + 8), screen.maxX - panel.frame.width - 8)
        panel.setFrameTopLeftPoint(NSPoint(x: x, y: anchor.minY - 4))
    }

    // Closes like a menu when you click elsewhere.
    func windowDidResignKey(_ notification: Notification) { close() }
}

/// A borderless panel that can still take keyboard focus, for the clone field.
final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { MainActor.assumeIsolated { StatusController.shared.close() } }
}

// MARK: - Settings window

@MainActor final class SettingsWindow {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show() {
        StatusController.shared.close()
        let window = self.window ?? make()
        self.window = window
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func make() -> NSWindow {
        let host = NSHostingView(rootView: SettingsView().modifier(Shared()))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Lanyard Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        return window
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            NSApp.mainMenu = mainMenu()
            StatusController.shared.start()
            HotKey.shared.apply(Shortcut.saved)
        }
    }

    /// Never shown (Lanyard has no Dock icon), but text fields need Edit's shortcuts: ⌘C, ⌘V, ⌘Z, ⌘A.
    @MainActor private func mainMenu() -> NSMenu {
        let main = NSMenu()
        let app = NSMenu()
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        app.addItem(settings)
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Lanyard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for (title, menu) in [("Lanyard", app), ("Edit", edit), ("Window", window)] {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        return main
    }

    @objc func openSettings() { MainActor.assumeIsolated { SettingsWindow.shared.show() } }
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
        // Shared state and its one-off migrations, before any view exists.
        _ = AppState.store
        _ = AppState.appearance
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}
