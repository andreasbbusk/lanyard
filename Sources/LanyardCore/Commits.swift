import Foundation

/// Unpushed commits made with the wrong account's email, and rewriting their author.
/// Only commits that aren't on any remote are ever touched.
public enum Commits {
    public struct Commit: Equatable, Sendable {
        public let sha: String
        public let email: String
    }

    /// Commits on HEAD that no remote branch has, newest first. At most 200.
    public static func unpushed(at path: URL) -> [Commit] {
        guard let log = git(path, "log", "HEAD", "--not", "--remotes", "--format=%H%x09%ae", "-n", "200") else { return [] }
        return log.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1)
            return parts.count == 2 ? Commit(sha: String(parts[0]), email: String(parts[1]).lowercased()) : nil
        }
    }

    /// Unpushed commits whose email belongs to another account.
    public static func wrongAuthor(at path: URL, expected: String, others: Set<String>) -> [Commit] {
        unpushed(at: path).filter { $0.email != expected.lowercased() && others.contains($0.email) }
    }

    public struct Failure: Error, LocalizedError {
        public let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// Rewrites the author of every unpushed commit back to the oldest wrong one, keeping content,
    /// messages and author dates. Uncommitted changes are stashed and restored. On any failure the
    /// rebase is aborted and the branch is left as it was.
    public static func fixAuthor(at path: URL, wrong: [Commit], name: String, email: String) throws {
        guard let oldest = wrong.last else { return }
        let gitDir = git(path, "rev-parse", "--git-dir").map { URL(fileURLWithPath: $0, relativeTo: path).path } ?? ""
        for busy in ["rebase-merge", "rebase-apply", "MERGE_HEAD", "CHERRY_PICK_HEAD"]
        where FileManager.default.fileExists(atPath: gitDir + "/" + busy) {
            throw Failure("Finish the merge or rebase in progress first.")
        }
        guard git(path, "symbolic-ref", "-q", "HEAD") != nil else { throw Failure("Check out a branch first; HEAD is detached.") }

        let hasParent = git(path, "rev-parse", "--verify", "-q", oldest.sha + "^") != nil
        let author = "\(name) <\(email)>".replacingOccurrences(of: "'", with: "'\\''")
        let exec = "git commit --amend --no-edit --no-verify --allow-empty --author='\(author)'"
        let args = ["-c", "core.editor=true", "rebase", "--autostash", "--rebase-merges", "-x", exec]
            + (hasParent ? [oldest.sha + "^"] : ["--root"])
        let result = run("/usr/bin/git", ["-C", path.path] + args)
        if result.status != 0 {
            git(path, "rebase", "--abort")
            throw Failure("Git couldn't rewrite the commits, so nothing changed. \(result.err.split(separator: "\n").last.map(String.init) ?? "")")
        }
    }
}
