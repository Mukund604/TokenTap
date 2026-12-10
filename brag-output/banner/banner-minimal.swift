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

// A soft, wind-stretched cloud lit from below by the sunset
struct Cloud: View {
    let width: CGFloat
    var body: some View {
        let tint = Color(red: 1, green: 0.58, blue: 0.62)
        ZStack {
            Ellipse().fill(tint.opacity(0.4)).frame(width: width, height: width * 0.1)
            Ellipse().fill(tint.opacity(0.35)).frame(width: width * 0.55, height: width * 0.12).offset(x: -width * 0.12, y: -width * 0.04)
            Ellipse().fill(tint.opacity(0.3)).frame(width: width * 0.4, height: width * 0.09).offset(x: width * 0.2, y: -width * 0.03)
        }
        .blur(radius: 16)
    }
}

let logo = NSImage(contentsOfFile: "ucsc-logo.png")

struct Banner: View {
    var body: some View {
        ZStack {
            // Dusk sky like the coast at sunset: deep blue above, pink and gold low on the left
            LinearGradient(stops: [
                .init(color: Color(red: 0.02, green: 0.07, blue: 0.2), location: 0),
                .init(color: ucBlue, location: 0.45),
                .init(color: Color(red: 0.12, green: 0.27, blue: 0.55), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 0.95, green: 0.45, blue: 0.5).opacity(0.55), .clear], center: UnitPoint(x: 0.08, y: 1.1), startRadius: 0, endRadius: 620)
            RadialGradient(colors: [ucGold.opacity(0.18), .clear], center: UnitPoint(x: 0.95, y: 1.15), startRadius: 0, endRadius: 520)

            Group {
                Cloud(width: 420).position(x: 150, y: 300)
                Cloud(width: 300).position(x: 360, y: 340)
                Cloud(width: 220).position(x: 90, y: 250)
            }

            // Faint redwoods along the bottom edge, so the scene says Santa Cruz without shouting
            Forest(seed: 11, xs: 1000...1700, count: 16, heights: 80...160, ground: H + 12)
                .fill(Color(red: 0.01, green: 0.05, blue: 0.14).opacity(0.6))
                .mask(LinearGradient(colors: [.clear, .black], startPoint: UnitPoint(x: 0.62, y: 0.5), endPoint: UnitPoint(x: 0.8, y: 0.5)))

            if let logo {
                VStack(spacing: 22) {
                    Image(nsImage: logo)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 560, maxHeight: 150)
                    Rectangle()
                        .fill(ucGold)
                        .frame(width: 64, height: 2)
                    Text("Software Engineer  ·  Building reliable AI systems for production")
                        .font(.system(size: 18, weight: .medium))
                        .kerning(0.5)
                        .foregroundStyle(.white.opacity(0.82))
                }
                .offset(x: 0, y: -10)
            } else {
            VStack(spacing: 14) {
                Text("UNIVERSITY OF CALIFORNIA")
                    .font(.system(size: 17, weight: .semibold))
                    .kerning(6)
                    .foregroundStyle(ucGold)
                Text("Santa Cruz")
                    .font(.system(size: 76, weight: .bold, design: .serif))
                    .kerning(1)
                    .foregroundStyle(.white)
                Rectangle()
                    .fill(ucGold)
                    .frame(width: 64, height: 2)
                    .padding(.vertical, 4)
                Text("Software Engineer  ·  Building reliable AI systems for production")
                    .font(.system(size: 18, weight: .medium))
                    .kerning(0.5)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .offset(x: 0, y: -16)
            }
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
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "linkedin-banner-minimal.png"))
        print("ok")
    }
}
