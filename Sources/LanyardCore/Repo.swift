import Foundation

public struct Repo: Identifiable, Sendable {
    public let path: URL
    public var remote: Remote
    public var branch: String
    /// `origin` exactly as it is in the repo, e.g. an SSH URL even when Lanyard would write HTTPS.
    public var remoteURL: String

    public init(path: URL, remote: Remote, branch: String, remoteURL: String? = nil) {
        self.path = path; self.remote = remote; self.branch = branch
        self.remoteURL = remoteURL ?? remote.url(overSSH: true)
    }

    /// The folder path. Saved order and hidden state are keyed by it.
    public var id: String { path.path }
    public var name: String { path.lastPathComponent }

    /// The account that claims this repo's owner, when it isn't the account the repo is on.
    /// nil when no account claims the owner, or the right one does.
    public static func claimant(_ remote: Remote, among accounts: [Account]) -> Account? {
        guard let claimant = accounts.first(where: { $0.owns(remote.owner) }), claimant.host != remote.host else { return nil }
        return claimant
    }
}
