//
//  RunActions.swift
//  Longterm Gym
//
//  Centralized mutations for logging and skipping blocks. Used by the Wall,
//  the Run detail view, and the notification delegate so every entry point
//  produces the same side-effects (lifetime volume, tick, finalize, haptic).
//

import Foundation
import SwiftData
import UIKit

struct ProgramRunConfig: Equatable {
    var goal: Int
    var modifier: Double
    var periodDays: Int
    var activeStartMinute: Int
    var activeEndMinute: Int
    var blackoutStartMinutes: [Int]
    var blackoutEndMinutes: [Int]
    var maxValue: Int? = nil

    var isValid: Bool {
        goal > 0
        && periodDays > 0
        && activeEndMinute > activeStartMinute
        && (maxValue ?? 1) > 0
    }

    static func saved(for program: Program) -> ProgramRunConfig? {
        guard let movement = program.movement else { return nil }
        return ProgramRunConfig(goal: program.defaultRunGoal,
                                modifier: program.modifier,
                                periodDays: program.defaultPeriodDays,
                                activeStartMinute: movement.activeStartMinute,
                                activeEndMinute: movement.activeEndMinute,
                                blackoutStartMinutes: program.defaultBlackoutStartMinutes,
                                blackoutEndMinutes: program.defaultBlackoutEndMinutes,
                                maxValue: movement.currentMax)
    }
}

struct ActiveRunEditConfig: Equatable {
    var goal: Int
    var maxValue: Int
    var modifier: Double
    var activeStartMinute: Int
    var activeEndMinute: Int
    var blackoutStartMinutes: [Int]
    var blackoutEndMinutes: [Int]

    var isValid: Bool {
        goal > 0
        && maxValue > 0
        && activeEndMinute > activeStartMinute
    }
}

@MainActor
enum RunActions {
    static let maximumActiveRuns = 4

    static func canStartActiveRun(currentActiveRunCount count: Int) -> Bool {
        count < maximumActiveRuns
    }

    static func recordMaxHistory(for movement: MovementProfile,
                                 maxValue: Int,
                                 source: MaxSource,
                                 in context: ModelContext) {
        guard maxValue > 0 else { return }
        let history = MaxHistory(movement: movement, maxValue: maxValue, source: source)
        context.insert(history)
    }

    static func updateMax(for movement: MovementProfile,
                          to maxValue: Int,
                          source: MaxSource,
                          in context: ModelContext) {
        guard maxValue > 0 else { return }
        let changed = movement.currentMax != maxValue
        movement.currentMax = maxValue
        movement.runsWithCurrentMax = 0
        movement.lastRetestPromptCount = 0
        if changed {
            recordMaxHistory(for: movement, maxValue: maxValue, source: source, in: context)
        }
    }

    @discardableResult
    static func startNextRun(for program: Program,
                             activeRunCount: Int,
                             startedAt: Date = .now,
                             in context: ModelContext) -> (run: Run, blocks: [TimeBlock])? {
        guard let configuration = ProgramRunConfig.saved(for: program) else { return nil }
        return startRun(for: program,
                        configuration: configuration,
                        activeRunCount: activeRunCount,
                        startedAt: startedAt,
                        in: context)
    }

