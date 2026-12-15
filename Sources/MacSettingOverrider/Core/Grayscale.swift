import Foundation

struct GrayscaleError: LocalizedError {
    var errorDescription: String? {
        "This version of macOS no longer exposes the grayscale switch the app relies on."
    }
}

/// The Color Filters → Grayscale switch from System Settings → Accessibility.
///
/// There is no public API for it. `CGDisplayForceToGray`, the one usually quoted,
/// is a separate path: it reads off while the Settings switch is on.
/// `UAGrayscaleSetEnabled` drives the switch itself, so the app and Settings always
/// agree. It is looked up at run time so a macOS that drops it yields an error
/// instead of a crash.
enum Grayscale {
    private typealias Setter = @convention(c) (Bool) -> Void
    private typealias Getter = @convention(c) () -> Bool

    private static let framework = dlopen(
        "/System/Library/PrivateFrameworks/UniversalAccess.framework/UniversalAccess", RTLD_NOW)

    private static func symbol<T>(_ name: String, as type: T.Type) throws -> T {
        guard let framework, let address = dlsym(framework, name) else { throw GrayscaleError() }
        return unsafeBitCast(address, to: type)
    }

    static func isEnabled() throws -> Bool {
        try symbol("UAGrayscaleIsEnabled", as: Getter.self)()
    }

    static func setEnabled(_ isOn: Bool) throws {
        let set = try symbol("UAGrayscaleSetEnabled", as: Setter.self)
        guard try isEnabled() != isOn else { return }
        set(isOn)
    }
}
