//
//  ProgramLifecycleTests.swift
//  Longterm GymTests
//

import SwiftData
import XCTest
@testable import Longterm

@MainActor
final class ProgramLifecycleTests: XCTestCase {
    func testStartNextRunReusesExistingProgram() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 9)))
        let movement = MovementProfile(name: "pullups",
                                       unitType: .reps,
                                       currentMax: 20,
                                       activeStartMinute: 8 * 60,
                                       activeEndMinute: 20 * 60)
        let program = Program(name: "pullups",
                              type: .foundation,
                              movement: movement,
                              durationWeeks: 8,
                              startingMax: 20,
                              modifier: 0.25,
                              defaultRunGoal: 40,
                              defaultPeriodDays: 3,
                              plannedEndDate: start.addingTimeInterval(10 * 86_400),
                              defaultBlackoutStartMinutes: [12 * 60],
                              defaultBlackoutEndMinutes: [13 * 60])
        program.startDate = Calendar.current.startOfDay(for: start)
        let previous = Run(movement: movement,
                           program: program,
                           goal: 40,
                           modifier: 0.25,
                           workingAmount: 5,
                           periodDays: 3,
                           activeStartMinute: 8 * 60,
                           activeEndMinute: 20 * 60,
                           startedAt: start,
                           endsAt: start.addingTimeInterval(3 * 86_400))
        previous.state = .completed
        previous.endedAt = start.addingTimeInterval(3 * 86_400)
        context.insert(movement)
        context.insert(program)
        context.insert(previous)
        try context.save()

        let result = try XCTUnwrap(
            RunActions.startNextRun(for: program,
                                    activeRunCount: 0,
                                    startedAt: start.addingTimeInterval(4 * 86_400),
                                    in: context)
        )
        let programs = try context.fetch(FetchDescriptor<Program>())
        let runs = try context.fetch(FetchDescriptor<Run>())
        let blocks = try context.fetch(FetchDescriptor<TimeBlock>())

        XCTAssertEqual(programs.count, 1)
        XCTAssertEqual(runs.count, 2)
        XCTAssertEqual(result.run.program?.id, program.id)
        XCTAssertEqual(result.run.goal, 40)
        XCTAssertEqual(result.run.periodDays, 3)
        XCTAssertEqual(result.run.workingAmount, 5)
        XCTAssertEqual(result.run.blackoutStartMinutes, [12 * 60])
        XCTAssertEqual(result.run.blackoutEndMinutes, [13 * 60])
        XCTAssertFalse(result.blocks.isEmpty)
        XCTAssertTrue(blocks.allSatisfy { $0.run?.id == result.run.id })
    }

    func testStartNextRunRespectsActiveRunLimit() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let movement = MovementProfile(name: "rows", unitType: .reps, currentMax: 12)
        let program = Program(name: "rows",
                              type: .volume,
                              movement: movement,
                              durationWeeks: 4,
                              startingMax: 12,
                              defaultRunGoal: 30,
                              defaultPeriodDays: 2)
        context.insert(movement)
        context.insert(program)
        try context.save()

        XCTAssertNil(RunActions.startNextRun(for: program,
                                             activeRunCount: RunActions.maximumActiveRuns,
                                             in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Run>()).count, 0)
    }

    func testStartRunUsesEditedConfigAndSavesDefaults() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 10)))
        let movement = MovementProfile(name: "rows",
                                       unitType: .reps,
                                       currentMax: 20,
                                       activeStartMinute: 9 * 60,
                                       activeEndMinute: 21 * 60)
        let program = Program(name: "rows",
                              type: .foundation,
                              movement: movement,
                              durationWeeks: 1,
                              startingMax: 20,
                              modifier: 0.30,
                              defaultRunGoal: 30,
                              defaultPeriodDays: 2,
                              plannedEndDate: start.addingTimeInterval(6 * 86_400))
        context.insert(movement)
        context.insert(program)
        try context.save()

        let config = ProgramRunConfig(goal: 50,
                                      modifier: 0.40,
                                      periodDays: 4,
                                      activeStartMinute: 8 * 60,
                                      activeEndMinute: 18 * 60,
                                      blackoutStartMinutes: [12 * 60],
                                      blackoutEndMinutes: [13 * 60],
                                      maxValue: 25)
        let result = try XCTUnwrap(RunActions.startRun(for: program,
                                                       configuration: config,
                                                       activeRunCount: 0,
                                                       startedAt: start,
                                                       in: context))
        let histories = try context.fetch(FetchDescriptor<MaxHistory>())

        XCTAssertEqual(result.run.goal, 50)
        XCTAssertEqual(result.run.modifier, 0.40)
        XCTAssertEqual(result.run.workingAmount, 10)
        XCTAssertEqual(result.run.periodDays, 4)
        XCTAssertEqual(result.run.activeStartMinute, 8 * 60)
        XCTAssertEqual(result.run.activeEndMinute, 18 * 60)
        XCTAssertEqual(result.run.blackoutStartMinutes, [12 * 60])
        XCTAssertEqual(result.run.blackoutEndMinutes, [13 * 60])
        XCTAssertEqual(program.defaultRunGoal, 50)
        XCTAssertEqual(program.defaultPeriodDays, 4)
        XCTAssertEqual(program.modifier, 0.40)
        XCTAssertEqual(movement.defaultRunGoal, 50)
        XCTAssertEqual(movement.defaultPeriodDays, 4)
        XCTAssertEqual(movement.defaultModifier, 0.40)
        XCTAssertEqual(movement.activeStartMinute, 8 * 60)
        XCTAssertEqual(movement.activeEndMinute, 18 * 60)
        XCTAssertEqual(movement.currentMax, 25)
        XCTAssertEqual(histories.count, 1)
        XCTAssertEqual(histories.first?.maxValue, 25)
    }

    func testRepeatProgramCreatesFreshWallWorkFromShelfSetup() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 10)))
        let movement = MovementProfile(name: "pushups",
                                       unitType: .reps,
                                       currentMax: 30,
                                       activeStartMinute: 9 * 60,
                                       activeEndMinute: 21 * 60)
        let oldProgram = Program(name: "pushups",
                                 type: .foundation,
                                 movement: movement,
                                 durationWeeks: 1,
                                 startingMax: 25,
                                 modifier: 0.30,
                                 defaultRunGoal: 60,
                                 defaultPeriodDays: 2,
                                 plannedEndDate: start.addingTimeInterval(2 * 86_400))
        oldProgram.state = .completed
        oldProgram.endedAt = start.addingTimeInterval(2 * 86_400)
        context.insert(movement)
        context.insert(oldProgram)
        try context.save()

        let config = ProgramRunConfig(goal: 90,
                                      modifier: 0.40,
                                      periodDays: 3,
                                      activeStartMinute: 8 * 60,
                                      activeEndMinute: 18 * 60,
                                      blackoutStartMinutes: [],
                                      blackoutEndMinutes: [])
        let result = try XCTUnwrap(RunActions.repeatProgram(from: oldProgram,
                                                            configuration: config,
                                                            activeRunCount: 0,
                                                            startedAt: start,
                                                            in: context))
        let programs = try context.fetch(FetchDescriptor<Program>())
        let newProgram = try XCTUnwrap(result.run.program)

        XCTAssertEqual(programs.count, 2)
        XCTAssertNotEqual(newProgram.id, oldProgram.id)
        XCTAssertEqual(oldProgram.state, .completed)
        XCTAssertEqual(newProgram.state, .active)
        XCTAssertEqual(newProgram.name, oldProgram.name)
        XCTAssertEqual(newProgram.defaultRunGoal, 90)
        XCTAssertEqual(newProgram.defaultPeriodDays, 3)
        XCTAssertEqual(ProgramTimeline.endDate(for: newProgram), Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: start)))
        XCTAssertEqual(result.run.program?.id, newProgram.id)
        XCTAssertEqual(result.run.goal, 90)
        XCTAssertEqual(result.run.periodDays, 3)
        XCTAssertFalse(result.blocks.isEmpty)
    }

    func testRepeatProgramCanUpdateMaxFromPutOnWallConfig() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 10)))
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 30)
        let oldProgram = Program(name: "pushups",
                                 type: .foundation,
                                 movement: movement,
                                 durationWeeks: 1,
                                 startingMax: 30,
                                 modifier: 0.30,
                                 defaultRunGoal: 60,
                                 defaultPeriodDays: 1)
        oldProgram.state = .completed
        context.insert(movement)
        context.insert(oldProgram)
        try context.save()

        let config = ProgramRunConfig(goal: 80,
                                      modifier: 0.40,
                                      periodDays: 1,
                                      activeStartMinute: 9 * 60,
                                      activeEndMinute: 21 * 60,
                                      blackoutStartMinutes: [],
                                      blackoutEndMinutes: [],
                                      maxValue: 40)
        let result = try XCTUnwrap(RunActions.repeatProgram(from: oldProgram,
                                                            configuration: config,
                                                            activeRunCount: 0,
                                                            startedAt: start,
                                                            in: context))
        let newProgram = try XCTUnwrap(result.run.program)
        let histories = try context.fetch(FetchDescriptor<MaxHistory>())

        XCTAssertEqual(movement.currentMax, 40)
        XCTAssertEqual(newProgram.startingMax, 40)
        XCTAssertEqual(result.run.workingAmount, 16)
        XCTAssertEqual(histories.count, 1)
        XCTAssertEqual(histories.first?.maxValue, 40)
        XCTAssertEqual(histories.first?.source, .manualEntry)
    }

    func testStartNextRunDoesNotDuplicateActiveProgramRun() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 30)
        let program = Program(name: "pushups",
                              type: .volume,
                              movement: movement,
                              durationWeeks: 4,
                              startingMax: 30)
        let activeRun = Run(movement: movement,
                            program: program,
                            goal: 60,
                            modifier: 0.30,
                            workingAmount: 9,
                            periodDays: 3,
                            activeStartMinute: 9 * 60,
                            activeEndMinute: 21 * 60,
                            startedAt: now,
                            endsAt: now.addingTimeInterval(3 * 86_400))
        context.insert(movement)
        context.insert(program)
        context.insert(activeRun)
        try context.save()

        XCTAssertNil(RunActions.startNextRun(for: program,
                                             activeRunCount: 1,
                                             in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Run>()).count, 1)
    }

    func testExpiredProgramCannotStartNextRun() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1)))
        let movement = MovementProfile(name: "squats", unitType: .reps, currentMax: 25)
        let program = Program(name: "squats",
                              type: .volume,
                              movement: movement,
                              durationWeeks: 1,
                              startingMax: 25)
        program.startDate = Calendar.current.startOfDay(for: start)
        context.insert(movement)
        context.insert(program)
        try context.save()

        XCTAssertNil(RunActions.startNextRun(for: program,
                                             activeRunCount: 0,
                                             startedAt: start.addingTimeInterval(8 * 86_400),
                                             in: context))
        XCTAssertEqual(program.state, .completed)
        XCTAssertNotNil(program.endedAt)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Run>()).count, 0)
    }

    func testProgramEndDateUsesExactUserRange() throws {
        let movement = MovementProfile(name: "pullups", unitType: .reps, currentMax: 10)
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1)))
        let plannedEnd = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 3, to: start))
        let program = Program(name: "pullups",
                              type: .foundation,
                              movement: movement,
                              durationWeeks: 8,
                              startingMax: 10,
                              plannedEndDate: plannedEnd)
        program.startDate = Calendar.current.startOfDay(for: start)

        XCTAssertEqual(ProgramTimeline.endDate(for: program), plannedEnd)
    }

    func testProgramDisplayEndHandlesSameDayEveningEnd() throws {
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 10)
        let start = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1)))
        let sameDayEvening = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 23)))
        let program = Program(name: "pushups",
                              type: .foundation,
                              movement: movement,
                              durationWeeks: 1,
                              startingMax: 10,
                              plannedEndDate: sameDayEvening)
        program.startDate = Calendar.current.startOfDay(for: start)

        XCTAssertEqual(ProgramTimeline.displayEndDate(for: program), Calendar.current.startOfDay(for: start))
    }

    func testReminderWindowStartsAtCurrentMinute() throws {
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 16, minute: 32)))
        let window = ReminderWindow.initial(savedEndMinute: 21 * 60, now: now)

        XCTAssertEqual(window.startMinute, 16 * 60 + 32)
        XCTAssertEqual(window.endMinute, 21 * 60)
    }

    func testReminderWindowFollowsCurrentMinuteUntilUserEditsStart() throws {
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 16, minute: 45)))
        let window = ReminderWindow.adjusted(startMinute: 16 * 60 + 30,
                                             endMinute: 21 * 60,
                                             followsCurrentTime: true,
                                             now: now)

        XCTAssertEqual(window.startMinute, 16 * 60 + 45)
        XCTAssertEqual(window.endMinute, 21 * 60)
    }

    func testReminderWindowKeepsEditedFutureStartButClampsEditedPastStart() throws {
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: 16, minute: 45)))
        let future = ReminderWindow.adjusted(startMinute: 17 * 60,
                                             endMinute: 21 * 60,
                                             followsCurrentTime: false,
                                             now: now)
        let past = ReminderWindow.adjusted(startMinute: 16 * 60 + 30,
                                           endMinute: 21 * 60,
                                           followsCurrentTime: false,
                                           now: now)

        XCTAssertEqual(future.startMinute, 17 * 60)
        XCTAssertEqual(past.startMinute, 16 * 60 + 45)
    }

    func testDefaultNoReminderWindowsPersistAndClampToDefaultReminderRange() throws {
        let defaults = UserDefaults.standard
        let oldStarts = defaults.object(forKey: AppSettings.defaultNoReminderStartMinutesKey)
        let oldEnds = defaults.object(forKey: AppSettings.defaultNoReminderEndMinutesKey)
        defer {
            if let oldStarts {
                defaults.set(oldStarts, forKey: AppSettings.defaultNoReminderStartMinutesKey)
            } else {
                defaults.removeObject(forKey: AppSettings.defaultNoReminderStartMinutesKey)
            }
            if let oldEnds {
                defaults.set(oldEnds, forKey: AppSettings.defaultNoReminderEndMinutesKey)
            } else {
                defaults.removeObject(forKey: AppSettings.defaultNoReminderEndMinutesKey)
            }
        }

        let windows = [
            BlackoutDraft(startMinute: 8 * 60, endMinute: 10 * 60),
            BlackoutDraft(startMinute: 12 * 60, endMinute: 13 * 60),
            BlackoutDraft(startMinute: 18 * 60, endMinute: 19 * 60)
        ]

        AppSettings.saveNoReminderWindows(windows,
                                          startMinute: 9 * 60,
                                          endMinute: 17 * 60)

        let saved = AppSettings.noReminderWindows(startMinute: 9 * 60,
                                                  endMinute: 17 * 60)
        XCTAssertEqual(saved.map(\.startMinute), [9 * 60, 12 * 60, 16 * 60 + 55])
        XCTAssertEqual(saved.map(\.endMinute), [10 * 60, 13 * 60, 17 * 60])
    }

    func testDeleteSavedSetupRemovesOnlyThatSetupHistory() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 30)
        movement.lifetimeVolume = 12
        movement.runsWithCurrentMax = 1
        let savedProgram = Program(name: "pushups",
                                   type: .foundation,
                                   movement: movement,
                                   durationWeeks: 1,
                                   startingMax: 30)
        savedProgram.state = .abandoned
        let savedRun = Run(movement: movement,
                           program: savedProgram,
                           goal: 12,
                           modifier: 0.40,
                           workingAmount: 12,
                           periodDays: 1,
                           activeStartMinute: 9 * 60,
                           activeEndMinute: 21 * 60,
                           startedAt: now,
                           endsAt: now.addingTimeInterval(3600))
        savedRun.state = .completed
        let savedBlock = TimeBlock(run: savedRun,
                                   index: 0,
                                   startTime: now,
                                   endTime: now.addingTimeInterval(600),
                                   requiredAmount: 12)
        savedBlock.state = .completed
        savedBlock.loggedAmount = 12
        savedBlock.loggedAt = now

        let activeProgram = Program(name: "rows",
                                    type: .foundation,
                                    movement: movement,
                                    durationWeeks: 1,
                                    startingMax: 30)
        let activeRun = Run(movement: movement,
                            program: activeProgram,
                            goal: 10,
                            modifier: 0.30,
                            workingAmount: 9,
                            periodDays: 1,
                            activeStartMinute: 9 * 60,
                            activeEndMinute: 21 * 60,
                            startedAt: now,
                            endsAt: now.addingTimeInterval(3600))
        let activeBlock = TimeBlock(run: activeRun,
                                    index: 0,
                                    startTime: now,
                                    endTime: now.addingTimeInterval(600),
                                    requiredAmount: 9)
        context.insert(movement)
        context.insert(savedProgram)
        context.insert(savedRun)
        context.insert(savedBlock)
        context.insert(activeProgram)
        context.insert(activeRun)
        context.insert(activeBlock)
        try context.save()

        XCTAssertTrue(RunActions.deleteSavedSetup(savedProgram,
                                                  runs: try context.fetch(FetchDescriptor<Run>()),
                                                  blocks: try context.fetch(FetchDescriptor<TimeBlock>()),
                                                  in: context))

        let programs = try context.fetch(FetchDescriptor<Program>())
        let runs = try context.fetch(FetchDescriptor<Run>())
        let blocks = try context.fetch(FetchDescriptor<TimeBlock>())
        XCTAssertEqual(try context.fetch(FetchDescriptor<MovementProfile>()).count, 1)
        XCTAssertEqual(programs.map(\.id), [activeProgram.id])
        XCTAssertEqual(runs.map(\.id), [activeRun.id])
        XCTAssertEqual(blocks.map(\.id), [activeBlock.id])
        XCTAssertEqual(movement.lifetimeVolume, 0)
        XCTAssertEqual(movement.runsWithCurrentMax, 0)
    }

    func testDeleteSavedSetupRefusesActiveSetup() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = Date()
        let movement = MovementProfile(name: "pushups", unitType: .reps, currentMax: 30)
        let program = Program(name: "pushups",
                              type: .foundation,
                              movement: movement,
                              durationWeeks: 1,
                              startingMax: 30)
        let run = Run(movement: movement,
                      program: program,
                      goal: 12,
                      modifier: 0.40,
                      workingAmount: 12,
                      periodDays: 1,
                      activeStartMinute: 9 * 60,
                      activeEndMinute: 21 * 60,
                      startedAt: now,
                      endsAt: now.addingTimeInterval(3600))
        context.insert(movement)
        context.insert(program)
        context.insert(run)
        try context.save()

        XCTAssertFalse(RunActions.deleteSavedSetup(program,
                                                   runs: try context.fetch(FetchDescriptor<Run>()),
                                                   blocks: try context.fetch(FetchDescriptor<TimeBlock>()),
                                                   in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Program>()).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Run>()).count, 1)
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: MovementProfile.self, Program.self, Run.self, TimeBlock.self, MaxHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
