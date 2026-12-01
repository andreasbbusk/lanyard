import SwiftUI
import LanyardCore

/// Accounts: a list, one page per account, and the Add Account flow.
struct AccountsPane: View {
    enum Screen: Equatable { case list, account(String), adding }
    @State private var screen: Screen = .list

    var body: some View {
        switch screen {
        case .list: AccountList(screen: $screen)
        case .account(let id): AccountDetail(id: id, screen: $screen)
        case .adding: AddAccount(screen: $screen)
        }
    }
}

// MARK: - List

private struct AccountList: View {
    @EnvironmentObject var config: Config
    @Environment(\.ink) private var ink
    @Binding var screen: AccountsPane.Screen

    var body: some View {
        Page(title: "Accounts", subtitle: "Each account pushes with its own SSH key and commits with its own name and email.") {
            RowGroup(note: "The panel shows a section per account, in this order. Right-click to reorder.") {
                ForEach(Array(config.accounts.enumerated()), id: \.element.id) { index, account in
                    if index > 0 { RowRule() }
                    Button { screen = .account(account.id) } label: {
                        HStack(spacing: 12) {
                            DotMatrix(account: account, pitch: 2.8)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(account.name).font(.geist(13, medium: true)).foregroundStyle(ink.text)
                                    if account.isDefault {
                                        Text("DEFAULT").font(.mono(9, medium: true)).tracking(0.6).foregroundStyle(ink.muted)
                                    }
                                }
                                Text(config.email(for: account)).font(.mono(11)).foregroundStyle(ink.muted).lineLimit(1)
                            }
                            Spacer()
                            Text(account.host).font(.mono(11)).foregroundStyle(ink.muted)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.muted)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Move Up") { config.move(account, by: -1) }.disabled(index == 0)
                        Button("Move Down") { config.move(account, by: 1) }.disabled(index == config.accounts.count - 1)
                    }
                    .accessibilityLabel("\(account.name), \(config.email(for: account))")
                }
            }
            HStack {
                Spacer()
                Button("Add Account…") { screen = .adding }
            }
            GuardGroup()
        }
    }
}

// MARK: - One account

private struct AccountDetail: View {
    @EnvironmentObject var config: Config
    @Environment(\.ink) private var ink
    let id: String
    @Binding var screen: AccountsPane.Screen
    @State private var confirmRemove = false

    var body: some View {
        if let account = config.account(id: id) {
            Page(title: account.name, subtitle: account.isDefault
                 ? "The default account: plain github.com remotes and your global git identity."
                 : "Repos with a git@\(account.host): remote.", back: ("Accounts", { screen = .list })) {

                RowGroup(label: "Badge") {
                    TextRow(title: "Name", value: account.name) { var a = account; a.name = $0; config.save(a) }
                    RowRule()
                    TextRow(title: "Letter", detail: "Shown in the panel", value: account.letter, width: 60, limit: 1) {
                        var a = account; a.letter = $0; config.save(a)
                    }
                    RowRule()
                    SettingRow(title: "Colour") {
                        Swatches(selection: account.color, used: Set(config.accounts.filter { $0.id != id }.map(\.color))) {
                            var a = account; a.color = $0; config.save(a)
                        }
                    }
                }

                RowGroup(label: "Commits", labelColor: ink.lit(account),
                         note: account.isDefault ? "Your global git identity." : "Saved in \(tilde(account.identityFile ?? "")).") {
                    IdentityRows(saved: (config.name(for: account), config.rawEmail(for: account)),
                                 taken: config.otherEmails(than: account)) {
                        config.setIdentity(account, name: $0, email: $1)
                    }
                    if !account.isDefault {
                        RowRule()
                        SettingRow(title: "Use for its repos", detail: "Commits in this account's repos use this name and email") {
                            if config.identityRuleInstalled(for: account) {
                                Status(ok: true, text: "On")
                            } else {
                                Button("Turn On") { config.installIdentityRule(for: account) }
                            }
                        }
                    }
                }

                RowGroup(label: "GitHub", note: "Owners are the GitHub users and organisations whose repos belong on this account. A repo by one of them on another account gets a warning.") {
                    TextRow(title: "Owners", detail: "Separate with commas", value: account.owners.joined(separator: ", "), mono: true) {
                        var a = account
                        a.owners = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        config.save(a)
                    }
                    RowRule()
                    SSHRow(host: account.host)
                    if account.isDefault {
                        RowRule()
                        SettingRow(title: "Remote style", detail: "How github.com remotes are written when a repo moves here") {
                            Picker("Remote style", selection: Binding(get: { config.defaultOverSSH }, set: { config.setDefaultOverSSH($0) })) {
                                Text("HTTPS").tag(false)
                                Text("SSH").tag(true)
                            }
                            .pickerStyle(.segmented).labelsHidden().fixedSize()
                        }
                    }
                }

                if !account.isDefault {
                    HStack {
                        Spacer()
                        Button("Remove Account…", role: .destructive) { confirmRemove = true }
                    }
                    .confirmationDialog("Remove \(account.name)?", isPresented: $confirmRemove) {
                        Button("Remove \(account.name)", role: .destructive) {
                            config.remove(account)
                            screen = .list
                        }
                    } message: {
                        Text("Lanyard forgets the account and stops applying its identity. Its SSH key, the \(account.host) alias and its repos stay as they are.")
                    }
                }
            }
        } else {
            Page(title: "Account removed", subtitle: "", back: ("Accounts", { screen = .list })) {}
        }
    }

