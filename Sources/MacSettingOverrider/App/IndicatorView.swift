import SwiftUI

@MainActor
final class IndicatorStore: ObservableObject {
    @Published private(set) var settings = IndicatorAgent.settings
    @Published var lastError: DefaultsError?

    init() {
        // Deferred for the same reason as in RoutineStore.
        Task {
            do { try IndicatorAgent.repairIfNeeded() } catch { report(error) }
        }
    }

    func update(_ change: (inout IndicatorAgent.Settings) -> Void) {
        var new = settings
        change(&new)
        guard new != settings else { return }
        lastError = nil
        do { try IndicatorAgent.apply(new) } catch {
            // Applying stops the agent first, so bring back what was running.
            try? IndicatorAgent.apply(settings)
            report(error)
        }
        settings = IndicatorAgent.settings
    }

    private func report(_ error: Error) {
        lastError = error as? DefaultsError ?? DefaultsError(message: error.localizedDescription)
    }
}

struct IndicatorView: View {
    @EnvironmentObject private var store: IndicatorStore

    var body: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.hidesPill)) {
                    Text("Hide the pill")
                    Text("The blue pill that counts the apps using their access. Covers every app that has access now or gets it later.")
                }
                Toggle(isOn: binding(\.hidesIcon)) {
                    Text("Hide the icon")
                    Text("The small icon macOS shows once the pill is hidden. It can appear for a moment before it goes away.")
                }
            } header: {
                Text("System & App Protection Override")
            } footer: {
                Text("""
                    This indicator tells you when an app reads your screen contents or controls your Mac. With both \
                    hidden, nothing in the menu bar warns you, including about an app you did not expect. The list \
                    of apps with access stays in System Settings → Privacy & Security.
                    """)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .disabled(!IndicatorAgent.isSupported)

            if !IndicatorAgent.isSupported {
                Text("macOS 27.3 added this indicator. There is nothing to hide on this version.")
                    .foregroundStyle(.secondary)
            }
            if let error = store.lastError {
                Section {
                    Label(error.message, systemImage: "exclamationmark.triangle")
                    if error.isAccessDenied {
                        Link("Open Full Disk Access settings", destination: DefaultsError.fullDiskAccessURL)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func binding(_ path: WritableKeyPath<IndicatorAgent.Settings, Bool>) -> Binding<Bool> {
        Binding(get: { store.settings[keyPath: path] },
                set: { value in store.update { $0[keyPath: path] = value } })
    }
}
