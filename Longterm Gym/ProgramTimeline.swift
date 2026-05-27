//
//  ProgramTimeline.swift
//  Longterm Gym
//

import Foundation

enum ProgramTimeline {
    /// Exclusive program end date. New programs store the exact end selected
    /// by the user; older records fall back to the previous week-based field.
    static func endDate(for program: Program, calendar: Calendar = .current) -> Date? {
        if let plannedEndDate = program.plannedEndDate {
            return plannedEndDate
        }
        guard let weeks = program.durationWeeks, weeks > 0 else { return nil }
        let start = calendar.startOfDay(for: program.startDate)
        return calendar.date(byAdding: .day, value: weeks * 7, to: start)
    }

    static func displayEndDate(for program: Program, calendar: Calendar = .current) -> Date? {
        guard let end = endDate(for: program, calendar: calendar) else { return nil }
        let endStart = calendar.startOfDay(for: end)
        if end == endStart {
            return calendar.date(byAdding: .day, value: -1, to: end) ?? end
        }
        return endStart
    }
}
