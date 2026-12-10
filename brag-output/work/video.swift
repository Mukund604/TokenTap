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
let fps = 120.0
let totalLength = 44 * beatLength

// Scene starts, each on a beat
let worksStart = 14 * beatLength
let climbStart = 22 * beatLength
let openStart = 28 * beatLength
let musicStart = 34 * beatLength
let askStart = 38 * beatLength
// The opening: the MacBook's lid opens, the screen wakes and the island grows out of the notch,
// then the camera flies in close on the lyric and the heart rate
let lidStart = 0.3
let lidLength = 1.7
let wakeStart = 1.8
let zoomInStart = 4.4
let closeStart = 5.6
let laptopZoom = 0.76

// 0 with the lid shut, 1 when it's fully open
func lidOpen(_ t: Double) -> Double {
    let x = clamp01((t - lidStart) / lidLength)
    return 1 - pow(1 - x, 3)
}

// 0 while the screen is asleep, 1 once it's awake
func wake(_ t: Double) -> Double { ease((t - wakeStart) / 0.7) }
// The Mac's screen, in points
let screenWidth: CGFloat = 1512
let screenHeight: CGFloat = 945

func clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }
func ease(_ v: Double) -> Double { let x = clamp01(v); return x * x * (3 - 2 * x) }
func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
// A spring-like ease with a small overshoot, like the app's open animation
func springOut(_ v: Double) -> Double { let x = clamp01(v); return 1 - exp(-6.5 * x) * cos(7.5 * x) }

// Simulated heart rate for the video
func heartRate(_ t: Double) -> Double {
    if t < climbStart { return 72 + sin(t * 1.2) * 1.2 }
    if t < openStart { return lerp(72, 128, ease((t - climbStart - 0.25) / 3)) }
    if t < musicStart { return lerp(128, 92, ease((t - openStart) / 3.75)) }
    return lerp(92, 78, ease((t - musicStart) / 6))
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
// 1 right on a heartbeat, fading to 0 before the next
func thump(_ t: Double) -> Double { exp(-beats(t).truncatingRemainder(dividingBy: 1) * 7) }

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
        let lyrics: [(start: Double, line: String)] = t < musicStart
            ? [(-1, "♪ synced lyrics"), (4.0, "♪ line by line"), (5.9, "♪ right in the notch"), (7.3, "♪ next to my pulse")]
            : [(musicStart, "♪ synced lyrics"), (musicStart + 1.25, "♪ line by line")]
        let current = lyrics.last(where: { $0.start <= t }) ?? lyrics[0]
        let slide = ease((t - current.start) / 0.3)
        HStack(spacing: 8) {
            Cover().frame(width: 25, height: 25).clipShape(RoundedRectangle(cornerRadius: 4))
            Text("Headliner")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .frame(width: 115, alignment: .leading)
            Color.clear.frame(width: cameraWidth)
            Text(current.line)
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
        let reveal = ease((t - openStart - 0.65) / 2.4)
        var day = sampleDay
        day.minutes = Array(sampleDay.minutes.prefix(max(1, Int(Double(sampleDay.minutes.count) * reveal))))
        let songProgress = 0.38 + (t - openStart) * 0.004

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

func openAmount(_ t: Double) -> Double {
    if t < openStart { return 0 }
    if t < musicStart { return springOut((t - openStart) / 0.85) }
    return 1 - ease((t - musicStart) / 0.32)
}

// 1 while the closed notch shows the song, 0 while it shows the name
func musicAmount(_ t: Double) -> Double {
    if t < worksStart { return 1 }
    if t < musicStart { return 1 - ease((t - worksStart) / 0.4) }
    return 1
}

struct Island: View {
    let t: Double
    var body: some View {
        let openProgress = openAmount(t)
        let musicMix = musicAmount(t)
        let closedWidth: CGFloat = lerp(80 + cameraWidth + 6 + 80 + 28, 185 + 2 * (25 + 115 + 16) + 60, musicMix)
        // When the screen wakes, the island grows out of the camera's notch
        let awake = t < worksStart ? wake(t) : 1
        let grownWidth = lerp(cameraWidth + 8, closedWidth, springOut(awake))
        let width = grownWidth + (860 - grownWidth) * openProgress
        let height = notchHeight + (240 - notchHeight) * openProgress
        let shape = NotchShape(topCornerRadius: 6 + 13 * openProgress, bottomCornerRadius: 14 + 10 * openProgress)
        // Before the music starts the light beats with the heart; after, it takes the cover's color
        let lightColor = t >= openStart ? Color(red: 1, green: 0.62, blue: 0.1) : HeartStyle.color(for: Int(heartRate(t)))
        let lightAmount = t >= openStart ? 1 : (0.35 + 0.65 * thump(t)) * awake

        ZStack(alignment: .top) {
            ZStack {
                if musicMix > 0.01 {
                    MusicClosedContent(t: t).opacity(t < worksStart ? musicMix : ease((t - musicStart - 0.1) / 0.25))
                }
                if musicMix < 0.99 {
                    IdleContent(t: t).opacity(min(1 - musicMix, clamp01(1 - openProgress * 3)))
                }
            }
            .frame(width: width, height: notchHeight)
            .clipped()
            .opacity(ease((awake - 0.4) / 0.6))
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
            if lightAmount > 0.01 {
                NotchLight(shape: shape, color: lightColor, isOpen: openProgress > 0.5)
                    .opacity(lightAmount)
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

// The desktop behind the menu bar: a soft abstract wallpaper and a dock
struct Desktop: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.12, green: 0.08, blue: 0.22), Color(red: 0.35, green: 0.12, blue: 0.3), Color(red: 0.9, green: 0.42, blue: 0.3)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(red: 0.3, green: 0.35, blue: 0.95)).frame(width: 900).blur(radius: 160).offset(x: -480, y: -380)
            Circle().fill(Color(red: 1, green: 0.55, blue: 0.35)).frame(width: 800).blur(radius: 170).offset(x: 520, y: 120)
            HStack(spacing: 10) {
                ForEach(0..<9, id: \.self) { i in
                    let hue = [0.58, 0.02, 0.33, 0.12, 0.75, 0.5, 0.92, 0.08, 0.62][i]
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.98), Color(hue: hue, saturation: 0.8, brightness: 0.7)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 56, height: 56)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.white.opacity(0.18)))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1))
            .padding(.bottom, 8)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

