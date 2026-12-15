import Foundation

struct RoutineAgentError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// The per-user LaunchAgent that fires routines while the app is closed.
///
/// launchd rather than a timer in the app: it starts this binary at each boundary
/// whether or not a window is open, and runs a boundary missed during sleep as
/// soon as the Mac wakes. `RunAtLoad` covers one missed while powered off.
enum RoutineAgent {
    private static let label = "com.jaewonbaek.macsettingoverrider.routines"
    private static let domain = "gui/\(getuid())"
    private static let plistURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/\(label).plist")

    /// Install, update, or remove the agent so it matches `routines`.
    static func sync(_ routines: [Routine]) throws {
        let enabled = routines.filter(\.isEnabled)

        if isLoaded {
            launchctl(["bootout", "\(domain)/\(label)"])
        }
        guard !enabled.isEmpty else {
            if FileManager.default.fileExists(atPath: plistURL.path) {
                try FileManager.default.removeItem(at: plistURL)
            }
            return
        }

        guard let executable = Bundle.main.executablePath else { return }
        let times = Set(enabled.flatMap { [$0.start, $0.end] })
            .sorted { $0.minutesFromMidnight < $1.minutesFromMidnight }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable, RoutineRunner.argument],
            "StartCalendarInterval": times.map { ["Hour": $0.hour, "Minute": $0.minute] },
            "RunAtLoad": true,
            // Groups the agent under this app in System Settings → Login Items.
            "AssociatedBundleIdentifiers": Bundle.main.bundleIdentifier ?? label,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try FileManager.default.createDirectory(
            at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: plistURL, options: .atomic)

        let result = launchctl(["bootstrap", domain, plistURL.path])
        guard result.status == 0 else {
            throw RoutineAgentError(message: "Could not schedule the routine: \(result.error)")
        }
    }

    /// Reinstall only if the agent is missing or points at a binary that is gone,
    /// so opening a second copy of the app does not take the schedule over.
    static func repairIfNeeded(_ routines: [Routine]) throws {
        guard routines.contains(where: \.isEnabled) else { return }
        let plist = NSDictionary(contentsOf: plistURL)
        let program = (plist?["ProgramArguments"] as? [String])?.first
        if let program, FileManager.default.isExecutableFile(atPath: program), isLoaded { return }
        try sync(routines)
    }

    private static var isLoaded: Bool {
        launchctl(["print", "\(domain)/\(label)"]).status == 0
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
