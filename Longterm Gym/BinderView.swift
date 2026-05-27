//
//  BinderView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData

private enum BinderRoute: Identifiable, Hashable {
    case run(UUID)
    case program(UUID)

    var id: String {
        switch self {
        case .run(let id): return "run-\(id.uuidString)"
        case .program(let id): return "program-\(id.uuidString)"
        }
    }
}

struct BinderView: View {
    let onShowWallRun: (UUID) -> Void
    @Binding private var tabBarHidden: Bool
    @Query(sort: [SortDescriptor(\Program.createdAt, order: .reverse)])
    private var programs: [Program]
    @Query private var allRuns: [Run]
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" })
    private var activeRuns: [Run]
    @State private var setupProgram: Program?
    @State private var setupMode: ProgramRunSetupMode = .repeatFromShelf
    @State private var route: BinderRoute?

    init(onShowWallRun: @escaping (UUID) -> Void = { _ in },
         tabBarHidden: Binding<Bool> = .constant(false)) {
        self.onShowWallRun = onShowWallRun
        self._tabBarHidden = tabBarHidden
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperTheme.wallBg.ignoresSafeArea()
                if programs.isEmpty {
                    emptyPrograms
                } else {
                    programsContent
                }
            }
            .navigationTitle("Shelf")
            .toolbarBackground(PaperTheme.wallBg, for: .navigationBar)
            .sheet(isPresented: setupSheetBinding) {
                if let setupProgram {
                    ProgramRunSetupView(program: setupProgram,
                                        activeRunCount: activeRuns.count,
                                        mode: setupMode) { id in
                        onShowWallRun(id)
                    }
                }
            }
            .navigationDestination(item: $route) { route in
                switch route {
                case .run(let id):
                    RunDestinationLoader(runId: id)
                case .program(let id):
                    ProgramDestinationLoader(programId: id)
                }
            }
            .onChange(of: route) { _, route in
                tabBarHidden = route != nil
            }
        }
    }

    private var savedPrograms: [Program] {
        programs.filter { activeRun(for: $0) == nil }
    }

    private var programsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if savedPrograms.isEmpty {
                    emptySavedSetups
                } else {
                    sectionHeader("On Shelf")
                    ForEach(savedPrograms, id: \.id) { program in
                        ProgramListCard(program: program,
                                        runs: runs(for: program),
                                        activeRun: nil,
                                        canRepeatSetup: canRepeatSetup(for: program),
                                        onOpenProgram: { openedProgram(program) },
                                        onRepeatSetup: { showSetup(for: program) })
                            .opacity(program.state == .active ? 1 : 0.82)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 72)
        }
    }

    private var emptyPrograms: some View {
        VStack(spacing: 18) {
            Spacer()
            Text("Shelf")
                .font(PaperTheme.serifTitle)
                .foregroundStyle(PaperTheme.ink)
            Text("Setups appear here after you start from The Wall. Put one back when you want fresh work.")
                .multilineTextAlignment(.center)
                .font(.system(.body, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
                .padding(.horizontal, 28)
            Spacer()
        }
        .padding(32)
    }

    private var emptySavedSetups: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("NO SAVED SETUPS YET")
                .font(.system(.caption, design: .serif))
                .tracking(2)
                .foregroundStyle(PaperTheme.muted)
            Text("Finish or end an exercise on The Wall, then it will be here to repeat.")
                .font(.system(.body, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(.caption, design: .serif))
            .tracking(2)
            .foregroundStyle(PaperTheme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private func runs(for program: Program) -> [Run] {
        allRuns
            .filter { $0.program?.id == program.id }
            .sorted { $0.startedAt > $1.startedAt }
    }

    private func activeRun(for program: Program) -> Run? {
        runs(for: program).first { $0.state == .active }
    }

    private func canRepeatSetup(for program: Program) -> Bool {
        guard program.movement != nil,
              activeRun(for: program) == nil,
              RunActions.canStartActiveRun(currentActiveRunCount: activeRuns.count) else {
            return false
        }
        return true
    }

    private func openedProgram(_ program: Program) {
        setupProgram = nil
        route = .program(program.id)
    }

    private func showSetup(for program: Program) {
        setupMode = setupMode(for: program)
        setupProgram = program
    }

    private func setupMode(for program: Program) -> ProgramRunSetupMode {
        if program.state == .active,
           ProgramTimeline.endDate(for: program).map({ Date() < $0 }) ?? true {
            return .continueProgram
        }
        return .repeatFromShelf
    }

    private var setupSheetBinding: Binding<Bool> {
        Binding(
            get: { setupProgram != nil },
            set: { isPresented in
                if !isPresented { setupProgram = nil }
            }
        )
    }

}

private struct MovementSummaryCard: View {
    let movement: MovementProfile
    let runs: [Run]
    let blocks: [TimeBlock]

    var body: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(movement.name).font(.system(.title3, design: .serif)).foregroundStyle(PaperTheme.ink)
                        Text("max \(movement.currentMax) · total \(movement.unitType.formatted(movement.lifetimeVolume))")
                            .font(.caption).foregroundStyle(PaperTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(PaperTheme.muted)
                }
                HeatmapStrip(blocks: blocks, weeks: 4)
                    .frame(height: 24)
            }
        }
    }
}

