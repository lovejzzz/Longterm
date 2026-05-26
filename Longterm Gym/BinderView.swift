//
//  BinderView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData

struct BinderView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\MovementProfile.createdAt, order: .reverse)])
    private var movements: [MovementProfile]
    @Query private var allRuns: [Run]
    @Query private var allBlocks: [TimeBlock]

    var body: some View {
        NavigationStack {
            ZStack {
                PaperTheme.wallBg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        odometerCard
                        ForEach(activeMovements, id: \.id) { m in
                            NavigationLink {
                                MovementDetailView(movement: m)
                            } label: {
                                MovementSummaryCard(movement: m, runs: runs(for: m), blocks: blocks(for: m))
                            }.buttonStyle(.plain)
                        }
                        if !shelvedMovements.isEmpty {
                            Text("ARCHIVED EXERCISES").font(.system(.caption, design: .serif)).tracking(2).foregroundStyle(PaperTheme.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                            ForEach(shelvedMovements, id: \.id) { m in
                                NavigationLink {
                                    MovementDetailView(movement: m)
                                } label: {
                                    MovementSummaryCard(movement: m, runs: runs(for: m), blocks: blocks(for: m))
                                        .opacity(0.56)
                                }.buttonStyle(.plain)
                            }
                        }
                        if movements.isEmpty {
                            Text("Your Binder is empty.\nFinish a program and it will show up here.")
                                .multilineTextAlignment(.center)
                                .font(.system(.body, design: .serif))
                                .foregroundStyle(PaperTheme.muted)
                                .padding(40)
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 72)
                }
            }
            .navigationTitle("Binder")
            .toolbarBackground(PaperTheme.wallBg, for: .navigationBar)
        }
    }

    private var activeMovements: [MovementProfile] { movements.filter { !$0.shelved } }
    private var shelvedMovements: [MovementProfile] { movements.filter { $0.shelved } }

    private var loggedTotals: [(unit: UnitType, amount: Int)] {
        UnitType.allCases.compactMap { unit in
            let amount = movements
                .filter { $0.unitType == unit }
                .reduce(0) { $0 + $1.lifetimeVolume }
            return amount > 0 ? (unit, amount) : nil
        }
    }

    private var odometerCard: some View {
        PaperCard {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TOTAL LOGGED")
                        .font(.system(.caption, design: .serif))
                        .tracking(2)
                        .foregroundStyle(PaperTheme.muted)
                    Text(loggedTotals.count > 1 ? "Split by exercise unit." : "Across all exercises.")
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                }
                Spacer()
                if loggedTotals.count > 1 {
                    HStack(spacing: 12) {
                        ForEach(loggedTotals, id: \.unit.id) { total in
                            compactLoggedTotal(total.amount, total.unit.short)
                        }
                    }
                } else {
                    let total = loggedTotals.first ?? (.reps, 0)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(total.amount.formatted())")
                            .font(.system(size: 38, weight: .semibold, design: .serif))
                        Text(total.unit.short)
                            .font(.system(.caption, design: .serif).weight(.semibold))
                            .foregroundStyle(PaperTheme.inkSoft)
                    }
                    .foregroundStyle(PaperTheme.ink)
                }
            }
        }
    }

    private func compactLoggedTotal(_ amount: Int, _ unit: String) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text("\(amount.formatted())")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(PaperTheme.ink)
            Text(unit.uppercased())
                .font(.system(.caption2, design: .serif))
                .tracking(1.2)
                .foregroundStyle(PaperTheme.muted)
        }
    }

    private func runs(for m: MovementProfile) -> [Run] {
        allRuns.filter { $0.movement?.id == m.id }
    }
    private func blocks(for m: MovementProfile) -> [TimeBlock] {
        let runIds = Set(runs(for: m).map { $0.id })
        return allBlocks.filter { b in
            if let r = b.run { return runIds.contains(r.id) }
            return false
        }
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
                        Text("max \(movement.currentMax) · \(movement.unitType.formatted(movement.lifetimeVolume)) logged")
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
                statCol("Total logged", movement.unitType.formatted(movement.lifetimeVolume))
                statCol("Programs", "\(runs.count)")
            }
        }
    }

    private var insights: some View {
        let completedPrograms = runs.filter { $0.state == .completed }.count
        let activePrograms = runs.filter { $0.state == .active }.count
        let completedSets = blocks.filter { $0.state == .completed }.count
        let handledSets = blocks.filter { $0.state == .completed || $0.state == .skipped || $0.state == .missed }.count
        let completionRate = handledSets == 0 ? 0 : Int((Double(completedSets) / Double(handledSets) * 100).rounded())
        return VStack(alignment: .leading, spacing: 10) {
            Text("Snapshot")
                .font(.system(.subheadline, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
            HStack(alignment: .top, spacing: 8) {
                statCol("Active", "\(activePrograms)")
                statCol("Complete", "\(completedPrograms)")
                statCol("Logged sets", "\(completedSets)")
                statCol("Rate", handledSets == 0 ? "—" : "\(completionRate)%")
            }
            if let last = lastLoggedAt {
                Text("Last logged \(relative(last)).")
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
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
            Text("Program history").font(.system(.subheadline, design: .serif)).foregroundStyle(PaperTheme.inkSoft)
            if runs.isEmpty {
                Text("No programs yet.").font(.caption).foregroundStyle(PaperTheme.muted)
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

    private var deleteMessage: String {
        let activeCount = runs.filter { $0.state == .active }.count
        if activeCount > 0 {
            return "This will delete the exercise, cancel active reminders, and remove all active and archived program history."
        }
        return "This will delete the exercise and remove all archived program history."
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
