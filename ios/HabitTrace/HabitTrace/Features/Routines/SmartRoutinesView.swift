import SwiftUI

/// Settings → Smart routines: what HabitTrace has learned from the user's
/// own plans and outcomes, a manual check for testing at home, the manual
/// editor as a secondary option, and the Shortcuts automation guide.
struct SmartRoutinesView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var taskService: TaskService
    @ObservedObject private var store = SmartRoutineStore.shared

    @State private var editingRoutine: SmartRoutine?
    @State private var isCreating = false
    @State private var isDiscovering = false
    @State private var discoveryMessage: String?
    @State private var isChecking = false
    @State private var checkResult: RoutineEvaluation?
    @State private var showingDismissed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HTSpacing.lg) {
                VStack(alignment: .leading, spacing: HTSpacing.xs) {
                    Text("What HabitTrace has learned")
                        .htPageTitle()
                    Text("Recurring activities found in your own plans and outcomes. Nothing is suggested until you turn it on.")
                        .font(.htBody)
                        .foregroundStyle(HTColor.textSecondary)
                }

                storageNotice
                learnedCard
                if !store.dismissedRoutines.isEmpty {
                    dismissedCard
                }
                checkCard
                manualCard
                guideCard
            }
            .padding(.horizontal, HTSpacing.screenHorizontal)
            .padding(.top, HTSpacing.screenTop)
            .padding(.bottom, HTSpacing.screenBottom)
        }
        .background(HTColor.surfaceMuted)
        .navigationTitle("Smart routines")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Idempotent: binds the store to the signed-in user, then learns
            // from history if the last pass is older than the refresh interval.
            store.switchUser(authManager.currentUserID)
            if makeDiscoveryService().isDue() {
                await discover()
            }
        }
        .sheet(isPresented: $isCreating) {
            RoutineFormSheet(routine: SmartRoutine.fridayPickleball(), isEditing: false) { routine in
                store.add(routine)
            }
        }
        .sheet(item: $editingRoutine) { routine in
            RoutineFormSheet(
                routine: routine,
                isEditing: true,
                onSave: { store.update($0) },
                onDelete: { store.remove(id: routine.id) }
            )
        }
    }

    // MARK: - Learned

    private var storageNotice: some View {
        HStack(alignment: .top, spacing: HTSpacing.sm) {
            Image(systemName: "iphone")
                .foregroundStyle(HTColor.textMuted)
            Text(SmartRoutineStore.storageDescription)
                .font(.htCaption)
                .foregroundStyle(HTColor.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .htPanel()
    }

    private var learnedCard: some View {
        VStack(alignment: .leading, spacing: HTSpacing.md) {
            HStack {
                Text("Learned routines")
                    .htSectionTitle()
                Spacer()
                Button(isDiscovering ? "Learning…" : "Refresh") {
                    Task { await discover() }
                }
                .font(.htCaptionStrong)
                .disabled(isDiscovering || !store.isSignedIn)
            }

            if store.learnedRoutines.isEmpty {
                emptyState
            } else {
                ForEach(store.learnedRoutines) { routine in
                    learnedRow(routine)
                }
            }

            if let discoveryMessage {
                Text(discoveryMessage)
                    .font(.htCaption)
                    .foregroundStyle(HTColor.textMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .htPanel()
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: HTSpacing.xs) {
            Text(isDiscovering ? "Looking through your recent plans…" : "Not enough history yet.")
                .font(.htBodyStrong)
                .foregroundStyle(HTColor.textPrimary)
            Text("HabitTrace looks for an activity that appears on the same weekday at a similar time on at least \(RoutineDiscoverySettings.default.minObservations) different days in the last \(RoutineDiscoverySettings.default.lookbackWeeks) weeks. Keep planning and logging, and check back.")
                .font(.htBody)
                .foregroundStyle(HTColor.textMuted)
        }
    }

    private func learnedRow(_ routine: SmartRoutine) -> some View {
        VStack(alignment: .leading, spacing: HTSpacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(routine.name)
                    .font(.htBodyStrong)
                    .foregroundStyle(HTColor.textPrimary)
                Spacer()
                evidenceChip(routine.evidence?.kind)
            }
            if let evidence = routine.evidence {
                Text(evidence.summary)
                    .font(.htBody)
                    .foregroundStyle(HTColor.textSecondary)
                Text("\(evidence.observations.count) observations · typical start \(timeText(evidence.typicalStartMinutes)) · \(routine.hasDepartureTime ? "leave by \(timeText(routine.departureMinutes))" : "reminder \(timeText(routine.windowStartMinutes))–\(timeText(routine.windowEndMinutes))")")
                    .font(.htCaption)
                    .foregroundStyle(HTColor.textMuted)
                if !routine.hasDepartureTime {
                    Text("No departure time recorded. Suggestions are time reminders; add a departure time in Edit for a leave-home suggestion.")
                        .font(.htCaption)
                        .foregroundStyle(HTColor.textMuted)
                }
                DisclosureGroup("Evidence") {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(evidence.observations, id: \.taskID) { observation in
                            Text("\(observation.dateKey) · \(observation.title) · \(observationText(observation))")
                                .font(.htCaption)
                                .foregroundStyle(HTColor.textSecondary)
                        }
                        Text("Counted from your plans only. No places, departures, or other apps were inferred.")
                            .font(.htCaption)
                            .foregroundStyle(HTColor.textMuted)
                            .padding(.top, 2)
                    }
                    .padding(.top, HTSpacing.xs)
                }
                .font(.htCaptionStrong)
                .tint(HTColor.brand)
            }
            Text(routine.actionSummary)
                .font(.htCaption)
                .foregroundStyle(HTColor.textMuted)

            HStack(spacing: HTSpacing.md) {
                Toggle(isOn: Binding(
                    get: { routine.isEnabled },
                    set: { store.setEnabled($0, id: routine.id) }
                )) {
                    Text(routine.isEnabled ? "Suggestions on" : "Enable suggestions")
                        .font(.htCaptionStrong)
                }
                .tint(HTColor.brand)
                Button("Dismiss") { store.dismiss(id: routine.id) }
                    .font(.htCaptionStrong)
                    .foregroundStyle(HTColor.danger700)
                Button("Edit") { editingRoutine = routine }
                    .font(.htCaptionStrong)
            }
            if let last = routine.lastSuggestedOccurrence {
                HStack(spacing: HTSpacing.sm) {
                    Text("Last suggested \(last)")
                        .font(.htCaption)
                        .foregroundStyle(HTColor.textMuted)
                    Button("Reset") { store.clearSuggestion(id: routine.id) }
                        .font(.htCaptionStrong)
                }
            }
        }
        .padding(.vertical, HTSpacing.xs)
    }

    @ViewBuilder
    private func evidenceChip(_ kind: RoutineEvidence.Kind?) -> some View {
        switch kind {
        case .completed:
            Text("Recorded")
                .font(.htCaptionStrong)
                .foregroundStyle(HTColor.success700)
        case .planned:
            Text("Planned")
                .font(.htCaptionStrong)
                .foregroundStyle(HTColor.warning700)
        case nil:
            EmptyView()
        }
    }

    private var dismissedCard: some View {
        VStack(alignment: .leading, spacing: HTSpacing.md) {
            Button {
                showingDismissed.toggle()
            } label: {
                HStack {
                    Text("Dismissed patterns (\(store.dismissedRoutines.count))")
                        .htSectionTitle()
                    Spacer()
                    Image(systemName: showingDismissed ? "chevron.up" : "chevron.down")
                        .foregroundStyle(HTColor.textTertiary)
                }
            }
            .buttonStyle(.plain)

            if showingDismissed {
                ForEach(store.dismissedRoutines) { routine in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(routine.name)
                                .font(.htBodyStrong)
                                .foregroundStyle(HTColor.textPrimary)
                            Text("Won't be suggested or rediscovered.")
                                .font(.htCaption)
                                .foregroundStyle(HTColor.textMuted)
                        }
                        Spacer()
                        Button("Restore") { store.restore(id: routine.id) }
                            .font(.htCaptionStrong)
                        Button("Delete") { store.remove(id: routine.id) }
                            .font(.htCaptionStrong)
                            .foregroundStyle(HTColor.danger700)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .htPanel()
    }

    // MARK: - Check now

    private var checkCard: some View {
        VStack(alignment: .leading, spacing: HTSpacing.md) {
            Text("Check routine now")
                .htSectionTitle()
            Text("Runs the same check as the Shortcuts action, using the current time and today's plans. Only routines with suggestions on are considered, and a manual check never counts as a shown suggestion.")
                .font(.htBody)
                .foregroundStyle(HTColor.textMuted)

            Button(isChecking ? "Checking…" : "Check Routine Now") {
                Task { await checkNow() }
            }
            .buttonStyle(.htPrimary)
            .disabled(isChecking || store.routines.isEmpty)

            if let checkResult {
                resultView(checkResult)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .htPanel()
    }

    @ViewBuilder
    private func resultView(_ result: RoutineEvaluation) -> some View {
        switch result {
        case .suggestion(let suggestion):
            VStack(alignment: .leading, spacing: HTSpacing.xs) {
                Label("Suggestion", systemImage: "lightbulb.fill")
                    .font(.htBodyStrong)
                    .foregroundStyle(HTColor.success700)
                Text(suggestion.message)
                    .font(.htBodyStrong)
                    .foregroundStyle(HTColor.textPrimary)
                Text(suggestion.reason)
                    .font(.htCaption)
                    .foregroundStyle(HTColor.textSecondary)
                if suggestion.actionKind == .openApp {
                    Text("In your Shortcuts automation, an Open App action for \(suggestion.appName) runs next, after you choose to continue. Nothing opens from here.")
                        .font(.htCaption)
                        .foregroundStyle(HTColor.textMuted)
                }
            }
        case .noMatch(let reason):
            VStack(alignment: .leading, spacing: HTSpacing.xs) {
                Label("No suggestion right now", systemImage: "moon.zzz")
                    .font(.htBodyStrong)
                    .foregroundStyle(HTColor.textSecondary)
                Text(reason)
                    .font(.htCaption)
                    .foregroundStyle(HTColor.textSecondary)
            }
        }
    }

    // MARK: - Manual

    private var manualCard: some View {
        VStack(alignment: .leading, spacing: HTSpacing.md) {
            Text("Manual routines")
                .htSectionTitle()
            Text("Optional. Learned routines need no setup; add one by hand only for something HabitTrace cannot see in your plans.")
                .font(.htBody)
                .foregroundStyle(HTColor.textMuted)

            ForEach(store.manualRoutines) { routine in
                manualRow(routine)
            }

            Button {
                isCreating = true
            } label: {
                Label("Add manually", systemImage: "plus")
            }
            .buttonStyle(.htSecondary)
            .disabled(!store.isSignedIn)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .htPanel()
    }

    private func manualRow(_ routine: SmartRoutine) -> some View {
        VStack(alignment: .leading, spacing: HTSpacing.xs) {
            HStack {
                Text(routine.name)
                    .font(.htBodyStrong)
                    .foregroundStyle(HTColor.textPrimary)
                Spacer()
                Toggle("Enabled", isOn: Binding(
                    get: { routine.isEnabled },
                    set: { store.setEnabled($0, id: routine.id) }
                ))
                .labelsHidden()
                .tint(HTColor.brand)
            }
            Text("\(routine.weekdayName)s · activity \(timeText(routine.activityMinutes)) · leave \(timeText(routine.departureMinutes)) · window from \(timeText(routine.windowStartMinutes))")
                .font(.htCaption)
                .foregroundStyle(HTColor.textSecondary)
            Text(routine.actionSummary + (routine.trimmedLinkedPlanTitle.isEmpty ? "" : " · linked plan “\(routine.trimmedLinkedPlanTitle)”"))
                .font(.htCaption)
                .foregroundStyle(HTColor.textMuted)
            if let last = routine.lastSuggestedOccurrence {
                HStack(spacing: HTSpacing.sm) {
                    Text("Last suggested \(last)")
                        .font(.htCaption)
                        .foregroundStyle(HTColor.textMuted)
                    Button("Reset") { store.clearSuggestion(id: routine.id) }
                        .font(.htCaptionStrong)
                }
            }
            Button("Edit") { editingRoutine = routine }
                .font(.htCaptionStrong)
        }
        .padding(.vertical, HTSpacing.xs)
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: HTSpacing.md) {
            Text("Leave Home automation")
                .htSectionTitle()
            Text("HabitTrace cannot create automations for you. Set one up once in the Shortcuts app; it runs the check when you leave home.")
                .font(.htBody)
                .foregroundStyle(HTColor.textMuted)
            NavigationLink {
                RoutineAutomationGuideView()
            } label: {
                Text("Setup guide")
            }
            .buttonStyle(.htSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .htPanel()
    }

    // MARK: - Actions

    private func makeDiscoveryService() -> RoutineDiscoveryService {
        RoutineDiscoveryService(apiClient: taskService.apiClient, store: store)
    }

    private func discover() async {
        guard !isDiscovering else { return }
        isDiscovering = true
        defer { isDiscovering = false }
        do {
            let result = try await makeDiscoveryService().run()
            let when = TaskTimeFormatting.displayTime(Date())
            if result.added > 0 {
                discoveryMessage = "Found \(result.added) new pattern\(result.added == 1 ? "" : "s") in \(result.tasksScanned) plans. Checked at \(when)."
            } else {
                discoveryMessage = "Checked \(result.tasksScanned) plans and \(result.executionsScanned) outcomes at \(when). No new patterns."
            }
        } catch {
            discoveryMessage = ErrorPresentation.message(for: error)
        }
    }

    private func checkNow() async {
        isChecking = true
        defer { isChecking = false }

        // Plans are context only; a failed load still yields a safe result.
        var plans: [RoutinePlanSnapshot]?
        if let token = try? await authManager.validAccessToken(),
           let tasks = try? await taskService.apiClient.fetchTasks(accessToken: token, date: TaskTimeFormatting.isoDate(from: .now)) {
            plans = tasks.map(RoutinePlanSnapshot.init(task:))
        }

        checkResult = RoutineEvaluator.evaluate(
            routines: store.routines,
            now: .now,
            calendar: .current,
            plans: plans,
            trigger: .manual
        )
    }

    private func observationText(_ observation: RoutineObservation) -> String {
        let time = (observation.actualStartMinutes ?? observation.plannedStartMinutes).map(timeText) ?? "no time"
        switch observation.outcome {
        case .completed: return "completed · \(time)"
        case .notCompleted: return "not completed · \(time)"
        case .planned: return "planned · \(time)"
        }
    }

    private func timeText(_ minutes: Int) -> String {
        let wrapped = ((minutes % (24 * 60)) + 24 * 60) % (24 * 60)
        let date = Calendar.current.date(bySettingHour: wrapped / 60, minute: wrapped % 60, second: 0, of: .now) ?? .now
        return TaskTimeFormatting.displayTime(date)
    }
}

/// Step-by-step setup for the Shortcuts personal automation. Everything
/// here is done by the user in the Shortcuts app.
struct RoutineAutomationGuideView: View {
    private let steps: [(String, String)] = [
        ("Open Shortcuts → Automation → +", "Choose “Leave”, pick Home (or any address you choose), and select “Run Immediately” so it runs without asking. Location is used by Shortcuts for the trigger; HabitTrace never receives it."),
        ("Add “Check Smart Routine”", "Search for HabitTrace and add Check Smart Routine. Leave “Test run” off for the real automation."),
        ("Branch on the result", "Add an If action: If “Suggested” is true. Inside it, add “Show Result” or “Show Notification” with the Check Smart Routine text so the suggestion appears on screen."),
        ("Add your own Open App action (optional)", "Still inside the If, add “Choose from Menu” with options such as “Open Starbucks” and “Not now”, and put an Open App action under the first option. HabitTrace does not open other apps itself and never assumes where you stop on the way."),
        ("Test without leaving home", "In Smart routines, use Check Routine Now, or run the automation's shortcut manually from the Shortcuts app during the routine window. Turn “Test run” on in the action while testing so today's suggestion is not used up."),
        ("Disable or remove", "In Shortcuts → Automation, swipe the automation to delete it, or open it and turn off “Enabled”. Turning a routine's suggestions off in HabitTrace also silences it."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HTSpacing.lg) {
                Text("Leave Home automation")
                    .htPageTitle()
                Text("A personal automation in Apple Shortcuts is the departure trigger for this MVP. HabitTrace does not track your location.")
                    .font(.htBody)
                    .foregroundStyle(HTColor.textSecondary)

                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    VStack(alignment: .leading, spacing: HTSpacing.xs) {
                        Text("\(index + 1). \(step.0)")
                            .font(.htBodyStrong)
                            .foregroundStyle(HTColor.textPrimary)
                        Text(step.1)
                            .font(.htBody)
                            .foregroundStyle(HTColor.textMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .htPanel()
                }

                Text("Notes: an automation that runs immediately shows the result as a banner; on a locked device the Open App step runs only after you unlock and choose it. HabitTrace cannot create, edit, or run personal automations on your behalf.")
                    .font(.htCaption)
                    .foregroundStyle(HTColor.textMuted)
            }
            .padding(.horizontal, HTSpacing.screenHorizontal)
            .padding(.top, HTSpacing.screenTop)
            .padding(.bottom, HTSpacing.screenBottom)
        }
        .background(HTColor.surfaceMuted)
        .navigationTitle("Setup guide")
        .navigationBarTitleDisplayMode(.inline)
    }
}
