import Foundation
import Testing
@testable import LanyardCore

struct DiagnosisTests {
    @Test func namesTheFileTheEmailComesFromAndJudgesIt() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lanyard-why-\(UUID().uuidString)")
        _ = run("/usr/bin/git", ["init", "-q", dir.path])
        _ = run("/usr/bin/git", ["-C", dir.path, "config", "user.email", "me@example.com"])
        let repo = Repo(path: dir, remote: Remote(host: "github-personal", owner: "o", name: "r"), branch: "main")
        let account = Account(id: "personal", name: "Personal", letter: "P", color: "amber", host: "github-personal")

        let right = Diagnosis.explain(repo, account: account, expectedEmail: "me@example.com", guardOn: true)
        let email = right.first { $0.label == "Commit email" }
        #expect(email?.value == "me@example.com")
        #expect(email?.source.hasSuffix(".git/config") == true)   // set locally in the repo
        #expect(email?.ok == true)
        #expect(right.first { $0.label == "Account" }?.value == "Personal")
        #expect(right.first { $0.label == "Commit guard" }?.value == "On")

        let wrong = Diagnosis.explain(repo, account: account, expectedEmail: "other@example.com", guardOn: false)
        #expect(wrong.first { $0.label == "Commit email" }?.ok == false)
    }

    @Test func aRepoOnNoAccountSaysSo() {
        let repo = Repo(path: URL(fileURLWithPath: "/nonexistent"), remote: Remote(host: "gitlab.com", owner: "o", name: "r"), branch: "")
        let lines = Diagnosis.explain(repo, account: nil, expectedEmail: "", guardOn: false)
        #expect(lines.first { $0.label == "Account" }?.ok == false)
    }
}
