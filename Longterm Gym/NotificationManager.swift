//
//  NotificationManager.swift
//  Longterm Gym
//

import Foundation
import UserNotifications

enum NotificationManager {

    static let blockCategoryId = "BLOCK_CATEGORY"
    static let doneActionId = "DONE_ACTION"
    static let skipActionId = "SKIP_ACTION"

    static func registerCategories() {
        let done = UNNotificationAction(identifier: doneActionId,
                                        title: "Log set",
                                        options: [])
        let skip = UNNotificationAction(identifier: skipActionId,
                                        title: "Skip set",
                                        options: [])
        let category = UNNotificationCategory(identifier: blockCategoryId,
                                              actions: [done, skip],
                                              intentIdentifiers: [],
                                              options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func requestAuthorizationIfNeeded(completion: @escaping (Bool) -> Void = { _ in }) {
        registerCategories()
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                completeAuthorization(true, completion: completion)
            case .notDetermined:
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    completeAuthorization(granted, completion: completion)
                }
            case .denied:
                completeAuthorization(false, completion: completion)
            @unknown default:
                completeAuthorization(false, completion: completion)
            }
        }
    }

    static func getAuthorizationStatus(completion: @escaping (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                completion(settings.authorizationStatus)
            }
        }
    }

    static func scheduleTestReminder(completion: @escaping (Bool) -> Void = { _ in }) {
        requestAuthorizationIfNeeded { authorized in
            guard authorized else {
                completion(false)
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Test reminder"
            content.body = "Reminders are working."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
            let request = UNNotificationRequest(identifier: "test-reminder-\(UUID().uuidString)",
                                                content: content,
                                                trigger: trigger)
            UNUserNotificationCenter.current().add(request) { error in
                DispatchQueue.main.async {
                    completion(error == nil)
                }
            }
        }
    }

    /// Cancel any scheduled notifications for a run, then schedule a reminder near the middle of each pending set.
    static func reschedule(for run: Run, blocks: [TimeBlock]) {
        let center = UNUserNotificationCenter.current()
        let runId = run.id.uuidString
        let movementName = run.movement?.name ?? "your program"
        let unitType = run.movement?.unitType
        let now = Date()
        let entries = blocks
            .filter { $0.state == .active || $0.state == .upcoming }
            .sorted { $0.startTime < $1.startTime }
            .compactMap { block -> (id: String, blockId: String, fireDate: Date, amount: Int)? in
                guard let fireDate = reminderFireDate(for: block, now: now) else { return nil }
                return (
                    id: "run-\(runId)-\(block.id.uuidString)",
                    blockId: block.id.uuidString,
                    fireDate: fireDate,
                    amount: block.requiredAmount
                )
            }
            .prefix(64)

        center.getPendingNotificationRequests { reqs in
            let toCancel = reqs.filter { $0.identifier.hasPrefix("run-\(runId)-") }.map { $0.identifier }
            if !toCancel.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: toCancel)
            }

            for entry in entries {
                let content = UNMutableNotificationContent()
                content.title = "Next set"
                let unit = unitType?.label(for: entry.amount) ?? (entry.amount == 1 ? "rep" : "reps")
                content.body = "\(movementName): \(entry.amount) \(unit)"
                content.sound = .default
                content.categoryIdentifier = Self.blockCategoryId
                content.userInfo = [
                    "blockId": entry.blockId,
                    "runId": runId
                ]

                let interval = entry.fireDate.timeIntervalSinceNow
                if interval < 1 { continue }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                let req = UNNotificationRequest(identifier: entry.id, content: content, trigger: trigger)
                center.add(req) { error in
                    #if DEBUG
                    if let error {
                        print("Failed to schedule notification \(entry.id): \(error.localizedDescription)")
                    }
                    #endif
                }
            }
        }
    }

    static func reminderFireDate(for block: TimeBlock, now: Date = .now) -> Date? {
        guard block.state == .active || block.state == .upcoming else { return nil }
        let duration = block.endTime.timeIntervalSince(block.startTime)
        guard duration > 0 else { return nil }
        let halfway = block.startTime.addingTimeInterval(duration / 2)
        let minimumLead = now.addingTimeInterval(2)
        let fireDate = max(halfway, minimumLead)
        return fireDate < block.endTime ? fireDate : nil
    }

    static func cancel(blockId: UUID, for runId: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["run-\(runId.uuidString)-\(blockId.uuidString)"]
        )
    }

    static func cancelAll(for runId: UUID) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { reqs in
            let ids = reqs.filter { $0.identifier.hasPrefix("run-\(runId.uuidString)-") }.map { $0.identifier }
            if !ids.isEmpty { center.removePendingNotificationRequests(withIdentifiers: ids) }
        }
    }

    private static func completeAuthorization(_ authorized: Bool, completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            completion(authorized)
        }
    }
}