    private func tilde(_ path: String) -> String { path.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
}

// MARK: - Add Account

private struct AddAccount: View {
    @EnvironmentObject var config: Config
    @Environment(\.ink) private var ink
    @Binding var screen: AccountsPane.Screen
    @State private var name = ""
    @State private var owner = ""
    @State private var commitName = ""
    @State private var email = ""
    @State private var color = ""
    @State private var created: AccountSetup.Created?
    @State private var error: String?
    @State private var working = false

    private var freeColor: String {
        let used = Set(config.accounts.map(\.color))
        return LEDColor.allCases.map(\.rawValue).first { !used.contains($0) } ?? "cyan"
    }

    private var problem: String? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Name the account, for example Acme or Freelance." }
        return Config.problem(name: commitName, email: email, takenEmails: Set(config.accounts.map { config.rawEmail(for: $0).lowercased() }))
    }

    var body: some View {
        if let created {
            Connect(created: created) { screen = .account(created.account.id) }
        } else {
            Page(title: "Add Account", subtitle: "Lanyard creates an SSH key and a host alias for the account, and saves who commits in its repos.",
                 back: ("Accounts", { screen = .list })) {
                RowGroup(label: "Account") {
                    SettingRow(title: "Name", detail: "Shown in the panel, e.g. Acme or Freelance") {
                        Field(placeholder: "Acme", text: $name)
                    }
                    RowRule()
                    SettingRow(title: "GitHub username", detail: "Or the organisation whose repos belong here") {
                        Field(placeholder: "username", text: $owner, mono: true)
                    }
                    RowRule()
                    SettingRow(title: "Colour") {
                        Swatches(selection: color.isEmpty ? freeColor : color, used: Set(config.accounts.map(\.color))) { color = $0 }
                    }
                }
                RowGroup(label: "Commits") {
                    SettingRow(title: "Name") { Field(placeholder: "Your Name", text: $commitName) }
                    RowRule()
                    SettingRow(title: "Email", detail: "A GitHub noreply address keeps yours private") {
                        Field(placeholder: "you@example.com", text: $email, mono: true)
                    }
                }
                HStack(spacing: 10) {
                    if let message = error ?? (name.isEmpty && email.isEmpty ? nil : problem) {
                        Text(message).font(.geist(11.5)).foregroundStyle(error != nil ? ink.warn : ink.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    if working { ProgressView().controlSize(.small) }
                    Button("Create Account") { create() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(problem != nil || working)
                }
            }
        }
    }

    private func create() {
        working = true
        defer { working = false }
        do {
            created = try AccountSetup.create(name: name, owner: owner, commitName: commitName, email: email,
                                              color: color.isEmpty ? freeColor : color, in: config)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Step two: put the public key on GitHub, then check it works.
private struct Connect: View {
    @Environment(\.ink) private var ink
    let created: AccountSetup.Created
    let done: () -> Void
    @State private var copied = false

    var body: some View {
        Page(title: "Connect \(created.account.name) to GitHub",
             subtitle: "Add this key to the GitHub account, signed in as \(created.account.owners.first ?? "that account").") {
            RowGroup(label: "1 · Copy the public key") {
                VStack(alignment: .leading, spacing: 10) {
                    Text(created.publicKey).font(.mono(11)).foregroundStyle(ink.text)
                        .textSelection(.enabled).lineLimit(3)
                    HStack {
                        Spacer()
                        Button(copied ? "Copied" : "Copy Key") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(created.publicKey, forType: .string)
                            copied = true
                        }
                    }
                }
                .padding(14)
            }
            RowGroup(label: "2 · Add it on GitHub", note: "Choose Authentication Key as the key type.") {
                SettingRow(title: "GitHub › Settings › SSH keys") {
                    Link("Open GitHub", destination: URL(string: "https://github.com/settings/ssh/new")!)
                }
            }
            RowGroup(label: "3 · Check it") {
                SSHRow(host: created.account.host)
            }
            HStack {
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
            RowGroup(note: "Clone with git@\(created.account.host):owner/repo.git, or switch an existing repo to \(created.account.name) in the panel.") {
                EmptyView()
            }
        }
    }
}

// MARK: - Shared pieces

/// A text setting that saves on Enter or Save.
private struct TextRow: View {
    let title: String
    var detail: String?
    let value: String
    var width: CGFloat = 230
    var limit: Int?
    var mono = false
    let save: (String) -> Void
    @State private var text = ""

    var body: some View {
        SettingRow(title: title, detail: detail) {
            HStack(spacing: 8) {
                if text != value && !text.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button("Save") { save(text) }
                }
                Field(placeholder: title, text: $text, mono: mono, width: width) { if !text.isEmpty { save(text) } }
                    .onChange(of: text) { _, v in if let limit, v.count > limit { text = String(v.prefix(limit)) } }
            }
        }
        .onAppear { text = value }
        .onChange(of: value) { _, v in text = v }
    }
}

/// Name and email rows that save together, after a check.
private struct IdentityRows: View {
    @Environment(\.ink) private var ink
    let saved: (name: String, email: String)
    let taken: Set<String>
    let save: (String, String) -> Void
    @State private var name = ""
    @State private var email = ""

    private var dirty: Bool { name != saved.name || email != saved.email }
    private var problem: String? { Config.problem(name: name, email: email, takenEmails: taken) }

    var body: some View {
        SettingRow(title: "Name") {
            Field(placeholder: "Your Name", text: $name) { if dirty && problem == nil { save(name, email) } }
        }
        .onAppear { name = saved.name; email = saved.email }
        .onChange(of: saved.name) { _, v in name = v }
        .onChange(of: saved.email) { _, v in email = v }
        RowRule()
        SettingRow(title: "Email") {
            Field(placeholder: "you@example.com", text: $email, mono: true) {
                if dirty && problem == nil { save(name, email) }
            }
        }
        if dirty {
            RowRule()
            HStack(spacing: 10) {
                if let problem {
                    Text(problem).font(.geist(11.5)).foregroundStyle(ink.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Revert") { name = saved.name; email = saved.email }
                Button("Save") { save(name, email) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem != nil)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        }
    }
}

private struct SSHRow: View {
    let host: String
    @State private var result: SSHCheck.Result?
    @State private var checking = false

    var body: some View {
        SettingRow(title: "SSH key", detail: "Asks GitHub who git@\(host) signs in as") {
            HStack(spacing: 10) {
                switch result {
                case .authenticated(let user)?: Status(ok: true, text: "Works as \(user)")
                case .failed(let why)?: Status(ok: false, text: why).frame(maxWidth: 200, alignment: .trailing)
                case nil: EmptyView()
                }
                if checking { ProgressView().controlSize(.small) }
                Button("Test") {
                    checking = true
                    Task { result = await SSHCheck.run(host: host); checking = false }
                }
                .disabled(checking)
            }
        }
    }
}

private struct GuardGroup: View {
    @EnvironmentObject var config: Config

    /// The guard shipped inside the app, used when none is configured.
    private var bundledGuard: String? { Bundle.main.path(forResource: "commit-guard", ofType: "sh") }

    var body: some View {
        RowGroup(label: "Commit guard",
                 note: "A global pre-commit hook. It runs next to each repo's own hooks, such as Husky.") {
            SettingRow(title: "Block the wrong email", detail: "Stops a commit whose email belongs to another account") {
                Toggle("Block the wrong email", isOn: Binding(
                    get: { config.guardEnabled },
                    set: { config.setGuard(script: $0 ? (config.guardScript ?? bundledGuard) : nil) }
                ))
                .toggleStyle(.switch).labelsHidden()
                .disabled(!config.guardEnabled && bundledGuard == nil)
            }
        }
    }
}
