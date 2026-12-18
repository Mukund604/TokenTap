//
//  NotchHomeView.swift
//  boringNotch
//
//  Obsidian Glass live AI token tracker & leaderboard.
//

import AppKit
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
    @Default(.leaderboardHandle) private var leaderboardHandle

    @Namespace private var navNamespace
    @State private var mode: TokenCardMode = .usage
    @State private var window: TokenTimeWindow = .day
    @State private var hoveredIndex: Int?
    @State private var copiedShareCard: Bool = false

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
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                } else {
                    ranksContent
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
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

            Button {
                copyShareCardToClipboard()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: copiedShareCard ? "checkmark" : "square.and.arrow.up")
                        .font(.system(size: 11.5, weight: .semibold))
                    if copiedShareCard {
                        Text("Copied")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                }
                .foregroundStyle(copiedShareCard ? Color(red: 0.20, green: 0.83, blue: 0.60) : .white.opacity(0.65))
                .padding(.horizontal, copiedShareCard ? 8 : 0)
                .frame(minWidth: 26, minHeight: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(copiedShareCard ? Color(red: 0.20, green: 0.83, blue: 0.60).opacity(0.14) : Color.white.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
            .help("Copy stats card PNG to clipboard")
        }
    }

    // MARK: - Usage View

    private var usageContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                let delta = showActiveOnly ? tokenManager.lastActiveDelta : tokenManager.lastDelta
                let showPaperAdd = showTokenDeltaFlash && tokenManager.isShowingDeltaFlash && delta > 0 && activePoint == nil

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    FlippingTokenText(
                        value: headlineTokens,
                        fontSize: 34,
                        weight: .semibold,
                        tracking: -0.9,
                        color: tokenManager.isCommitGlowActive
                            ? Color(red: 0.76, green: 0.98, blue: 0.88)
                            : .white.opacity(0.96)
                    )
                    .scaleEffect(tokenManager.isCommitGlowActive ? 1.12 : 1.0, anchor: .leading)
                    .offset(x: tokenManager.isCommitGlowActive ? 18 : 0)
                    .shadow(
                        color: tokenManager.isCommitGlowActive
                            ? Color(red: 0.24, green: 0.90, blue: 0.64).opacity(0.65)
                            : .clear,
                        radius: 14
                    )
                    .animation(.spring(response: 0.38, dampingFraction: 0.26), value: tokenManager.isCommitGlowActive)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        tokenManager.triggerAdditionPreview()
                    }
                    .help("Click to preview token addition")

                    Text(activePoint?.label ?? windowLabel)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))

                    if showPaperAdd {
                        Text("+\(TokenUsageManager.formatCompact(delta))")
                            .font(.system(size: 12.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(Color(red: 0.24, green: 0.86, blue: 0.60))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule()
                                    .fill(Color(red: 0.20, green: 0.83, blue: 0.60).opacity(0.12))
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(Color(red: 0.20, green: 0.83, blue: 0.60).opacity(0.26), lineWidth: 0.5)
                                    )
                            )
                            .transition(.asymmetric(
                                insertion: .offset(y: 8).combined(with: .opacity),
                                removal: .offset(y: -10).combined(with: .opacity).combined(with: .scale(scale: 0.92))
                            ))
                    }

                    Spacer(minLength: 0)

                    let displayCost = activePoint?.costUSD ?? tokenManager.cost(for: window)
                    Text(TokenUsageManager.formatUSD(displayCost))
                        .font(.system(size: 15, weight: .semibold, design: .serif))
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
        VStack(spacing: 10) {
            Spacer(minLength: 0)

            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.14))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Circle()
                            .stroke(accentColor.opacity(0.32), lineWidth: 0.75)
                    )
                Image(systemName: "trophy.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accentColor)
            }

            VStack(spacing: 4) {
                Text("Coming Soon")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                Text("Global & friend token ranks are launching soon.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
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
        Text(TokenUsageManager.formatCompact(value))
            .font(.system(size: fontSize, weight: weight, design: .serif))
            .tracking(tracking)
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText(value: Double(value)))
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: value)
    }
}

