import SwiftUI
import AppKit

// LinkedIn's banner size, in points; rendered at 2x for a sharp upload
let W: CGFloat = 1584
let H: CGFloat = 396

// UC Santa Cruz's blue and gold
let ucBlue = Color(red: 0, green: 0.235, blue: 0.424)
let ucGold = Color(red: 0.992, green: 0.78, blue: 0)

// A repeatable random sequence, so the trees and stars land the same way every render
struct Seeded {
    var state: UInt64
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}

// A redwood: a tall narrow spire of ragged, drooping tiers on a straight trunk
func redwood(x: CGFloat, base: CGFloat, height: CGFloat, width: CGFloat, rng: inout Seeded) -> Path {
    var p = Path()
    let top = base - height
    p.addRect(CGRect(x: x - width * 0.05, y: base - height * 0.3, width: width * 0.1, height: height * 0.3))
    let tiers = Int(height / 9)
    for i in 0..<tiers {
        let f = CGFloat(i) / CGFloat(tiers)
        let y = top + height * 0.78 * f
        let spread = width * (0.08 + 0.5 * pow(f, 0.8)) * CGFloat(0.75 + 0.5 * rng.next())
        let droop = 10 + 14 * f
        p.move(to: CGPoint(x: x, y: y - 4))
        p.addLine(to: CGPoint(x: x - spread, y: y + droop))
        p.addLine(to: CGPoint(x: x - spread * 0.4, y: y + droop * 0.7))
        p.addLine(to: CGPoint(x: x, y: y + droop * 0.9))
        p.addLine(to: CGPoint(x: x + spread * 0.4, y: y + droop * 0.7))
        p.addLine(to: CGPoint(x: x + spread, y: y + droop))
        p.closeSubpath()
    }
    p.move(to: CGPoint(x: x, y: top - 6))
    p.addLine(to: CGPoint(x: x - 3, y: top + 14))
    p.addLine(to: CGPoint(x: x + 3, y: top + 14))
    p.closeSubpath()
    return p
}

struct Forest: Shape {
    let seed: UInt64
    let xs: ClosedRange<CGFloat>
    let count: Int
    let heights: ClosedRange<CGFloat>
    let ground: CGFloat
    func path(in rect: CGRect) -> Path {
        var rng = Seeded(state: seed)
        var p = Path()
        for i in 0..<count {
            let x = xs.lowerBound + (xs.upperBound - xs.lowerBound) * (CGFloat(i) + CGFloat(rng.next()) * 0.8) / CGFloat(count)
            let h = heights.lowerBound + (heights.upperBound - heights.lowerBound) * CGFloat(rng.next())
            p.addPath(redwood(x: x, base: ground + 20, height: h, width: h * 0.24, rng: &rng))
        }
        // The forest floor, sloping down into the water past the last tree
        let end = xs.upperBound
        p.move(to: CGPoint(x: xs.lowerBound - 80, y: H + 10))
        p.addLine(to: CGPoint(x: xs.lowerBound - 80, y: ground))
        p.addLine(to: CGPoint(x: end - 120, y: ground))
        p.addQuadCurve(to: CGPoint(x: end + 140, y: H + 10), control: CGPoint(x: end + 40, y: ground))
        p.closeSubpath()
        return p
    }
}

// Gentle hills on the far side of the bay
struct Hills: Shape {
    let baseline: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: H))
        var x: CGFloat = 0
        while x <= W {
            let y = baseline - 18 * sin(x / 140) - 10 * sin(x / 53 + 1) - 26 * exp(-pow((x - 1420) / 180, 2)) - 30 * exp(-pow((x - 640) / 260, 2)) + 30 * exp(-pow((x - 1010) / 170, 2))
            p.addLine(to: CGPoint(x: x, y: y))
            x += 4
        }
        p.addLine(to: CGPoint(x: W, y: H))
        p.closeSubpath()
        return p
    }
}


let headline = "Software Engineer  ·  Building reliable AI systems for production"

func logoImage(_ name: String) -> NSImage { NSImage(contentsOfFile: name)! }

