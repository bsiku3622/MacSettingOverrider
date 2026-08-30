import SwiftUI

@main
struct MacSettingOverriderApp: App {
    @StateObject private var store = OverrideStore()

    var body: some Scene {
        WindowGroup {
            OverrideListView()
                .environmentObject(store)
                .frame(minWidth: 520, minHeight: 460)
        }
        .defaultSize(width: 620, height: 660)
        .windowResizability(.contentMinSize)
        .commands {
            // A single-window utility: nothing sensible to make with ⌘N.
            CommandGroup(replacing: .newItem) { }
        }
    }
}
