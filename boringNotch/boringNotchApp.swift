//
//  boringNotchApp.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//

import AVFoundation
import Combine
import CryptoKit
import Defaults
import KeyboardShortcuts
import Sparkle
import SwiftUI

@main
struct DynamicNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Default(.menubarIcon) var showMenuBarIcon
    @Environment(\.openWindow) var openWindow

    let updaterController: SPUStandardUpdaterController

    init() {
        updaterController = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

        // Initialize the settings window controller with the updater controller
        SettingsWindowController.shared.setUpdaterController(updaterController)
    }

    var body: some Scene {
        MenuBarExtra("TokenTap", systemImage: "sparkle", isInserted: .constant(false)) {
            Button("Settings") {
                SettingsWindowController.shared.showWindow()
            }
            .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
            CheckForUpdatesView(updater: updaterController.updater)
            Divider()
            Button("Restart Boring Notch") {
                ApplicationRelauncher.restart()
            }
            Button("Quit", role: .destructive) {
                NSApplication.shared.terminate(self)
            }
            .keyboardShortcut(KeyEquivalent("Q"), modifiers: .command)
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var windows: [String: NSWindow] = [:] // UUID -> NSWindow
    var viewModels: [String: BoringViewModel] = [:] // UUID -> BoringViewModel
    var window: NSWindow?
    let vm: BoringViewModel = .init()
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    var quickShareService = QuickShareService.shared
    var whatsNewWindow: NSWindow?
    var timer: Timer?
    var closeNotchTask: Task<Void, Never>?
    private var previousScreens: [NSScreen]?
    private var onboardingWindowController: NSWindowController?
    private var screenLockedObserver: Any?
    private var screenUnlockedObserver: Any?
    private var isScreenLocked: Bool = false
    private var windowScreenDidChangeObserver: Any?
    private var dragDetectors: [String: DragDetector] = [:] // UUID -> DragDetector

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in
            if Defaults[.showOnAllDisplays] {
                self.viewModels.values.forEach { $0.open() }
            } else {
                self.vm.open()
            }
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        if let observer = screenLockedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            screenLockedObserver = nil
        }
        if let observer = screenUnlockedObserver {
            DistributedNotificationCenter.default().removeObserver(observer)
            screenUnlockedObserver = nil
        }
        MusicManager.shared.destroy()
        cleanupDragDetectors()
        cleanupWindows()
    }

    @MainActor
    func onScreenLocked(_ notification: Notification) {
        isScreenLocked = true
        if !Defaults[.showOnLockScreen] {
            cleanupWindows()
        } else {
            enableSkyLightOnAllWindows()
        }
    }

    @MainActor
    func onScreenUnlocked(_ notification: Notification) {
        isScreenLocked = false
        if !Defaults[.showOnLockScreen] {
            adjustWindowPosition(changeAlpha: true)
        } else {
            disableSkyLightOnAllWindows()
        }
    }
    
    @MainActor
    private func enableSkyLightOnAllWindows() {
        if Defaults[.showOnAllDisplays] {
            windows.values.forEach { window in
                if let skyWindow = window as? BoringNotchSkyLightWindow {
                    skyWindow.enableSkyLight()
                }
            }
        } else {
            if let skyWindow = window as? BoringNotchSkyLightWindow {
                skyWindow.enableSkyLight()
            }
        }
    }
    
    @MainActor
    private func disableSkyLightOnAllWindows() {
        // Delay disabling SkyLight to avoid flicker during unlock transition
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            await MainActor.run {
                if Defaults[.showOnAllDisplays] {
                    self.windows.values.forEach { window in
                        if let skyWindow = window as? BoringNotchSkyLightWindow {
                            skyWindow.disableSkyLight()
                        }
                    }
                } else {
                    if let skyWindow = self.window as? BoringNotchSkyLightWindow {
                        skyWindow.disableSkyLight()
                    }
                }
            }
        }
    }

    private func cleanupWindows(shouldInvert: Bool = false) {
        let shouldCleanupMulti = shouldInvert ? !Defaults[.showOnAllDisplays] : Defaults[.showOnAllDisplays]
        
        if shouldCleanupMulti {
            windows.values.forEach { window in
                window.close()
                NotchSpaceManager.shared.notchSpace.windows.remove(window)
            }
            windows.removeAll()
            viewModels.removeAll()
        } else if let window = window {
            window.close()
            NotchSpaceManager.shared.notchSpace.windows.remove(window)
            if let obs = windowScreenDidChangeObserver {
                NotificationCenter.default.removeObserver(obs)
                windowScreenDidChangeObserver = nil
            }
            self.window = nil
        }
    }

    private func cleanupDragDetectors() {
        dragDetectors.values.forEach { detector in
            detector.stopMonitoring()
        }
        dragDetectors.removeAll()
    }

    private func setupDragDetectors() {
        cleanupDragDetectors()

        guard Defaults[.expandedDragDetection] else { return }

        if Defaults[.showOnAllDisplays] {
            for screen in NSScreen.screens {
                setupDragDetectorForScreen(screen)
            }
        } else {
            let preferredScreen: NSScreen? = window?.screen
                ?? NSScreen.screen(withUUID: coordinator.selectedScreenUUID)
                ?? NSScreen.main

            if let screen = preferredScreen {
                setupDragDetectorForScreen(screen)
            }
        }
    }

    private func setupDragDetectorForScreen(_ screen: NSScreen) {
        guard let uuid = screen.displayUUID else { return }
        
        let screenFrame = screen.frame
        let notchHeight = openNotchSize.height
        let notchWidth = openNotchSize.width
        
        // Create notch region at the top-center of the screen where an open notch would occupy
        let notchRegion = CGRect(
            x: screenFrame.midX - notchWidth / 2,
            y: screenFrame.maxY - notchHeight,
            width: notchWidth,
            height: notchHeight
        )
        
        let detector = DragDetector(notchRegion: notchRegion)
        
        detector.onDragEntersNotchRegion = { [weak self] in
            Task { @MainActor in
                self?.handleDragEntersNotchRegion(onScreen: screen)
            }
        }
        
        dragDetectors[uuid] = detector
        detector.startMonitoring()
    }

    private func handleDragEntersNotchRegion(onScreen screen: NSScreen) {
        guard let uuid = screen.displayUUID else { return }
        
        if Defaults[.showOnAllDisplays], let viewModel = viewModels[uuid] {
            viewModel.open()
            coordinator.currentView = .shelf
        } else if !Defaults[.showOnAllDisplays], let windowScreen = window?.screen, screen == windowScreen {
            vm.open()
            coordinator.currentView = .shelf
        }
    }

    private func createBoringNotchWindow(for screen: NSScreen, with viewModel: BoringViewModel) -> NSWindow {
        let rect = NSRect(x: 0, y: 0, width: windowSize.width, height: windowSize.height)
        let styleMask: NSWindow.StyleMask = [.borderless, .nonactivatingPanel, .utilityWindow, .hudWindow]
        
        let window = BoringNotchSkyLightWindow(contentRect: rect, styleMask: styleMask, backing: .buffered, defer: false)
        
        // Enable SkyLight only when screen is locked
        if isScreenLocked {
            window.enableSkyLight()
        } else {
            window.disableSkyLight()
        }

        window.contentView = NSHostingView(
            rootView: ContentView()
                .environmentObject(viewModel)
        )

        window.orderFrontRegardless()
        NotchSpaceManager.shared.notchSpace.windows.insert(window)

        // Observe when the window's screen changes so we can update drag detectors
        windowScreenDidChangeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeScreenNotification,
            object: window,
            queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.setupDragDetectors()
                }
        }
        return window
    }

    @MainActor
    private func positionWindow(_ window: NSWindow, on screen: NSScreen, changeAlpha: Bool = false) {
        if changeAlpha {
            window.alphaValue = 0
        }

        let screenFrame = screen.frame
        window.setFrameOrigin(
            NSPoint(
                x: screenFrame.origin.x + (screenFrame.width / 2) - window.frame.width / 2,
                y: screenFrame.origin.y + screenFrame.height - window.frame.height
            ))
        window.alphaValue = 1
    }

    func applicationDidFinishLaunching(_ notification: Notification) {

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenConfigurationDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            forName: Notification.Name.selectedScreenChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.adjustWindowPosition(changeAlpha: true)
                self?.setupDragDetectors()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.notchHeightChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.adjustWindowPosition()
                self?.setupDragDetectors()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.automaticallySwitchDisplayChanged, object: nil, queue: nil
        ) { [weak self] _ in
            guard let self = self, let window = self.window else { return }
            Task { @MainActor in
                window.alphaValue = self.coordinator.selectedScreenUUID == self.coordinator.preferredScreenUUID ? 1 : 0
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.showOnAllDisplaysChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                self.cleanupWindows(shouldInvert: true)
                self.adjustWindowPosition(changeAlpha: true)
                self.setupDragDetectors()
            }
        }

        NotificationCenter.default.addObserver(
            forName: Notification.Name.expandedDragDetectionChanged, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setupDragDetectors()
            }
        }

        // Use closure-based observers for DistributedNotificationCenter and keep tokens for removal
        screenLockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(rawValue: "com.apple.screenIsLocked"),
            object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    self?.onScreenLocked(notification)
                }
        }

        screenUnlockedObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(rawValue: "com.apple.screenIsUnlocked"),
            object: nil, queue: .main) { [weak self] notification in
                Task { @MainActor in
                    self?.onScreenUnlocked(notification)
                }
        }

        KeyboardShortcuts.onKeyDown(for: .toggleSneakPeek) { [weak self] in
            guard let self = self else { return }
            if Defaults[.sneakPeekStyles] == .inline {
                let newStatus = !self.coordinator.expandingView.show
                self.coordinator.toggleExpandingView(status: newStatus, type: .music)
            } else {
                self.coordinator.toggleSneakPeek(
                    status: !self.coordinator.sneakPeek.show,
                    type: .music,
                    duration: 3.0
                )
            }
        }

        KeyboardShortcuts.onKeyDown(for: .toggleNotchOpen) { [weak self] in
            Task { [weak self] in
                guard let self = self else { return }

                let mouseLocation = NSEvent.mouseLocation

                var viewModel = self.vm

                if Defaults[.showOnAllDisplays] {
                    for screen in NSScreen.screens {
                        if screen.frame.contains(mouseLocation) {
                            if let uuid = screen.displayUUID, let screenViewModel = self.viewModels[uuid] {
                                viewModel = screenViewModel
                                break
                            }
                        }
                    }
                }

                self.closeNotchTask?.cancel()
                self.closeNotchTask = nil

                switch viewModel.notchState {
                case .closed:
                    await MainActor.run {
                        viewModel.open()
                    }

                    let task = Task { [weak viewModel] in
                        do {
                            try await Task.sleep(for: .seconds(3))
                            await MainActor.run {
                                viewModel?.close()
                            }
                        } catch { }
                    }
                    self.closeNotchTask = task
                case .open:
                    await MainActor.run {
                        viewModel.close()
                    }
                }
            }
        }

        if !Defaults[.showOnAllDisplays] {
            let viewModel = self.vm
            let window = createBoringNotchWindow(
                for: NSScreen.main ?? NSScreen.screens.first!, with: viewModel)
            self.window = window
            adjustWindowPosition(changeAlpha: true)
        } else {
            adjustWindowPosition(changeAlpha: true)
        }

        setupDragDetectors()
        StatusIconCollapser.shared.start()
        TokenUsageManager.shared.start()

        // Strip unrelated legacy features and default to click-to-open
        coordinator.firstLaunch = false
        Defaults[.boringShelf] = false
        Defaults[.showCalendar] = false
        Defaults[.showMirror] = false
        Defaults[.showPowerStatusNotifications] = false
        Defaults[.showBatteryIndicator] = false
        Defaults[.hudReplacement] = false
        Defaults[.openNotchOnHover] = false

        if !Defaults[.hasCompletedTokenOnboarding] {
            showOnboardingWindow(step: .welcome)
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeApplicationDidChange),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )

        previousScreens = NSScreen.screens
    }

    @objc func activeApplicationDidChange() {
        guard !Defaults[.showOnAllDisplays],
              Defaults[.automaticallySwitchDisplay],
              coordinator.preferredScreenUUID == nil,
              vm.notchState == .closed,
              let mainUUID = NSScreen.main?.displayUUID,
              mainUUID != vm.screenUUID else { return }
        adjustWindowPosition(changeAlpha: true)
    }

    func playWelcomeSound() {
        let audioPlayer = AudioPlayer()
        audioPlayer.play(fileName: "boring", fileExtension: "m4a")
    }

    func deviceHasNotch() -> Bool {
        if #available(macOS 12.0, *) {
            for screen in NSScreen.screens {
                if screen.safeAreaInsets.top > 0 {
                    return true
                }
            }
        }
        return false
    }

    @objc func screenConfigurationDidChange() {
        let currentScreens = NSScreen.screens

        let screensChanged =
            currentScreens.count != previousScreens?.count
            || Set(currentScreens.compactMap { $0.displayUUID })
                != Set(previousScreens?.compactMap { $0.displayUUID } ?? [])
            || Set(currentScreens.map { $0.frame }) != Set(previousScreens?.map { $0.frame } ?? [])

        previousScreens = currentScreens

        if screensChanged {
            DispatchQueue.main.async { [weak self] in
                self?.cleanupWindows()
                self?.adjustWindowPosition()
                self?.setupDragDetectors()
            }
        }
    }

    @objc func adjustWindowPosition(changeAlpha: Bool = false) {
        if Defaults[.showOnAllDisplays] {
            let currentScreenUUIDs = Set(NSScreen.screens.compactMap { $0.displayUUID })

            // Remove windows for screens that no longer exist
            for uuid in windows.keys where !currentScreenUUIDs.contains(uuid) {
                if let window = windows[uuid] {
                    window.close()
                    NotchSpaceManager.shared.notchSpace.windows.remove(window)
                    windows.removeValue(forKey: uuid)
                    viewModels.removeValue(forKey: uuid)
                }
            }

            // Create or update windows for all screens
            for screen in NSScreen.screens {
                guard let uuid = screen.displayUUID else { continue }
                
                if windows[uuid] == nil {
                    let viewModel = BoringViewModel(screenUUID: uuid)
                    let window = createBoringNotchWindow(for: screen, with: viewModel)

                    windows[uuid] = window
                    viewModels[uuid] = viewModel
                }

                if let window = windows[uuid], let viewModel = viewModels[uuid] {
                    positionWindow(window, on: screen, changeAlpha: changeAlpha)

                    if viewModel.notchState == .closed {
                        viewModel.close()
                    }
                }
            }
        } else {
            let selectedScreen: NSScreen

            if let preferredScreen = NSScreen.screen(withUUID: coordinator.preferredScreenUUID ?? "") {
                coordinator.selectedScreenUUID = coordinator.preferredScreenUUID ?? ""
                selectedScreen = preferredScreen
            } else if Defaults[.automaticallySwitchDisplay], let mainScreen = NSScreen.main,
                      let mainUUID = mainScreen.displayUUID {
                coordinator.selectedScreenUUID = mainUUID
                selectedScreen = mainScreen
            } else {
                if let window = window {
                    window.alphaValue = 0
                }
                return
            }

            vm.screenUUID = selectedScreen.displayUUID
            vm.notchSize = getClosedNotchSize(screenUUID: selectedScreen.displayUUID)

            if window == nil {
                window = createBoringNotchWindow(for: selectedScreen, with: vm)
            }

            if let window = window {
                positionWindow(window, on: selectedScreen, changeAlpha: changeAlpha)

                if vm.notchState == .closed {
                    vm.close()
                }
            }
        }
    }

    @objc func togglePopover(_ sender: Any?) {
        if window?.isVisible == true {
            window?.orderOut(nil)
        } else {
            window?.orderFrontRegardless()
        }
    }

    @objc func showMenu() {
        statusItem?.menu?.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc func quitAction() {
        NSApplication.shared.terminate(self)
    }

    @objc func showOnboardingFromMenu() {
        showOnboardingWindow(step: .welcome)
    }

    private func showOnboardingWindow(step: OnboardingStep = .welcome) {
        if onboardingWindowController == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 500),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.center()
            window.title = "Onboarding"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.contentView = NSHostingView(
                rootView: OnboardingView(
                    step: step,
                    onFinish: {
                        window.orderOut(nil)
//                        NSApp.setActivationPolicy(.accessory)
                        window.close()
                        NSApp.deactivate()
                    },
                    onOpenSettings: {
                        window.close()
                        SettingsWindowController.shared.showWindow()
                    }
                ))
            window.isRestorable = false
            window.identifier = NSUserInterfaceItemIdentifier("OnboardingWindow")

            onboardingWindowController = NSWindowController(window: window)
        }