let lidBorder: CGFloat = 22

// The lid's black border around the screen. Nearly shut, the lid shows its aluminum back instead.
struct MacBookLid: View {
    let shut: Double
    var body: some View {
        let lid = RoundedRectangle(cornerRadius: 34, style: .continuous)
        ZStack(alignment: .top) {
            lid
                .fill(Color(white: 0.04))
                .overlay(lid.strokeBorder(Color(white: 0.32), lineWidth: 3))
            lid
                .fill(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.8)], startPoint: .top, endPoint: .bottom))
                .opacity(shut)
        }
        .frame(width: screenWidth + lidBorder * 2, height: screenHeight + lidBorder * 2)
        .offset(y: -lidBorder)
        .frame(width: screenWidth, height: screenHeight, alignment: .top)
    }
}

// The base the lid sits on
struct MacBookBase: View {
    var body: some View {
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.78), Color(white: 0.55), Color(white: 0.32)], startPoint: .top, endPoint: .bottom))
                    .frame(width: screenWidth * 1.18, height: 34)
                UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                    .fill(Color(white: 0.42))
                    .frame(width: 230, height: 12)
            }
            .offset(y: screenHeight + lidBorder)
        }
        .frame(width: screenWidth, height: screenHeight, alignment: .top)
    }
}

struct Caption: View {
    let text: Text
    let start: Double
    let end: Double
    let t: Double
    var size: CGFloat = 76
    var body: some View {
        let appear = ease((t - start - 0.08) / 0.35)
        let leave = ease((end - 0.22 - t) / 0.2)
        text
            .font(.system(size: size, weight: .bold, design: .rounded))
            .kerning(-size * 0.02)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineSpacing(-size * 0.05)
            .opacity(min(appear, leave))
            .offset(y: (1 - appear) * 28)
            .blur(radius: (1 - appear) * 8)
    }
}

// Fades a strap out at both ends so it reads as a band, not a block
let strapFade = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.28), .init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)

// A soft sheen across glass, as if lit from the top left
let glassSheen = LinearGradient(stops: [.init(color: .white.opacity(0.14), location: 0), .init(color: .white.opacity(0.03), location: 0.45), .init(color: .clear, location: 0.46)], startPoint: .topLeading, endPoint: .bottomTrailing)

struct Strap: View {
    let width: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: width * 0.3, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.1), Color(white: 0.2), Color(white: 0.1)], startPoint: .leading, endPoint: .trailing))
            .frame(width: width, height: 340)
            .mask(strapFade)
    }
}

