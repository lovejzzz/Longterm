//
//  HardeningTests.swift
//  Longterm GymTests
//

import SwiftData
import XCTest
@testable import Longterm

@MainActor
final class HardeningTests: XCTestCase {
    func testStartPolicyCapsActiveRunsAtFour() {
        XCTAssertTrue(RunActions.canStartActiveRun(currentActiveRunCount: 0))
        XCTAssertTrue(RunActions.canStartActiveRun(currentActiveRunCount: 3))
        XCTAssertFalse(RunActions.canStartActiveRun(currentActiveRunCount: 4))
        XCTAssertFalse(RunActions.canStartActiveRun(currentActiveRunCount: 5))
    }

    func testWorkingAmountUsesFloor() {
        XCTAssertEqual(Scheduling.workingAmount(max: 9, modifier: 0.30), 2)
        XCTAssertEqual(Scheduling.workingAmount(max: 3, modifier: 0.20), 1)
    }

    func testTestReminderRequestHasNoDelay() {
        let request = NotificationManager.testReminderRequest()

        XCTAssertNil(request.trigger)
        XCTAssertEqual(request.content.title, "Test reminder")
    }

    func testActiveRunRefreshCadenceMatchesVisibleCountdown() {
        XCTAssertLessThanOrEqual(AppTiming.activeRunRefreshInterval, 1)
    }

