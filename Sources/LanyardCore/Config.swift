import Foundation
import Combine

/// Everything Lanyard can be told, read from and written to git config, so the app, the commit guard
/// and `scripts/setup.sh` always agree.
///
/// | Setting | Where |
/// |---|---|
/// | accounts, in order | `lanyard.account` (repeated) and `lanyard-account.<id>.*` |
/// | folders, default remote style | `lanyard.root` (repeated), `lanyard.defaultRemote` |
/// | the default account's name and email | global `user.*` |
/// | another account's name and email | its identity file, e.g. `~/.gitconfig-personal` |
/// | which repos use that identity | global `includeIf.hasconfig:remote.*.url:git@<host>:*/**.path` |
/// | commit guard | global `hook.account-guard.*` |
@MainActor public final class Config: ObservableObject {
    public static let defaultRoots = ["~/Developer", "~/Documents/github"]

    @Published public private(set) var accounts: [Account] = []
    /// The folders as written, e.g. `~/Developer`. Empty means the defaults.
    @Published public private(set) var roots: [String] = []
    /// Remotes for the default account are written `git@github.com:` instead of HTTPS.
    @Published public private(set) var defaultOverSSH = false
    @Published public private(set) var guardScript: String?
    /// `user.name` and `user.email` per account id.
    @Published public private(set) var identities: [String: (name: String, email: String)] = [:]

    public let global: GitConfig
    /// Where `~/.gitconfig-<id>` identity files go. The real home folder outside tests.
    public let home: String

    public init(global: GitConfig = .global, home: String = NSHomeDirectory()) {
        self.global = global
        self.home = home
        migrateIfNeeded()
        load()
    }

    /// Reads everything in one git call for the global file, plus one per identity file.
    public func load() {
        let g = global.snapshot()
        accounts = g.getAll("lanyard.account").compactMap { readAccount($0, from: g) }
        roots = g.getAll("lanyard.root")
        defaultOverSSH = (g.get("lanyard.defaultRemote") ?? g.get("lanyard.workRemote")) == "ssh"
        guardScript = g.get("hook.account-guard.command")
        includes = Dictionary(uniqueKeysWithValues: accounts.map { ($0.host, g.get(includeKey($0.host))) })
        var ids: [String: (String, String)] = [:]
        for account in accounts {
            let file = account.identityFile.map { GitConfig(file: $0).snapshot() } ?? g
            ids[account.id] = (file.get("user.name") ?? "", file.get("user.email") ?? "")
        }
        identities = ids
    }

    /// The include path set for each account host, from the last load.
    private var includes: [String: String?] = [:]

    private func readAccount(_ id: String, from g: GitConfig.Snapshot) -> Account? {
        let key = { (field: String) in "lanyard-account.\(id).\(field)" }
        guard let host = g.get(key("host")) else { return nil }
        return Account(
            id: id,
            name: g.get(key("name")) ?? id.capitalized,
            letter: g.get(key("letter")) ?? String(id.prefix(1)).uppercased(),
            color: g.get(key("color")) ?? "white",
            host: host,
            owners: g.getAll(key("owner")),
            identityFile: g.get(key("identity")).map(expand),
            keyFile: g.get(key("key")).map(expand)
        )
    }

    // MARK: Migration

    /// Before multiple accounts, Lanyard knew a fixed Work (global identity) and Personal
    /// (`github-personal`, `~/.gitconfig-personal`). Turns that setup, or a fresh machine, into accounts once.
    private func migrateIfNeeded() {
        guard global.getAll("lanyard.account").isEmpty else { return }
        let hadPersonal = global.get("lanyard.personalOwner") != nil
            || global.get(includeKey("github-personal")) != nil
            || FileManager.default.fileExists(atPath: home + "/.gitconfig-personal")
        if hadPersonal {
            write(Account(id: "work", name: "Work", letter: "W", color: "white", host: Account.defaultHost))
            write(Account(id: "personal", name: "Personal", letter: "P", color: "amber", host: "github-personal",
                          owners: global.get("lanyard.personalOwner").map { [$0] } ?? [],
                          identityFile: home + "/.gitconfig-personal"))
            global.unset("lanyard.personalOwner")
        } else {
            write(Account(id: "default", name: "Default", letter: "D", color: "white", host: Account.defaultHost))
        }
    }

