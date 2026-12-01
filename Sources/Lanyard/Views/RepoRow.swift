import SwiftUI
import LanyardCore

/// Row geometry that headers align to: names start at `textInset`, letters end at `trailingInset`.
enum Row {
    static let leading: CGFloat = 4, gripWidth: CGFloat = 10, spacing: CGFloat = 8
    static let textInset = leading + gripWidth + spacing
    static let trailingInset: CGFloat = 15
}

struct RepoRow: View {
    @Environment(\.ink) private var ink
    @EnvironmentObject var store: RepoStore
    @EnvironmentObject var drag: DragState
    @EnvironmentObject var flash: FlashState
    let repo: Repo
    var isHidden = false
    @State private var hovering = false
    @State private var badgeHover = false
    @EnvironmentObject var appearance: Appearance
    @Environment(\.density) private var density
    @Environment(\.isSnapshot) private var isSnapshot

    private var other: Account { repo.remote.account.other }
    private var isDragged: Bool { drag.id == repo.id }
    private var showsTools: Bool { hovering && drag.id == nil }
    private var justFlipped: Bool { flash.id == repo.id }

    private func flip() {
        badgeHover = false
        NSCursor.arrow.set()
        withAnimation(.snappy(duration: 0.32)) { store.flip(repo) }
        if store.error == nil { flash.flash(repo.id) }
    }
    private func hide(_ on: Bool) { withAnimation(.snappy(duration: 0.32)) { store.setHidden(repo, on) } }
    private func move(_ by: Int) { withAnimation(.snappy(duration: 0.28)) { store.move(repo, by: by) } }

    var body: some View {
        HStack(spacing: Row.spacing) {
            Grip().opacity(showsTools && !isHidden ? 1 : 0)
            VStack(alignment: .leading, spacing: 3) {
                Text(repo.name).font(.geist(13, medium: true)).foregroundStyle(ink.text)
                    .lineLimit(1).truncationMode(.middle)
                caption.font(.mono(10.5)).lineLimit(1).truncationMode(.tail)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.15), value: badgeHover)
            }
            Spacer(minLength: 8)
            Button { hide(!isHidden) } label: {
                Image(systemName: isHidden ? "eye" : "eye.slash").font(.system(size: 11, weight: .medium))
                    .frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(ink.muted)
            .opacity(showsTools || isHidden ? 1 : 0)  // secondary: only on hover, always on hidden rows
            .help(isHidden ? "Show" : "Hide")
            .accessibilityLabel("\(isHidden ? "Show" : "Hide") \(repo.name)")
            FlipBadge(account: repo.remote.account, hovering: $badgeHover, action: flip)
                .help("Switch to \(other.rawValue)")
                .accessibilityLabel("\(repo.name), \(repo.remote.account.rawValue). Switch to \(other.rawValue)")
        }
        .padding(.leading, Row.leading).padding(.trailing, Row.trailingInset - 5).padding(.vertical, density == .compact ? 2 : 6)
        .opacity(isDragged ? 0 : isHidden ? 0.45 : 1)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(rowFill))
        .animation(.easeOut(duration: 0.35), value: justFlipped)
        .overlay { if isDragged { Slot(color: ink.lit(repo.remote.account)) } }
        .animation(.easeOut(duration: 0.12), value: showsTools)
        .onHover { hovering = $0 }
        .modifier(Reorderable(repo: repo, enabled: !isHidden && !isSnapshot))
        .contextMenu { if !isSnapshot { menu } }
    }

    /// The second line: branch normally, the flip hint while hovering the letter, a confirmation after a flip.
    @ViewBuilder private var caption: some View {
        if justFlipped {
            Label("commits as \(store.settings.email(for: repo.remote.account))", systemImage: "checkmark")
                .labelStyle(TightLabel()).foregroundStyle(ink.lit(repo.remote.account))
        } else if badgeHover {
            Text("click to switch to \(other.rawValue.lowercased())").foregroundStyle(ink.lit(other))
        } else if store.isMismatch(repo) {
            Text("owned by \(repo.remote.owner)").foregroundStyle(ink.warn)
        } else if appearance.showBranch && !repo.branch.isEmpty {
            Text(repo.branch).foregroundStyle(ink.muted)
        }
    }

    private var rowFill: Color {
        if justFlipped { return ink.lit(repo.remote.account).opacity(0.1) }  // a brief wash in the new account's colour
        return hovering && !isDragged ? ink.raised : .clear
    }

    @ViewBuilder private var menu: some View {
        Button("Switch to \(other.rawValue)", action: flip)
        Button(isHidden ? "Show" : "Hide") { hide(!isHidden) }
        if !isHidden {
            Button("Move Up") { move(-1) }
            Button("Move Down") { move(1) }
        }
        Divider()
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([repo.path]) }
        Button("Open on GitHub") {
            if let url = URL(string: repo.remote.webURL) { NSWorkspace.shared.open(url) }
        }
        Button("Copy Remote URL") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(repo.remoteURL, forType: .string)
        }
    }
}

/// The account letter as the row's main control: click to flip. On hover the other letter shows through.
private struct FlipBadge: View {
    @Environment(\.ink) private var ink
    @Environment(\.density) private var density
    let account: Account
    @Binding var hovering: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DotMatrix(account: account, pitch: density == .compact ? 3.6 : 4.4,
                      bloom: hovering ? max(ink.glow * 2, 0.3) : ink.glow, ghost: hovering ? account.other : nil)
                .padding(5)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .onHover { inside in
            hovering = inside
            (inside ? NSCursor.pointingHand : NSCursor.arrow).set()  // set, not push/pop: a flipped row moves away mid-hover
        }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.icon.font(.system(size: 9, weight: .bold)); configuration.title }
    }
}

/// Instant, subtle press feedback.
private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A 2×3 dot grip: the row can be dragged.
private struct Grip: View {
    @Environment(\.ink) private var ink
    var body: some View {
        Canvas { ctx, _ in
            for r in 0..<3 {
                for c in 0..<2 {
                    ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(c) * 4, y: CGFloat(r) * 4, width: 2, height: 2)),
                             with: .color(ink.muted))
                }
            }
        }
        .frame(width: 6, height: 10)
        .padding(.leading, 4)
        .accessibilityHidden(true)
    }
}

/// Where the dragged row will land: a dotted outline in its account's colour.
private struct Slot: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .strokeBorder(color.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 5]))
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color.opacity(0.05)))
    }
}
