import Foundation

/// Runs `/usr/bin/git` and returns trimmed stdout, or nil when git fails.
@discardableResult
func git(_ dir: URL?, _ args: String...) -> String? { git(dir, args) }

@discardableResult
func git(_ dir: URL?, _ args: [String]) -> String? {
    let result = run("/usr/bin/git", (dir.map { ["-C", $0.path] } ?? []) + args)
    return result.status == 0 ? result.out : nil
}

/// Runs a tool and returns its exit status, stdout and stderr, trimmed.
func run(_ tool: String, _ args: [String]) -> (status: Int32, out: String, err: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    let out = Pipe(), err = Pipe()
    p.standardOutput = out
    p.standardError = err
    do { try p.run() } catch { return (-1, "", error.localizedDescription) }
    let o = out.fileHandleForReading.readDataToEndOfFile()
    let e = err.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    func text(_ d: Data) -> String { String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
    return (p.terminationStatus, text(o), text(e))
}