private struct ProgramListCard: View {
    let program: Program
    let runs: [Run]
    let activeRun: Run?
    let canRepeatSetup: Bool
    let onOpenProgram: () -> Void
    let onRepeatSetup: () -> Void

    private var latestRun: Run? { runs.first }
    private var snapshotGoal: Int { latestRun?.goal ?? program.defaultRunGoal }
    private var snapshotPeriodDays: Int { latestRun?.periodDays ?? program.defaultPeriodDays }
    private var snapshotModifier: Double { latestRun?.modifier ?? program.modifier }

    var body: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 12) {
                Button(action: onOpenProgram) {
                    VStack(alignment: .leading, spacing: 10) {
                        header
                        setupSnapshot
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if activeRun != nil {
                    wallStatusLine
                } else {
                    Button {
                        onRepeatSetup()
                    } label: {
                        Text(actionTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(InkButtonStyle(filled: true))
                    .disabled(!canRepeatSetup)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(program.name)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(PaperTheme.muted)
                .padding(.top, 5)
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

    private func snapshotStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(.caption2, design: .serif))
                .tracking(1.3)
                .foregroundStyle(PaperTheme.muted)
                .lineLimit(1)
            Text(value)
                .font(.system(.callout, design: .serif))
                .foregroundStyle(PaperTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var maxValue: Int {
        if let movement = program.movement {
            return movement.currentMax
        }
        return program.startingMax
    }

    private var durationLabel: String {
        if snapshotPeriodDays == 1 {
            return "1 day"
        }
        return "\(snapshotPeriodDays) days"
    }

    private var stateLabel: String {
        if activeRun != nil {
            return "On Wall"
        }
        switch program.state {
        case .active: return "Saved"
        case .completed: return "Complete"
        case .paused: return "Paused"
        case .abandoned: return "History"
        }
    }

    private var actionTitle: String {
        if activeRun != nil {
            return stateLabel
        }
        return "Put on Wall"
    }

    private var wallStatusLine: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.grid.3x3")
                .font(.caption)
                .foregroundStyle(PaperTheme.inkSoft)
            Text("On The Wall now")
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            Spacer()
            Text("Do sets on Wall")
                .font(.system(.caption2, design: .serif))
                .foregroundStyle(PaperTheme.muted)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(PaperTheme.paper.opacity(0.72))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.paperEdge, lineWidth: 0.7))
        )
    }

    private func unitAmount(_ value: Int) -> String {
        program.movement?.unitType.formatted(value) ?? "\(value)"
    }

}

struct HeatmapStrip: View {
    let blocks: [TimeBlock]
    let weeks: Int

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let totalDays = weeks * 7

        // Map of day -> completed reps
        var dayVolume: [Date: Int] = [:]
        for b in blocks where b.state == .completed {
            let d = cal.startOfDay(for: b.loggedAt ?? b.startTime)
            dayVolume[d, default: 0] += b.loggedAmount ?? b.requiredAmount
        }
        let maxVol = max(1, dayVolume.values.max() ?? 1)
        return Canvas { ctx, size in
            let spacing: CGFloat = totalDays > 90 ? 0.5 : 2
            let totalSpacing = spacing * CGFloat(max(0, totalDays - 1))
            let cellWidth = max(0.5, (size.width - totalSpacing) / CGFloat(max(1, totalDays)))

            for i in 0..<totalDays {
                let day = cal.date(byAdding: .day, value: -(totalDays - 1 - i), to: today) ?? today
                let vol = dayVolume[day] ?? 0
                let level = level(for: vol, max: maxVol)
                let x = CGFloat(i) * (cellWidth + spacing)
                let rect = CGRect(x: x, y: 0, width: cellWidth, height: size.height)
                let path = Path(rect)
                ctx.fill(path, with: .color(color(for: level)))
                ctx.stroke(path, with: .color(PaperTheme.paperEdge), lineWidth: 0.3)
            }
        }
    }

    private func level(for v: Int, max: Int) -> Int {
        if v == 0 { return 0 }
        let ratio = Double(v) / Double(max)
        if ratio < 0.34 { return 1 }
        if ratio < 0.67 { return 2 }
        return 3
    }
    private func color(for level: Int) -> Color {
        switch level {
        case 0: return PaperTheme.paperEdge.opacity(0.3)
        case 1: return PaperTheme.inkSoft.opacity(0.25)
        case 2: return PaperTheme.inkSoft.opacity(0.55)
        default: return PaperTheme.ink.opacity(0.85)
        }
    }
}

