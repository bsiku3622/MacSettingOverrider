import Foundation

/// The per-user LaunchAgent that fires routines while the app is closed.
///
/// launchd rather than a timer in the app: it starts this binary at each boundary
/// whether or not a window is open, and runs a boundary missed during sleep as
/// soon as the Mac wakes. `RunAtLoad` covers one missed while powered off.
enum RoutineAgent {
    private static let agent = LaunchAgent(label: "com.jaewonbaek.macsettingoverrider.routines")

    /// Install, update, or remove the agent so it matches `routines`.
    static func sync(_ routines: [Routine]) throws {
        let enabled = routines.filter(\.isEnabled)
        guard !enabled.isEmpty else { return try agent.remove() }

        let times = Set(enabled.flatMap { [$0.start, $0.end] })
            .sorted { $0.minutesFromMidnight < $1.minutesFromMidnight }
        do {
            try agent.install(argument: RoutineRunner.argument, options: [
                "StartCalendarInterval": times.map { ["Hour": $0.hour, "Minute": $0.minute] }
            ])
        } catch let error as LaunchAgentError {
            throw LaunchAgentError(message: "Could not schedule the routine: \(error.message)")
        }
    }

    /// Reinstall only if the agent is missing or points at a binary that is gone,
    /// so opening a second copy of the app does not take the schedule over.
    static func repairIfNeeded(_ routines: [Routine]) throws {
        guard routines.contains(where: \.isEnabled) else { return }
        if let program = agent.program, FileManager.default.isExecutableFile(atPath: program), agent.isLoaded { return }
        try sync(routines)
    }
}
