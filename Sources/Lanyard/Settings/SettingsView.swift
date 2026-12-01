import SwiftUI
import LanyardCore

enum Pane: String, CaseIterable, Identifiable {
    case accounts, appearance, folders, repos, general
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .accounts: "person.2"
        case .appearance: "paintpalette"
        case .folders: "folder"
        case .repos: "list.bullet"
        case .general: "gearshape"
        }
    }
}

/// The settings window: a sidebar of panes and the chosen page, in Lanyard's own palette.
struct SettingsView: View {
    @Environment(\.ink) private var ink
    @AppStorage("settingsPane") private var pane: Pane = .accounts

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(selection: $pane)
            Rectangle().fill(ink.rule).frame(width: 1)
            Group {
                switch pane {
                case .accounts: AccountsPane()
                case .appearance: AppearancePane()
                case .folders: FoldersPane()
                case .repos: ReposPane()
                case .general: GeneralPane()
                }
            }
            .frame(width: 500)
        }
        .frame(height: 560)
        .background(ink.ground.ignoresSafeArea())  // only the background runs under the hidden title bar
    }
}

private struct Sidebar: View {
    @Environment(\.ink) private var ink
    @Binding var selection: Pane
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                AppMark()
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lanyard").font(.geist(15, medium: true)).foregroundStyle(ink.text)
                    Text("Settings").font(.mono(10.5)).foregroundStyle(ink.muted)
                }
            }
            .padding(.leading, 8).padding(.top, 14).padding(.bottom, 22)

            ForEach(Pane.allCases) { pane in
                SidebarItem(pane: pane, selected: pane == selection) { selection = pane }
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(width: 196)
        .background((ink.isDark ? Color.black.opacity(0.18) : Color.black.opacity(0.025)).ignoresSafeArea())
        // The sidebar takes focus first, so opening settings doesn't land in a text field; ↑↓ switch pages.
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .defaultFocus($focused, true)
        .onMoveCommand { direction in
            let all = Pane.allCases
            guard let i = all.firstIndex(of: selection) else { return }
            switch direction {
            case .up where i > 0: selection = all[i - 1]
            case .down where i < all.count - 1: selection = all[i + 1]
            default: break
            }
        }
    }
}

private struct SidebarItem: View {
    @Environment(\.ink) private var ink
    let pane: Pane
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: pane.icon).font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                Text(pane.title).font(.geist(13, medium: selected))
                Spacer()
                if selected {
                    Capsule().fill(ink.control).frame(width: 3, height: 14)
                }
            }
            .foregroundStyle(selected ? ink.text : ink.muted)
            .padding(.horizontal, 10).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(selected ? ink.raised.opacity(2.2) : hovering ? ink.raised : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The app's mark: the menu bar grid, lit in both account colours.
struct AppMark: View {
    @Environment(\.ink) private var ink

    var body: some View {
        Canvas { ctx, _ in
            for r in 0..<3 {
                for c in 0..<3 {
                    let lit = r == c || r + c == 2
                    let color = !lit ? ink.unlit : (r < 1 || (r == 1 && c == 1) ? ink.led(.amber) : ink.led(.white))
                    ctx.fill(Path(ellipseIn: CGRect(x: 5 + CGFloat(c) * 8, y: 5 + CGFloat(r) * 8, width: 5, height: 5)),
                             with: .color(color))
                }
            }
        }
        .frame(width: 32, height: 32)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.isDark ? Color.black.opacity(0.4) : .white))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(ink.rule))
        .shadow(color: ink.led(.amber).opacity(ink.glow * 0.6), radius: 6)
        .accessibilityHidden(true)
    }
}
