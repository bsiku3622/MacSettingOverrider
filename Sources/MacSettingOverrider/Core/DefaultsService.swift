import Foundation

struct DefaultsError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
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
        guard read(domain: domain, key: key) != nil else { return }

        throw DefaultsError(message: result.error.isEmpty
            ? "defaults delete failed with status \(result.status)."
            : result.error)
    }

    /// Current value in the app's own domain, or nil when the key is absent.
    static func read(domain: String, key: String) -> String? {
        let result = run(["read", domain, key])
        return result.status == 0 ? result.output : nil
    }

    /// Value the app would fall back to once the app-domain key is gone.
    static func readGlobal(key: String) -> String? {
        let result = run(["read", "NSGlobalDomain", key])
        return result.status == 0 ? result.output : nil
    }
}
