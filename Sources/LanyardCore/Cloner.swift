import Foundation

/// Clones a GitHub repo through a chosen account, so its remote is right from the first commit.
public enum Cloner {
    public struct Target: Equatable, Sendable {
        public let owner: String
        public let name: String
    }

    /// Reads `https://github.com/o/r(.git)`, `git@<host>:o/r(.git)`, `ssh://…`, `github.com/o/r` or plain `o/r`.
    public static func parse(_ input: String) -> Target? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let remote = Remote(text) { return Target(owner: remote.owner, name: remote.name) }
        var path = text
        for prefix in ["https://github.com/", "http://github.com/", "https://www.github.com/", "www.github.com/", "github.com/"]
        where path.lowercased().hasPrefix(prefix) {
            path = String(path.dropFirst(prefix.count))
        }
        if path.hasSuffix(".git") { path.removeLast(4) }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2 || (parts.count > 2 && !parts[0].isEmpty) else { return nil }  // o/r, or o/r/tree/main
        let owner = String(parts[0]), name = String(parts[1])
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        guard !owner.isEmpty, !name.isEmpty,
              owner.unicodeScalars.allSatisfy(allowed.contains), name.unicodeScalars.allSatisfy(allowed.contains)
        else { return nil }
        return Target(owner: owner, name: name)
    }

    public struct Failure: Error, LocalizedError {
        public let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// Clones `url` into `folder/<name>` and returns the new repo's folder.
    public static func clone(url: String, name: String, into folder: URL, accountName: String) async throws -> URL {
        let destination = folder.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: destination.path) {
            throw Failure("\(destination.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")) already exists.")
        }
        let result = await Task.detached {
            run("/usr/bin/git", ["clone", "--quiet", url, destination.path])
        }.value
        guard result.status == 0 else {
            try? FileManager.default.removeItem(at: destination)
            let detail = result.err.split(separator: "\n").map(String.init)
            if detail.contains(where: { $0.contains("Repository not found") || $0.contains("Could not read from remote") }) {
                throw Failure("GitHub didn't find it, or \(accountName) can't see it.")
            }
            throw Failure(detail.last ?? "git clone failed.")
        }
        return destination
    }
}
