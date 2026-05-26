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
    static func refresh(run: Run,
                        blocks: [TimeBlock],
                        now: Date = .now,
                        in context: ModelContext) -> Bool {
        let wasActive = run.state == .active
        let changed = Scheduling.tick(run: run, blocks: blocks, now: now)
        if wasActive && run.state != .active {
            applyFinalizationSideEffects(to: run)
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

    static func undo(_ undo: SetActionUndo, in context: ModelContext) {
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
        NotificationManager.requestAuthorizationIfNeeded { authorized in
            guard authorized, run.state == .active else { return }
            NotificationManager.reschedule(for: run, blocks: blocks)
        }
        haptic(.warning)
    }

    static func abandon(run: Run, in context: ModelContext) {
        let wasActive = run.state == .active
        run.state = .abandoned
        run.endedAt = .now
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
