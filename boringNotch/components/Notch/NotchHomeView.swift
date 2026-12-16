//
//  NotchHomeView.swift
//  boringNotch
//
//  Obsidian Glass live AI token tracker & leaderboard.
//

import Defaults
import SwiftUI

enum TokenCardMode: String, CaseIterable {
    case usage = "Usage"
    case ranks = "Ranks"
}

private let obsidianSurface = Color(red: 0.043, green: 0.047, blue: 0.063) // #0B0C10
private let obsidianIndigo = Color(red: 0.486, green: 0.549, blue: 1.0)    // #7C8CFF
private let obsidianViolet = Color(red: 0.655, green: 0.545, blue: 0.980)  // #A78BFA
private let obsidianAmber = Color(red: 0.961, green: 0.620, blue: 0.043)   // #F59E0B

struct NotchHomeView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var tokenManager = TokenUsageManager.shared
    @Default(.showActiveTokensOnly) private var showActiveOnly
    @Default(.showTokenDeltaFlash) private var showTokenDeltaFlash
    @Default(.leaderboardSyncEnabled) private var leaderboardSyncEnabled

    @Namespace private var navNamespace
    @State private var mode: TokenCardMode = .usage
    @State private var window: TokenTimeWindow = .day
    @State private var hoveredIndex: Int?

    private var isHighUtilization: Bool {
        tokenManager.fiveHourUtilization >= 0.85
    }

    private var accentColor: Color {
        isHighUtilization ? obsidianAmber : obsidianIndigo
    }

    private var accentSecondary: Color {
        isHighUtilization ? obsidianAmber : obsidianViolet
    }

    private var displayedPoints: [DailyTokenPoint] {
        let all = tokenManager.dailySeries30
        switch window {
        case .day:
            return Array(all.suffix(14))
        case .week:
            return Array(all.suffix(7))
        case .month:
            return all
        }
    }

    private var activePoint: DailyTokenPoint? {
        guard let hoveredIndex,
              displayedPoints.indices.contains(hoveredIndex) else { return nil }
        return displayedPoints[hoveredIndex]
    }

    private func pointValue(_ point: DailyTokenPoint) -> Int {
        showActiveOnly ? point.activeTotal : point.total
    }

    private var headlineTokens: Int {
        if mode == .usage, let activePoint {
            return pointValue(activePoint)
        }
        return tokenManager.total(for: window, activeOnly: showActiveOnly)
    }

    private var headlineDisplayString: String {
        if mode == .usage, activePoint != nil {
            return NumberFormatter.localizedString(from: NSNumber(value: headlineTokens), number: .decimal)
        }
        return TokenUsageManager.formatCompact(headlineTokens)
    }

    private var resetTimeString: String {
        guard let reset = tokenManager.fiveHourResetDate else { return "idle" }
        let remaining = max(0, Int(reset.timeIntervalSinceNow))
        let hours = remaining / 3600
        let mins = (remaining % 3600) / 60
        return hours > 0 ? "\(hours)h \(mins)m" : "\(mins)m"
    }

    private var windowLabel: String {
        switch window {
        case .day: return "1D"
        case .week: return "1W"
        case .month: return "1M"
        }
    }

    var body: some View {
        ZStack {
            obsidianSurface

            RadialGradient(
                colors: [accentColor.opacity(0.08), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 260
            )
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                if mode == .usage {
                    usageContent
                } else {
                    ranksContent
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: max(cardRadius - 2, 16), style: .continuous))
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(TokenCardMode.allCases, id: \.self) { item in
                    let isSelected = mode == item
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            mode = item
                            hoveredIndex = nil
                        }
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(isSelected ? .white.opacity(0.95) : .white.opacity(0.45))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5.5)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.white.opacity(0.11))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
                                        )
                                        .matchedGeometryEffect(id: "modeCapsule", in: navNamespace)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    showActiveOnly.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    if showActiveOnly {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 5, height: 5)
                    }
                    Text(showActiveOnly ? "Active" : "All")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(showActiveOnly ? .white.opacity(0.92) : .white.opacity(0.55))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
            .help(showActiveOnly ? "Showing prompt + output only (excl. cache reads)" : "Showing total tokens incl. cache reads")

            HStack(spacing: 2) {
                ForEach(TokenTimeWindow.allCases, id: \.self) { item in
                    let label = item == .day ? "1D" : item == .week ? "1W" : "1M"
                    let isSelected = window == item
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                            window = item
                            hoveredIndex = nil
                        }
                    } label: {
                        Text(label)
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? .white.opacity(0.95) : .white.opacity(0.45))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.white.opacity(0.11))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .stroke(Color.white.opacity(0.14), lineWidth: 0.5)
                                        )
                                        .matchedGeometryEffect(id: "windowCapsule", in: navNamespace)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.white.opacity(0.05))
            )
        }
    }

    // MARK: - Usage View

    private var usageContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                let delta = showActiveOnly ? tokenManager.lastActiveDelta : tokenManager.lastDelta
                let showPaperAdd = showTokenDeltaFlash && tokenManager.isShowingDeltaFlash && delta > 0 && activePoint == nil

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .trailing, spacing: 2) {
                        FlippingTokenText(
                            value: headlineTokens,
                            fontSize: 34,
                            weight: .semibold,
                            tracking: -0.9,
                            color: .white.opacity(0.96)
                        )

                        if showPaperAdd {
                            VStack(alignment: .trailing, spacing: 3) {
                                HStack(spacing: 4) {
                                    Text(TokenUsageManager.formatCompact(delta))
                                        .font(.system(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                    Text("+")
                                        .font(.system(size: 14, weight: .bold))
                                }
                                .foregroundStyle(accentColor)

                                Rectangle()
                                    .fill(Color.white.opacity(0.28))
                                    .frame(height: 0.75)
                            }
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            ))
                        }
                    }

                    Text(activePoint?.label ?? windowLabel)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))

                    Spacer(minLength: 0)

                    let displayCost = activePoint?.costUSD ?? tokenManager.cost(for: window)
                    Text(TokenUsageManager.formatUSD(displayCost))
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.20, green: 0.83, blue: 0.60))
                }

                HStack(spacing: 6) {
                    let pct = Int((tokenManager.fiveHourUtilization * 100).rounded())
                    let clampedUtil = min(max(tokenManager.fiveHourUtilization, 0), 1)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 24, height: 3.5)
                        Capsule()
                            .fill(accentColor)
                            .frame(width: clampedUtil > 0 ? max(3.5, 24 * clampedUtil) : 0, height: 3.5)
                    }

                    Text("5h \(pct)%")
                        .foregroundStyle(.white.opacity(0.75))
                    Text("· resets \(resetTimeString)")
                        .foregroundStyle(.white.opacity(0.48))
                    let sourceText = tokenManager.detectedModelName.isEmpty
                        ? tokenManager.activeSourceLabel
                        : tokenManager.detectedModelName
                    Text("· \(sourceText)")
                        .foregroundStyle(.white.opacity(0.40))
                        .lineLimit(1)
                }
                .font(.system(size: 12.5))
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            Spacer(minLength: 6)

            ObsidianChartView(
                values: displayedPoints.map(pointValue),
                accent: accentColor,
                accentSecondary: accentSecondary,
                hoveredIndex: $hoveredIndex
            )
            .frame(height: 88)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
    }

    // MARK: - Ranks View

    private var ranksContent: some View {
        let ranked = Array(tokenManager.leaderboard(for: window, activeOnly: showActiveOnly).enumerated())
        let maxCount = max(ranked.map { tokens(for: $0.element, in: window) }.max() ?? 1, 1)

        return VStack(spacing: 0) {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 3) {
                    ForEach(ranked, id: \.element.id) { idx, entry in
                        let count = tokens(for: entry, in: window)
                        let shareRatio = min(max(CGFloat(count) / CGFloat(maxCount), 0), 1)

                        HStack(spacing: 10) {
                            Text(String(format: "%02d", idx + 1))
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(entry.isYou ? accentColor : .white.opacity(0.38))
                                .frame(width: 24, alignment: .leading)

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(entry.handle)
                                        .font(.system(size: 12.5, weight: entry.isYou ? .semibold : .medium))
                                        .foregroundStyle(.white.opacity(0.94))
                                        .lineLimit(1)
                                    if entry.isYou {
                                        Text("YOU")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(accentColor)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(
                                                Capsule()
                                                    .fill(accentColor.opacity(0.16))
                                            )
                                    }
                                }
                                Text("\(entry.streakDays)d · \(entry.primaryModel)")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.45))
                                    .lineLimit(1)
                            }

                            Spacer()

                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.07))
                                    .frame(width: 36, height: 3.5)
                                Capsule()
                                    .fill(accentColor.opacity(0.72))
                                    .frame(width: shareRatio > 0 ? max(4, 36 * shareRatio) : 0, height: 3.5)
                            }

                            Text(TokenUsageManager.formatCompact(count))
                                .font(.system(size: 12, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.94))
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.white.opacity(0.06))
                                )
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(entry.isYou ? Color.white.opacity(0.05) : .clear)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(entry.isYou ? accentColor.opacity(0.32) : .clear, lineWidth: 0.5)
                                )
                        )
                    }
                }
            }

            if !leaderboardSyncEnabled || ranked.count <= 1 {
                Text(leaderboardSyncEnabled
                     ? "Syncing live rankings…"
                     : "Local-only mode · Enable Leaderboard Sync in Settings (⌘,) to rank with others.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.42))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func tokens(for entry: TokenLeaderboardEntry, in window: TokenTimeWindow) -> Int {
        switch window {
        case .day: return showActiveOnly ? entry.todayActiveTokens : entry.todayTokens
        case .week: return showActiveOnly ? entry.weekActiveTokens : entry.weekTokens
        case .month: return showActiveOnly ? entry.monthActiveTokens : entry.monthTokens
        }
    }
}

