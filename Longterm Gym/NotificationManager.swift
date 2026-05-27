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
    private static let reminderSoundFilenames = [
        "notificationSound.wav",
        "notificationSound2.wav",
        "notificationSound3.wav"
    ]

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

    static func rescheduleIfAuthorized(for run: Run,
                                       blocks: [TimeBlock],
                                       soundSlot: Int? = nil,
                                       completion: @escaping (Bool) -> Void = { _ in }) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                reschedule(for: run, blocks: blocks, soundSlot: soundSlot)
                completeAuthorization(true, completion: completion)
            default:
                completeAuthorization(false, completion: completion)
            }
        }
    }

    static func scheduleTestReminder(completion: @escaping (Bool) -> Void = { _ in }) {
        requestAuthorizationIfNeeded { authorized in
            guard authorized else {
                completion(false)
                return
            }
            let request = testReminderRequest()
            UNUserNotificationCenter.current().add(request) { error in
                DispatchQueue.main.async {
                    completion(error == nil)
                }
            }
        }
    }

    static func testReminderRequest() -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Test reminder"
        content.body = "Reminders are working."
        content.sound = reminderSound()
        return UNNotificationRequest(identifier: "test-reminder-\(UUID().uuidString)",
                                     content: content,
                                     trigger: nil)
    }

    /// Cancel any scheduled notifications for a run, then schedule a reminder when each pending set opens.
    static func reschedule(for run: Run, blocks: [TimeBlock], soundSlot: Int? = nil) {
        let center = UNUserNotificationCenter.current()
        let runId = run.id.uuidString
        let movementName = run.movement?.name ?? "your exercise"
        let unitType = run.movement?.unitType
        let now = Date()
        let resolvedSoundSlot = soundSlot ?? stableSoundSlot(for: run)
        let entries = blocks
            .filter { $0.state == .upcoming }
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
                content.title = "Set is open"
                let unit = unitType?.label(for: entry.amount) ?? (entry.amount == 1 ? "rep" : "reps")
                content.body = "\(movementName): \(entry.amount) \(unit)"
                content.sound = reminderSound(forSoundSlot: resolvedSoundSlot)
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
        guard block.state == .upcoming else { return nil }
        let duration = block.endTime.timeIntervalSince(block.startTime)
        guard duration > 0 else { return nil }
        let minimumLead = now.addingTimeInterval(2)
        let fireDate = max(block.startTime, minimumLead)
        return fireDate < block.endTime ? fireDate : nil
    }

    static func soundSlot(for run: Run, among activeRuns: [Run]) -> Int {
        var seenRunIds = Set<UUID>()
        let orderedRuns = activeRuns
            .filter { $0.state == .active && seenRunIds.insert($0.id).inserted }
            .sorted { lhs, rhs in
                if lhs.startedAt == rhs.startedAt {
                    return lhs.id.uuidString < rhs.id.uuidString
                }
                return lhs.startedAt < rhs.startedAt
            }
        return orderedRuns.firstIndex { $0.id == run.id } ?? stableSoundSlot(for: run)
    }

    static func reminderSoundFilename(forSoundSlot soundSlot: Int) -> String {
        reminderSoundFilenames[normalizedSoundSlot(soundSlot)]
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

    private static func reminderSound(forSoundSlot soundSlot: Int = 0) -> UNNotificationSound {
        UNNotificationSound(named: UNNotificationSoundName(reminderSoundFilename(forSoundSlot: soundSlot)))
    }

    private static func normalizedSoundSlot(_ soundSlot: Int) -> Int {
        let count = reminderSoundFilenames.count
        return ((soundSlot % count) + count) % count
    }

    private static func stableSoundSlot(for run: Run) -> Int {
        let rawSlot = run.id.uuidString.unicodeScalars.reduce(0) { partial, scalar in
            (partial &* 31) &+ Int(scalar.value)
        }
        return normalizedSoundSlot(rawSlot)
    }
}
