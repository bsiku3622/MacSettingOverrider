import Foundation

struct DefaultsError: LocalizedError {
    let message: String
    /// macOS refused access to the target's container, as opposed to the command
    /// itself failing. The user can fix this one in System Settings.
    var isAccessDenied = false
    var errorDescription: String? { message }

    static let accessDenied = DefaultsError(
        message: "macOS blocked access to these settings. Turn on Full Disk Access for MacSettingOverrider, then reopen it.",
        isAccessDenied: true)
    static let fullDiskAccessURL = URL(
        string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles")!
}

/// What a read found. `defaults read` reports a key it may not look at exactly
/// like a key that is not there, so the two are told apart here.
enum DefaultsReading: Equatable {
    case value(String)
    case absent
    case accessDenied
}

/// Thin wrapper over `/usr/bin/defaults`.
///
/// Shelling out rather than calling `CFPreferencesSetAppValue` is deliberate.
/// A sandboxed target reads its preferences from
/// `~/Library/Containers/<id>/Data/Library/Preferences/`, not from
/// `~/Library/Preferences/`. `defaults` detects the container and redirects;
/// CFPreferences called from *our* (unsandboxed) process would not, and would
/// silently write to a plist the target app never reads.
enum DefaultsService {
    private static let executable = URL(fileURLWithPath: "/usr/bin/defaults")

    @discardableResult
    private static func run(_ arguments: [String]) -> (status: Int32, output: String, error: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments

        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err

        do {
            try process.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        // Drain before waiting: a full pipe buffer would deadlock the child.
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        func text(_ data: Data) -> String {
            String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (process.terminationStatus, text(outData), cleaned(text(errData)))
    }

    /// `defaults` prefixes its diagnostics with a timestamped process line
    /// (`2026-08-30 17:17:41.241 defaults[4066:10561743]`). Useful in a terminal,
    /// noise in an error banner.
    private static func cleaned(_ raw: String) -> String {
        raw.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.contains("defaults[") }
            .joined(separator: " ")
    }

    static func write(domain: String, key: String, value: DefaultsValue) throws {
        let result = run(["write", domain, key] + value.writeArguments)
        guard result.status == 0 else {
            if isAccessDenied(domain: domain) { throw DefaultsError.accessDenied }
            throw DefaultsError(message: result.error.isEmpty
                ? "defaults write failed with status \(result.status)."
                : result.error)
        }
    }

    static func delete(domain: String, key: String) throws {
        let result = run(["delete", domain, key])
        guard result.status != 0 else { return }

        // Deleting an absent key exits non-zero, and `delete` words that case
        // differently from `read` — "Domain (…) not found" rather than "does not
        // exist". Matching either string would be brittle, so check the end state
        // instead: if the key is gone, the delete achieved what it was asked to.
        switch read(domain: domain, key: key) {
        case .absent:
            return
        case .accessDenied:
            throw DefaultsError.accessDenied
        case .value:
            throw DefaultsError(message: result.error.isEmpty
                ? "defaults delete failed with status \(result.status)."
                : result.error)
        }
    }

    /// The key as it stands in the app's own domain.
    static func read(domain: String, key: String) -> DefaultsReading {
        let result = run(["read", domain, key])
        if result.status == 0 { return .value(result.output) }
        return isAccessDenied(domain: domain) ? .accessDenied : .absent
    }

    /// Whether macOS keeps this process out of the target's container.
    ///
    /// Opening the plist is the only reliable probe: file permissions look normal
    /// and only the open itself is refused. A target without a container, or one
    /// that has not saved any preferences yet, fails with ENOENT instead.
    private static func isAccessDenied(domain: String) -> Bool {
        let plist = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
            "Library/Containers/\(domain)/Data/Library/Preferences/\(domain).plist")
        let descriptor = open(plist.path, O_RDONLY)
        guard descriptor < 0 else {
            close(descriptor)
            return false
        }
        return errno == EPERM || errno == EACCES
    }

    /// Value the app would fall back to once the app-domain key is gone.
    static func readGlobal(key: String) -> String? {
        let result = run(["read", "NSGlobalDomain", key])
        return result.status == 0 ? result.output : nil
    }
}
