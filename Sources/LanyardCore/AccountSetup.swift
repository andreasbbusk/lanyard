import Foundation

/// Sets up a new account end to end: an SSH key, a host alias for it, GitHub's host key,
/// a commit identity and the account itself. Each step keeps what already exists.
public enum AccountSetup {
    /// GitHub's published ed25519 host key fingerprint.
    static let githubFingerprint = "SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU"

    public struct Created: Sendable {
        public let account: Account
        /// The public key to paste into GitHub.
        public let publicKey: String
    }

    public struct Failure: Error, LocalizedError {
        public let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    /// - Parameter trustGitHub: adds github.com to `known_hosts` after checking its fingerprint. Tests skip it.
    @MainActor
    public static func create(name: String, owner: String, commitName: String, email: String, color: String,
                              in config: Config, trustGitHub: Bool = true) throws -> Created {
        let base = Account.slug(name)
        guard !base.isEmpty else { throw Failure("Give the account a name with letters or digits.") }
        var id = base, n = 2
        while config.account(id: id) != nil { id = "\(base)-\(n)"; n += 1 }

        let ssh = config.home + "/.ssh"
        let host = "github-\(id)"
        let key = ssh + "/id_ed25519_\(id)"
        try FileManager.default.createDirectory(atPath: ssh, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])

        if !FileManager.default.fileExists(atPath: key) {
            let r = run("/usr/bin/ssh-keygen", ["-q", "-t", "ed25519", "-C", email, "-N", "", "-f", key])
            guard r.status == 0 else { throw Failure("Couldn't create the SSH key: \(r.err)") }
        }
        try addHostAlias(host, key: key, sshDir: ssh)
        if trustGitHub { try trustGitHubHostKey(sshDir: ssh) }

        let account = Account(id: id, name: name.trimmingCharacters(in: .whitespaces),
                              letter: String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased(),
                              color: color, host: host,
                              owners: owner.isEmpty ? [] : [owner.trimmingCharacters(in: .whitespaces)],
                              identityFile: config.identityPath(for: id), keyFile: key)
        config.save(account)
        config.setIdentity(account, name: commitName, email: email)

        let publicKey = (try? String(contentsOfFile: key + ".pub", encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return Created(account: config.account(id: id) ?? account, publicKey: publicKey)
    }

    /// Appends `Host <host>` to `~/.ssh/config` unless it's already there.
    static func addHostAlias(_ host: String, key: String, sshDir: String) throws {
        let path = sshDir + "/config"
        let existing = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        let declared = existing.split(separator: "\n").contains {
            let words = $0.split(whereSeparator: \.isWhitespace)
            return words.first?.lowercased() == "host" && words.dropFirst().contains { $0 == host }
        }
        guard !declared else { return }
        let block = """

        # Added by Lanyard. Remotes like git@\(host):owner/repo.git use this key.
        Host \(host)
          HostName github.com
          User git
          IdentityFile \(key)
          IdentitiesOnly yes
          AddKeysToAgent yes
          UseKeychain yes

        """
        guard let data = (existing + block).data(using: .utf8),
              FileManager.default.createFile(atPath: path, contents: data, attributes: [.posixPermissions: 0o600])
        else { throw Failure("Couldn't write ~/.ssh/config.") }
    }

    /// Adds github.com to `known_hosts` after checking the key against GitHub's published fingerprint.
    static func trustGitHubHostKey(sshDir: String) throws {
        let knownHosts = sshDir + "/known_hosts"
        if run("/usr/bin/ssh-keygen", ["-F", "github.com", "-f", knownHosts]).status == 0 { return }
        let scan = run("/usr/bin/ssh-keyscan", ["-t", "ed25519", "github.com"])
        guard scan.status == 0, !scan.out.isEmpty else { throw Failure("Couldn't reach github.com to check its host key.") }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-hostkey-\(UUID().uuidString)").path
        try scan.out.write(toFile: tmp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: tmp) }
        guard run("/usr/bin/ssh-keygen", ["-lf", tmp]).out.contains(githubFingerprint) else {
            throw Failure("github.com's host key doesn't match GitHub's published fingerprint. Nothing was trusted.")
        }
        let handle = FileHandle(forWritingAtPath: knownHosts)
        if let handle {
            handle.seekToEndOfFile()
            handle.write(Data((scan.out + "\n").utf8))
            try handle.close()
        } else {
            FileManager.default.createFile(atPath: knownHosts, contents: Data((scan.out + "\n").utf8),
                                           attributes: [.posixPermissions: 0o644])
        }
    }
}
