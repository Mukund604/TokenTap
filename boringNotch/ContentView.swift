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

    @State private var isHovering: Bool = false
    @State private var hoverTask: Task<Void, Never>?
    @State private var gestureProgress: CGFloat = .zero
    @State private var haptics: Bool = false
    @State private var closedWidth: CGFloat = 340

    private var closedIslandHeight: CGFloat {
        vm.effectiveClosedNotchHeight
    }

    private var openSpring: Animation {
        .spring(response: 0.36, dampingFraction: 0.86, blendDuration: 0)
    }

    private var closeSpring: Animation {
        .spring(response: 0.32, dampingFraction: 0.92, blendDuration: 0)
    }

    private var openness: CGFloat {
        vm.notchState == .open ? 1.0 : 0.0
    }

    private var topRadius: CGFloat {
        vm.notchState == .open ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.top
    }

    private var bottomRadius: CGFloat {
        vm.notchState == .open ? cornerRadiusInsets.opened.bottom : cornerRadiusInsets.closed.bottom
    }

    private var currentShape: FloatingNotchShape {
        FloatingNotchShape(
            openness: openness,
            notchSize: vm.closedNotchSize,
            topCornerRadius: topRadius,
            bottomCornerRadius: bottomRadius,
            cardRadius: cardRadius
        )
    }

    private var closedDisplayName: String {
        let trimmed = personalName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let handle = leaderboardHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        return handle.isEmpty ? "tokens" : handle
    }

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                NotchLayout()
                    .frame(
                        width: vm.notchState == .open ? openNotchSize.width : closedWidth,
                        height: vm.notchState == .open ? openNotchSize.height : closedIslandHeight,
                        alignment: .top
                    )
                    .background(.black)
                    .clipShape(currentShape)
                    .overlay {
                        ZStack {
                            NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius)
                                .stroke(
                                    LinearGradient(
                                        colors: [.clear, .white.opacity(0.11)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.5
                                )
                                .opacity(vm.notchState == .closed ? 1 : 0)

                            FloatingNotchShape(
                                openness: openness,
                                notchSize: vm.closedNotchSize,
                                topCornerRadius: topRadius,
                                bottomCornerRadius: bottomRadius,
                                cardRadius: cardRadius,
                                cardOnly: true
                            )
                            .stroke(
                                LinearGradient(
                                    stops: [
                                        .init(color: .white.opacity(0.22), location: 0.0),
                                        .init(color: .white.opacity(0.08), location: 0.5),
                                        .init(color: .white.opacity(0.03), location: 1.0),
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.5
                            )
                            .opacity(vm.notchState == .open ? 1 : 0)
                        }
                        .allowsHitTesting(false)
                    }
                    .shadow(
                        color: .black.opacity(vm.notchState == .open ? 0.55 : 0),
                        radius: 16,
                        y: 8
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
        .padding(.bottom, 8)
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
            ZStack(alignment: .top) {
                TokenClosedView()
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.width
                    } action: { newWidth in
                        if newWidth > 0 && abs(closedWidth - newWidth) > 0.5 {
                            closedWidth = newWidth
                        }
                    }
                    .opacity(vm.notchState == .open ? 0 : 1)
                    .allowsHitTesting(vm.notchState == .closed)

                NotchHomeView()
                    .padding(.top, floatingCardTop)
                    .frame(width: openNotchSize.width, height: openNotchSize.height)
                    .opacity(vm.notchState == .open ? 1 : 0)
                    .scaleEffect(vm.notchState == .open ? 1 : 0.96, anchor: .top)
                    .allowsHitTesting(vm.notchState == .open)
            }
        }
    }

    @ViewBuilder
    private func TokenClosedView() -> some View {
        let displayCount = showActiveOnly ? tokenManager.todayActiveTokens : tokenManager.todayTokens
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 7.5, height: 7.5)
                    .shadow(color: accentColor.opacity(0.38), radius: 4)

                Text(closedDisplayName)
                    .font(.system(size: 13.5, weight: .medium))
                    .tracking(-0.15)
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.leading, 16)
            .padding(.trailing, 10)
            .frame(minWidth: 96, alignment: .leading)

            Rectangle()
                .fill(.black)
                .frame(width: max(0, vm.closedNotchSize.width + 12))

            let delta = showActiveOnly ? tokenManager.lastActiveDelta : tokenManager.lastDelta
            let showPaperAdd = showTokenDeltaFlash && tokenManager.isShowingDeltaFlash && delta > 0
            VStack(alignment: .trailing, spacing: 0) {
                FlippingTokenText(
                    value: displayCount,
                    fontSize: showPaperAdd ? 12 : 13.5,
                    weight: .semibold,
                    color: .white.opacity(0.96)
                )

                if showPaperAdd {
                    HStack(spacing: 2) {
                        Text(TokenUsageManager.formatCompact(delta))
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                        Text("+")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(accentColor)
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)
                    ))
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .frame(minWidth: 96, alignment: .trailing)
        }
        .frame(height: closedIslandHeight, alignment: .center)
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

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
