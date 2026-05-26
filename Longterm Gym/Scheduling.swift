//
//  Scheduling.swift
//  Longterm Gym
//
//  Block generation + tick logic for runs.
//

import Foundation
import SwiftData

extension Date {
    /// Returns this date set to a given minute-of-day (0..1440) of the same calendar day.
    func addingMinuteOfDay(_ m: Int, in cal: Calendar = .current) -> Date {
        let day = cal.startOfDay(for: self)
        return cal.date(byAdding: .second, value: m * 60, to: day) ?? day
    }
}

enum Scheduling {

    /// Compute working amount given a max and a modifier (0.0..1.0).
    static func workingAmount(max maxValue: Int, modifier: Double) -> Int {
        let raw = Int(floor(Double(maxValue) * modifier))
        return Swift.max(1, raw)
    }

    /// Total number of blocks for a run.
    static func totalBlocks(goal: Int, workingAmount: Int) -> Int {
        guard workingAmount > 0 else { return 1 }
        return Swift.max(1, Int(ceil(Double(goal) / Double(workingAmount))))
    }

    /// The active windows the run lives in: one per day in the period, with daily
    /// blackout ranges (in hour units, repeated each day) subtracted.
    /// Day 0 starts at max(now, today's activeStart). Subsequent days from activeStart to activeEnd.
    static func activeWindows(startedAt: Date,
                              periodDays: Int,
                              activeStartMinute: Int,
                              activeEndMinute: Int,
                              blackoutStartMinutes: [Int] = [],
                              blackoutEndMinutes: [Int] = [],
                              calendar: Calendar = .current) -> [(start: Date, end: Date)] {
        // Normalize blackouts as (start,end) minute pairs, clipped to active window, valid only.
        let blackouts: [(Int, Int)] = zip(blackoutStartMinutes, blackoutEndMinutes).compactMap { bs, be in
            let s = Swift.max(activeStartMinute, bs)
            let e = Swift.min(activeEndMinute, be)
            return e > s ? (s, e) : nil
        }

        var out: [(Date, Date)] = []
        for d in 0..<Swift.max(1, periodDays) {
            guard let dayBase = calendar.date(byAdding: .day, value: d, to: startedAt)
            else { continue }
            let dayStart = dayBase.addingMinuteOfDay(activeStartMinute, in: calendar)
            let dayEnd = dayBase.addingMinuteOfDay(activeEndMinute, in: calendar)
            let actualStart = (d == 0) ? Swift.max(dayStart, startedAt) : dayStart
            if actualStart >= dayEnd { continue }

            // Start with the day's active window, subtract each blackout.
            var daySegments: [(Date, Date)] = [(actualStart, dayEnd)]
            for (bsMin, beMin) in blackouts {
                let bs = dayBase.addingMinuteOfDay(bsMin, in: calendar)
                let be = dayBase.addingMinuteOfDay(beMin, in: calendar)
                daySegments = daySegments.flatMap { seg -> [(Date, Date)] in
                    let (s, e) = seg
                    if be <= s || bs >= e { return [seg] }
                    var pieces: [(Date, Date)] = []
                    if bs > s { pieces.append((s, bs)) }
                    if be < e { pieces.append((be, e)) }
                    return pieces
                }
            }
            out.append(contentsOf: daySegments.filter { $0.1 > $0.0 })
        }
        // Fallback to avoid an empty schedule.
        if out.isEmpty {
            out.append((startedAt, startedAt.addingTimeInterval(3600)))
        }
        return out
    }