// The logo, a short gold rule, and the headline, stacked and centered
struct LogoBlock: View {
    let logo: String
    var rule: Color = ucGold
    var text: Color = .white.opacity(0.82)
    var width: CGFloat = 560
    var body: some View {
        VStack(spacing: 22) {
            Image(nsImage: logoImage(logo)).resizable().scaledToFit().frame(maxWidth: width, maxHeight: 150)
            Rectangle().fill(rule).frame(width: 64, height: 2)
            Text(headline)
                .font(.system(size: 18, weight: .medium))
                .kerning(0.5)
                .foregroundStyle(text)
        }
    }
}

struct Stars: View {
    let count: Int
    let maxY: CGFloat
    var body: some View {
        Canvas { ctx, size in
            var rng = Seeded(state: 7)
            for _ in 0..<count {
                let x = rng.next() * size.width
                let y = pow(rng.next(), 1.3) * Double(maxY)
                let r = 0.5 + rng.next() * 1.2
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.2 + 0.6 * rng.next())))
            }
        }
    }
}

// 1. Sunset over Monterey Bay, with the near redwoods on the left
struct Bay: View {
    var body: some View {
        let horizon: CGFloat = 300
        let sunX: CGFloat = 1250
        ZStack {
            LinearGradient(stops: [
                .init(color: Color(red: 0.02, green: 0.06, blue: 0.17), location: 0),
                .init(color: ucBlue, location: 0.4),
                .init(color: Color(red: 0.3, green: 0.22, blue: 0.48), location: 0.66),
                .init(color: Color(red: 0.86, green: 0.42, blue: 0.44), location: 0.86),
                .init(color: Color(red: 1, green: 0.64, blue: 0.3), location: 1)
            ], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon / H))
            Stars(count: 90, maxY: 140)
            Ellipse().fill(Color(red: 1, green: 0.62, blue: 0.3)).frame(width: 600, height: 200).blur(radius: 70).opacity(0.5).position(x: sunX, y: horizon - 8)
            Circle().fill(Color(red: 1, green: 0.88, blue: 0.55)).frame(width: 44, height: 44).shadow(color: Color(red: 1, green: 0.75, blue: 0.3), radius: 16).position(x: sunX, y: horizon - 2)
            Rectangle()
                .fill(LinearGradient(colors: [Color(red: 0.4, green: 0.3, blue: 0.46), Color(red: 0.03, green: 0.1, blue: 0.22)], startPoint: .top, endPoint: .bottom))
                .frame(width: W, height: H - horizon)
                .position(x: W / 2, y: horizon + (H - horizon) / 2)
            Canvas { ctx, _ in
                var rng = Seeded(state: 21)
                for i in 0..<18 {
                    let f = Double(i) / 18
                    let y = Double(horizon) + 4 + f * Double(H - horizon - 8)
                    let w = (14 + 120 * f) * (0.4 + 0.8 * rng.next())
                    ctx.fill(Path(roundedRect: CGRect(x: Double(sunX) - w / 2, y: y, width: w, height: 1.5), cornerRadius: 1), with: .color(Color(red: 1, green: 0.8, blue: 0.45).opacity(0.7 * (1 - f * 0.6))))
                }
            }
            Forest(seed: 3, xs: 0...330, count: 12, heights: 120...200, ground: horizon + 26).fill(Color(red: 0.12, green: 0.14, blue: 0.27))
            Forest(seed: 11, xs: -40...230, count: 6, heights: 260...380, ground: H - 20).fill(Color(red: 0.02, green: 0.04, blue: 0.09))
            LogoBlock(logo: "ucsc-logo.png", width: 520).offset(x: 0, y: -40)
        }
    }
}

