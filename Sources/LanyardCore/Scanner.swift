import Foundation

public enum Scanner {
    /// The GitHub repos one level inside each folder.
    public static func repos(in roots: [URL]) -> [Repo] {
        let fm = FileManager.default
        return roots.flatMap { root in
            ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
                .filter { fm.fileExists(atPath: $0.appendingPathComponent(".git").path) }
                .compactMap { dir in
                    guard let url = git(dir, "remote", "get-url", "origin"), let remote = Remote(url) else { return nil }
                    return Repo(path: dir, remote: remote, branch: git(dir, "branch", "--show-current") ?? "", remoteURL: url)
                }
        }
    }

    /// Points a repo's `origin` at `url`. Returns false when git refuses.
    public static func setRemote(_ repo: Repo, _ url: String) -> Bool {
        git(repo.path, "remote", "set-url", "origin", url) != nil
    }
}
