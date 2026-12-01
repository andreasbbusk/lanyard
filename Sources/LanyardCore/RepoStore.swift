import Foundation
import Combine

/// The app's state: the scanned repos, the user's order, and which repos are hidden.
@MainActor public final class RepoStore: ObservableObject {
    @Published public private(set) var repos: [Repo] = []
    @Published public var error: String?
    // Saved by repo path. Repos missing from `order` are new and sort to the top of their section.
    @Published public private(set) var order: [String]
    @Published public private(set) var hidden: Set<String>
    /// Unpushed commits made with another account's email, by repo id.
    @Published public private(set) var wrongAuthors: [String: [Commits.Commit]] = [:]
    /// True while a scan runs. The previous list stays on screen meanwhile.
    @Published public private(set) var isScanning = false

    public let settings: Config
    private let defaults: UserDefaults
    private let scan: @Sendable ([URL]) -> [Repo]
    private let setRemote: @MainActor (Repo, String) -> Bool
    private var watch: AnyCancellable?
    private var generation = 0

    public init(
        settings: Config,
        defaults: UserDefaults = .standard,
        scan: @escaping @Sendable ([URL]) -> [Repo] = Scanner.repos,
        setRemote: @escaping @MainActor (Repo, String) -> Bool = Scanner.setRemote
    ) {
        self.settings = settings
        self.defaults = defaults
        self.scan = scan
        self.setRemote = setRemote
        order = defaults.stringArray(forKey: "order") ?? []
        hidden = Set(defaults.stringArray(forKey: "hidden") ?? [])
        // Folders and accounts change what the list shows; rescan when settings change.
        // One settings change publishes several fields; debounce so it costs one rescan.
        watch = settings.objectWillChange
            .debounce(for: .milliseconds(80), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    public var visible: [Repo] { repos.filter { !hidden.contains($0.id) } }
    public var hiddenRepos: [Repo] { repos.filter { hidden.contains($0.id) } }

    /// Owner and account disagree, e.g. a personal-owned repo set to work.
    /// The account the repo is on, by its remote's host.
    public func account(for repo: Repo) -> Account? { settings.account(for: repo.remote) }

    /// The account that owns this repo on GitHub, when the repo is on a different one.
    public func claimant(for repo: Repo) -> Account? { Repo.claimant(repo.remote, among: settings.accounts) }
    /// Something on a visible repo needs attention: wrong owner, or commits made with the wrong email.
    public var hasVisibleMismatch: Bool {
        visible.contains { claimant(for: $0) != nil || !(wrongAuthors[$0.id] ?? []).isEmpty }
    }

    /// Scans off the main thread: two git calls per repo would otherwise freeze the panel as it opens.
    public func load() async {
        generation += 1
        let mine = generation
        let roots = settings.rootURLs
        let scan = self.scan
        isScanning = true
        let found = await Task.detached(priority: .userInitiated) { scan(roots) }.value
        guard mine == generation else { return }  // a newer scan started; let it win
        let hosts = Set(settings.accounts.map(\.host))
        repos = found.filter { hosts.contains($0.remote.host) }  // other hosts belong to no account
        sortByOrder()
        isScanning = false
        await checkAuthors()
    }

    /// Finds unpushed commits made with another account's email, off the main thread.
    public func checkAuthors(_ only: [Repo]? = nil) async {
        let jobs = (only ?? repos).compactMap { repo -> (String, URL, String, Set<String>)? in
            guard let account = account(for: repo) else { return nil }
            let expected = settings.rawEmail(for: account)
            return expected.isEmpty ? nil : (repo.id, repo.path, expected, settings.otherEmails(than: account))
        }
        let found = await Task.detached(priority: .utility) {
            jobs.map { ($0.0, Commits.wrongAuthor(at: $0.1, expected: $0.2, others: $0.3)) }
        }.value
        for (id, commits) in found { wrongAuthors[id] = commits.isEmpty ? nil : commits }
    }

    /// Rewrites the wrong-author commits of one repo to its account's name and email.
    public func fixAuthors(_ repo: Repo) async {
        guard let account = account(for: repo), let wrong = wrongAuthors[repo.id], !wrong.isEmpty else { return }
        let name = settings.name(for: account), email = settings.rawEmail(for: account)
        let path = repo.path
        do {
            try await Task.detached { try Commits.fixAuthor(at: path, wrong: wrong, name: name, email: email) }.value
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        await checkAuthors([repo])
    }

    /// Clones `owner/name` through `account` into `folder`, rescans, and returns the new repo's id.
    public func clone(_ target: Cloner.Target, as account: Account, into folder: URL) async -> String? {
        let url = Remote(host: account.host, owner: target.owner, name: target.name).url(overSSH: settings.defaultOverSSH)
        do {
            let made = try await Cloner.clone(url: url, name: target.name, into: folder, accountName: account.name)
            error = nil
            await load()
            return made.path
        } catch {
            self.error = error.localizedDescription
            return nil
        }
    }

    /// Where the repo's remote, key and commit identity come from.
    public func explain(_ repo: Repo) async -> [Diagnosis.Line] {
        let account = account(for: repo)
        let expected = account.map { settings.rawEmail(for: $0) } ?? ""
        let guardOn = settings.guardEnabled
        return await Task.detached {
            Diagnosis.explain(repo, account: account, expectedEmail: expected, guardOn: guardOn)
        }.value
    }

    /// Starts a scan without waiting for it.
    public func refresh() { Task { await load() } }

    /// Rewrites the repo's remote and updates it in place, so the row moves at once without a rescan.
    /// Moves a repo to `account` by rewriting its remote, and updates it in place without a rescan.
    public func move(_ repo: Repo, to account: Account) {
        let target = repo.remote.moved(to: account.host)
        let url = target.url(overSSH: settings.defaultOverSSH)
        guard setRemote(repo, url) else {
            error = "Couldn't switch \(repo.name). Its remote is unchanged."
            return
        }
        error = nil
        if let i = repos.firstIndex(where: { $0.id == repo.id }) {
            repos[i].remote = target
            repos[i].remoteURL = url
            let moved = repos[i]
            Task { await checkAuthors([moved]) }  // the right email changed with the account
        }
    }

    public func setHidden(_ repo: Repo, _ hide: Bool) {
        if hide { hidden.insert(repo.id) } else { hidden.remove(repo.id) }
        defaults.set(Array(hidden), forKey: "hidden")
    }

    /// Moves `id` to just before `target`. Only within one account's section.
    public func move(_ id: String, before target: String) {
        guard id != target, let a = repos.first(where: { $0.id == id }), let b = repos.first(where: { $0.id == target }),
              a.remote.host == b.remote.host else { return }
        var ids = repos.map(\.id)
        ids.removeAll { $0 == id }
        ids.insert(id, at: ids.firstIndex(of: target)!)
        order = ids
        defaults.set(order, forKey: "order")
        sortByOrder()
    }

    /// Live reorder while dragging: `id` takes `target`'s place, landing after it when moving down
    /// and before it when moving up. Only within one account's section.
    public func move(_ id: String, onto target: String) {
        guard id != target, let a = repos.first(where: { $0.id == id }), let b = repos.first(where: { $0.id == target }),
              a.remote.host == b.remote.host else { return }
        var ids = repos.map(\.id)
        guard let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target) else { return }
        ids.remove(at: from)
        ids.insert(id, at: to)
        order = ids
        defaults.set(order, forKey: "order")
        sortByOrder()
    }

    /// Swaps a visible repo with its visible neighbour in the same section.
    public func move(_ repo: Repo, by offset: Int) {
        let section = visible.filter { $0.remote.host == repo.remote.host }
        guard let i = section.firstIndex(where: { $0.id == repo.id }), section.indices.contains(i + offset) else { return }
        offset < 0 ? move(repo.id, before: section[i - 1].id) : move(section[i + 1].id, before: repo.id)
    }

    /// Forgets the custom order; repos go back to alphabetical.
    public func resetOrder() {
        order = []
        defaults.removeObject(forKey: "order")
        sortByOrder()
    }

    private func sortByOrder() {
        func rank(_ r: Repo) -> Int { order.firstIndex(of: r.id) ?? -1 }
        repos.sort { (rank($0), $0.name.lowercased()) < (rank($1), $1.name.lowercased()) }
    }
}
