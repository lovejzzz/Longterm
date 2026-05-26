//
//  SchedulingTests.swift
//  Longterm GymTests
//

import XCTest
@testable import Longterm

@MainActor
final class SchedulingTests: XCTestCase {
    private let calendar = Calendar.current

    func testBlackoutSplitsActiveWindow() {
        let startedAt = date(year: 2026, month: 5, day: 25, hour: 8, minute: 0)

        let windows = Scheduling.activeWindows(startedAt: startedAt,
                                               periodDays: 1,
                                               activeStartMinute: 9 * 60,
                                               activeEndMinute: 17 * 60,
                                               blackoutStartMinutes: [12 * 60],
                                               blackoutEndMinutes: [13 * 60],
                                               calendar: calendar)

        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(minuteOfDay(windows[0].start), 9 * 60)
        XCTAssertEqual(minuteOfDay(windows[0].end), 12 * 60)
        XCTAssertEqual(minuteOfDay(windows[1].start), 13 * 60)
        XCTAssertEqual(minuteOfDay(windows[1].end), 17 * 60)
    }

    func testFirstDayStartsAtNowWhenProgramStartsAfterActiveStart() {
        let startedAt = date(year: 2026, month: 5, day: 25, hour: 10, minute: 15)

        let windows = Scheduling.activeWindows(startedAt: startedAt,
                                               periodDays: 1,
                                               activeStartMinute: 9 * 60,
                                               activeEndMinute: 17 * 60,
                                               calendar: calendar)

        XCTAssertEqual(windows.first?.start, startedAt)
        XCTAssertEqual(minuteOfDay(windows.first?.end), 17 * 60)
    }

    func testGeneratedBlocksAreOrderedAndStayInsideActiveWindow() {
        let startedAt = date(year: 2026, month: 5, day: 25, hour: 9, minute: 0)

        let windows = Scheduling.generateBlockWindows(startedAt: startedAt,
                                                      periodDays: 1,
                                                      activeStartMinute: 9 * 60,
                                                      activeEndMinute: 10 * 60,
                                                      totalBlocks: 4)

        XCTAssertEqual(windows.count, 4)
        XCTAssertEqual(windows.first?.start, startedAt)
        XCTAssertEqual(minuteOfDay(windows.last?.end), 10 * 60)
        for index in windows.indices.dropFirst() {
            XCTAssertGreaterThanOrEqual(windows[index].start, windows[index - 1].end)
        }
    }

    func testCadenceDescriptionUsesMinutesAndHours() {
        XCTAssertEqual(Scheduling.cadenceDescription(activeSeconds: 30 * 60, totalBlocks: 10),
                       "about every 3 min")
        XCTAssertEqual(Scheduling.cadenceDescription(activeSeconds: 3 * 60 * 60, totalBlocks: 2),
                       "about every 1h 30m")
    }

    private func date(year: Int, month: Int, day: Int, hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(timeZone: calendar.timeZone,
                                           year: year,
                                           month: month,
                                           day: day,
                                           hour: hour,
                                           minute: minute))!
    }

    private func minuteOfDay(_ date: Date?) -> Int? {
        guard let date else { return nil }
        return calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }
}
