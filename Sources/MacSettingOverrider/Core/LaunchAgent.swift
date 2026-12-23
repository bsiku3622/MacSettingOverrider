import Foundation

struct LaunchAgentError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// One per-user launchd job that runs this app's own binary with an argument.
struct LaunchAgent {
    let label: String

    private static let domain = "gui/\(getuid())"
    private var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    var isLoaded: Bool {
        Self.launchctl(["print", "\(Self.domain)/\(label)"]).status == 0
    }

    /// The binary the installed job runs, or nil when none is installed.
    var program: String? {
        (NSDictionary(contentsOf: plistURL)?["ProgramArguments"] as? [String])?.first
    }

    /// Replaces any earlier version of the job. `options` are launchd.plist keys.
    func install(argument: String, options: [String: Any]) throws {
        guard let executable = Bundle.main.executablePath else { return }
        unload()
        var plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable, argument],
            "RunAtLoad": true,
            // Groups the agent under this app in System Settings → Login Items.
            "AssociatedBundleIdentifiers": Bundle.main.bundleIdentifier ?? label,
        ]
        plist.merge(options) { $1 }
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try FileManager.default.createDirectory(
            at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: plistURL, options: .atomic)

        let result = Self.launchctl(["bootstrap", Self.domain, plistURL.path])
        guard result.status == 0 else { throw LaunchAgentError(message: result.error) }
    }

    func remove() throws {
        unload()
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }
    }

    /// `bootout` can return before the job is gone, and bootstrapping the same
    /// label again fails until it is.
    private func unload() {
        guard isLoaded else { return }
        Self.launchctl(["bootout", "\(Self.domain)/\(label)"])
        for _ in 0..<20 where isLoaded { usleep(100_000) }
    }

    @discardableResult
    private static func launchctl(_ arguments: [String]) -> (status: Int32, error: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        let err = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = err
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus,
                String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
