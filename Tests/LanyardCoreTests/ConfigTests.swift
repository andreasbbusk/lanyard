import Foundation
import Testing
@testable import LanyardCore

/// A Config backed by a throwaway global file and home folder, so tests never touch the real git config.
@MainActor struct TestConfig {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-\(UUID().uuidString)")
    var global: GitConfig { GitConfig(file: dir.appendingPathComponent("global").path) }
    var settings: Config { Config(global: global, home: dir.path) }

    init(setup: (GitConfig, String) -> Void = { _, _ in }) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        setup(GitConfig(file: dir.appendingPathComponent("global").path), dir.path)
    }
}

@MainActor
struct ConfigTests {
    @Test func aFreshMachineGetsOneDefaultAccount() {
        let s = TestConfig().settings
        #expect(s.accounts.map(\.id) == ["default"])
        #expect(s.defaultAccount?.host == "github.com")
        #expect(s.effectiveRoots == Config.defaultRoots)
        #expect(!s.guardEnabled)
    }

    @Test func theOldWorkAndPersonalSetupBecomesTwoAccounts() {
        let config = TestConfig { global, home in
            global.set("lanyard.personalOwner", "jane")
            global.set("includeIf.hasconfig:remote.*.url:git@github-personal:*/**.path", home + "/.gitconfig-personal")
            GitConfig(file: home + "/.gitconfig-personal").set("user.email", "jane@example.com")
            global.set("user.email", "jane@acme.test")
        }
        let s = config.settings
        #expect(s.accounts.map(\.id) == ["work", "personal"])
        let personal = s.account(id: "personal")!
        #expect(personal.host == "github-personal")
        #expect(personal.owners == ["jane"])
        #expect(s.email(for: personal) == "jane@example.com")
        #expect(s.email(for: s.account(id: "work")!) == "jane@acme.test")
        #expect(s.identityRuleInstalled(for: personal))
        #expect(s.global.get("lanyard.personalOwner") == nil)
        // A second load doesn't migrate again.
        #expect(config.settings.accounts.count == 2)
    }

    @Test func addingAnAccountWritesItsIdentityAndRule() {
        let s = TestConfig().settings
        let acme = Account(id: "acme", name: "Acme", letter: "a", color: "green", host: "github-acme",
                           owners: ["acme-inc"], identityFile: s.identityPath(for: "acme"))
        s.save(acme)
        s.setIdentity(acme, name: " Jane ", email: "jane@acme.test")
        let saved = s.account(id: "acme")!
        #expect(saved.letter == "A")
        #expect(saved.owners == ["acme-inc"])
        #expect(s.name(for: saved) == "Jane")
        #expect(s.identityRuleInstalled(for: saved))
        #expect(s.global.get("lanyard-account.acme.identity") == "~/.gitconfig-acme")
        #expect(s.otherEmails(than: s.defaultAccount!) == ["jane@acme.test"])
    }

    @Test func removingAnAccountForgetsItAndItsRule() {
        let s = TestConfig().settings
        let acme = Account(id: "acme", name: "Acme", letter: "A", color: "green", host: "github-acme",
                           identityFile: s.identityPath(for: "acme"))
        s.save(acme)
        s.installIdentityRule(for: acme)
        s.remove(acme)
        #expect(s.accounts.map(\.id) == ["default"])
        #expect(s.global.get("lanyard-account.acme.host") == nil)
        #expect(!s.identityRuleInstalled(for: acme))
        s.remove(s.defaultAccount!)                  // the default can't be removed
        #expect(s.accounts.count == 1)
    }

    @Test func accountsCanBeReordered() {
        let s = TestConfig().settings
        s.save(Account(id: "acme", name: "Acme", letter: "A", color: "green", host: "github-acme"))
        s.move(s.account(id: "acme")!, by: -1)
        #expect(s.accounts.map(\.id) == ["acme", "default"])
    }

    @Test func foldersAddAndRemoveWithTilde() {
        let s = TestConfig().settings
        s.addRoot(URL(fileURLWithPath: s.home + "/code"))
        #expect(s.roots == Config.defaultRoots + ["~/code"])
        s.removeRoot("~/Developer")
        #expect(s.roots == ["~/Documents/github", "~/code"])
        #expect(s.rootURLs.last?.path == s.home + "/code")
    }

    @Test func theLastFolderCantBeRemoved() {
        let s = TestConfig().settings
        s.removeRoot("~/Developer")
        s.removeRoot("~/Documents/github")
        #expect(s.roots == ["~/Documents/github"])
    }

    @Test func defaultRemoteAndGuardRoundTrip() {
        let s = TestConfig { global, _ in global.set("lanyard.workRemote", "ssh") }.settings
        #expect(s.defaultOverSSH)                     // the old key still counts
        s.setDefaultOverSSH(false)
        #expect(!s.defaultOverSSH)
        s.setGuard(script: "/x/commit-guard.sh")
        #expect(s.guardScript == "/x/commit-guard.sh")
        s.setGuard(script: nil)
        #expect(!s.guardEnabled)
    }

    @Test(arguments: [
        ("", "a@b.c", true),
        ("Jane", "nope", true),
        ("Jane", "TAKEN@example.com", true),
        ("Jane", "jane@example.com", false),
    ])
    func identityProblems(name: String, email: String, hasProblem: Bool) {
        #expect((Config.problem(name: name, email: email, takenEmails: ["taken@example.com"]) != nil) == hasProblem)
    }

    @Test func sshResultsAreReadFromGitHubsReply() {
        #expect(SSHCheck.parse("Hi jane! You've successfully authenticated, but GitHub does not provide shell access.", host: "x")
                == .authenticated(as: "jane"))
        if case .failed(let why) = SSHCheck.parse("ssh: Could not resolve hostname github-acme: nodename nor servname", host: "github-acme") {
            #expect(why.contains("github-acme"))
        } else { Issue.record("expected failure") }
    }
}

struct SnapshotTests {
    @Test(arguments: [
        ("lanyard.defaultRemote", "lanyard.defaultremote"),
        ("lanyard-account.Acme.Host", "lanyard-account.Acme.host"),
        ("includeIf.hasconfig:remote.*.url:git@github-x:*/**.path", "includeif.hasconfig:remote.*.url:git@github-x:*/**.path"),
        ("user.email", "user.email"),
    ])
    func keysMatchHowGitListsThem(key: String, listed: String) {
        #expect(GitConfig.Snapshot.normalise(key) == listed)
    }

    @Test func readsEveryValueInOneCall() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-snap-\(UUID().uuidString)").path
        let config = GitConfig(file: path)
        config.add("lanyard.root", "~/a")
        config.add("lanyard.root", "~/b")
        config.set("lanyard.defaultRemote", "ssh")
        config.set("includeIf.hasconfig:remote.*.url:git@github-x:*/**.path", "/p")
        let snap = config.snapshot()
        #expect(snap.getAll("lanyard.root") == ["~/a", "~/b"])
        #expect(snap.get("lanyard.defaultRemote") == "ssh")
        #expect(snap.get("includeIf.hasconfig:remote.*.url:git@github-x:*/**.path") == "/p")
        #expect(snap.get("missing.key") == nil)
    }
}