// 2. Deep navy with faint contour lines, the logo in gold
struct Contours: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.01, green: 0.07, blue: 0.18), ucBlue, Color(red: 0.02, green: 0.12, blue: 0.27)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { ctx, size in
                for i in 0..<26 {
                    var p = Path()
                    let base = Double(i) * 22 - 80
                    var x = 0.0
                    while x <= size.width {
                        let y = base + 26 * sin(x / 210 + Double(i) * 0.35) + 14 * sin(x / 97 - Double(i) * 0.2)
                        if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        x += 6
                    }
                    ctx.stroke(p, with: .color(.white.opacity(i % 5 == 0 ? 0.09 : 0.045)), lineWidth: 1)
                }
            }
            RadialGradient(colors: [Color(red: 0.01, green: 0.07, blue: 0.18).opacity(0.85), .clear], center: UnitPoint(x: 0.54, y: 0.45), startRadius: 0, endRadius: 420)
            LogoBlock(logo: "ucsc-logo-gold.png", rule: .white.opacity(0.5)).offset(x: 0, y: -10)
        }
    }
}

// 3. Night in the redwood grove: tall trees framing both sides, stars, fog on the ground
struct Grove: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.01, green: 0.04, blue: 0.12), Color(red: 0.03, green: 0.16, blue: 0.3)], startPoint: .top, endPoint: .bottom)
            Stars(count: 160, maxY: 300)
            Forest(seed: 5, xs: 300...1300, count: 22, heights: 90...150, ground: H - 6).fill(Color(red: 0.05, green: 0.12, blue: 0.24))
            Ellipse().fill(.white.opacity(0.1)).frame(width: 1500, height: 90).blur(radius: 30).position(x: W / 2, y: H - 20)
            Forest(seed: 11, xs: -60...300, count: 7, heights: 300...420, ground: H + 10).fill(Color(red: 0.01, green: 0.03, blue: 0.08))
            Forest(seed: 17, xs: 1290...1650, count: 7, heights: 300...420, ground: H + 10).fill(Color(red: 0.01, green: 0.03, blue: 0.08))
            LogoBlock(logo: "ucsc-logo.png", width: 540).offset(x: 0, y: -26)
        }
    }
}

// 4. Monterey Bay as fine wave lines, blue and gold, under the logo
struct Waves: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.01, green: 0.06, blue: 0.16), ucBlue], startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                for i in 0..<14 {
                    var p = Path()
                    let f = Double(i) / 14
                    let base = 250 + f * 150
                    var x = 0.0
                    while x <= size.width {
                        let y = base + (5 + 9 * f) * sin(x / (70 + 40 * f) + Double(i) * 1.3)
                        if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        x += 4
                    }
                    let color = i % 4 == 1 ? ucGold.opacity(0.35 + 0.3 * f) : Color(red: 0.45, green: 0.7, blue: 1).opacity(0.12 + 0.25 * f)
                    ctx.stroke(p, with: .color(color), lineWidth: 1.2)
                }
            }
            LogoBlock(logo: "ucsc-logo.png", width: 520).offset(x: 0, y: -60)
        }
    }
}

// 5. Light and airy: warm white, the logo in its own blue, faint redwoods
struct Light: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.99, green: 0.98, blue: 0.95), Color(red: 0.93, green: 0.95, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [ucGold.opacity(0.16), .clear], center: UnitPoint(x: 0.95, y: 0), startRadius: 0, endRadius: 520)
            Forest(seed: 11, xs: 1080...1700, count: 14, heights: 80...170, ground: H + 12)
                .fill(ucBlue.opacity(0.1))
            LogoBlock(logo: "ucsc-logo-blue.png", text: ucBlue.opacity(0.8)).offset(x: 0, y: -10)
        }
    }
}


// A heart monitor trace: flat, with one beat every `period` points
func heartbeatY(_ x: Double, period: Double) -> Double {
    let b = (x / period).truncatingRemainder(dividingBy: 1)
    func bump(_ c: Double, _ w: Double) -> Double { exp(-pow((b - c) / w, 2)) }
    return 0.2 * bump(0.38, 0.03) - 0.25 * bump(0.45, 0.012) + bump(0.5, 0.018) - 0.45 * bump(0.55, 0.016) + 0.3 * bump(0.7, 0.04)
}