// MARK: - Obsidian Glass Catmull-Rom Chart

struct ObsidianChartView: View {
    let values: [Int]
    let accent: Color
    let accentSecondary: Color
    @Binding var hoveredIndex: Int?

    var body: some View {
        GeometryReader { geo in
            let coords = normalizedPoints(in: geo.size)
            ZStack {
                if coords.count >= 2 {
                    // 2 subtle 0.5px horizontal guide lines
                    let guideYs = [geo.size.height * 0.32, geo.size.height * 0.68]
                    ForEach(guideYs.indices, id: \.self) { i in
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: guideYs[i]))
                            p.addLine(to: CGPoint(x: geo.size.width, y: guideYs[i]))
                        }
                        .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
                    }

                    let curve = catmullRomPath(for: coords, height: geo.size.height)

                    // Soft vertical area fill
                    areaPath(curve: curve, coords: coords, height: geo.size.height)
                        .fill(
                            LinearGradient(
                                colors: [accent.opacity(0.18), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                    // Smooth gradient stroke
                    curve
                        .stroke(
                            LinearGradient(
                                colors: [accent, accentSecondary],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round)
                        )

                    if let hoveredIndex, coords.indices.contains(hoveredIndex) {
                        let pt = coords[hoveredIndex]
                        Path { p in
                            p.move(to: CGPoint(x: pt.x, y: 2))
                            p.addLine(to: CGPoint(x: pt.x, y: geo.size.height - 2))
                        }
                        .stroke(Color.white.opacity(0.24), lineWidth: 0.75)

                        ZStack {
                            Circle()
                                .fill(accent.opacity(0.25))
                                .frame(width: 14, height: 14)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 6, height: 6)
                        }
                        .position(pt)
                    } else if let last = coords.last {
                        ZStack {
                            Circle()
                                .fill(accent.opacity(0.25))
                                .frame(width: 14, height: 14)
                            Circle()
                                .fill(Color.white)
                                .frame(width: 6, height: 6)
                        }
                        .position(last)
                    }
                } else {
                    Text("Waiting for local Claude, Antigravity, or Codex logs…")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.35))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    guard coords.count > 1, geo.size.width > 0 else { return }
                    let ratio = min(max(location.x / geo.size.width, 0), 1)
                    let idx = Int((ratio * CGFloat(coords.count - 1)).rounded())
                    if hoveredIndex != idx {
                        hoveredIndex = idx
                    }
                case .ended:
                    hoveredIndex = nil
                }
            }
        }
    }

    private func normalizedPoints(in size: CGSize) -> [CGPoint] {
        guard !values.isEmpty else { return [] }
        let maxVal = max(values.max() ?? 1, 1)
        let topPad: CGFloat = 10
        let bottomPad: CGFloat = 8
        let usableH = max(size.height - topPad - bottomPad, 1)
        let count = values.count
        return values.enumerated().map { idx, val in
            let x = count == 1 ? size.width / 2 : size.width * CGFloat(idx) / CGFloat(count - 1)
            let yRatio = CGFloat(max(val, 0)) / CGFloat(maxVal)
            let y = topPad + usableH * (1 - yRatio)
            return CGPoint(x: x, y: y)
        }
    }

    private func catmullRomPath(for pts: [CGPoint], height: CGFloat) -> Path {
        var path = Path()
        guard pts.count >= 2 else { return path }
        path.move(to: pts[0])

        let minY: CGFloat = 4
        let maxY: CGFloat = max(height - 4, minY)

        for i in 0 ..< (pts.count - 1) {
            let p0 = i > 0 ? pts[i - 1] : pts[0]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = i + 2 < pts.count ? pts[i + 2] : pts[pts.count - 1]

            let cp1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6.0,
                y: min(max(p1.y + (p2.y - p0.y) / 6.0, minY), maxY)
            )
            let cp2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6.0,
                y: min(max(p2.y - (p3.y - p1.y) / 6.0, minY), maxY)
            )

            path.addCurve(to: p2, control1: cp1, control2: cp2)
        }
        return path
    }

    private func areaPath(curve: Path, coords: [CGPoint], height: CGFloat) -> Path {
        var area = curve
        guard let first = coords.first, let last = coords.last else { return area }
        area.addLine(to: CGPoint(x: last.x, y: height))
        area.addLine(to: CGPoint(x: first.x, y: height))
        area.closeSubpath()
        return area
    }
}

