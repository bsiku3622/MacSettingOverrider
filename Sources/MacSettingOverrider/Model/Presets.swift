import Foundation

/// A known-useful key, with the type it expects and the values worth offering.
///
/// These are AppKit-read keys: an app resolves them through its own defaults,
/// so an app-domain entry shadows the global one for that process alone.
struct Preset: Identifiable, Hashable {
    var id: String { key }
    let key: String
    let title: String
    let summary: String
    let kind: ValueKind
    /// Offered in the value picker. First entry is the default selection.
    let choices: [String]
}

enum Presets {
    static let all: [Preset] = [
        Preset(
            key: "AppleMenuBarVisibleInFullscreen",
            title: "Auto-hide the menu bar in full screen",
            summary: "false lets the app use the full display height. Fixes remote-desktop and video clients whose session gets clipped by the menu bar.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "NSRequiresAquaSystemAppearance",
            title: "Force light appearance",
            summary: "true keeps one app in light mode while the system stays dark.",
            kind: .bool,
            choices: ["true", "false"]
        ),
        Preset(
            key: "AppleShowScrollBars",
            title: "Scroll bar visibility",
            summary: "Always shows scroll bars in this app regardless of the system setting.",
            kind: .string,
            choices: ["Always", "WhenScrolling", "Automatic"]
        ),
        Preset(
            key: "ApplePressAndHoldEnabled",
            title: "Key repeat instead of the accent menu",
            summary: "false makes holding a key repeat it. Useful in editors and terminals, unhelpful when you actually type accents.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "NSAutomaticSpellingCorrectionEnabled",
            title: "Autocorrect",
            summary: "false stops this app from rewriting what you typed.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "NSAutomaticQuoteSubstitutionEnabled",
            title: "Smart quotes",
            summary: "false keeps straight quotes — worth setting on anything you paste code into.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "NSAutomaticDashSubstitutionEnabled",
            title: "Smart dashes",
            summary: "false stops double hyphens turning into em dashes.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "NSAutomaticWindowAnimationsEnabled",
            title: "Window open/close animations",
            summary: "false makes windows appear without the zoom animation.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "NSDocumentSaveNewDocumentsToCloud",
            title: "Save new documents to iCloud by default",
            summary: "false points the save panel at a local folder instead.",
            kind: .bool,
            choices: ["false", "true"]
        ),
        Preset(
            key: "AppleWindowTabbingMode",
            title: "Prefer tabs when opening documents",
            summary: "How this app decides between a new tab and a new window.",
            kind: .string,
            choices: ["always", "fullscreen", "manual"]
        ),
        Preset(
            key: "AppleFontSmoothing",
            title: "Font smoothing",
            summary: "0 disables smoothing. Sometimes sharpens text on non-Retina external displays.",
            kind: .int,
            choices: ["0", "1", "2", "3"]
        ),
        Preset(
            key: "NSScrollViewRubberbanding",
            title: "Rubber-band scrolling",
            summary: "false removes the elastic bounce at the end of a scroll view.",
            kind: .bool,
            choices: ["false", "true"]
        ),
    ]

    static func preset(forKey key: String) -> Preset? {
        all.first { $0.key == key }
    }
}