// A suspension bridge in fine line art, for San Francisco
struct Bridge: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let deck = rect.maxY - rect.height * 0.22
        let towers = [rect.minX + rect.width * 0.28, rect.minX + rect.width * 0.72]
        let top = rect.minY
        // Deck
        p.move(to: CGPoint(x: rect.minX, y: deck)); p.addLine(to: CGPoint(x: rect.maxX, y: deck))
        p.move(to: CGPoint(x: rect.minX, y: deck + 5)); p.addLine(to: CGPoint(x: rect.maxX, y: deck + 5))
        // Towers, each two legs with cross braces
        for x in towers {
            for dx in [-7.0, 7.0] {
                p.move(to: CGPoint(x: x + dx, y: top)); p.addLine(to: CGPoint(x: x + dx, y: rect.maxY))
            }
            for f in [0.12, 0.38, 0.62] {
                let y = top + (deck - top) * f
                p.move(to: CGPoint(x: x - 7, y: y)); p.addLine(to: CGPoint(x: x + 7, y: y))
            }
        }
        // Main cables, sagging between the towers and running down to the ends
        func cable(_ x: Double) -> Double {
            if x < towers[0] { let f = (x - rect.minX) / (towers[0] - rect.minX); return deck - (deck - top) * pow(f, 1.6) }
            if x > towers[1] { let f = (rect.maxX - x) / (rect.maxX - towers[1]); return deck - (deck - top) * pow(f, 1.6) }
            let f = (x - towers[0]) / (towers[1] - towers[0])
            return top + (deck - top - 6) * (1 - pow(2 * f - 1, 2))
        }
        var x = rect.minX
        p.move(to: CGPoint(x: x, y: cable(x)))
        while x <= rect.maxX { p.addLine(to: CGPoint(x: x, y: cable(x))); x += 2 }
        // Hangers from cable to deck
        x = rect.minX + 9
        while x < rect.maxX {
            if abs(x - towers[0]) > 10 && abs(x - towers[1]) > 10 {
                p.move(to: CGPoint(x: x, y: cable(x))); p.addLine(to: CGPoint(x: x, y: deck))
            }
            x += 9
        }
        return p
    }
}

// A light constellation of connected nodes, a quiet nod to AI work
struct Network: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = Seeded(state: 42)
            var nodes: [CGPoint] = []
            for _ in 0..<15 {
                nodes.append(CGPoint(x: 50 + rng.next() * 340, y: 22 + rng.next() * 130))
            }
            for (i, a) in nodes.enumerated() {
                for b in nodes[(i + 1)...] {
                    let d = hypot(a.x - b.x, a.y - b.y)
                    if d < 120 {
                        var p = Path(); p.move(to: a); p.addLine(to: b)
                        ctx.stroke(p, with: .color(ucBlue.opacity(0.12 * (1 - d / 120) + 0.03)), lineWidth: 1)
                    }
                }
            }
            for (i, n) in nodes.enumerated() {
                let r = i % 6 == 0 ? 3.2 : 2.2
                ctx.fill(Path(ellipseIn: CGRect(x: n.x - r, y: n.y - r, width: r * 2, height: r * 2)), with: .color(i % 6 == 0 ? ucGold.opacity(0.75) : ucBlue.opacity(0.28)))
            }
        }
    }
}

