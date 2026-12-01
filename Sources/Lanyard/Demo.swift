import Foundation
import LanyardCore

/// `Lanyard --demo` runs on made-up repos and a throwaway config, for screenshots and trying things out.
enum Demo {
    @MainActor static func store() -> RepoStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-demo-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let settings = Config(
            global: GitConfig(file: dir.appendingPathComponent("global").path),
            personal: GitConfig(file: dir.appendingPathComponent("personal").path)
        )
        settings.setPersonalOwner("jane")
        settings.setPersonalIdentity(name: "Jane Doe", email: "jane@example.com")
        settings.setWorkIdentity(name: "Jane Doe", email: "jane.doe@acme.test")

        func repo(_ name: String, _ account: Account, _ owner: String, _ branch: String) -> Repo {
            Repo(path: URL(fileURLWithPath: "/demo/" + name), remote: Remote(account, owner, name), branch: branch)
        }
        let repos = DemoRepos([
            repo("dotfiles", .personal, "jane", "main"),
            repo("garden-planner", .personal, "jane", "feat/frost-dates"),
            repo("api", .work, "acme-corp", "fix/rate-limit-headers"),
            repo("design-system", .work, "acme-corp", "main"),
            repo("web", .work, "acme-corp", "feat/checkout-v2"),
            repo("blog", .work, "jane", "main"),
        ])
        let defaults = UserDefaults(suiteName: "lanyard-demo")!
        defaults.removePersistentDomain(forName: "lanyard-demo")
        let store = RepoStore(
            settings: settings,
            defaults: defaults,
            scan: { _ in repos.all },
            setRemote: { repo, url in repos.setRemote(repo.id, url) }  // flips stick across rescans
        )
        store.setHidden(repos.all.first { $0.name == "design-system" }!, true)
        store.refresh()
        return store
    }
}

/// The demo's repos, shared with the background scan.
private final class DemoRepos: @unchecked Sendable {
    private var repos: [Repo]
    private let lock = NSLock()

    init(_ repos: [Repo]) { self.repos = repos }

    var all: [Repo] { lock.withLock { repos } }

    func setRemote(_ id: String, _ url: String) -> Bool {
        lock.withLock {
            guard let i = repos.firstIndex(where: { $0.id == id }), let remote = Remote(url) else { return false }
            repos[i].remote = remote
            repos[i].remoteURL = url
            return true
        }
    }
}
