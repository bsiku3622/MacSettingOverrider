import Foundation
import SwiftUI

/// Owns the list of managed overrides and keeps it in step with what is actually
/// written to disk.
///
/// The store is the source of truth for *what you asked for*; `defaults` is the
/// source of truth for *what is in effect*. Disabling an override deletes the key
/// but keeps the row, so the value survives a round trip through off and on.
@MainActor
final class OverrideStore: ObservableObject {
    @Published private(set) var overrides: [Override] = []
    @Published private(set) var installedApps: [InstalledApp] = []
    @Published var lastError: String?

    private let storageKey = "overrides"

    init() {
        load()
        Task { await refreshApps() }
    }

    // MARK: - Persistence

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([Override].self, from: data) else { return }
        overrides = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(overrides) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    // MARK: - Installed apps

    func refreshApps() async {
        let scanned = await Task.detached(priority: .userInitiated) { AppScanner.scan() }.value
        installedApps = scanned
    }

    // MARK: - Mutations

    func add(app: InstalledApp, key: String, value: DefaultsValue) {
        let trimmedKey = key.trimmingCharacters(in: .whitespaces)
        guard !trimmedKey.isEmpty else { return }

        if let existing = overrides.first(where: { $0.bundleID == app.bundleID && $0.key == trimmedKey }) {
            lastError = "\(app.name) already has an override for \(existing.key)."
            return
        }

        // Record the fallback before shadowing it — once the app-domain key
        // exists, the global value is no longer what the app sees.
        let global = DefaultsService.readGlobal(key: trimmedKey)

        do {
            try DefaultsService.write(domain: app.bundleID, key: trimmedKey, value: value)
        } catch {
            lastError = error.localizedDescription
            return
        }

        overrides.append(Override(
            appName: app.name,
            bundleID: app.bundleID,
            key: trimmedKey,
            value: value,
            isEnabled: true,
            globalValueAtCreation: global
        ))
        save()
    }

    func setEnabled(_ override: Override, _ enabled: Bool) {
        guard let index = overrides.firstIndex(where: { $0.id == override.id }) else { return }
        // SwiftUI can drive a Toggle's binding more than once per interaction;
        // re-running the write or delete is pointless and, for delete, looks like
        // a failure the second time around.
        guard overrides[index].isEnabled != enabled else { return }
        do {
            if enabled {
                try DefaultsService.write(domain: override.bundleID, key: override.key, value: override.value)
            } else {
                try DefaultsService.delete(domain: override.bundleID, key: override.key)
            }
        } catch {
            lastError = error.localizedDescription
            return
        }
        overrides[index].isEnabled = enabled
        save()
    }

    func remove(_ override: Override) {
        do {
            try DefaultsService.delete(domain: override.bundleID, key: override.key)
        } catch {
            lastError = error.localizedDescription
            return
        }
        overrides.removeAll { $0.id == override.id }
        save()
    }

    // MARK: - Reconciliation

    /// What the key actually holds in the target domain right now. Compared
    /// against the stored value in the list so edits made in Terminal — or a
    /// target app that overwrote its own key — are visible rather than silent.
    func appliedValue(for override: Override) -> String? {
        DefaultsService.read(domain: override.bundleID, key: override.key)
    }

    func isOutOfSync(_ override: Override) -> Bool {
        let actual = appliedValue(for: override)
        if override.isEnabled {
            guard let actual else { return true }
            // `defaults read` prints booleans as 0/1.
            switch override.value {
            case .bool(let v): return actual != (v ? "1" : "0")
            default:           return actual != override.value.display
            }
        } else {
            return actual != nil
        }
    }
}