// The white banner with personal touches: San Francisco's bridge on the left, Santa Cruz redwoods
// on the right, a heartbeat running between them, a faint network up top, and the skills underneath
struct LightPersonal: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.99, green: 0.98, blue: 0.95), Color(red: 0.93, green: 0.95, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [ucGold.opacity(0.16), .clear], center: UnitPoint(x: 0.95, y: 0), startRadius: 0, endRadius: 520)

            Network()

            // Water under the bridge
            Canvas { ctx, _ in
                for i in 0..<5 {
                    var p = Path()
                    let y = 362.0 + Double(i) * 7
                    var x = 1180.0
                    while x <= 1560 { let yy = y + 1.5 * sin(x / 18 + Double(i)); if x == 1180 { p.move(to: CGPoint(x: x, y: yy)) } else { p.addLine(to: CGPoint(x: x, y: yy)) }; x += 3 }
                    ctx.stroke(p, with: .color(ucBlue.opacity(0.1 - Double(i) * 0.015)), lineWidth: 1)
                }
            }
            Bridge()
                .stroke(ucBlue.opacity(0.2), lineWidth: 1.2)
                .frame(width: 360, height: 150)
                .position(x: 1370, y: 292)
                .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 440).position(x: 1370, y: H / 2))

            Forest(seed: 11, xs: -60...420, count: 12, heights: 90...180, ground: H + 12)
                .fill(ucBlue.opacity(0.09))

            // The heartbeat from San Francisco to Santa Cruz
            Canvas { ctx, size in
                var p = Path()
                var x = 0.0
                while x <= Double(size.width) {
                    let y = 372 - 26 * heartbeatY(x - 64, period: 300)
                    if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                    x += 1
                }
                ctx.stroke(p, with: .linearGradient(Gradient(colors: [ucGold.opacity(0), ucGold.opacity(0.7), ucGold.opacity(0.7), ucGold.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }

            VStack(spacing: 18) {
                Image(nsImage: logoImage("ucsc-logo-blue.png")).resizable().scaledToFit().frame(maxWidth: 520, maxHeight: 140)
                Rectangle().fill(ucGold).frame(width: 64, height: 2)
                Text(headline)
                    .font(.system(size: 18, weight: .medium))
                    .kerning(0.5)
                    .foregroundStyle(ucBlue.opacity(0.85))
                HStack(spacing: 8) {
                    ForEach(["Python", "SQL", "Machine Learning", "LLMs"], id: \.self) { skill in
                        Text(skill)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(ucBlue.opacity(0.8))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.white.opacity(0.7)))
                            .overlay(Capsule().strokeBorder(ucBlue.opacity(0.2), lineWidth: 1))
                    }
                }
                .padding(.top, -4)
            }
            .offset(y: -24)

            Text("SAN FRANCISCO")
                .font(.system(size: 11, weight: .semibold)).kerning(3)
                .foregroundStyle(ucBlue.opacity(0.45))
                .position(x: 1370, y: 196)
        }
    }
}


let bridgeOrange = Color(red: 0.78, green: 0.25, blue: 0.14)

// The Golden Gate Bridge: two stepped towers, sweeping main cables, hangers, and the deck,
// drawn in its orange and fading into fog at the water
struct GoldenGate: View {
    var body: some View {
        Canvas { ctx, size in
            let w = Double(size.width), h = Double(size.height)
            let deck = h * 0.74
            let top = h * 0.04
            let towers = [w * 0.3, w * 0.78]
            let orange = GraphicsContext.Shading.color(bridgeOrange)

            func cable(_ x: Double) -> Double {
                let t0 = towers[0], t1 = towers[1]
                let saddle = top + 10
                if x < t0 { let f = max(0, (x - 0) / t0); return deck - 4 - (deck - 4 - saddle) * pow(f, 1.7) }
                if x > t1 { let f = max(0, (w - x) / (w - t1)); return deck - 4 - (deck - 4 - saddle) * pow(f, 1.7) }
                let f = (x - t0) / (t1 - t0)
                return saddle + (deck - 10 - saddle) * (1 - pow(2 * f - 1, 2))
            }

            // Hangers
            var hangers = Path()
            var x = 6.0
            while x < w {
                if abs(x - towers[0]) > 12 && abs(x - towers[1]) > 12 {
                    hangers.move(to: CGPoint(x: x, y: cable(x))); hangers.addLine(to: CGPoint(x: x, y: deck))
                }
                x += 7
            }
            ctx.stroke(hangers, with: .color(bridgeOrange.opacity(0.55)), lineWidth: 0.8)

            // Main cable
            var main = Path()
            x = 0
            main.move(to: CGPoint(x: x, y: cable(x)))
            while x <= w { main.addLine(to: CGPoint(x: x, y: cable(x))); x += 2 }
            ctx.stroke(main, with: orange, lineWidth: 2.2)

            // Towers: two legs that narrow in steps, joined by portal braces
            for tx in towers {
                for side in [-1.0, 1.0] {
                    var leg = Path()
                    let steps = [(top, 4.0), (top + (h - top) * 0.25, 5.0), (top + (h - top) * 0.5, 6.0), (top + (h - top) * 0.75, 7.0)]
                    for (i, step) in steps.enumerated() {
                        let y0 = step.0
                        let y1 = i + 1 < steps.count ? steps[i + 1].0 : h
                        let cx = tx + side * 13
                        leg.addRect(CGRect(x: cx - step.1 / 2, y: y0, width: step.1, height: y1 - y0))
                    }
                    ctx.fill(leg, with: orange)
                }
                for f in [0.0, 0.16, 0.33, 0.5] {
                    let y = top + (deck - top) * f
                    ctx.fill(Path(CGRect(x: tx - 13, y: y, width: 26, height: f == 0 ? 6 : 4)), with: orange)
                }
            }

            // Deck
            ctx.fill(Path(CGRect(x: 0, y: deck, width: w, height: 6)), with: orange)
            ctx.stroke(Path { p in p.move(to: CGPoint(x: 0, y: deck + 9)); p.addLine(to: CGPoint(x: w, y: deck + 9)) }, with: .color(bridgeOrange.opacity(0.5)), lineWidth: 1)
        }
    }
}

