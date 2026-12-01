import Foundation

/// Explains why a repo pushes and commits as it does, from the same sources git and ssh read.
public enum Diagnosis {
    public struct Line: Identifiable, Equatable, Sendable {
        public var id: String { label }
        public let label: String
        public let value: String
        /// Where the value comes from, e.g. `~/.gitconfig-personal`.
        public let source: String
        /// false when the value is wrong for the repo's account; nil when there's nothing to judge.
        public let ok: Bool?
    }

    /// Runs `git config --show-origin` and `ssh -G`; call it off the main thread.
    public static func explain(_ repo: Repo, account: Account?, expectedEmail: String, guardOn: Bool,
                               home: String = NSHomeDirectory()) -> [Line] {
        let tilde = { (path: String) in path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path }
        var lines: [Line] = [
            Line(label: "Remote", value: repo.remoteURL, source: "origin", ok: nil),
            Line(label: "Account", value: account?.name ?? "None", source: "host \(repo.remote.host)", ok: account != nil),
        ]

        let ssh = run("/usr/bin/ssh", ["-G", repo.remote.host])
        let keys = ssh.out.split(separator: "\n").compactMap { line -> String? in
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, parts[0] == "identityfile" else { return nil }
            return (String(parts[1]) as NSString).expandingTildeInPath
        }
        let key = keys.first { FileManager.default.fileExists(atPath: $0) }
        let fromConfig = (account?.isDefault == false) ? "~/.ssh/config, Host \(repo.remote.host)" : "ssh defaults"
        lines.append(Line(label: "SSH key", value: key.map(tilde) ?? "None found", source: fromConfig, ok: key != nil))

        for (label, field) in [("Commit name", "user.name"), ("Commit email", "user.email")] {
            let origin = git(repo.path, "config", "--show-origin", "--get", field) ?? ""
            let parts = origin.split(separator: "\t", maxSplits: 1).map(String.init)
            let value = parts.count == 2 ? parts[1] : "Not set"
            let file = parts.first.map { $0.hasPrefix("file:") ? tilde(String($0.dropFirst(5))) : $0 } ?? "nowhere"
            let ok: Bool? = field == "user.email" && !expectedEmail.isEmpty
                ? value.caseInsensitiveCompare(expectedEmail) == .orderedSame : nil
            lines.append(Line(label: label, value: value, source: file, ok: ok))
        }

        lines.append(Line(label: "Commit guard", value: guardOn ? "On" : "Off", source: "hook.account-guard", ok: nil))
        return lines
    }
}
