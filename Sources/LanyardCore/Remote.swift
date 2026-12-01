/// A GitHub `origin` remote: the host it goes through, which picks the account, and the repo.
public struct Remote: Equatable, Sendable {
    /// `github.com`, or an SSH alias such as `github-personal`.
    public let host: String
    public let owner: String
    public let name: String

    public init(host: String, owner: String, name: String) {
        self.host = host; self.owner = owner; self.name = name
    }

    /// Reads `git@<host>:o/r(.git)`, `ssh://git@<host>/o/r(.git)` and `https://github.com/o/r(.git)`.
    public init?(_ url: String) {
        let host: String, path: Substring
        if url.hasPrefix("https://github.com/") {
            host = Account.defaultHost
            path = url.dropFirst("https://github.com/".count)
        } else if url.hasPrefix("ssh://git@"), let slash = url.dropFirst(10).firstIndex(of: "/") {
            host = String(url[url.index(url.startIndex, offsetBy: 10)..<slash])
            path = url[url.index(after: slash)...]
        } else if url.hasPrefix("git@"), let colon = url.firstIndex(of: ":") {
            host = String(url[url.index(url.startIndex, offsetBy: 4)..<colon])
            path = url[url.index(after: colon)...]
        } else {
            return nil
        }
        var trimmed = String(path)
        if trimmed.hasSuffix(".git") { trimmed.removeLast(4) }
        let parts = trimmed.split(separator: "/")
        guard !host.isEmpty, parts.count == 2 else { return nil }
        self.init(host: host, owner: String(parts[0]), name: String(parts[1]))
    }

    /// Lanyard's way of writing this remote. The default host can use HTTPS; aliases are always SSH.
    public func url(overSSH: Bool) -> String {
        host == Account.defaultHost && !overSSH
            ? "https://github.com/\(owner)/\(name).git"
            : "git@\(host):\(owner)/\(name).git"
    }

    public var webURL: String { "https://github.com/\(owner)/\(name)" }

    public func moved(to host: String) -> Remote { Remote(host: host, owner: owner, name: name) }
}
