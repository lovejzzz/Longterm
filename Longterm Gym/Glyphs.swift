//
//  Glyphs.swift
//  Longterm Gym
//

import SwiftUI

enum GlyphTier: Int, CaseIterable {
    case tally = 0
    case roman = 1000
    case ink = 5000
    case brush = 10000
    case charcoal = 25000

    static func tier(forLifetime volume: Int) -> GlyphTier {
        var current: GlyphTier = .tally
        for t in GlyphTier.allCases where volume >= t.rawValue {
            current = t
        }
        return current
    }
}

/// A small, hand-drawn style mark that fills a completed block.
struct GlyphMark: View {
    let index: Int
    let tier: GlyphTier

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let inset: CGFloat = min(w, h) * 0.18
            let rect = CGRect(x: inset, y: inset, width: w - inset*2, height: h - inset*2)
            let color = PaperTheme.ink.opacity(0.85)

            switch tier {
            case .tally:
                drawTally(ctx: ctx, rect: rect, color: color, index: index)
            case .roman:
                drawRoman(ctx: ctx, rect: rect, color: color, index: index)
            case .ink:
                drawInkDots(ctx: ctx, rect: rect, color: color, index: index)
            case .brush:
                drawBrush(ctx: ctx, rect: rect, color: color, index: index)
            case .charcoal:
                drawCharcoal(ctx: ctx, rect: rect, color: color, index: index)
            }
        }
    }

    private func drawTally(ctx: GraphicsContext, rect: CGRect, color: Color, index: Int) {
        var p = Path()
        let count = (index % 5) + 1
        let spacing = rect.width / CGFloat(max(2, count + 1))
        for i in 0..<min(count, 4) {
            let x = rect.minX + spacing * CGFloat(i + 1)
            p.move(to: CGPoint(x: x, y: rect.minY))
            p.addLine(to: CGPoint(x: x + 0.6, y: rect.maxY))
        }
        if count == 5 {
            // Diagonal slash
            p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        ctx.stroke(p, with: .color(color), lineWidth: 1.4)
    }

    private func drawRoman(ctx: GraphicsContext, rect: CGRect, color: Color, index: Int) {
        let symbols = ["I", "II", "III", "IV", "V"]
        let s = symbols[index % symbols.count]
        let text = Text(s).font(.system(size: rect.height * 0.7, weight: .semibold, design: .serif)).foregroundStyle(color)
        ctx.draw(text, in: rect)
    }

    private func drawInkDots(ctx: GraphicsContext, rect: CGRect, color: Color, index: Int) {
        var rng = SeededRNG(seed: UInt64(index &+ 17))
        for _ in 0..<5 {
            let x = Double.random(in: rect.minX...rect.maxX, using: &rng)
            let y = Double.random(in: rect.minY...rect.maxY, using: &rng)
            let r = Double.random(in: 1.0...2.4, using: &rng)
            ctx.fill(Path(ellipseIn: CGRect(x: x - r/2, y: y - r/2, width: r, height: r)),
                     with: .color(color))
        }
    }

    private func drawBrush(ctx: GraphicsContext, rect: CGRect, color: Color, index: Int) {
        var p = Path()
        let yMid = rect.midY
        p.move(to: CGPoint(x: rect.minX, y: yMid - 1))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: yMid + (index.isMultiple(of: 2) ? 1.5 : -1.5)),
                       control: CGPoint(x: rect.midX, y: yMid - 4))
        ctx.stroke(p, with: .color(color), lineWidth: 2.5)
    }

    private func drawCharcoal(ctx: GraphicsContext, rect: CGRect, color: Color, index: Int) {
        var rng = SeededRNG(seed: UInt64(index &+ 91))
        for _ in 0..<8 {
            let x1 = Double.random(in: rect.minX...rect.maxX, using: &rng)
            let y1 = Double.random(in: rect.minY...rect.maxY, using: &rng)
            let x2 = x1 + Double.random(in: -3...3, using: &rng)
            let y2 = y1 + Double.random(in: -3...3, using: &rng)
            var p = Path()
            p.move(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
            ctx.stroke(p, with: .color(color.opacity(0.7)), lineWidth: 0.8)
        }
    }
}

/// Cheap deterministic RNG so glyphs look stable across redraws.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { self.state = seed == 0 ? 0xDEADBEEF : seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
