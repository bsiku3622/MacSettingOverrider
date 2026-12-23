import SwiftUI

/// The launchd agent runs this same binary. It has to be told apart before
/// SwiftUI starts, or every boundary would flash a Dock icon and a window.
@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains(RoutineRunner.argument) {
            exit(RoutineRunner.run())
        }
        if CommandLine.arguments.contains(IndicatorAgent.argument) {
            IndicatorAgent.run()
        }
        MacSettingOverriderApp.main()
    }
}

struct MacSettingOverriderApp: App {
    @StateObject private var store = OverrideStore()
    @StateObject private var routineStore = RoutineStore()
    @StateObject private var indicatorStore = IndicatorStore()
    @StateObject private var updates = UpdateManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(routineStore)
                .environmentObject(indicatorStore)
                .frame(minWidth: 520, minHeight: 460)
        }
        .defaultSize(width: 620, height: 660)
        .windowResizability(.contentMinSize)
        // The tab picker leaves too little room for the title at the default width.
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            // A single-window utility: nothing sensible to make with ⌘N.
            CommandGroup(replacing: .newItem) { }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updates.checkForUpdates() }
                    .disabled(!updates.canCheckForUpdates)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(updates)
        }
    }
}

private struct RootView: View {
    private enum Pane: String, CaseIterable, Identifiable {
        case overrides = "Overrides", routines = "Routines", indicator = "Indicator"
        var id: String { rawValue }
    }

    @State private var pane: Pane = .overrides

    var body: some View {
        Group {
            switch pane {
            case .overrides: OverrideListView()
            case .routines:  RoutineListView()
            case .indicator: IndicatorView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $pane) {
                    ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }
}
