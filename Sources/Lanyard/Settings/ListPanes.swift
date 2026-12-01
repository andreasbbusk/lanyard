import SwiftUI
import ServiceManagement
import LanyardCore

struct FoldersPane: View {
    @EnvironmentObject var config: Config
    @Environment(\.ink) private var ink

    var body: some View {
        Page(title: "Folders", subtitle: "Where Lanyard looks for repos: each folder's direct subfolders.") {
            RowGroup(label: config.roots.isEmpty ? "Folders · defaults" : "Folders") {
                ForEach(Array(config.effectiveRoots.enumerated()), id: \.element) { index, path in
                    if index > 0 { RowRule() }
                    let missing = !FileManager.default.fileExists(atPath: (path as NSString).expandingTildeInPath)
                    SettingRow(title: path, detail: missing ? "This folder doesn't exist" : nil) {
                        let last = config.effectiveRoots.count == 1
                        Button {
                            config.removeRoot(path)
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.system(size: 14)).foregroundStyle(ink.muted)
                        }
                        .buttonStyle(.plain)
                        .disabled(last)
                        .opacity(last ? 0.3 : 1)
                        .help(last ? "Lanyard needs at least one folder" : "Stop scanning \(path)")
                        .accessibilityLabel("Remove \(path)")
                    }
                }
            }
            HStack {
                Spacer()
                Button("Add Folder…", action: chooseFolder)
            }
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Choose folders that hold your repos."
        if panel.runModal() == .OK { panel.urls.forEach(config.addRoot) }
    }
}

struct ReposPane: View {
    @EnvironmentObject var store: RepoStore
    @Environment(\.ink) private var ink
    @State private var confirmReset = false

    var body: some View {
        Page(title: "Repos", subtitle: "Hidden repos and the order of the list.") {
            RowGroup(label: "Hidden · \(store.hiddenRepos.count)",
                     note: store.hiddenRepos.isEmpty ? "Hover a row in the panel and click the eye to hide it." : nil) {
                if store.hiddenRepos.isEmpty {
                    SettingRow(title: "No hidden repos")
                }
                ForEach(Array(store.hiddenRepos.enumerated()), id: \.element.id) { index, repo in
                    if index > 0 { RowRule() }
                    HStack(spacing: 12) {
                        if let account = store.account(for: repo) { DotMatrix(account: account, pitch: 2.4) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(repo.name).font(.geist(13)).foregroundStyle(ink.text)
                            Text(repo.remote.owner).font(.mono(10.5)).foregroundStyle(ink.muted)
                        }
                        Spacer()
                        Button("Show") { withAnimation { store.setHidden(repo, false) } }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                }
            }

            RowGroup(label: "List", note: "New repos appear at the top of their section until you move them.") {
                SettingRow(title: "Custom order", detail: store.order.isEmpty ? "Alphabetical" : "Arranged by you") {
                    Button("Reset…") { confirmReset = true }.disabled(store.order.isEmpty)
                }
                RowRule()
                SettingRow(title: "Repos found", detail: "\(store.repos.count) across your folders") {
                    Button("Rescan") { store.refresh() }
                }
            }
        }
        .confirmationDialog("Reset the order of every repo?", isPresented: $confirmReset) {
            Button("Reset to Alphabetical", role: .destructive) { withAnimation { store.resetOrder() } }
        } message: {
            Text("Hidden repos stay hidden.")
        }
    }
}

struct GeneralPane: View {
    @State private var shortcut = Shortcut.saved
    @State private var shortcutTaken = false
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        Page(title: "General", subtitle: "Startup and about.") {
            RowGroup(label: "Shortcut", note: shortcutTaken
                     ? "Another app already uses \(shortcut.label). Pick another."
                     : "In the panel: ⌘N clones, ⌘R rescans, ⌘, opens settings, ⌘Q quits.") {
                SettingRow(title: "Open the panel", detail: "From any app") {
                    Picker("Open the panel", selection: $shortcut) {
                        ForEach(Shortcut.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    .onChange(of: shortcut) { _, new in shortcutTaken = !HotKey.shared.apply(new) }
                }
            }
            RowGroup(note: loginError) {
                SettingRow(title: "Open at login", detail: "Lanyard waits in the menu bar") {
                    Toggle("Open at login", isOn: $openAtLogin).toggleStyle(.switch).labelsHidden()
                        .onChange(of: openAtLogin) { _, on in
                            do {
                                try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                                loginError = nil
                            } catch {
                                loginError = error.localizedDescription
                                openAtLogin = !on
                            }
                        }
                }
            }
            RowGroup(label: "About") {
                SettingRow(title: "Version") { Text(version).font(.mono(12)).foregroundStyle(.secondary) }
                RowRule()
                SettingRow(title: "Source") {
                    Link("github.com/andreasbbusk/lanyard", destination: URL(string: "https://github.com/andreasbbusk/lanyard")!)
                        .font(.geist(12.5))
                }
            }
        }
    }
}
