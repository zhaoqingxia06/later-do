import SwiftUI

struct GlassBubbleEntryIcon: View {
    var body: some View {
        ZStack {
            liquidGlassShell

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            .white.opacity(0.025),
                            .clear,
                            .clear,
                            .black.opacity(0.018)
                        ],
                        center: UnitPoint(x: 0.32, y: 0.27),
                        startRadius: 0,
                        endRadius: 32
                    )
                )

            bubbleHighlights
        }
        .clipShape(Circle())
        .shadow(color: .white.opacity(0.12), radius: 1.4, x: -0.5, y: -0.5)
        .shadow(color: .black.opacity(0.18), radius: 3.2, y: 2)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var liquidGlassShell: some View {
        if #available(macOS 26.0, *) {
            Circle()
                .fill(.clear)
                .glassEffect(.clear, in: .circle)
                .opacity(0.20)
        } else {
            Circle()
                .fill(.ultraThinMaterial)
                .opacity(0.14)
        }
    }

    private var bubbleHighlights: some View {
        ZStack {
            Circle()
                .strokeBorder(
                    AngularGradient(
                        colors: [
                            .white.opacity(0.44),
                            .white.opacity(0.08),
                            .black.opacity(0.16),
                            .white.opacity(0.18),
                            .white.opacity(0.44)
                        ],
                        center: .center,
                        startAngle: .degrees(-120),
                        endAngle: .degrees(240)
                    ),
                    lineWidth: 1.0
                )
                .padding(0.8)

            Circle()
                .strokeBorder(.white.opacity(0.10), lineWidth: 0.45)
                .padding(2.4)

            Ellipse()
                .fill(
                    RadialGradient(
                        colors: [.white.opacity(0.34), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 9
                    )
                )
                .frame(width: 17, height: 7)
                .rotationEffect(.degrees(-34))
                .offset(x: -10, y: -12)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white.opacity(0.16), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 8
                    )
                )
                .frame(width: 13, height: 13)
                .offset(x: 12, y: 14)
        }
        .allowsHitTesting(false)
    }
}