    // MARK: Derived

    public var guardEnabled: Bool { guardScript != nil }

    public var defaultAccount: Account? { accounts.first(where: \.isDefault) }

    /// The account a remote goes through, by its host.
    public func account(for remote: Remote) -> Account? { accounts.first { $0.host == remote.host } }

    public func account(id: String) -> Account? { accounts.first { $0.id == id } }

    public func name(for account: Account) -> String { identities[account.id]?.name ?? "" }
    public func rawEmail(for account: Account) -> String { identities[account.id]?.email ?? "" }

    public func email(for account: Account) -> String {
        let email = rawEmail(for: account)
        return email.isEmpty ? "not set" : email
    }

    /// The emails of every account except `account`, for the wrong-author check.
    public func otherEmails(than account: Account) -> Set<String> {
        Set(accounts.filter { $0.id != account.id }.map { rawEmail(for: $0).lowercased() }.filter { !$0.isEmpty })
    }

    /// True when repos on this account pick up its identity file.
    public func identityRuleInstalled(for account: Account) -> Bool {
        account.isDefault || (account.identityFile != nil && (includes[account.host] ?? nil) == account.identityFile)
    }

    public var effectiveRoots: [String] { roots.isEmpty ? Self.defaultRoots : roots }

    public var rootURLs: [URL] { effectiveRoots.map { URL(fileURLWithPath: expand($0)) } }

    public var rootsDescription: String { effectiveRoots.joined(separator: " or ") }

    // MARK: Writing accounts

    /// Saves an account's fields, adding it to the list when it's new.
    public func save(_ account: Account) {
        write(account)
        load()
    }

    private func write(_ account: Account) {
        let key = { (field: String) in "lanyard-account.\(account.id).\(field)" }
        global.set(key("name"), account.name)
        global.set(key("letter"), String(account.letter.prefix(1)).uppercased())
        global.set(key("color"), account.color)
        global.set(key("host"), account.host)
        global.unset(key("owner"))
        for owner in account.owners where !owner.isEmpty { global.add(key("owner"), owner) }
        account.identityFile.map { global.set(key("identity"), tilde($0)) } ?? global.unset(key("identity"))
        account.keyFile.map { global.set(key("key"), tilde($0)) } ?? global.unset(key("key"))
        if !global.getAll("lanyard.account").contains(account.id) { global.add("lanyard.account", account.id) }
    }

    /// Forgets an account and its identity rule. Its key, SSH alias and identity file stay on disk.
    public func remove(_ account: Account) {
        guard !account.isDefault else { return }
        let rest = global.getAll("lanyard.account").filter { $0 != account.id }
        global.unset("lanyard.account")
        for id in rest { global.add("lanyard.account", id) }
        run("/usr/bin/git", ["config"] + scope + ["--remove-section", "lanyard-account.\(account.id)"])
        global.unset(includeKey(account.host))
        load()
    }

    public func move(_ account: Account, by offset: Int) {
        var ids = global.getAll("lanyard.account")
        guard let i = ids.firstIndex(of: account.id), ids.indices.contains(i + offset) else { return }
        ids.swapAt(i, i + offset)
        global.unset("lanyard.account")
        for id in ids { global.add("lanyard.account", id) }
        load()
    }

    /// Writes an account's commit name and email. For the default account that's the global identity;
    /// for others, its identity file plus the rule that applies the file to its repos.
    public func setIdentity(_ account: Account, name: String, email: String) {
        let file = account.identityFile.map { GitConfig(file: $0) } ?? global
        file.set("user.name", name.trimmingCharacters(in: .whitespaces))
        file.set("user.email", email.trimmingCharacters(in: .whitespaces))
        if !account.isDefault { installIdentityRule(for: account) } else { load() }
    }

