//
//  WallView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData
import Combine

struct WallView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" },
           sort: [SortDescriptor(\Run.startedAt, order: .reverse)])
    private var activeRuns: [Run]
    /// Only blocks belonging to active runs — keeps the wall snappy as the
    /// binder grows.
    @Query(filter: #Predicate<TimeBlock> { $0.run?.stateRaw == "active" })
    private var allBlocks: [TimeBlock]

    @State private var showStart = false
    @State private var pendingCreatedRunId: UUID?
    @State private var highlightedRunId: UUID?
    @State private var createdNoticeRunId: UUID?
    @State private var openedRunId: UUID?
    @State private var pendingUndo: SetActionUndo?
    @State private var recentlyCompletedBlockId: UUID?
    @State private var now: Date = .now
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ZStack {
                PaperTheme.wallBg.ignoresSafeArea()
                if activeRuns.isEmpty {
                    emptyState
                } else {
                    content
                }
            }
            .navigationTitle("The Wall")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(PaperTheme.wallBg, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showStart = true
	                    } label: {
	                        Image(systemName: "plus.circle.fill")
	                            .font(.title2)
	                            .foregroundStyle(PaperTheme.ink)
	                    }
	                    .disabled(!canStartNewProgram)
	                    .opacity(canStartNewProgram ? 1 : 0.45)
	                }
	            }
            .sheet(isPresented: $showStart, onDismiss: highlightCreatedRunIfNeeded) {
                BeginProgramView { id in
                    pendingCreatedRunId = id
                }
            }
            .navigationDestination(item: $openedRunId) { id in
                RunDestinationLoader(runId: id)
            }
            .onAppear {
                tickAll()
                syncNotifications()
            }
            .onReceive(timer) { _ in
                now = .now
                if tickAll() {
                    syncNotifications()
                }
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let notice = startNoticeText {
                    Text(notice)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                reminderStatusLine
                if let pendingUndo {
                    UndoBanner(message: pendingUndo.message) {
                        RunActions.undo(pendingUndo, in: context)
                        self.pendingUndo = nil
                        syncNotifications()
                    }
                }
                ForEach(orderedRuns, id: \.id) { run in
                    WallPaperCard(
                        run: run,
                        blocks: blocks(for: run),
                        isHighlighted: highlightedRunId == run.id,
                        isSecondary: hasActiveSet && run.id != primaryActionRunId,
                        recentlyCompletedBlockId: recentlyCompletedBlockId,
                        onOpen: { openedRunId = run.id },
                        onLog: { block in log(block) },
                        onSkip: { block in skip(block) }
                    )
                }
                if activeRuns.count >= 4 {
                    Text("4 active programs. Archive one in Binder to add another.")
                        .font(.caption).foregroundStyle(PaperTheme.muted)
                        .padding(.top, 6)
                }
            }
            .padding(16)
            .padding(.bottom, 72)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Tiny sets,")
                .font(.system(.largeTitle, design: .serif))
                .foregroundStyle(PaperTheme.ink)
            Text("across real life.")
                .font(.system(.largeTitle, design: .serif))
                .foregroundStyle(PaperTheme.ink)
            Text("Start a program and The Wall will keep the next set in front of you.")
                .multilineTextAlignment(.center)
                .font(.system(.body, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
                .padding(.top, 4)
            Button {
                showStart = true
            } label: {
                Text("Start Program")
                    .frame(minWidth: 140)
            }
            .buttonStyle(InkButtonStyle(filled: true))
            .padding(.top, 8)
            Spacer()
        }
        .padding(32)
    }

	    private var orderedRuns: [Run] {
	        activeRuns.sorted { lhs, rhs in
	            urgency(lhs) < urgency(rhs)
	        }
	    }

	    private var canStartNewProgram: Bool {
	        RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count)
	    }

    private var hasActiveSet: Bool {
        activeRuns.contains { run in
            blocks(for: run).contains { $0.state == .active }
        }
    }

    private var primaryActionRunId: UUID? {
        orderedRuns.first { run in
            blocks(for: run).contains { $0.state == .active }
        }?.id
    }

	    @ViewBuilder
	    private var reminderStatusLine: some View {
	        if let fireDate = nextReminderFireDate {
	            Text("Reminders on · next at \(short(fireDate))")
	                .font(.system(.caption, design: .serif))
	                .foregroundStyle(PaperTheme.muted)
	                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
    }

    private var nextReminder: TimeBlock? {
        var candidates: [TimeBlock] = []
        for run in activeRuns {
            candidates.append(contentsOf: blocks(for: run).filter { block in
                block.state == .active || block.state == .upcoming
            })
        }
	        return candidates.sorted { $0.startTime < $1.startTime }.first
	    }

	    private var nextReminderFireDate: Date? {
	        nextReminder.flatMap { NotificationManager.reminderFireDate(for: $0) }
	    }

	    private var startNoticeText: String? {
	        guard let id = createdNoticeRunId,
	              let run = activeRuns.first(where: { $0.id == id }),
	              let first = blocks(for: run).first(where: { $0.state == .active || $0.state == .upcoming }) else {
	            return nil
	        }
	        let fireDate = NotificationManager.reminderFireDate(for: first) ?? first.startTime
	        return "Program started. First reminder at \(short(fireDate))."
	    }

    private func urgency(_ run: Run) -> TimeInterval {
        let bs = blocks(for: run)
        if let active = bs.first(where: { $0.state == .active }) {
            return active.endTime.timeIntervalSinceNow
        }
        if let next = bs.first(where: { $0.state == .upcoming }) {
            return next.startTime.timeIntervalSinceNow + 1_000_000
        }
        return 10_000_000
    }

    private func blocks(for run: Run) -> [TimeBlock] {
        allBlocks.filter { $0.run?.id == run.id }.sorted { $0.index < $1.index }
    }

	    @discardableResult
	    private func tickAll() -> Bool {
	        var changed = false
	        for run in activeRuns {
	            if RunActions.refresh(run: run, blocks: blocks(for: run), in: context) { changed = true }
	        }
	        return changed
	    }

    private func syncNotifications() {
        guard activeRuns.contains(where: { $0.state == .active }) else { return }
        NotificationManager.requestAuthorizationIfNeeded { authorized in
            guard authorized else { return }
            for run in activeRuns where run.state == .active {
                NotificationManager.reschedule(for: run, blocks: blocks(for: run))
            }
        }
    }

    private func highlightCreatedRunIfNeeded() {
        guard let id = pendingCreatedRunId else { return }
        pendingCreatedRunId = nil
        DispatchQueue.main.async {
            highlightedRunId = id
            createdNoticeRunId = id
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                if highlightedRunId == id {
                    highlightedRunId = nil
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                if createdNoticeRunId == id {
                    createdNoticeRunId = nil
                }
            }
        }
    }

    private func log(_ block: TimeBlock) {
        guard let undo = RunActions.log(block: block, in: context) else { return }
        showCompletion(for: block.id)
        showUndo(undo)
        syncNotifications()
    }

    private func skip(_ block: TimeBlock) {
        guard let undo = RunActions.skip(block: block, in: context) else { return }
        showUndo(undo)
        syncNotifications()
    }

    private func showUndo(_ undo: SetActionUndo) {
        pendingUndo = undo
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            if pendingUndo?.id == undo.id {
                pendingUndo = nil
            }
        }
    }

    private func showCompletion(for blockId: UUID) {
        recentlyCompletedBlockId = blockId
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            if recentlyCompletedBlockId == blockId {
                recentlyCompletedBlockId = nil
            }
        }
    }

    private func short(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f.string(from: d)
    }
}

