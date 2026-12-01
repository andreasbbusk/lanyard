/// A GitHub `origin` remote, and which account it pushes as.
public struct Remote: Equatable, Sendable {
    public let account: Account
    public let owner: String
    public let name: String

    public init(_ account: Account, _ owner: String, _ name: String) {
        self.account = account; self.owner = owner; self.name = name
    }

    /// Reads `git@github-personal:o/r.git`, `git@github.com:o/r.git` and `https://github.com/o/r(.git)`.
    public init?(_ url: String) {
        let prefixes: [(String, Account)] = [
            ("git@github-personal:", .personal), ("git@github.com:", .work), ("https://github.com/", .work),
        ]
        guard let (prefix, account) = prefixes.first(where: { url.hasPrefix($0.0) }) else { return nil }
        var path = String(url.dropFirst(prefix.count))
        if path.hasSuffix(".git") { path.removeLast(4) }
        let parts = path.split(separator: "/")
        guard parts.count == 2 else { return nil }
        self.init(account, String(parts[0]), String(parts[1]))
    }

    /// Personal always goes through the `github-personal` SSH alias. Work uses SSH or HTTPS per the settings.
    public func url(workOverSSH: Bool) -> String {
        switch account {
        case .personal: "git@github-personal:\(owner)/\(name).git"
        case .work: workOverSSH ? "git@github.com:\(owner)/\(name).git" : "https://github.com/\(owner)/\(name).git"
        }
    }

    public var webURL: String { "https://github.com/\(owner)/\(name)" }

    public func switched(to account: Account) -> Remote { Remote(account, owner, name) }
}
