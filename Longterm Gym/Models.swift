//
//  Models.swift
//  Longterm Gym
//

import Foundation
import SwiftData

// MARK: - Enums

enum UnitType: String, Codable, CaseIterable, Identifiable {
    case reps, seconds
    var id: String { rawValue }
    var label: String { self == .reps ? "Reps" : "Seconds" }
    var short: String { self == .reps ? "reps" : "sec" }
    func label(for amount: Int) -> String {
        switch self {
        case .reps: return amount == 1 ? "rep" : "reps"
        case .seconds: return "sec"
        }
    }
    func formatted(_ amount: Int) -> String {
        "\(amount) \(label(for: amount))"
    }
}

enum BlockState: String, Codable {
    case upcoming, active, completed, missed, skipped
}

enum RunState: String, Codable {
    case active, completed, expired, abandoned, replaced
}

enum ProgramState: String, Codable {
    case active, completed, paused, abandoned
}

enum ProgramType: String, Codable, CaseIterable, Identifiable {
    case foundation, volume, skillGroove, rehabReturn, openPractice
    var id: String { rawValue }
    var label: String {
        switch self {
        case .foundation: return "Foundation"
        case .volume: return "Volume"
        case .skillGroove: return "Skill Groove"
        case .rehabReturn: return "Rehab / Return"
        case .openPractice: return "Open Practice"
        }
    }
    var blurb: String {
        switch self {
        case .foundation: return "Build a movement from a low max."
        case .volume: return "Accumulate clean reps over time."
        case .skillGroove: return "Frequent, low‑fatigue skill exposure."
        case .rehabReturn: return "Gentle rebuilding after a break."
        case .openPractice: return "Keep the movement alive — no fixed timeline."
        }
    }
    var defaultModifier: Double {
        switch self {
        case .foundation: return 0.25
        case .volume: return 0.30
        case .skillGroove: return 0.35
        case .rehabReturn: return 0.20
        case .openPractice: return 0.30
        }
    }
    var defaultDurationWeeks: Int? {
        switch self {
        case .foundation: return 8
        case .volume: return 4
        case .skillGroove: return 12
        case .rehabReturn: return 4
        case .openPractice: return nil
        }
    }
}

enum MaxSource: String, Codable {
    case manualEntry, retest
}

// MARK: - Models

@Model
final class MovementProfile {
    @Attribute(.unique) var id: UUID
    var name: String
    var unitTypeRaw: String
    var currentMax: Int
    var defaultModifier: Double
    var defaultRunGoal: Int
    var defaultPeriodDays: Int
    /// Minutes from midnight (0..1440) marking the daily active window start.
    var activeStartMinute: Int
    /// Minutes from midnight (0..1440) marking the daily active window end.
    var activeEndMinute: Int
    var lifetimeVolume: Int
    var runsWithCurrentMax: Int
    var shelved: Bool
    var lastRetestPromptCount: Int
    var createdAt: Date

    init(name: String,
         unitType: UnitType,
         currentMax: Int,
         defaultModifier: Double = 0.30,
         defaultRunGoal: Int = 100,
         defaultPeriodDays: Int = 5,
         activeStartMinute: Int = 9 * 60,
         activeEndMinute: Int = 21 * 60) {
        self.id = UUID()
        self.name = name
        self.unitTypeRaw = unitType.rawValue
        self.currentMax = currentMax
        self.defaultModifier = defaultModifier
        self.defaultRunGoal = defaultRunGoal
        self.defaultPeriodDays = defaultPeriodDays
        self.activeStartMinute = activeStartMinute
        self.activeEndMinute = activeEndMinute
        self.lifetimeVolume = 0
        self.runsWithCurrentMax = 0
        self.shelved = false
        self.lastRetestPromptCount = 0
        self.createdAt = Date()
    }

    var unitType: UnitType { UnitType(rawValue: unitTypeRaw) ?? .reps }
}

@Model
final class Program {
    @Attribute(.unique) var id: UUID
    var name: String
    var typeRaw: String
    var startDate: Date
    var durationWeeks: Int?
    var stateRaw: String
    var startingMax: Int
    var targetMax: Int?
    var weeklyVolumeTarget: Int?
    var retestEveryRuns: Int
    var modifier: Double
    var defaultRunGoal: Int
    var defaultPeriodDays: Int
    /// Daily blackout window starts as minutes from midnight (0..1440).
    var defaultBlackoutStartMinutes: [Int]
    /// Daily blackout window ends as minutes from midnight (0..1440).
    var defaultBlackoutEndMinutes: [Int]
    var createdAt: Date
    var endedAt: Date?
    var movement: MovementProfile?

