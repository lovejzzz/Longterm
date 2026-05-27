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
    @State private var isCommitting = false
    @State private var impactPhase = 0

    private let height: CGFloat = 48
    private let knobSize: CGFloat = 38
    private let completionThreshold = 0.72

    var body: some View {
        GeometryReader { geo in
            let maxOffset = max(0, geo.size.width - knobSize - 10)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.ink)
                    .scaleEffect(x: impactPhase == 1 ? 0.992 : 1, y: impactPhase == 1 ? 0.97 : 1, anchor: .trailing)
                    .shadow(color: .black.opacity(impactPhase == 1 ? 0.22 : 0.10),
                            radius: impactPhase == 1 ? 3 : 1,
                            x: 0,
                            y: impactPhase == 1 ? 1 : 0)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill((committed ? PaperTheme.window : PaperTheme.accent).opacity(committed ? 0.42 : 0.28))
                    .frame(width: min(geo.size.width, offset + knobSize + 5))

                Text(committed ? "Logged" : "Log set")
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(PaperTheme.paper)
                    .frame(maxWidth: .infinity)
                    .opacity(committed ? 1 : 0.92)

                Rectangle()
                    .fill(PaperTheme.paper.opacity(impactPhase == 1 ? 0.42 : 0.18))
                    .frame(width: impactPhase == 1 ? 5 : 3, height: knobSize)
                    .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 5)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.paper)
                    .frame(width: knobSize, height: knobSize)
                    .overlay(
                        Image(systemName: committed ? "checkmark" : "chevron.right")
                            .font(.headline)
                            .foregroundStyle(committed ? PaperTheme.window : PaperTheme.ink)
                            .scaleEffect(committed ? 1.16 : 1)
                    )
                    .padding(5)
                    .offset(x: offset)
                    .scaleEffect(x: knobScale.width, y: knobScale.height, anchor: .trailing)
                    .shadow(color: .black.opacity(knobShadow.opacity),
                            radius: knobShadow.radius,
                            x: 0,
                            y: knobShadow.y)
            }
            .contentShape(Rectangle())
            .gesture(dragGesture(maxOffset: maxOffset))
            .animation(.spring(response: 0.18, dampingFraction: 0.8), value: isDragging)
            .animation(PaperMotion.setComplete, value: committed)
            .animation(PaperMotion.sliderRebound, value: impactPhase)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Log set")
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
                guard !committed, !isCommitting else { return }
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
                guard !committed, !isCommitting else { return }
                isDragging = false
                if offset >= maxOffset * completionThreshold {
                    commit(maxOffset: maxOffset)
                } else {
                    reset()
                }
            }
    }

    private func commit(maxOffset: CGFloat) {
        guard !committed, !isCommitting else { return }
        isCommitting = true
        isDragging = false
        crossedThreshold = false
        impactPhase = 0
        let generator = UIImpactFeedbackGenerator(style: .rigid)
        generator.prepare()
        withAnimation(PaperMotion.sliderHit) {
            offset = maxOffset
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            generator.impactOccurred(intensity: 1)
            withAnimation(.easeOut(duration: 0.06)) {
                impactPhase = 1
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(PaperMotion.sliderRebound) {
                committed = true
                impactPhase = 2
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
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
            isCommitting = false
            impactPhase = 0
        }
    }

    private var knobScale: CGSize {
        if impactPhase == 1 {
            return CGSize(width: 0.84, height: 1.14)
        }
        if committed || impactPhase == 2 {
            return CGSize(width: 1.08, height: 0.96)
        }
        if isDragging {
            return CGSize(width: 1.04, height: 1.02)
        }
        return CGSize(width: 1, height: 1)
    }

    private var knobShadow: (opacity: Double, radius: CGFloat, y: CGFloat) {
        if impactPhase == 1 {
            return (0.24, 2, 1)
        }
        if isDragging || isCommitting {
            return (0.20, 5, 2)
        }
        return (0.08, 2, 1)
    }
}

struct CompletionFlashOverlay: View {
    let isVisible: Bool

    var body: some View {
        ZStack {
            if isVisible {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.window.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(PaperTheme.window.opacity(0.7), lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .scale(scale: 1.01)))
                    .allowsHitTesting(false)
            }
        }
        .animation(PaperMotion.quickFade, value: isVisible)
    }
}