    @discardableResult
    static func startRun(for program: Program,
                         configuration: ProgramRunConfig,
                         activeRunCount: Int,
                         startedAt: Date = .now,
                         in context: ModelContext) -> (run: Run, blocks: [TimeBlock])? {
        guard canStartActiveRun(currentActiveRunCount: activeRunCount),
              program.state == .active,
              let movement = program.movement,
              configuration.isValid,
              !hasActiveRun(for: program, in: context) else {
            return nil
        }

        let calendar = Calendar.current
        if let programEnd = ProgramTimeline.endDate(for: program, calendar: calendar),
           startedAt >= programEnd {
            program.state = .completed
            program.endedAt = programEnd
            try? context.save()
            return nil
        }

        if let maxValue = configuration.maxValue, movement.currentMax != maxValue {
            updateMax(for: movement, to: maxValue, source: .manualEntry, in: context)
        }

        let savedPeriodDays = max(1, configuration.periodDays)
        let periodDays: Int = {
            guard let programEnd = ProgramTimeline.endDate(for: program, calendar: calendar) else {
                return savedPeriodDays
            }
            let remaining = calendar.dateComponents([.day],
                                                    from: calendar.startOfDay(for: startedAt),
                                                    to: programEnd).day ?? savedPeriodDays
            return max(1, min(savedPeriodDays, remaining))
        }()
        let nominalEnd = calendar.date(byAdding: .day,
                                       value: periodDays,
                                       to: calendar.startOfDay(for: startedAt))
            ?? startedAt.addingTimeInterval(Double(periodDays) * 86_400)
        let workingAmount = Scheduling.workingAmount(max: movement.currentMax,
                                                      modifier: configuration.modifier)
        let blackoutPairs = zip(configuration.blackoutStartMinutes, configuration.blackoutEndMinutes)
            .filter { $0.1 > $0.0 }
        let blackoutStarts = blackoutPairs.map(\.0)
        let blackoutEnds = blackoutPairs.map(\.1)

        program.defaultRunGoal = configuration.goal
        program.defaultPeriodDays = savedPeriodDays
        program.modifier = configuration.modifier
        program.defaultBlackoutStartMinutes = blackoutStarts
        program.defaultBlackoutEndMinutes = blackoutEnds
        movement.defaultRunGoal = configuration.goal
        movement.defaultPeriodDays = savedPeriodDays
        movement.defaultModifier = configuration.modifier
        movement.activeStartMinute = configuration.activeStartMinute
        movement.activeEndMinute = configuration.activeEndMinute

        let run = Run(movement: movement,
                      program: program,
                      goal: configuration.goal,
                      modifier: configuration.modifier,
                      workingAmount: workingAmount,
                      periodDays: periodDays,
                      activeStartMinute: configuration.activeStartMinute,
                      activeEndMinute: configuration.activeEndMinute,
                      blackoutStartMinutes: blackoutStarts,
                      blackoutEndMinutes: blackoutEnds,
                      startedAt: startedAt,
                      endsAt: nominalEnd)
        context.insert(run)
        let blocks = Scheduling.generatePaper(for: run, in: context)
        try? context.save()
        return (run, blocks)
    }

    @discardableResult
    static func repeatProgram(from template: Program,
                              configuration: ProgramRunConfig,
                              activeRunCount: Int,
                              startedAt: Date = .now,
                              in context: ModelContext) -> (run: Run, blocks: [TimeBlock])? {
        guard canStartActiveRun(currentActiveRunCount: activeRunCount),
              configuration.isValid,
              let movement = template.movement else {
            return nil
        }

        let calendar = Calendar.current
        let periodDays = max(1, configuration.periodDays)
        if let maxValue = configuration.maxValue, movement.currentMax != maxValue {
            updateMax(for: movement, to: maxValue, source: .manualEntry, in: context)
        }

        let programStart = calendar.startOfDay(for: startedAt)
        let programEnd = calendar.date(byAdding: .day, value: periodDays, to: programStart)
            ?? startedAt.addingTimeInterval(Double(periodDays) * 86_400)
        let durationWeeks = max(1, Int((Double(periodDays) / 7.0).rounded(.up)))
        let blackoutPairs = zip(configuration.blackoutStartMinutes, configuration.blackoutEndMinutes)
            .filter { $0.1 > $0.0 }
        let blackoutStarts = blackoutPairs.map(\.0)
        let blackoutEnds = blackoutPairs.map(\.1)

        let program = Program(name: template.name,
                              type: template.type,
                              movement: movement,
                              durationWeeks: durationWeeks,
                              startingMax: movement.currentMax,
                              targetMax: template.targetMax,
                              weeklyVolumeTarget: template.weeklyVolumeTarget,
                              retestEveryRuns: template.retestEveryRuns,
                              modifier: configuration.modifier,
                              defaultRunGoal: configuration.goal,
                              defaultPeriodDays: periodDays,
                              plannedEndDate: programEnd,
                              defaultBlackoutStartMinutes: blackoutStarts,
                              defaultBlackoutEndMinutes: blackoutEnds)
        program.startDate = programStart
        context.insert(program)

        return startRun(for: program,
                        configuration: ProgramRunConfig(goal: configuration.goal,
                                                        modifier: configuration.modifier,
                                                        periodDays: periodDays,
                                                        activeStartMinute: configuration.activeStartMinute,
                                                        activeEndMinute: configuration.activeEndMinute,
                                                        blackoutStartMinutes: blackoutStarts,
                                                        blackoutEndMinutes: blackoutEnds,
                                                        maxValue: configuration.maxValue),
                        activeRunCount: activeRunCount,
                        startedAt: startedAt,
                        in: context)
    }

