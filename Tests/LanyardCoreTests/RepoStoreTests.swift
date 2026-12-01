import Foundation
import Testing
@testable import LanyardCore

@MainActor
struct RepoStoreTests {
    // Each test gets its own preferences domain, so the app's saved order is never touched.
    let defaults: UserDefaults
    var repos = [repo("a", .work), repo("b", .work), repo("c", .work), repo("p", .personal)]

    init() {
        let suite = "lanyard-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
    }

    static func repo(_ name: String, _ account: Account) -> Repo {
        Repo(path: URL(fileURLWithPath: "/r/" + name), remote: Remote(account, "o", name), branch: "")
    }

    func store(_ repos: [Repo]? = nil, setRemote: @escaping @MainActor (Repo, String) -> Bool = { _, _ in true }) async -> RepoStore {
        let found = repos ?? self.repos
        let s = RepoStore(settings: TestConfig().settings, defaults: defaults, scan: { _ in found }, setRemote: setRemote)
        await s.load()
        return s
    }

    func names(_ s: RepoStore) -> String { names(s.repos) }
    func names(_ repos: [Repo]) -> String { repos.map(\.name).joined() }

    @Test func startsAlphabetical() async {
        #expect(names(await store([Self.repo("b", .work), Self.repo("a", .work)])) == "ab")
    }

    @Test func dragPutsARowBeforeTheTarget() async {
        let s = await store()
        s.move("/r/c", before: "/r/a")
        #expect(names(s) == "cabp")
    }

    @Test(arguments: [
        ("/r/a", "/r/c", "bcap"),   // dragging down lands after the target
        ("/r/c", "/r/a", "cabp"),   // dragging up lands before it
        ("/r/a", "/r/b", "bacp"),   // one step down
        ("/r/a", "/r/p", "abcp"),   // other section: ignored
    ])
    func liveDragTakesTheTargetsPlace(id: String, target: String, expected: String) async {
        let s = await store()
        s.move(id, onto: target)
        #expect(names(s) == expected)
    }

    @Test func ignoresDropsIntoTheOtherSection() async {
        let s = await store()
        s.move("/r/p", before: "/r/a")
        #expect(names(s) == "abcp")
    }

    @Test func moveDownSkipsHiddenRepos() async {
        let s = await store()
        s.setHidden(s.repos[1], true)              // hide b
        s.move(s.repos[0], by: 1)                  // a swaps with c, its next visible neighbour
        #expect(names(s.visible) == "cap")
    }

    @Test func moveStopsAtTheSectionEdge() async {
        let s = await store()
        s.move(s.repos[2], by: 1)                  // c is last in work; p is personal
        #expect(names(s) == "abcp")
    }

    @Test func flipWritesTheOtherAccountsRemote() async {
        var written: String?
        let s = await store(setRemote: { _, url in written = url; return true })
        s.flip(s.repos[0])                          // a: work -> personal
        #expect(written == "git@github-personal:o/a.git")
        #expect(s.error == nil)
    }

    @Test func flipMovesTheRepoWithoutARescan() async {
        let s = await store()
        s.flip(s.repos[0])                          // a becomes personal at once
        #expect(s.repos.first { $0.name == "a" }?.remote.account == .personal)
        #expect(s.repos.first { $0.name == "a" }?.remoteURL == "git@github-personal:o/a.git")
    }

    @Test func resetOrderGoesBackToAlphabetical() async {
        let s = await store()
        s.move("/r/c", before: "/r/a")
        s.resetOrder()
        #expect(names(s) == "abcp")
        #expect(await names(store()) == "abcp")
    }

    @Test func orderAndHiddenSurviveARestart() async {
        let s = await store()
        s.move("/r/c", before: "/r/a")
        s.setHidden(s.repos[1], true)
        let restarted = await store()
        #expect(names(restarted) == "cabp")
        #expect(restarted.hidden == ["/r/a"])
    }

    @Test func newReposGoToTheTop() async {
        await store().move("/r/c", before: "/r/a")
        let later = await store(repos + [Self.repo("new", .work)])
        #expect(later.repos.first?.name == "new")
    }

    @Test func failedFlipKeepsTheRemoteAndShowsAnError() async {
        let s = await store(setRemote: { _, _ in false })
        s.flip(s.repos[0])
        #expect(s.error?.contains("Couldn't switch a") == true)
    }
}