//        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindowController?.window?.makeKeyAndOrderFront(nil)
        onboardingWindowController?.window?.orderFrontRegardless()
    }
}

extension Notification.Name {
    static let selectedScreenChanged = Notification.Name("SelectedScreenChanged")
    static let notchHeightChanged = Notification.Name("NotchHeightChanged")
    static let showOnAllDisplaysChanged = Notification.Name("showOnAllDisplaysChanged")
    static let automaticallySwitchDisplayChanged = Notification.Name("automaticallySwitchDisplayChanged")
    static let expandedDragDetectionChanged = Notification.Name("expandedDragDetectionChanged")
}

extension CGRect: @retroactive Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(origin.x)
        hasher.combine(origin.y)
        hasher.combine(size.width)
        hasher.combine(size.height)
    }

    public static func == (lhs: CGRect, rhs: CGRect) -> Bool {
        return lhs.origin == rhs.origin && lhs.size == rhs.size
    }
}

// MARK: - Minimal Menu Bar Collapser

@MainActor
final class StatusIconCollapser {
    static let shared = StatusIconCollapser()

    private let dividerName = "boringNotchMenuDividerV2"
    private let expandedLength: CGFloat = 14
    private let collapsedLength: CGFloat = 10000
    private var divider: NSStatusItem?
    private var observer: AnyCancellable?