    @discardableResult
    static func editActiveRun(_ run: Run,
                              blocks: [TimeBlock],
                              configuration: ActiveRunEditConfig,
                              now: Date = .now,
                              in context: ModelContext) -> [TimeBlock]? {
        guard run.state == .active, configuration.isValid else { return nil }

        let reminderWindow = ReminderWindow.adjusted(startMinute: configuration.activeStartMinute,
                                                     endMinute: configuration.activeEndMinute,
                                                     followsCurrentTime: false,
                                                     now: now)
        guard reminderWindow.endMinute > reminderWindow.startMinute else { return nil }

        let sorted = blocks
            .filter { $0.run?.id == run.id }
            .sorted {
                if $0.index == $1.index {
                    return $0.startTime < $1.startTime
                }
                return $0.index < $1.index
            }
        let handledStates: Set<BlockState> = [.completed, .missed, .skipped]
        let handled = sorted.filter { handledStates.contains($0.state) }
        let pending = sorted.filter { !handledStates.contains($0.state) }
        let completedAmount = handled
            .filter { $0.state == .completed }
            .reduce(0) { $0 + ($1.loggedAmount ?? $1.requiredAmount) }
        let remainingGoal = max(0, configuration.goal - completedAmount)

        for (index, block) in handled.sorted(by: { $0.startTime < $1.startTime }).enumerated() {
            block.index = index
        }
        for block in pending {
            context.delete(block)
        }

        let blackoutPairs = zip(configuration.blackoutStartMinutes, configuration.blackoutEndMinutes)
            .filter { $0.1 > $0.0 }
        let blackoutStarts = blackoutPairs.map(\.0)
        let blackoutEnds = blackoutPairs.map(\.1)
        if let movement = run.movement, movement.currentMax != configuration.maxValue {
            updateMax(for: movement, to: configuration.maxValue, source: .manualEntry, in: context)
        }
        let workingAmount = Scheduling.workingAmount(max: configuration.maxValue,
                                                     modifier: configuration.modifier)

        run.goal = configuration.goal
        run.modifier = configuration.modifier
        run.workingAmount = workingAmount
        run.activeStartMinute = reminderWindow.startMinute
        run.activeEndMinute = reminderWindow.endMinute
        run.blackoutStartMinutes = blackoutStarts
        run.blackoutEndMinutes = blackoutEnds
        run.movement?.activeStartMinute = reminderWindow.startMinute
        run.movement?.activeEndMinute = reminderWindow.endMinute
        run.movement?.defaultModifier = configuration.modifier
        run.movement?.defaultRunGoal = configuration.goal
        run.program?.modifier = configuration.modifier
        run.program?.defaultRunGoal = configuration.goal
        run.program?.defaultBlackoutStartMinutes = blackoutStarts
        run.program?.defaultBlackoutEndMinutes = blackoutEnds

        if remainingGoal == 0 {
            complete(run: run, in: context)
            return handled
        }

        run.state = .active
        run.endedAt = nil
        let newBlocks = rebuildRemainingBlocks(for: run,
                                                remainingGoal: remainingGoal,
                                                workingAmount: workingAmount,
                                                startIndex: handled.count,
                                                periodDays: daysRemaining(for: run, now: now),
                                                activeStartMinute: reminderWindow.startMinute,
                                                activeEndMinute: reminderWindow.endMinute,
                                                blackoutStartMinutes: blackoutStarts,
                                                blackoutEndMinutes: blackoutEnds,
                                                now: now,
                                                in: context)
        try? context.save()
        return handled + newBlocks
    }