// MARK: - Flipping Digit Odometer (Right-to-Left Carry)

struct FlippingTokenText: View {
    let value: Int
    let fontSize: CGFloat
    let weight: Font.Weight
    var tracking: CGFloat = 0
    var color: Color = .white.opacity(0.95)

    var body: some View {
        let formatted = TokenUsageManager.formatCompact(value)
        let chars = Array(formatted)
        HStack(spacing: 0) {
            ForEach(Array(chars.enumerated()), id: \.offset) { idx, ch in
                let colFromRight = chars.count - 1 - idx
                if ch.isNumber {
                    ZStack {
                        Text(String(ch))
                            .font(.system(size: fontSize, weight: weight))
                            .tracking(tracking)
                            .monospacedDigit()
                            .foregroundStyle(color)
                            .id("col-\(colFromRight)-\(ch)")
                            .transition(.asymmetric(
                                insertion: .move(edge: .bottom).combined(with: .opacity),
                                removal: .move(edge: .top).combined(with: .opacity)
                            ))
                    }
                    .clipped()
                    .animation(
                        .spring(response: 0.34, dampingFraction: 0.78)
                            .delay(Double(min(colFromRight, 10)) * 0.016),
                        value: formatted
                    )
                } else {
                    Text(String(ch))
                        .font(.system(size: fontSize, weight: weight))
                        .tracking(tracking)
                        .foregroundStyle(color.opacity(0.85))
                }
            }
        }
    }
}