// A watch drawn plainly: metal case, crown, glass, and the live number on its screen
struct WatchDevice: View {
    let t: Double
    var body: some View {
        let bpm = Int(heartRate(t))
        let color = HeartStyle.color(for: bpm)
        let caseShape = RoundedRectangle(cornerRadius: 60, style: .continuous)
        let screenShape = RoundedRectangle(cornerRadius: 46, style: .continuous)
        ZStack {
            Strap(width: 150)
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.75), Color(white: 0.4)], startPoint: .top, endPoint: .bottom))
                .frame(width: 14, height: 46)
                .offset(x: 112, y: -40)
            Capsule()
                .fill(Color(white: 0.45))
                .frame(width: 8, height: 54)
                .offset(x: 110, y: 34)
            caseShape
                .fill(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.3), Color(white: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 222, height: 264)
            screenShape
                .fill(.black)
                .frame(width: 200, height: 242)
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(color)
                        .scaleEffect(1 + 0.18 * thump(t))
                    Text("Heart Rate")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(color)
                }
                Text("\(bpm)")
                    .font(.system(size: 76, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(HeartStyle.numberColor(for: bpm))
                Text("BPM")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                Sweep(t: t, beatCount: 2, lineWidth: 2.5)
                    .frame(width: 150, height: 34)
                    .padding(.top, 4)
            }
            screenShape
                .fill(glassSheen)
                .frame(width: 200, height: 242)
        }
    }
}

// A slim band with a tall display, showing the same live number
struct BandDevice: View {
    let t: Double
    var body: some View {
        let bpm = Int(heartRate(t))
        let color = HeartStyle.color(for: bpm)
        let body = RoundedRectangle(cornerRadius: 50, style: .continuous)
        let screenShape = RoundedRectangle(cornerRadius: 40, style: .continuous)
        ZStack {
            Strap(width: 104)
            body
                .fill(LinearGradient(colors: [Color(white: 0.5), Color(white: 0.24), Color(white: 0.14)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 126, height: 270)
            screenShape
                .fill(.black)
                .frame(width: 106, height: 250)
            VStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(color)
                    .scaleEffect(1 + 0.18 * thump(t))
                    .shadow(color: color.opacity(0.7), radius: 6)
                Text("\(bpm)")
                    .font(.system(size: 50, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(HeartStyle.numberColor(for: bpm))
                Text("BPM")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }
            screenShape
                .fill(glassSheen)
                .frame(width: 106, height: 250)
        }
    }
}

// A glass card holding one device, its name, and its live connection
struct DeviceCard<Device: View>: View {
    let t: Double
    let name: String
    let device: Device
    var body: some View {
        let bpm = Int(heartRate(t))
        let color = HeartStyle.color(for: bpm)
        let card = RoundedRectangle(cornerRadius: 44, style: .continuous)
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 240, height: 240)
                    .blur(radius: 70)
                    .opacity(0.22 + 0.2 * thump(t))
                device
            }
            .frame(height: 330)
            Text(name)
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.top, 22)
            HStack(spacing: 10) {
                Circle().fill(Color(red: 0.3, green: 0.85, blue: 0.45)).frame(width: 10, height: 10)
                Text("Connected")
                Text("·").foregroundStyle(.white.opacity(0.35))
                Text("\(bpm) BPM").monospacedDigit().foregroundStyle(color)
            }
            .font(.system(size: 22, weight: .medium, design: .rounded))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.top, 8)
        }
        .padding(.vertical, 30)
        .frame(width: 460, height: 520)
        .background(card.fill(LinearGradient(colors: [.white.opacity(0.09), .white.opacity(0.025)], startPoint: .top, endPoint: .bottom)))
        .overlay(card.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
    }
}

// One pulse of light running from a device up into the notch, launched on every heartbeat
struct Signal: View {
    let from: CGPoint
    let to: CGPoint
    let t: Double
    var body: some View {
        let color = HeartStyle.color(for: Int(heartRate(t)))
        let control = CGPoint(x: from.x, y: to.y + 40)
        let path = Path { p in p.move(to: from); p.addQuadCurve(to: to, control: control) }
        let head = ease(beats(t).truncatingRemainder(dividingBy: 1) * 1.15)
        ZStack {
            path.stroke(.white.opacity(0.2), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 10]))
            path.trim(from: max(head - 0.25, 0), to: head)
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .shadow(color: color, radius: 8)
                .opacity(head < 1 ? 1 : 0)
        }
    }
}

