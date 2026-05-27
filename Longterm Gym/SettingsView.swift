//
//  SettingsView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData
import UserNotifications
import UIKit

struct SettingsView: View {
    @AppStorage(AppSettings.defaultStartMinuteKey) private var defaultStartMinute = AppSettings.defaultStartMinute
    @AppStorage(AppSettings.defaultEndMinuteKey) private var defaultEndMinute = AppSettings.defaultEndMinute
    @AppStorage(AppSettings.defaultSetModifierKey) private var defaultSetModifier = AppSettings.defaultSetModifier

    @Query(filter: #Predicate<TimeBlock> { $0.run?.stateRaw == "active" })
    private var activeBlocks: [TimeBlock]
    @Query private var allBlocks: [TimeBlock]
    @Query private var allRuns: [Run]

    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var testStatusText: String?
    @State private var defaultNoReminderWindows = AppSettings.defaultNoReminderWindows

    private let modifierChoices: [Double] = [0.2, 0.3, 0.4, 0.5]

    var body: some View {
        NavigationStack {
            ZStack {
                PaperTheme.wallBg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        remindersCard
                        defaultsCard
                        dataCard
                    }
                    .padding(16)
                    .padding(.bottom, 72)
                }
            }
            .navigationTitle("Settings")
            .toolbarBackground(PaperTheme.wallBg, for: .navigationBar)
            .onAppear {
                defaultNoReminderWindows = AppSettings.defaultNoReminderWindows
                refreshNotificationStatus()
            }
        }
    }

    private var remindersCard: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("REMINDERS")
                    .font(.system(.caption, design: .serif))
                    .tracking(2)
                    .foregroundStyle(PaperTheme.muted)
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(statusText)
                            .font(.system(.body, design: .serif))
                            .foregroundStyle(PaperTheme.ink)
                        Text(nextReminderText)
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(PaperTheme.muted)
                        if let testStatusText {
                            Text(testStatusText)
                                .font(.system(.caption, design: .serif))
                                .foregroundStyle(PaperTheme.accent)
                        }
                    }
                    Spacer(minLength: 8)
                    Button {
                        sendTestReminder()
                    } label: {
                        Label("Test", systemImage: "bell.badge")
                    }
                    .buttonStyle(InkButtonStyle(filled: true))
                }
                if notificationStatus == .denied {
                    Button("Open iOS Settings", action: openSystemSettings)
                        .buttonStyle(InkButtonStyle(filled: false))
                }
            }
        }
    }

    private var defaultsCard: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("NEW PROGRAM DEFAULTS")
                    .font(.system(.caption, design: .serif))
                    .tracking(2)
                    .foregroundStyle(PaperTheme.muted)

                VStack(alignment: .leading, spacing: 6) {
                    Text("REMIND ME BETWEEN")
                        .font(.system(.caption2, design: .serif))
                        .tracking(1.5)
                        .foregroundStyle(PaperTheme.muted)
                    HStack(spacing: 18) {
                        DatePicker("",
                                   selection: minuteBinding(
                                    get: { defaultStartMinute },
                                    set: { newValue in
                                        defaultStartMinute = min(newValue, 23 * 60 + 50)
                                        if defaultEndMinute <= defaultStartMinute {
                                            defaultEndMinute = min(23 * 60 + 55, defaultStartMinute + 60)
                                        }
                                        clampDefaultNoReminderWindows()
                                    }),
                                   displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        Text("→").foregroundStyle(PaperTheme.muted)
                        DatePicker("",
                                   selection: minuteBinding(
                                    get: { defaultEndMinute },
                                    set: { newValue in
                                        defaultEndMinute = max(defaultStartMinute + 5, min(newValue, 23 * 60 + 55))
                                        clampDefaultNoReminderWindows()
                                    }),
                                   displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        Spacer()
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("NO REMINDER WINDOWS")
                            .font(.system(.caption2, design: .serif))
                            .tracking(1.5)
                            .foregroundStyle(PaperTheme.muted)
                        Spacer()
                        Button {
                            addDefaultNoReminderWindow()
                        } label: {
                            Label("Add window", systemImage: "plus")
                        }
                        .font(.system(.caption, design: .serif))
                        .buttonStyle(.plain)
                        .foregroundStyle(PaperTheme.ink)
                    }

                    if defaultNoReminderWindows.isEmpty {
                        Text("No windows added.")
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(PaperTheme.muted)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(defaultNoReminderWindows.indices, id: \.self) { index in
                                defaultNoReminderWindowRow(index: index)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("SET SIZE")
                        .font(.system(.caption2, design: .serif))
                        .tracking(1.5)
                        .foregroundStyle(PaperTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(modifierChoices, id: \.self) { value in
                            Button {
                                defaultSetModifier = value
                            } label: {
                                Text("\(Int((value * 100).rounded()))%")
                                    .font(.system(.subheadline, design: .serif))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(defaultSetModifier == value ? PaperTheme.ink : Color.clear)
                                    )
                                    .foregroundStyle(defaultSetModifier == value ? PaperTheme.paper : PaperTheme.ink)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 4)
                                            .stroke(PaperTheme.inkSoft.opacity(0.5), lineWidth: 0.7)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var dataCard: some View {
        PaperCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("DATA")
                    .font(.system(.caption, design: .serif))
                    .tracking(2)
                    .foregroundStyle(PaperTheme.muted)
                HStack {
                    stat("Work", "\(allRuns.count)")
                    stat("Logged", "\(loggedAmount.formatted())")
                    stat("Complete", "\(completedRuns)")
                }
                Text("Data stays on this device.")
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(.caption2, design: .serif))
                .tracking(1.5)
                .foregroundStyle(PaperTheme.muted)
            Text(value)
                .font(.system(.callout, design: .serif))
                .foregroundStyle(PaperTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral:
            return "Reminders are on."
        case .denied:
            return "Reminders are off in iOS Settings."
        case .notDetermined:
            return "Reminder permission has not been requested yet."
        @unknown default:
            return "Reminder status could not be checked."
        }
    }

    private var nextReminderText: String {
        if let nextReminder {
            let fireDate = NotificationManager.reminderFireDate(for: nextReminder) ?? nextReminder.startTime
            return "Next scheduled set: \(short(fireDate))"
        }
        return "No upcoming sets are waiting."
    }

    private var nextReminder: TimeBlock? {
        activeBlocks
            .filter { $0.state == .upcoming }
            .sorted { $0.startTime < $1.startTime }
            .first
    }

    private var loggedAmount: Int {
        allBlocks
            .filter { $0.state == .completed }
            .reduce(0) { $0 + ($1.loggedAmount ?? $1.requiredAmount) }
    }

    private var completedRuns: Int {
        allRuns.filter { $0.state == .completed }.count
    }

    private func refreshNotificationStatus() {
        NotificationManager.getAuthorizationStatus { status in
            notificationStatus = status
        }
    }

    private func sendTestReminder() {
        testStatusText = "Sending now..."
        NotificationManager.scheduleTestReminder { sent in
            testStatusText = sent ? "Test reminder sent." : "Reminders are not available."
            if sent {
                rescheduleActiveReminders()
            }
            refreshNotificationStatus()
        }
    }

    private func rescheduleActiveReminders() {
        for run in allRuns where run.state == .active {
            NotificationManager.reschedule(
                for: run,
                blocks: blocks(for: run),
                soundSlot: NotificationManager.soundSlot(for: run, among: allRuns)
            )
        }
    }

    private func blocks(for run: Run) -> [TimeBlock] {
        activeBlocks.filter { $0.run?.id == run.id }
    }

    @ViewBuilder
    private func defaultNoReminderWindowRow(index: Int) -> some View {
        if defaultNoReminderWindows.indices.contains(index) {
            HStack(spacing: 8) {
                DatePicker("",
                           selection: minuteBinding(
                            get: { defaultNoReminderWindows[index].startMinute },
                            set: { newValue in
                                let end = defaultNoReminderWindows[index].endMinute
                                defaultNoReminderWindows[index].startMinute = max(
                                    defaultStartMinute,
                                    min(newValue, min(end - 5, defaultEndMinute - 5))
                                )
                                saveDefaultNoReminderWindows()
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Text("→")
                    .font(.system(.caption, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
                DatePicker("",
                           selection: minuteBinding(
                            get: { defaultNoReminderWindows[index].endMinute },
                            set: { newValue in
                                defaultNoReminderWindows[index].endMinute = min(
                                    defaultEndMinute,
                                    max(newValue, defaultNoReminderWindows[index].startMinute + 5)
                                )
                                saveDefaultNoReminderWindows()
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Spacer()
                Button {
                    defaultNoReminderWindows.remove(at: index)
                    saveDefaultNoReminderWindows()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .foregroundStyle(PaperTheme.ink)
                .accessibilityLabel("Delete no reminder window")
            }
        }
    }

    private func addDefaultNoReminderWindow() {
        let midpoint = (defaultStartMinute + defaultEndMinute) / 2
        let snappedStart = (midpoint / 5) * 5
        let start = max(defaultStartMinute, min(snappedStart, defaultEndMinute - 5))
        let end = min(defaultEndMinute, start + 30)
        defaultNoReminderWindows.append(BlackoutDraft(startMinute: start, endMinute: end))
        saveDefaultNoReminderWindows()
    }

    private func clampDefaultNoReminderWindows() {
        defaultNoReminderWindows = AppSettings.clampedNoReminderWindows(
            defaultNoReminderWindows,
            startMinute: defaultStartMinute,
            endMinute: defaultEndMinute
        )
        saveDefaultNoReminderWindows()
    }

    private func saveDefaultNoReminderWindows() {
        AppSettings.saveNoReminderWindows(defaultNoReminderWindows,
                                          startMinute: defaultStartMinute,
                                          endMinute: defaultEndMinute)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func minuteBinding(get: @escaping () -> Int,
                               set: @escaping (Int) -> Void) -> Binding<Date> {
        Binding<Date>(
            get: { Calendar.current.startOfDay(for: .now).addingMinuteOfDay(get()) },
            set: { newDate in
                let cal = Calendar.current
                set(cal.component(.hour, from: newDate) * 60 + cal.component(.minute, from: newDate))
            }
        )
    }

    private func short(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}