struct MovementDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var movement: MovementProfile
    @Query private var allRuns: [Run]
    @Query private var allBlocks: [TimeBlock]
    @Query private var allPrograms: [Program]
    @Query private var allHistory: [MaxHistory]
    @State private var showEditMax = false
    @State private var showDeleteConfirm = false
    @State private var newMaxText: String = ""
    @State private var openedRunId: UUID?

    init(movement: MovementProfile) {
        self._movement = Bindable(wrappedValue: movement)
        let mid = movement.id
        self._allRuns = Query(filter: #Predicate<Run> { $0.movement?.id == mid },
                              sort: [SortDescriptor(\Run.startedAt, order: .reverse)])
        self._allPrograms = Query(filter: #Predicate<Program> { $0.movement?.id == mid })
        self._allHistory = Query(filter: #Predicate<MaxHistory> { $0.movement?.id == mid },
                                 sort: [SortDescriptor(\MaxHistory.recordedAt, order: .forward)])
    }

    private var runs: [Run] { allRuns }
    private var programs: [Program] {
        allPrograms.sorted { $0.createdAt > $1.createdAt }
    }
    private var activePrograms: [Program] {
        programs.filter { $0.state == .active }
    }
    private var blocks: [TimeBlock] {
        let ids = Set(runs.map { $0.id })
        return allBlocks.filter { b in
            if let r = b.run { return ids.contains(r.id) }
            return false
        }
    }

    var body: some View {
        ZStack {
            PaperBackground().ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PaperCard { header }
                    PaperCard { insights }
                    if !activePrograms.isEmpty {
                        PaperCard { activeProgramsSection }
                    }
                    PaperCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Past year").font(.system(.subheadline, design: .serif)).foregroundStyle(PaperTheme.inkSoft)
                            HeatmapStrip(blocks: blocks, weeks: 52)
                                .frame(height: 22)
                        }
                    }
                    PaperCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Max history").font(.system(.subheadline, design: .serif)).foregroundStyle(PaperTheme.inkSoft)
                            GrowthLineView(history: allHistory)
                                .frame(height: 100)
                        }
                    }
                    PaperCard { runArchive }
                }
                .padding(16)
                .padding(.bottom, 72)
            }
        }
        .navigationTitle(movement.name)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openedRunId) { id in
            RunDestinationLoader(runId: id)
        }
        .confirmationDialog("Delete \(movement.name)?",
                            isPresented: $showDeleteConfirm,
                            titleVisibility: .visible) {
            Button("Delete exercise", role: .destructive) {
                deleteExercise()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
        .sheet(isPresented: $showEditMax) {
            NavigationStack {
                ZStack {
                    PaperBackground().ignoresSafeArea()
                    Form {
                        Section("New max") {
                            TextField("\(movement.currentMax)", text: $newMaxText)
                                .keyboardType(.numberPad)
                        }
                        Section {
	                            Button("Save") {
	                                if let v = Int(newMaxText), v > 0 {
	                                    RunActions.updateMax(for: movement, to: v, source: .manualEntry, in: context)
	                                    try? context.save()
	                                    showEditMax = false
	                                }
	                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
                .navigationTitle("Update max")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") {
                            showEditMax = false
                        }
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(movement.name)
                    .font(PaperTheme.serifTitle)
                    .foregroundStyle(PaperTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer()
                Button {
                    newMaxText = ""
                    showEditMax = true
                } label: {
                    Text("Edit max").font(.caption)
                }
                .buttonStyle(InkButtonStyle(filled: false))
                Menu {
                    Button(movement.shelved ? "Restore exercise" : "Archive exercise") {
                        movement.shelved.toggle()
                        try? context.save()
                    }
                    Button("Delete exercise", role: .destructive) {
                        showDeleteConfirm = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(PaperTheme.ink)
                        .frame(width: 34, height: 32)
                }
            }

            HStack(alignment: .top, spacing: 8) {
                statCol("Current max", "\(movement.currentMax)")
                statCol("Total", movement.unitType.formatted(movement.lifetimeVolume))
                statCol("Setups", "\(programs.count)")
            }
        }
    }

    private var insights: some View {
        let completedPrograms = programs.filter { $0.state == .completed }.count
        let activePrograms = programs.filter { $0.state == .active }.count
        let endedPrograms = programs.filter { $0.state == .abandoned }.count
        let completedSets = blocks.filter { $0.state == .completed }.count
        let handledSets = blocks.filter { $0.state == .completed || $0.state == .skipped || $0.state == .missed }.count
        let completionRate = handledSets == 0 ? 0 : Int((Double(completedSets) / Double(handledSets) * 100).rounded())
        return VStack(alignment: .leading, spacing: 10) {
            Text("Snapshot")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            HStack(alignment: .top, spacing: 8) {
                statCol("On Wall", "\(activePrograms)")
                statCol("Done", "\(completedPrograms)")
                statCol("Ended", "\(endedPrograms)")
                statCol("Rate", handledSets == 0 ? "—" : "\(completionRate)%")
            }
            if let last = lastLoggedAt {
                Text("Last logged \(relative(last)).")
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            }
        }
    }

    private var activeProgramsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("On The Wall")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            ForEach(Array(activePrograms.enumerated()), id: \.element.id) { index, program in
                NavigationLink {
                    ProgramDetailView(program: program)
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgramProgressView(program: program,
                                            runs: runs(for: program),
                                            blocks: blocks(for: program))
                        HStack {
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(PaperTheme.muted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < activePrograms.count - 1 {
                    Divider().background(PaperTheme.paperEdge)
                }
            }
        }
    }

    private var lastLoggedAt: Date? {
        blocks
            .filter { $0.state == .completed }
            .compactMap(\.loggedAt)
            .max()
    }

    private func statCol(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(label.uppercased())
                .font(.system(.caption2, design: .serif))
                .tracking(1.5)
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

    private var runArchive: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("History").font(.system(.subheadline, design: .serif)).foregroundStyle(PaperTheme.inkSoft)
            if runs.isEmpty {
                Text("No history yet.").font(.caption).foregroundStyle(PaperTheme.muted)
            } else {
                ForEach(runs, id: \.id) { r in
                    Button {
                        openedRunId = r.id
                    } label: {
                        HStack {
                            Text(shortDate(r.startedAt))
                                .font(.system(.subheadline, design: .serif))
                                .foregroundStyle(PaperTheme.ink)
                            Spacer()
                            Text("\(r.goal) target")
                                .font(.caption).foregroundStyle(PaperTheme.inkSoft)
                            Text("· \(programStateLabel(r.state))")
                                .font(.caption).foregroundStyle(PaperTheme.muted)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(PaperTheme.muted)
                        }
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .opacity(r.state == .active ? 1 : 0.62)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
        }
    }

    private func runs(for program: Program) -> [Run] {
        runs.filter { $0.program?.id == program.id }
    }

    private func blocks(for program: Program) -> [TimeBlock] {
        let ids = Set(runs(for: program).map(\.id))
        return blocks.filter { block in
            guard let run = block.run else { return false }
            return ids.contains(run.id)
        }
    }

    private var deleteMessage: String {
        let activeCount = runs.filter { $0.state == .active }.count
        if activeCount > 0 {
            return "This will delete the exercise, cancel active reminders, and remove all saved setup history."
        }
        return "This will delete the exercise and remove all saved setup history."
    }

    private func deleteExercise() {
        RunActions.deleteExercise(movement,
                                  runs: runs,
                                  blocks: allBlocks,
                                  programs: allPrograms,
                                  histories: allHistory,
                                  in: context)
        dismiss()
    }

    private func shortDate(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "MMM d, yyyy"
        return f.string(from: d)
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: .now)
    }

    private func programStateLabel(_ state: RunState) -> String {
        switch state {
        case .active: return "Active"
        case .completed: return "Complete"
        case .expired: return "Ended"
        case .abandoned: return "Archived"
        case .replaced: return "Replaced"
        }
    }
}

struct GrowthLineView: View {
    let history: [MaxHistory]

    var body: some View {
        GeometryReader { g in
            let pts = history.sorted { $0.recordedAt < $1.recordedAt }
            if pts.count < 2 {
                Text(pts.first.map { "Max \($0.maxValue)" } ?? "Add another max to see progress.")
                    .font(.caption).foregroundStyle(PaperTheme.muted)
                    .frame(width: g.size.width, height: g.size.height)
            } else {
                Canvas { ctx, size in
                    let xs = pts.map { $0.recordedAt.timeIntervalSince1970 }
                    let ys = pts.map { Double($0.maxValue) }
                    let minX = xs.min() ?? 0, maxX = xs.max() ?? 1
                    let minY = ys.min() ?? 0, maxY = ys.max() ?? 1
                    let dx = max(0.0001, maxX - minX)
                    let dy = max(0.0001, maxY - minY)
                    func pt(_ i: Int) -> CGPoint {
                        let x = (xs[i] - minX) / dx * Double(size.width)
                        let y = (1 - (ys[i] - minY) / dy) * Double(size.height - 8) + 4
                        return CGPoint(x: x, y: y)
                    }
                    var path = Path()
                    path.move(to: pt(0))
                    for i in 1..<pts.count { path.addLine(to: pt(i)) }
                    ctx.stroke(path, with: .color(PaperTheme.ink), lineWidth: 1.4)
                    for i in 0..<pts.count {
                        let p = pt(i)
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x-2.5, y: p.y-2.5, width: 5, height: 5)),
                                 with: .color(PaperTheme.ink))
                    }
                }
            }
        }
    }
}
