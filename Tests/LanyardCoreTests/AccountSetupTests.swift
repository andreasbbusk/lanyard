import Foundation
import Testing
@testable import LanyardCore

@MainActor
struct AccountSetupTests {
    @Test func createsKeyAliasIdentityAndAccount() throws {
        let config = TestConfig().settings
        let made = try AccountSetup.create(name: "Acme Studio", owner: "acme-inc", commitName: "Jane",
                                           email: "jane@acme.test", color: "green", in: config, trustGitHub: false)
        #expect(made.account.id == "acme-studio")
        #expect(made.account.host == "github-acme-studio")
        #expect(made.account.letter == "A")
        #expect(made.publicKey.hasPrefix("ssh-ed25519 "))
        #expect(config.email(for: made.account) == "jane@acme.test")
        #expect(config.identityRuleInstalled(for: made.account))
        let sshConfig = try String(contentsOfFile: config.home + "/.ssh/config", encoding: .utf8)
        #expect(sshConfig.contains("Host github-acme-studio"))
        #expect(sshConfig.contains("IdentityFile \(config.home)/.ssh/id_ed25519_acme-studio"))
    }

    @Test func aSecondAccountWithTheSameNameGetsItsOwnIdAndAlias() throws {
        let config = TestConfig().settings
        _ = try AccountSetup.create(name: "Acme", owner: "", commitName: "J", email: "a@x.y", color: "green", in: config, trustGitHub: false)
        let second = try AccountSetup.create(name: "Acme", owner: "", commitName: "J", email: "b@x.y", color: "cyan", in: config, trustGitHub: false)
        #expect(second.account.id == "acme-2")
        let sshConfig = try String(contentsOfFile: config.home + "/.ssh/config", encoding: .utf8)
        #expect(sshConfig.components(separatedBy: "Host github-acme\n").count == 2)  // declared once
        #expect(sshConfig.contains("Host github-acme-2"))
    }

    @Test func anExistingAliasIsLeftAlone() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-ssh-\(UUID().uuidString)").path
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try "Host github-x\n  HostName github.com\n".write(toFile: dir + "/config", atomically: true, encoding: .utf8)
        try AccountSetup.addHostAlias("github-x", key: "/k", sshDir: dir)
        #expect(try String(contentsOfFile: dir + "/config", encoding: .utf8) == "Host github-x\n  HostName github.com\n")
    }

    @Test func aNameWithoutLettersIsRefused() {
        let config = TestConfig().settings
        #expect(throws: AccountSetup.Failure.self) {
            try AccountSetup.create(name: "!!", owner: "", commitName: "J", email: "a@x.y", color: "green", in: config, trustGitHub: false)
        }
    }
}
