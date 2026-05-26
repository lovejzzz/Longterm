//
//  Phases.swift
//  Longterm Gym
//
//  Static phase templates derived from program type + duration.
//

import Foundation

struct ProgramPhase: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let startWeek: Int   // inclusive, 1-based
    let endWeek: Int     // inclusive
    let blurb: String
}

enum Phases {
    static func phases(for program: Program) -> [ProgramPhase] {
        let weeks = program.durationWeeks ?? 0
        switch program.type {
        case .foundation:
            return foundation(weeks: weeks)
        case .volume:
            return volume(weeks: weeks)
        case .skillGroove:
            return skill(weeks: weeks)
        case .rehabReturn:
            return rehab(weeks: weeks)
        case .openPractice:
            return []
        }
    }

    /// 1-based current week (1 if today is in week 1). Returns nil if program has no duration.
    static func currentWeek(of program: Program, now: Date = .now) -> Int? {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: program.startDate),
                                      to: cal.startOfDay(for: now)).day ?? 0
        let week = (days / 7) + 1
        if let total = program.durationWeeks, total > 0 {
            return min(week, total)
        }
        return week
    }

    private static func foundation(weeks: Int) -> [ProgramPhase] {
        guard weeks >= 4 else {
            return [.init(name: "Foundation", startWeek: 1, endWeek: max(1, weeks),
                          blurb: "Show up. Keep sets easy.")]
        }
        if weeks >= 8 {
            return [
                .init(name: "Easy Groove", startWeek: 1, endWeek: 2,
                      blurb: "Low modifier, easy blocks. Focus on showing up."),
                .init(name: "Volume Build", startWeek: 3, endWeek: max(3, weeks - 3),
                      blurb: "Slightly higher weekly volume. Same low-fatigue philosophy."),
                .init(name: "Retest", startWeek: max(4, weeks - 2), endWeek: max(4, weeks - 2),
                      blurb: "Test a new max. App recalculates future runs."),
                .init(name: "New Level", startWeek: max(5, weeks - 1), endWeek: weeks,
                      blurb: "Use the new max. Build comfort at the new level.")
            ]
        }
        let mid = weeks / 2
        return [
            .init(name: "Easy Groove", startWeek: 1, endWeek: max(1, mid - 1),
                  blurb: "Show up. Keep sets easy."),
            .init(name: "Volume Build", startWeek: mid, endWeek: max(mid, weeks - 1),
                  blurb: "Add a little more weekly volume."),
            .init(name: "Retest & Stabilize", startWeek: weeks, endWeek: weeks,
                  blurb: "Try a new max, then ease into it.")
        ]
    }

    private static func volume(weeks: Int) -> [ProgramPhase] {
        guard weeks >= 1 else { return [] }
        if weeks <= 2 {
            return [.init(name: "Volume Push", startWeek: 1, endWeek: weeks,
                          blurb: "Accumulate clean reps.")]
        }
        let split = max(1, weeks / 2)
        return [
            .init(name: "Build", startWeek: 1, endWeek: split,
                  blurb: "Establish weekly rhythm."),
            .init(name: "Push", startWeek: split + 1, endWeek: weeks,
                  blurb: "Lift weekly volume.")
        ]
    }

    private static func skill(weeks: Int) -> [ProgramPhase] {
        guard weeks >= 2 else {
            return [.init(name: "Groove", startWeek: 1, endWeek: max(1, weeks),
                          blurb: "Frequent low-fatigue exposures.")]
        }
        let third = max(1, weeks / 3)
        return [
            .init(name: "Exposure", startWeek: 1, endWeek: third,
                  blurb: "Frequent low-fatigue exposures."),
            .init(name: "Coordination", startWeek: third + 1, endWeek: third * 2,
                  blurb: "Sharpen control. Keep sets easy."),
            .init(name: "Hold", startWeek: third * 2 + 1, endWeek: weeks,
                  blurb: "Increase hold time slowly.")
        ]
    }

    private static func rehab(weeks: Int) -> [ProgramPhase] {
        guard weeks >= 2 else {
            return [.init(name: "Restore", startWeek: 1, endWeek: max(1, weeks),
                          blurb: "Gentle rebuilding.")]
        }
        let mid = max(1, weeks / 2)
        return [
            .init(name: "Restore", startWeek: 1, endWeek: mid,
                  blurb: "Tissue tolerance, no spikes."),
            .init(name: "Confidence", startWeek: mid + 1, endWeek: weeks,
                  blurb: "Lift volume slowly.")
        ]
    }
}