    /// Generate evenly-spaced (start, end) windows for `totalBlocks` across the active windows.
    static func generateBlockWindows(startedAt: Date,
                                     periodDays: Int,
                                     activeStartMinute: Int,
                                     activeEndMinute: Int,
                                     blackoutStartMinutes: [Int] = [],
                                     blackoutEndMinutes: [Int] = [],
                                     totalBlocks: Int) -> [(start: Date, end: Date)] {
        let windows = activeWindows(startedAt: startedAt,
                                    periodDays: periodDays,
                                    activeStartMinute: activeStartMinute,
                                    activeEndMinute: activeEndMinute,
                                    blackoutStartMinutes: blackoutStartMinutes,
                                    blackoutEndMinutes: blackoutEndMinutes)
        let totalSeconds = windows.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
        let blockSeconds = max(60.0, totalSeconds / Double(max(1, totalBlocks)))

        func dateAt(offset: Double) -> Date {
            var rem = offset
            for w in windows {
                let len = w.end.timeIntervalSince(w.start)
                if rem <= len + 0.001 { return w.start.addingTimeInterval(rem) }
                rem -= len
            }
            return windows.last?.end ?? startedAt
        }

        var result: [(Date, Date)] = []
        for i in 0..<totalBlocks {
            let s = dateAt(offset: Double(i) * blockSeconds)
            let eRaw = Double(i + 1) * blockSeconds
            let cap = totalSeconds
            let e = dateAt(offset: min(eRaw, cap))
            result.append((s, e))
        }
        return result
    }

    /// Total active time of the run in seconds.
    static func totalActiveSeconds(startedAt: Date,
                                   periodDays: Int,
                                   activeStartMinute: Int,
                                   activeEndMinute: Int,
                                   blackoutStartMinutes: [Int] = [],
                                   blackoutEndMinutes: [Int] = []) -> TimeInterval {
        let windows = activeWindows(startedAt: startedAt,
                                    periodDays: periodDays,
                                    activeStartMinute: activeStartMinute,
                                    activeEndMinute: activeEndMinute,
                                    blackoutStartMinutes: blackoutStartMinutes,
                                    blackoutEndMinutes: blackoutEndMinutes)
        return windows.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
    }

    /// Build TimeBlocks for a run and attach them via context. Returns the created blocks.
    @discardableResult
    static func generatePaper(for run: Run, in context: ModelContext) -> [TimeBlock] {
        let total = totalBlocks(goal: run.goal, workingAmount: run.workingAmount)
        let windows = generateBlockWindows(startedAt: run.startedAt,
                                           periodDays: run.periodDays,
                                           activeStartMinute: run.activeStartMinute,
                                           activeEndMinute: run.activeEndMinute,
                                           blackoutStartMinutes: run.blackoutStartMinutes,
                                           blackoutEndMinutes: run.blackoutEndMinutes,
                                           totalBlocks: total)
        // Last block carries the remainder so total reps == goal exactly.
        let baseAmount = run.workingAmount
        let scheduled = baseAmount * (total - 1)
        let lastAmount = max(1, run.goal - scheduled)

        var created: [TimeBlock] = []
        for (i, w) in windows.enumerated() {
            let req = (i == windows.count - 1) ? lastAmount : baseAmount
            let block = TimeBlock(run: run, index: i, startTime: w.start, endTime: w.end, requiredAmount: req)
            context.insert(block)
            created.append(block)
        }
        if let last = windows.last {
            run.endsAt = last.end
        }
        return created
    }

    /// Update block + run states based on `now`. Returns true if anything changed.
    @discardableResult
    static func tick(run: Run, blocks: [TimeBlock], now: Date = .now) -> Bool {
        var changed = false
        guard run.state == .active else { return false }
        for b in blocks {
            switch b.state {
            case .upcoming:
                if now >= b.startTime && now < b.endTime {
                    b.state = .active
                    changed = true
                } else if now >= b.endTime {
                    b.state = .missed
                    changed = true
                }
            case .active:
                if now >= b.endTime {
                    b.state = .missed
                    changed = true
                }
            default: break
            }
        }
        let allDone = blocks.allSatisfy { $0.state == .completed || $0.state == .missed || $0.state == .skipped }
        if allDone {
            let anyMissed = blocks.contains { $0.state == .missed }
            run.state = anyMissed ? .expired : .completed
            run.endedAt = now
            changed = true
        }
        return changed
    }

    /// Friendly description of the cadence for a run (e.g. "every 88 minutes").
    static func cadenceDescription(activeSeconds: TimeInterval, totalBlocks: Int) -> String {
        guard totalBlocks > 0 else { return "—" }
        let perBlock = activeSeconds / Double(totalBlocks)
        let mins = Int((perBlock / 60.0).rounded())
        if mins < 60 { return "about every \(max(1, mins)) min" }
        let hours = mins / 60
        let rem = mins % 60
        if rem == 0 { return "about every \(hours) hr" }
        return "about every \(hours)h \(rem)m"
    }
}