    init(name: String,
         type: ProgramType,
         movement: MovementProfile,
         durationWeeks: Int?,
         startingMax: Int,
         targetMax: Int? = nil,
         weeklyVolumeTarget: Int? = nil,
         retestEveryRuns: Int = 10,
         modifier: Double = 0.30,
         defaultRunGoal: Int = 60,
         defaultPeriodDays: Int = 5,
         defaultBlackoutStartMinutes: [Int] = [],
         defaultBlackoutEndMinutes: [Int] = []) {
        self.id = UUID()
        self.name = name
        self.typeRaw = type.rawValue
        self.startDate = Date()
        self.durationWeeks = durationWeeks
        self.stateRaw = ProgramState.active.rawValue
        self.startingMax = startingMax
        self.targetMax = targetMax
        self.weeklyVolumeTarget = weeklyVolumeTarget
        self.retestEveryRuns = retestEveryRuns
        self.modifier = modifier
        self.defaultRunGoal = defaultRunGoal
        self.defaultPeriodDays = defaultPeriodDays
        self.defaultBlackoutStartMinutes = defaultBlackoutStartMinutes
        self.defaultBlackoutEndMinutes = defaultBlackoutEndMinutes
        self.createdAt = Date()
        self.movement = movement
    }

    var type: ProgramType { ProgramType(rawValue: typeRaw) ?? .foundation }
    var state: ProgramState {
        get { ProgramState(rawValue: stateRaw) ?? .active }
        set { stateRaw = newValue.rawValue }
    }
}

@Model
final class Run {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var endsAt: Date
    var endedAt: Date?
    var modifier: Double
    var goal: Int
    var workingAmount: Int
    var periodDays: Int
    /// Minutes from midnight (0..1440) marking the daily active window start.
    var activeStartMinute: Int
    /// Minutes from midnight (0..1440) marking the daily active window end.
    var activeEndMinute: Int
    /// Per-day blackout window starts as minutes from midnight (0..1440).
    var blackoutStartMinutes: [Int]
    /// Per-day blackout window ends as minutes from midnight (0..1440).
    var blackoutEndMinutes: [Int]
    var stateRaw: String
    var notes: String?
    var movement: MovementProfile?
    var program: Program?

    init(movement: MovementProfile,
         program: Program?,
         goal: Int,
         modifier: Double,
         workingAmount: Int,
         periodDays: Int,
         activeStartMinute: Int,
         activeEndMinute: Int,
         blackoutStartMinutes: [Int] = [],
         blackoutEndMinutes: [Int] = [],
         startedAt: Date,
         endsAt: Date) {
        self.id = UUID()
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.endedAt = nil
        self.modifier = modifier
        self.goal = goal
        self.workingAmount = workingAmount
        self.periodDays = periodDays
        self.activeStartMinute = activeStartMinute
        self.activeEndMinute = activeEndMinute
        self.blackoutStartMinutes = blackoutStartMinutes
        self.blackoutEndMinutes = blackoutEndMinutes
        self.stateRaw = RunState.active.rawValue
        self.movement = movement
        self.program = program
    }

    var state: RunState {
        get { RunState(rawValue: stateRaw) ?? .active }
        set { stateRaw = newValue.rawValue }
    }

    var visibleProgramName: String? {
        guard let programName = program?.name.trimmingCharacters(in: .whitespacesAndNewlines),
              !programName.isEmpty else { return nil }
        let movementName = movement?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return programName.caseInsensitiveCompare(movementName) == .orderedSame ? nil : programName
    }
}

@Model
final class TimeBlock {
    @Attribute(.unique) var id: UUID
    var index: Int
    var startTime: Date
    var endTime: Date
    var requiredAmount: Int
    var stateRaw: String
    var loggedAmount: Int?
    var loggedAt: Date?
    var run: Run?

    init(run: Run, index: Int, startTime: Date, endTime: Date, requiredAmount: Int) {
        self.id = UUID()
        self.index = index
        self.startTime = startTime
        self.endTime = endTime
        self.requiredAmount = requiredAmount
        self.stateRaw = BlockState.upcoming.rawValue
        self.run = run
    }

    var state: BlockState {
        get { BlockState(rawValue: stateRaw) ?? .upcoming }
        set { stateRaw = newValue.rawValue }
    }
}

@Model
final class MaxHistory {
    @Attribute(.unique) var id: UUID
    var recordedAt: Date
    var maxValue: Int
    var sourceRaw: String
    var movement: MovementProfile?

    init(movement: MovementProfile, maxValue: Int, source: MaxSource) {
        self.id = UUID()
        self.recordedAt = Date()
        self.maxValue = maxValue
        self.sourceRaw = source.rawValue
        self.movement = movement
    }

    var source: MaxSource { MaxSource(rawValue: sourceRaw) ?? .manualEntry }
}
