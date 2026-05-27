//
//  RunDetailView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData
import Combine

struct RunDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var run: Run

    @Query private var allBlocks: [TimeBlock]
    @Query private var allRuns: [Run]
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" })
    private var activeRuns: [Run]
    @State private var now: Date = .now
    @State private var showAbandonConfirm = false
    @State private var showRetestSheet = false
    @State private var showEditProgram = false
    @State private var showRunSetup = false
    @State private var openedRunId: UUID?
    @State private var skipCandidate: TimeBlock?
    @State private var undoCandidate: TimeBlock?
    @State private var recentlyCompletedBlockId: UUID?
    private let timer = Timer.publish(every: AppTiming.activeRunRefreshInterval, on: .main, in: .common).autoconnect()

    init(run: Run) {
        self._run = Bindable(wrappedValue: run)
        let runId = run.id
        self._allBlocks = Query(filter: #Predicate<TimeBlock> { $0.run?.id == runId },
                                sort: [SortDescriptor(\.index, order: .forward)])
    }

    private var blocks: [TimeBlock] { allBlocks }
    private var programRuns: [Run] {
        guard let programId = run.program?.id else { return [] }
        return allRuns
            .filter { $0.program?.id == programId }
            .sorted { $0.startedAt < $1.startedAt }
    }
    private var programHasActiveRun: Bool {
        programRuns.contains { $0.state == .active }
    }
    private var canStartNextRun: Bool {
        guard let program = run.program,
              run.state != .active,
              program.state == .active,
              !programHasActiveRun else {
            return false
        }
        if let endDate = ProgramTimeline.endDate(for: program),
           now >= endDate {
            return false
        }
        return RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count)
    }

    private var completedAmount: Int {
        blocks.filter { $0.state == .completed }.reduce(0) { $0 + ($1.loggedAmount ?? $1.requiredAmount) }
    }
    private var missedAmount: Int {
        blocks.filter { $0.state == .missed }.reduce(0) { $0 + $1.requiredAmount }
    }
    private var glyphTier: GlyphTier {
        GlyphTier.tier(forLifetime: run.movement?.lifetimeVolume ?? 0)
    }

    var body: some View {
        ZStack {
            PaperBackground().ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    PaperCard {
                        VStack(alignment: .leading, spacing: 12) {
                            progressBar
                            PaperGridView(blocks: blocks,
                                          glyphTier: glyphTier,
                                          recentlyCompletedBlockId: recentlyCompletedBlockId,
                                          onLongPress: prepareUndoIfAllowed) { _ in }
                            stats
                        }
                    }
                    .overlay(CompletionFlashOverlay(isVisible: recentlyCompletedBlockId != nil))
                    actions
                }
                .padding(16)
                .padding(.bottom, 72)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedRunId) { id in
            RunDestinationLoader(runId: id)
        }
        .toolbarBackground(PaperTheme.paper, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if run.state == .active {
                        Button("Edit exercise") { showEditProgram = true }
                        Button("End exercise early", role: .destructive) { showAbandonConfirm = true }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(PaperTheme.ink)
                }
            }
        }
        .onAppear {
            let current = Date()
            now = current
            refreshRunState(now: current)
            checkRetestPrompt()
        }
        .onReceive(timer) { current in
            now = current
            refreshRunState(now: current)
            checkRetestPrompt()
        }
        .confirmationDialog("End this exercise early?", isPresented: $showAbandonConfirm, titleVisibility: .visible) {
            Button("End exercise", role: .destructive) { abandon() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("This setup will stay on the Shelf as history.")
        }
        .sheet(isPresented: $showRetestSheet) {
            if let m = run.movement {
                RetestSheet(movement: m)
            }
        }
        .sheet(isPresented: $showEditProgram) {
            EditActiveProgramView(run: run)
        }
        .sheet(isPresented: $showRunSetup) {
            if let program = run.program {
                ProgramRunSetupView(program: program,
                                    activeRunCount: activeRuns.count) { runId in
                    openedRunId = runId
                }
            }
        }
        .confirmationDialog("Skip this set?", isPresented: skipConfirmBinding, titleVisibility: .visible) {
            Button("Skip set", role: .destructive) {
                if let skipCandidate {
                    skip(block: skipCandidate)
                }
                skipCandidate = nil
            }
            Button("Keep set", role: .cancel) {
                skipCandidate = nil
            }
        } message: {
            Text("Skip only when you intentionally want this set counted as handled.")
        }
        .confirmationDialog("Undo this set?", isPresented: undoConfirmBinding, titleVisibility: .visible) {
            Button("Undo logged set", role: .destructive) {
                if let undoCandidate {
                    undo(block: undoCandidate)
                }
                undoCandidate = nil
            }
            Button("Keep set", role: .cancel) {
                undoCandidate = nil
            }
        } message: {
            Text("This puts the current set back while its time window is still open.")
        }
    }

    // MARK: header
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let programName = run.visibleProgramName {
                Text(programName.uppercased())
                    .font(.system(.caption, design: .serif))
                    .tracking(2)
                    .foregroundStyle(PaperTheme.muted)
            }
            Text(run.movement?.name ?? "Exercise")
                .font(PaperTheme.serifLarge)
                .foregroundStyle(PaperTheme.ink)
        }
    }

    // MARK: progress
    private var progressBar: some View {
        let total = run.goal
        let done = completedAmount
        let missed = missedAmount
        let pct = total > 0 ? Double(done) / Double(total) : 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(done) / \(total)")
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Spacer()
                if missed > 0 {
                    Text("\(missed) missed")
                        .font(.caption)
                        .foregroundStyle(PaperTheme.muted)
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(PaperTheme.paperEdge.opacity(0.6)).frame(height: 4)
                    Rectangle().fill(PaperTheme.ink).frame(width: g.size.width * pct, height: 4)
                }
            }
            .frame(height: 4)
            .animation(PaperMotion.setComplete, value: completedAmount)
        }
    }

    private var stats: some View {
        HStack(alignment: .top, spacing: 0) {
            stat(label: "Set size", value: "\(Int((run.modifier * 100).rounded()))%")
            Divider().frame(height: 28)
            stat(label: "Sets", value: "\(blocks.count)")
            Divider().frame(height: 28)
            stat(label: "Ends", value: endsLabel)
        }
        .padding(.top, 4)
    }

    /// Last block's window end if available, falling back to the run's nominal `endsAt`.
    private var endsLabel: String {
        let end = blocks.last?.endTime ?? run.endsAt
        let f = DateFormatter()
        if Calendar.current.isDateInToday(end) {
            f.dateFormat = "h:mma"
            return "\(f.string(from: end).uppercased()) TODAY"
        } else {
            f.dateFormat = "MM/dd h:mma"
            return f.string(from: end).uppercased()
        }
    }

    private func stat(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(.caption2, design: .serif))
                .tracking(1.5)
                .foregroundStyle(PaperTheme.muted)
                .lineLimit(1)
            Text(value)
                .font(.system(.callout, design: .serif))
                .foregroundStyle(PaperTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: actions
    @ViewBuilder
    private var actions: some View {
        if run.state == .active, let active = blocks.first(where: { $0.state == .active }) {
            VStack(spacing: 10) {
                Text("Current set")
                    .font(.system(.caption, design: .serif))
                    .tracking(2)
                    .foregroundStyle(PaperTheme.muted)
                Text(unitAmountLabel(active.requiredAmount))
                    .font(.system(size: 44, weight: .semibold, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                HStack {
                    Button {
                        skipCandidate = active
                    } label: {
                        Text("Skip set").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle(filled: false))
                    .frame(width: 118)
                    SlideToLogSetButton {
                        log(block: active)
                    }
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 6).fill(PaperTheme.paper)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(PaperTheme.ink, lineWidth: 0.7))
            )
            .overlay(CompletionFlashOverlay(isVisible: recentlyCompletedBlockId != nil))
        } else if run.state == .active {
            if let next = blocks.first(where: { $0.state == .upcoming }) {
                VStack(spacing: 4) {
                    Text("Next set at \(timeOnly(next.startTime))")
                        .font(.system(.callout, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                    CountdownLabel(end: next.startTime, purpose: .nextSet)
                        .font(.caption)
                        .foregroundStyle(PaperTheme.accent)
                }
                .padding(.top, 8)
                .frame(maxWidth: .infinity)
            } else {
                Text("All sets handled.")
                    .font(.system(.callout, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: 6) {
                Text(stateText)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(inactiveRunDetailText)
                    .font(.caption).foregroundStyle(PaperTheme.muted)
                if canStartNextRun {
                    Button {
                        showRunSetup = true
                    } label: {
                        Text("Continue Setup")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle(filled: true))
                    .padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private var stateText: String {
        switch run.state {
        case .completed: return "Work complete."
        case .expired: return "Work ended."
        case .abandoned: return "Work abandoned."
        case .replaced: return "Work replaced."
        case .active: return ""
        }
    }

    private var inactiveRunDetailText: String {
        guard let program = run.program else { return "This work is archived." }
        if program.state == .abandoned {
            return "This setup has ended."
        }
        if program.state == .completed {
            return "This setup is complete."
        }
        if programHasActiveRun {
            return "The current work is already on The Wall."
        }
        if let endDate = ProgramTimeline.endDate(for: program),
           now >= endDate {
            return "The setup timeline is complete."
        }
        if !RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count) {
            return "The Wall is full. End another active exercise before continuing."
        }
        return "Continue this setup with fresh work."
    }

    private func log(block b: TimeBlock) {
        if RunActions.log(block: b, in: context) != nil {
            showCompletion(for: b.id)
        }
        if run.state != .active { checkRetestPrompt() }
    }

    private func skip(block b: TimeBlock) {
        RunActions.skip(block: b, in: context)
        if run.state != .active { checkRetestPrompt() }
    }

    private func prepareUndoIfAllowed(block: TimeBlock) {
        guard currentUndoableCompletedBlock?.id == block.id else { return }
        undoCandidate = block
    }

    private func undo(block: TimeBlock) {
        if RunActions.undoCurrentCompletedBlock(
            block,
            now: .now,
            in: context,
            soundSlot: NotificationManager.soundSlot(for: run, among: activeRuns)
        ) {
            recentlyCompletedBlockId = nil
        }
    }

    private var currentUndoableCompletedBlock: TimeBlock? {
        guard let lastCompleted = blocks
            .filter({ $0.state == .completed })
            .sorted(by: { $0.index < $1.index })
            .last,
            now >= lastCompleted.startTime,
            now < lastCompleted.endTime else {
            return nil
        }
        return lastCompleted
    }

    private func showCompletion(for blockId: UUID) {
        withAnimation(PaperMotion.setComplete) {
            recentlyCompletedBlockId = blockId
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            if recentlyCompletedBlockId == blockId {
                withAnimation(PaperMotion.quickFade) {
                    recentlyCompletedBlockId = nil
                }
            }
        }
    }

    private func abandon() {
        RunActions.abandon(run: run, in: context)
        checkRetestPrompt()
        dismiss()
    }

    private func checkRetestPrompt() {
        guard let m = run.movement else { return }
        let threshold = run.program?.retestEveryRuns ?? 10
        if m.runsWithCurrentMax >= m.lastRetestPromptCount + threshold && run.state != .active {
            showRetestSheet = true
            m.lastRetestPromptCount = m.runsWithCurrentMax
            persist()
        }
    }

    private func refreshRunState(now: Date) {
        RunActions.refresh(run: run, blocks: blocks, now: now, in: context)
    }

    private func persist() { try? context.save() }

    private func shortDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MMM d, h:mm a"
        return f.string(from: d)
    }
    private func timeOnly(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f.string(from: d)
    }

    private func unitAmountLabel(_ amount: Int) -> String {
        run.movement?.unitType.formatted(amount) ?? "\(amount) \(amount == 1 ? "rep" : "reps")"
    }

    private var skipConfirmBinding: Binding<Bool> {
        Binding(
            get: { skipCandidate != nil },
            set: { isPresented in
                if !isPresented { skipCandidate = nil }
            }
        )
    }

    private var undoConfirmBinding: Binding<Bool> {
        Binding(
            get: { undoCandidate != nil },
            set: { isPresented in
                if !isPresented { undoCandidate = nil }
            }
        )
    }
}

struct InkButtonStyle: ButtonStyle {
    let filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .serif))
            .padding(.vertical, 10)
            .padding(.horizontal, 14)
            .foregroundStyle(filled ? PaperTheme.paper : PaperTheme.ink)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(filled ? PaperTheme.ink : Color.clear)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.ink, lineWidth: 0.8))
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct RetestSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let movement: MovementProfile
    @State private var newMaxText: String = ""

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground().ignoresSafeArea()
                VStack(alignment: .leading, spacing: 16) {
                    Text("Time to retest?")
                        .font(PaperTheme.serifTitle)
                        .foregroundStyle(PaperTheme.ink)
                    Text("You've logged a lot at this level. Want to set a new max for **\(movement.name)**?")
                        .font(.system(.body, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                    Text("Current max: \(movement.currentMax)")
                        .foregroundStyle(PaperTheme.muted)
                    HStack {
                        Text("New max")
                        TextField(String(movement.currentMax), text: $newMaxText)
                            .keyboardType(.numberPad)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Button("Skip for now") { dismiss() }
                            .buttonStyle(InkButtonStyle(filled: false))
                        Spacer()
                        Button("Save") { save() }
                            .buttonStyle(InkButtonStyle(filled: true))
                            .disabled(Int(newMaxText) == nil)
                    }
                    Spacer()
                }
                .padding(20)
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func save() {
        guard let v = Int(newMaxText), v > 0 else { return }
        RunActions.updateMax(for: movement, to: v, source: .retest, in: context)
        try? context.save()
        dismiss()
    }
}