/// Resolves a `Run` by id and renders `RunDetailView`. Lets us drive
/// navigation off a `UUID` (a value-type id), avoiding holding a
/// `SwiftData @Model` reference in `@State`.
struct RunDestinationLoader: View {
    let runId: UUID
    @Query private var runs: [Run]

    init(runId: UUID) {
        self.runId = runId
        self._runs = Query(filter: #Predicate<Run> { $0.id == runId })
    }

    var body: some View {
        if let run = runs.first {
            RunDetailView(run: run)
        } else {
            ZStack {
                PaperBackground().ignoresSafeArea()
                Text("Program not found.").foregroundStyle(PaperTheme.muted)
            }
        }
    }
}

private struct WallPaperCard: View {
    let run: Run
    let blocks: [TimeBlock]
    let isHighlighted: Bool
    let isSecondary: Bool
    let recentlyCompletedBlockId: UUID?
    let onOpen: () -> Void
    let onLog: (TimeBlock) -> Void
    let onSkip: (TimeBlock) -> Void
    @State private var skipCandidate: TimeBlock?

    private var completed: Int { blocks.filter { $0.state == .completed }.count }
    private var total: Int { blocks.count }
    private var glyphTier: GlyphTier { GlyphTier.tier(forLifetime: run.movement?.lifetimeVolume ?? 0) }
    private var activeBlock: TimeBlock? { blocks.first(where: { $0.state == .active }) }
    private var nextBlock: TimeBlock? { blocks.first(where: { $0.state == .upcoming }) }
    private var isCompletionFlashVisible: Bool {
        guard let recentlyCompletedBlockId else { return false }
        return blocks.contains { $0.id == recentlyCompletedBlockId }
    }

