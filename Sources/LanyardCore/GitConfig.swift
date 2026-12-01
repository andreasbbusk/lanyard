import Foundation

/// Reads and writes one git config file: the global one, or a given path.
public struct GitConfig: Sendable {
    /// nil means `--global`.
    public let file: String?

    public init(file: String? = nil) { self.file = file }

    public static let global = GitConfig()
    /// The personal name and email, loaded by an `includeIf` rule for personal remotes.
    public static let personal = GitConfig(file: NSHomeDirectory() + "/.gitconfig-personal")

    private var scope: [String] { file.map { ["-f", $0] } ?? ["--global"] }

    /// Every key and its values in one git call. Keys as git lists them: section and name lowercased.
    public func snapshot() -> Snapshot {
        let raw = run("/usr/bin/git", ["config"] + scope + ["--list", "-z"])
        var values: [String: [String]] = [:]
        guard raw.status == 0 else { return Snapshot(values: values) }
        for entry in raw.out.split(separator: "\0") {
            let parts = entry.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            values[String(parts[0]), default: []].append(parts.count > 1 ? String(parts[1]) : "")
        }
        return Snapshot(values: values)
    }

    /// One read of a config file, for many lookups without a git call each.
    public struct Snapshot: Sendable {
        let values: [String: [String]]

        public func get(_ key: String) -> String? { values[Self.normalise(key)]?.last.flatMap { $0.isEmpty ? nil : $0 } }
        public func getAll(_ key: String) -> [String] { values[Self.normalise(key)] ?? [] }

        /// `Lanyard-Account.Acme.Host` → `lanyard-account.Acme.host`: git keeps only the subsection's case.
        static func normalise(_ key: String) -> String {
            guard let first = key.firstIndex(of: "."), let last = key.lastIndex(of: ".") else { return key.lowercased() }
            if first == last { return key.lowercased() }
            return key[..<first].lowercased() + key[first..<last] + key[last...].lowercased()
        }
    }

    public func get(_ key: String) -> String? {
        git(nil, ["config"] + scope + ["--get", key]).flatMap { $0.isEmpty ? nil : $0 }
    }

    public func getAll(_ key: String) -> [String] {
        git(nil, ["config"] + scope + ["--get-all", key])?.split(separator: "\n").map(String.init) ?? []
    }

    @discardableResult
    public func set(_ key: String, _ value: String) -> Bool {
        git(nil, ["config"] + scope + [key, value]) != nil
    }

    @discardableResult
    public func add(_ key: String, _ value: String) -> Bool {
        git(nil, ["config"] + scope + ["--add", key, value]) != nil
    }

    /// Removes every value of `key`. A key that was never set counts as removed.
    @discardableResult
    public func unset(_ key: String) -> Bool {
        let status = run("/usr/bin/git", ["config"] + scope + ["--unset-all", key]).status
        return status == 0 || status == 5
    }
}