    public func installIdentityRule(for account: Account) {
        if let file = account.identityFile { global.set(includeKey(account.host), file) }
        load()
    }

    /// A fresh identity file path for a new account.
    public func identityPath(for id: String) -> String { home + "/.gitconfig-\(id)" }

    func includeKey(_ host: String) -> String { "includeIf.hasconfig:remote.*.url:git@\(host):*/**.path" }

    private var scope: [String] { global.file.map { ["-f", $0] } ?? ["--global"] }

    // MARK: Other settings

    public func setDefaultOverSSH(_ on: Bool) {
        global.set("lanyard.defaultRemote", on ? "ssh" : "https")
        global.unset("lanyard.workRemote")
        load()
    }

    /// Adds a folder, stored with `~` for the home folder. Ignores duplicates.
    public func addRoot(_ url: URL) {
        let path = tilde(url.path)
        var next = effectiveRoots
        guard !next.contains(path) else { return }
        next.append(path)
        writeRoots(next)
    }

    /// Stops scanning a folder. The last one stays: an empty list would fall back to the defaults.
    public func removeRoot(_ path: String) {
        let next = effectiveRoots.filter { $0 != path }
        guard !next.isEmpty else { return }
        writeRoots(next)
    }

    private func writeRoots(_ paths: [String]) {
        global.unset("lanyard.root")
        for path in paths { global.add("lanyard.root", path) }
        load()
    }

    /// Turns the global pre-commit guard on with `script`, or off.
    public func setGuard(script: String?) {
        if let script {
            global.set("hook.account-guard.command", script)
            global.set("hook.account-guard.event", "pre-commit")
        } else {
            global.unset("hook.account-guard.command")
            global.unset("hook.account-guard.event")
        }
        load()
    }

    // MARK: Paths

    func expand(_ path: String) -> String {
        path.hasPrefix("~/") ? home + path.dropFirst(1) : path
    }

    func tilde(_ path: String) -> String {
        path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    // MARK: Checks

    /// What's wrong with an identity before it is saved, or nil.
    public static func problem(name: String, email: String, takenEmails: Set<String>) -> String? {
        let email = email.trimmingCharacters(in: .whitespaces)
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Add a name." }
        if !email.contains("@") || email.hasPrefix("@") || email.hasSuffix("@") { return "That email doesn't look right." }
        if takenEmails.contains(email.lowercased()) {
            return "Another account uses this email, so the commit guard couldn't tell them apart."
        }
        return nil
    }
}

/// Checks that an account's SSH key gets through to GitHub.
public enum SSHCheck {
    public enum Result: Equatable, Sendable {
        case authenticated(as: String)
        case failed(String)
    }

    /// Runs `ssh -T git@<host>`. GitHub answers "Hi <user>!" and exits 1 on success.
    public static func run(host: String) async -> Result {
        await Task.detached {
            let r = LanyardCore.run("/usr/bin/ssh", [
                "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "git@\(host)",
            ])
            return parse(r.err + "\n" + r.out, host: host)
        }.value
    }

    static func parse(_ output: String, host: String) -> Result {
        if let hi = output.range(of: "Hi "), let bang = output[hi.upperBound...].firstIndex(of: "!") {
            return .authenticated(as: String(output[hi.upperBound..<bang]))
        }
        if output.contains("Permission denied") { return .failed("GitHub refused the key. Add it to the account on GitHub.") }
        if output.contains("Could not resolve hostname \(host)") { return .failed("No \(host) alias in ~/.ssh/config.") }
        let firstLine = output.split(separator: "\n").first.map(String.init) ?? "No answer from GitHub."
        return .failed(firstLine)
    }
}
