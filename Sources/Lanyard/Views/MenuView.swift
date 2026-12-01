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
    @State private var cloning = false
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
            if cloning {
                CloneBar(open: $cloning)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                Rectangle().fill(ink.rule).frame(height: 1)
            }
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
            Footer(cloning: $cloning)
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
    @Binding var cloning: Bool

    var body: some View {
        HStack(spacing: 14) {
            OpenSettingsButton()
            Spacer()
            Button("Clone…") { withAnimation(.snappy(duration: 0.22)) { cloning.toggle() } }.keyboardShortcut("n")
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

/// Paste a repo, pick the account, clone. The remote is right before the first commit.
private struct CloneBar: View {
    @Environment(\.ink) private var ink
    @EnvironmentObject var store: RepoStore
    @EnvironmentObject var flash: FlashState
    @Binding var open: Bool
    @State private var input = ""
    @State private var picked: String?
    @State private var folderIndex = 0
    @State private var working = false
    @FocusState private var focused: Bool

    private var target: Cloner.Target? { Cloner.parse(input) }
    private var accounts: [Account] { store.settings.accounts }
    /// The account you picked, else the one that claims the repo's owner, else the default.
    private var account: Account? {
        if let picked, let a = store.settings.account(id: picked) { return a }
        if let owner = target?.owner, let a = accounts.first(where: { $0.owns(owner) }) { return a }
        return store.settings.defaultAccount ?? accounts.first
    }
    private var folders: [String] { store.settings.effectiveRoots }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle").foregroundStyle(ink.muted)
                TextField("owner/repo or a GitHub URL", text: $input)
                    .textFieldStyle(.plain).font(.mono(12)).foregroundStyle(ink.text)
                    .focused($focused)
                    .onSubmit(clone)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(ink.raised))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(ink.rule))

            HStack(spacing: 6) {
                Text("AS").font(.mono(10, medium: true)).tracking(0.6).foregroundStyle(ink.muted)
                ForEach(accounts) { a in
                    let chosen = a.id == account?.id
                    Button { picked = a.id } label: {
                        HStack(spacing: 5) {
                            DotMatrix(account: a, pitch: 1.9, bloom: chosen ? nil : 0)
                            Text(a.name).font(.geist(11.5, medium: chosen))
                        }
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .foregroundStyle(chosen ? ink.text : ink.muted)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(chosen ? ink.raised.opacity(2.2) : .clear))
                        .opacity(chosen ? 1 : 0.7)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                Button {
                    popUpMenu(folders.enumerated().map { i, f in (f, { folderIndex = i }) })
                } label: {
                    Text("into \(folders[min(folderIndex, folders.count - 1)])").font(.mono(10.5)).foregroundStyle(ink.muted)
                }
                .buttonStyle(.plain)
                .disabled(folders.count < 2)
                .help(folders.count < 2 ? "Add folders in Settings" : "Choose the folder")
                Spacer()
                if working { ProgressView().controlSize(.small) }
                Button("Cancel") { withAnimation(.snappy(duration: 0.22)) { open = false } }
                    .buttonStyle(.borderless).foregroundStyle(ink.muted)
                Button("Clone", action: clone)
                    .keyboardShortcut(.defaultAction)
                    .disabled(target == nil || account == nil || working)
            }
            .font(.geist(12))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .onAppear {
            focused = true
            // A copied GitHub URL is the likely thing to clone.
            if let pasted = NSPasteboard.general.string(forType: .string), Cloner.parse(pasted) != nil, pasted.contains("github") {
                input = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    private func clone() {
        guard let target, let account, !working else { return }
        let folder = store.settings.rootURLs[min(folderIndex, folders.count - 1)]
        working = true
        Task {
            let id = await store.clone(target, as: account, into: folder)
            working = false
            if let id {
                withAnimation(.snappy(duration: 0.22)) { open = false }
                flash.flash(id)
            }
        }
    }
}
