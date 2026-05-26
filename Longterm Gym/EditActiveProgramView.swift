//
//  EditActiveProgramView.swift
//  Longterm Gym
//

import SwiftUI
import SwiftData

struct EditActiveProgramView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var run: Run
    @Query private var allBlocks: [TimeBlock]

    @State private var goalText: String
    @State private var modifier: Double
    @State private var startMinute: Int
    @State private var endMinute: Int
    @State private var blackouts: [BlackoutDraft]

    private let modifierChoices: [Double] = [0.2, 0.3, 0.4, 0.5]

    init(run: Run) {
        self._run = Bindable(wrappedValue: run)
        let runId = run.id
        self._allBlocks = Query(filter: #Predicate<TimeBlock> { $0.run?.id == runId },
                                sort: [SortDescriptor(\.index, order: .forward)])
        _goalText = State(initialValue: "\(run.goal)")
        _modifier = State(initialValue: run.modifier)
        _startMinute = State(initialValue: run.activeStartMinute)
        _endMinute = State(initialValue: run.activeEndMinute)
        _blackouts = State(initialValue: zip(run.blackoutStartMinutes, run.blackoutEndMinutes).map {
            BlackoutDraft(startMinute: $0.0, endMinute: $0.1)
        })
    }

    private var goal: Int { Int(goalText) ?? 0 }
    private var perSet: Int {
        guard let maxValue = run.movement?.currentMax else { return max(1, run.workingAmount) }
        return Scheduling.workingAmount(max: maxValue, modifier: modifier)
    }
    private var isValid: Bool { goal > 0 && endMinute > startMinute }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground().ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        targetSection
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
            .navigationTitle("Edit Program")
            .navigationBarTitleDisplayMode(.inline)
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
                                startMinute = min(newValue, 23 * 60 + 50)
                                if endMinute <= startMinute {
                                    endMinute = min(23 * 60 + 55, startMinute + 5)
                                }
                            }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Text("→").foregroundStyle(PaperTheme.muted)
                DatePicker("",
                           selection: minuteBinding(
                            get: { endMinute },
                            set: { newValue in
                                endMinute = max(startMinute + 5, min(newValue, 23 * 60 + 55))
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
                sectionLabel("Pause reminders")
                Spacer()
                Button {
                    addBlackout()
                } label: {
                    Label("Add pause", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                        .font(.system(.footnote, design: .serif))
                        .foregroundStyle(PaperTheme.ink)
                }
            }
            if blackouts.isEmpty {
                Text("No pause windows.")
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

    private func save() {
        guard isValid else { return }
        let sorted = allBlocks.sorted { $0.index < $1.index }
        let handledStates: Set<BlockState> = [.completed, .missed, .skipped]
        let handled = sorted.filter { handledStates.contains($0.state) }
        let pending = sorted.filter { !handledStates.contains($0.state) }
        let completedAmount = handled
            .filter { $0.state == .completed }
            .reduce(0) { $0 + ($1.loggedAmount ?? $1.requiredAmount) }
        let remainingGoal = max(0, goal - completedAmount)

        for (index, block) in handled.sorted(by: { $0.startTime < $1.startTime }).enumerated() {
            block.index = index
        }
        for block in pending {
            context.delete(block)
        }

        let blackoutStarts = blackouts.map(\.startMinute)
        let blackoutEnds = blackouts.map(\.endMinute)
        run.goal = goal
        run.modifier = modifier
        run.workingAmount = perSet
        run.activeStartMinute = startMinute
        run.activeEndMinute = endMinute
        run.blackoutStartMinutes = blackoutStarts
        run.blackoutEndMinutes = blackoutEnds
        run.program?.modifier = modifier
        run.program?.defaultRunGoal = goal
        run.program?.defaultBlackoutStartMinutes = blackoutStarts
        run.program?.defaultBlackoutEndMinutes = blackoutEnds

        if remainingGoal == 0 {
            RunActions.complete(run: run, in: context)
            dismiss()
            return
        }

        run.state = .active
        run.endedAt = nil
        let newBlocks = rebuildRemainingBlocks(remainingGoal: remainingGoal, startIndex: handled.count)
        try? context.save()
        NotificationManager.requestAuthorizationIfNeeded { authorized in
            guard authorized else { return }
            NotificationManager.reschedule(for: run, blocks: handled + newBlocks)
        }
        dismiss()
    }

    private func rebuildRemainingBlocks(remainingGoal: Int, startIndex: Int) -> [TimeBlock] {
        let count = Scheduling.totalBlocks(goal: remainingGoal, workingAmount: perSet)
        let windows = Scheduling.generateBlockWindows(startedAt: .now,
                                                       periodDays: daysRemaining(),
                                                       activeStartMinute: startMinute,
                                                       activeEndMinute: endMinute,
                                                       blackoutStartMinutes: blackouts.map(\.startMinute),
                                                       blackoutEndMinutes: blackouts.map(\.endMinute),
                                                       totalBlocks: count)
        let scheduled = perSet * max(0, windows.count - 1)
        let lastAmount = max(1, remainingGoal - scheduled)
        var created: [TimeBlock] = []
        for (offset, window) in windows.enumerated() {
            let amount = offset == windows.count - 1 ? lastAmount : perSet
            let block = TimeBlock(run: run,
                                  index: startIndex + offset,
                                  startTime: window.start,
                                  endTime: window.end,
                                  requiredAmount: amount)
            context.insert(block)
            created.append(block)
        }
        if let last = windows.last {
            run.endsAt = last.end
        }
        return created
    }

    private func daysRemaining() -> Int {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let end = cal.startOfDay(for: run.endsAt)
        return max(1, (cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1)
    }
}
