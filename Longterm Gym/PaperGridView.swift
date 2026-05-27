//
//  PaperGridView.swift
//  Longterm Gym
//

import SwiftUI

struct PaperGridView: View {
    let blocks: [TimeBlock]
    let glyphTier: GlyphTier
    var columnCount: Int? = nil
    var recentlyCompletedBlockId: UUID? = nil
    var onLongPress: (TimeBlock) -> Void = { _ in }
    let onTap: (TimeBlock) -> Void

    private var columns: Int {
        if let columnCount {
            return max(1, columnCount)
        }
        return Self.defaultColumnCount(for: blocks.count)
    }

    static func defaultColumnCount(for blockCount: Int) -> Int {
        let n = blockCount
        if n <= 9 { return 3 }
        if n <= 25 { return 5 }
        if n <= 49 { return 7 }
        if n <= 81 { return 9 }
        return 10
    }

    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: columns)
        LazyVGrid(columns: cols, spacing: 6) {
            ForEach(blocks.sorted(by: { $0.index < $1.index }), id: \.id) { b in
                PaperSquare(block: b,
                            glyphTier: glyphTier,
                            isRecentlyCompleted: recentlyCompletedBlockId == b.id)
                    .aspectRatio(1, contentMode: .fit)
                    .onTapGesture { onTap(b) }
                    .onLongPressGesture(minimumDuration: 0.45) {
                        onLongPress(b)
                    }
                    .zIndex(recentlyCompletedBlockId == b.id ? 1 : 0)
            }
        }
        .animation(PaperMotion.setComplete, value: gridStateSignature)
    }

    private var gridStateSignature: String {
        blocks
            .sorted { $0.index < $1.index }
            .map { "\($0.id.uuidString):\($0.stateRaw)" }
            .joined(separator: "|")
    }
}

struct PaperSquare: View {
    let block: TimeBlock
    let glyphTier: GlyphTier
    var isRecentlyCompleted: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(borderColor, lineWidth: borderWidth)
                )

            content.padding(4)
            if block.state == .completed, isRecentlyCompleted {
                CompletionStamp()
                    .padding(3)
            }
        }
        .scaleEffect(isRecentlyCompleted ? 1.06 : 1)
        .shadow(color: PaperTheme.window.opacity(isRecentlyCompleted ? 0.22 : 0),
                radius: isRecentlyCompleted ? 8 : 0,
                x: 0,
                y: 2)
        .animation(PaperMotion.setComplete, value: isRecentlyCompleted)
    }

    @ViewBuilder
    private var content: some View {
        switch block.state {
        case .upcoming:
            setLabel
        case .active:
            ZStack {
                ActiveSetClockFill(start: block.startTime, end: block.endTime)
                    .padding(2)
                Circle()
                    .stroke(PaperTheme.accent.opacity(0.45), lineWidth: 1)
                    .padding(2)
                setLabel
            }
        case .completed:
            statusLabel(systemName: "checkmark")
        case .missed:
            timeLabel
        case .skipped:
            VStack(spacing: 1) {
                Text("-")
                    .font(.system(.callout, design: .serif))
                    .foregroundStyle(PaperTheme.muted)
                timeLabel
            }
        }
    }

    private var setLabel: some View {
        VStack(spacing: 1) {
            Text("\(block.requiredAmount)")
                .font(.system(.callout, design: .serif).weight(block.state == .active ? .semibold : .regular))
                .foregroundStyle(numberColor)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
            timeLabel
        }
    }

    private func statusLabel(systemName: String) -> some View {
        VStack(spacing: 1) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isRecentlyCompleted ? PaperTheme.window : PaperTheme.inkSoft.opacity(0.72))
                .minimumScaleFactor(0.5)
            timeLabel
        }
    }

    private var timeLabel: some View {
        Text(compactTime(block.startTime))
            .font(.system(size: 9, weight: .medium, design: .serif))
            .foregroundStyle(timeColor)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
    }

    private var numberColor: Color {
        switch block.state {
        case .upcoming, .active: return PaperTheme.ink
        default: return PaperTheme.inkSoft
        }
    }

    private var timeColor: Color {
        switch block.state {
        case .missed: return PaperTheme.inkSoft.opacity(0.9)
        case .completed, .skipped: return PaperTheme.inkSoft.opacity(0.78)
        case .upcoming: return PaperTheme.inkSoft.opacity(0.9)
        case .active: return PaperTheme.accent.opacity(0.95)
        }
    }

    private func compactTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mma"
        return formatter.string(from: date)
            .lowercased()
            .replacingOccurrences(of: "am", with: "a")
            .replacingOccurrences(of: "pm", with: "p")
    }

    private var fillColor: Color {
        switch block.state {
        case .missed:    return PaperTheme.muted.opacity(0.45)   // solid grey
        case .completed: return PaperTheme.muted.opacity(0.18)   // greyed out
        case .skipped:   return PaperTheme.paperEdge.opacity(0.35)
        case .active:    return PaperTheme.paper
        case .upcoming:  return PaperTheme.paper
        }
    }

    private var borderColor: Color {
        switch block.state {
        case .active:    return PaperTheme.accent
        case .completed: return PaperTheme.inkSoft.opacity(0.18)
        case .missed:    return Color.clear
        case .skipped:   return PaperTheme.muted.opacity(0.35)
        case .upcoming:  return PaperTheme.inkSoft.opacity(0.55)
        }
    }

    private var borderWidth: CGFloat {
        block.state == .active ? 1.4 : 0.7
    }
}

private struct ActiveSetClockFill: View {
    let start: Date
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let progress = progress(at: timeline.date)
            ZStack {
                Circle()
                    .fill(PaperTheme.window.opacity(0.06))
                ClockWedge(progress: progress)
                    .fill(PaperTheme.window.opacity(0.26))
            }
            .clipShape(Circle())
            .animation(.linear(duration: 1), value: progress)
        }
    }

    private func progress(at date: Date) -> Double {
        let duration = end.timeIntervalSince(start)
        guard duration > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(start) / duration))
    }
}

private struct ClockWedge: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let clamped = min(1, max(0, progress))
        guard clamped > 0 else { return path }
        if clamped >= 0.999 {
            path.addEllipse(in: rect)
            return path
        }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        path.move(to: center)
        path.addArc(center: center,
                    radius: radius,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + clamped * 360),
                    clockwise: false)
        path.closeSubpath()
        return path
    }
}

private struct CompletionStamp: View {
    @State private var scale: CGFloat = 1.75
    @State private var opacity: Double = 0
    @State private var rotation: Double = -12
    @State private var ringScale: CGFloat = 0.55
    @State private var ringOpacity: Double = 0.48
    @State private var checkScale: CGFloat = 0.25

    var body: some View {
        ZStack {
            Circle()
                .stroke(PaperTheme.window.opacity(ringOpacity), lineWidth: 1.2)
                .scaleEffect(ringScale)
            Circle()
                .fill(PaperTheme.paper.opacity(0.92))
            Circle()
                .stroke(PaperTheme.window, lineWidth: 1.4)
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PaperTheme.window)
                .scaleEffect(checkScale)
        }
        .scaleEffect(scale)
        .opacity(opacity)
        .rotationEffect(.degrees(rotation))
        .onAppear {
            withAnimation(PaperMotion.setComplete) {
                scale = 1
                opacity = 1
                rotation = 0
                checkScale = 1
            }
            withAnimation(.easeOut(duration: 0.42).delay(0.08)) {
                ringScale = 1.7
                ringOpacity = 0
            }
        }
    }
}
