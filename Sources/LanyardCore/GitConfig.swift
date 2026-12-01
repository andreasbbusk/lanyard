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
