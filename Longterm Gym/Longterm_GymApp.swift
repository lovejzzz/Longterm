//
//  Longterm_GymApp.swift
//  Longterm Gym
//
//  Created by Tian Xing on 5/24/26.
//

import SwiftUI
import SwiftData
import UserNotifications

@main
struct Longterm_GymApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(
                for: MovementProfile.self,
                Program.self,
                Run.self,
                TimeBlock.self,
                MaxHistory.self
            )
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
        NotificationCenterDelegate.shared.container = container
        UNUserNotificationCenter.current().delegate = NotificationCenterDelegate.shared
        NotificationManager.registerCategories()
        #if DEBUG
        if CommandLine.arguments.contains("--seed-demo") {
            seedDemoRunIfNeeded()
        }
        #endif
    }

    #if DEBUG
    /// One-shot demo seed used only when launched with `--seed-demo`.
    /// Creates a pushups movement + program + active run if none exists,
    /// so UI flows are reachable without typing in the simulator.
    @MainActor
    private func seedDemoRunIfNeeded() {
        let ctx = ModelContext(container)
        if let count = try? ctx.fetchCount(FetchDescriptor<Run>()), count > 0 { return }
	        let mov = MovementProfile(name: "pushups", unitType: .reps, currentMax: 30)
	        ctx.insert(mov)
	        RunActions.recordMaxHistory(for: mov, maxValue: 30, source: .manualEntry, in: ctx)
        let now = Date()
        let cal = Calendar.current
        let endMinute = 23 * 60
        let startMinute = min(22 * 60, cal.component(.hour, from: now) * 60
                              + cal.component(.minute, from: now) + 5)
        let runEnd = cal.date(bySettingHour: 23, minute: 0, second: 0, of: now) ?? now
	        let prog = Program(name: "pushups", type: .foundation, movement: mov,
	                           durationWeeks: 1, startingMax: 30, modifier: 0.4,
	                           defaultRunGoal: 60, defaultPeriodDays: 1,
	                           plannedEndDate: runEnd)
        ctx.insert(prog)
	        let run = Run(movement: mov, program: prog,
	                      goal: 60, modifier: 0.4, workingAmount: Scheduling.workingAmount(max: 30, modifier: 0.4),
                      periodDays: 1,
                      activeStartMinute: startMinute,
                      activeEndMinute: endMinute,
                      startedAt: now, endsAt: runEnd)
        ctx.insert(run)
        Scheduling.generatePaper(for: run, in: ctx)
        try? ctx.save()
    }
    #endif

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(PaperTheme.ink)
        }
        .modelContainer(container)
    }
}