extension NotchHomeView {
    @MainActor
    private func copyShareCardToClipboard() {
        let handleTrimmed = leaderboardHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        let handleLabel = handleTrimmed.isEmpty ? "TokenTap" : "TokenTap · \(handleTrimmed)"
        let tokens = tokenManager.total(for: window, activeOnly: showActiveOnly)
        let cost = tokenManager.cost(for: window)
        let entries = tokenManager.leaderboard(for: window, activeOnly: showActiveOnly)
        let rankIdx = entries.firstIndex(where: { $0.isYou }).map { String(format: "#%02d", $0 + 1) } ?? "#01"
        let model = tokenManager.detectedModelName.isEmpty ? tokenManager.activeSourceLabel : tokenManager.detectedModelName

        let card = ShareStatsCard(
            header: handleLabel,
            windowLabel: window == .day ? "today" : window == .week ? "last 7d" : "last 30d",
            tokensFormatted: TokenUsageManager.formatCompact(tokens),
            costFormatted: TokenUsageManager.formatUSD(cost),
            streakDays: max(tokenManager.streakDays, tokens > 0 ? 1 : 0),
            rankLabel: rankIdx,
            modelLabel: model,
            accent: accentColor
        )
        .environment(\.colorScheme, .dark)

        let renderer = ImageRenderer(content: card)
        renderer.proposedSize = ProposedViewSize(width: 420, height: 210)
        renderer.scale = 2.0

        var wroteClipboard = false
        if let cgImage = renderer.cgImage {
            let rep = NSBitmapImageRep(cgImage: cgImage)
            if let pngData = rep.representation(using: .png, properties: [:]) {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.declareTypes([.png, .tiff], owner: nil)
                pb.setData(pngData, forType: .png)
                if let tiffData = rep.tiffRepresentation {
                    pb.setData(tiffData, forType: .tiff)
                }
                wroteClipboard = true
            }
        }
        if !wroteClipboard, let nsImage = renderer.nsImage {
            NSPasteboard.general.clearContents()
            wroteClipboard = NSPasteboard.general.writeObjects([nsImage])
        }

        if wroteClipboard {
            withAnimation(.easeInOut(duration: 0.18)) {
                copiedShareCard = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.0))
                withAnimation(.easeInOut(duration: 0.2)) {
                    copiedShareCard = false
                }
            }
        }
    }
}

private struct ShareStatsCard: View {
    let header: String
    let windowLabel: String
    let tokensFormatted: String
    let costFormatted: String
    let streakDays: Int
    let rankLabel: String
    let modelLabel: String
    let accent: Color

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(header)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text(Self.dateFormatter.string(from: Date()))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }

            Spacer(minLength: 14)

            Text(tokensFormatted)
                .font(.system(size: 36, weight: .bold))
                .monospacedDigit()
                .tracking(-1.0)
                .foregroundStyle(.white)

            Text("tokens burned \(windowLabel) · \(modelLabel)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
                .padding(.top, 3)

            Spacer(minLength: 16)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 0.75)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("EST. SPEND")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.42))
                    Text(costFormatted)
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.20, green: 0.83, blue: 0.60))
                }
                Spacer()
                VStack(alignment: .leading, spacing: 2) {
                    Text("STREAK")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.42))
                    Text("\(streakDays)d")
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("RANK")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.42))
                    Text(rankLabel)
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                }
            }
            .padding(.top, 12)
        }
        .padding(20)
        .frame(width: 420, height: 210)
        .background(
            ZStack {
                Color(red: 0.043, green: 0.047, blue: 0.063)
                RadialGradient(
                    colors: [accent.opacity(0.22), .clear],
                    center: .topTrailing,
                    startRadius: 0,
                    endRadius: 240
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
        )
    }
}