    var body: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 12) {
                // Header + grid are one large tap target. Wrapped in a plain
                // Button so the whole region (including gaps between boxes)
                // reliably opens the run — avoids the SwiftUI
                // `.allowsHitTesting(false) + .onTapGesture` modifier pitfall
                // we hit before. The inner Done/Skip buttons are siblings,
                // so they keep their own taps.
                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: 12) {
                        header
                        if !isSecondary || isCompletionFlashVisible {
                            PaperGridView(blocks: blocks,
                                          glyphTier: glyphTier,
                                          recentlyCompletedBlockId: recentlyCompletedBlockId) { _ in }
                                .allowsHitTesting(false)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let active = activeBlock, !isSecondary {
                    actionRow(active: active)
                } else {
                    Button(action: onOpen) {
                        footerLine.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(PaperTheme.accent.opacity(isHighlighted ? 0.95 : 0), lineWidth: isHighlighted ? 1.5 : 0)
        )
        .overlay(CompletionFlashOverlay(isVisible: isCompletionFlashVisible))
        .shadow(color: PaperTheme.accent.opacity(isHighlighted ? 0.18 : 0), radius: 10, x: 0, y: 2)
        .opacity(isSecondary && !isCompletionFlashVisible ? 0.84 : 1)
        .confirmationDialog("Skip this set?", isPresented: skipConfirmBinding, titleVisibility: .visible) {
            Button("Skip set", role: .destructive) {
                if let skipCandidate {
                    onSkip(skipCandidate)
                }
                skipCandidate = nil
            }
            Button("Keep set", role: .cancel) {
                skipCandidate = nil
            }
        } message: {
            Text("Skip only when you intentionally want this set counted as handled.")
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                if let programName = run.visibleProgramName {
                    Text(programName.uppercased())
                        .font(.system(.caption2, design: .serif))
                        .tracking(2)
                        .foregroundStyle(PaperTheme.muted)
                }
                Text(run.movement?.name ?? "Program")
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
            }
            Spacer()
            Text("\(completed)/\(total)")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(PaperTheme.muted)
        }
    }

    private func actionRow(active: TimeBlock) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(active.requiredAmount)")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(unitLabel(for: active.requiredAmount))
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
                Spacer()
                CountdownLabel(end: active.endTime)
                    .font(.caption)
                    .foregroundStyle(PaperTheme.accent)
            }
            HStack(spacing: 8) {
                Button { skipCandidate = active } label: {
                    Text("Skip set").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: false))
                .frame(width: 118)
                SlideToLogSetButton {
                    onLog(active)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(PaperTheme.paper)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.accent.opacity(0.6), lineWidth: 0.8))
        )
    }

    private var footerLine: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let active = activeBlock {
                Text("Current set: \(active.requiredAmount) \(unitLabel(for: active.requiredAmount))")
                    .font(.caption)
                    .foregroundStyle(PaperTheme.muted)
                CountdownLabel(end: active.endTime)
                    .font(.caption2)
                    .foregroundStyle(PaperTheme.accent)
            } else if let next = nextBlock {
                Text("Next set: \(next.requiredAmount) \(unitLabel(for: next.requiredAmount)) at \(short(next.startTime))")
                    .font(.caption)
                    .foregroundStyle(PaperTheme.muted)
                CountdownLabel(end: next.startTime, purpose: .nextSet)
                    .font(.caption2)
                    .foregroundStyle(PaperTheme.accent)
            } else {
                Text("All sets handled.")
                    .font(.caption)
                    .foregroundStyle(PaperTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func short(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f.string(from: d)
    }

    private func unitLabel(for amount: Int) -> String {
        run.movement?.unitType.label(for: amount) ?? (amount == 1 ? "rep" : "reps")
    }

    private var skipConfirmBinding: Binding<Bool> {
        Binding(
            get: { skipCandidate != nil },
            set: { isPresented in
                if !isPresented { skipCandidate = nil }
            }
        )
    }
}
