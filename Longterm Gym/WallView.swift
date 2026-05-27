//
//  WallView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData
import Combine

struct WallView: View {
    @Environment(\.modelContext) private var context
    @Binding private var focusedRunId: UUID?
    @Binding private var tabBarHidden: Bool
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
    @State private var detailRunId: UUID?
    @State private var displayedRunIds: [UUID] = []
    @State private var returnReorderPending = false
    @State private var now: Date = .now
    private let timer = Timer.publish(every: AppTiming.activeRunRefreshInterval, on: .main, in: .common).autoconnect()

    init(focusedRunId: Binding<UUID?> = .constant(nil),
         tabBarHidden: Binding<Bool> = .constant(false)) {
        self._focusedRunId = focusedRunId
        self._tabBarHidden = tabBarHidden
    }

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
                let current = Date()
                now = current
                tickAll(now: current)
                syncDisplayedOrder(animated: false)
                syncNotifications()
            }
            .onReceive(timer) { current in
                now = current
                let changed = tickAll(now: current)
                if openedRunId == nil && !returnReorderPending {
                    syncDisplayedOrder(animated: changed)
                }
                if changed {
                    syncNotifications()
                }
            }
            .onChange(of: actualOrderSignature) { _, _ in
                guard openedRunId == nil, !returnReorderPending else { return }
                syncDisplayedOrder(animated: true)
            }
            .onChange(of: focusedRunId) { _, runId in
                guard let runId else { return }
                syncDisplayedOrder(animated: true)
                highlight(runId: runId)
                focusedRunId = nil
            }
            .onChange(of: openedRunId) { _, runId in
                tabBarHidden = runId != nil
                if let runId {
                    returnReorderPending = false
                    detailRunId = runId
                    syncDisplayedOrder(animated: false)
                } else if let detailRunId {
                    animateReturnFromDetail(runId: detailRunId)
                    self.detailRunId = nil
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
                ForEach(Array(displayedRuns.enumerated()), id: \.element.id) { index, run in
                    WallPaperCard(
                        run: run,
                        blocks: blocks(for: run),
                        isHighlighted: highlightedRunId == run.id,
                        onOpen: { openedRunId = run.id }
                    )
                    .zIndex(Double(displayedRuns.count - index))
                }
                if activeRuns.count >= 4 {
                    Text("4 active exercises. End one before adding another.")
                        .font(.caption).foregroundStyle(PaperTheme.muted)
                        .padding(.top, 6)
                }
            }
            .padding(16)
            .padding(.bottom, 72)
            .animation(PaperMotion.wallReorder, value: displayedOrderSignature)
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
            Text("Start a setup and The Wall will keep the active exercise here.")
                .multilineTextAlignment(.center)
                .font(.system(.body, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
                .padding(.top, 4)
            Button {
                showStart = true
            } label: {
                Text("Start First Setup")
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

    private var actualOrderedRunIds: [UUID] {
        orderedRuns.map(\.id)
    }

    private var actualOrderSignature: String {
        actualOrderedRunIds.map(\.uuidString).joined(separator: "|")
    }

    private var displayedRuns: [Run] {
        let runsById = Dictionary(uniqueKeysWithValues: activeRuns.map { ($0.id, $0) })
        var runs = displayedRunIds.compactMap { runsById[$0] }
        let shownIds = Set(runs.map(\.id))
        runs.append(contentsOf: orderedRuns.filter { !shownIds.contains($0.id) })
        return runs
    }

    private var displayedOrderSignature: String {
        displayedRuns.map(\.id.uuidString).joined(separator: "|")
    }

    private var canStartNewProgram: Bool {
        RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count)
    }

    @ViewBuilder
    private var reminderStatusLine: some View {
        if let block = nextWallBlock {
            Text(wallStatusText(for: block))
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
        }
    }

    private var nextWallBlock: TimeBlock? {
        var candidates: [TimeBlock] = []
        for run in activeRuns {
            candidates.append(contentsOf: blocks(for: run).filter { block in
                block.state == .active || block.state == .upcoming
            })
        }
        return candidates.sorted { $0.startTime < $1.startTime }.first
    }

    private var startNoticeText: String? {
        guard let id = createdNoticeRunId,
              let run = activeRuns.first(where: { $0.id == id }),
              let first = blocks(for: run).first(where: { $0.state == .active || $0.state == .upcoming }) else {
            return nil
        }
        return "Added to The Wall. First set starts at \(short(first.startTime))."
    }

    private func urgency(_ run: Run) -> TimeInterval {
        let bs = blocks(for: run)
        if let active = bs.first(where: { $0.state == .active }) {
            return active.endTime.timeIntervalSince(now)
        }
        if let next = bs.first(where: { $0.state == .upcoming }) {
            return next.startTime.timeIntervalSince(now) + 1_000_000
        }
        return 10_000_000
    }

    private func blocks(for run: Run) -> [TimeBlock] {
        allBlocks.filter { $0.run?.id == run.id }.sorted { $0.index < $1.index }
    }

    private func syncDisplayedOrder(animated: Bool) {
        let next = actualOrderedRunIds
        guard displayedRunIds != next else { return }
        if animated {
            withAnimation(PaperMotion.wallReorder) {
                displayedRunIds = next
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                displayedRunIds = next
            }
        }
    }

    private func animateReturnFromDetail(runId: UUID) {
        guard displayedRunIds != actualOrderedRunIds else { return }
        returnReorderPending = true
        highlight(runId: runId)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.58) {
            guard returnReorderPending else { return }
            defer { returnReorderPending = false }
            guard displayedRunIds != actualOrderedRunIds else { return }
            syncDisplayedOrder(animated: true)
        }
    }

    @discardableResult
    private func tickAll(now: Date = .now) -> Bool {
        var changed = false
        for run in activeRuns {
            if RunActions.refresh(run: run, blocks: blocks(for: run), now: now, in: context) { changed = true }
        }
        return changed
    }

    private func syncNotifications() {
        guard activeRuns.contains(where: { $0.state == .active }) else { return }
        for run in activeRuns where run.state == .active {
            NotificationManager.rescheduleIfAuthorized(
                for: run,
                blocks: blocks(for: run),
                soundSlot: NotificationManager.soundSlot(for: run, among: activeRuns)
            )
        }
    }

    private func wallStatusText(for block: TimeBlock) -> String {
        switch block.state {
        case .active:
            return "Current set open until \(short(block.endTime))"
        default:
            return "Next set starts at \(short(block.startTime))"
        }
    }

    private func highlightCreatedRunIfNeeded() {
        guard let id = pendingCreatedRunId else { return }
        pendingCreatedRunId = nil
        DispatchQueue.main.async {
            syncDisplayedOrder(animated: true)
            highlight(runId: id)
            createdNoticeRunId = id
            DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                if createdNoticeRunId == id {
                    createdNoticeRunId = nil
                }
            }
        }
    }

    private func highlight(runId: UUID) {
        highlightedRunId = runId
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if highlightedRunId == runId {
                highlightedRunId = nil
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
                Text("Exercise not found.").foregroundStyle(PaperTheme.muted)
            }
        }
    }
}

