import Foundation
import Testing
@testable import LanyardCore

/// Real throwaway repos: a bare "remote" and a clone with local commits.
struct CommitsTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-commits-\(UUID().uuidString)")
    var repo: URL { root.appendingPathComponent("work") }

    func sh(_ args: String..., in dir: URL? = nil, email: String = "me@example.com") {
        let r = run("/usr/bin/git", (dir.map { ["-C", $0.path] } ?? []) + ["-c", "user.name=Me", "-c", "user.email=\(email)",
                    "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"] + args)
        precondition(r.status == 0, "git \(args) failed: \(r.err)")
    }

    func commit(_ message: String, as email: String) {
        let file = repo.appendingPathComponent(message)
        try? message.write(to: file, atomically: true, encoding: .utf8)
        sh("add", ".", in: repo)
        sh("commit", "-q", "-m", message, in: repo, email: email)
    }

    func authors() -> [String] {
        (git(repo, "log", "--format=%ae") ?? "").split(separator: "\n").map(String.init)
    }

    init() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        sh("init", "-q", "--bare", "-b", "main", root.appendingPathComponent("remote.git").path)
        sh("clone", "-q", root.appendingPathComponent("remote.git").path, repo.path)
        sh("checkout", "-q", "-b", "main", in: repo)
    }

    @Test func findsOnlyUnpushedCommitsByAnotherAccount() {
        commit("pushed", as: "work@acme.test")
        sh("push", "-q", "origin", "main", in: repo)
        commit("mine", as: "me@example.com")
        commit("oops", as: "Work@Acme.test")
        let wrong = Commits.wrongAuthor(at: repo, expected: "me@example.com", others: ["work@acme.test"])
        #expect(wrong.count == 1)                       // the pushed one is left alone
        #expect(wrong.first?.email == "work@acme.test")
    }

    @Test func fixRewritesTheWrongCommitsAndKeepsTheRest() throws {
        commit("pushed", as: "work@acme.test")
        sh("push", "-q", "origin", "main", in: repo)
        commit("a", as: "work@acme.test")
        commit("b", as: "me@example.com")
        try "dirty".write(to: repo.appendingPathComponent("uncommitted"), atomically: true, encoding: .utf8)
        let wrong = Commits.wrongAuthor(at: repo, expected: "me@example.com", others: ["work@acme.test"])
        try Commits.fixAuthor(at: repo, wrong: wrong, name: "Me", email: "me@example.com")
        #expect(authors() == ["me@example.com", "me@example.com", "work@acme.test"])  // the pushed commit is untouched
        #expect(FileManager.default.fileExists(atPath: repo.appendingPathComponent("uncommitted").path))
        #expect(Commits.wrongAuthor(at: repo, expected: "me@example.com", others: ["work@acme.test"]).isEmpty)
    }

    @Test func fixWorksWhenNothingWasEverPushed() throws {
        commit("first", as: "work@acme.test")
        commit("second", as: "work@acme.test")
        let wrong = Commits.wrongAuthor(at: repo, expected: "me@example.com", others: ["work@acme.test"])
        #expect(wrong.count == 2)
        try Commits.fixAuthor(at: repo, wrong: wrong, name: "Me", email: "me@example.com")
        #expect(authors() == ["me@example.com", "me@example.com"])
    }

    @Test func refusesOnADetachedHead() {
        commit("a", as: "work@acme.test")
        commit("b", as: "work@acme.test")
        sh("checkout", "-q", "HEAD~1", in: repo)
        let wrong = Commits.wrongAuthor(at: repo, expected: "me@example.com", others: ["work@acme.test"])
        #expect(throws: Commits.Failure.self) {
            try Commits.fixAuthor(at: repo, wrong: wrong, name: "Me", email: "me@example.com")
        }
    }
}
