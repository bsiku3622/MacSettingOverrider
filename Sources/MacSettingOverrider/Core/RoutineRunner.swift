import Foundation

/// Storage shared by the app and the launchd agent. Both run from the same
/// bundle, so `UserDefaults.standard` is the same domain in either process.
enum RoutineStorage {
    private static let routinesKey = "routines"
    private static let handledKey = "routinesHandledUntil"

    static func load() -> [Routine] {
        guard let data = UserDefaults.standard.data(forKey: routinesKey),
              let decoded = try? JSONDecoder().decode([Routine].self, from: data) else { return [] }
        return decoded
    }

    static func save(_ routines: [Routine]) {
        guard let data = try? JSONEncoder().encode(routines) else { return }
        UserDefaults.standard.set(data, forKey: routinesKey)
    }

    /// Boundaries up to this moment have been acted on.
    static var handledUntil: Date {
        get { UserDefaults.standard.object(forKey: handledKey) as? Date ?? .distantPast }
        set { UserDefaults.standard.set(newValue, forKey: handledKey) }
    }
}

/// What the launchd agent runs.
enum RoutineRunner {
    static let argument = "--run-routines"

    /// Apply each action whose latest boundary has not been handled yet.
    ///
    /// Acting on boundaries rather than enforcing the current state is what lets
    /// you switch grayscale by hand mid-window and have it stay that way until the
    /// next boundary. It also covers a boundary missed while the Mac slept or was
    /// off: the next run sees it as unhandled and applies whatever is right by then.
    static func run(now: Date = Date()) -> Int32 {
        let routines = RoutineStorage.load()
        let handled = RoutineStorage.handledUntil
        var failed = false

        for action in RoutineAction.allCases {
            guard let boundary = routines.lastBoundary(for: action, before: now),
                  boundary > handled else { continue }
            let isOn = routines.isActive(action, at: now)
            do {
                try action.apply(isOn)
                NSLog("Routine: %@ %@", action.rawValue, isOn ? "on" : "off")
            } catch {
                NSLog("Routine: %@ failed: %@", action.rawValue, error.localizedDescription)
                failed = true
            }
        }

        guard !failed else { return 1 }
        RoutineStorage.handledUntil = now
        // The process exits right after this; don't leave the write in flight.
        UserDefaults.standard.synchronize()
        return 0
    }
}
