import AppKit
import SwiftUI

@MainActor
final class CelebrationOverlayController {
    private var window: NSWindow?
    private var dismissalTask: Task<Void, Never>?

    func show(on screen: NSScreen?, originInScreen: NSPoint, reduceMotion: Bool) {
        dismissalTask?.cancel()
        window?.orderOut(nil)

        let screen = screen ?? NSScreen.main
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = CGPoint(
            x: originInScreen.x - frame.minX,
            y: frame.maxY - originInScreen.y
        )
        let shower = MeteorShowerModel(
            canvasSize: frame.size,
            origin: origin,
            reduceMotion: reduceMotion
        )
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.contentView = NSHostingView(rootView: MeteorShowerView(model: shower))
        window.orderFrontRegardless()
        self.window = window

        dismissalTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 700 : 1_700))
            guard !Task.isCancelled else { return }
            window.orderOut(nil)
            if self.window === window {
                self.window = nil
            }
        }
    }

    func hide() {
        dismissalTask?.cancel()
        dismissalTask = nil
        window?.orderOut(nil)
        window = nil
    }
}

private struct MeteorShowerModel {
    struct Meteor: Identifiable {
        let id: Int
        let delay: Double
        let duration: Double
        let angleOffset: Double
        let laneOffset: CGFloat
        let tailLength: CGFloat
        let brightness: Double
    }

    let origin: CGPoint
    let directionAngle: Double
    let travelDistance: CGFloat
    let meteors: [Meteor]
    let reduceMotion: Bool
    let startedAt = Date()

    init(canvasSize: CGSize, origin: CGPoint, reduceMotion: Bool) {
        self.origin = origin
        self.reduceMotion = reduceMotion

        let fliesRight = origin.x <= canvasSize.width / 2
        let targetX = fliesRight ? canvasSize.width + 90 : -90
        let verticalMargin = min(150, canvasSize.height * 0.18)
        let targetY = CGFloat.random(
            in: verticalMargin...max(verticalMargin, canvasSize.height - verticalMargin)
        )
        let deltaX = targetX - origin.x
        let deltaY = targetY - origin.y
        directionAngle = atan2(Double(deltaY), Double(deltaX))
        travelDistance = hypot(deltaX, deltaY) + 120

        let count = reduceMotion ? 3 : Int.random(in: 7...9)
        meteors = (0..<count).map { index in
            Meteor(
                id: index,
                delay: reduceMotion ? Double(index) * 0.06 : Double.random(in: 0...0.26),
                duration: reduceMotion ? 0.42 : Double.random(in: 1.02...1.38),
                angleOffset: reduceMotion ? 0 : Double.random(in: -0.045...0.045),
                laneOffset: reduceMotion ? CGFloat(index - 1) * 6 : CGFloat.random(in: -25...25),
                tailLength: reduceMotion ? 10 : CGFloat.random(in: 34...62),
                brightness: reduceMotion ? 0.55 : Double.random(in: 0.58...0.90)
            )
        }
    }
}

private struct MeteorShowerView: View {
    let model: MeteorShowerModel

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
            Canvas { graphics, _ in
                let elapsed = context.date.timeIntervalSince(model.startedAt)
                for meteor in model.meteors {
                    draw(meteor, elapsed: elapsed, in: &graphics)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func draw(
        _ meteor: MeteorShowerModel.Meteor,
        elapsed: Double,
        in graphics: inout GraphicsContext
    ) {
        let rawProgress = (elapsed - meteor.delay) / meteor.duration
        guard rawProgress > 0, rawProgress < 1 else { return }

        let progress = CGFloat(rawProgress)
        let eased = 1 - pow(1 - progress, 3)
        let fade = pow(sin(Double.pi * rawProgress), 0.72) * meteor.brightness
        let travel = model.reduceMotion ? CGFloat(24) : model.travelDistance
        let angle = model.directionAngle + meteor.angleOffset
        let direction = CGVector(dx: cos(angle), dy: sin(angle))
        let normal = CGVector(dx: -direction.dy, dy: direction.dx)
        let headDistance = travel * eased
        let tailDistance = max(0, headDistance - meteor.tailLength)
        let laneOrigin = CGPoint(
            x: model.origin.x + normal.dx * meteor.laneOffset,
            y: model.origin.y + normal.dy * meteor.laneOffset
        )
        let head = CGPoint(
            x: laneOrigin.x + direction.dx * headDistance,
            y: laneOrigin.y + direction.dy * headDistance
        )
        let tail = CGPoint(
            x: laneOrigin.x + direction.dx * tailDistance,
            y: laneOrigin.y + direction.dy * tailDistance
        )

        var streak = Path()
        streak.move(to: tail)
        streak.addLine(to: head)

        graphics.stroke(
            streak,
            with: .linearGradient(
                Gradient(colors: [
                    .clear,
                    Color(red: 0.70, green: 0.88, blue: 1.00).opacity(fade * 0.34),
                    .white.opacity(fade)
                ]),
                startPoint: tail,
                endPoint: head
            ),
            style: StrokeStyle(
                lineWidth: model.reduceMotion ? 1.0 : 1.35,
                lineCap: .round
            )
        )

        let glowRadius: CGFloat = model.reduceMotion ? 1.6 : 2.4
        let glowRect = CGRect(
            x: head.x - glowRadius,
            y: head.y - glowRadius,
            width: glowRadius * 2,
            height: glowRadius * 2
        )
        graphics.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [.white.opacity(fade), .clear]),
                center: head,
                startRadius: 0,
                endRadius: glowRadius
            )
        )
    }
}
