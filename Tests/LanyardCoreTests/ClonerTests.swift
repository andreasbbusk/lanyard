import Foundation
import Testing
@testable import LanyardCore

struct ClonerTests {
    @Test(arguments: [
        "https://github.com/acme/api", "https://github.com/acme/api.git", "git@github.com:acme/api.git",
        "git@github-personal:acme/api.git", "github.com/acme/api", "acme/api", "  acme/api  ",
        "https://github.com/acme/api/tree/main",
    ])
    func readsOwnerAndName(input: String) {
        #expect(Cloner.parse(input) == Cloner.Target(owner: "acme", name: "api"))
    }

    @Test(arguments: ["", "acme", "/api", "acme/", "a b/c", "https://gitlab.com/x"])
    func rejects(input: String) {
        #expect(Cloner.parse(input) == nil)
    }

    @Test func clonesIntoTheFolderAndRefusesAnExistingOne() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-clone-\(UUID().uuidString)")
        let source = root.appendingPathComponent("source.git")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        _ = run("/usr/bin/git", ["init", "-q", "--bare", source.path])
        let made = try await Cloner.clone(url: source.path, name: "api", into: root, accountName: "Work")
        #expect(FileManager.default.fileExists(atPath: made.appendingPathComponent(".git").path))
        await #expect(throws: Cloner.Failure.self) {
            try await Cloner.clone(url: source.path, name: "api", into: root, accountName: "Work")
        }
    }

    @Test func aMissingRepoSaysSoAndLeavesNoFolder() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-clone-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        await #expect(throws: Cloner.Failure.self) {
            try await Cloner.clone(url: root.appendingPathComponent("nope.git").path, name: "x", into: root, accountName: "Work")
        }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("x").path))
    }
}