private struct WallPaperCard: View {
    let run: Run
    let blocks: [TimeBlock]
    let isHighlighted: Bool
    let onOpen: () -> Void

    private var completed: Int { blocks.filter { $0.state == .completed }.count }
    private var total: Int { blocks.count }
    private var glyphTier: GlyphTier { GlyphTier.tier(forLifetime: run.movement?.lifetimeVolume ?? 0) }
    private var sortedBlocks: [TimeBlock] { blocks.sorted { $0.index < $1.index } }
    private var rowColumnCount: Int { PaperGridView.defaultColumnCount(for: total) }
    private var activeBlock: TimeBlock? { blocks.first(where: { $0.state == .active }) }
    private var nextBlock: TimeBlock? { blocks.first(where: { $0.state == .upcoming }) }
    private var currentRowBlocks: [TimeBlock] {
        let ordered = sortedBlocks
        guard let focus = activeBlock ?? nextBlock ?? ordered.last,
              let focusPosition = ordered.firstIndex(where: { $0.id == focus.id }) else {
            return []
        }
        let rowStart = (focusPosition / rowColumnCount) * rowColumnCount
        let rowEnd = min(rowStart + rowColumnCount, ordered.count)
        return Array(ordered[rowStart..<rowEnd])
    }

    var body: some View {
        PaperCard {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    PaperGridView(blocks: currentRowBlocks,
                                  glyphTier: glyphTier,
                                  columnCount: rowColumnCount,
                                  recentlyCompletedBlockId: nil) { _ in }
                        .allowsHitTesting(false)
                    footerLine
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(PaperTheme.accent.opacity(isHighlighted ? 0.95 : 0), lineWidth: isHighlighted ? 1.5 : 0)
        )
        .shadow(color: PaperTheme.accent.opacity(isHighlighted ? 0.18 : 0), radius: 10, x: 0, y: 2)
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
                Text(run.movement?.name ?? "Exercise")
                    .font(.system(.title2, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
            }
            Spacer()
            Text("\(completed) of \(total) sets")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(PaperTheme.muted)
        }
    }

    private var footerLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let active = activeBlock {
                Spacer()
                CountdownLabel(end: active.endTime, openColor: PaperTheme.window)
                    .font(.caption2)
                    .foregroundStyle(PaperTheme.window)
            } else if let next = nextBlock {
                Spacer()
                CountdownLabel(end: next.startTime, purpose: .nextSet, openColor: PaperTheme.window)
                    .font(.caption2)
                    .foregroundStyle(PaperTheme.muted)
            } else {
                Text("All sets handled.")
                    .font(.caption)
                    .foregroundStyle(PaperTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

}
