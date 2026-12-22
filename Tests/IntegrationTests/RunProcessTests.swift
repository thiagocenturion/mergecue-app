import Foundation
import Testing

/// The helper every scenario test runs its processes with: it must never leave the suite waiting.
@Suite struct RunProcessTests {
    private let shell = URL(filePath: "/bin/sh")

    @Test("Captures all output and the status")
    func output() async throws {
        let result = try await runProcess(shell, ["-c", "i=0; while [ $i -lt 3000 ]; do echo line$i; i=$((i+1)); done; echo oops >&2; exit 3"], environment: [:])
        #expect(result.stdout.hasSuffix("line2999\n") && result.stdout.split(separator: "\n").count == 3000)
        #expect(result.stderr == "oops\n" && result.status == 3 && !result.timedOut)
    }

    @Test("A grandchild that keeps the pipes open doesn't hold it")
    func grandchild() async throws {
        let start = Date()
        let result = try await runProcess(shell, ["-c", "sleep 60 & echo done"], environment: ["PATH": "/bin:/usr/bin"])
        #expect(result.stdout == "done\n" && Date().timeIntervalSince(start) < 45, "it must not wait for the grandchild")
    }

    @Test("A process that ignores the polite stop is ended at the timeout")
    func stubborn() async throws {
        let result = try await runProcess(shell, ["-c", "trap '' TERM; while :; do sleep 0.2; done"], environment: ["PATH": "/bin:/usr/bin"], timeout: 0.5)
        #expect(result.timedOut)
    }
}
