//
//  AppSettings.swift
//  Longterm Gym
//

import Foundation

enum AppSettings {
    static let defaultStartMinuteKey = "defaultStartMinute"
    static let defaultEndMinuteKey = "defaultEndMinute"
    static let defaultSetModifierKey = "defaultSetModifier"
    static let defaultNoReminderStartMinutesKey = "defaultNoReminderStartMinutes"
    static let defaultNoReminderEndMinutesKey = "defaultNoReminderEndMinutes"

    static var defaultStartMinute: Int {
        let stored = UserDefaults.standard.object(forKey: defaultStartMinuteKey) as? Int
        return stored ?? 9 * 60
    }

    static var defaultEndMinute: Int {
        let stored = UserDefaults.standard.object(forKey: defaultEndMinuteKey) as? Int
        return stored ?? 21 * 60
    }

    static var defaultSetModifier: Double {
        let stored = UserDefaults.standard.object(forKey: defaultSetModifierKey) as? Double
        return stored ?? 0.3
    }

    static var defaultNoReminderStartMinutes: [Int] {
        UserDefaults.standard.array(forKey: defaultNoReminderStartMinutesKey) as? [Int] ?? []
    }

    static var defaultNoReminderEndMinutes: [Int] {
        UserDefaults.standard.array(forKey: defaultNoReminderEndMinutesKey) as? [Int] ?? []
    }

    static var defaultNoReminderWindows: [BlackoutDraft] {
        noReminderWindows(startMinute: defaultStartMinute,
                          endMinute: defaultEndMinute)
    }

    static func noReminderWindows(startMinute: Int,
                                  endMinute: Int) -> [BlackoutDraft] {
        clampedNoReminderWindows(starts: defaultNoReminderStartMinutes,
                                 ends: defaultNoReminderEndMinutes,
                                 startMinute: startMinute,
                                 endMinute: endMinute)
    }

    static func saveNoReminderWindows(_ windows: [BlackoutDraft],
                                      startMinute: Int,
                                      endMinute: Int) {
        let clamped = clampedNoReminderWindows(windows,
                                               startMinute: startMinute,
                                               endMinute: endMinute)
        UserDefaults.standard.set(clamped.map(\.startMinute), forKey: defaultNoReminderStartMinutesKey)
        UserDefaults.standard.set(clamped.map(\.endMinute), forKey: defaultNoReminderEndMinutesKey)
    }

    static func clampedNoReminderWindows(_ windows: [BlackoutDraft],
                                         startMinute: Int,
                                         endMinute: Int) -> [BlackoutDraft] {
        clampedNoReminderWindows(starts: windows.map(\.startMinute),
                                 ends: windows.map(\.endMinute),
                                 startMinute: startMinute,
                                 endMinute: endMinute)
    }

    private static func clampedNoReminderWindows(starts: [Int],
                                                 ends: [Int],
                                                 startMinute: Int,
                                                 endMinute: Int) -> [BlackoutDraft] {
        guard endMinute - startMinute >= 5 else { return [] }
        return zip(starts, ends).compactMap { pair -> BlackoutDraft? in
            let (start, end) = pair
            let s = max(startMinute, min(start, endMinute - 5))
            let e = min(endMinute, max(end, s + 5))
            guard e > s else { return nil }
            return BlackoutDraft(startMinute: s, endMinute: e)
        }
    }
}

enum ReminderWindow {
    static let latestEndMinute = 23 * 60 + 55
    static let latestStartMinute = latestEndMinute - 1

    static func initial(savedEndMinute: Int,
                        now: Date = .now,
                        calendar: Calendar = .current) -> (startMinute: Int, endMinute: Int) {
        adjusted(startMinute: currentStartMinute(now: now, calendar: calendar),
                 endMinute: savedEndMinute,
                 followsCurrentTime: true,
                 now: now,
                 calendar: calendar)
    }

    static func adjusted(startMinute: Int,
                         endMinute: Int,
                         followsCurrentTime: Bool,
                         now: Date = .now,
                         calendar: Calendar = .current) -> (startMinute: Int, endMinute: Int) {
        let currentStart = currentStartMinute(now: now, calendar: calendar)
        let nextStart = followsCurrentTime ? currentStart : max(startMinute, currentStart)
        let nextEnd = min(latestEndMinute, max(endMinute, nextStart + 1))
        return (nextStart, nextEnd)
    }

    private static func currentStartMinute(now: Date,
                                           calendar: Calendar = .current) -> Int {
        let minuteOfDay = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        return min(latestStartMinute, max(0, minuteOfDay))
    }
}
