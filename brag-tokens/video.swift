import SwiftUI
import AppKit

let fps: Double = 60.0
let beat: Double = 60.0 / 128.0 // 0.46875s
let totalLength: Double = 36.0 * beat + 0.4 // 17.275s

let bgDark = Color(red: 0.015, green: 0.017, blue: 0.025)
let cardObsidian = Color(red: 0.043, green: 0.047, blue: 0.063)
let accentIndigo = Color(red: 0.486, green: 0.549, blue: 1.0)
let accentViolet = Color(red: 0.655, green: 0.545, blue: 0.980)
let accentCyan = Color(red: 0.220, green: 0.741, blue: 0.973)

func clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }
func easeOutExpo(_ x: Double) -> Double { let t = clamp01(x); return t >= 1 ? 1 : 1 - pow(2, -10 * t) }
func easeInOut(_ x: Double) -> Double { let t = clamp01(x); return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
func progress(_ t: Double, from a: Double, to b: Double) -> Double { clamp01((t - a) / max(b - a, 0.0001)) }
func springOut(_ x: Double) -> Double {
    if x <= 0 { return 0 }
    if x >= 1 { return 1 }
    return 1 - exp(-8.5 * x) * cos(12.0 * x)
}

func impactPunch(_ t: Double, at hit: Double) -> CGFloat {
    let dt = t - hit
    guard dt >= 0 && dt < 0.35 else { return 1.0 }
    return 1.0 + CGFloat(exp(-dt * 10.0) * sin(dt * 14.0) * 0.055)
}

func impactFlash(_ t: Double, at hit: Double) -> Double {
    let dt = t - hit
    guard dt >= 0 && dt < 0.25 else { return 0 }
    return exp(-dt * 16.0) * 0.35
}

struct NotchShape: Shape {
    var topCornerRadius: CGFloat = 6
    var bottomCornerRadius: CGFloat = 14
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX + topCornerRadius, y: rect.minY + topCornerRadius), control: CGPoint(x: rect.minX + topCornerRadius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + topCornerRadius, y: rect.maxY - bottomCornerRadius))
        path.addQuadCurve(to: CGPoint(x: rect.minX + topCornerRadius + bottomCornerRadius, y: rect.maxY), control: CGPoint(x: rect.minX + topCornerRadius, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - topCornerRadius - bottomCornerRadius, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - topCornerRadius, y: rect.maxY - bottomCornerRadius), control: CGPoint(x: rect.maxX - topCornerRadius, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - topCornerRadius, y: rect.minY + topCornerRadius))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - topCornerRadius, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct FloatingNotchShape: Shape {
    var openness: CGFloat
    let notchSize: CGSize
    let topCornerRadius: CGFloat
    let bottomCornerRadius: CGFloat
    let cardRadius: CGFloat
    var cardOnly = false

    func path(in rect: CGRect) -> Path {
        let topOffset: CGFloat = 42
        let notch = NotchShape(topCornerRadius: topCornerRadius, bottomCornerRadius: bottomCornerRadius)
        if cardOnly {
            guard openness > 0.001 else { return Path() }
            let p = min(max(openness, 0), 1)
            let flare = topCornerRadius * max(1 - p * 4, 0)
            var card = rect.insetBy(dx: flare, dy: 0)
            card.origin.y += topOffset * p
            card.size.height = max(rect.maxY - card.minY, 1)
            return Self.card(in: card, topRadius: min(cardRadius * p, card.height / 2), bottomRadius: min(bottomCornerRadius + (cardRadius - bottomCornerRadius) * p, card.height / 2))
        }
        guard openness > 0.001 else { return notch.path(in: rect) }
        let p = min(max(openness, 0), 1)
        let nw = min(notchSize.width, rect.width)
        let nr = CGRect(x: rect.midX - nw / 2, y: rect.minY, width: nw, height: notchSize.height)
        let flare = topCornerRadius * max(1 - p * 4, 0)
        var card = rect.insetBy(dx: flare, dy: 0)
        card.origin.y += topOffset * p
        card.size.height = max(rect.maxY - card.minY, 1)
        var path = notch.path(in: nr)
        path.addPath(Self.card(in: card, topRadius: min(cardRadius * p, card.height / 2), bottomRadius: min(bottomCornerRadius + (cardRadius - bottomCornerRadius) * p, card.height / 2)))
        return path
    }

    private static func card(in rect: CGRect, topRadius: CGFloat, bottomRadius: CGFloat) -> Path {
        var path = Path()
        let top = topRadius * 0.45
        let bottom = bottomRadius * 0.45
        path.move(to: CGPoint(x: rect.minX + topRadius, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + topRadius), control1: CGPoint(x: rect.minX + top, y: rect.minY), control2: CGPoint(x: rect.minX, y: rect.minY + top))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - bottomRadius))
        path.addCurve(to: CGPoint(x: rect.minX + bottomRadius, y: rect.maxY), control1: CGPoint(x: rect.minX, y: rect.maxY - bottom), control2: CGPoint(x: rect.minX + bottom, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - bottomRadius, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - bottomRadius), control1: CGPoint(x: rect.maxX - bottom, y: rect.maxY), control2: CGPoint(x: rect.maxX, y: rect.maxY - bottom))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + topRadius))
        path.addCurve(to: CGPoint(x: rect.maxX - topRadius, y: rect.minY), control1: CGPoint(x: rect.maxX, y: rect.minY + top), control2: CGPoint(x: rect.maxX - top, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

struct FlippingDigits: View {
    let oldText: String
    let newText: String
    let t: Double
    let startTime: Double
    let fontSize: CGFloat

    var body: some View {
        let oldChars = Array(oldText)
        let newChars = Array(newText)
        HStack(spacing: 0) {
            ForEach(0..<newChars.count, id: \.self) { i in
                let col = newChars.count - 1 - i
                let chNew = newChars[i]
                let chOld = i < oldChars.count ? oldChars[i] : chNew
                if chNew.isNumber && chNew != chOld {
                    let p = springOut(progress(t, from: startTime + Double(col) * 0.025, to: startTime + 0.28 + Double(col) * 0.025))
                    ZStack {
                        Text(String(chOld))
                            .font(.system(size: fontSize, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.96))
                            .offset(y: -fontSize * 1.1 * p)
                            .opacity(1 - clamp01(p * 1.4))
                        Text(String(chNew))
                            .font(.system(size: fontSize, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.96))
                            .offset(y: fontSize * 1.1 * (1 - p))
                            .opacity(clamp01(p * 1.4))
                    }
                    .frame(height: fontSize * 1.2)
                    .clipped()
                } else {
                    Text(String(chNew))
                        .font(.system(size: fontSize, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(chNew.isNumber ? 0.96 : 0.72))
                }
            }
        }
    }
}

struct OpenCardContent: View {
    let showRanks: Bool
    let capsuleSlide: Double
    let scrubRatio: Double
    let curveProgress: Double
    let ranksScroll: Double

    let points: [Double] = [0.18, 0.34, 0.28, 0.46, 0.41, 0.62, 0.54, 0.75, 0.66, 0.85, 0.79, 0.94, 0.88, 1.0]
    let counts: [String] = [
        "12,410,200", "12,580,140", "12,501,880", "12,790,410", "12,720,900", "13,040,120",
        "12,960,400", "13,310,880", "13,220,100", "13,540,620", "13,490,300", "13,710,940",
        "13,650,210", "13,818,823"
    ]

    private static let numFmt: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f
    }()

    var body: some View {
        let continuousVal = Int((12_410_200.0 + Double(13_818_823 - 12_410_200) * clamp01(scrubRatio)).rounded())
        let formattedCount = Self.numFmt.string(from: NSNumber(value: continuousVal)) ?? "\(continuousVal)"
        VStack(spacing: 0) {
            HStack {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 66, height: 28)
                        .offset(x: 68 * capsuleSlide)
                    HStack(spacing: 2) {
                        Text("Usage")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(!showRanks ? .white : .white.opacity(0.45))
                            .frame(width: 66, height: 28)
                        Text("Ranks")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(showRanks ? .white : .white.opacity(0.45))
                            .frame(width: 66, height: 28)
                    }
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))

                Spacer()

                HStack(spacing: 4) {
                    ForEach(["1D", "1W", "1M"], id: \.self) { label in
                        Text(label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(label == "1D" ? .white : .white.opacity(0.45))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(label == "1D" ? RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.12)) : nil)
                    }
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            if !showRanks {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(formattedCount)
                            .font(.system(size: 38, weight: .semibold))
                            .tracking(-1.0)
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("Today")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    Text("5h 42% · Claude + Antigravity + Codex")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.52))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 10)

                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    let coords = points.enumerated().map { i, v in
                        CGPoint(x: w * CGFloat(i) / CGFloat(points.count - 1), y: 10 + (h - 20) * CGFloat(1 - v))
                    }
                    ZStack {
                        let curve = smoothPath(coords)
                        curve
                            .trim(from: 0, to: curveProgress)
                            .stroke(
                                LinearGradient(colors: [accentIndigo, accentViolet], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
                            )
                        if curveProgress > 0.92 {
                            let pt = sampleCurve(coords, at: clamp01(scrubRatio))
                            Path { p in
                                p.move(to: CGPoint(x: pt.x, y: 2))
                                p.addLine(to: CGPoint(x: pt.x, y: h - 2))
                            }
                            .stroke(Color.white.opacity(0.28), lineWidth: 1)
                            Circle().fill(accentIndigo.opacity(0.35)).frame(width: 18, height: 18).position(pt)
                            Circle().fill(.white).frame(width: 8, height: 8).position(pt)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            } else {
                ZStack(alignment: .top) {
                    VStack(spacing: 5) {
                        rankRow("01", "@mukund604", "14d · Claude + Antigravity", "13,818,823", share: 1.0, isYou: true)
                        rankRow("02", "@alex_ships", "19d · Opus 4", "9,420,100", share: 0.68, isYou: false)
                        rankRow("03", "@sara_dev", "11d · Gemini 4", "6,810,450", share: 0.49, isYou: false)
                        rankRow("04", "@kaito_ml", "7d · Codex CLI", "4,190,820", share: 0.30, isYou: false)
                        rankRow("05", "@dev_hana", "9d · Claude Code", "3,540,190", share: 0.25, isYou: false)
                    }
                    .offset(y: -48 * ranksScroll)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 12)
            }
        }
    }

    func rankRow(_ rk: String, _ handle: String, _ sub: String, _ val: String, share: Double, isYou: Bool) -> some View {
        HStack(spacing: 10) {
            Text(rk).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(isYou ? accentIndigo : .white.opacity(0.38))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(handle).font(.system(size: 13, weight: isYou ? .semibold : .medium)).foregroundStyle(.white)
                    if isYou {
                        Text("YOU").font(.system(size: 9, weight: .bold)).foregroundStyle(accentIndigo)
                            .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(accentIndigo.opacity(0.16)))
                    }
                }
                Text(sub).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08)).frame(width: 40, height: 3.5)
                Capsule().fill(accentIndigo.opacity(0.75)).frame(width: 40 * share, height: 3.5)
            }
            Text(val).font(.system(size: 12.5, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                .padding(.horizontal, 9).padding(.vertical, 3.5).background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 9).fill(isYou ? Color.white.opacity(0.06) : .clear)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(isYou ? accentIndigo.opacity(0.38) : .clear, lineWidth: 0.75)))
    }

    func sampleCurve(_ pts: [CGPoint], at ratio: Double) -> CGPoint {
        guard pts.count >= 2 else { return pts.first ?? .zero }
        let scaled = ratio * Double(pts.count - 1)
        let i = min(max(Int(floor(scaled)), 0), pts.count - 2)
        let u = CGFloat(scaled - Double(i))
        let p0 = i > 0 ? pts[i - 1] : pts[0]
        let p1 = pts[i]
        let p2 = pts[i + 1]
        let p3 = i + 2 < pts.count ? pts[i + 2] : pts[pts.count - 1]
        let cp1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
        let cp2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
        let omt = 1 - u
        let x = omt*omt*omt*p1.x + 3*omt*omt*u*cp1.x + 3*omt*u*u*cp2.x + u*u*u*p2.x
        let y = omt*omt*omt*p1.y + 3*omt*omt*u*cp1.y + 3*omt*u*u*cp2.y + u*u*u*p2.y
        return CGPoint(x: x, y: y)
    }

    func smoothPath(_ pts: [CGPoint]) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        for i in 0..<(pts.count - 1) {
            let p0 = i > 0 ? pts[i - 1] : pts[0]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = i + 2 < pts.count ? pts[i + 2] : pts[pts.count - 1]
            p.addCurve(to: p2,
                       control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                       control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        return p
    }
}