    func testRefreshActivatesUpcomingBlockAtStartBoundary() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let program = Program(name: "pushups", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 3,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now.addingTimeInterval(-60),
                      endsAt: now.addingTimeInterval(300))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now,
                              endTime: now.addingTimeInterval(300),
                              requiredAmount: 3)
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        try context.save()

        XCTAssertTrue(RunActions.refresh(run: run, blocks: [block], now: now, in: context))
        XCTAssertEqual(block.state, .active)
        XCTAssertEqual(run.state, .active)
    }

    func testUndoCurrentCompletedBlockRestoresActiveFinalSetInsideWindow() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let program = Program(name: "pushups", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 3,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now.addingTimeInterval(-60),
                      endsAt: now.addingTimeInterval(300))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now.addingTimeInterval(-60),
                              endTime: now.addingTimeInterval(300),
                              requiredAmount: 3)
        block.state = .active
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        try context.save()

        XCTAssertNotNil(RunActions.log(block: block, in: context))
        XCTAssertEqual(block.state, .completed)
        XCTAssertEqual(run.state, .completed)
        XCTAssertEqual(movement.lifetimeVolume, 3)
        XCTAssertEqual(movement.runsWithCurrentMax, 1)

        XCTAssertTrue(RunActions.undoCurrentCompletedBlock(block,
                                                           now: now.addingTimeInterval(60),
                                                           in: context))
        XCTAssertEqual(block.state, .active)
        XCTAssertNil(block.loggedAmount)
        XCTAssertNil(block.loggedAt)
        XCTAssertEqual(run.state, .active)
        XCTAssertNil(run.endedAt)
        XCTAssertEqual(movement.lifetimeVolume, 0)
        XCTAssertEqual(movement.runsWithCurrentMax, 0)
    }

    func testUndoCurrentCompletedBlockRefusesAfterWindowCloses() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "rows", unitType: .reps, currentMax: 10)
        let program = Program(name: "rows", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 3,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now.addingTimeInterval(-60),
                      endsAt: now.addingTimeInterval(60))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now.addingTimeInterval(-60),
                              endTime: now.addingTimeInterval(60),
                              requiredAmount: 3)
        block.state = .active
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        try context.save()

        XCTAssertNotNil(RunActions.log(block: block, in: context))

        XCTAssertFalse(RunActions.undoCurrentCompletedBlock(block,
                                                            now: now.addingTimeInterval(120),
                                                            in: context))
        XCTAssertEqual(block.state, .completed)
        XCTAssertEqual(run.state, .completed)
        XCTAssertEqual(movement.lifetimeVolume, 3)
    }

    func testEditActiveRunKeepsHandledBlocksAndRebuildsRemainingWork() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026,
                                                                   month: 6,
                                                                   day: 1,
                                                                   hour: 10,
                                                                   minute: 15)))
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let program = Program(name: "pushups",
                              type: .volume,
                              movement: movement,
                              durationWeeks: 1,
                              startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 30,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 21 * 60,
                      startedAt: now.addingTimeInterval(-3600),
                      endsAt: now.addingTimeInterval(8 * 3600))
        let completed = TimeBlock(run: run,
                                  index: 0,
                                  startTime: now.addingTimeInterval(-3600),
                                  endTime: now.addingTimeInterval(-3000),
                                  requiredAmount: 3)
        completed.state = .completed
        completed.loggedAmount = 3
        let skipped = TimeBlock(run: run,
                                index: 1,
                                startTime: now.addingTimeInterval(-3000),
                                endTime: now.addingTimeInterval(-2400),
                                requiredAmount: 3)
        skipped.state = .skipped
        let oldActive = TimeBlock(run: run,
                                  index: 2,
                                  startTime: now.addingTimeInterval(-600),
                                  endTime: now.addingTimeInterval(600),
                                  requiredAmount: 3)
        oldActive.state = .active
        let oldUpcoming = TimeBlock(run: run,
                                    index: 3,
                                    startTime: now.addingTimeInterval(600),
                                    endTime: now.addingTimeInterval(1800),
                                    requiredAmount: 3)
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(completed)
        context.insert(skipped)
        context.insert(oldActive)
        context.insert(oldUpcoming)
        try context.save()

        let editedBlocks = try XCTUnwrap(RunActions.editActiveRun(
            run,
            blocks: [completed, skipped, oldActive, oldUpcoming],
            configuration: ActiveRunEditConfig(goal: 25,
                                               maxValue: 20,
                                               modifier: 0.50,
                                               activeStartMinute: 9 * 60,
                                               activeEndMinute: 20 * 60,
                                               blackoutStartMinutes: [],
                                               blackoutEndMinutes: []),
            now: now,
            in: context
        ))
        let stored = try context.fetch(FetchDescriptor<TimeBlock>())
        let storedIds = Set(stored.map(\.id))
        let rebuilt = stored
            .filter { $0.id != completed.id && $0.id != skipped.id }
            .sorted { $0.index < $1.index }

        XCTAssertEqual(editedBlocks.count, 5)
        XCTAssertTrue(storedIds.contains(completed.id))
        XCTAssertTrue(storedIds.contains(skipped.id))
        XCTAssertFalse(storedIds.contains(oldActive.id))
        XCTAssertFalse(storedIds.contains(oldUpcoming.id))
        XCTAssertEqual(completed.state, .completed)
        XCTAssertEqual(completed.loggedAmount, 3)
        XCTAssertEqual(skipped.state, .skipped)
        XCTAssertEqual(completed.index, 0)
        XCTAssertEqual(skipped.index, 1)
        XCTAssertEqual(rebuilt.map(\.requiredAmount), [10, 10, 2])
        XCTAssertEqual(rebuilt.map(\.index), [2, 3, 4])
        XCTAssertEqual(run.goal, 25)
        XCTAssertEqual(run.workingAmount, 10)
        XCTAssertEqual(run.activeStartMinute, 10 * 60 + 15)
        XCTAssertEqual(movement.currentMax, 20)
        XCTAssertEqual(program.defaultRunGoal, 25)
    }

    func testRecordMaxHistoryCreatesInitialEntry() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let movement = MovementProfile(name: "pullups", unitType: .reps, currentMax: 4)
        context.insert(movement)

        RunActions.recordMaxHistory(for: movement, maxValue: 4, source: .manualEntry, in: context)
        try context.save()

        let histories = try context.fetch(FetchDescriptor<MaxHistory>())
        XCTAssertEqual(histories.count, 1)
        XCTAssertEqual(histories.first?.maxValue, 4)
        XCTAssertEqual(histories.first?.source, .manualEntry)
        XCTAssertEqual(histories.first?.movement?.id, movement.id)
    }

    func testRefreshFinalizesExpiredRunAndCountsOneRunAtCurrentMax() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "rows", unitType: .reps, currentMax: 10)
        let program = Program(name: "rows", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 3,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now.addingTimeInterval(-600),
                      endsAt: now.addingTimeInterval(-300))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now.addingTimeInterval(-600),
                              endTime: now.addingTimeInterval(-300),
                              requiredAmount: 3)
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        try context.save()

        XCTAssertTrue(RunActions.refresh(run: run, blocks: [block], now: now, in: context))
        XCTAssertEqual(block.state, .missed)
        XCTAssertEqual(run.state, .expired)
        XCTAssertNotNil(run.endedAt)
        XCTAssertEqual(movement.runsWithCurrentMax, 1)

        XCTAssertFalse(RunActions.refresh(run: run, blocks: [block], now: now.addingTimeInterval(60), in: context))
        XCTAssertEqual(movement.runsWithCurrentMax, 1)
    }

    func testReminderFireDateUsesBlockStart() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let program = Program(name: "pushups", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 3,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now,
                      endsAt: now.addingTimeInterval(300))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now.addingTimeInterval(100),
                              endTime: now.addingTimeInterval(300),
                              requiredAmount: 3)
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        try context.save()

        let fireDate = try XCTUnwrap(NotificationManager.reminderFireDate(for: block, now: now))
        XCTAssertEqual(fireDate.timeIntervalSince1970,
                       now.addingTimeInterval(100).timeIntervalSince1970,
                       accuracy: 0.001)
    }

    func testReminderFireDateForOpenBlockIsNotRescheduled() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let program = Program(name: "pushups", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 3,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now.addingTimeInterval(-60),
                      endsAt: now.addingTimeInterval(300))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now.addingTimeInterval(-60),
                              endTime: now.addingTimeInterval(300),
                              requiredAmount: 3)
        block.state = .active
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        try context.save()

        XCTAssertNil(NotificationManager.reminderFireDate(for: block, now: now))
    }

    func testReminderSoundSlotsCycleThroughBundledSounds() {
        XCTAssertEqual(NotificationManager.reminderSoundFilename(forSoundSlot: 0), "notificationSound.wav")
        XCTAssertEqual(NotificationManager.reminderSoundFilename(forSoundSlot: 1), "notificationSound2.wav")
        XCTAssertEqual(NotificationManager.reminderSoundFilename(forSoundSlot: 2), "notificationSound3.wav")
        XCTAssertEqual(NotificationManager.reminderSoundFilename(forSoundSlot: 3), "notificationSound.wav")
    }

    func testReminderSoundSlotUsesActiveRunStartOrder() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let program = Program(name: "pushups", type: .volume, movement: movement, durationWeeks: 1, startingMax: 10)
        let firstRun = Run(movement: movement,
                           program: program,
                           goal: 3,
                           modifier: 0.30,
                           workingAmount: 3,
                           periodDays: 1,
                           activeStartMinute: 9 * 60,
                           activeEndMinute: 17 * 60,
                           startedAt: now,
                           endsAt: now.addingTimeInterval(300))
        let secondRun = Run(movement: movement,
                            program: program,
                            goal: 3,
                            modifier: 0.30,
                            workingAmount: 3,
                            periodDays: 1,
                            activeStartMinute: 9 * 60,
                            activeEndMinute: 17 * 60,
                            startedAt: now.addingTimeInterval(60),
                            endsAt: now.addingTimeInterval(300))
        context.insert(movement)
        context.insert(program)
        context.insert(firstRun)
        context.insert(secondRun)
        try context.save()

        XCTAssertEqual(NotificationManager.soundSlot(for: firstRun, among: [secondRun, firstRun]), 0)
        XCTAssertEqual(NotificationManager.soundSlot(for: secondRun, among: [secondRun, firstRun]), 1)
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: MovementProfile.self, Program.self, Run.self, TimeBlock.self, MaxHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
