//
//  AppTiming.swift
//  Longterm Gym
//

import Foundation

enum AppTiming {
    /// Active set boundaries should feel instant because countdown labels update
    /// every second and the log control depends on the same state transition.
    static let activeRunRefreshInterval: TimeInterval = 1
}
