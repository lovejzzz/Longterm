//
//  BeginProgramView.swift
//  Longterm Gym
//
//  Single-page "Begin a program" sheet. Replaces the older multi-step
//  Movement / Run / Program flows. Everything is a program; a program is
//  defined by a movement, a total goal, and a date range.
//

import SwiftUI
import SwiftData
import UserNotifications
import Combine

struct BeginProgramView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<MovementProfile> { !$0.shelved })
    private var movements: [MovementProfile]
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" })
    private var activeRuns: [Run]
    private let onCreated: (UUID) -> Void

    // Form state
    @State private var movementName: String = ""
    @State private var unitType: UnitType = .reps
    @State private var goalText: String = ""
    @State private var maxText: String = ""
    @State private var startDate: Date
    @State private var endDate: Date
    /// Minutes from midnight (0..1440).
    @State private var startMinute: Int
    @State private var endMinute: Int
    @State private var blackouts: [BlackoutDraft] = []
    @State private var reminderStatusText: String = "Reminder permission will be checked when you start."
    @State private var startTimeWasEdited = false

    init(onCreated: @escaping (UUID) -> Void = { _ in }) {
        self.onCreated = onCreated
        let today = Calendar.current.startOfDay(for: .now)
        _startDate = State(initialValue: today)
        _endDate = State(initialValue: today)
        let window = ReminderWindow.initial(savedEndMinute: AppSettings.defaultEndMinute)
        _startMinute = State(initialValue: window.startMinute)
        _endMinute = State(initialValue: window.endMinute)
        _blackouts = State(initialValue: AppSettings.noReminderWindows(startMinute: window.startMinute,
                                                                        endMinute: window.endMinute))
        _modifier = State(initialValue: AppSettings.defaultSetModifier)
    }

    @State private var modifier: Double = 0.3
    private let modifierChoices: [Double] = [0.2, 0.3, 0.4, 0.5]
    private let reminderWindowTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    // MARK: derived

    private var days: Int {
        let cal = Calendar.current
        let s = cal.startOfDay(for: startDate)
        let e = cal.startOfDay(for: endDate)
        return max(1, (cal.dateComponents([.day], from: s, to: e).day ?? 0) + 1)
    }

    private var goal: Int { Int(goalText) ?? 0 }
    private var maxRep: Int { Int(maxText) ?? 0 }

    /// Per-block working amount, derived from the user's max and a fixed modifier.
    private var perBlock: Int {
        Scheduling.workingAmount(max: maxRep, modifier: modifier)
    }

    private var blockCount: Int {
        guard goal > 0, perBlock > 0 else { return 0 }
        return Scheduling.totalBlocks(goal: goal, workingAmount: perBlock)
    }

    /// Earliest active-start minute we can propose: usually 0, but if today
    /// is the start date we cannot start a window in the past.
    private var earliestStartMinute: Int {
        let cal = Calendar.current
        guard cal.startOfDay(for: startDate) == cal.startOfDay(for: .now) else { return 0 }
        return ReminderWindow.adjusted(startMinute: 0,
                                       endMinute: AppSettings.defaultEndMinute,
                                       followsCurrentTime: true).startMinute
    }

    private var hasValidProgramFields: Bool {
        !movementName.trimmingCharacters(in: .whitespaces).isEmpty
        && goal > 0
        && maxRep > 0
        && days >= 1
        && endMinute > startMinute
    }

    private var canStartNewProgram: Bool {
        RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count)
    }

    private var isValid: Bool {
        hasValidProgramFields && canStartNewProgram
    }

    // MARK: body

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground().ignoresSafeArea()
                content
            }
            .navigationTitle("Start Setup")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                syncReminderStart(now: .now)
            }
            .onReceive(reminderWindowTimer) { now in
                syncReminderStart(now: now)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(PaperTheme.inkSoft)
                }
            }
            .toolbarBackground(PaperTheme.paper, for: .navigationBar)
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                movementSection
                maxAndGoalSection
                modifierSection
                datesSection
                hoursSection
                blackoutsSection

                if !canStartNewProgram {
                    Text("The Wall is full. End one active exercise before adding another.")
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.accent)
                } else if hasValidProgramFields {
                    Text(previewText)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                }
                Text(reminderStatusText)
                    .font(.system(.caption2, design: .serif))
                    .foregroundStyle(PaperTheme.muted)

                Button { begin() } label: {
                    Text("Start Setup").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: true))
                .disabled(!isValid)
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear(perform: refreshReminderStatus)
    }

    private var movementSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Exercise")
            HStack(spacing: 12) {
                TextField("e.g. pushups", text: $movementName)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                    .onChange(of: movementName) { _, newValue in
                        if let m = matchedMovement(name: newValue) {
                            unitType = m.unitType
                            if maxText.isEmpty {
                                maxText = "\(m.currentMax)"
                            }
                            if goalText.isEmpty {
                                goalText = "\(m.defaultRunGoal)"
                            }
                        }
                    }
                Picker("", selection: $unitType) {
                    Text("reps").tag(UnitType.reps)
                    Text("sec").tag(UnitType.seconds)
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var maxAndGoalSection: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                sectionLabel("Current max")
                HStack {
                    TextField("20", text: $maxText)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.plain)
                        .font(.system(.title3, design: .serif))
                        .foregroundStyle(PaperTheme.ink)
                    Text(unitType.short)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                }
                Divider().background(PaperTheme.inkSoft.opacity(0.4))
            }
            VStack(alignment: .leading, spacing: 6) {
                sectionLabel("Total target")
                HStack {
                    TextField("100", text: $goalText)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.plain)
                        .font(.system(.title3, design: .serif))
                        .foregroundStyle(PaperTheme.ink)
                    Text(unitType.short)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                }
                Divider().background(PaperTheme.inkSoft.opacity(0.4))
            }
        }
    }

    /// Per-block working amount as a fraction of max rep. Lower modifier =
    /// easier sets, more boxes.
    private var modifierSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionLabel("Set size")
                Spacer()
                Text("Each set: \(unitType.formatted(perBlock))")
                    .font(.system(.caption2, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            }
            HStack(spacing: 8) {
                ForEach(modifierChoices, id: \.self) { v in
                    Button {
                        modifier = v
                    } label: {
                        Text("\(Int((v * 100).rounded()))%")
                            .font(.system(.subheadline, design: .serif))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(modifier == v ? PaperTheme.ink : Color.clear)
                            )
                            .foregroundStyle(modifier == v ? PaperTheme.paper : PaperTheme.ink)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(PaperTheme.inkSoft.opacity(0.5), lineWidth: 0.7)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var datesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Dates")
            HStack(spacing: 6) {
                DatePicker("",
                           selection: $startDate,
                           in: Calendar.current.startOfDay(for: .now)...,
                           displayedComponents: .date)
                    .labelsHidden()
                    .onChange(of: startDate) { _, newStart in
                        if endDate < newStart {
                            endDate = newStart
                        }
                        // Re-clamp the active window's start to the new earliest.
                        syncReminderStart(now: .now)
                    }
                Text("→").foregroundStyle(PaperTheme.muted)
                DatePicker("",
                           selection: $endDate,
                           in: startDate...,
                           displayedComponents: .date)
                    .labelsHidden()
                Spacer()
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    /// Active-hours row: minute-precise pickers. Bindings convert the
    /// underlying minute-of-day Int to a Date in today's calendar so we can
    /// use the system `.hourAndMinute` DatePicker.
    private var hoursSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Remind me between")
            HStack(spacing: 18) {
                DatePicker("",
                           selection: minuteBinding(
                                get: { startMinute },
                                set: { newVal in
                                    startTimeWasEdited = true
                                    startMinute = adjustedReminderWindow(startMinute: newVal,
                                                                         endMinute: endMinute,
                                                                         followsCurrentTime: false).startMinute
                                    if endMinute <= startMinute {
                                        endMinute = min(ReminderWindow.latestEndMinute, startMinute + 1)
                                    }
                                }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Text("→").foregroundStyle(PaperTheme.muted)
                DatePicker("",
                           selection: minuteBinding(
                                get: { endMinute },
                                set: { newVal in
                                    endMinute = adjustedReminderWindow(startMinute: startMinute,
                                                                       endMinute: newVal,
                                                                       followsCurrentTime: false).endMinute
                                }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Spacer()
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    /// Bridges an Int minute-of-day field to a Date-typed binding for
    /// `DatePicker(.hourAndMinute)`. The date component is fixed to today;
    /// only hours+minutes matter.
    private func minuteBinding(get: @escaping () -> Int,
                               set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding<Date>(
            get: {
                Calendar.current.startOfDay(for: .now).addingMinuteOfDay(get())
            },
            set: { newDate in
                let cal = Calendar.current
                let h = cal.component(.hour, from: newDate)
                let m = cal.component(.minute, from: newDate)
                set(h * 60 + m)
            }
        )
    }

    private var blackoutsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionLabel("No reminder windows")
                Spacer()
                Button {
                    addBlackout()
                } label: {
                    Label("Add window", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.ink)
                }
            }
            if blackouts.isEmpty {
                Text("No windows added.")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            } else {
                ForEach(blackouts.indices, id: \.self) { i in
                    blackoutRow(index: i)
                }
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    /// One blackout row, addressed by index into `blackouts`. Extracted into
    /// its own builder so the type-checker doesn't have to unify all the
    /// inline closures of a `ForEach($blackouts)` overload at once.
    @ViewBuilder
    private func blackoutRow(index i: Int) -> some View {
        HStack(spacing: 10) {
            DatePicker("",
                       selection: minuteBinding(
                            get: { blackouts[i].startMinute },
                            set: { newVal in
                                let v = max(startMinute, min(newVal, endMinute - 5))
                                blackouts[i].startMinute = v
                                if blackouts[i].endMinute <= v {
                                    blackouts[i].endMinute = min(endMinute, v + 5)
                                }
                            }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
            Text("–").foregroundStyle(PaperTheme.muted)
            DatePicker("",
                       selection: minuteBinding(
                            get: { blackouts[i].endMinute },
                            set: { newVal in
                                blackouts[i].endMinute = max(blackouts[i].startMinute + 5,
                                                              min(newVal, endMinute))
                            }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
            Button {
                blackouts.remove(at: i)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(PaperTheme.inkSoft)
            }
        }
    }

    private func addBlackout() {
        // Place the new blackout around midday inside the active window.
        let mid = (startMinute + endMinute) / 2
        // Snap to the nearest 5-minute boundary for a tidy default.
        let snapped = (mid / 5) * 5
        let s = max(startMinute, min(endMinute - 5, snapped))
        let e = min(endMinute, s + 30)
        blackouts.append(BlackoutDraft(startMinute: s, endMinute: e))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .serif))
            .tracking(1.5)
            .foregroundStyle(PaperTheme.muted)
    }

    private var previewText: String {
        let setWord = blockCount == 1 ? "set" : "sets"
        let span = days == 1 ? "today" : "\(days) days"
        let range = "\(timeOnly(startMinute)) - \(timeOnly(endMinute))"
        return "\(blockCount) \(setWord) · \(unitType.formatted(perBlock)) each · \(span) · reminders \(range)"
    }

    // MARK: actions

    private func refreshReminderStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let text: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                text = "Reminders are on."
            case .denied:
                text = "Reminders are off in Settings."
            case .notDetermined:
                text = "We'll ask for reminder permission when you start."
            @unknown default:
                text = "Reminder permission could not be checked."
            }
            DispatchQueue.main.async {
                reminderStatusText = text
            }
        }
    }

    private func timeOnly(_ minute: Int) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: Calendar.current.startOfDay(for: .now).addingMinuteOfDay(minute))
    }

    private func matchedMovement(name: String) -> MovementProfile? {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return nil }
        return movements.first { $0.name.lowercased() == key }
    }

    private func adjustedReminderWindow(startMinute: Int,
                                        endMinute: Int,
                                        followsCurrentTime: Bool,
                                        now: Date = .now) -> (startMinute: Int, endMinute: Int) {
        let cal = Calendar.current
        guard cal.startOfDay(for: startDate) == cal.startOfDay(for: now) else {
            let start = min(ReminderWindow.latestStartMinute, max(0, startMinute))
            let end = min(ReminderWindow.latestEndMinute, max(endMinute, start + 1))
            return (start, end)
        }
        return ReminderWindow.adjusted(startMinute: startMinute,
                                       endMinute: endMinute,
                                       followsCurrentTime: followsCurrentTime,
                                       now: now,
                                       calendar: cal)
    }

    private func syncReminderStart(now: Date) {
        let adjusted = adjustedReminderWindow(startMinute: startMinute,
                                              endMinute: endMinute,
                                              followsCurrentTime: !startTimeWasEdited,
                                              now: now)
        if adjusted.startMinute != startMinute {
            startMinute = adjusted.startMinute
        }
        if adjusted.endMinute != endMinute {
            endMinute = adjusted.endMinute
        }
        blackouts = AppSettings.clampedNoReminderWindows(blackouts,
                                                         startMinute: startMinute,
                                                         endMinute: endMinute)
    }

    private func begin() {
        let reminderWindow = adjustedReminderWindow(startMinute: startMinute,
                                                    endMinute: endMinute,
                                                    followsCurrentTime: !startTimeWasEdited)
        startMinute = reminderWindow.startMinute
        endMinute = reminderWindow.endMinute
        guard isValid else { return }
        let cleanName = movementName.trimmingCharacters(in: .whitespaces)

        // Reuse or create movement, using the user-supplied max.
        let movement: MovementProfile
        if let existing = matchedMovement(name: cleanName) {
            movement = existing
            movement.unitTypeRaw = unitType.rawValue
            RunActions.updateMax(for: movement, to: maxRep, source: .manualEntry, in: context)
            movement.defaultModifier = modifier
            movement.defaultRunGoal = goal
            movement.defaultPeriodDays = days
            movement.activeStartMinute = reminderWindow.startMinute
            movement.activeEndMinute = reminderWindow.endMinute
        } else {
            movement = MovementProfile(name: cleanName,
                                       unitType: unitType,
                                       currentMax: maxRep,
                                       defaultModifier: modifier,
                                       defaultRunGoal: goal,
                                       defaultPeriodDays: days,
                                       activeStartMinute: reminderWindow.startMinute,
                                       activeEndMinute: reminderWindow.endMinute)
            context.insert(movement)
            RunActions.recordMaxHistory(for: movement, maxValue: maxRep, source: .manualEntry, in: context)
        }

        let cal = Calendar.current
        let runStart: Date = {
            let bod = cal.startOfDay(for: startDate)
            return max(.now, bod)
        }()
        let runEnd: Date = {
            // End at end of the selected end day (start of next day).
            let bod = cal.startOfDay(for: endDate)
            return cal.date(byAdding: .day, value: 1, to: bod) ?? bod.addingTimeInterval(86_400)
        }()

        let bs = blackouts.map { $0.startMinute }
        let be = blackouts.map { $0.endMinute }

        let durationWeeks = max(1, Int((Double(days) / 7.0).rounded(.up)))
        let program = Program(name: cleanName,
                              type: .foundation,
                              movement: movement,
                              durationWeeks: durationWeeks,
                              startingMax: movement.currentMax,
                              modifier: modifier,
                              defaultRunGoal: goal,
                              defaultPeriodDays: days,
                              plannedEndDate: runEnd,
                              defaultBlackoutStartMinutes: bs,
                              defaultBlackoutEndMinutes: be)
        program.startDate = cal.startOfDay(for: startDate)
        context.insert(program)

        let run = Run(movement: movement,
                      program: program,
                      goal: goal,
                      modifier: modifier,
                      workingAmount: perBlock,
                      periodDays: days,
                      activeStartMinute: reminderWindow.startMinute,
                      activeEndMinute: reminderWindow.endMinute,
                      blackoutStartMinutes: bs,
                      blackoutEndMinutes: be,
                      startedAt: runStart,
                      endsAt: runEnd)
        context.insert(run)
        let blocks = Scheduling.generatePaper(for: run, in: context)
        try? context.save()
        NotificationManager.requestAuthorizationIfNeeded { authorized in
            guard authorized else { return }
            NotificationManager.reschedule(
                for: run,
                blocks: blocks,
                soundSlot: NotificationManager.soundSlot(for: run, among: activeRuns + [run])
            )
        }
        onCreated(run.id)
        dismiss()
    }
}
