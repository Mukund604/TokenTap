//
//  ContentView.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//  Modified by Richard Kunkli on 24/08/2024.
//

import Defaults
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var tokenManager = TokenUsageManager.shared

    @Default(.personalName) private var personalName
    @Default(.leaderboardHandle) private var leaderboardHandle
    @Default(.showTokenDeltaFlash) private var showTokenDeltaFlash
    @Default(.showActiveTokensOnly) private var showActiveOnly
    @Default(.alwaysCollapseStatusIcons) private var alwaysCollapseStatusIcons

    private var accentColor: Color {
        tokenManager.fiveHourUtilization >= 0.85
            ? Color(red: 0.961, green: 0.620, blue: 0.043) // #F59E0B
            : Color(red: 0.486, green: 0.549, blue: 1.0)   // #7C8CFF
    }

    @Namespace private var morphNamespace
    @State private var isHovering: Bool = false
    @State private var hoverTask: Task<Void, Never>?
    @State private var gestureProgress: CGFloat = .zero
    @State private var haptics: Bool = false
    @State private var closedWidth: CGFloat = 260
    @State private var closedFlightPhase: Int = 0
    @State private var lastFlightDelta: Int = 0
    @State private var ricochetX: CGFloat = 0
    @State private var ricochetScale: CGFloat = 1.0
    @State private var ricochetTilt: Double = 0.0

    private var closedIslandHeight: CGFloat {
        let base = vm.effectiveClosedNotchHeight
        let hw = vm.hardwareNotchTopInset
        return hw > 0 ? max(base, hw + 5) : base
    }

    private var openSpring: Animation {
        .spring(response: 0.44, dampingFraction: 0.78, blendDuration: 0)
    }

    private var closeSpring: Animation {
        .spring(response: 0.32, dampingFraction: 0.86, blendDuration: 0)
    }

    private var topRadius: CGFloat {
        vm.notchState == .open ? 18 : cornerRadiusInsets.closed.top
    }

    private var closedShape: NotchShape {
        NotchShape(
            topCornerRadius: cornerRadiusInsets.closed.top,
            bottomCornerRadius: cornerRadiusInsets.closed.bottom
        )
    }

    private var cardHeight: CGFloat {
        openNotchSize.height - floatingCardTop + 8 // 232pt detached card
    }

    private var cardGap: CGFloat { 8 }

    private var containerHeight: CGFloat {
        vm.notchState == .open ? (closedIslandHeight + cardGap + cardHeight) : closedIslandHeight
    }

    private var closedDisplayName: String {
        let trimmed = personalName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let handle = leaderboardHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        return handle.isEmpty ? "TokenTap" : handle
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                NotchLayout()
                    .frame(
                        width: vm.notchState == .open ? openNotchSize.width : nil,
                        height: containerHeight,
                        alignment: .top
                    )
                    .animation(vm.notchState == .open ? openSpring : closeSpring, value: vm.notchState)
                    .animation(.smooth, value: gestureProgress)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        if vm.notchState == .closed {
                            doOpen()
                        }
                    }
                    .conditionalModifier(Defaults[.enableGestures] && vm.notchState == .closed) { view in
                        view.panGesture(direction: .down) { translation, phase in
                            handleDownGesture(translation: translation, phase: phase)
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Preview Addition Animation") {
                            tokenManager.triggerAdditionPreview()
                        }
                        Button("Refresh Tokens") {
                            tokenManager.refreshNow()
                        }
                        Button(alwaysCollapseStatusIcons ? "Show Menu Bar Icons" : "Hide Menu Bar Icons") {
                            alwaysCollapseStatusIcons.toggle()
                        }
                        Divider()
                        Button("Setup Wizard…") {
                            NSApp.sendAction(#selector(AppDelegate.showOnboardingFromMenu), to: nil, from: nil)
                        }
                        Button("Settings…") {
                            SettingsWindowController.shared.showWindow()
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                    }

                if vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: vm.closedNotchSize.width, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 36)
        .frame(maxWidth: windowSize.width, maxHeight: windowSize.height, alignment: .top)
        .scaleEffect(
            x: gestureProgress != 0 ? 1.0 + min(abs(gestureProgress), 20) * 0.002 : 1.0,
            y: gestureProgress != 0 ? 1.0 + min(abs(gestureProgress), 20) * 0.002 : 1.0,
            anchor: .top
        )
        .animation(.smooth, value: gestureProgress)
        .environmentObject(vm)
        .onChange(of: vm.notchState) { _, newState in
            if newState == .closed && isHovering {
                withAnimation {
                    isHovering = false
                }
            }
        }
    }

    @ViewBuilder
    private func NotchLayout() -> some View {
        if coordinator.firstLaunch {
            HelloAnimation()
                .frame(width: getClosedNotchSize().width, height: 80)
                .onAppear {
                    vm.closeHello()
                }
                .padding(.top, 40)
        } else {
            let isOpen = vm.notchState == .open
            let islandRadius: CGFloat = isOpen ? 26 : 16
            let islandShape = RoundedRectangle(cornerRadius: islandRadius, style: .continuous)
            let islandSpring: Animation = isOpen ? openSpring : closeSpring

            ZStack(alignment: .top) {
                // Detached Floating Card below 8pt gap
                ZStack {
                    NotchHomeView()
                        .padding(.vertical, 14)
                        .padding(.horizontal, 18)
                        .frame(width: openNotchSize.width, height: cardHeight)
                        .scaleEffect(isOpen ? 1.0 : 0.86, anchor: .top)
                        .blur(radius: isOpen ? 0 : 10)
                        .opacity(isOpen ? 1 : 0)
                }
                .frame(
                    width: isOpen ? openNotchSize.width : closedWidth,
                    height: isOpen ? cardHeight : closedIslandHeight,
                    alignment: .top
                )
                .background(Color.black.opacity(0.96))
                .clipShape(islandShape)
                .overlay {
                    islandShape
                        .stroke(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(isOpen ? 0.18 : 0.0), location: 0.0),
                                    .init(color: .white.opacity(isOpen ? 0.07 : 0.0), location: 0.5),
                                    .init(color: .white.opacity(isOpen ? 0.04 : 0.0), location: 1.0),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.6
                        )
                        .allowsHitTesting(false)
                }
                .shadow(
                    color: .black.opacity(isOpen ? 0.62 : 0),
                    radius: 24,
                    y: 12
                )
                .offset(y: isOpen ? (closedIslandHeight + cardGap) : 0)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .animation(islandSpring, value: vm.notchState)

                // Top Hardware Notch Status Pill (seated in the laptop notch with symmetric counterbalance)
                let glow = tokenManager.impactGlowIntensity
                let activeDelta = showActiveOnly ? tokenManager.lastActiveDelta : tokenManager.lastDelta
                let flyDelta = lastFlightDelta > 0 ? lastFlightDelta : activeDelta
                let leftExpanded = (closedFlightPhase == 1 || closedFlightPhase == 2) && flyDelta > 0
                let deltaChars = TokenUsageManager.formatCompact(max(flyDelta, 1)).count
                let expandedLeftWidth = min(110, max(54, CGFloat(deltaChars) * 7.8 + 30))
                let rightWingWidth: CGFloat = 98
                let pulseExtra: CGFloat = min(64, max(38, CGFloat(deltaChars + 2) * 7.5))
                let currentLeftWidth: CGFloat = leftExpanded ? (rightWingWidth + pulseExtra) : rightWingWidth
                let balanceLeft = max(0, rightWingWidth - currentLeftWidth)
                let balanceRight = max(0, currentLeftWidth - rightWingWidth)

                HStack(spacing: 0) {
                    Color.clear.frame(width: balanceLeft, height: closedIslandHeight)

                    TokenClosedView(leftWidth: currentLeftWidth, rightWidth: rightWingWidth)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.width
                        } action: { newWidth in
                            if newWidth > 0 && abs(closedWidth - newWidth) > 0.5 {
                                closedWidth = newWidth
                            }
                        }
                        .frame(height: closedIslandHeight)
                        .background(Color.black)
                        .clipShape(closedShape)
                        .overlay {
                            closedShape
                                .stroke(
                                    LinearGradient(
                                        stops: [
                                            .init(color: .clear, location: 0.0),
                                            .init(color: .clear, location: 0.45),
                                            .init(
                                                color: glow > 0.01
                                                    ? Color(red: 1.0, green: 0.22, blue: 0.26).opacity(0.08 + 0.87 * glow)
                                                    : .white.opacity(0.08),
                                                location: 0.78
                                            ),
                                            .init(
                                                color: glow > 0.01
                                                    ? Color(red: 1.0, green: 0.18, blue: 0.24).opacity(0.12 + 0.88 * glow)
                                                    : .white.opacity(0.12),
                                                location: 1.0
                                            ),
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.7 + (0.9 * glow)
                                )
                                .shadow(
                                    color: Color(red: 1.0, green: 0.14, blue: 0.20).opacity(0.95 * glow),
                                    radius: 6 * glow,
                                    y: 1 * glow
                                )
                                .shadow(
                                    color: Color(red: 1.0, green: 0.14, blue: 0.20).opacity(0.85 * glow),
                                    radius: 28 * glow,
                                    y: 6 * glow
                                )
                                .allowsHitTesting(false)
                        }
                        .animation(islandSpring, value: vm.notchState)

                    Color.clear.frame(width: balanceRight, height: closedIslandHeight)
                }
                .animation(.spring(response: 0.42, dampingFraction: 0.85), value: leftExpanded)
            }
        }
    }

    @ViewBuilder
    private func TokenClosedView(leftWidth: CGFloat, rightWidth: CGFloat) -> some View {
        let displayCount = showActiveOnly ? tokenManager.todayActiveTokens : tokenManager.todayTokens
        let activeDelta = showActiveOnly ? tokenManager.lastActiveDelta : tokenManager.lastDelta
        let flyDelta = lastFlightDelta > 0 ? lastFlightDelta : activeDelta
        let centerWidth: CGFloat = vm.hardwareNotchTopInset > 0 ? max(0, vm.closedNotchSize.width) : 84
        let flightTargetX: CGFloat = leftWidth + centerWidth + 18

        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                Color.clear
                    .frame(width: leftWidth, height: closedIslandHeight)

                TerminalCursorView(isStreaming: tokenManager.isStreaming)
                    .padding(.leading, 12)
                    .opacity(closedFlightPhase == 0 && vm.notchState == .closed ? 1 : 0)
                    .scaleEffect(closedFlightPhase == 0 ? 1.0 : 0.72)
                    .animation(.easeOut(duration: 0.14), value: closedFlightPhase)
                    .animation(.easeOut(duration: 0.14), value: vm.notchState)
            }

            Color.clear
                .frame(width: centerWidth, height: closedIslandHeight)

            let isHighlight = tokenManager.isCommitGlowActive
            closedNotchNumberView(displayCount)
                .foregroundStyle(
                    isHighlight
                        ? Color(red: 0.55, green: 1.0, blue: 0.80)
                        : .white.opacity(0.96)
                )
                .shadow(
                    color: isHighlight
                        ? Color(red: 0.24, green: 0.88, blue: 0.62).opacity(0.85)
                        : .clear,
                    radius: isHighlight ? 9 : 0
                )
                .scaleEffect(ricochetScale, anchor: .center)
                .rotationEffect(.degrees(ricochetTilt))
                .offset(x: ricochetX)
                .contentTransition(.numericText(value: Double(displayCount)))
                .animation(.spring(response: 0.34, dampingFraction: 0.82), value: displayCount)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .opacity(vm.notchState == .open ? 0 : 1)
                .animation(.easeOut(duration: 0.14), value: vm.notchState)
                .padding(.leading, 4)
                .padding(.trailing, 20)
                .frame(width: rightWidth, alignment: .trailing)
        }
        .overlay(alignment: .leading) {
            Text("[+\(TokenUsageManager.formatCompact(max(flyDelta, 0)))]")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(red: 0.24, green: 0.86, blue: 0.60))
                .shadow(color: Color(red: 0.20, green: 0.83, blue: 0.60).opacity(0.60), radius: 5)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 12)
                .blur(radius: closedFlightPhase == 0 ? 5 : 0)
                .scaleEffect(closedFlightPhase == 2 ? 0.84 : (closedFlightPhase == 1 ? 1.0 : 0.78))
                .opacity(closedFlightPhase == 0 ? 0 : 1)
                .offset(x: closedFlightPhase == 2 ? flightTargetX : 0)
                .allowsHitTesting(false)
        }
        .frame(height: closedIslandHeight, alignment: .center)
        .onChange(of: tokenManager.isCommitGlowActive) { _, isActive in
            guard isActive else { return }
            Task { @MainActor in
                // Step 1: Hard rightward kick + tilt on impact (stays inside right padding)
                withAnimation(.spring(response: 0.14, dampingFraction: 0.45)) {
                    ricochetX = 10
                    ricochetScale = 1.18
                    ricochetTilt = 3.0
                }
                try? await Task.sleep(for: .milliseconds(130))
                // Step 2: Rebound past center
                withAnimation(.spring(response: 0.16, dampingFraction: 0.50)) {
                    ricochetX = -8
                    ricochetScale = 0.94
                    ricochetTilt = -2.0
                }
                try? await Task.sleep(for: .milliseconds(140))
                // Step 3: Elastic settle to rest
                withAnimation(.spring(response: 0.30, dampingFraction: 0.38)) {
                    ricochetX = 0
                    ricochetScale = 1.0
                    ricochetTilt = 0.0
                }
            }
        }
        .onChange(of: tokenManager.isShowingDeltaFlash) { _, isFlashing in
            let delta = showActiveOnly ? tokenManager.lastActiveDelta : tokenManager.lastDelta
            if isFlashing && delta > 0 {
                lastFlightDelta = delta
                withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) {
                    closedFlightPhase = 1
                }
                Task { @MainActor in
                    // Hold ~0.9s on left wing so user reads +delta, then rapidly accelerate across and vanish right as it hits the number
                    try? await Task.sleep(for: .milliseconds(880))
                    guard closedFlightPhase == 1 else { return }
                    withAnimation(.timingCurve(0.55, 0.0, 0.96, 0.20, duration: 0.21)) {
                        closedFlightPhase = 2
                    }
                    try? await Task.sleep(for: .milliseconds(205))
                    if closedFlightPhase == 2 {
                        closedFlightPhase = 0
                    }
                }
            } else if !isFlashing {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
                    closedFlightPhase = 0
                }
            }
        }
    }

    @ViewBuilder
    private func closedNotchNumberView(_ count: Int) -> some View {
        if count >= 10_000_000 {
            let expAndMantissa: (String, String) = {
                var exp = Int(floor(log10(Double(count))))
                var mantissa = Double(count) / pow(10.0, Double(exp))
                if (mantissa * 100).rounded() >= 1000 {
                    exp += 1
                    mantissa = 1.0
                }
                return (String(format: "%.2f×10", mantissa), "\(exp)")
            }()
            HStack(alignment: .firstTextBaseline, spacing: 0.5) {
                Text(expAndMantissa.0)
                    .font(.system(size: 13.5, weight: .semibold, design: .serif))
                    .monospacedDigit()
                Text(expAndMantissa.1)
                    .font(.system(size: 10, weight: .bold, design: .serif))
                    .monospacedDigit()
                    .baselineOffset(4.5)
            }
        } else {
            Text(TokenUsageManager.formatCompact(count))
                .font(.system(size: 13.5, weight: .semibold, design: .serif))
                .monospacedDigit()
        }
    }

    private func doOpen() {
        withAnimation(openSpring) {
            vm.open()
        }
    }

    private func doClose() {
        withAnimation(closeSpring) {
            vm.close()
        }
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        hoverTask?.cancel()

        if hovering {
            withAnimation(openSpring) {
                isHovering = true
            }

            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }

            guard vm.notchState == .closed,
                  Defaults[.openNotchOnHover] else { return }

            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering else { return }
                    self.doOpen()
                }
            }
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    withAnimation(closeSpring) {
                        self.isHovering = false
                        if self.vm.notchState == .open {
                            self.vm.close()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Gesture Handling

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }

        if phase == .ended {
            withAnimation(openSpring) { gestureProgress = .zero }
            return
        }

        withAnimation(openSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(openSpring) {
                gestureProgress = .zero
            }
            doOpen()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open else { return }

        withAnimation(closeSpring) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * -20
        }

        if phase == .ended {
            withAnimation(closeSpring) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(closeSpring) {
                isHovering = false
                gestureProgress = .zero
                vm.close()
            }

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

private struct TerminalCursorView: View {
    let isStreaming: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let period = isStreaming ? 0.48 : 1.10
            let phase = t.truncatingRemainder(dividingBy: period) / period
            let cursorVisible = phase < 0.55

            HStack(spacing: 1) {
                Text(">")
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(isStreaming ? 0.92 : 0.62))
                Text("_")
                    .font(.system(size: 12.5, weight: .heavy, design: .monospaced))
                    .foregroundStyle(Color(red: 0.24, green: 0.86, blue: 0.60))
                    .opacity(cursorVisible ? 1.0 : 0.12)
                    .shadow(
                        color: Color(red: 0.24, green: 0.86, blue: 0.60).opacity(isStreaming && cursorVisible ? 0.75 : 0.0),
                        radius: 4
                    )
            }
        }
    }
}

