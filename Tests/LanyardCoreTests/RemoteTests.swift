import Testing
@testable import LanyardCore

struct RemoteTests {
    @Test(arguments: [
        ("git@github-personal:jane/notes.git", Remote(.personal, "jane", "notes")),
        ("https://github.com/acme-corp/api.git", Remote(.work, "acme-corp", "api")),
        ("git@github.com:a/b", Remote(.work, "a", "b")),
        ("https://github.com/a/b", Remote(.work, "a", "b")),
    ])
    func parses(url: String, expected: Remote) {
        #expect(Remote(url) == expected)
    }

    @Test(arguments: ["https://gitlab.com/a/b.git", "git@github.com:a", "git@github.com:a/b/c.git", ""])
    func rejectsNonGitHub(url: String) {
        #expect(Remote(url) == nil)
    }

    @Test(arguments: [false, true])
    func urlRoundTrips(workOverSSH: Bool) {
        for remote in [Remote(.personal, "o", "r"), Remote(.work, "o", "r")] {
            #expect(Remote(remote.url(workOverSSH: workOverSSH)) == remote)
        }
    }

    @Test func personalUsesTheSSHAliasAndWorkFollowsTheSetting() {
        #expect(Remote(.personal, "o", "r").url(workOverSSH: false) == "git@github-personal:o/r.git")
        #expect(Remote(.work, "o", "r").url(workOverSSH: false) == "https://github.com/o/r.git")
        #expect(Remote(.work, "o", "r").url(workOverSSH: true) == "git@github.com:o/r.git")
    }

    @Test func mismatchFlagsOwnerAccountDisagreement() {
        #expect(Repo.mismatch(Remote(.work, "jane", "r"), personalOwner: "jane"))
        #expect(Repo.mismatch(Remote(.personal, "acme-corp", "r"), personalOwner: "jane"))
        #expect(!Repo.mismatch(Remote(.personal, "Jane", "r"), personalOwner: "jane"))
        #expect(!Repo.mismatch(Remote(.work, "acme-corp", "r"), personalOwner: "jane"))
    }

    @Test func noPersonalOwnerMeansNoWarnings() {
        #expect(!Repo.mismatch(Remote(.work, "jane", "r"), personalOwner: nil))
    }
}
