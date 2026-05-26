//
//  InteractionControls.swift
//  Longterm Gym
//

import SwiftUI
import UIKit

struct SlideToLogSetButton: View {
    let onComplete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var committed = false
    @State private var crossedThreshold = false
    @State private var isDragging = false

    private let height: CGFloat = 48
    private let knobSize: CGFloat = 38
    private let completionThreshold = 0.72

    var body: some View {
        GeometryReader { geo in
            let maxOffset = max(0, geo.size.width - knobSize - 10)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.ink)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.accent.opacity(0.28))
                    .frame(width: min(geo.size.width, offset + knobSize + 5))

                Text(committed ? "Logged" : "Slide to log set")
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(PaperTheme.paper)
                    .frame(maxWidth: .infinity)
                    .opacity(committed ? 1 : 0.92)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.paper)
                    .frame(width: knobSize, height: knobSize)
                    .overlay(
                        Image(systemName: "chevron.right")
                            .font(.headline)
                            .foregroundStyle(PaperTheme.ink)
                    )
                    .padding(5)
                    .offset(x: offset)
                    .scaleEffect(isDragging ? 1.05 : 1)
                    .shadow(color: .black.opacity(isDragging ? 0.18 : 0.08),
                            radius: isDragging ? 5 : 2,
                            x: 0,
                            y: isDragging ? 2 : 1)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(maxOffset: maxOffset))
            .animation(.spring(response: 0.18, dampingFraction: 0.8), value: isDragging)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Slide to log set")
            .accessibilityHint("Drag the handle to the right to complete this set.")
            .accessibilityAction(named: "Log set") {
                commit(maxOffset: maxOffset)
            }
        }
        .frame(height: height)
    }

    private func dragGesture(maxOffset: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard !committed else { return }
                isDragging = true
                var transaction = Transaction()
                transaction.animation = nil
                withTransaction(transaction) {
                    offset = min(max(0, value.translation.width), maxOffset)
                }
                let isPastThreshold = maxOffset > 0 && offset >= maxOffset * completionThreshold
                if isPastThreshold && !crossedThreshold {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                }
                crossedThreshold = isPastThreshold
            }
            .onEnded { _ in
                guard !committed else { return }
                isDragging = false
                if offset >= maxOffset * completionThreshold {
                    commit(maxOffset: maxOffset)
                } else {
                    reset()
                }
            }
    }

    private func commit(maxOffset: CGFloat) {
        committed = true
        isDragging = false
        crossedThreshold = false
        withAnimation(.easeOut(duration: 0.16)) {
            offset = maxOffset
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            onComplete()
            reset()
        }
    }

    private func reset() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            offset = 0
            committed = false
            crossedThreshold = false
            isDragging = false
        }
    }
}

struct CompletionFlashOverlay: View {
    let isVisible: Bool

    var body: some View {
        ZStack {
            if isVisible {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.accent.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(PaperTheme.accent.opacity(0.7), lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .scale(scale: 1.01)))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.18), value: isVisible)
    }
}

struct UndoBanner: View {
    let message: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(message)
                .font(.system(.caption, design: .serif))
                .foregroundStyle(PaperTheme.paper)
            Spacer()
            Button("Undo", action: onUndo)
                .font(.system(.caption, design: .serif).weight(.semibold))
                .foregroundStyle(PaperTheme.paper)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(PaperTheme.ink)
        )
    }
}