    @discardableResult
    static func refresh(run: Run,
                        blocks: [TimeBlock],
                        now: Date = .now,
                        in context: ModelContext) -> Bool {
        let wasActive = run.state == .active
        let changed = Scheduling.tick(run: run, blocks: blocks, now: now)
        if wasActive && run.state != .active {
            applyFinalizationSideEffects(to: run)
            completeProgramIfDurationElapsed(for: run.program, now: now)
        }
        if changed { try? context.save() }
        return changed
    }

    @discardableResult
    static func log(block: TimeBlock, in context: ModelContext) -> SetActionUndo? {
        guard block.state == .upcoming || block.state == .active,
              let run = block.run else { return nil }
        let previousRunState = run.state
        let previousRunEndedAt = run.endedAt
        let undo = SetActionUndo(blockId: block.id,
                                 runId: run.id,
                                 previousBlockState: block.state,
                                 previousLoggedAmount: block.loggedAmount,
                                 previousLoggedAt: block.loggedAt,
                                 previousRunState: previousRunState,
                                 previousRunEndedAt: previousRunEndedAt,
                                 lifetimeDelta: block.requiredAmount,
                                 finalizedRun: false,
                                 message: "Set logged.")
        block.state = .completed
        block.loggedAmount = block.requiredAmount
        block.loggedAt = .now
        run.movement?.lifetimeVolume += block.requiredAmount
        NotificationManager.cancel(blockId: block.id, for: run.id)
        let finalized = finalizeIfNeeded(run: run, in: context)
        haptic(.success)
        return undo.with(finalizedRun: finalized)
    }

    @discardableResult
    static func skip(block: TimeBlock, in context: ModelContext) -> SetActionUndo? {
        guard block.state == .active || block.state == .upcoming,
              let run = block.run else { return nil }
        let previousRunState = run.state
        let previousRunEndedAt = run.endedAt
        let undo = SetActionUndo(blockId: block.id,
                                 runId: run.id,
                                 previousBlockState: block.state,
                                 previousLoggedAmount: block.loggedAmount,
                                 previousLoggedAt: block.loggedAt,
                                 previousRunState: previousRunState,
                                 previousRunEndedAt: previousRunEndedAt,
                                 lifetimeDelta: 0,
                                 finalizedRun: false,
                                 message: "Set skipped.")
        block.state = .skipped
        NotificationManager.cancel(blockId: block.id, for: run.id)
        let finalized = finalizeIfNeeded(run: run, in: context)
        haptic(.warning)
        return undo.with(finalizedRun: finalized)
    }

