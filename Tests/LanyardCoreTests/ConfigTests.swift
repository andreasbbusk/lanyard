import Foundation
import Testing
@testable import LanyardCore

/// Config backed by two throwaway config files, so tests never touch the real git config.
@MainActor struct TestConfig {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-\(UUID().uuidString)")
    let settings: Config

    init() {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        settings = Config(
            global: GitConfig(file: dir.appendingPathComponent("global").path),
            personal: GitConfig(file: dir.appendingPathComponent("personal").path)
        )
    }
}

@MainActor
struct ConfigTests {
    let config = TestConfig()
    var s: Config { config.settings }

    @Test func emptyConfigUsesDefaults() {
        #expect(s.personalOwner == nil)
        #expect(s.effectiveRoots == Config.defaultRoots)
        #expect(!s.workOverSSH)
        #expect(!s.guardEnabled)
        #expect(!s.includeRuleInstalled)
        #expect(s.email(for: .personal) == "not set")
    }

    @Test func personalIdentityInstallsTheIncludeRule() {
        s.setPersonalIdentity(name: " Jane ", email: "jane@example.com")
        #expect(s.personalName == "Jane")
        #expect(s.personalEmail == "jane@example.com")
        #expect(s.includeRuleInstalled)
        #expect(s.global.get(Config.includeKey) == s.personal.file)
    }

    @Test func ownerIsTrimmedAndClearedWhenEmpty() {
        s.setPersonalOwner("  jane ")
        #expect(s.personalOwner == "jane")
        s.setPersonalOwner("")
        #expect(s.personalOwner == nil)
    }

    @Test func foldersAddAndRemoveWithTilde() {
        s.addRoot(URL(fileURLWithPath: NSHomeDirectory() + "/code"))
        #expect(s.roots == Config.defaultRoots + ["~/code"])
        s.addRoot(URL(fileURLWithPath: NSHomeDirectory() + "/code"))
        #expect(s.roots.count == 3)
        s.removeRoot("~/Developer")
        #expect(s.roots == ["~/Documents/github", "~/code"])
        #expect(s.rootURLs.last?.path == NSHomeDirectory() + "/code")
    }

    @Test func theLastFolderCantBeRemoved() {
        s.removeRoot("~/Developer")
        s.removeRoot("~/Documents/github")
        #expect(s.roots == ["~/Documents/github"])  // not an empty list, which would mean the defaults again
    }

    @Test func aRepoKeepsItsRealRemote() {
        let ssh = Repo(path: URL(fileURLWithPath: "/r"), remote: Remote(.work, "o", "r"), branch: "", remoteURL: "git@github.com:o/r.git")
        #expect(ssh.remoteURL == "git@github.com:o/r.git")
    }

    @Test func workRemoteAndGuardRoundTrip() {
        s.setWorkOverSSH(true)
        #expect(s.workOverSSH)
        s.setGuard(script: "/x/commit-guard.sh")
        #expect(s.guardScript == "/x/commit-guard.sh")
        #expect(s.global.get("hook.account-guard.event") == "pre-commit")
        s.setGuard(script: nil)
        #expect(!s.guardEnabled)
        #expect(s.global.get("hook.account-guard.event") == nil)
    }

    @Test(arguments: [
        ("", "a@b.c", "x@y.z", true),
        ("Jane", "nope", "x@y.z", true),
        ("Jane", "jane@example.com", "JANE@example.com", true),
        ("Jane", "jane@example.com", "work@acme.test", false),
    ])
    func identityProblems(name: String, email: String, other: String, hasProblem: Bool) {
        #expect((Config.problem(name: name, email: email, otherEmail: other) != nil) == hasProblem)
    }

    @Test func sshResultsAreReadFromGitHubsReply() {
        #expect(SSHCheck.parse("Hi jane! You've successfully authenticated, but GitHub does not provide shell access.")
                == .authenticated(as: "jane"))
        #expect(SSHCheck.parse("git@github.com: Permission denied (publickey).") != .authenticated(as: ""))
        if case .failed(let why) = SSHCheck.parse("ssh: Could not resolve hostname github-personal: nodename nor servname provided") {
            #expect(why.contains("alias"))
        } else { Issue.record("expected failure") }
    }
}
