//
//  OnboardingView.swift
//  boringNotch
//
//  Minimal Obsidian Glass 2-step setup wizard for Live AI Token Counter.
//

import Defaults
import LaunchAtLogin
import SwiftUI

enum OnboardingStep: Int, CaseIterable {
    case welcome = 0
    case privacy = 1
}

struct OnboardingView: View {
    @State var step: OnboardingStep = .welcome
    let onFinish: () -> Void
    let onOpenSettings: () -> Void

    @Default(.personalName) private var personalName
    @Default(.leaderboardHandle) private var leaderboardHandle
    @Default(.leaderboardSyncEnabled) private var leaderboardSyncEnabled

    private let accent = Color(red: 0.486, green: 0.549, blue: 1.0) // #7C8CFF

    var body: some View {
        ZStack {
            Color(red: 0.043, green: 0.047, blue: 0.063)
                .ignoresSafeArea()

            RadialGradient(
                colors: [accent.opacity(0.12), .clear],
                center: .top,
                startRadius: 10,
                endRadius: 340
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                stepHeader
                    .padding(.top, 28)
                    .padding(.horizontal, 32)

                Spacer(minLength: 16)

                Group {
                    switch step {
                    case .welcome:
                        identityStep
                    case .privacy:
                        privacyStep
                    }
                }
                .padding(.horizontal, 36)
                .transition(.opacity.combined(with: .move(edge: .trailing)))

                Spacer(minLength: 20)

                footerBar
                    .padding(.horizontal, 32)
                    .padding(.bottom, 26)
            }
        }
        .frame(width: 480, height: 460)
        .preferredColorScheme(.dark)
    }

    // MARK: - Header

    private var stepHeader: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(OnboardingStep.allCases, id: \.rawValue) { s in
                    Capsule()
                        .fill(s == step ? accent : Color.white.opacity(s.rawValue < step.rawValue ? 0.35 : 0.12))
                        .frame(width: s == step ? 22 : 8, height: 4)
                        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: step)
                }
            }
            Spacer()
            Text("Step \(step.rawValue + 1) of 2")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
            VStack(alignment: .leading, spacing: 12) {
                LaunchAtLogin.Toggle("Run at startup (Launch at login)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))

                Text("Recommended so your notch starts counting tokens automatically whenever you log in.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )
        }
    }

    // MARK: - Step 1: Identity

    private var identityStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Notch, Personalized")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.5)
                    .foregroundStyle(.white)
                Text("Choose the label shown in your closed notch and your handle for rankings.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.58))
            }

            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 6.5, height: 6.5)
                    Text(personalName.trimmingCharacters(in: .whitespaces).isEmpty ? "Mukund" : personalName)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.86))
                }
                .padding(.leading, 14)
                Spacer()
                Text("12,742,810")
                    .font(.system(size: 12.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.95))
                    .padding(.trailing, 14)
            }
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                    )
            )

            VStack(alignment: .leading, spacing: 12) {
                labeledField("Closed Notch Name", placeholder: "e.g. Mukund", text: $personalName)
                labeledField("Leaderboard Handle", placeholder: "e.g. @mukund604", text: $leaderboardHandle)
            }
        }
    }

    // MARK: - Step 2: Privacy & Leaderboard

    private var privacyStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Privacy First, Always")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.5)
                    .foregroundStyle(.white)
                Text("Claude Code, Antigravity, and Codex logs are parsed locally in C++. Your prompts and file paths never leave your Mac.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.58))
            }

            VStack(alignment: .leading, spacing: 12) {
                Toggle("Join Public Leaderboard (Opt-In)", isOn: $leaderboardSyncEnabled)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))

                Text(leaderboardSyncEnabled
                     ? "Only your handle, aggregate daily/weekly/monthly token counts, and streak are shared using a hashed device secret."
                     : "Local-only mode is active. Ranks will show only your own live row.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )
            VStack(alignment: .leading, spacing: 12) {
                LaunchAtLogin.Toggle("Run at startup (Launch at login)")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))

                Text("Recommended so your notch starts counting tokens automatically whenever you log in.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.75)
                    )
            )
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            if step != .welcome {
                Button("Back") {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        step = .welcome
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            }

            Spacer()

            Button {
                if step == .privacy {
                    Defaults[.hasCompletedTokenOnboarding] = true
                    TokenUsageManager.shared.refreshNow()
                    onFinish()
                } else {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        step = .privacy
                    }
                }
            } label: {
                Text(step == .privacy ? "Start Tracking" : "Continue")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(accent)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func labeledField(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.white.opacity(0.1), lineWidth: 0.5)
                        )
                )
        }
    }
}
