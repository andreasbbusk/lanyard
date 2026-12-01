import Foundation
import LanyardCore

/// `Lanyard --demo` runs on made-up repos and a throwaway config, for screenshots and trying things out.
enum Demo {
    @MainActor static func store() -> RepoStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-demo-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let settings = Config(global: GitConfig(file: dir.appendingPathComponent("global").path), home: dir.path)
        // Clones in the demo land in its throwaway folder, never in real code folders.
        settings.addRoot(dir)
        for root in Config.defaultRoots { settings.removeRoot(root) }
        // Three accounts: the default (Work), Personal, and a client.
        var work = settings.defaultAccount!
        work.name = "Work"; work.letter = "W"; work.color = "white"; work.owners = ["acme-corp"]
        settings.save(work)
        let personal = Account(id: "personal", name: "Personal", letter: "P", color: "amber", host: "github-personal",
                               owners: ["jane"], identityFile: settings.identityPath(for: "personal"))
        let client = Account(id: "oak", name: "Oak Studio", letter: "O", color: "green", host: "github-oak",
                             owners: ["oak-studio"], identityFile: settings.identityPath(for: "oak"))
        settings.save(personal)
        settings.save(client)
        settings.move(settings.account(id: "personal")!, by: -1)
        settings.move(settings.account(id: "personal")!, by: -1)
        settings.setIdentity(settings.defaultAccount!, name: "Jane Doe", email: "jane.doe@acme.test")
        settings.setIdentity(personal, name: "Jane Doe", email: "jane@example.com")
        settings.setIdentity(client, name: "Jane Doe", email: "jane@oak.studio")

        func repo(_ name: String, _ host: String, _ owner: String, _ branch: String) -> Repo {
            Repo(path: URL(fileURLWithPath: "/demo/" + name), remote: Remote(host: host, owner: owner, name: name), branch: branch)
        }
        let repos = DemoRepos([
            repo("dotfiles", "github-personal", "jane", "main"),
            repo("garden-planner", "github-personal", "jane", "feat/frost-dates"),
            repo("api", "github.com", "acme-corp", "fix/rate-limit-headers"),
            repo("design-system", "github.com", "acme-corp", "main"),
            repo("web", "github.com", "acme-corp", "feat/checkout-v2"),
            repo("blog", "github.com", "jane", "main"),
            wrongAuthorRepo(in: dir),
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

/// A real repo for the demo, on Oak Studio, with one unpushed commit made with the Personal email,
/// so the wrong-author warning and its Fix can be tried.
private func wrongAuthorRepo(in dir: URL) -> Repo {
    let path = dir.appendingPathComponent("storefront")
    let remote = Remote(host: "github-oak", owner: "oak-studio", name: "storefront")
    func git(_ args: String...) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        p.arguments = ["-C", path.path, "-c", "user.name=Jane Doe", "-c", "user.email=jane@example.com",
                       "-c", "core.hooksPath=/dev/null", "-c", "commit.gpgsign=false"] + args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
        p.waitUntilExit()
    }
    try? FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    git("init", "-q", "-b", "main")
    git("remote", "add", "origin", remote.url(overSSH: true))
    git("commit", "-q", "--allow-empty", "--no-verify", "-m", "Add checkout page")
    return Repo(path: path, remote: remote, branch: "main")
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