private struct StreamingBarsView: View {
    let isStreaming: Bool

    var body: some View {
        if isStreaming {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                HStack(alignment: .center, spacing: 2.5) {
                    ForEach(0..<3, id: \.self) { idx in
                        let wave = (sin(t * 7.0 + Double(idx) * 1.1) + 1.0) * 0.5
                        Capsule()
                            .fill(Color(red: 0.24, green: 0.86, blue: 0.60))
                            .frame(width: 2.2, height: 3.5 + CGFloat(wave) * 7.5)
                    }
                }
                .frame(height: 12)
            }
        } else {
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule()
                        .fill(Color.white.opacity(0.28))
                        .frame(width: 2.2, height: 3.0)
                }
            }
            .frame(height: 12)
        }
    }
}

private struct ActiveToolMascotView: View {
    let modelName: String
    let sourceLabel: String
    let isStreaming: Bool

    private enum ToolKind {
        case claude, gemini, codex
    }

    private var kind: ToolKind {
        let m = (modelName + " " + sourceLabel).lowercased()
        if m.contains("gemini") || m.contains("hydrogen") || m.contains("neon") {
            return .gemini
        }
        if m.contains("codex") || m.contains("gpt") || m.contains("o1") || m.contains("o3") || m.contains("o4") {
            return .codex
        }
        return .claude
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let speed = isStreaming ? 4.2 : 2.1
            let cursorOffset: CGPoint = {
                let mouse = NSEvent.mouseLocation
                let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
                guard let frame = screen?.frame else { return .zero }
                let dx = min(max((mouse.x - frame.midX) / 420.0, -1.0), 1.0)
                let dy = min(max((frame.maxY - mouse.y) / 320.0, 0.0), 1.0)
                return CGPoint(x: dx, y: dy)
            }()

            Group {
                switch kind {
                case .claude:
                    // Claude starburst happily typing at a tiny glowing laptop + glancing toward cursor
                    ZStack(alignment: .bottom) {
                        VStack(spacing: 1) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(red: 0.92, green: 0.52, blue: 0.36).opacity(0.28 + 0.25 * ((sin(t * speed * 2) + 1) * 0.5)))
                                .frame(width: 9, height: 6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .stroke(Color.white.opacity(0.55), lineWidth: 0.8)
                                )
                            Capsule()
                                .fill(Color.white.opacity(0.65))
                                .frame(width: 12, height: 1.5)
                        }
                        .offset(x: 3, y: 1)

                        ClaudeStarburstShape()
                            .fill(Color(red: 0.94, green: 0.52, blue: 0.36))
                            .frame(width: 11, height: 11)
                            .rotationEffect(.degrees(cursorOffset.x * 18.0 + sin(t * speed * 1.4) * 10.0))
                            .offset(x: -4 + cursorOffset.x * 2.2, y: -2 + cursorOffset.y * 1.4 + sin(t * speed * 2.2) * 1.2)
                    }
                    .frame(width: 22, height: 16)

                case .gemini:
                    // Clean Gemini sparkle tracking your cursor with subtle shimmer
                    GeminiSparkleShape()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.45, green: 0.60, blue: 1.0), Color(red: 0.74, green: 0.54, blue: 1.0)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 14, height: 14)
                        .rotationEffect(.degrees(cursorOffset.x * 22.0 + sin(t * speed) * 8.0))
                        .scaleEffect(0.92 + 0.14 * ((sin(t * speed) + 1.0) * 0.5))
                        .offset(x: cursorOffset.x * 5.0, y: cursorOffset.y * 2.8)
                        .shadow(color: Color(red: 0.55, green: 0.56, blue: 1.0).opacity(0.60), radius: 3.5)
                        .frame(width: 22, height: 16)

                case .codex:
                    // Codex hex core with orbiting code spark leaning toward cursor
                    ZStack {
                        CodexHexShape()
                            .stroke(Color(red: 0.24, green: 0.86, blue: 0.60), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                            .frame(width: 13, height: 13)
                            .rotationEffect(.degrees(t * (isStreaming ? 65.0 : 25.0)))
                            .offset(x: cursorOffset.x * 2.0, y: cursorOffset.y * 1.2)

                        Circle()
                            .fill(Color(red: 0.55, green: 1.0, blue: 0.80))
                            .frame(width: 3, height: 3)
                            .offset(x: cos(t * speed * 1.3) * 8.5 + cursorOffset.x * 2.0, y: sin(t * speed * 1.3) * 5.0 + cursorOffset.y * 1.2)
                    }
                    .frame(width: 22, height: 16)
                }
            }
        }
    }
}

private struct ClaudeStarburstShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rOuter = min(rect.width, rect.height) * 0.48
        let rInner = rOuter * 0.28
        let points = 16
        var path = Path()
        for i in 0..<points {
            let angle = (Double(i) / Double(points)) * .pi * 2.0 - .pi / 2.0
            let r = (i % 2 == 0) ? rOuter : rInner
            let pt = CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

private struct GeminiSparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) * 0.5
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
        p.closeSubpath()
        return p
    }
}

private struct CodexHexShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) * 0.46
        var p = Path()
        for i in 0..<6 {
            let angle = Double(i) * (.pi / 3.0) - .pi / 6.0
            let pt = CGPoint(x: c.x + CGFloat(cos(angle)) * r, y: c.y + CGFloat(sin(angle)) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        p.addEllipse(in: CGRect(x: c.x - r * 0.34, y: c.y - r * 0.34, width: r * 0.68, height: r * 0.68))
        return p
    }
}

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