struct WorksWith: View {
    let t: Double
    let notchBottom: CGFloat
    var body: some View {
        let watchIn = springOut((t - worksStart - 0.7) / 0.8)
        let bandIn = springOut((t - worksStart - 1.0) / 0.8)
        let signalIn = ease((t - worksStart - 1.7) / 0.4)
        let leave = 1 - ease((t - climbStart + 0.35) / 0.35)
        let watchCenter = CGPoint(x: 680, y: 560)
        let bandCenter = CGPoint(x: 1240, y: 560)
        let cardTop: CGFloat = 560 - 260
        ZStack {
            Group {
                Signal(from: CGPoint(x: watchCenter.x, y: cardTop), to: CGPoint(x: 850, y: notchBottom), t: t)
                Signal(from: CGPoint(x: bandCenter.x, y: cardTop), to: CGPoint(x: 1070, y: notchBottom), t: t)
            }
            .opacity(signalIn)
            DeviceCard(t: t, name: "Apple Watch", device: WatchDevice(t: t))
                .scaleEffect(0.9 + 0.1 * watchIn)
                .opacity(clamp01(watchIn * 1.5))
                .offset(y: (1 - watchIn) * 60)
                .position(watchCenter)
            DeviceCard(t: t, name: "Google Fitbit", device: BandDevice(t: t))
                .scaleEffect(0.9 + 0.1 * bandIn)
                .opacity(clamp01(bandIn * 1.5))
                .offset(y: (1 - bandIn) * 60)
                .position(bandCenter)
        }
        .frame(width: 1920, height: 1080)
        .opacity(leave)
    }
}

struct Chip: View {
    let symbol: String
    let label: String
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 30, weight: .semibold))
            Text(label).font(.system(size: 34, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 30)
        .padding(.vertical, 16)
        .background(Capsule().fill(.white.opacity(0.08)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 2))
    }
}

func closedZoom(_ t: Double) -> Double {
    // Zooms move evenly in scale, so a big pull-back doesn't rush at the end
    func glide(_ a: Double, _ b: Double, _ p: Double) -> Double { exp(lerp(log(a), log(b), ease(p))) }
    if t < zoomInStart { return laptopZoom * (1 + 0.03 * ease(t / zoomInStart)) }
    if t < closeStart { return glide(laptopZoom * 1.03, 7.4, (t - zoomInStart) / (closeStart - zoomInStart)) }
    if t < worksStart { return 7.4 - 0.3 * (t - closeStart) / (worksStart - closeStart) }
    if t < climbStart { return glide(7.1, 2.3, (t - worksStart) / 0.9) }
    if t < musicStart { return lerp(2.3, 3, ease((t - climbStart) / 0.7)) }
    return 2.5
}