    static func undo(_ undo: SetActionUndo, in context: ModelContext, soundSlot: Int? = nil) {
        let blockId = undo.blockId
        var blockDescriptor = FetchDescriptor<TimeBlock>(predicate: #Predicate { $0.id == blockId })
        blockDescriptor.fetchLimit = 1
        guard let block = try? context.fetch(blockDescriptor).first,
              let run = block.run else { return }

        block.state = undo.previousBlockState
        block.loggedAmount = undo.previousLoggedAmount
        block.loggedAt = undo.previousLoggedAt
        if undo.lifetimeDelta > 0 {
            let current = run.movement?.lifetimeVolume ?? 0
            run.movement?.lifetimeVolume = max(0, current - undo.lifetimeDelta)
        }
        if undo.finalizedRun {
            run.state = undo.previousRunState
            run.endedAt = undo.previousRunEndedAt
            if let movement = run.movement, movement.runsWithCurrentMax > 0 {
                movement.runsWithCurrentMax -= 1
            }
        }
        let runId = run.id
        let blocks = (try? context.fetch(FetchDescriptor<TimeBlock>(predicate: #Predicate { $0.run?.id == runId }))) ?? []
        try? context.save()
        if run.state == .active {
            NotificationManager.rescheduleIfAuthorized(for: run, blocks: blocks, soundSlot: soundSlot)
        }
        haptic(.warning)
    }

    @discardableResult
    static func undoCurrentCompletedBlock(_ block: TimeBlock,
                                          now: Date = .now,
                                          in context: ModelContext,
                                          soundSlot: Int? = nil) -> Bool {
        guard block.state == .completed,
              now >= block.startTime,
              now < block.endTime,
              let run = block.run,
              run.state == .active || run.state == .completed else {
            return false
        }

        let undo = SetActionUndo(blockId: block.id,
                                 runId: run.id,
                                 previousBlockState: .active,
                                 previousLoggedAmount: nil,
                                 previousLoggedAt: nil,
                                 previousRunState: .active,
                                 previousRunEndedAt: nil,
                                 lifetimeDelta: block.loggedAmount ?? block.requiredAmount,
                                 finalizedRun: run.state != .active,
                                 message: "")
        self.undo(undo, in: context, soundSlot: soundSlot)
        return true
    }

    static func abandon(run: Run, in context: ModelContext) {
        let wasActive = run.state == .active
        run.state = .abandoned
        run.endedAt = .now
        if let program = run.program {
            program.state = .abandoned
            program.endedAt = run.endedAt
        }
        let runId = run.id
        let blocks = (try? context.fetch(FetchDescriptor<TimeBlock>(predicate: #Predicate { $0.run?.id == runId }))) ?? []
        for b in blocks where b.state == .upcoming || b.state == .active {
            b.state = .missed
        }
        if wasActive {
            applyFinalizationSideEffects(to: run)
        }
        try? context.save()
        haptic(.warning)
    }

    static func complete(run: Run, in context: ModelContext) {
        let wasActive = run.state == .active
        run.state = .completed
        run.endedAt = .now
        if wasActive {
            applyFinalizationSideEffects(to: run)
            completeProgramIfDurationElapsed(for: run.program, now: .now)
        }
        try? context.save()
        haptic(.success)
    }

    static func deleteExercise(_ movement: MovementProfile,
                               runs: [Run],
                               blocks: [TimeBlock],
                               programs: [Program],
                               histories: [MaxHistory],
                               in context: ModelContext) {
        let runIds = Set(runs.map(\.id))
        for run in runs {
            NotificationManager.cancelAll(for: run.id)
        }
        for block in blocks {
            if let run = block.run, runIds.contains(run.id) {
                context.delete(block)
            }
        }
        for history in histories {
            context.delete(history)
        }
        for run in runs {
            context.delete(run)
        }
        for program in programs {
            context.delete(program)
        }
        context.delete(movement)
        try? context.save()
        haptic(.warning)
    }

    @discardableResult
    static func deleteSavedSetup(_ program: Program,
                                 runs: [Run],
                                 blocks: [TimeBlock],
                                 in context: ModelContext) -> Bool {
        let programId = program.id
        let setupRuns = runs.filter { $0.program?.id == programId }
        guard !setupRuns.contains(where: { $0.state == .active }) else {
            return false
        }

        let runIds = Set(setupRuns.map(\.id))
        let setupBlocks = blocks.filter { block in
            guard let run = block.run else { return false }
            return runIds.contains(run.id)
        }
        let loggedDelta = setupBlocks
            .filter { $0.state == .completed }
            .reduce(0) { $0 + ($1.loggedAmount ?? $1.requiredAmount) }
        if let movement = program.movement {
            movement.lifetimeVolume = max(0, movement.lifetimeVolume - loggedDelta)
            let finalizedRuns = setupRuns.filter { $0.state != .active }.count
            movement.runsWithCurrentMax = max(0, movement.runsWithCurrentMax - finalizedRuns)
        }

        for run in setupRuns {
            NotificationManager.cancelAll(for: run.id)
        }
        for block in setupBlocks {
            context.delete(block)
        }
        for run in setupRuns {
            context.delete(run)
        }
        context.delete(program)
        try? context.save()
        haptic(.warning)
        return true
    }

    @discardableResult
    private static func finalizeIfNeeded(run: Run, in context: ModelContext) -> Bool {
        let wasActive = run.state == .active
        let runId = run.id
        let blocks = (try? context.fetch(FetchDescriptor<TimeBlock>(predicate: #Predicate { $0.run?.id == runId }))) ?? []
        let changed = refresh(run: run, blocks: blocks, in: context)
        if !changed { try? context.save() }
        return wasActive && run.state != .active
    }

    private static func applyFinalizationSideEffects(to run: Run) {
        NotificationManager.cancelAll(for: run.id)
        run.movement?.runsWithCurrentMax += 1
    }

    private static func completeProgramIfDurationElapsed(for program: Program?, now: Date) {
        guard let program,
              program.state == .active,
              let endDate = ProgramTimeline.endDate(for: program),
              now >= endDate else {
            return
        }
        program.state = .completed
        program.endedAt = now
    }

    private static func rebuildRemainingBlocks(for run: Run,
                                               remainingGoal: Int,
                                               workingAmount: Int,
                                               startIndex: Int,
                                               periodDays: Int,
                                               activeStartMinute: Int,
                                               activeEndMinute: Int,
                                               blackoutStartMinutes: [Int],
                                               blackoutEndMinutes: [Int],
                                               now: Date,
                                               in context: ModelContext) -> [TimeBlock] {
        let count = Scheduling.totalBlocks(goal: remainingGoal, workingAmount: workingAmount)
        let windows = Scheduling.generateBlockWindows(startedAt: now,
                                                       periodDays: periodDays,
                                                       activeStartMinute: activeStartMinute,
                                                       activeEndMinute: activeEndMinute,
                                                       blackoutStartMinutes: blackoutStartMinutes,
                                                       blackoutEndMinutes: blackoutEndMinutes,
                                                       totalBlocks: count)
        let scheduled = workingAmount * max(0, windows.count - 1)
        let lastAmount = max(1, remainingGoal - scheduled)
        var created: [TimeBlock] = []
        for (offset, window) in windows.enumerated() {
            let amount = offset == windows.count - 1 ? lastAmount : workingAmount
            let block = TimeBlock(run: run,
                                  index: startIndex + offset,
                                  startTime: window.start,
                                  endTime: window.end,
                                  requiredAmount: amount)
            context.insert(block)
            created.append(block)
        }
        if let last = windows.last {
            run.endsAt = last.end
        }
        return created
    }

    private static func daysRemaining(for run: Run,
                                      now: Date,
                                      calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: run.endsAt)
        return max(1, (calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1)
    }

    private static func hasActiveRun(for program: Program, in context: ModelContext) -> Bool {
        let programId = program.id
        let active = RunState.active.rawValue
        var descriptor = FetchDescriptor<Run>(
            predicate: #Predicate { $0.program?.id == programId && $0.stateRaw == active }
        )
        descriptor.fetchLimit = 1
        return ((try? context.fetch(descriptor).isEmpty) == false)
    }

    private static func haptic(_ kind: UINotificationFeedbackGenerator.FeedbackType) {
        let gen = UINotificationFeedbackGenerator()
        gen.notificationOccurred(kind)
    }
}

struct SetActionUndo: Identifiable, Equatable {
    let id = UUID()
    let blockId: UUID
    let runId: UUID
    let previousBlockState: BlockState
    let previousLoggedAmount: Int?
    let previousLoggedAt: Date?
    let previousRunState: RunState
    let previousRunEndedAt: Date?
    let lifetimeDelta: Int
    let finalizedRun: Bool
    let message: String

    func with(finalizedRun: Bool) -> SetActionUndo {
        SetActionUndo(blockId: blockId,
                      runId: runId,
                      previousBlockState: previousBlockState,
                      previousLoggedAmount: previousLoggedAmount,
                      previousLoggedAt: previousLoggedAt,
                      previousRunState: previousRunState,
                      previousRunEndedAt: previousRunEndedAt,
                      lifetimeDelta: lifetimeDelta,
                      finalizedRun: finalizedRun,
                      message: message)
    }
}
