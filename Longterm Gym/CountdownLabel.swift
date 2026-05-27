//
//  CountdownLabel.swift
//  Longterm Gym
//
//  Lightweight live countdown label used on the Wall card and the
//  RunDetailView "Now" card. Re-renders once a second using TimelineView.
//

import SwiftUI

struct CountdownLabel: View {
    enum Purpose {
        case window
        case nextSet
    }

    let end: Date
    var prefix: String = ""
    var purpose: Purpose = .window
    var openColor: Color? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let text = Text(formatted(at: ctx.date))
            if let color = foregroundColor(at: ctx.date) {
                text.foregroundStyle(color)
            } else {
                text
            }
        }
    }

    private func formatted(at now: Date) -> String {
        let remaining = end.timeIntervalSince(now)
        if remaining <= 0 {
            return "\(prefixed())\(expiredText)"
        }
        let mins = Int(remaining) / 60
        let secs = Int(remaining) % 60
        if mins >= 60 {
            let hours = mins / 60
            let m = mins % 60
            return "\(prefixed())\(hours)h \(m)m \(suffix)"
        }
        if mins >= 1 {
            return "\(prefixed())\(mins) min \(suffix)"
        }
        return "\(prefixed())\(secs)s \(suffix)"
    }

    private func prefixed() -> String {
        prefix.isEmpty ? "" : "\(prefix) · "
    }

    private var suffix: String {
        switch purpose {
        case .window: return "left"
        case .nextSet: return "until next set"
        }
    }

    private var expiredText: String {
        switch purpose {
        case .window: return "window closing"
        case .nextSet: return "starting now"
        }
    }

    private func foregroundColor(at now: Date) -> Color? {
        guard let openColor else { return nil }
        switch purpose {
        case .window:
            return openColor
        case .nextSet:
            return end <= now ? openColor : nil
        }
    }
}
