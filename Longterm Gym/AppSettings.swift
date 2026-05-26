//
//  AppSettings.swift
//  Longterm Gym
//

import Foundation

enum AppSettings {
    static let defaultStartMinuteKey = "defaultStartMinute"
    static let defaultEndMinuteKey = "defaultEndMinute"
    static let defaultSetModifierKey = "defaultSetModifier"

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
}
