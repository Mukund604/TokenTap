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

struct Banner: View {
    var body: some View {
        let horizon: CGFloat = 268
        let sunX: CGFloat = 1010
        ZStack(alignment: .topLeading) {
            // Dusk sky over Monterey Bay: deep blue overhead, warming to gold at the horizon
            LinearGradient(stops: [
                .init(color: Color(red: 0.01, green: 0.06, blue: 0.16), location: 0),
                .init(color: ucBlue, location: 0.32),
                .init(color: Color(red: 0.3, green: 0.22, blue: 0.48), location: 0.55),
                .init(color: Color(red: 0.82, green: 0.4, blue: 0.46), location: 0.75),
                .init(color: Color(red: 0.99, green: 0.6, blue: 0.3), location: 0.88),
                .init(color: ucGold, location: 1)
            ], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: horizon / H))

            // Stars in the dark upper sky
            Canvas { ctx, size in
                var rng = Seeded(state: 7)
                for _ in 0..<140 {
                    let x = rng.next() * size.width
                    let y = pow(rng.next(), 1.6) * Double(horizon) * 0.55
                    let r = 0.4 + rng.next() * 1.1
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.25 + 0.6 * rng.next() * (1 - y / Double(horizon)))))
                }
            }

            // The setting sun and its glow
            Ellipse().fill(Color(red: 1, green: 0.62, blue: 0.3)).frame(width: 620, height: 220).blur(radius: 70).opacity(0.55).position(x: sunX, y: horizon - 10)
            Circle().fill(Color(red: 1, green: 0.88, blue: 0.55)).frame(width: 58, height: 58).shadow(color: Color(red: 1, green: 0.75, blue: 0.3), radius: 18).position(x: sunX, y: horizon - 4)

            Hills(baseline: horizon).fill(Color(red: 0.2, green: 0.17, blue: 0.33).opacity(0.9))

            // The bay, with the sun's reflection broken into ripples
            Rectangle()
                .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.3, blue: 0.45), Color(red: 0.03, green: 0.1, blue: 0.22)], startPoint: .top, endPoint: .bottom))
                .frame(width: W, height: H - horizon)
                .offset(y: horizon)
            Canvas { ctx, size in
                var rng = Seeded(state: 21)
                for i in 0..<34 {
                    let f = Double(i) / 34
                    let y = Double(horizon) + 4 + f * Double(H - horizon - 8)
                    let w = (16 + 140 * f) * (0.4 + 0.8 * rng.next())
                    let x = Double(sunX) + (rng.next() - 0.5) * 30 * f - w / 2
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 1.6), cornerRadius: 1), with: .color(Color(red: 1, green: 0.8, blue: 0.45).opacity(0.75 * (1 - f * 0.6))))
                }
            }

            // Sea fog drifting in over the water
            Ellipse().fill(.white.opacity(0.16)).frame(width: 900, height: 60).blur(radius: 26).position(x: sunX, y: horizon + 10)

            // Redwoods: a far ridge in haze, then the dark near grove on the left
            Forest(seed: 3, xs: 0...760, count: 30, heights: 120...200, ground: horizon + 30)
                .fill(Color(red: 0.12, green: 0.14, blue: 0.27))
            Ellipse().fill(.white.opacity(0.12)).frame(width: 760, height: 70).blur(radius: 28).position(x: 380, y: horizon + 30)
            Forest(seed: 11, xs: -40...470, count: 12, heights: 240...370, ground: H - 30)
                .fill(Color(red: 0.02, green: 0.04, blue: 0.09))

            // A soft dark wash on the right so the words read clearly
            LinearGradient(colors: [.clear, Color(red: 0.01, green: 0.04, blue: 0.12).opacity(0.55)], startPoint: UnitPoint(x: 0.45, y: 0.5), endPoint: .trailing)

            VStack(alignment: .trailing, spacing: 10) {
                Text("SANTA CRUZ · CALIFORNIA")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .kerning(4)
                    .foregroundStyle(ucGold)
                Text("Building reliable AI systems\nfor production.")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .kerning(-0.8)
                    .lineSpacing(-4)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 2)
                HStack(spacing: 10) {
                    ForEach(["Python", "Machine Learning", "LLMs", "SQL"], id: \.self) { skill in
                        Text(skill)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(.white.opacity(0.1)))
                            .overlay(Capsule().strokeBorder(.white.opacity(0.28), lineWidth: 1))
                    }
                }
                .padding(.top, 6)
            }
            .frame(width: W - 90, height: H, alignment: .trailing)
            .offset(y: -28)
        }
        .frame(width: W, height: H)
        .clipped()
    }
}

@main struct Render {
    @MainActor static func main() {
        let r = ImageRenderer(content: Banner())
        r.scale = 2
        let rep = NSBitmapImageRep(cgImage: r.cgImage!)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "linkedin-banner.png"))
        print("ok")
    }
}
