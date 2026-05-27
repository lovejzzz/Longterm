//
//  EditActiveProgramView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData
import Combine

struct EditActiveProgramView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var run: Run
    @Query private var allBlocks: [TimeBlock]
    @Query(filter: #Predicate<Run> { $0.stateRaw == "active" })
    private var activeRuns: [Run]

    @State private var goalText: String
    @State private var maxText: String
    @State private var modifier: Double
    @State private var startMinute: Int
    @State private var endMinute: Int
    @State private var blackouts: [BlackoutDraft]
    @State private var startTimeWasEdited = false

    private let modifierChoices: [Double] = [0.2, 0.3, 0.4, 0.5]
    private let reminderWindowTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    init(run: Run) {
        self._run = Bindable(wrappedValue: run)
        let runId = run.id
        self._allBlocks = Query(filter: #Predicate<TimeBlock> { $0.run?.id == runId },
                                sort: [SortDescriptor(\.index, order: .forward)])
        _goalText = State(initialValue: "\(run.goal)")
        _maxText = State(initialValue: "\(run.movement?.currentMax ?? max(1, run.workingAmount))")
        _modifier = State(initialValue: run.modifier)
        let window = ReminderWindow.initial(savedEndMinute: run.activeEndMinute)
        _startMinute = State(initialValue: window.startMinute)
        _endMinute = State(initialValue: window.endMinute)
        _blackouts = State(initialValue: zip(run.blackoutStartMinutes, run.blackoutEndMinutes).map {
            BlackoutDraft(startMinute: $0.0, endMinute: $0.1)
        })
    }

    private var goal: Int { Int(goalText) ?? 0 }
    private var maxValue: Int { Int(maxText) ?? 0 }
    private var perSet: Int {
        return Scheduling.workingAmount(max: maxValue, modifier: modifier)
    }
    private var isValid: Bool { goal > 0 && maxValue > 0 && endMinute > startMinute }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground().ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        targetSection
                        maxSection
                        setSizeSection
                        reminderSection
                        pauseSection
                        Text("Saved changes rebuild only the remaining sets. Logged history stays intact.")
                            .font(.system(.caption, design: .serif))
                            .foregroundStyle(PaperTheme.muted)
                            .padding(.top, 4)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Edit Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                syncReminderStart(now: .now)
            }
            .onReceive(reminderWindowTimer) { now in
                syncReminderStart(now: now)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .disabled(!isValid)
                }
            }
        }
    }

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Total target")
            HStack {
                TextField("100", text: $goalText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(run.movement?.unitType.short ?? "reps")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var maxSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Current max")
            HStack {
                TextField("20", text: $maxText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .serif))
                    .foregroundStyle(PaperTheme.ink)
                Text(run.movement?.unitType.short ?? "reps")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.inkSoft)
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var setSizeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionLabel("Set size")
                Spacer()
                Text("Each set: \(run.movement?.unitType.formatted(perSet) ?? "\(perSet) reps")")
                    .font(.system(.caption2, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            }
            HStack(spacing: 8) {
                ForEach(modifierChoices, id: \.self) { value in
                    Button {
                        modifier = value
                    } label: {
                        Text("\(Int((value * 100).rounded()))%")
                            .font(.system(.subheadline, design: .serif))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(modifier == value ? PaperTheme.ink : Color.clear)
                            )
                            .foregroundStyle(modifier == value ? PaperTheme.paper : PaperTheme.ink)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(PaperTheme.inkSoft.opacity(0.5), lineWidth: 0.7)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel("Remind me between")
            HStack(spacing: 18) {
                DatePicker("",
                           selection: minuteBinding(
                            get: { startMinute },
                            set: { newValue in
                                startTimeWasEdited = true
                                startMinute = ReminderWindow.adjusted(startMinute: newValue,
                                                                      endMinute: endMinute,
                                                                      followsCurrentTime: false).startMinute
                                if endMinute <= startMinute {
                                    endMinute = min(ReminderWindow.latestEndMinute, startMinute + 1)
                                }
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Text("→").foregroundStyle(PaperTheme.muted)
                DatePicker("",
                           selection: minuteBinding(
                            get: { endMinute },
                            set: { newValue in
                                endMinute = ReminderWindow.adjusted(startMinute: startMinute,
                                                                    endMinute: newValue,
                                                                    followsCurrentTime: false).endMinute
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Spacer()
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private var pauseSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionLabel("No reminder windows")
                Spacer()
                Button {
                    addBlackout()
                } label: {
                    Label("Add window", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.ink)
                }
            }
            if blackouts.isEmpty {
                Text("No windows added.")
                    .font(.system(.footnote, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
            } else {
                ForEach(blackouts.indices, id: \.self) { index in
                    blackoutRow(index: index)
                }
            }
            Divider().background(PaperTheme.inkSoft.opacity(0.4))
        }
    }

    private func blackoutRow(index: Int) -> some View {
        HStack(spacing: 10) {
            DatePicker("",
                       selection: minuteBinding(
                        get: { blackouts[index].startMinute },
                        set: { newValue in
                            let value = max(startMinute, min(newValue, endMinute - 5))
                            blackouts[index].startMinute = value
                            if blackouts[index].endMinute <= value {
                                blackouts[index].endMinute = min(endMinute, value + 5)
                            }
                        }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
            Text("–").foregroundStyle(PaperTheme.muted)
            DatePicker("",
                       selection: minuteBinding(
                        get: { blackouts[index].endMinute },
                        set: { newValue in
                            blackouts[index].endMinute = max(blackouts[index].startMinute + 5,
                                                              min(newValue, endMinute))
                        }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden()
            Button {
                blackouts.remove(at: index)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(PaperTheme.inkSoft)
            }
        }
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

    private func addBlackout() {
        let mid = (startMinute + endMinute) / 2
        let snapped = (mid / 5) * 5
        let start = max(startMinute, min(endMinute - 5, snapped))
        blackouts.append(BlackoutDraft(startMinute: start, endMinute: min(endMinute, start + 30)))
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .serif))
            .tracking(1.5)
            .foregroundStyle(PaperTheme.muted)
    }

    private func syncReminderStart(now: Date) {
        let adjusted = ReminderWindow.adjusted(startMinute: startMinute,
                                               endMinute: endMinute,
                                               followsCurrentTime: !startTimeWasEdited,
                                               now: now)
        if adjusted.startMinute != startMinute {
            startMinute = adjusted.startMinute
        }
        if adjusted.endMinute != endMinute {
            endMinute = adjusted.endMinute
        }
    }

    private func save() {
        let reminderWindow = ReminderWindow.adjusted(startMinute: startMinute,
                                                     endMinute: endMinute,
                                                     followsCurrentTime: !startTimeWasEdited)
        startMinute = reminderWindow.startMinute
        endMinute = reminderWindow.endMinute
        guard isValid else { return }
        let configuration = ActiveRunEditConfig(goal: goal,
                                                maxValue: maxValue,
                                                modifier: modifier,
                                                activeStartMinute: reminderWindow.startMinute,
                                                activeEndMinute: reminderWindow.endMinute,
                                                blackoutStartMinutes: blackouts.map(\.startMinute),
                                                blackoutEndMinutes: blackouts.map(\.endMinute))
        guard let editedBlocks = RunActions.editActiveRun(run,
                                                          blocks: allBlocks,
                                                          configuration: configuration,
                                                          in: context) else { return }
        if run.state == .active {
            NotificationManager.requestAuthorizationIfNeeded { authorized in
                guard authorized else { return }
                NotificationManager.reschedule(
                    for: run,
                    blocks: editedBlocks,
                    soundSlot: NotificationManager.soundSlot(for: run, among: activeRuns + [run])
                )
            }
        }
        dismiss()
    }
}