struct KineticSlam: View {
    let text: String
    let accentWord: String
    let t: Double
    let start: Double

    var body: some View {
        let p = easeOutExpo(progress(t, from: start, to: start + 0.14))
        let scale = 1.24 - 0.24 * p
        VStack(spacing: 8) {
            Text(text)
                .font(.system(size: 112, weight: .black))
                .tracking(-3.0)
                .foregroundStyle(.white)
            if !accentWord.isEmpty {
                Text(accentWord)
                    .font(.system(size: 112, weight: .black))
                    .tracking(-3.0)
                    .foregroundStyle(LinearGradient(colors: [accentIndigo, accentCyan], startPoint: .leading, endPoint: .trailing))
            }
        }
        .scaleEffect(scale)
        .opacity(p)
    }
}

struct Frame: View {
    let t: Double

    var body: some View {
        // Beat timestamps @ 128 BPM (beat = 0.46875s)
        let b4 = 4 * beat    // 1.875s: Hardware drop
        let b16 = 16 * beat  // 7.500s: Whip-open card drop
        let b32 = 32 * beat  // 15.000s: Closer slam

        let punch = impactPunch(t, at: b4) * impactPunch(t, at: b16) * impactPunch(t, at: b32)
        let flash = max(impactFlash(t, at: b4), max(impactFlash(t, at: b16), impactFlash(t, at: b32)))

        ZStack {
            bgDark
            RadialGradient(colors: [accentIndigo.opacity(0.22 + flash * 0.4), .clear], center: .center, startRadius: 40, endRadius: 900)

            // 1. Rapid-fire Kinetic Type Intro (Beats 0..4 = 0.0 -> 1.875s)
            if t < b4 {
                if t < 1 * beat {
                    KineticSlam(text: "YOUR NOTCH", accentWord: "IS DEAD.", t: t, start: 0)
                } else if t < 2 * beat {
                    KineticSlam(text: "MAKE IT", accentWord: "COUNT.", t: t, start: 1 * beat)
                } else if t < 3 * beat {
                    KineticSlam(text: "4.1 GB LOGS.", accentWord: "0.0% CPU.", t: t, start: 2 * beat)
                } else {
                    KineticSlam(text: "WRITTEN IN", accentWord: "C++20.", t: t, start: 3 * beat)
                }
            }
            // 2. Macro Notch + Explosive Paper-Addition + Whip-Open Card (Beats 4..32 = 1.875 -> 15.00s)
            else if t < b32 {
                let macroRamp = easeOutExpo(progress(t, from: b4, to: 10 * beat))
                let pullBack = easeInOut(progress(t, from: 10 * beat, to: 13.5 * beat))
                let camScale: CGFloat = (2.15 + 0.28 * macroRamp) * (1 - pullBack) + 1.56 * pullBack

                // Paper addition (Beats 5..9 = 2.34s -> 4.22s)
                let deltaIn = easeOutExpo(progress(t, from: 5.5 * beat, to: 6.2 * beat))
                let deltaOut = easeOutExpo(progress(t, from: 8.2 * beat, to: 8.8 * beat))
                let lineP = easeOutExpo(progress(t, from: 6.0 * beat, to: 6.8 * beat))

                // Whip-open card at beat 16 (7.50s), Ranks at beat 24 (11.25s)
                let openness = t >= b16 ? springOut(progress(t, from: b16, to: b16 + 0.42)) : 0.0
                let showRanks = t >= 24 * beat
                let capsuleSlide = easeInOut(progress(t, from: 24 * beat, to: 24.6 * beat))
                let curveP = easeOutExpo(progress(t, from: b16 + 0.25, to: 20 * beat))
                let scrub = easeInOut(progress(t, from: 19 * beat, to: 23.5 * beat))
                let ranksScroll = easeInOut(progress(t, from: 25 * beat, to: 30.5 * beat))

                let notchW: CGFloat = 340 + (480 - 340) * openness
                let notchH: CGFloat = 46 + (266 - 46) * openness
                let shape = FloatingNotchShape(openness: openness, notchSize: CGSize(width: 340, height: 46), topCornerRadius: 6, bottomCornerRadius: 14, cardRadius: 32)

                ZStack(alignment: .top) {
                    shape.fill(cardObsidian)
                    shape.fill(RadialGradient(colors: [accentIndigo.opacity(0.14), .clear], center: .top, startRadius: 10, endRadius: 260))

                    if openness < 0.25 {
                        HStack(spacing: 0) {
                            HStack(spacing: 7) {
                                Circle().fill(accentIndigo).frame(width: 8, height: 8).shadow(color: accentIndigo, radius: 6)
                                Text("Mukund").font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                            }
                            .padding(.leading, 18)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                FlippingDigits(oldText: "12,742,810", newText: "12,744,058", t: t, startTime: 8.3 * beat, fontSize: 16.5)
                                if deltaIn * (1 - deltaOut) > 0.01 {
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text("1,248 +").font(.system(size: 11.5, weight: .bold)).monospacedDigit().foregroundStyle(accentIndigo)
                                        Rectangle().fill(Color.white.opacity(0.4)).frame(width: 52 * lineP, height: 1)
                                    }
                                    .opacity(deltaIn * (1 - deltaOut))
                                }
                            }
                            .padding(.trailing, 18)
                        }
                        .frame(height: 46)
                        .opacity(1 - openness * 4)
                    }

                    if openness > 0.15 {
                        OpenCardContent(showRanks: showRanks, capsuleSlide: capsuleSlide, scrubRatio: scrub, curveProgress: curveP, ranksScroll: ranksScroll)
                            .padding(.top, 42)
                            .opacity(clamp01((openness - 0.15) / 0.5))
                    }

                    FloatingNotchShape(openness: openness, notchSize: CGSize(width: 340, height: 46), topCornerRadius: 6, bottomCornerRadius: 14, cardRadius: 32, cardOnly: true)
                        .stroke(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
                .frame(width: notchW, height: notchH)
                .shadow(color: accentIndigo.opacity(0.25), radius: 34, y: 12)
                .scaleEffect(camScale)

                // Punchy kinetic label underneath
                VStack {
                    Spacer()
                    let subText: String = {
                        if t < 11 * beat { return "LIVE PAPER-ADDITION CARRY" }
                        if t < b16 { return "CLAUDE · ANTIGRAVITY · CODEX" }
                        if t < 24 * beat { return "REAL-TIME CURVE & 5H QUOTA" }
                        return "PRIVACY-FIRST LEADERBOARD"
                    }()
                    Text(subText)
                        .font(.system(size: 26, weight: .bold))
                        .tracking(3.0)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.bottom, 58)
                }
            }
            // 3. Explosive Closer (Beats 32..36 = 15.00 -> 17.275s)
            else {
                let p = easeOutExpo(progress(t, from: b32, to: b32 + 0.35))
                VStack(spacing: 22) {
                    Text("EVERY TOKEN.")
                        .font(.system(size: 108, weight: .black))
                        .tracking(-3.0)
                        .foregroundStyle(.white)
                    Text("IN YOUR NOTCH.")
                        .font(.system(size: 108, weight: .black))
                        .tracking(-3.0)
                        .foregroundStyle(LinearGradient(colors: [accentIndigo, accentCyan], startPoint: .leading, endPoint: .trailing))
                    Text("BORING.NOTCH · C++20 · 100% LOCAL")
                        .font(.system(size: 22, weight: .bold))
                        .tracking(3.5)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.top, 10)
                }
                .scaleEffect(1.12 - 0.12 * p)
                .opacity(p)
            }

            Color.white.opacity(flash)
        }
        .scaleEffect(punch)
        .frame(width: 1920, height: 1080)
        .clipped()
    }
}

@main
struct Render {
    @MainActor static func main() {
        let count = Int(totalLength * fps)
        let out = FileHandle.standardOutput
        for f in 0..<count {
            autoreleasepool {
                let r = ImageRenderer(content: Frame(t: f == 0 ? 18.0 * beat : Double(f) / fps))
                r.scale = 1
                let cg = r.cgImage!
                var bytes = [UInt8](repeating: 0, count: 1920 * 1080 * 4)
                let ctx = CGContext(
                    data: &bytes,
                    width: 1920,
                    height: 1080,
                    bitsPerComponent: 8,
                    bytesPerRow: 1920 * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )!
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1920, height: 1080))
                out.write(Data(bytes))
                if f % 120 == 0 {
                    FileHandle.standardError.write("frame \(f)/\(count)\n".data(using: .utf8)!)
                }
            }
        }
    }
}
