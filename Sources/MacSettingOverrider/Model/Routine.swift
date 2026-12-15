import Foundation

/// A wall-clock time, independent of any date or time zone.
struct TimeOfDay: Codable, Hashable {
    var hour: Int
    var minute: Int

    var minutesFromMidnight: Int { hour * 60 + minute }
    var display: String { String(format: "%02d:%02d", hour, minute) }
}

/// A system setting a routine can hold on for part of the day.
///
/// Unlike an override, this is not a key in some app's domain: each case knows
/// how to switch a live, machine-wide setting.
enum RoutineAction: String, Codable, CaseIterable, Identifiable {
    case grayscale
    var id: String { rawValue }

    var title: String {
        switch self {
        case .grayscale: return "Grayscale display"
        }
    }

    var symbol: String {
        switch self {
        case .grayscale: return "circle.lefthalf.filled"
        }
    }

    func apply(_ isOn: Bool) throws {
        switch self {
        case .grayscale: try Grayscale.setEnabled(isOn)
        }
    }
}

/// Turns `action` on at `start` and off at `end`, every day. An `end` earlier
/// than `start` means the window runs past midnight.
struct Routine: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var action: RoutineAction
    var start: TimeOfDay
    var end: TimeOfDay
    var isEnabled: Bool = true

    func isActive(at date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let from = start.minutesFromMidnight, to = end.minutesFromMidnight
        return from < to ? (from..<to).contains(now) : (now >= from || now < to)
    }

    /// The most recent start or end at or before `date`.
    func lastBoundary(before date: Date, calendar: Calendar = .current) -> Date? {
        guard isEnabled else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return [start, end].compactMap { time in
            let day = time.minutesFromMidnight <= now
                ? date
                : calendar.date(byAdding: .day, value: -1, to: date) ?? date
            return calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day)
        }.max()
    }
}

extension [Routine] {
    /// Overlapping routines for one action act as their union.
    func isActive(_ action: RoutineAction, at date: Date, calendar: Calendar = .current) -> Bool {
        contains { $0.action == action && $0.isActive(at: date, calendar: calendar) }
    }

    func lastBoundary(for action: RoutineAction, before date: Date, calendar: Calendar = .current) -> Date? {
        filter { $0.action == action }
            .compactMap { $0.lastBoundary(before: date, calendar: calendar) }
            .max()
    }
}
