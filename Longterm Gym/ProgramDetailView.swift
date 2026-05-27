//
//  ProgramDetailView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData
import Combine

struct ProgramDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var program: Program
    @Query private var allRuns: [Run]
    @Query private var allBlocks: [TimeBlock]
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" })
    private var activeRuns: [Run]
    @State private var showRunSetup = false
    @State private var openedRunId: UUID?
    @State private var showingDeleteConfirm = false
    @State private var now: Date = .now

    init(program: Program) {
        self._program = Bindable(wrappedValue: program)
        let programId = program.id
        self._allRuns = Query(filter: #Predicate<Run> { $0.program?.id == programId },
                              sort: [SortDescriptor(\Run.startedAt, order: .reverse)])
    }

    private var runs: [Run] { allRuns }
    private var blocks: [TimeBlock] {
        let runIds = Set(runs.map(\.id))
        return allBlocks.filter { block in
            guard let run = block.run else { return false }
            return runIds.contains(run.id)
        }
    }
    private var activeProgramRun: Run? {
        runs.first { $0.state == .active }
    }
    private var timelineComplete: Bool {
        guard let end = ProgramTimeline.endDate(for: program) else { return false }
        return now >= end
    }
    private var canStartRun: Bool {
        program.state == .active
        && activeProgramRun == nil
        && !timelineComplete
        && RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count)
    }
    private var canRepeatSetup: Bool {
        program.movement != nil
        && activeProgramRun == nil
        && RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count)
    }
    private var setupMode: ProgramRunSetupMode {
        canStartRun ? .continueProgram : .repeatFromShelf
    }

    var body: some View {
        ZStack {
            PaperBackground().ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PaperCard { setupPanel }
                    PaperCard { runHistory }
                }
                .padding(16)
                .padding(.bottom, 72)
            }
        }
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedRunId) { id in
            RunDestinationLoader(runId: id)
        }
        .sheet(isPresented: $showRunSetup) {
            ProgramRunSetupView(program: program,
                                activeRunCount: activeRuns.count,
                                mode: setupMode) { runId in
                openedRunId = runId
            }
        }
        .confirmationDialog("Delete saved setup?",
                            isPresented: $showingDeleteConfirm,
                            titleVisibility: .visible) {
            Button("Delete setup", role: .destructive) {
                deleteSavedSetup()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes this saved setup and its history. The exercise stays.")
        }
        .onAppear {
            now = .now
        }
    }

    private var setupPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Saved setup")
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Spacer()
                if activeProgramRun != nil {
                    Text("On Wall")
                        .font(.system(.caption2, design: .serif).weight(.semibold))
                        .tracking(1.1)
                        .foregroundStyle(PaperTheme.ink)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(Capsule().fill(PaperTheme.paperEdge.opacity(0.5)))
                }
            }

            setupSnapshot

            if activeProgramRun != nil {
                wallStatusLine
            } else {
                Button {
                    showRunSetup = true
                } label: {
                    Text(primaryButtonTitle).frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: true))
                .disabled(!canRepeatSetup)
            }

            if let blockedText {
                Text(blockedText)
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            }

            if canDeleteSetup {
                Divider().background(PaperTheme.paperEdge)
                Button(role: .destructive) {
                    showingDeleteConfirm = true
                } label: {
                    Label("Delete setup", systemImage: "trash")
                        .font(.system(.subheadline, design: .serif))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: false))
                .foregroundStyle(PaperTheme.accent)
                .accessibilityLabel("Delete setup")
            }
        }
    }

    private var setupSnapshot: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                snapshotStat("Max", unitAmount(maxValue))
                snapshotStat("Set size", "\(Int((snapshotModifier * 100).rounded()))%")
            }
            Divider().background(PaperTheme.paperEdge)
            HStack(alignment: .top, spacing: 12) {
                snapshotStat("Duration", durationLabel)
                snapshotStat("Total", unitAmount(snapshotGoal))
            }
        }
        .padding(.top, 2)
    }

    private var runHistory: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("History")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            if runs.isEmpty {
                Text("No history yet.")
                    .font(.caption)
                    .foregroundStyle(PaperTheme.muted)
            } else {
                ForEach(runs, id: \.id) { run in
                    Button {
                        openedRunId = run.id
                    } label: {
                        HStack {
                            Text(shortDate(run.startedAt))
                                .font(.system(.subheadline, design: .serif))
                                .foregroundStyle(PaperTheme.ink)
                            Spacer()
                            Text(unitAmount(run.goal))
                                .font(.caption)
                                .foregroundStyle(PaperTheme.inkSoft)
                            Text("· \(runStateLabel(run.state))")
                                .font(.caption)
                                .foregroundStyle(PaperTheme.muted)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(PaperTheme.muted)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
        }
    }

    private var blockedText: String? {
        if program.state == .completed || timelineComplete {
            return canRepeatSetup ? nil : "This setup's date range is complete."
        }
        if program.state == .abandoned {
            return canRepeatSetup ? nil : "This setup has ended."
        }
        if activeProgramRun != nil {
            return nil
        }
        if !RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count) {
            return "The Wall is full. End another active setup before continuing."
        }
        return nil
    }

    private var canDeleteSetup: Bool {
        activeProgramRun == nil
    }

    private var primaryButtonTitle: String {
        "Put on Wall"
    }

    private var wallStatusLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.grid.3x3")
                .font(.caption)
                .foregroundStyle(PaperTheme.inkSoft)
            Text("Current work is on The Wall.")
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            Spacer()
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(PaperTheme.paper.opacity(0.72))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.paperEdge, lineWidth: 0.7))
        )
    }

    private var latestRun: Run? { runs.first }

    private var snapshotGoal: Int {
        latestRun?.goal ?? program.defaultRunGoal
    }

    private var snapshotPeriodDays: Int {
        latestRun?.periodDays ?? program.defaultPeriodDays
    }

    private var snapshotModifier: Double {
        latestRun?.modifier ?? program.modifier
    }

    private var maxValue: Int {
        if let movement = program.movement {
            return movement.currentMax
        }
        return program.startingMax
    }

    private var durationLabel: String {
        snapshotPeriodDays == 1 ? "1 day" : "\(snapshotPeriodDays) days"
    }

    private func snapshotStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(.caption2, design: .serif))
                .tracking(1.4)
                .foregroundStyle(PaperTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.system(.callout, design: .serif))
                .foregroundStyle(PaperTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func unitAmount(_ value: Int) -> String {
        program.movement?.unitType.formatted(value) ?? "\(value)"
    }

    private func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, h:mm a"
        return formatter.string(from: date)
    }

    private func runStateLabel(_ state: RunState) -> String {
        switch state {
        case .active: return "On Wall"
        case .completed: return "Complete"
        case .expired: return "Ended"
        case .abandoned: return "Archived"
        case .replaced: return "Replaced"
        }
    }

    private func deleteSavedSetup() {
        let deleted = RunActions.deleteSavedSetup(program,
                                                  runs: runs,
                                                  blocks: blocks,
                                                  in: context)
        if deleted {
            dismiss()
        }
    }
}

