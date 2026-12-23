import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var updates: UpdateManager

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $updates.checksAutomatically)
                Toggle("Download and install updates automatically", isOn: $updates.installsAutomatically)
                    .disabled(!updates.checksAutomatically)
                LabeledContent("Version", value: version)
                LabeledContent("Last checked") {
                    if let date = updates.lastCheck {
                        Text(date, format: .dateTime)
                    } else {
                        Text("Never")
                    }
                }
                Button("Check Now") { updates.checkForUpdates() }
                    .disabled(!updates.canCheckForUpdates)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
