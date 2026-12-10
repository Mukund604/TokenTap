import SwiftUI
import AppKit
struct NotchShape: Shape {
    private var topCornerRadius: CGFloat
    private var bottomCornerRadius: CGFloat

    init(
        topCornerRadius: CGFloat? = nil,
        bottomCornerRadius: CGFloat? = nil
    ) {
        self.topCornerRadius = topCornerRadius ?? 6
        self.bottomCornerRadius = bottomCornerRadius ?? 14
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get {
            .init(
                topCornerRadius,
                bottomCornerRadius
            )
        }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()

        path.move(
            to: CGPoint(
                x: rect.minX,
                y: rect.minY
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.minY + topCornerRadius
            ),
            control: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.minY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.maxY - bottomCornerRadius
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.minX + topCornerRadius + bottomCornerRadius,
                y: rect.maxY
            ),
            control: CGPoint(
                x: rect.minX + topCornerRadius,
                y: rect.maxY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.maxX - topCornerRadius - bottomCornerRadius,
                y: rect.maxY
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.maxY - bottomCornerRadius
            ),
            control: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.maxY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.minY + topCornerRadius
            )
        )

        path.addQuadCurve(
            to: CGPoint(
                x: rect.maxX,
                y: rect.minY
            ),
            control: CGPoint(
                x: rect.maxX - topCornerRadius,
                y: rect.minY
            )
        )

        path.addLine(
            to: CGPoint(
                x: rect.minX,
                y: rect.minY
            )
        )

        return path
    }
}


// How the heart looks at a given pulse: cool and calm when resting, heating up
// through rose and orange to an urgent red as the rate climbs
enum HeartStyle {
    private static let stops: [(bpm: Double, red: Double, green: Double, blue: Double)] = [
        (55, 0.30, 0.70, 1.00),
        (72, 1.00, 0.38, 0.55),
        (100, 1.00, 0.55, 0.12),
        (125, 1.00, 0.10, 0.10)
    ]

    static func color(for bpm: Int) -> Color {
        let rate = Double(bpm)
        guard let first = stops.first, let last = stops.last else { return .red }
        if rate <= first.bpm { return Color(red: first.red, green: first.green, blue: first.blue) }
        if rate >= last.bpm { return Color(red: last.red, green: last.green, blue: last.blue) }
        for (low, high) in zip(stops, stops.dropFirst()) where rate <= high.bpm {
            let mix = (rate - low.bpm) / (high.bpm - low.bpm)
            return Color(
                red: low.red + (high.red - low.red) * mix,
                green: low.green + (high.green - low.green) * mix,
                blue: low.blue + (high.blue - low.blue) * mix
            )
        }
        return .red
    }

    // The number stays white until the heart is really working, then turns red
    static func numberColor(for bpm: Int) -> Color {
        bpm >= 100 ? Color(red: 1, green: 0.16, blue: 0.16) : .white
    }

    // 0 when resting, 1 when racing
    static func intensity(for bpm: Int) -> Double {
        min(max((Double(bpm) - 60) / 70, 0), 1)
    }

    // The height of a heart monitor trace partway through a beat. The Air only sends a
    // rate, so this is the classic shape timed to that rate, not a real heart signal.
    static func trace(at beat: Double) -> Double {
        func bump(_ center: Double, _ width: Double) -> Double {
            exp(-pow((beat - center) / width, 2))
        }
        return 0.2 * bump(0.08, 0.03) - 0.22 * bump(0.15, 0.016) + bump(0.2, 0.024)
            - 0.42 * bump(0.255, 0.02) + 0.3 * bump(0.42, 0.05)
    }
}


struct NotchLight: View {
    let shape: NotchShape
    let color: Color
    let isOpen: Bool

    var body: some View {
        // A blurred copy of the notch, shifted down, is equally bright along the whole
        // bottom edge and follows the rounded corners
        shape
            .fill(color)
            .scaleEffect(x: 0.97, y: 1, anchor: .top)
            .offset(y: isOpen ? 11 : 9)
            .blur(radius: isOpen ? 14 : 12)
            .opacity(0.6)
            .saturation(1.2)
            .animation(.easeInOut(duration: 0.8), value: color)
            .allowsHitTesting(false)
    }
}


// One minute of heart rate readings
struct HeartMinute: Codable, Equatable {
    let minute: Int
    var low: Int
    var high: Int
    var total: Int
    var count: Int

