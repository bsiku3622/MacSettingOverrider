import SwiftUI

struct OverrideListView: View {
    @EnvironmentObject private var store: OverrideStore
    @State private var isAdding = false

    private static let fullDiskAccessURL = URL(
        string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles")!

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            if store.overrides.isEmpty {
                Spacer()
                emptyState
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(store.overrides) { override in
                            OverrideRow(override: override)
                            Divider().padding(.leading, 12)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }

            if let error = store.lastError {
                Divider()
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(error.message)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        if error.isAccessDenied {
                            Button("Open Full Disk Access settings") {
                                NSWorkspace.shared.open(Self.fullDiskAccessURL)
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }
                    }
                    Spacer()
                    Button {
                        store.lastError = nil
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                .padding(10)
                .layoutPriority(1)
            }

            Divider()
            footer
        }
        .sheet(isPresented: $isAdding) {
            AddOverrideView(isPresented: $isAdding)
                .environmentObject(store)
        }
    }

    private var header: some View {
        HStack {
            Text("Overrides")
                .font(.headline)
            Spacer()
            Button {
                store.lastError = nil
                isAdding = true
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("Add an override")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "switch.2")
                .font(.system(size: 26))
                .foregroundStyle(.tertiary)
            Text("No overrides yet")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("Add one to give a single app a different value for a system preference key.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 30)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .foregroundStyle(.tertiary)
            Text("A target app reads these on launch — relaunch it to apply.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct OverrideRow: View {
    @EnvironmentObject private var store: OverrideStore
    let override: Override

    private var installedApp: InstalledApp? {
        AppScanner.app(forBundleID: override.bundleID, in: store.installedApps)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let icon = installedApp?.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 28, height: 28)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 22))
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(override.appName)
                        .font(.callout.weight(.medium))
                    if AppScanner.isRunning(bundleID: override.bundleID) {
                        Text("running")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(override.key)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)

                HStack(spacing: 6) {
                    Text(override.value.display)
                        .font(.caption.monospaced())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.12)))
                    if let global = override.globalValueAtCreation {
                        Text("global: \(global)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                switch store.syncState(of: override) {
                case .inSync:
                    EmptyView()
                case .changedOutside:
                    warning("Changed outside this app")
                case .accessDenied:
                    warning("Can't check: needs Full Disk Access")
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 6) {
                Toggle("", isOn: Binding(
                    get: { override.isEnabled },
                    set: { store.setEnabled(override, $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

                Button {
                    store.remove(override)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Remove the key from this app's domain")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.caption2)
            .foregroundStyle(.orange)
    }
}