    func start() {
        guard divider == nil else { return }
        placeItemsIfNeeded()

        let divider = NSStatusBar.system.statusItem(withLength: expandedLength)
        divider.autosaveName = dividerName
        divider.button?.toolTip = "Hold ⌘ and drag next to your clock, then enable Hide Menu Bar Icons."
        self.divider = divider

        observer = Defaults.publisher(.alwaysCollapseStatusIcons)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.apply() }
        apply()
    }

    private func apply() {
        let collapsed = Defaults[.alwaysCollapseStatusIcons]
        divider?.length = collapsed ? collapsedLength : expandedLength
        divider?.button?.title = collapsed ? "" : "·"
    }

    private func placeItemsIfNeeded() {
        let dividerKey = "NSStatusItem Preferred Position \(dividerName)"
        if UserDefaults.standard.object(forKey: dividerKey) == nil {
            UserDefaults.standard.set(CGFloat(145), forKey: dividerKey)
        }
    }
}

// MARK: - Multi-Provider Token Usage Engine

struct DailyTokenPoint: Identifiable, Equatable {
    let id: String
    let date: Date
    let label: String
    let total: Int
    let activeTotal: Int
    let claude: Int
    let codex: Int
    let antigravity: Int
    let costUSD: Double
}

struct TokenLeaderboardEntry: Identifiable, Equatable {
    let id: String
    let handle: String
    let todayTokens: Int
    let weekTokens: Int
    let monthTokens: Int
    let todayActiveTokens: Int
    let weekActiveTokens: Int
    let monthActiveTokens: Int
    let streakDays: Int
    let primaryModel: String
    let isYou: Bool
}

