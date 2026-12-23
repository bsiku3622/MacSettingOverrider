import Foundation
import SQLite3
import notify

/// Hides the numbered "System & App Protection Override" pill.
///
/// macOS has a Live Activity switch per app for it, in System Settings → Privacy &
/// Security. Those switches live in one list of hidden apps; this puts every app
/// that has the access on it, and later takes off only the ones it added.
enum PillHider {
    private static let domain = "com.apple.universalaccess" as CFString
    private static let key = "APIUsageLiveActivityHiddenClients" as CFString
    private static let changed = "com.apple.accessibility.api-usage.live-activity-hidden-clients.changed"
    private static let addedKey = "indicator.addedClients"

    static func hide() throws {
        guard let clients = clientsWithAccess() else { throw DefaultsError.accessDenied }
        let hidden = read()
        let missing = clients.filter { !hidden.contains($0) }
        guard !missing.isEmpty else { return }

        // Recorded first: if this stops halfway, turning it off still undoes it.
        let added = UserDefaults.standard.stringArray(forKey: addedKey) ?? []
        UserDefaults.standard.set(added + missing.filter { !added.contains($0) }, forKey: addedKey)
        try write(hidden + missing)
    }

    static func restore() throws {
        let added = UserDefaults.standard.stringArray(forKey: addedKey) ?? []
        guard !added.isEmpty else { return }
        try write(read().filter { !added.contains($0) })
        UserDefaults.standard.removeObject(forKey: addedKey)
    }

    private static func read() -> [String] {
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
    }

    private static func write(_ clients: [String]) throws {
        CFPreferencesSetValue(key, clients as CFArray, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        // A refused write still looks fine from here until it is read back.
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
              Set(read()) == Set(clients) else { throw DefaultsError.accessDenied }
        // The indicator only rereads the list when told to.
        notify_post(changed)
    }

    /// Bundle IDs allowed to control the Mac or watch its input, from the privacy
    /// database. Nil without Full Disk Access.
    private static func clientsWithAccess() -> [String]? {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        guard sqlite3_open_v2("/Library/Application Support/com.apple.TCC/TCC.db", &database,
                              SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        let query = """
            SELECT DISTINCT client FROM access WHERE client_type = 0 AND auth_value = 2 AND service IN
            ('kTCCServiceAccessibility', 'kTCCServicePostEvent', 'kTCCServiceListenEvent') ORDER BY client
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else { return nil }
        var clients: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let text = sqlite3_column_text(statement, 0) { clients.append(String(cString: text)) }
        }
        return clients
    }
}
