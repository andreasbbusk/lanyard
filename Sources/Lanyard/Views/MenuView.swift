import SwiftUI
import LanyardCore

/// One flat list of headers and rows, so a row that changes section animates across instead of blinking.
enum ListItem: Identifiable {
    case header(Account), repo(Repo, hidden: Bool), empty(Account), hiddenHeader(Int)

    var id: String {
        switch self {
        case .header(let a): "header-\(a.id)"
        case .repo(let r, _): r.id
        case .empty(let a): "empty-\(a.id)"
        case .hiddenHeader: "hidden-header"
        }
    }

    /// One section per account, in the order set in Settings.
    @MainActor static func build(_ store: RepoStore, showHidden: Bool) -> [ListItem] {
        guard !store.repos.isEmpty else { return [] }
        let shown = store.settings.accounts.flatMap { account -> [ListItem] in
            let repos = store.visible.filter { $0.remote.host == account.host }
            return [.header(account)] + (repos.isEmpty ? [.empty(account)] : repos.map { .repo($0, hidden: false) })
        }
        let tucked = store.hiddenRepos
        guard !tucked.isEmpty else { return shown }
        return shown + [.hiddenHeader(tucked.count)] + (showHidden ? tucked.map { .repo($0, hidden: true) } : [])
    }
}

struct MenuView: View {
    @Environment(\.ink) private var ink
    @EnvironmentObject var store: RepoStore
    @AppStorage("showHidden") private var showHidden = false
    @StateObject private var drag = DragState()
    @StateObject private var flash = FlashState()
    @Environment(\.isSnapshot) private var isSnapshot
    @State private var listHeight: CGFloat = 0
    static let listInset: CGFloat = 8

    /// The list scrolls once it would push the panel past the bottom of the screen.
    private var maxListHeight: CGFloat { (NSScreen.main?.visibleFrame.height ?? 800) - 120 }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(ListItem.build(store, showHidden: showHidden)) { item in
                switch item {
                case .header(let account):
                    SectionHeader(account: account, email: store.settings.email(for: account),
                                  count: store.visible.filter { $0.remote.host == account.host }.count)
                        .padding(.top, account.id == store.settings.accounts.first?.id ? 4 : 18).padding(.bottom, 6)
                case .repo(let repo, let hidden):
                    RepoRow(repo: repo, isHidden: hidden)
                case .hiddenHeader(let count):
                    HiddenHeader(count: count, expanded: $showHidden)
                        .padding(.top, 14).padding(.bottom, 2)
                case .empty(let account):
                    Text("No repos yet. Switch one to \(account.name) to move it here.")
                        .font(.geist(11.5)).foregroundStyle(ink.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, Row.textInset).padding(.vertical, 8)
                        .transition(.opacity)
                }
            }
            if store.repos.isEmpty {
                Text(store.isScanning
                     ? "Looking for repos in \(store.settings.rootsDescription)…"
                     : "No GitHub repos in \(store.settings.rootsDescription).\nAdd your code folders in Settings (⌘,).")
                    .font(.geist(12)).foregroundStyle(ink.muted)
                    .frame(maxWidth: .infinity).padding(.vertical, 28).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, Self.listInset).padding(.top, 12).padding(.bottom, 8)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSnapshot {
                list  // the renderer can't draw a ScrollView
            } else {
                ScrollView {
                    list.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
                }
                .frame(height: min(max(listHeight, 1), maxListHeight))
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(listHeight > maxListHeight ? .automatic : .never)
            }

            if let error = store.error {
                Text(error).font(.mono(10.5)).foregroundStyle(ink.warn)
                    .padding(.leading, Self.listInset + Row.textInset).padding(.trailing, 20).padding(.bottom, 8)
            }

            Rectangle().fill(ink.rule).frame(height: 1)
            Footer()
        }
        .frame(width: 360)
        .background(ink.ground)
        .environmentObject(drag)
        .environmentObject(flash)
        .modifier(FitsWindow(enabled: !isSnapshot, background: ink.ground))
        .onAppear { store.refresh() }
    }
}

private struct Footer: View {
    @Environment(\.ink) private var ink
    @EnvironmentObject var store: RepoStore

    var body: some View {
        HStack(spacing: 14) {
            OpenSettingsButton()
            Spacer()
            Button("Rescan") { store.refresh() }.keyboardShortcut("r")
            Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
        .font(.geist(12))
        .foregroundStyle(ink.muted)
        .buttonStyle(.borderless)
        .padding(.leading, MenuView.listInset + Row.textInset).padding(.trailing, MenuView.listInset + Row.trailingInset)
        .padding(.vertical, 10)
    }
}
