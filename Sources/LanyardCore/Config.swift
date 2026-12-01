import Foundation
import Combine

/// Everything Lanyard can be told, read from and written to git config, so the app, the commit guard
/// and `scripts/setup.sh` always agree.
///
/// | Setting | Where |
/// |---|---|
/// | personal owner, folders, work remote style | `lanyard.*` in the global config |
/// | personal name and email | `~/.gitconfig-personal` |
/// | work name and email | global `user.*` |
/// | identity rule | global `includeIf.hasconfig:…` |
/// | commit guard | global `hook.account-guard.*` |
@MainActor public final class Config: ObservableObject {
    public static let defaultRoots = ["~/Developer", "~/Documents/github"]
    static let includeKey = "includeIf.hasconfig:remote.*.url:git@github-personal:*/**.path"

    @Published public private(set) var personalOwner: String?
    @Published public private(set) var personalName = ""
    @Published public private(set) var personalEmail = ""
    @Published public private(set) var workName = ""
    @Published public private(set) var workEmail = ""
    /// The folders as written, e.g. `~/Developer`. Empty means the defaults.
    @Published public private(set) var roots: [String] = []
    @Published public private(set) var workOverSSH = false
    @Published public private(set) var guardScript: String?
    @Published public private(set) var includeRuleInstalled = false

    public let global: GitConfig
    public let personal: GitConfig

    public init(global: GitConfig = .global, personal: GitConfig = .personal) {
        self.global = global
        self.personal = personal
        load()
    }

    public func load() {
        personalOwner = global.get("lanyard.personalOwner")
        personalName = personal.get("user.name") ?? ""
        personalEmail = personal.get("user.email") ?? ""
        workName = global.get("user.name") ?? ""
        workEmail = global.get("user.email") ?? ""
        roots = global.getAll("lanyard.root")
        workOverSSH = global.get("lanyard.workRemote") == "ssh"
        guardScript = global.get("hook.account-guard.command")
        includeRuleInstalled = global.get(Self.includeKey) == personal.file
    }

    // MARK: Derived

    public var guardEnabled: Bool { guardScript != nil }

    public func email(for account: Account) -> String {
        let email = account == .personal ? personalEmail : workEmail
        return email.isEmpty ? "not set" : email
    }

    public var effectiveRoots: [String] { roots.isEmpty ? Self.defaultRoots : roots }

    public var rootURLs: [URL] {
        effectiveRoots.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
    }

    public var rootsDescription: String { effectiveRoots.joined(separator: " or ") }

    // MARK: Writing

    public func setPersonalOwner(_ owner: String) {
        let value = owner.trimmingCharacters(in: .whitespaces)
        value.isEmpty ? global.unset("lanyard.personalOwner") : global.set("lanyard.personalOwner", value)
        load()
    }

    /// Writes the personal name and email, and installs the rule that applies them to personal remotes.
    public func setPersonalIdentity(name: String, email: String) {
        personal.set("user.name", name.trimmingCharacters(in: .whitespaces))
        personal.set("user.email", email.trimmingCharacters(in: .whitespaces))
        installIncludeRule()
    }

    public func setWorkIdentity(name: String, email: String) {
        global.set("user.name", name.trimmingCharacters(in: .whitespaces))
        global.set("user.email", email.trimmingCharacters(in: .whitespaces))
        load()
    }

    public func installIncludeRule() {
        if let file = personal.file { global.set(Self.includeKey, file) }
        load()
    }

    public func setWorkOverSSH(_ on: Bool) {
        global.set("lanyard.workRemote", on ? "ssh" : "https")
        load()
    }

    /// Adds a folder, stored with `~` for the home folder. Ignores duplicates.
    public func addRoot(_ url: URL) {
        let path = url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~", options: .anchored)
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

    // MARK: Checks

    /// What's wrong with an identity before it is saved, or nil.
    public static func problem(name: String, email: String, otherEmail: String) -> String? {
        let email = email.trimmingCharacters(in: .whitespaces)
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Add a name." }
        if !email.contains("@") || email.hasPrefix("@") || email.hasSuffix("@") { return "That email doesn't look right." }
        if email.caseInsensitiveCompare(otherEmail) == .orderedSame {
            return "Use a different email from the other account, or the commit guard can't tell them apart."
        }
        return nil
    }
}

/// Checks that the personal SSH key gets through to GitHub.
public enum SSHCheck {
    public enum Result: Equatable, Sendable {
        case authenticated(as: String)
        case failed(String)
    }

    /// Runs `ssh -T git@github-personal`. GitHub answers "Hi <user>!" and exits 1 on success.
    public static func run() async -> Result {
        await Task.detached {
            let r = LanyardCore.run("/usr/bin/ssh", [
                "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "git@github-personal",
            ])
            return parse(r.err + "\n" + r.out)
        }.value
    }

    static func parse(_ output: String) -> Result {
        if let hi = output.range(of: "Hi "), let bang = output[hi.upperBound...].firstIndex(of: "!") {
            return .authenticated(as: String(output[hi.upperBound..<bang]))
        }
        if output.contains("Permission denied") { return .failed("GitHub refused the key. Add it to your personal account.") }
        if output.contains("Could not resolve hostname github-personal") { return .failed("No github-personal alias in ~/.ssh/config. Run scripts/setup.sh.") }
        let firstLine = output.split(separator: "\n").first.map(String.init) ?? "No answer from GitHub."
        return .failed(firstLine)
    }
}