@MainActor
final class TokenUsageManager: ObservableObject {
    static let shared = TokenUsageManager()

    @Published private(set) var todayTokens: Int = 0
    @Published private(set) var todayActiveTokens: Int = 0
    @Published private(set) var todayClaudeTokens: Int = 0
    @Published private(set) var todayCodexTokens: Int = 0
    @Published private(set) var todayAntigravityTokens: Int = 0
    @Published private(set) var todayOpenRouterTokens: Int = 0
    @Published private(set) var openRouterStatus: String = "Not configured"
    @Published private(set) var remoteLeaderboard: [TokenLeaderboardEntry] = []
    @Published private(set) var leaderboardSyncStatus: String = "Off (local only)"
    @Published private(set) var todayCacheHitPercent: Int = 0
    @Published private(set) var weekTokens: Int = 0
    @Published private(set) var weekActiveTokens: Int = 0
    @Published private(set) var monthTokens: Int = 0
    @Published private(set) var monthActiveTokens: Int = 0
    @Published private(set) var todayCostUSD: Double = 0
    @Published private(set) var weekCostUSD: Double = 0
    @Published private(set) var monthCostUSD: Double = 0
    @Published private(set) var detectedModelName: String = ""
    @Published private(set) var fiveHourTokens: Int = 0
    @Published private(set) var fiveHourWeightedTokens: Int = 0
    @Published private(set) var fiveHourResetDate: Date?
    @Published private(set) var calibratedFiveHourLimit: Int?
    @Published private(set) var streakDays: Int = 0
    @Published private(set) var dailySeries30: [DailyTokenPoint] = []
    @Published private(set) var lastDelta: Int = 0
    @Published private(set) var lastActiveDelta: Int = 0
    @Published private(set) var isShowingDeltaFlash: Bool = false
    @Published private(set) var isCommitGlowActive: Bool = false
    @Published private(set) var impactGlowIntensity: Double = 0.0
    @Published private(set) var isStreaming: Bool = false
    @Published private(set) var activeSourceLabel: String = "Claude + Codex"
    @Published private(set) var lastScanHasFiles: Bool = false

    private var pollTask: Task<Void, Never>?
    private var impactGlowTask: Task<Void, Never>?
    private var flashHideTask: Task<Void, Never>?
    private var streamingHideTask: Task<Void, Never>?
    private var demoResetTask: Task<Void, Never>?
    private var demoBonus: Int = 0
    private var committedTotal: Int = 0
    private var committedActiveTotal: Int = 0
    private var hasCompletedInitialScan = false
    private var openRouterPollCounter: Int = 0
    private var openRouterToday: Int = 0
    private var openRouterWeek: Int = 0
    private var openRouterMonth: Int = 0
    private var openRouterDailyByDate: [String: Int] = [:]
    private var lastLeaderboardSyncAt: Date = .distantPast
    private var lastRatesSyncAt: Date = .distantPast

    var effectiveFiveHourLimit: Int {
        calibratedFiveHourLimit ?? Defaults[.tokenPlanPreset].defaultFiveHourBudget
    }

    var fiveHourUtilization: Double {
        let limit = max(effectiveFiveHourLimit, 1)
        return min(max(Double(fiveHourWeightedTokens) / Double(limit), 0), 1)
    }

    func total(for window: TokenTimeWindow, activeOnly: Bool = false) -> Int {
        switch window {
        case .day: return activeOnly ? todayActiveTokens : todayTokens
        case .week: return activeOnly ? weekActiveTokens : weekTokens
        case .month: return activeOnly ? monthActiveTokens : monthTokens
        }
    }

    func cost(for window: TokenTimeWindow) -> Double {
        switch window {
        case .day: return todayCostUSD
        case .week: return weekCostUSD
        case .month: return monthCostUSD
        }
    }

    static func formatUSD(_ amount: Double) -> String {
        if amount >= 100 {
            let rounded = Int(amount.rounded())
            return "$\(decimalFormatter.string(from: NSNumber(value: rounded)) ?? "\(rounded)")"
        }
        return String(format: "$%.2f", amount)
    }