struct Frame: View {
    let t: Double
    var body: some View {
        let isAsk = t >= askStart
        let bpm = Int(heartRate(t))
        let color = HeartStyle.color(for: bpm)
        let openBlend = t < openStart ? 0 : (t < musicStart ? ease((t - openStart) / 0.6) : 1 - ease((t - musicStart) / 0.32))
        let openingWidth = 379 + (860 - 379) * openAmount(t)
        // Pulls back as the island grows, so it never runs off the frame
        let base = closedZoom(t) + (1.75 - closedZoom(t)) * openBlend
        let zoom = openAmount(t) > 0 ? min(base, 1840 / openingWidth) : base
        // How far the camera sits over the lyric and number on the right of the notch
        let focus = t < worksStart ? ease((t - zoomInStart) / (closeStart - zoomInStart)) : 1 - ease((t - worksStart) / 0.9)
        // 1 when the whole MacBook is in view, 0 when the camera is in close on the notch
        let laptop = t < climbStart ? clamp01((2.0 - zoom) / 0.9) : 0
        // In the opening the menu bar waits until the camera is far enough out that the song doesn't cover it
        let barOpacity = t < worksStart ? clamp01(laptop * 3) * wake(t) : (t < openStart - 0.25 ? 1 : 0)
        let lid = lidOpen(t)
        // The camera rises with the lid as it opens
        let cameraY = (70 - 230 * (1 - lid)) * ease(laptop)
        let islandOpacity = isAsk ? 1 - ease((t - askStart) / 0.35) : 1
        let ghost = ease((t - climbStart - 0.1) / 0.5) * (1 - ease((t - openStart + 0.4) / 0.35))
        let heat = Text("heats up").foregroundColor(color)

        ZStack(alignment: .top) {
            Color(red: 0.045, green: 0.05, blue: 0.075)
            RadialGradient(colors: [color.opacity((0.24 + 0.14 * HeartStyle.intensity(for: bpm) + 0.06 * thump(t)) * (0.35 + 0.65 * wake(t))), .clear], center: .init(x: 0.5, y: 0.08), startRadius: 0, endRadius: 1000)

            if ghost > 0.01 {
                Text("\(bpm)")
                    .font(.system(size: 620, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .kerning(-20)
                    .foregroundStyle(color.opacity(0.1 * ghost))
                    .scaleEffect(1 + 0.012 * thump(t))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: 70)
            }

            // The opening's heartbeat, running under the close-up of the lyric and number
            if t > closeStart - 0.4 && t < worksStart + 0.4 {
                Sweep(t: t, beatCount: 3, lineWidth: 7)
                    .frame(width: 1500, height: 220)
                    .opacity(ease((t - closeStart + 0.4) / 0.5) * (1 - ease((t - worksStart) / 0.4)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: 120)
            }

            if t > worksStart && t < climbStart {
                WorksWith(t: t, notchBottom: notchHeight * zoom + 6)
            }

            ZStack(alignment: .top) {
                MacBookBase().opacity(laptop)
                ZStack(alignment: .top) {
                    MacBookLid(shut: clamp01((0.3 - lid) / 0.12)).opacity(laptop)
                    Desktop().frame(width: screenWidth, height: screenHeight).opacity(laptop * wake(t))
                    MenuBar().opacity(max(barOpacity, 0)).frame(width: laptop > 0 ? screenWidth : 1920 / zoom)
                    Island(t: t).opacity(islandOpacity)
                }
                .frame(width: max(screenWidth, 1920 / zoom), height: screenHeight, alignment: .top)
                .rotation3DEffect(.degrees(-88 * (1 - lid)), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.35)
            }
            .frame(width: max(screenWidth, 1920 / zoom), height: screenHeight, alignment: .top)
            .scaleEffect(zoom, anchor: .top)
            .offset(x: -174 * zoom * focus, y: cameraY)
            .frame(width: 1920, height: 1080, alignment: .top)

            Group {
                                Caption(text: Text("It ") + heat + Text(" when\nmy heart works harder."), start: climbStart, end: openStart, t: t, size: 92)
                Caption(text: Text("Music, lyrics, heartbeat.\nOne island."), start: musicStart, end: askStart, t: t, size: 92)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 140)

            Caption(text: Text("Works with ") + Text("Apple Watch").foregroundColor(color) + Text(" and ") + Text("Google Fitbit").foregroundColor(color) + Text("."), start: worksStart + 1.0, end: climbStart, t: t, size: 64)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 96)

            Caption(text: Text("Live ") + Text("heart rate").foregroundColor(color) + Text(", in the notch."), start: wakeStart + 0.8, end: zoomInStart + 0.4, t: t, size: 72)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 52)

            Caption(text: Text("Today's low, high, and the whole day."), start: openStart + 0.5, end: musicStart, t: t, size: 66)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 200)

            if isAsk {
                let fadeIn = ease((t - askStart - 0.15) / 0.4)
                let chipsIn = ease((t - askStart - 0.9) / 0.4)
                let creditIn = ease((t - askStart - 1.4) / 0.4)
                VStack(spacing: 0) {
                    Sweep(t: t, beatCount: 3, lineWidth: 6)
                        .frame(width: 1100, height: 150)
                        .opacity(fadeIn)
                    Text("Should I open source it?")
                        .font(.system(size: 116, weight: .bold, design: .rounded))
                        .kerning(-2.5)
                        .foregroundStyle(.white)
                        .padding(.top, 30)
                        .opacity(fadeIn)
                        .offset(y: (1 - fadeIn) * 24)
                    HStack(spacing: 22) {
                        Chip(symbol: "applewatch", label: "Apple Watch")
                        Chip(symbol: "heart.fill", label: "Google Fitbit")
                    }
                    .padding(.top, 48)
                    .opacity(chipsIn)
                    .offset(y: (1 - chipsIn) * 20)
                    Text("Built on the open-source Boring Notch")
                        .font(.system(size: 34, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 40)
                        .opacity(creditIn)
                }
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
                    let r = ImageRenderer(content: Frame(t: f == 0 ? 3.9 : Double(f) / fps)); r.scale = 1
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