// The white banner with the Golden Gate on the right
struct LightGoldenGate: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.99, green: 0.98, blue: 0.95), Color(red: 0.93, green: 0.95, blue: 0.98)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [ucGold.opacity(0.16), .clear], center: UnitPoint(x: 0.95, y: 0), startRadius: 0, endRadius: 520)

            // Water and the bridge, with fog rolling across its base
            Canvas { ctx, _ in
                for i in 0..<6 {
                    var p = Path()
                    let y = 352.0 + Double(i) * 7
                    var x = 1150.0
                    while x <= Double(W) { let yy = y + 1.5 * sin(x / 18 + Double(i)); if x == 1150 { p.move(to: CGPoint(x: x, y: yy)) } else { p.addLine(to: CGPoint(x: x, y: yy)) }; x += 3 }
                    ctx.stroke(p, with: .color(ucBlue.opacity(0.12 - Double(i) * 0.015)), lineWidth: 1)
                }
            }
            GoldenGate()
                .frame(width: 520, height: 300)
                .position(x: 1400, y: 212)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18)], startPoint: .leading, endPoint: .trailing).frame(width: 560).position(x: 1400, y: H / 2))
                .opacity(0.9)
            Ellipse().fill(.white.opacity(0.75)).frame(width: 640, height: 60).blur(radius: 18).position(x: 1400, y: 330)

            Forest(seed: 11, xs: -60...380, count: 11, heights: 90...170, ground: H + 12)
                .fill(ucBlue.opacity(0.08))

            VStack(spacing: 22) {
                Image(nsImage: logoImage("ucsc-logo-blue.png")).resizable().scaledToFit().frame(maxWidth: 560, maxHeight: 150)
                Rectangle().fill(ucGold).frame(width: 64, height: 2)
                // Matches the LinkedIn headline word for word
                Text("Software Engineer  |  Python, SQL, Machine Learning, LLMs  |\nBuilding reliable AI systems for production")
                    .font(.system(size: 17, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .kerning(0.5)
                    .foregroundStyle(ucBlue.opacity(0.85))
            }
            .offset(y: -10)
        }
    }
}

@main struct Render {
    @MainActor static func main() {
        // `hd` renders only the simple white banner, at 3x, with the logo still drawn from its full-size file
        if CommandLine.arguments.dropFirst().first == "hd" {
            let r = ImageRenderer(content: Light().frame(width: W, height: H).clipped())
            r.scale = 3
            let rep = NSBitmapImageRep(cgImage: r.cgImage!)
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "linkedin-banner-light-hd.png"))
            print("ok")
            return
        }
        let all: [(String, AnyView)] = [
            ("bay", AnyView(Bay())), ("contours", AnyView(Contours())), ("grove", AnyView(Grove())),
            ("waves", AnyView(Waves())), ("light", AnyView(Light())), ("light-personal", AnyView(LightPersonal())), ("light-goldengate", AnyView(LightGoldenGate()))
        ]
        for (name, view) in all {
            let r = ImageRenderer(content: view.frame(width: W, height: H).clipped())
            r.scale = 2
            let rep = NSBitmapImageRep(cgImage: r.cgImage!)
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "linkedin-banner-\(name).png"))
        }
        print("ok")
    }
}
