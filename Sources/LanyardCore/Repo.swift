import Foundation

public struct Repo: Identifiable, Sendable {
    public let path: URL
    public var remote: Remote
    public var branch: String
    /// `origin` exactly as it is in the repo, e.g. an SSH URL even when Lanyard would write HTTPS.
    public var remoteURL: String

    public init(path: URL, remote: Remote, branch: String, remoteURL: String? = nil) {
        self.path = path; self.remote = remote; self.branch = branch
        self.remoteURL = remoteURL ?? remote.url(workOverSSH: false)
    }

    /// The folder path. Saved order and hidden state are keyed by it.
    public var id: String { path.path }
    public var name: String { path.lastPathComponent }

    /// Owner and account disagree, e.g. a personal-owned repo set to work.
    /// Without a configured personal owner there is nothing to compare against.
    public static func mismatch(_ remote: Remote, personalOwner: String?) -> Bool {
        guard let personalOwner else { return false }
        return (remote.owner.lowercased() == personalOwner.lowercased()) != (remote.account == .personal)
    }
}
