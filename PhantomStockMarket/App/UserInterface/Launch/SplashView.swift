// SPDX-License-Identifier: GPL-2.0-or-later
//
// Loading screen: app icon, wordmark and an animated chart line drawn in neon
// green. With Reduce Motion (or in UI-test mode) nothing moves continuously.

import SwiftUI

struct SplashView: View {
    var isMotionAllowed = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    private var isCalm: Bool { reduceMotion || !isMotionAllowed }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            RadialGradient(colors: [SMColor.highlight.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 360)
                .ignoresSafeArea()
            SplashTicker(isAnimated: !isCalm)
                .frame(height: 140)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 40)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                Image("BrandIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 200, height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
                    .shadow(color: SMColor.highlight.opacity(0.45), radius: 30)
                    .scaleEffect(hasAppeared || isCalm ? 1 : 0.88)

                (Text("Phantom").foregroundStyle(Color.white)
                    + Text("StockMarket").foregroundStyle(SMGradient.wordmark))
                    .font(.system(size: 36, weight: .heavy).italic())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.top, 22)

                Text("Börsenspiel · v\(AppInfo.version)")
                    .font(.system(.callout, design: .rounded).weight(.medium))
                    .foregroundStyle(SMColor.textSecondary)
                    .padding(.top, 6)

                Group {
                    if isCalm {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(SMColor.accent)
                    } else {
                        ProgressView()
                            .tint(SMColor.accent)
                            .controlSize(.large)
                    }
                }
                .frame(height: 36)
                .padding(.top, 40)

                Text("Märkte werden geöffnet …")
                    .font(.smCallout)
                    .foregroundStyle(SMColor.textPrimary.opacity(0.85))
                    .padding(.top, 14)
                Spacer()
                Spacer()
            }
            .padding(.horizontal, 28)
            .opacity(hasAppeared ? 1 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("PhantomStockMarket wird gestartet")
        .accessibilityIdentifier("screen.splash")
        .onAppear {
            withAnimation(.easeOut(duration: isCalm ? 0.15 : 0.6)) {
                hasAppeared = true
            }
        }
    }
}

/// A glowing zig-zag price line that scrolls slowly.
private struct SplashTicker: View {
    let isAnimated: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isAnimated)) { timeline in
            let time = isAnimated ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                var path = Path()
                let steps = 40
                for step in 0...steps {
                    let x = size.width * CGFloat(step) / CGFloat(steps)
                    let phase = Double(step) * 0.55 + time * 1.4
                    let trend = Double(step) / Double(steps)
                    let wobble = sin(phase) * 0.18 + sin(phase * 2.3) * 0.08
                    let y = size.height * CGFloat(0.85 - trend * 0.55 - wobble * 0.5)
                    if step == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: 10))
                    layer.stroke(path, with: .color(SMColor.accent.opacity(0.6)), lineWidth: 6)
                }
                context.stroke(path, with: .color(SMColor.accent.opacity(0.85)), lineWidth: 2)
            }
        }
        .opacity(0.55)
        .accessibilityHidden(true)
    }
}

#Preview {
    SplashView()
}
