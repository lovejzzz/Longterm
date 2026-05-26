//
//  StartFlowView.swift
//  Longterm Gym
//
//  Note: The previous multi-step "Start a Run" / "Start a Program" UI was
//  replaced by `BeginProgramView`. This file only retains the small draft
//  struct used by the begin form for in-memory blackout editing.
//

import Foundation

struct BlackoutDraft: Identifiable, Equatable {
    let id = UUID()
    /// Minutes from midnight (0..1440).
    var startMinute: Int
    /// Minutes from midnight (0..1440).
    var endMinute: Int
}
