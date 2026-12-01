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
    @State private var fixing = false
    @State private var showWhy = false
    @EnvironmentObject var appearance: Appearance
    @Environment(\.density) private var density
    @Environment(\.isSnapshot) private var isSnapshot

    private var account: Account { store.account(for: repo)! }  // the store only lists repos on a known account
    private var others: [Account] { store.settings.accounts.filter { $0.id != account.id } }
    /// With two accounts a click flips straight to the other one; with more, it asks which.
    private var directTarget: Account? { others.count == 1 ? others[0] : nil }
    private var isDragged: Bool { drag.id == repo.id }
    private var showsTools: Bool { hovering && drag.id == nil }
    private var justFlipped: Bool { flash.id == repo.id }

    private func move(to target: Account) {
        badgeHover = false
        NSCursor.arrow.set()
        withAnimation(.snappy(duration: 0.32)) { store.move(repo, to: target) }
        if store.error == nil { flash.flash(repo.id) }
    }
    private func fixAuthors() {
        fixing = true
        Task {
            await store.fixAuthors(repo)
            fixing = false
            if store.error == nil { flash.flash(repo.id) }
        }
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
            FlipBadge(account: account, target: directTarget, choices: others, hovering: $badgeHover, choose: move(to:))
                .help(directTarget.map { "Switch to \($0.name)" } ?? "Switch account")
                .accessibilityLabel("\(repo.name), \(account.name). " + (directTarget.map { "Switch to \($0.name)" } ?? "Switch account"))
        }
        .padding(.leading, Row.leading).padding(.trailing, Row.trailingInset - 5).padding(.vertical, density == .compact ? 2 : 6)
        .opacity(isDragged ? 0 : isHidden ? 0.45 : 1)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(rowFill))
        .animation(.easeOut(duration: 0.35), value: justFlipped)
        .overlay { if isDragged { Slot(color: ink.lit(account)) } }
        .animation(.easeOut(duration: 0.12), value: showsTools)
        .onHover { hovering = $0 }
        .modifier(Reorderable(repo: repo, enabled: !isHidden && !isSnapshot))
        .contextMenu { if !isSnapshot { menu } }
        .popover(isPresented: $showWhy, arrowEdge: .leading) { WhyThisAccount(repo: repo) }
    }

    /// The second line: branch normally, the flip hint while hovering the letter, a confirmation after a flip.
    @ViewBuilder private var caption: some View {
        if justFlipped {
            Label("commits as \(store.settings.email(for: account))", systemImage: "checkmark")
                .labelStyle(TightLabel()).foregroundStyle(ink.lit(account))
        } else if badgeHover {
            if let target = directTarget {
                Text("click to switch to \(target.name)").foregroundStyle(ink.lit(target))
            } else {
                Text("click to choose an account").foregroundStyle(ink.text)
            }
        } else if let wrong = store.wrongAuthors[repo.id], let first = wrong.first {
            HStack(spacing: 6) {
                Text("\(wrong.count) commit\(wrong.count == 1 ? "" : "s") as \(first.email)").foregroundStyle(ink.warn)
                    .lineLimit(1).truncationMode(.middle)
                Button(fixing ? "Fixing…" : "Fix") { fixAuthors() }
                    .buttonStyle(.plain).font(.mono(10.5, medium: true)).foregroundStyle(ink.text)
                    .underline()
                    .disabled(fixing)
                    .help("Rewrite these unpushed commits to \(store.settings.email(for: account))")
            }
        } else if let claimant = store.claimant(for: repo) {
            Text("\(repo.remote.owner) belongs on \(claimant.name)").foregroundStyle(ink.warn)
        } else if appearance.showBranch && !repo.branch.isEmpty {
            Text(repo.branch).foregroundStyle(ink.muted)
        }
    }

    private var rowFill: Color {
        if justFlipped { return ink.lit(account).opacity(0.1) }  // a brief wash in the new account's colour
        return hovering && !isDragged ? ink.raised : .clear
    }

    @ViewBuilder private var menu: some View {
        Menu("Switch To") {
            ForEach(others) { target in Button(target.name) { move(to: target) } }
        }
        if let wrong = store.wrongAuthors[repo.id] {
            Button("Fix Author of \(wrong.count) Commit\(wrong.count == 1 ? "" : "s")") { fixAuthors() }
        }
        Button(isHidden ? "Show" : "Hide") { hide(!isHidden) }
        if !isHidden {
            Button("Move Up") { move(-1) }
            Button("Move Down") { move(1) }
        }
        Button("Why This Account?") { showWhy = true }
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
    /// Where a click goes when there's only one other account. nil shows a menu of `choices`.
    let target: Account?
    let choices: [Account]
    @Binding var hovering: Bool
    let choose: (Account) -> Void

    private var letter: some View {
        DotMatrix(account: account, pitch: density == .compact ? 3.6 : 4.4,
                  bloom: hovering ? max(ink.glow * 2, 0.3) : ink.glow, ghost: hovering ? target : nil)
            .padding(5)
            .contentShape(Rectangle())
    }

    var body: some View {
        Group {
            if let target {
                Button { choose(target) } label: { letter }
                    .buttonStyle(PressScale())
            } else {
                // A native pop-up at the pointer keeps the letter free of menu-button chrome.
                Button { popUpMenu(choices.map { choice in ("Switch to \(choice.name)", { choose(choice) }) }) } label: { letter }
                    .buttonStyle(PressScale())
            }
        }
        .onHover { inside in
            hovering = inside
            (inside ? NSCursor.pointingHand : NSCursor.arrow).set()  // set, not push/pop: a moved row leaves mid-hover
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

/// Shows a native menu at the pointer and runs the chosen item.
@MainActor func popUpMenu(_ items: [(String, () -> Void)]) {
    let menu = NSMenu()
    let actions = items.map { MenuAction($0.1) }
    for (item, action) in zip(items, actions) {
        let entry = NSMenuItem(title: item.0, action: #selector(MenuAction.fire), keyEquivalent: "")
        entry.target = action
        menu.addItem(entry)
    }
    menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)  // returns once the menu closes
    withExtendedLifetime(actions) {}
}

private final class MenuAction: NSObject {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func fire() { run() }
}

/// Where a repo's remote, key and commit identity come from, read the way git and ssh read them.
private struct WhyThisAccount: View {
    @Environment(\.ink) private var ink
    @EnvironmentObject var store: RepoStore
    let repo: Repo
    @State private var lines: [Diagnosis.Line] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(repo.name).font(.geist(14, medium: true)).foregroundStyle(ink.text)
            if lines.isEmpty {
                ProgressView().controlSize(.small)
            }
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(line.label.uppercased()).font(.mono(9.5, medium: true)).tracking(0.6).foregroundStyle(ink.muted)
                        if let ok = line.ok {
                            Circle().fill(ok ? Color.green : ink.warn).frame(width: 6, height: 6)
                                .accessibilityLabel(ok ? "as expected" : "not as expected")
                        }
                    }
                    Text(line.value).font(.mono(11.5)).foregroundStyle(line.ok == false ? ink.warn : ink.text)
                        .textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                    Text(line.source).font(.geist(11)).foregroundStyle(ink.muted).lineLimit(1).truncationMode(.middle)
                }
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background(ink.ground)
        .task { lines = await store.explain(repo) }
    }
}
