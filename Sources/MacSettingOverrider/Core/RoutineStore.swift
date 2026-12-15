import Foundation
import SwiftUI

/// Owns the list of routines and keeps the launchd agent in step with it.
@MainActor
final class RoutineStore: ObservableObject {
    @Published private(set) var routines: [Routine] = RoutineStorage.load()
    @Published var lastError: String?

    init() {
        // Deferred: SwiftUI creates the store while updating the view, and waiting
        // on launchctl there would spin the run loop inside that update.
        Task { repairAgent() }
    }

    private func repairAgent() {
        do {
            try RoutineAgent.repairIfNeeded(routines)
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Add the routine, or replace the one with the same id.
    func save(_ routine: Routine) {
        var updated = routines
        if let index = updated.firstIndex(where: { $0.id == routine.id }) {
            updated[index] = routine
        } else {
            updated.append(routine)
        }
        commit(updated)
    }

    func setEnabled(_ routine: Routine, _ enabled: Bool) {
        guard let index = routines.firstIndex(where: { $0.id == routine.id }),
              routines[index].isEnabled != enabled else { return }
        var updated = routines
        updated[index].isEnabled = enabled
        commit(updated)
    }

    func remove(_ routine: Routine) {
        commit(routines.filter { $0.id != routine.id })
    }

    /// An edit takes effect right away, but only where it changes whether now is
    /// inside a window: adding a night routine at noon leaves the screen alone,
    /// and switching one off at midnight brings colour back.
    private func commit(_ updated: [Routine]) {
        let now = Date()
        do {
            for action in RoutineAction.allCases {
                let isOn = updated.isActive(action, at: now)
                if isOn != routines.isActive(action, at: now) {
                    try action.apply(isOn)
                }
            }
        } catch {
            lastError = error.localizedDescription
            return
        }

        routines = updated
        RoutineStorage.save(updated)
        RoutineStorage.handledUntil = now
        // The agent reads this from another process as soon as it is loaded.
        UserDefaults.standard.synchronize()

        do {
            try RoutineAgent.sync(updated)
        } catch {
            lastError = error.localizedDescription
        }
    }
}
