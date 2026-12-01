import SwiftUI
import LanyardCore

struct AccountsPane: View {
    @EnvironmentObject var config: Config
    @Environment(\.ink) private var ink

    var body: some View {
        Page(title: "Accounts", subtitle: "Who you commit and push as. Saved in git config, shared with the commit guard.") {
            RowGroup(label: "Personal", labelColor: ink.personal,
                     note: "Repos with a git@github-personal: remote. Name and email live in ~/.gitconfig-personal.") {
                OwnerRow()
                RowRule()
                IdentityRows(saved: (config.personalName, config.personalEmail), otherEmail: config.workEmail) {
                    config.setPersonalIdentity(name: $0, email: $1)
                }
                RowRule()
                SettingRow(title: "Use for personal repos", detail: "Commits in personal repos use this name and email") {
                    if config.includeRuleInstalled {
                        Status(ok: true, text: "On")
                    } else {
                        Button("Turn On") { config.installIncludeRule() }
                    }
                }
                RowRule()
                SSHRow()
            }

            RowGroup(label: "Work", labelColor: ink.work, note: "Every other GitHub remote. This is your global git identity.") {
                IdentityRows(saved: (config.workName, config.workEmail), otherEmail: config.personalEmail) {
                    config.setWorkIdentity(name: $0, email: $1)
                }
                RowRule()
                SettingRow(title: "Remote style", detail: "How work remotes are written when you flip a repo") {
                    Picker("Remote style", selection: Binding(get: { config.workOverSSH }, set: { config.setWorkOverSSH($0) })) {
                        Text("HTTPS").tag(false)
                        Text("SSH").tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }

            GuardGroup()
        }
    }
}

private struct OwnerRow: View {
    @EnvironmentObject var config: Config
    @State private var owner = ""

    var body: some View {
        SettingRow(title: "GitHub username", detail: "Flags your own repos when they're set to work") {
            HStack(spacing: 8) {
                if owner != (config.personalOwner ?? "") {
                    Button("Save") { config.setPersonalOwner(owner) }.keyboardShortcut(.defaultAction)
                }
                Field(placeholder: "username", text: $owner, mono: true) { config.setPersonalOwner(owner) }
            }
        }
        .onAppear { owner = config.personalOwner ?? "" }
    }
}

/// Name and email rows that save together, after a check.
private struct IdentityRows: View {
    @Environment(\.ink) private var ink
    let saved: (name: String, email: String)
    let otherEmail: String
    let save: (String, String) -> Void
    @State private var name = ""
    @State private var email = ""

    private var dirty: Bool { name != saved.name || email != saved.email }
    private var problem: String? { Config.problem(name: name, email: email, otherEmail: otherEmail) }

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
            .transition(.opacity)
        }
    }
}

private struct SSHRow: View {
    @State private var result: SSHCheck.Result?
    @State private var checking = false

    var body: some View {
        SettingRow(title: "SSH key", detail: "Asks GitHub who the personal key belongs to") {
            HStack(spacing: 10) {
                switch result {
                case .authenticated(let user)?: Status(ok: true, text: "Works as \(user)")
                case .failed(let why)?: Status(ok: false, text: why).frame(maxWidth: 200, alignment: .trailing)
                case nil: EmptyView()
                }
                if checking { ProgressView().controlSize(.small) }
                Button("Test") {
                    checking = true
                    Task { result = await SSHCheck.run(); checking = false }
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
            SettingRow(title: "Block the wrong email", detail: "Stops a commit whose email belongs to the other account") {
                Toggle("Block the wrong email", isOn: Binding(
                    get: { config.guardEnabled },
                    set: { config.setGuard(script: $0 ? (config.guardScript ?? bundledGuard) : nil) }
                ))
                .toggleStyle(.switch).labelsHidden()
                .disabled(!config.guardEnabled && bundledGuard == nil)
            }
            if let script = config.guardScript {
                RowRule()
                SettingRow(title: "Script") {
                    Text(script.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                        .font(.mono(11)).foregroundStyle(.secondary).textSelection(.enabled)
                        .lineLimit(1).truncationMode(.head)
                }
            }
        }
    }
}
