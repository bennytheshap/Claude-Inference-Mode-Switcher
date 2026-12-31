import AppKit

/// Quits and opens Claude Desktop.
@MainActor
struct ClaudeApp {
    var bundleIdentifier = "com.anthropic.claudefordesktop"

    struct NotFoundError: LocalizedError {
        var errorDescription: String? { "Claude Desktop couldn't be found on this Mac." }
    }

    private var instances: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
    }

    var isRunning: Bool { !instances.isEmpty }

    /// Asks Claude to quit and waits for it to exit. Returns false if it's still running at the timeout.
    func quit(timeout: Duration = .seconds(30)) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        instances.forEach { $0.terminate() }
        while isRunning {
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return true
    }

    func open() async throws {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            throw NotFoundError()
        }
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}
