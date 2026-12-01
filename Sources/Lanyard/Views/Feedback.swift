import SwiftUI

/// The repo that was just flipped. Its row confirms the switch for a moment, then settles.
@MainActor final class FlashState: ObservableObject {
    @Published private(set) var id: String?
    private var clear: Task<Void, Never>?

    func flash(_ id: String) {
        self.id = id
        clear?.cancel()
        clear = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.35)) { self.id = nil }
        }
    }
}

/// MenuBarExtra's window keeps its first height; this resizes it to the content, keeping the top edge
/// under the menu bar. Without it, hiding rows or toggling HIDDEN leaves a blank strip or clips the list.
struct FitsWindow: ViewModifier {
    var enabled = true
    var background: Color = .black
    @StateObject private var holder = WindowHolder()

    @ViewBuilder func body(content: Content) -> some View {
        if enabled { fitted(content) } else { content }
    }

    private func fitted(_ content: Content) -> some View {
        content
            .background(GeometryReader { geo in
                Color.clear.preference(key: ContentHeight.self, value: geo.size.height)
            })
            .onPreferenceChange(ContentHeight.self) { holder.fit(height: $0) }
            .background(WindowReader { holder.attach($0, background: background) })
    }
}

@MainActor private final class WindowHolder: ObservableObject {
    weak var window: NSWindow?
    private var pending: CGFloat?

    func fit(height: CGFloat) {
        guard height > 40 else { return }  // before layout the content reports 0; never collapse the window
        guard let window else { pending = height; return }
        var frame = window.frame
        let chrome = frame.height - window.contentRect(forFrameRect: frame).height
        let target = (height + chrome).rounded()
        guard abs(target - frame.height) > 0.5 else { return }
        frame.origin.y += frame.height - target
        frame.size.height = target
        window.setFrame(frame, display: true)
    }

    func attach(_ window: NSWindow, background: Color) {
        self.window = window
        if !(window is NSPanel) { window.backgroundColor = NSColor(background) }  // the panel keeps clear corners
        if let pending { self.pending = nil; fit(height: pending) }
    }
}

private struct ContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { if let w = view.window { found(w) } }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { if let w = view.window { found(w) } }
    }
}