    func leaderboard(for window: TokenTimeWindow, activeOnly: Bool = false) -> [TokenLeaderboardEntry] {
        let handle = Defaults[.leaderboardHandle].trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHandle = handle.isEmpty ? "@you" : handle
        let you = TokenLeaderboardEntry(
            id: "you",
            handle: cleanHandle,
            todayTokens: todayTokens,
            weekTokens: weekTokens,
            monthTokens: monthTokens,
            todayActiveTokens: todayActiveTokens,
            weekActiveTokens: weekActiveTokens,
            monthActiveTokens: monthActiveTokens,
            streakDays: max(streakDays, todayTokens > 0 ? 1 : 0),
            primaryModel: activeSourceLabel,
            isYou: true
        )
        guard Defaults[.leaderboardSyncEnabled] else {
            return [you]
        }
        let myDeviceID = Defaults[.leaderboardDeviceID]
        let peers = remoteLeaderboard.filter { entry in
            entry.id != myDeviceID && entry.handle.caseInsensitiveCompare(cleanHandle) != .orderedSame
        }
        let all = peers + [you]
        return all.sorted {
            let lhs: Int
            let rhs: Int
            switch window {
            case .day:
                lhs = activeOnly ? $0.todayActiveTokens : $0.todayTokens
                rhs = activeOnly ? $1.todayActiveTokens : $1.todayTokens
            case .week:
                lhs = activeOnly ? $0.weekActiveTokens : $0.weekTokens
                rhs = activeOnly ? $1.weekActiveTokens : $1.weekTokens
            case .month:
                lhs = activeOnly ? $0.monthActiveTokens : $0.monthTokens
                rhs = activeOnly ? $1.monthActiveTokens : $1.monthTokens
            }
            return lhs > rhs
        }
    }

    func syncLeaderboardNow() {
        Task { await syncLeaderboardIfNeeded(force: true) }
    }

    private func syncLeaderboardIfNeeded(force: Bool = false) async {
        guard Defaults[.leaderboardSyncEnabled] else {
            leaderboardSyncStatus = "Off (local only)"
            return
        }
        let endpoint = Defaults[.leaderboardEndpointURL].trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = URL(string: endpoint), !endpoint.isEmpty else {
            leaderboardSyncStatus = "Set endpoint URL in Settings"
            return
        }
        if !force && Date().timeIntervalSince(lastLeaderboardSyncAt) < 60 {
            return
        }
        lastLeaderboardSyncAt = Date()

        if Defaults[.leaderboardDeviceID].isEmpty {
            Defaults[.leaderboardDeviceID] = UUID().uuidString
        }
        if Defaults[.leaderboardWriteSecret].isEmpty {
            Defaults[.leaderboardWriteSecret] = UUID().uuidString + UUID().uuidString
        }

        let deviceID = Defaults[.leaderboardDeviceID]
        let secretDigest = SHA256.hash(data: Data(Defaults[.leaderboardWriteSecret].utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        let handle = Defaults[.leaderboardHandle].trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHandle = handle.isEmpty ? "@you" : handle
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"

        // Privacy-preserving payload: only aggregate counters + handle (no prompts, paths, or logs)
        let payload: [String: Any] = [
            "device_id": deviceID,
            "write_token_hash": secretDigest,
            "handle": cleanHandle,
            "day_key": dayFmt.string(from: Date()),
            "today_tokens": todayTokens,
            "week_tokens": weekTokens,
            "month_tokens": monthTokens,
            "today_active_tokens": todayActiveTokens,
            "week_active_tokens": weekActiveTokens,
            "month_active_tokens": monthActiveTokens,
            "streak_days": max(streakDays, todayTokens > 0 ? 1 : 0),
            "primary_model": detectedModelName.isEmpty ? activeSourceLabel : detectedModelName
        ]

        let anonKey = Defaults[.leaderboardAnonKey].trimmingCharacters(in: .whitespacesAndNewlines)
        var postReq = URLRequest(url: baseURL)
        postReq.httpMethod = "POST"
        postReq.timeoutInterval = 8
        postReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !anonKey.isEmpty {
            postReq.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
            postReq.setValue(anonKey, forHTTPHeaderField: "apikey")
        }
        postReq.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        if let (_, postResp) = try? await URLSession.shared.data(for: postReq),
           let http = postResp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            leaderboardSyncStatus = http.statusCode == 409
                ? "Handle already taken — choose another"
                : "Upload error (HTTP \(http.statusCode))"
            return
        }

        var getReq = URLRequest(url: baseURL)
        getReq.httpMethod = "GET"
        getReq.timeoutInterval = 8
        if !anonKey.isEmpty {
            getReq.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
            getReq.setValue(anonKey, forHTTPHeaderField: "apikey")
        }

        if let (data, resp) = try? await URLSession.shared.data(for: getReq),
           let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
           let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            remoteLeaderboard = rows.compactMap { row in
                guard let id = row["device_id"] as? String ?? row["id"] as? String,
                      let h = row["handle"] as? String else { return nil }
                return TokenLeaderboardEntry(
                    id: id,
                    handle: h,
                    todayTokens: row["today_tokens"] as? Int ?? 0,
                    weekTokens: row["week_tokens"] as? Int ?? 0,
                    monthTokens: row["month_tokens"] as? Int ?? 0,
                    todayActiveTokens: row["today_active_tokens"] as? Int ?? (row["today_tokens"] as? Int ?? 0),
                    weekActiveTokens: row["week_active_tokens"] as? Int ?? (row["week_tokens"] as? Int ?? 0),
                    monthActiveTokens: row["month_active_tokens"] as? Int ?? (row["month_tokens"] as? Int ?? 0),
                    streakDays: row["streak_days"] as? Int ?? 0,
                    primaryModel: row["primary_model"] as? String ?? "AI",
                    isYou: false
                )
            }
            leaderboardSyncStatus = "Synced (\(remoteLeaderboard.count) users)"
        } else {
            leaderboardSyncStatus = "Sync failed"
        }
    }

