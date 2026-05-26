//
//  NotificationDelegate.swift
//  Longterm Gym
//
//  Handles inline "Done" / "Skip" actions on block notifications so the
//  user can log without opening the app.
//

import Foundation
import UserNotifications
import SwiftData

@MainActor
final class NotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationCenterDelegate()
    var container: ModelContainer?

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let actionId = response.actionIdentifier
        let blockIdString = info["blockId"] as? String
        Task { @MainActor in
            self.handle(actionId: actionId, blockIdString: blockIdString)
            completionHandler()
        }
    }

    @MainActor
    private func handle(actionId: String, blockIdString: String?) {
        guard let container,
              let blockIdString,
              let blockId = UUID(uuidString: blockIdString) else { return }
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<TimeBlock>(predicate: #Predicate { $0.id == blockId })
        descriptor.fetchLimit = 1
        guard let block = try? context.fetch(descriptor).first else { return }

        switch actionId {
        case NotificationManager.doneActionId:
            RunActions.log(block: block, in: context)
        case NotificationManager.skipActionId:
            RunActions.skip(block: block, in: context)
        default:
            return
        }
    }
}
