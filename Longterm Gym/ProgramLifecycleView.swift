//
//  ProgramLifecycleView.swift
//  Longterm Gym
//

import SwiftUI

struct ProgramProgressView: View {
    let program: Program
    let runs: [Run]
    let blocks: [TimeBlock]
    var now: Date = .now

    private var sortedRuns: [Run] {
        runs.sorted { $0.startedAt < $1.startedAt }
    }
    private var activeRuns: Int {
        runs.filter { $0.state == .active }.count
    }
    private var completedVolume: Int {
        blocks
            .filter { $0.state == .completed }
            .reduce(0) { $0 + ($1.loggedAmount ?? $1.requiredAmount) }
    }
    private var completedSets: Int {
        blocks.filter { $0.state == .completed }.count
    }
    private var totalSets: Int { blocks.count }
    private var targetVolume: Int {
        let runGoals = runs.reduce(0) { $0 + $1.goal }
        return runGoals > 0 ? runGoals : program.defaultRunGoal
    }
    private var workCompletionFraction: Double {
        guard targetVolume > 0 else { return 0 }
        return min(1, max(0, Double(completedVolume) / Double(targetVolume)))
    }
    private var workCompletionPercent: Int {
        Int((workCompletionFraction * 100).rounded())
    }
    private var programStart: Date {
        Calendar.current.startOfDay(for: program.startDate)
    }
    private var programEnd: Date? {
        ProgramTimeline.endDate(for: program)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            timeline
            stats
            detailLine
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("SETUP")
                    .font(.system(.caption2, design: .serif))
                    .tracking(1.5)
                    .foregroundStyle(PaperTheme.muted)
                Text(program.name)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(dateRangeLabel)
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
            }
            Spacer()
            Text(program.state.label)
                .font(.system(.caption2, design: .serif).weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(PaperTheme.ink)
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .background(
                    Capsule()
                        .fill(PaperTheme.paperEdge.opacity(0.5))
                )
        }
    }

    @ViewBuilder
    private var timeline: some View {
        if let programEnd {
            let totalDays = totalProgramDays(end: programEnd)
            let currentDay = currentProgramDay(totalDays: totalDays)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Day \(currentDay) of \(totalDays)")
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(PaperTheme.inkSoft)
                    Spacer()
                    Text("\(workCompletionPercent)% done")
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(PaperTheme.muted)
                }
                GeometryReader { geometry in
                    let width = geometry.size.width * workCompletionFraction
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(PaperTheme.paperEdge.opacity(0.65))
                            .frame(height: 4)
                        Rectangle()
                            .fill(PaperTheme.ink)
                            .frame(width: width, height: 4)
                    }
                }
                .frame(height: 4)
            }
        } else {
            Text("Open timeline")
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.inkSoft)
        }
    }

    private var stats: some View {
        HStack(alignment: .top, spacing: 0) {
            stat(label: "Times", value: "\(sortedRuns.count)")
            Divider().frame(height: 28)
            stat(label: "On Wall", value: "\(activeRuns)")
            Divider().frame(height: 28)
            stat(label: "Done", value: "\(completedSets)")
            Divider().frame(height: 28)
            stat(label: "Total", value: program.movement?.unitType.formatted(completedVolume) ?? "\(completedVolume)")
        }
    }

    private var detailLine: some View {
        if totalSets > 0 {
            Text("\(completedSets) of \(totalSets) sets done in this setup.")
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.muted)
        } else {
            Text("No sets logged yet.")
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.muted)
        }
    }

    private func stat(label: String, value: String) -> some View {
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

    private var dateRangeLabel: String {
        guard let programEnd else { return shortDate(program.startDate) }
        let displayEnd = ProgramTimeline.displayEndDate(for: program) ?? programEnd
        if Calendar.current.isDate(program.startDate, inSameDayAs: displayEnd) {
            return shortDate(program.startDate)
        }
        return "\(shortDate(program.startDate)) - \(shortDate(displayEnd))"
    }

    private func totalProgramDays(end: Date) -> Int {
        let days = Calendar.current.dateComponents([.day],
                                                   from: programStart,
                                                   to: Calendar.current.startOfDay(for: end)).day ?? 1
        return max(1, days)
    }

    private func currentProgramDay(totalDays: Int) -> Int {
        let elapsed = Calendar.current.dateComponents([.day],
                                                      from: programStart,
                                                      to: Calendar.current.startOfDay(for: now)).day ?? 0
        return min(max(1, elapsed + 1), totalDays)
    }

    private func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }
}

private extension ProgramState {
    var label: String {
        switch self {
        case .active: return "Active"
        case .completed: return "Complete"
        case .paused: return "Paused"
        case .abandoned: return "Ended"
        }
    }
}
