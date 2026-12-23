import Foundation

/// The list behind System Settings → Menu Bar, where macOS keeps which apps may
/// show menu bar items.
///
/// It is a binary plist stored as data inside Control Center's preferences: a flat
/// array of alternating keys (`{bundle: {_0: id}}`) and values (`{isAllowed: …}`).
/// It holds every app's entry, so anything unfamiliar makes a write fail rather
/// than replace the list.
enum MenuBarAllowlist {
    private static let domain = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Group Containers/group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter"
    ).path as CFString
    private static let key = "trackedApplications" as CFString

    static var isReadable: Bool { read() != nil }

    /// Nil when the app has no entry or the list cannot be read.
    static func isAllowed(_ bundleID: String) -> Bool? {
        guard let entries = read(), let index = index(of: bundleID, in: entries) else { return nil }
        return (entries[index + 1] as? [String: Any])?["isAllowed"] as? Bool
    }

    @discardableResult
    static func setAllowed(_ allowed: Bool, for bundleID: String) -> Bool {
        guard var entries = read() else { return false }
        if let index = index(of: bundleID, in: entries) {
            guard var value = entries[index + 1] as? [String: Any] else { return false }
            value["isAllowed"] = allowed
            entries[index + 1] = value
        } else {
            let location = ["bundle": ["_0": bundleID]]
            entries += [location, ["isAllowed": allowed, "location": location, "menuItemLocations": [location]]]
        }
        return write(entries)
    }

    /// Drops the entry, which leaves the app allowed.
    @discardableResult
    static func removeEntry(for bundleID: String) -> Bool {
        guard var entries = read() else { return false }
        guard let index = index(of: bundleID, in: entries) else { return true }
        entries.removeSubrange(index...(index + 1))
        return write(entries)
    }

    private static func read() -> [Any]? {
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard let data = CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Data,
              let entries = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Any],
              entries.count.isMultiple(of: 2) else { return nil }
        return entries
    }

    private static func write(_ entries: [Any]) -> Bool {
        guard let data = try? PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
        else { return false }
        CFPreferencesSetValue(key, data as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private static func index(of bundleID: String, in entries: [Any]) -> Int? {
        stride(from: 0, to: entries.count, by: 2).first {
            ((entries[$0] as? [String: Any])?["bundle"] as? [String: Any])?["_0"] as? String == bundleID
        }
    }
}
