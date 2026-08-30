import SwiftUI

struct AddOverrideView: View {
    @EnvironmentObject private var store: OverrideStore
    @Binding var isPresented: Bool

    @State private var selectedApp: InstalledApp?
    @State private var appSearch = ""
    @State private var key = ""
    @State private var kind: ValueKind = .bool
    @State private var valueText = "false"
    @State private var preset: Preset?
    @State private var hoveredAppID: String?

    private var filteredApps: [InstalledApp] {
        let query = appSearch.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return store.installedApps }
        return store.installedApps.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.bundleID.localizedCaseInsensitiveContains(query)
        }
    }

    private var parsedValue: DefaultsValue? { kind.parse(valueText) }

    private var canSubmit: Bool {
        selectedApp != nil
            && !key.trimmingCharacters(in: .whitespaces).isEmpty
            && parsedValue != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    appSection
                    keySection
                    valueSection
                    if let app = selectedApp, app.isRunning {
                        runningNotice(app)
                    }
                }
                .padding(12)
            }
            .frame(maxHeight: 440)

            Divider()
            footer
        }
        .frame(width: 460)
    }

    private var header: some View {
        HStack {
            Text("Add override")
                .font(.headline)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    // MARK: - App

    @ViewBuilder
    private var appSection: some View {
        sectionLabel("App")

        if let app = selectedApp {
            HStack(spacing: 8) {
                Image(nsImage: app.icon)
                    .resizable()
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.callout.weight(.medium))
                    Text(app.bundleID)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Change") { selectedApp = nil }
                    .buttonStyle(.borderless)
                    .font(.caption)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
        } else {
            TextField("Search applications", text: $appSearch)
                .textFieldStyle(.roundedBorder)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredApps) { app in
                        Button {
                            selectedApp = app
                            appSearch = ""
                        } label: {
                            HStack(spacing: 8) {
                                Image(nsImage: app.icon)
                                    .resizable()
                                    .frame(width: 18, height: 18)
                                Text(app.name).font(.callout)
                                Spacer()
                            }
                            .contentShape(Rectangle())
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(hoveredAppID == app.id
                                          ? Color.accentColor.opacity(0.18)
                                          : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                        .onHover { hoveredAppID = $0 ? app.id : nil }
                    }
                }
            }
            .frame(height: 150)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.06)))
        }
    }

    // MARK: - Key

    @ViewBuilder
    private var keySection: some View {
        sectionLabel("Key")

        HStack(spacing: 6) {
            Menu {
                ForEach(Presets.all) { item in
                    Button(item.title) { apply(item) }
                }
                Divider()
                Button("Custom key…") {
                    preset = nil
                    key = ""
                }
            } label: {
                Text("Presets")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            TextField("PreferenceKeyName", text: $key)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
                .onChange(of: key) { _, newValue in
                    // Typing a known key by hand should pull in its metadata too.
                    if let match = Presets.preset(forKey: newValue) {
                        preset = match
                        kind = match.kind
                    } else if preset?.key != newValue {
                        preset = nil
                    }
                }
        }

        if let preset {
            Text(preset.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Value

    @ViewBuilder
    private var valueSection: some View {
        sectionLabel("Value")

        HStack(spacing: 8) {
            Picker("", selection: $kind) {
                ForEach(ValueKind.allCases) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(preset != nil)
            .onChange(of: kind) { _, newKind in
                if kind.parse(valueText) == nil {
                    valueText = newKind == .bool ? "false" : ""
                }
            }

            if let choices = preset?.choices, !choices.isEmpty {
                Picker("", selection: $valueText) {
                    ForEach(choices, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
            } else if kind == .bool {
                Picker("", selection: $valueText) {
                    Text("false").tag("false")
                    Text("true").tag("true")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            } else {
                TextField("value", text: $valueText)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
            }
        }

        if !valueText.isEmpty && parsedValue == nil {
            Label("Not a valid \(kind.label.lowercased()) value", systemImage: "exclamationmark.circle")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }

    private func runningNotice(_ app: InstalledApp) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(app.name) is running. It will not pick this up until it is relaunched, and quitting it later may overwrite the key if the app manages it itself.")
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Quit \(app.name)") {
                    AppScanner.quit(bundleID: app.bundleID)
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.08)))
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Cancel") { isPresented = false }
            Button("Add") {
                if let app = selectedApp, let value = parsedValue {
                    store.add(app: app, key: key, value: value)
                    isPresented = false
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canSubmit)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func apply(_ item: Preset) {
        preset = item
        key = item.key
        kind = item.kind
        valueText = item.choices.first ?? ""
    }
}