struct ProgramDestinationLoader: View {
    let programId: UUID
    @Query private var programs: [Program]

    init(programId: UUID) {
        self.programId = programId
        self._programs = Query(filter: #Predicate<Program> { $0.id == programId })
    }

    var body: some View {
        if let program = programs.first {
            ProgramDetailView(program: program)
        } else {
            ZStack {
                PaperBackground().ignoresSafeArea()
                Text("Setup not found.")
                    .foregroundStyle(PaperTheme.muted)
            }
        }
    }
}

enum ProgramRunSetupMode {
    case continueProgram
    case repeatFromShelf
}

struct ProgramRunSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" })
    private var activeRuns: [Run]
    let program: Program
    let activeRunCount: Int
    let mode: ProgramRunSetupMode
    let onStarted: (UUID) -> Void

    @State private var goalText: String
    @State private var maxText: String
    @State private var periodDaysText: String
    @State private var modifier: Double
    @State private var startMinute: Int
    @State private var endMinute: Int
    @State private var blackouts: [BlackoutDraft]
    @State private var startTimeWasEdited = false

    private let modifierChoices: [Double] = [0.2, 0.3, 0.4, 0.5]
    private let reminderWindowTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    init(program: Program,
         activeRunCount: Int,
         mode: ProgramRunSetupMode = .continueProgram,
         onStarted: @escaping (UUID) -> Void) {
        self.program = program
        self.activeRunCount = activeRunCount
        self.mode = mode
        self.onStarted = onStarted
        let config = ProgramRunConfig.saved(for: program)
        _goalText = State(initialValue: "\(config?.goal ?? program.defaultRunGoal)")
        _maxText = State(initialValue: "\(config?.maxValue ?? program.movement?.currentMax ?? 1)")
        _periodDaysText = State(initialValue: "\(config?.periodDays ?? program.defaultPeriodDays)")
        _modifier = State(initialValue: config?.modifier ?? program.modifier)
        let window = ReminderWindow.initial(
            savedEndMinute: config?.activeEndMinute ?? AppSettings.defaultEndMinute
        )
        _startMinute = State(initialValue: window.startMinute)
        _endMinute = State(initialValue: window.endMinute)
        _blackouts = State(initialValue: zip(config?.blackoutStartMinutes ?? [],
                                             config?.blackoutEndMinutes ?? []).map {
            BlackoutDraft(startMinute: $0.0, endMinute: $0.1)
        })
    }

