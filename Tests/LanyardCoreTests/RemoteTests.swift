import Testing
@testable import LanyardCore

struct RemoteTests {
    @Test(arguments: [
        ("git@github-personal:jane/notes.git", Remote(host: "github-personal", owner: "jane", name: "notes")),
        ("https://github.com/acme-corp/api.git", Remote(host: "github.com", owner: "acme-corp", name: "api")),
        ("git@github.com:a/b", Remote(host: "github.com", owner: "a", name: "b")),
        ("https://github.com/a/b", Remote(host: "github.com", owner: "a", name: "b")),
        ("ssh://git@github-client/a/b.git", Remote(host: "github-client", owner: "a", name: "b")),
        ("git@gitlab.com:a/b.git", Remote(host: "gitlab.com", owner: "a", name: "b")),  // parsed; no account claims it
    ])
    func parses(url: String, expected: Remote) {
        #expect(Remote(url) == expected)
    }

    @Test(arguments: ["https://gitlab.com/a/b.git", "git@github.com:a", "git@github.com:a/b/c.git", "", "git@:a/b"])
    func rejects(url: String) {
        #expect(Remote(url) == nil)
    }

    @Test(arguments: [false, true])
    func urlRoundTrips(overSSH: Bool) {
        for remote in [Remote(host: "github-personal", owner: "o", name: "r"), Remote(host: "github.com", owner: "o", name: "r")] {
            #expect(Remote(remote.url(overSSH: overSSH)) == remote)
        }
    }

    @Test func aliasesAreAlwaysSSHAndTheDefaultHostFollowsTheSetting() {
        #expect(Remote(host: "github-acme", owner: "o", name: "r").url(overSSH: false) == "git@github-acme:o/r.git")
        #expect(Remote(host: "github.com", owner: "o", name: "r").url(overSSH: false) == "https://github.com/o/r.git")
        #expect(Remote(host: "github.com", owner: "o", name: "r").url(overSSH: true) == "git@github.com:o/r.git")
    }

    @Test func claimantIsTheAccountThatOwnsTheRepoWhenItIsOnAnotherOne() {
        let work = Account(id: "work", name: "Work", letter: "W", color: "white", host: "github.com", owners: ["acme-corp"])
        let personal = Account(id: "personal", name: "Personal", letter: "P", color: "amber", host: "github-personal", owners: ["Jane"])
        let accounts = [work, personal]
        #expect(Repo.claimant(Remote(host: "github.com", owner: "jane", name: "r"), among: accounts)?.id == "personal")
        #expect(Repo.claimant(Remote(host: "github-personal", owner: "acme-corp", name: "r"), among: accounts)?.id == "work")
        #expect(Repo.claimant(Remote(host: "github-personal", owner: "jane", name: "r"), among: accounts) == nil)
        #expect(Repo.claimant(Remote(host: "github.com", owner: "someone-else", name: "r"), among: accounts) == nil)
    }

    @Test(arguments: [("Acme Studio", "acme-studio"), ("Side  Projects!", "side-projects"), ("Work", "work")])
    func slugs(name: String, slug: String) {
        #expect(Account.slug(name) == slug)
    }
}
