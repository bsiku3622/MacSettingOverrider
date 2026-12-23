import Foundation
import notify

/// Hides the menu bar indicator macOS 27.3 added for apps that can control the Mac.
///
/// The app writes down what should be hidden and keeps a launchd agent running
/// while anything is: the icon has to be hidden again whenever macOS creates it, and
/// the pill for every app that is given access later.
enum IndicatorAgent {
    static let argument = "--hide-indicator"
    static let isSupported = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))

    struct Settings: Equatable {
        var hidesPill = false
        var hidesIcon = false
        var isActive: Bool { hidesPill || hidesIcon }
    }

    private static let agent = LaunchAgent(label: "com.jaewonbaek.macsettingoverrider.indicator")
    private static let buildKey = "indicator.agentBuild"
    private static var build: String? { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String }

    static var settings: Settings {
        Settings(hidesPill: UserDefaults.standard.bool(forKey: "indicator.hidesPill"),
                 hidesIcon: UserDefaults.standard.bool(forKey: "indicator.hidesIcon"))
    }

    static func apply(_ new: Settings) throws {
        try agent.remove()
        // Tried here first, so a missing permission shows up in the window.
        if new.hidesPill { try PillHider.hide() } else { try PillHider.restore() }
        if new.hidesIcon {
            guard MenuBarAllowlist.isReadable else { throw DefaultsError.accessDenied }
        } else {
            IconHider.restore()
        }

        UserDefaults.standard.set(new.hidesPill, forKey: "indicator.hidesPill")
        UserDefaults.standard.set(new.hidesIcon, forKey: "indicator.hidesIcon")
        UserDefaults.standard.set(build, forKey: buildKey)
        // The agent reads these from another process as soon as it is loaded.
        UserDefaults.standard.synchronize()
        if new.isActive { try agent.install(argument: argument, options: ["KeepAlive": true]) }
    }

    /// Reinstall the agent if it is missing, or if this copy of the app was updated
    /// and the agent still runs the old version.
    static func repairIfNeeded() throws {
        guard isSupported, settings.isActive else { return }
        let isOurs = agent.program == Bundle.main.executablePath
        let isGone = agent.program.map { !FileManager.default.isExecutableFile(atPath: $0) } ?? true
        let isOutdated = isOurs && UserDefaults.standard.string(forKey: buildKey) != build
        if isGone || isOutdated || !agent.isLoaded { try apply(settings) }
    }

    /// The agent process.
    static func run() -> Never {
        let settings = settings
        if settings.hidesPill {
            try? PillHider.hide()
            var token: Int32 = 0
            notify_register_dispatch("com.apple.TCC.kTCCServiceAccessibility.authorization.changed", &token, .main) { _ in
                try? PillHider.hide()
            }
        }
        let iconHider = IconHider()
        if settings.hidesIcon { iconHider.start() }
        withExtendedLifetime(iconHider) { dispatchMain() }
    }
}
