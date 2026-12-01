import Foundation
import Combine

/// The app's state: the scanned repos, the user's order, and which repos are hidden.
@MainActor public final class RepoStore: ObservableObject {
    @Published public private(set) var repos: [Repo] = []
    @Published public var error: String?
    // Saved by repo path. Repos missing from `order` are new and sort to the top of their section.
    @Published public private(set) var order: [String]
    @Published public private(set) var hidden: Set<String>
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
        // Folders and the personal owner change what the list shows; rescan when settings change.
        // One settings change publishes several fields; debounce so it costs one rescan.
        watch = settings.objectWillChange
            .debounce(for: .milliseconds(80), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    public var visible: [Repo] { repos.filter { !hidden.contains($0.id) } }
    public var hiddenRepos: [Repo] { repos.filter { hidden.contains($0.id) } }

    /// Owner and account disagree, e.g. a personal-owned repo set to work.
    public func isMismatch(_ repo: Repo) -> Bool { Repo.mismatch(repo.remote, personalOwner: settings.personalOwner) }
    public var hasVisibleMismatch: Bool { visible.contains(where: isMismatch) }

    /// Scans off the main thread: two git calls per repo would otherwise freeze the panel as it opens.
    public func load() async {
        generation += 1
        let mine = generation
        let roots = settings.rootURLs
        let scan = self.scan
        isScanning = true
        let found = await Task.detached(priority: .userInitiated) { scan(roots) }.value
        guard mine == generation else { return }  // a newer scan started; let it win
        repos = found
        sortByOrder()
        isScanning = false
    }

    /// Starts a scan without waiting for it.
    public func refresh() { Task { await load() } }

    /// Rewrites the repo's remote and updates it in place, so the row moves at once without a rescan.
    public func flip(_ repo: Repo) {
        let target = repo.remote.switched(to: repo.remote.account.other)
        let url = target.url(workOverSSH: settings.workOverSSH)
        guard setRemote(repo, url) else {
            error = "Couldn't switch \(repo.name). Its remote is unchanged."
            return
        }
        error = nil
        if let i = repos.firstIndex(where: { $0.id == repo.id }) {
            repos[i].remote = target
            repos[i].remoteURL = url
        }
    }

    public func setHidden(_ repo: Repo, _ hide: Bool) {
        if hide { hidden.insert(repo.id) } else { hidden.remove(repo.id) }
        defaults.set(Array(hidden), forKey: "hidden")
    }

    /// Moves `id` to just before `target`. Only within one account's section.
    public func move(_ id: String, before target: String) {
        guard id != target, let a = repos.first(where: { $0.id == id }), let b = repos.first(where: { $0.id == target }),
              a.remote.account == b.remote.account else { return }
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
              a.remote.account == b.remote.account else { return }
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
        let section = visible.filter { $0.remote.account == repo.remote.account }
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
