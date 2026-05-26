//
//  ExerciseDeletionTests.swift
//  Longterm GymTests
//

import SwiftData
import XCTest
@testable import Longterm

@MainActor
final class ExerciseDeletionTests: XCTestCase {
    func testDeleteExerciseRemovesRelatedData() throws {
        let container = try ModelContainer(
            for: MovementProfile.self, Program.self, Run.self, TimeBlock.self, MaxHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "rows", unitType: .reps, currentMax: 10)
        let program = Program(name: "rows",
                              type: .volume,
                              movement: movement,
                              durationWeeks: 1,
                              startingMax: 10)
        let run = Run(movement: movement,
                      program: program,
                      goal: 20,
                      modifier: 0.30,
                      workingAmount: 3,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 17 * 60,
                      startedAt: now,
                      endsAt: now.addingTimeInterval(60 * 60))
        let block = TimeBlock(run: run,
                              index: 0,
                              startTime: now,
                              endTime: now.addingTimeInterval(10 * 60),
                              requiredAmount: 3)
        let history = MaxHistory(movement: movement, maxValue: 10, source: .manualEntry)

        context.insert(movement)
        context.insert(program)
        context.insert(run)
        context.insert(block)
        context.insert(history)
        try context.save()

        RunActions.deleteExercise(movement,
                                  runs: [run],
                                  blocks: [block],
                                  programs: [program],
                                  histories: [history],
                                  in: context)

        XCTAssertEqual(try context.fetch(FetchDescriptor<MovementProfile>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Program>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Run>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TimeBlock>()).count, 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<MaxHistory>()).count, 0)
    }
}
