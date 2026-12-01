import Foundation

/// One GitHub identity: the SSH host its repos are reached through, and who commits in them.
///
/// Stored in global git config: the ids in order under `lanyard.account`, the fields under
/// `lanyard-account.<id>.*`. The default account uses plain `github.com` and the global identity.
public struct Account: Identifiable, Hashable, Sendable {
    public static let defaultHost = "github.com"

    /// Lowercase letters, digits and dashes; also the git config subsection.
    public let id: String
    public var name: String
    /// One character shown as the account's LED letter.
    public var letter: String
    /// An LED colour name the app understands, e.g. `amber`.
    public var color: String
    /// The SSH host alias in remotes, e.g. `github-personal`. `github.com` for the default account.
    public var host: String
    /// GitHub users and organisations whose repos belong on this account. Used for the owner warning.
    public var owners: [String]
    /// The file with this account's `user.name` and `user.email`. nil means the global identity.
    public var identityFile: String?
    /// The private key the host alias uses, when Lanyard made it.
    public var keyFile: String?

    public init(id: String, name: String, letter: String, color: String, host: String,
                owners: [String] = [], identityFile: String? = nil, keyFile: String? = nil) {
        self.id = id; self.name = name; self.letter = letter; self.color = color; self.host = host
        self.owners = owners; self.identityFile = identityFile; self.keyFile = keyFile
    }

    public var isDefault: Bool { host == Self.defaultHost }

    public func owns(_ owner: String) -> Bool {
        owners.contains { $0.caseInsensitiveCompare(owner) == .orderedSame }
    }

    /// `Acme Studio` → `acme-studio`.
    public static func slug(_ name: String) -> String {
        let allowed = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return String(allowed).split(separator: "-").joined(separator: "-")
    }
}