    var average: Double { Double(total) / Double(max(count, 1)) }
}

// Today's heart rate, rolled up by the minute. It's kept in this app's own settings on
// this Mac and replaced at midnight, so no history builds up.
struct HeartDay: Codable, Equatable {
    var day: String
    var minutes: [HeartMinute] = []

    static func dayKey(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    static func minuteOfDay(for date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    init(day: String) {
        self.day = day
    }

    var low: Int? { minutes.map(\.low).min() }
    var high: Int? { minutes.map(\.high).max() }

    func isToday(_ date: Date = Date()) -> Bool {
        day == HeartDay.dayKey(for: date)
    }

    // Returns true when this reading started a new minute
    @discardableResult
    mutating func add(_ bpm: Int, at date: Date) -> Bool {
        let today = HeartDay.dayKey(for: date)
        if day != today {
            day = today
            minutes = []
        }

        let minute = HeartDay.minuteOfDay(for: date)
        if let last = minutes.indices.last, minutes[last].minute == minute {
            minutes[last].low = min(minutes[last].low, bpm)
            minutes[last].high = max(minutes[last].high, bpm)
            minutes[last].total += bpm
            minutes[last].count += 1
            return false
        }

        minutes.append(HeartMinute(minute: minute, low: bpm, high: bpm, total: bpm, count: 1))
        return true
    }
}

struct HeartStoryGraph: View {
    let heartDay: HeartDay
    let endMinute: Int

    // Gaps longer than this are times the Air wasn't connected, so the line breaks there
    private let longestJoinedGap = 5

    var body: some View {
        Canvas { context, size in
            guard let first = heartDay.minutes.first, let low = heartDay.low, let high = heartDay.high else { return }

            let start = Double(first.minute)
            let span = max(Double(endMinute) - start, 60)
            let middle = Double(low + high) / 2
            let range = max(Double(high - low) + 10, 30)

            func point(minute: Int, bpm: Double) -> CGPoint {
                CGPoint(
                    x: (Double(minute) - start) / span * size.width,
                    y: (0.5 - (bpm - middle) / range) * size.height
                )
            }

            var line = Path()
            var previous: HeartMinute?
            for entry in heartDay.minutes {
                let location = point(minute: entry.minute, bpm: entry.average)
                if let previous, entry.minute - previous.minute <= longestJoinedGap {
                    line.addLine(to: location)
                } else {
                    line.move(to: location)
                    // A lone reading would otherwise draw nothing
                    line.addLine(to: location)
                }
                previous = entry
            }

            // The line's color follows the same scale as the heart rate everywhere else
            let stops = stride(from: 0.0, through: 1.0, by: 0.2).map { position -> Gradient.Stop in
                let bpm = middle + (0.5 - position) * range
                return Gradient.Stop(color: HeartStyle.color(for: Int(bpm)), location: position)
            }
            context.stroke(
                line,
                with: .linearGradient(
                    Gradient(stops: stops),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                ),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            )

            if let last = heartDay.minutes.last {
                let location = point(minute: last.minute, bpm: last.average)
                context.fill(
                    Path(ellipseIn: CGRect(x: location.x - 3, y: location.y - 3, width: 6, height: 6)),
                    with: .color(HeartStyle.color(for: Int(last.average)))
                )
            }
        }
    }
}

struct HeartStoryView: View {
    let heartDay: HeartDay

    private func reading(_ label: String, _ value: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            Text(value.map(String.init) ?? "–")
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(value.map { HeartStyle.numberColor(for: $0) } ?? .white)
        }
    }

    private func timeLabel(_ minute: Int) -> String {
        var parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        parts.hour = minute / 60
        parts.minute = minute % 60
        guard let date = Calendar.current.date(from: parts) else { return "" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's heart")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            HStack(spacing: 20) {
                reading("Low", heartDay.low)
                reading("High", heartDay.high)
            }
            HeartStoryGraph(heartDay: heartDay, endMinute: HeartDay.minuteOfDay(for: Date()))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let first = heartDay.minutes.first {
                Text("Since \(timeLabel(first.minute))")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.06))
        }
    }
}

let beatLength = 0.625
let fps = 30.0
let totalLength = 34 * beatLength

func clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }
func ease(_ v: Double) -> Double { let x = clamp01(v); return x * x * (3 - 2 * x) }
func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
// A spring-like ease with a small overshoot, like the app's open animation
func springOut(_ v: Double) -> Double { let x = clamp01(v); return 1 - exp(-6.5 * x) * cos(7.5 * x) }

// Simulated heart rate for the video
func heartRate(_ t: Double) -> Double {
    if t < 7.5 { return 72 + sin(t * 1.2) * 1.2 }
    if t < 11.25 { return lerp(72, 128, ease((t - 7.75) / 3)) }
    if t < 15 { return lerp(128, 92, ease((t - 11.25) / 3.75)) }
    return lerp(92, 78, ease((t - 15) / 6))
}

// The sweep's position is the running total of beats, so it never jumps as the rate changes
let beatTable: [Double] = {
    var total = 0.0
    var table = [0.0]
    for frame in 0...Int(totalLength * fps) + 2 {
        total += heartRate(Double(frame) / fps) / 60 / fps
        table.append(total)
    }
    return table
}()
func beats(_ t: Double) -> Double { beatTable[min(max(Int(t * fps), 0), beatTable.count - 1)] }

struct TraceShape: Shape {
    let beatCount: Int
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let baseline = rect.height * 0.66
        let spike = rect.height * 0.58
        var x: CGFloat = 0
        while x <= rect.width {
            let beat = (Double(x / rect.width) * Double(beatCount)).truncatingRemainder(dividingBy: 1)
            let point = CGPoint(x: x, y: baseline - HeartStyle.trace(at: beat) * spike)
            if x == 0 { path.move(to: point) } else { path.addLine(to: point) }
            x += 0.5
        }
        return path
    }
}

struct Sweep: View {
    let t: Double
    let beatCount: Int
    var lineWidth: CGFloat = 2
    var body: some View {
        let color = HeartStyle.color(for: Int(heartRate(t)))
        let progress = (beats(t) / Double(beatCount)).truncatingRemainder(dividingBy: 1) * 1.22
        ZStack {
            TraceShape(beatCount: beatCount).stroke(.white.opacity(0.18), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            TraceShape(beatCount: beatCount)
                .trim(from: max(progress - 0.22, 0), to: min(progress, 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth * 1.1, lineCap: .round, lineJoin: .round))
                .shadow(color: color.opacity(0.9), radius: lineWidth * 1.5)
        }
    }
}

struct Number: View {
    let t: Double
    var size: CGFloat = 14
    var body: some View {
        let bpm = Int(heartRate(t))
        Text("\(bpm)")
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(HeartStyle.numberColor(for: bpm))
            .fixedSize()
    }
}

let coverImage = NSImage(contentsOfFile: "cover.jpg")!

struct Cover: View {
    var body: some View {
        GeometryReader { geo in
            Image(nsImage: coverImage)
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
        }
    }
}

let notchHeight: CGFloat = 37
let cameraWidth: CGFloat = 185

struct IdleContent: View {
    let t: Double
    var body: some View {
        HStack(spacing: 0) {
            Text("Mukund")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 80)
            Color.clear.frame(width: cameraWidth + 6)
            HStack(spacing: 4) {
                Sweep(t: t, beatCount: 1).frame(width: 44, height: 22)
                Number(t: t)
            }
            .frame(width: 80)
        }
        .frame(height: notchHeight)
    }
}

struct MusicClosedContent: View {
    let t: Double
    var body: some View {
        let lyrics = ["♪ synced lyrics", "♪ line by line"]
        let index = t < 16.25 ? 0 : 1
        let local = t < 16.25 ? t - 15 : t - 16.25
        let slide = ease(local / 0.3)
        HStack(spacing: 8) {
            Cover().frame(width: 25, height: 25).clipShape(RoundedRectangle(cornerRadius: 4))
            Text("Headliner")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .frame(width: 115, alignment: .leading)
            Color.clear.frame(width: cameraWidth)
            Text(lyrics[index])
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
                .opacity(slide)
                .offset(y: (1 - slide) * 12)
                .frame(width: 135)
            Number(t: t).frame(width: 25)
        }
        .frame(height: notchHeight)
    }
}