    private var goal: Int { Int(goalText) ?? 0 }
    private var maxValue: Int { Int(maxText) ?? 0 }
    private var periodDays: Int { Int(periodDaysText) ?? 0 }
    private var perSet: Int {
        Scheduling.workingAmount(max: maxValue, modifier: modifier)
    }
    private var blockCount: Int {
        guard goal > 0, maxValue > 0 else { return 0 }
        return Scheduling.totalBlocks(goal: goal, workingAmount: perSet)
    }
    private var isValid: Bool {
        goal > 0
        && maxValue > 0
        && periodDays > 0
        && endMinute > startMinute
        && RunActions.canStartActiveRun(currentActiveRunCount: activeRunCount)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground().ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        targetSection
                        maxSection
                        runLengthSection
                        setSizeSection
                        reminderSection
                        pauseSection
                        Text(previewText)
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(PaperTheme.muted)
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(navigationTitle)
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
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(startButtonTitle) { startRun() }
                        .disabled(!isValid)
                }
            }
        }
    }

    private var navigationTitle: String {
        "Put on Wall"
    }

    private var startButtonTitle: String {
        "Start"
    }

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Total target")
            HStack {
                TextField("100", text: $goalText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(program.movement?.unitType.short ?? "reps")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var maxSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Current max")
            HStack {
                TextField("20", text: $maxText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(program.movement?.unitType.short ?? "reps")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var runLengthSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Work length")
            HStack {
                TextField("5", text: $periodDaysText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(periodDays == 1 ? "day" : "days")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var setSizeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionLabel("Set size")
                Spacer()
                Text("Each set: \(program.movement?.unitType.formatted(perSet) ?? "\(perSet)")")
                    .font(.system(.caption2, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            }
            HStack(spacing: 8) {
                ForEach(modifierChoices, id: \.self) { value in
                    Button {
                        modifier = value
                    } label: {
                        Text("\(Int((value * 100).rounded()))%")
                            .font(.system(.subheadline, design: .serif))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(modifier == value ? PaperTheme.ink : Color.clear)
                            )
                            .foregroundStyle(modifier == value ? PaperTheme.paper : PaperTheme.ink)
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

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Remind me between")
            HStack(spacing: 18) {
                DatePicker("",
                           selection: minuteBinding(
                            get: { startMinute },
                            set: { newValue in
                                startTimeWasEdited = true
                                startMinute = ReminderWindow.adjusted(startMinute: newValue,
                                                                      endMinute: endMinute,
                                                                      followsCurrentTime: false).startMinute
                                if endMinute <= startMinute {
                                    endMinute = min(ReminderWindow.latestEndMinute, startMinute + 1)
                                }
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Text("->").foregroundStyle(PaperTheme.muted)
                DatePicker("",
                           selection: minuteBinding(
                            get: { endMinute },
                            set: { newValue in
                                endMinute = ReminderWindow.adjusted(startMinute: startMinute,
                                                                    endMinute: newValue,
                                                                    followsCurrentTime: false).endMinute
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Spacer()
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var pauseSection: some View {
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
                ForEach(blackouts.indices, id: \.self) { index in
                    blackoutRow(index: index)
                }
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private func blackoutRow(index: Int) -> some View {
        HStack(spacing: 10) {
            DatePicker("",
                       selection: minuteBinding(
                        get: { blackouts[index].startMinute },
                        set: { newValue in
                            let value = max(startMinute, min(newValue, endMinute - 5))
                            blackouts[index].startMinute = value
                            if blackouts[index].endMinute <= value {
                                blackouts[index].endMinute = min(endMinute, value + 5)
                            }
                        }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
            Text("-").foregroundStyle(PaperTheme.muted)
            DatePicker("",
                       selection: minuteBinding(
                        get: { blackouts[index].endMinute },
                        set: { newValue in
                            blackouts[index].endMinute = max(blackouts[index].startMinute + 5,
                                                              min(newValue, endMinute))
                        }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
            Button {
                blackouts.remove(at: index)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(PaperTheme.inkSoft)
            }
        }
    }

    private var previewText: String {
        guard isValid else { return "Saved setup is ready." }
        let setWord = blockCount == 1 ? "set" : "sets"
        let amount = program.movement?.unitType.formatted(perSet) ?? "\(perSet)"
        return "\(blockCount) \(setWord) - \(amount) each. This goes on The Wall."
    }

    private func minuteBinding(get: @escaping () -> Int,
                               set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding<Date>(
            get: { Calendar.current.startOfDay(for: .now).addingMinuteOfDay(get()) },
            set: { newDate in
                let cal = Calendar.current
                set(cal.component(.hour, from: newDate) * 60 + cal.component(.minute, from: newDate))
            }
        )
    }

    private func addBlackout() {
        let mid = (startMinute + endMinute) / 2
        let snapped = (mid / 5) * 5
        let start = max(startMinute, min(endMinute - 5, snapped))
        blackouts.append(BlackoutDraft(startMinute: start, endMinute: min(endMinute, start + 30)))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .serif))
            .tracking(1.5)
            .foregroundStyle(PaperTheme.muted)
    }

    private func syncReminderStart(now: Date) {
        let adjusted = ReminderWindow.adjusted(startMinute: startMinute,
                                               endMinute: endMinute,
                                               followsCurrentTime: !startTimeWasEdited,
                                               now: now)
        if adjusted.startMinute != startMinute {
            startMinute = adjusted.startMinute
        }
        if adjusted.endMinute != endMinute {
            endMinute = adjusted.endMinute
        }
    }

    private func startRun() {
        let reminderWindow = ReminderWindow.adjusted(startMinute: startMinute,
                                                     endMinute: endMinute,
                                                     followsCurrentTime: !startTimeWasEdited)
        startMinute = reminderWindow.startMinute
        endMinute = reminderWindow.endMinute
        let config = ProgramRunConfig(goal: goal,
                                      modifier: modifier,
                                      periodDays: periodDays,
                                      activeStartMinute: reminderWindow.startMinute,
                                      activeEndMinute: reminderWindow.endMinute,
                                      blackoutStartMinutes: blackouts.map(\.startMinute),
                                      blackoutEndMinutes: blackouts.map(\.endMinute),
                                      maxValue: maxValue)
        let started: (run: Run, blocks: [TimeBlock])?
        switch mode {
        case .continueProgram:
            started = RunActions.startRun(for: program,
                                          configuration: config,
                                          activeRunCount: activeRunCount,
                                          in: context)
        case .repeatFromShelf:
            started = RunActions.repeatProgram(from: program,
                                               configuration: config,
                                               activeRunCount: activeRunCount,
                                               in: context)
        }
        guard let started else {
            return
        }
        NotificationManager.requestAuthorizationIfNeeded { authorized in
            guard authorized else { return }
            NotificationManager.reschedule(
                for: started.run,
                blocks: started.blocks,
                soundSlot: NotificationManager.soundSlot(for: started.run, among: activeRuns + [started.run])
            )
        }
        onStarted(started.run.id)
        dismiss()
    }
}
