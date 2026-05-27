//
//  Theme.swift
//  Longterm Gym
//

import SwiftUI

enum PaperTheme {
    static let paper = Color(red: 0.97, green: 0.95, blue: 0.90)
    static let paperEdge = Color(red: 0.86, green: 0.82, blue: 0.74)
    static let ink = Color(red: 0.13, green: 0.12, blue: 0.10)
    static let inkSoft = Color(red: 0.30, green: 0.28, blue: 0.24)
    static let muted = Color(red: 0.55, green: 0.52, blue: 0.46)
    static let wallBg = Color(red: 0.93, green: 0.90, blue: 0.83)
    static let accent = Color(red: 0.55, green: 0.18, blue: 0.12) // ink-red
    static let window = Color(red: 0.18, green: 0.40, blue: 0.24)

    static let serif = Font.system(.body, design: .serif)
    static let serifTitle = Font.system(.title, design: .serif)
    static let serifLarge = Font.system(.largeTitle, design: .serif)
}

enum PaperMotion {
    static let wallReorder = Animation.spring(response: 0.48, dampingFraction: 0.72, blendDuration: 0.12)
    static let setComplete = Animation.spring(response: 0.30, dampingFraction: 0.54, blendDuration: 0.06)
    static let sliderHit = Animation.interpolatingSpring(stiffness: 560, damping: 32)
    static let sliderRebound = Animation.spring(response: 0.22, dampingFraction: 0.48, blendDuration: 0.04)
    static let quickFade = Animation.easeOut(duration: 0.18)
}

struct PaperBackground: View {
    var body: some View {
        ZStack {
            PaperTheme.paper
            // Subtle grain
            GeometryReader { geo in
                Canvas { ctx, size in
                    var rng = SystemRandomNumberGenerator()
                    for _ in 0..<Int(size.width * size.height / 800) {
                        let x = Double.random(in: 0...size.width, using: &rng)
                        let y = Double.random(in: 0...size.height, using: &rng)
                        let a = Double.random(in: 0.02...0.06, using: &rng)
                        let r = Double.random(in: 0.3...0.9, using: &rng)
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                                 with: .color(PaperTheme.ink.opacity(a)))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .allowsHitTesting(false)
            }
        }
    }
}

struct PaperCard<Content: View>: View {
    let content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }
    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(PaperTheme.paper)
                    .shadow(color: .black.opacity(0.10), radius: 6, x: 0, y: 3)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(PaperTheme.paperEdge, lineWidth: 0.5)
            )
    }
}

extension View {
    func inkLabel(_ size: Font.TextStyle = .body) -> some View {
        self.font(.system(size, design: .serif))
            .foregroundStyle(PaperTheme.ink)
    }
}
