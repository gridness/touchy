import Foundation
import Testing
@testable import TouchyCore

@Suite("ShellCompletion")
struct ShellCompletionTests {
    @Test("Every supported shell generates a non-empty completion script covering commands, edges, actions, and config keys")
    func scriptsCoverCLISurface() {
        for shell in ShellCompletion.allCases {
            let script = shell.script
            #expect(!script.isEmpty)

            for cmd in ShellCompletion.commands {
                #expect(script.contains(cmd.name), "Missing command '\(cmd.name)' in \(shell.rawValue) completion")
            }
            for sub in ShellCompletion.configSubcommands {
                #expect(script.contains(sub.name), "Missing config subcommand '\(sub.name)' in \(shell.rawValue) completion")
            }
            for edge in TrackpadEdge.allCases {
                #expect(script.contains(edge.rawValue), "Missing edge '\(edge.rawValue)' in \(shell.rawValue) completion")
            }
            for action in ActionID.builtIn {
                #expect(script.contains(action.rawValue), "Missing action '\(action.rawValue)' in \(shell.rawValue) completion")
            }
            for key in ShellCompletion.configKeys {
                #expect(script.contains(key.key), "Missing config key '\(key.key)' in \(shell.rawValue) completion")
            }
            for targetShell in ShellCompletion.allCases {
                #expect(script.contains(targetShell.rawValue), "Missing shell '\(targetShell.rawValue)' in \(shell.rawValue) completion")
            }
        }
    }

    @Test("Generated completion scripts have valid shell framing and syntax")
    func shellFramingAndSyntax() throws {
        let bash = ShellCompletion.bash.script
        #expect(bash.contains("_touchy()"))
        #expect(bash.hasSuffix("complete -F _touchy touchy"))
        try assertShellSyntax(interpreter: "/bin/bash", script: bash)

        let zsh = ShellCompletion.zsh.script
        #expect(zsh.hasPrefix("#compdef touchy\n"))
        #expect(zsh.contains("_touchy \"$@\""))
        try assertShellSyntax(interpreter: "/bin/zsh", script: zsh)

        let fish = ShellCompletion.fish.script
        #expect(fish.contains("complete -c touchy -f"))
        #expect(fish.contains("function __touchy_after"))
    }

    @Test("Bundle completion filenames match Homebrew cask conventions")
    func completionFilenames() {
        #expect(ShellCompletion.bash.filename == "touchy.bash")
        #expect(ShellCompletion.zsh.filename == "_touchy")
        #expect(ShellCompletion.fish.filename == "touchy.fish")
    }

    private func assertShellSyntax(interpreter: String, script: String) throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("touchy-completion-\(UUID().uuidString)")
        try Data((script + "\n").utf8).write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: interpreter)
        proc.arguments = ["-n", tmp.path]
        let stderrPipe = Pipe()
        proc.standardError = stderrPipe
        try proc.run()
        proc.waitUntilExit()

        let stderrText = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        #expect(proc.terminationStatus == 0, "\(interpreter) -n failed: \(stderrText)")
    }
}
