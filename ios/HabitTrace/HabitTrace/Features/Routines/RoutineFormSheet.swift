import SwiftUI

/// Create or edit one smart routine. Pure settings form: nothing here
/// touches the backend.
struct RoutineFormSheet: View {
    @Environment(\.dismiss) private var dismiss

    let isEditing: Bool
    let onSave: (SmartRoutine) -> Void
    let onDelete: (() -> Void)?

    @State private var routine: SmartRoutine
    @State private var errorMessage: String?
    @State private var showingDeleteConfirmation = false

    private let calendar = Calendar.current

    init(routine: SmartRoutine, isEditing: Bool, onSave: @escaping (SmartRoutine) -> Void, onDelete: (() -> Void)? = nil) {
        _routine = State(initialValue: routine)
        self.isEditing = isEditing
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Routine name", text: $routine.name)
                    Picker("Day", selection: $routine.weekday) {
                        ForEach(1...7, id: \.self) { day in
                            Text(calendar.weekdaySymbols[day - 1]).tag(day)
                        }
                    }
                } footer: {
                    Text(SmartRoutineStore.storageDescription)
                }

                Section {
                    DatePicker("Activity starts", selection: minutesBinding(\.activityMinutes), displayedComponents: .hourAndMinute)
                    Toggle("I know when I usually leave", isOn: departureBinding)
                    if routine.hasDepartureTime {
                        DatePicker("Usual departure", selection: minutesBinding(\.departureMinutes), displayedComponents: .hourAndMinute)
                    }
                    Stepper(value: $routine.leadMinutes, in: SmartRoutine.leadMinutesRange, step: 5) {
                        Text(routine.hasDepartureTime
                            ? "Window opens \(routine.leadMinutes) min before departure"
                            : "Reminder window: \(routine.leadMinutes) min around the usual start")
                    }
                    Text("Suggestions are offered from \(timeText(routine.windowStartMinutes)) until \(timeText(routine.windowEndMinutes)).")
                        .font(.htCaption)
                        .foregroundStyle(HTColor.textMuted)
                } header: {
                    Text("Times")
                } footer: {
                    Text(routine.hasDepartureTime
                        ? "With a departure time, suggestions talk about leaving for the activity."
                        : "Learned routines know only when the activity usually starts. Without a departure time, suggestions are plain reminders and never assume you are leaving home.")
                }

                Section {
                    TextField("Plan title, e.g. Pickleball", text: $routine.linkedPlanTitle)
                        .textInputAutocapitalization(.words)
                } header: {
                    Text("Linked plan (optional)")
                } footer: {
                    Text("When a plan with this title exists on the routine day, the check mentions it and stays quiet once it is logged. The routine never creates plans.")
                }

                Section {
                    Picker("Suggestion", selection: $routine.actionKind) {
                        Text("Suggest opening an app").tag(SmartRoutine.ActionKind.openApp)
                        Text("Reminder to leave only").tag(SmartRoutine.ActionKind.reminderOnly)
                    }
                    if routine.actionKind == .openApp {
                        TextField("App name", text: $routine.appName)
                    }
                } header: {
                    Text("Suggested action")
                } footer: {
                    Text("HabitTrace only suggests. Opening the app is an Open App action you add to your Shortcuts automation, and you decide each time.")
                }

                Section {
                    Toggle("Enabled", isOn: $routine.isEnabled)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.htBody)
                            .foregroundStyle(HTColor.danger700)
                    }
                }

                if isEditing, onDelete != nil {
                    Section {
                        Button("Delete routine", role: .destructive) {
                            showingDeleteConfirmation = true
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit routine" : "New routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
            .confirmationDialog("Delete this routine?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    onDelete?()
                    dismiss()
                }
            }
        }
    }

    private func save() {
        if let error = routine.validationError {
            errorMessage = error
            return
        }
        var saved = routine
        saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.appName = saved.appName.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.linkedPlanTitle = saved.trimmedLinkedPlanTitle
        onSave(saved)
        dismiss()
    }

    /// Turning a departure time on starts it at the activity time so the
    /// user adjusts a real value; turning it off makes the window surround
    /// the activity's start again.
    private var departureBinding: Binding<Bool> {
        Binding(
            get: { routine.hasDepartureTime },
            set: { wantsDeparture in
                routine.hasDepartureTime = wantsDeparture
                if !wantsDeparture {
                    routine.departureMinutes = routine.activityMinutes
                }
            }
        )
    }

    /// Edits a minutes-since-midnight field through a time picker.
    private func minutesBinding(_ keyPath: WritableKeyPath<SmartRoutine, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minutes = routine[keyPath: keyPath]
                return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
            },
            set: { date in
                let components = calendar.dateComponents([.hour, .minute], from: date)
                routine[keyPath: keyPath] = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            }
        )
    }

    private func timeText(_ minutes: Int) -> String {
        let wrapped = ((minutes % (24 * 60)) + 24 * 60) % (24 * 60)
        let date = calendar.date(bySettingHour: wrapped / 60, minute: wrapped % 60, second: 0, of: .now) ?? .now
        return TaskTimeFormatting.displayTime(date)
    }
}