let sampleDay: HeartDay = {
    var day = HeartDay(day: HeartDay.dayKey(for: Date()))
    for i in 0..<600 where i % 3 == 0 {
        let minute = 540 + i
        var bpm = 70 + 7 * sin(Double(i) / 19) + 3 * sin(Double(i) / 5)
        bpm += 62 * exp(-pow((Double(i) - 240) / 28, 2))
        bpm += 22 * exp(-pow((Double(i) - 470) / 16, 2))
        let v = Int(bpm)
        day.minutes.append(HeartMinute(minute: minute, low: v - 1, high: v + 1, total: v, count: 1))
    }
    return day
}()

struct OpenContent: View {
    let t: Double
    var body: some View {
        let reveal = ease((t - 11.9) / 2.4)
        var day = sampleDay
        day.minutes = Array(sampleDay.minutes.prefix(max(1, Int(Double(sampleDay.minutes.count) * reveal))))
        let songProgress = 0.38 + (t - 11.25) * 0.004

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(["Home", "Lyrics", "Shelf"], id: \.self) { tab in
                    Text(tab)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(tab == "Home" ? .white : .gray)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(tab == "Home" ? Color.white.opacity(0.14) : .clear))
                }
                Spacer()
                Image(systemName: "gearshape").foregroundStyle(.white).font(.system(size: 14))
            }
            .frame(height: 30)
            HStack(spacing: 15) {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(red: 0.17, green: 0.1, blue: 0.03))
                    Cover()
                        .frame(width: 240)
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Headliner").font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                        Text("Navaan Sandhu & Haakam").font(.system(size: 17, design: .rounded)).foregroundStyle(Color(red: 1, green: 0.74, blue: 0.3))
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.15))
                                Capsule().fill(Color(red: 1, green: 0.68, blue: 0.16)).frame(width: geo.size.width * songProgress)
                            }
                        }
                        .frame(height: 4)
                        .padding(.top, 10)
                        HStack(spacing: 22) {
                            Image(systemName: "backward.fill").font(.system(size: 17))
                            ZStack {
                                Circle().fill(.white).frame(width: 38, height: 38)
                                Image(systemName: "pause.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(.black)
                            }
                            Image(systemName: "forward.fill").font(.system(size: 17))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                    }
                    .padding(.leading, 190)
                    .padding(.trailing, 14)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                HeartStoryView(heartDay: day).frame(width: 210)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .frame(width: 860, height: 240, alignment: .top)
    }
}

