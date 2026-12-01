import SwiftUI
import LanyardCore

/// Dev tool: `Lanyard --snapshot <prefix>` renders the real panel to `<prefix>.png` and the
/// menu bar icon to `<prefix>-icon.png`. The renderer can't draw native buttons.
enum Snapshot {
    static var fontsRegistered: Bool {
        ["Geist-Regular", "Geist-Medium", "GeistMono-Regular", "GeistMono-Medium"]
            .allSatisfy { NSFont(name: $0, size: 12) != nil }
    }

    @MainActor static func write(to prefix: String) {
        let store = AppState.demo ? Demo.store() : RepoStore(settings: Config())
        var done = false
        Task { await store.load(); done = true }
        while !done { RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
        let panel = ImageRenderer(content: MenuView().environment(\.isSnapshot, true).modifier(Themed())
            .environmentObject(store).environmentObject(store.settings).environmentObject(AppState.appearance))
        panel.scale = 2
        save(panel.nsImage, "\(prefix).png")

        let icon = NSImage(size: NSSize(width: 64, height: 32), flipped: false) { _ in
            menuBarIcon(alert: false).draw(in: NSRect(x: 0, y: 0, width: 32, height: 32))
            menuBarIcon(alert: true).draw(in: NSRect(x: 32, y: 0, width: 32, height: 32))
            return true
        }
        save(icon, "\(prefix)-icon.png")

        // The flip hint: each letter as it looks while hovered, with the other letter showing through.
        let hint = ImageRenderer(content: HStack(spacing: 16) {
            let accounts = store.settings.accounts
            ForEach(accounts) { a in
                DotMatrix(account: a)
                DotMatrix(account: a, bloom: 0.7, ghost: accounts.first { $0.id != a.id })
            }
        }.padding(12).background(Palette.standard.ground))
        hint.scale = 4
        save(hint.nsImage, "\(prefix)-hint.png")
        if !fontsRegistered { print("Geist is not registered; run the app from its bundle") }
    }

    private static func save(_ image: NSImage?, _ path: String) {
        guard let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
    }
}

extension EnvironmentValues {
    /// True while rendering a snapshot: drag and context menus are platform views the renderer can't draw.
    @Entry var isSnapshot = false
}