    func start() {
        guard pollTask == nil else { return }
        loadCachedModelRates()
        if todayTokens == 0 {
            let defaults = UserDefaults.standard
            todayTokens = defaults.integer(forKey: "cached_todayTokens")
            todayActiveTokens = defaults.integer(forKey: "cached_todayActiveTokens")
            weekTokens = defaults.integer(forKey: "cached_weekTokens")
            weekActiveTokens = defaults.integer(forKey: "cached_weekActiveTokens")
            monthTokens = defaults.integer(forKey: "cached_monthTokens")
            monthActiveTokens = defaults.integer(forKey: "cached_monthActiveTokens")
        }
        Task { [weak self] in
            await self?.refreshLiveModelRatesIfNeeded()
        }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                await self?.refreshLiveModelRatesIfNeeded()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("theboringteam.boringnotch.previewTokenAnimation"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.triggerAdditionPreview()
            }
        }
    }

    private func loadCachedModelRates() {
        let defaults = UserDefaults.standard
        let ts = defaults.double(forKey: "modelRatesSyncedAt")
        if ts > 0 {
            lastRatesSyncAt = Date(timeIntervalSince1970: ts)
        }
        guard let data = defaults.data(forKey: "cachedModelRatesJSON"),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Double]] else {
            return
        }
        applyRatesPayload(rows)
    }

    private func applyRatesPayload(_ rows: [[String: Double]]) {
        var overrides: [CModelRateOverride] = rows.compactMap { row in
            guard let kind = row["kind"],
                  let inp = row["in"],
                  let out = row["out"] else { return nil }
            return CModelRateOverride(
                model_kind: Int32(kind),
                input_per_m: inp,
                output_per_m: out,
                cache_create_per_m: row["cc"] ?? inp * 1.25,
                cache_read_per_m: row["cr"] ?? inp * 0.1
            )
        }
        guard !overrides.isEmpty else { return }
        overrides.withUnsafeBufferPointer { buf in
            token_scanner_set_rates(buf.baseAddress, Int32(buf.count))
        }
    }

    private func refreshLiveModelRatesIfNeeded() async {
        guard Date().timeIntervalSince(lastRatesSyncAt) >= 86400 else { return }
        lastRatesSyncAt = Date()
        guard let url = URL(string: "https://openrouter.ai/api/v1/models") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = json["data"] as? [[String: Any]] else {
            return
        }

        let targets: [(prefix: String, kind: Int)] = [
            ("anthropic/claude-opus-4.5", 0),
            ("anthropic/claude-opus-4", 1),
            ("anthropic/claude-sonnet-4", 2),
            ("anthropic/claude-haiku", 3),
            ("google/gemini-2.5-pro", 4),
            ("google/gemini-2.5-flash", 5),
            ("openai/o3", 6),
            ("openai/gpt-4o", 7),
            ("openai/gpt-4o-mini", 8),
            ("deepseek/deepseek-chat", 9)
        ]

        var matched: [Int: [String: Double]] = [:]
        for m in models {
            guard let id = m["id"] as? String,
                  let pricing = m["pricing"] as? [String: Any] else { continue }
            for t in targets where matched[t.kind] == nil && id.hasPrefix(t.prefix) {
                let pIn = (Double("\(pricing["prompt"] ?? "")") ?? 0) * 1_000_000
                let pOut = (Double("\(pricing["completion"] ?? "")") ?? 0) * 1_000_000
                let pCR = (Double("\(pricing["input_cache_read"] ?? "")") ?? 0) * 1_000_000
                let pCW = (Double("\(pricing["input_cache_write"] ?? "")") ?? 0) * 1_000_000
                guard pIn > 0 || pOut > 0 else { continue }
                matched[t.kind] = [
                    "kind": Double(t.kind),
                    "in": pIn,
                    "out": pOut,
                    "cc": pCW > 0 ? pCW : pIn * 1.25,
                    "cr": pCR > 0 ? pCR : pIn * 0.1
                ]
            }
        }

        let rows = Array(matched.values)
        guard !rows.isEmpty else { return }
        applyRatesPayload(rows)
        if let encoded = try? JSONSerialization.data(withJSONObject: rows) {
            let defaults = UserDefaults.standard
            defaults.set(encoded, forKey: "cachedModelRatesJSON")
            defaults.set(Date().timeIntervalSince1970, forKey: "modelRatesSyncedAt")
        }
    }

    func triggerAdditionPreview() {
        let step = 1_248
        let targetTotal = todayTokens + step
        let targetActive = todayActiveTokens + step
        demoBonus += step
        animatePaperAddition(delta: step, activeDelta: step, newTotal: targetTotal, newActive: targetActive)

        demoResetTask?.cancel()
        demoResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4.5))
            guard !Task.isCancelled else { return }
            self?.demoBonus = 0
            await self?.refresh()
        }
    }

    private func animatePaperAddition(delta: Int, activeDelta: Int, newTotal: Int, newActive: Int) {
        lastDelta = delta
        lastActiveDelta = activeDelta
        committedTotal = newTotal
        committedActiveTotal = newActive

        if Defaults[.showTokenDeltaFlash] {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                isShowingDeltaFlash = true
            }
            flashHideTask?.cancel()
            flashHideTask = Task { [weak self] in
                // Phase 1: hold `delta +` so user reads the incoming tokens before flight & commit
                try? await Task.sleep(for: .milliseconds(1150))
                guard !Task.isCancelled, let self else { return }
                // Phase 2: merge upward, trigger emerald commit glow, and flip the counter digits
                withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
                    self.isShowingDeltaFlash = false
                    self.isCommitGlowActive = true
                    self.todayTokens = self.committedTotal
                    self.todayActiveTokens = self.committedActiveTotal
                }
                // Phase 2b: Red impact glow curve — ramp up (260ms) -> hold at peak bright red (550ms) -> smooth decay (1150ms)
                self.impactGlowTask?.cancel()
                self.impactGlowTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    withAnimation(.timingCurve(0.25, 0.1, 0.25, 1.0, duration: 0.26)) {
                        self.impactGlowIntensity = 1.0
                    }
                    try? await Task.sleep(for: .milliseconds(810)) // 260ms rise + 550ms peak hold
                    guard !Task.isCancelled else { return }
                    withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 1.15)) {
                        self.impactGlowIntensity = 0.0
                    }
                }
                try? await Task.sleep(for: .milliseconds(480))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.32)) {
                    self.isCommitGlowActive = false
                }
            }
        } else {
            todayTokens = newTotal
            todayActiveTokens = newActive
        }
    }

    func refreshNow() {
        Task { await refresh() }
    }

    private static var realHomeURL: URL? {
        guard let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir else { return nil }
        return URL(fileURLWithPath: String(cString: dir))
    }

    private func refresh() async {
        guard let homePath = Self.realHomeURL?.path else { return }

        let isInitial = !hasCompletedInitialScan
        let result = await Task.detached(priority: isInitial ? .userInitiated : .utility) {
            Self.runCppScanner(homePath: homePath)
        }.value

        let apiKey = Defaults[.openRouterApiKey].trimmingCharacters(in: .whitespacesAndNewlines)
        if apiKey.isEmpty {
            openRouterToday = 0
            openRouterWeek = 0
            openRouterMonth = 0
            openRouterDailyByDate = [:]
            openRouterStatus = "Not configured"
        } else if openRouterPollCounter % 5 == 0 || isInitial {
            await pollOpenRouter(apiKey: apiKey)
        }
        openRouterPollCounter += 1

        lastScanHasFiles = result.scannedFiles > 0 || !apiKey.isEmpty

        let targetToday = result.todayTokens + openRouterToday + demoBonus
        let targetActive = result.todayActiveTokens + openRouterToday + demoBonus

        if hasCompletedInitialScan && targetToday > max(todayTokens, committedTotal) {
            let delta = targetToday - max(todayTokens, committedTotal)
            let actDelta = max(0, targetActive - max(todayActiveTokens, committedActiveTotal))
            isStreaming = true
            streamingHideTask?.cancel()
            streamingHideTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(4.5))
                guard !Task.isCancelled else { return }
                self?.isStreaming = false
            }
            animatePaperAddition(delta: delta, activeDelta: actDelta, newTotal: targetToday, newActive: targetActive)
        } else if !isShowingDeltaFlash {
            todayTokens = targetToday
            todayActiveTokens = targetActive
            committedTotal = targetToday
            committedActiveTotal = targetActive
        }
        todayClaudeTokens = result.todayClaude
        todayCodexTokens = result.todayCodex
        todayAntigravityTokens = result.todayAntigravity
        todayOpenRouterTokens = openRouterToday
        todayCacheHitPercent = result.cacheHitPercent
        weekTokens = result.weekTokens + openRouterWeek
        weekActiveTokens = result.weekActiveTokens + openRouterWeek
        monthTokens = result.monthTokens + openRouterMonth
        monthActiveTokens = result.monthActiveTokens + openRouterMonth
        todayCostUSD = result.todayCostUSD
        weekCostUSD = result.weekCostUSD
        monthCostUSD = result.monthCostUSD
        if !result.topModel.isEmpty {
            detectedModelName = result.topModel
        }
        let defaults = UserDefaults.standard
        defaults.set(result.todayTokens + openRouterToday, forKey: "cached_todayTokens")
        defaults.set(result.todayActiveTokens + openRouterToday, forKey: "cached_todayActiveTokens")
        defaults.set(result.weekTokens + openRouterWeek, forKey: "cached_weekTokens")
        defaults.set(result.weekActiveTokens + openRouterWeek, forKey: "cached_weekActiveTokens")
        defaults.set(result.monthTokens + openRouterMonth, forKey: "cached_monthTokens")
        defaults.set(result.monthActiveTokens + openRouterMonth, forKey: "cached_monthActiveTokens")
        fiveHourTokens = result.fiveHourTokens
        fiveHourWeightedTokens = result.fiveHourWeighted
        fiveHourResetDate = result.fiveHourResetDate
        if let learned = result.learnedFiveHourLimit {
            calibratedFiveHourLimit = learned
        }
        streakDays = result.streakDays

        let dayKeyFmt = DateFormatter()
        dayKeyFmt.dateFormat = "yyyy-MM-dd"
        dailySeries30 = result.series30.map { pt in
            let orTokens = openRouterDailyByDate[dayKeyFmt.string(from: pt.date)] ?? 0
            if orTokens == 0 { return pt }
            return DailyTokenPoint(
                id: pt.id,
                date: pt.date,
                label: pt.label,
                total: pt.total + orTokens,
                activeTotal: pt.activeTotal + orTokens,
                claude: pt.claude,
                codex: pt.codex,
                antigravity: pt.antigravity,
                costUSD: pt.costUSD
            )
        }

        var activeSources: [String] = []
        if result.todayClaude > 0 { activeSources.append("Claude") }
        if result.todayCodex > 0 { activeSources.append("Codex") }
        if result.todayAntigravity > 0 { activeSources.append("Antigravity") }
        if openRouterToday > 0 { activeSources.append("OpenRouter") }
        activeSourceLabel = activeSources.isEmpty ? "Claude + Antigravity" : activeSources.joined(separator: " + ")
        hasCompletedInitialScan = true
        await syncLeaderboardIfNeeded()
    }

    private func pollOpenRouter(apiKey: String) async {
        // 1. Try Provisioning/Activity endpoint for exact token counts per day
        if let url = URL(string: "https://openrouter.ai/api/v1/activity") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rows = json["data"] as? [[String: Any]] {
                let cal = Calendar.current
                let now = Date()
                let fmt = DateFormatter()
                fmt.dateFormat = "yyyy-MM-dd"
                let todayKey = fmt.string(from: now)
                let cutoff7 = fmt.string(from: cal.date(byAdding: .day, value: -6, to: now) ?? now)
                let cutoff30 = fmt.string(from: cal.date(byAdding: .day, value: -29, to: now) ?? now)

                var dToday = 0, dWeek = 0, dMonth = 0
                var byDate: [String: Int] = [:]
                for row in rows {
                    let dateStr = String((row["date"] as? String ?? "").prefix(10))
                    let prompt = row["prompt_tokens"] as? Int ?? 0
                    let comp = row["completion_tokens"] as? Int ?? 0
                    let reason = row["reasoning_tokens"] as? Int ?? 0
                    let tot = prompt + comp + reason
                    guard !dateStr.isEmpty, tot > 0 else { continue }
                    byDate[dateStr, default: 0] += tot
                    if dateStr == todayKey { dToday += tot }
                    if dateStr >= cutoff7 { dWeek += tot }
                    if dateStr >= cutoff30 { dMonth += tot }
                }
                openRouterToday = dToday
                openRouterWeek = dWeek
                openRouterMonth = dMonth
                openRouterDailyByDate = byDate
                openRouterStatus = "Connected (exact tokens)"
                return
            }
        }

        // 2. Fallback to /auth/key (works with standard sk-or-v1 API keys)
        if let url = URL(string: "https://openrouter.ai/api/v1/auth/key") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 8
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse {
                if http.statusCode == 200,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let d = json["data"] as? [String: Any] {
                    let usdDay = d["usage_daily"] as? Double ?? 0
                    let usdWeek = d["usage_weekly"] as? Double ?? usdDay
                    let usdMonth = d["usage_monthly"] as? Double ?? usdWeek
                    // Convert USD spend to estimated tokens (~$3 / 1M blended tokens)
                    let estPerUsd = 333_333.0
                    let dToday = Int((usdDay * estPerUsd).rounded())
                    openRouterToday = dToday
                    openRouterWeek = Int((usdWeek * estPerUsd).rounded())
                    openRouterMonth = Int((usdMonth * estPerUsd).rounded())
                    let fmt = DateFormatter()
                    fmt.dateFormat = "yyyy-MM-dd"
                    openRouterDailyByDate = dToday > 0 ? [fmt.string(from: Date()): dToday] : [:]
                    openRouterStatus = String(format: "Connected ($%.3f today est.)", usdDay)
                } else {
                    openRouterStatus = "Auth error (HTTP \(http.statusCode))"
                }
            } else {
                openRouterStatus = "Network error"
            }
        }
    }

    private struct ScanResult: Sendable {
        let scannedFiles: Int
        let todayTokens: Int
        let todayActiveTokens: Int
        let todayClaude: Int
        let todayCodex: Int
        let todayAntigravity: Int
        let cacheHitPercent: Int
        let weekTokens: Int
        let weekActiveTokens: Int
        let monthTokens: Int
        let monthActiveTokens: Int
        let todayCostUSD: Double
        let weekCostUSD: Double
        let monthCostUSD: Double
        let topModel: String
        let fiveHourTokens: Int
        let fiveHourWeighted: Int
        let fiveHourResetDate: Date?
        let learnedFiveHourLimit: Int?
        let streakDays: Int
        let series30: [DailyTokenPoint]
    }

    nonisolated private static func runCppScanner(homePath: String) -> ScanResult {
        let now = Date()
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let startOf7d = cal.date(byAdding: .day, value: -6, to: startOfToday) ?? startOfToday
        let startOf30d = cal.date(byAdding: .day, value: -29, to: startOfToday) ?? startOfToday
        var dayStarts: [Int64] = []
        dayStarts.reserveCapacity(31)
        for offset in 0...30 {
            let d = cal.date(byAdding: .day, value: offset, to: startOf30d) ?? startOf30d
            dayStarts.append(Int64(d.timeIntervalSince1970))
        }

        var raw = CTokenScanResult()
        homePath.withCString { cHome in
            dayStarts.withUnsafeBufferPointer { buf in
                token_scanner_scan(
                    cHome,
                    Int64(now.timeIntervalSince1970),
                    Int64(startOfToday.timeIntervalSince1970),
                    Int64(startOf7d.timeIntervalSince1970),
                    buf.baseAddress,
                    &raw
                )
            }
        }

        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d"
        var series: [DailyTokenPoint] = []
        series.reserveCapacity(30)

        withUnsafePointer(to: &raw.series30) { tuplePtr in
            let buf = UnsafeRawPointer(tuplePtr).assumingMemoryBound(to: CDailyTokenBucket.self)
            for idx in 0..<30 {
                let b = buf[idx]
                let day = Date(timeIntervalSince1970: TimeInterval(b.day_start_epoch))
                let label = idx == 29 ? "Today" : fmt.string(from: day)
                series.append(DailyTokenPoint(
                    id: "\(idx)",
                    date: day,
                    label: label,
                    total: Int(b.total),
                    activeTotal: Int(b.active_total),
                    claude: Int(b.claude),
                    codex: Int(b.codex),
                    antigravity: Int(b.antigravity),
                    costUSD: b.cost_usd
                ))
            }
        }

        let resetDate: Date? = raw.earliest_five_hour_epoch > 0
            ? Date(timeIntervalSince1970: TimeInterval(raw.earliest_five_hour_epoch + 5 * 3600))
            : nil
        let learnedLimit: Int? = raw.learned_five_hour_limit > 0
            ? Int(raw.learned_five_hour_limit)
            : nil

        let topModelStr = withUnsafePointer(to: raw.top_model) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 32) { String(cString: $0) }
        }

        return ScanResult(
            scannedFiles: Int(raw.scanned_file_count),
            todayTokens: Int(raw.today_tokens),
            todayActiveTokens: Int(raw.today_active_tokens),
            todayClaude: Int(raw.today_claude),
            todayCodex: Int(raw.today_codex),
            todayAntigravity: Int(raw.today_antigravity),
            cacheHitPercent: Int(raw.today_cache_hit_percent),
            weekTokens: Int(raw.week_tokens),
            weekActiveTokens: Int(raw.week_active_tokens),
            monthTokens: Int(raw.month_tokens),
            monthActiveTokens: Int(raw.month_active_tokens),
            todayCostUSD: raw.today_cost_usd,
            weekCostUSD: raw.week_cost_usd,
            monthCostUSD: raw.month_cost_usd,
            topModel: topModelStr,
            fiveHourTokens: Int(raw.five_hour_tokens),
            fiveHourWeighted: Int(raw.five_hour_weighted),
            fiveHourResetDate: resetDate,
            learnedFiveHourLimit: learnedLimit,
            streakDays: Int(raw.streak_days),
            series30: series
        )
    }

    private static let decimalFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        return f
    }()

    static func formatCompact(_ count: Int) -> String {
        decimalFormatter.string(from: NSNumber(value: count)) ?? "\(count)"
    }

    static func formatClosedNotch(_ count: Int) -> String {
        guard count >= 10_000_000 else {
            return formatCompact(count)
        }
        var exp = Int(floor(log10(Double(count))))
        var mantissa = Double(count) / pow(10.0, Double(exp))
        if (mantissa * 100).rounded() >= 1000 {
            exp += 1
            mantissa = 1.0
        }
        let superscripts: [Character: Character] = [
            "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴",
            "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹"
        ]
        let expStr = String(String(exp).map { superscripts[$0] ?? $0 })
        return String(format: "%.2f×10%@", mantissa, expStr)
    }
}