struct Island: View {
    let t: Double
    var body: some View {
        let openProgress = t < 11.25 || t >= 15 ? (t >= 15 ? 1 - ease((t - 15) / 0.32) : 0) : springOut((t - 11.25) / 0.85)
        let isMusic = t >= 15
        let closedWidth: CGFloat = isMusic ? 185 + 2 * (25 + 115 + 16) + 60 : 80 + cameraWidth + 6 + 80 + 28
        let width = closedWidth + (860 - closedWidth) * openProgress
        let height = notchHeight + (240 - notchHeight) * openProgress
        let shape = NotchShape(topCornerRadius: 6 + 13 * openProgress, bottomCornerRadius: 14 + 10 * openProgress)
        let tintedLight = t >= 11.25

        ZStack(alignment: .top) {
            Group {
                if isMusic {
                    MusicClosedContent(t: t).opacity(ease((t - 15.1) / 0.25))
                } else {
                    IdleContent(t: t).opacity(clamp01(1 - openProgress * 3))
                }
            }
            .frame(width: width, height: notchHeight)
            if openProgress > 0.02 {
                OpenContent(t: t)
                    .opacity(clamp01((openProgress - 0.45) / 0.5))
                    .scaleEffect(0.9 + 0.1 * openProgress, anchor: .top)
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .background(.black)
        .clipShape(shape)
        .background {
            if tintedLight {
                NotchLight(shape: shape, color: Color(red: 1, green: 0.62, blue: 0.1), isOpen: openProgress > 0.5)
            }
        }
    }
}

struct MenuBar: View {
    var body: some View {
        HStack(spacing: 16) {
            Text("Music").fontWeight(.bold)
            Text("File")
            Text("Edit")
            Spacer()
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("18:42")
        }
        .font(.system(size: 13))
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 14)
        .frame(height: notchHeight)
        .background(.white.opacity(0.09))
    }
}

struct Caption: View {
    let text: String
    let start: Double
    let end: Double
    let t: Double
    var size: CGFloat = 76
    var body: some View {
        let appear = ease((t - start - 0.08) / 0.35)
        let leave = ease((end - 0.22 - t) / 0.2)
        Text(text)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .opacity(min(appear, leave))
            .offset(y: (1 - appear) * 28)
    }
}

struct Frame: View {
    let t: Double
    var body: some View {
        let isAsk = t >= 17.5
        let color = HeartStyle.color(for: Int(heartRate(t)))
        let openBlend = t < 11.25 ? 0 : (t < 15 ? ease((t - 11.25) / 0.6) : 1 - ease((t - 15) / 0.32))
        let closedZoom = t < 15 ? 3.0 : 2.5
        let openAmount = t < 11.25 || t >= 15 ? 0 : springOut((t - 11.25) / 0.85)
        let openingWidth = 379 + (860 - 379) * openAmount
        // Pulls back as the island grows, so it never runs off the frame
        let zoom = min(
            (closedZoom + (1.75 - closedZoom) * openBlend) * (t < 3.75 ? 1.2 - 0.2 * ease(t / 3.75) : 1),
            1840 / openingWidth
        )
        let barOpacity = t < 3.75 ? ease((t - 3.0) / 0.7) : (t < 11.0 ? 1 : 0)
        let islandOpacity = isAsk ? 1 - ease((t - 17.5) / 0.35) : 1

        ZStack(alignment: .top) {
            Color(red: 0.045, green: 0.05, blue: 0.075)
            RadialGradient(colors: [color.opacity(0.26 + 0.12 * HeartStyle.intensity(for: Int(heartRate(t)))), .clear], center: .init(x: 0.5, y: 0.1), startRadius: 0, endRadius: 980)

            ZStack(alignment: .top) {
                MenuBar().opacity(max(barOpacity, 0)).frame(width: 1920 / zoom)
                Island(t: t).opacity(islandOpacity)
            }
            .frame(width: 1920 / zoom, alignment: .top)
            .scaleEffect(zoom, anchor: .top)
            .frame(width: 1920, height: 1080, alignment: .top)

            Group {
                Caption(text: "My notch has a pulse.", start: 0.3, end: 3.75, t: t, size: 104)
                Caption(text: "Live heart rate from\nmy Fitbit Air.", start: 3.75, end: 7.5, t: t, size: 88)
                Caption(text: "It turns red when\nmy heart works harder.", start: 7.5, end: 11.25, t: t, size: 88)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 140)

            Caption(text: "Today's low, high, and the whole day.", start: 11.75, end: 15, t: t, size: 66)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 200)

            Caption(text: "Music, lyrics, heartbeat.\nOne island.", start: 15, end: 17.5, t: t, size: 88)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 140)

            if isAsk {
                let fadeIn = ease((t - 17.65) / 0.4)
                VStack(spacing: 36) {
                    Sweep(t: t, beatCount: 3, lineWidth: 6)
                        .frame(width: 1100, height: 150)
                    Text("Should I open source it?")
                        .font(.system(size: 112, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Built on the open-source Boring Notch")
                        .font(.system(size: 40, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .opacity(fadeIn)
                .offset(y: (1 - fadeIn) * 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 1920, height: 1080)
        .clipped()
    }
}

@main struct Render {
    @MainActor static func main() {
        let args = CommandLine.arguments
        if args[1] == "still" {
            let scale = Double(args[2])!
            for item in args[3...] {
                let t = Double(item)!
                let r = ImageRenderer(content: Frame(t: t)); r.scale = scale
                let rep = NSBitmapImageRep(cgImage: r.cgImage!)
                try! rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])!.write(to: URL(fileURLWithPath: "\(args[0]).still-\(item).jpg"))
            }
        } else {
            let count = Int(totalLength * fps)
            let out = FileHandle.standardOutput
            for f in 0..<count {
                autoreleasepool {
                    // The poster replaces frame 0 so every platform's thumbnail shows it
                    let r = ImageRenderer(content: Frame(t: f == 0 ? 14.2 : Double(f) / fps)); r.scale = 1
                    let cg = r.cgImage!
                    var bytes = [UInt8](repeating: 0, count: 1920 * 1080 * 4)
                    let ctx = CGContext(data: &bytes, width: 1920, height: 1080, bitsPerComponent: 8, bytesPerRow: 1920 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1920, height: 1080))
                    out.write(Data(bytes))
                    if f % 60 == 0 { FileHandle.standardError.write("frame \(f)/\(count)\n".data(using: .utf8)!) }
                }
            }
        }
    }
}
