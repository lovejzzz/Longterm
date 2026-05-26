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

    func testReminderFireDateUsesBlockMidpoint() throws {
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
                       now.addingTimeInterval(200).timeIntervalSince1970,
                       accuracy: 0.001)
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: MovementProfile.self, Program.self, Run.self, TimeBlock.self, MaxHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
