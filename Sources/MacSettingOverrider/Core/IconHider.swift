import Foundation

/// Keeps the small "System & App Protection Override" icon, which macOS shows when
/// the pill is hidden, out of the menu bar.
///
/// MenuBarAgent draws a new icon even if the menu bar allowlist forbids it, and
/// only obeys a change from allowed to forbidden while the icon exists. So this
/// follows the system log, forbids the icon the moment it is created, and allows it
/// again once it is gone, ready for the next one. Everything runs on `queue`.
final class IconHider {
    static let iconOwner = "com.apple.accessibility.AXVisualSupportAgent"
    private static let hadEntryKey = "indicator.hadAllowlistEntry"

    private enum Event { case created, drawn, gone, removed }
    /// `waiting`: created but not drawn yet. `hiding`: forbidden, not confirmed gone.
    private enum State { case absent, waiting, hiding, hidden }

    private let queue = DispatchQueue(label: "IconHider", qos: .userInteractive)
    private var state: State = .absent
    /// Raised with every state change, so a delayed step can tell it is outdated.
    private var step = 0
    private var buffer = Data()
    private var stream: Process?

    func start() {
        queue.async { [self] in
            if UserDefaults.standard.object(forKey: Self.hadEntryKey) == nil {
                UserDefaults.standard.set(MenuBarAllowlist.isAllowed(Self.iconOwner) != nil, forKey: Self.hadEntryKey)
            }
            follow()
            // An icon may be showing already, and there is no event for that one.
            // The log takes a moment to attach; before that, its answer is missed.
            after(1.5) { $0.forbid(attempt: 1) }
        }
    }

    /// Puts the allowlist back. Call it after the process running `start` is gone.
    static func restore() {
        guard let hadEntry = UserDefaults.standard.object(forKey: hadEntryKey) as? Bool else { return }
        // Allowing first brings back an icon that is hidden right now.
        guard MenuBarAllowlist.setAllowed(true, for: iconOwner) else { return }
        if !hadEntry { MenuBarAllowlist.removeEntry(for: iconOwner) }
        UserDefaults.standard.removeObject(forKey: hadEntryKey)
    }

    // MARK: - Reacting

    private func handle(_ event: Event) {
        switch (event, state) {
        case (.created, _):
            enter(.waiting)
            // In case the line about drawing never comes.
            after(0.5) { $0.forbid(attempt: 1) }
        case (.drawn, .waiting):
            forbid(attempt: 1)
        case (.gone, .hiding):
            enter(.hidden)
        case (.removed, _):
            enter(.absent)
            // MenuBarAgent drops the icon a moment after it is removed; allowing it
            // in between would show it again.
            after(0.4) { _ in MenuBarAllowlist.setAllowed(true, for: Self.iconOwner) }
        default:
            break
        }
    }

    private func forbid(attempt: Int) {
        enter(.hiding)
        if MenuBarAllowlist.isAllowed(Self.iconOwner) == false {
            // Only a change counts, so make one.
            MenuBarAllowlist.setAllowed(true, for: Self.iconOwner)
            after(0.3) { $0.finishForbidding(attempt: attempt) }
        } else {
            finishForbidding(attempt: attempt)
        }
    }

    private func finishForbidding(attempt: Int) {
        MenuBarAllowlist.setAllowed(false, for: Self.iconOwner)
        after(2) {
            if attempt < 3 { return $0.forbid(attempt: attempt + 1) }
            // There was no icon to hide. Be ready for the next one.
            $0.enter(.absent)
            MenuBarAllowlist.setAllowed(true, for: Self.iconOwner)
        }
    }

    private func enter(_ new: State) {
        state = new
        step += 1
    }

    /// Runs `work` unless the state changes first.
    private func after(_ delay: TimeInterval, _ work: @escaping (IconHider) -> Void) {
        let expected = step
        queue.asyncAfter(deadline: .now() + delay) { [self] in
            if step == expected { work(self) }
        }
    }

    // MARK: - Log

    private func follow() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = ["stream", "--style", "compact", "--predicate", """
            (process == "AXVisualSupportAgent" AND eventMessage == "Removed the menu extra") OR \
            (process == "MenuBarAgent" AND category == "ProcessWorkspace" AND \
            eventMessage CONTAINS "\(Self.iconOwner)" AND eventMessage CONTAINS "com.apple.appkit.status-items:")
            """]
        process.qualityOfService = .userInteractive
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.queue.async { self?.receive(data) }
        }
        process.terminationHandler = { [weak self] _ in
            self?.queue.asyncAfter(deadline: .now() + 2) { self?.follow() }
        }
        buffer = Data()
        stream = process
        do {
            try process.run()
        } catch {
            queue.asyncAfter(deadline: .now() + 10) { [weak self] in self?.follow() }
        }
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let end = buffer.firstIndex(of: 0x0A) {
            let line = String(decoding: buffer[buffer.startIndex..<end], as: UTF8.self)
            buffer.removeSubrange(buffer.startIndex...end)
            if let event = Self.event(in: line) { handle(event) }
        }
    }

    /// An icon registers one main scene, then a snapshot scene per appearance once
    /// it is drawn. Those snapshots are unregistered when it leaves the menu bar.
    private static func event(in line: String) -> Event? {
        // The first line of the stream repeats the predicate.
        if line.hasPrefix("Filtering") { return nil }
        if line.contains("Removed the menu extra") { return .removed }
        let isSnapshot = line.contains("Snapshot-")
        if line.contains("Registered new scene") {
            if isSnapshot { return .drawn }
            return line.contains("-Variant[") ? nil : .created
        }
        return isSnapshot && line.contains("Unregistering scene") ? .gone : nil
    }
}
