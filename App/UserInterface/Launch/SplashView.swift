// SPDX-License-Identifier: GPL-2.0-or-later
//
// Loading screen shown while PhantomSign starts. The native launch screen
// (Info.plist `UILaunchScreen`) is only a plain black frame; this SwiftUI view
// takes over seamlessly on the same black background.

import Logging
import SwiftUI

enum SplashTiming {
    /// How long the loading screen stays at least visible. The actual time can
    /// be longer only if loading the library takes longer than this.
    static let standard: Duration = .milliseconds(1500)
    /// Upper limit for the launch-argument override used by UI tests.
    static let maximumOverride: Duration = .seconds(10)
}

/// Shows the loading screen until the app data is loaded, then the main tabs.
struct AppRootView: View {
    let splashDuration: Duration
    /// false in UI-test screenshot mode: the loading screen is then drawn
    /// without continuous animation, so XCTest sees the app as idle.
    var isMotionAllowed = true

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isReady = false

    var body: some View {
        ZStack {
            if isReady {
                RootTabView()
                    .transition(.opacity)
            } else {
                SplashView(isMotionAllowed: isMotionAllowed)
                    .transition(isCalm ? .opacity : .opacity.combined(with: .scale(scale: 1.06)))
                    .zIndex(1)
            }
        }
        .task { await finishLaunch() }
    }

    private func finishLaunch() async {
        guard !isReady else { return }
        let clock = ContinuousClock()
        let started = clock.now
        // Real work: load the library index and the download history.
        await environment.loadData()
        let loading = started.duration(to: clock.now)
        // Keep the loading screen up for the rest of the minimum time only.
        // Task.sleep suspends; it never blocks the main thread.
        let remaining = splashDuration - loading
        if remaining > .zero {
            try? await Task.sleep(for: remaining)
        }
        let shown = started.duration(to: clock.now)
        PSLogger.shared.log(.info, .app, "Loading screen shown for \(Self.milliseconds(shown)) ms (data loaded in \(Self.milliseconds(loading)) ms)")
        withAnimation(.easeInOut(duration: isCalm ? 0.2 : 0.45)) {
            isReady = true
        }
    }

    private var isCalm: Bool { reduceMotion || !isMotionAllowed }

    private static func milliseconds(_ duration: Duration) -> Int64 {
        let parts = duration.components
        return parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000
    }
}

struct SplashView: View {
    var isMotionAllowed = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    /// Reduce Motion (or test screenshot mode): no moving waves, no rotating ring.
    private var isCalm: Bool { reduceMotion || !isMotionAllowed }

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
            SplashWaves(isAnimated: !isCalm)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                Image("BrandGlyph")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 210, height: 210)
                    .shadow(color: PSColor.accent.opacity(0.35), radius: 30)
                    .scaleEffect(hasAppeared || isCalm ? 1 : 0.9)

                (Text("Phantom").foregroundStyle(Color.white)
                    + Text("Sign").foregroundStyle(PSGradient.splashWordmark))
                    .font(.system(size: 42, weight: .heavy).italic())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.top, 8)

                Text("v\(AppInfo.version)")
                    .font(.system(.title3, design: .rounded).weight(.medium))
                    .foregroundStyle(PSColor.textSecondary)
                    .padding(.top, 6)

                SplashSpinner(isAnimated: !isCalm)
                    .frame(width: 40, height: 40)
                    .padding(.top, 44)

                Text("Starting…")
                    .font(.psCallout)
                    .foregroundStyle(PSColor.textPrimary.opacity(0.85))
                    .padding(.top, 16)
                Spacer()
                Spacer()
            }
            .padding(.horizontal, 32)
            .opacity(hasAppeared ? 1 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("PhantomSign, version \(AppInfo.version). Starting.")
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("screen.splash")
        .onAppear {
            withAnimation(.easeOut(duration: isCalm ? 0.15 : 0.6)) {
                hasAppeared = true
            }
        }
    }
}

/// Circular violet loading indicator. With Reduce Motion it does not rotate.
private struct SplashSpinner: View {
    let isAnimated: Bool

    var body: some View {
        TimelineView(.animation(paused: !isAnimated)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate
            let angle = isAnimated ? (seconds.truncatingRemainder(dividingBy: 1.1) / 1.1) * 360 : 0
            ZStack {
                Circle()
                    .stroke(PSColor.accent.opacity(0.18), lineWidth: 4)
                Circle()
                    .trim(from: 0.0, to: 0.7)
                    .stroke(
                        AngularGradient(
                            colors: [PSColor.accent.opacity(0.0), PSColor.accent, PSColor.accentGlow],
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(252)
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(angle))
                    .shadow(color: PSColor.accent.opacity(0.7), radius: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Soft violet light waves at the top and bottom edge of the screen.
private struct SplashWaves: View {
    let isAnimated: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimated)) { timeline in
            let time = isAnimated ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                drawWave(in: &context, size: size, baseline: 0.13, amplitude: 0.05, phase: time * 0.35, fromTop: true)
                drawWave(in: &context, size: size, baseline: 0.88, amplitude: 0.045, phase: 1.7 - time * 0.3, fromTop: false)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawWave(in context: inout GraphicsContext, size: CGSize, baseline: CGFloat, amplitude: CGFloat, phase: Double, fromTop: Bool) {
        let line = wavePath(size: size, baseline: baseline, amplitude: amplitude, phase: phase)
        let second = wavePath(size: size, baseline: baseline + (fromTop ? 0.025 : -0.025), amplitude: amplitude * 0.8, phase: phase + 0.9)

        // Glowing fill between the screen edge and the wave.
        var area = line
        let edgeY = fromTop ? 0 : size.height
        area.addLine(to: CGPoint(x: size.width, y: edgeY))
        area.addLine(to: CGPoint(x: 0, y: edgeY))
        area.closeSubpath()
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 28))
            layer.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x6A3FE0).opacity(0.0), Color(hex: 0x8A4DFF).opacity(0.38)]),
                    startPoint: CGPoint(x: 0, y: size.height * baseline),
                    endPoint: CGPoint(x: size.width, y: size.height * baseline)
                )
            )
        }

        // Bright edges with a soft halo.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 10))
            layer.stroke(line, with: .color(PSColor.accent.opacity(0.55)), lineWidth: 7)
        }
        context.stroke(line, with: .color(PSColor.accentGlow.opacity(0.55)), lineWidth: 1.5)
        context.stroke(second, with: .color(PSColor.accent.opacity(0.3)), lineWidth: 1)
    }

    private func wavePath(size: CGSize, baseline: CGFloat, amplitude: CGFloat, phase: Double) -> Path {
        var path = Path()
        let steps = 48
        for step in 0...steps {
            let progress = Double(step) / Double(steps)
            let point = CGPoint(
                x: size.width * CGFloat(progress),
                y: size.height * (baseline + amplitude * CGFloat(sin(progress * .pi * 1.6 + phase)))
            )
            if step == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }
}

#Preview {
    SplashView()
}
