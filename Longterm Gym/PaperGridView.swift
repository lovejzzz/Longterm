//
//  PaperGridView.swift
//  Longterm Gym
//

import SwiftUI

struct PaperGridView: View {
    let blocks: [TimeBlock]
    let glyphTier: GlyphTier
    var recentlyCompletedBlockId: UUID? = nil
    let onTap: (TimeBlock) -> Void

    private var columns: Int {
        let n = blocks.count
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
            }
        }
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
    }

    @ViewBuilder
    private var content: some View {
        switch block.state {
        case .upcoming:
            setLabel
        case .active:
            ZStack {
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
                .foregroundStyle(isRecentlyCompleted ? PaperTheme.accent : PaperTheme.inkSoft.opacity(0.72))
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

private struct CompletionStamp: View {
    @State private var scale: CGFloat = 1.6
    @State private var opacity: Double = 0
    @State private var rotation: Double = -9

    var body: some View {
        ZStack {
            Circle()
                .fill(PaperTheme.paper.opacity(0.92))
            Circle()
                .stroke(PaperTheme.accent, lineWidth: 1.4)
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(PaperTheme.accent)
        }
        .scaleEffect(scale)
        .opacity(opacity)
        .rotationEffect(.degrees(rotation))
        .onAppear {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.58)) {
                scale = 1
                opacity = 1
                rotation = 0
            }
        }
    }
}
