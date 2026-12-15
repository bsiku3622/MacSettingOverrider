import SwiftUI

struct RoutineListView: View {
    @EnvironmentObject private var store: RoutineStore
    @State private var editing: Routine?

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider()

            if store.routines.isEmpty {
                Spacer()
                emptyState
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(store.routines) { routine in
                            RoutineRow(routine: routine) { editing = routine }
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
                    Text(error)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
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
        .sheet(item: $editing) { routine in
            RoutineEditor(
                routine: routine,
                isNew: !store.routines.contains { $0.id == routine.id }
            )
            .environmentObject(store)
        }
    }

    private var header: some View {
        HStack {
            Text("Routines")
                .font(.headline)
            Spacer()
            Button {
                store.lastError = nil
                editing = Routine(
                    action: .grayscale,
                    start: TimeOfDay(hour: 23, minute: 0),
                    end: TimeOfDay(hour: 7, minute: 0)
                )
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("Add a routine")
            .accessibilityLabel("Add a routine")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "clock")
                .font(.system(size: 26))
                .foregroundStyle(.tertiary)
            Text("No routines yet")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("Add one to turn a system setting on for part of every day.")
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
            Text("Routines run even when this app is closed.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct RoutineRow: View {
    @EnvironmentObject private var store: RoutineStore
    let routine: Routine
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: routine.action.symbol)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(routine.action.title)
                        .font(.callout.weight(.medium))
                    TimelineView(.everyMinute) { context in
                        if routine.isActive(at: context.date) {
                            Text("active")
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.15)))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Text("\(routine.start.display) – \(routine.end.display)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 6) {
                Toggle("", isOn: Binding(
                    get: { routine.isEnabled },
                    set: { store.setEnabled(routine, $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

                HStack(spacing: 8) {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                    }
                    .help("Change the times")
                    .accessibilityLabel("Edit")

                    Button {
                        store.remove(routine)
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("Remove this routine")
                    .accessibilityLabel("Remove")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

private struct RoutineEditor: View {
    @EnvironmentObject private var store: RoutineStore
    @Environment(\.dismiss) private var dismiss
    @State var routine: Routine
    let isNew: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(isNew ? "Add routine" : "Edit routine")
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Label(routine.action.title, systemImage: routine.action.symbol)
                    .font(.callout.weight(.medium))

                HStack(spacing: 16) {
                    DatePicker("On at", selection: date($routine.start), displayedComponents: .hourAndMinute)
                    DatePicker("Off at", selection: date($routine.end), displayedComponents: .hourAndMinute)
                }
                .fixedSize()

                if routine.start == routine.end {
                    Label("The two times must differ", systemImage: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if routine.end.minutesFromMidnight < routine.start.minutesFromMidnight {
                    Text("Turns off the next day.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)

            Divider()

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") {
                    store.save(routine)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(routine.start == routine.end)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .frame(width: 380)
    }

    /// DatePicker edits a Date; only its hour and minute are kept.
    private func date(_ time: Binding<TimeOfDay>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: time.wrappedValue.hour,
                    minute: time.wrappedValue.minute,
                    second: 0,
                    of: Date()
                ) ?? Date()
            },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                time.wrappedValue = TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            }
        )
    }
}
