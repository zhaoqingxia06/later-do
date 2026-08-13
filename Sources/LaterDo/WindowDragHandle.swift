import AppKit
import SwiftUI

struct WindowDragHandle: NSViewRepresentable {
    var onClick: (() -> Void)?
    var onDragStateChanged: ((Bool) -> Void)?
    var accessibilityText = "拖动移动待会办"

    func makeNSView(context: Context) -> DragHandleView {
        let view = DragHandleView()
        view.onClick = onClick
        view.onDragStateChanged = onDragStateChanged
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel(accessibilityText)
        return view
    }

    func updateNSView(_ nsView: DragHandleView, context: Context) {
        nsView.onClick = onClick
        nsView.onDragStateChanged = onDragStateChanged
        nsView.setAccessibilityLabel(accessibilityText)
    }
}

final class DragHandleView: NSView {
    var onClick: (() -> Void)?
    var onDragStateChanged: ((Bool) -> Void)?

    override var intrinsicContentSize: NSSize {
        NSSize(width: 28, height: 34)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func accessibilityPerformPress() -> Bool {
        guard let onClick else { return false }
        onClick()
        return true
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else {
            onClick?()
            return
        }

        let startMouse = NSEvent.mouseLocation
        let startOrigin = window.frame.origin
        onDragStateChanged?(true)
        NSCursor.closedHand.set()
        window.performDrag(with: event)
        let endMouse = NSEvent.mouseLocation
        let endOrigin = window.frame.origin
        let didDrag = hypot(endMouse.x - startMouse.x, endMouse.y - startMouse.y) >= 2
            || hypot(endOrigin.x - startOrigin.x, endOrigin.y - startOrigin.y) >= 2

        if didDrag {
            window.saveFrame(usingName: "LaterDoPanelFrame")
        } else {
            onClick?()
        }

        onDragStateChanged?(false)
        NSCursor.openHand.set()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
}

struct LongPressWindowDragHandle: NSViewRepresentable {
    var onClick: () -> Void
    var onHover: (Bool) -> Void
    var onDragStateChanged: (Bool) -> Void

    func makeNSView(context: Context) -> LongPressDragView {
        let view = LongPressDragView()
        configure(view)
        return view
    }

    func updateNSView(_ nsView: LongPressDragView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: LongPressDragView) {
        view.onClick = onClick
        view.onHover = onHover
        view.onDragStateChanged = onDragStateChanged
        view.toolTip = "悬浮展开，点击输入，长按拖动；⌘⇧Space 隐藏或显示"
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel("展开输入框；长按可移动待会办")
    }
}

final class LongPressDragView: NSView {
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    var onDragStateChanged: ((Bool) -> Void)?

    private var pressWorkItem: DispatchWorkItem?
    private var mouseDownLocation: NSPoint?
    private var windowOriginAtMouseDown: NSPoint?
    private var longPressRecognized = false
    private var maximumDistance: CGFloat = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(
            NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self
            )
        )
    }

    override func mouseEntered(with event: NSEvent) {
        onHover?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHover?(false)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else {
            onClick?()
            return
        }

        mouseDownLocation = NSEvent.mouseLocation
        windowOriginAtMouseDown = window.frame.origin
        longPressRecognized = false
        maximumDistance = 0

        let workItem = DispatchWorkItem { [weak self] in
            guard
                let self,
                self.mouseDownLocation != nil,
                self.maximumDistance <= 10
            else {
                return
            }
            self.longPressRecognized = true
            self.onDragStateChanged?(true)
            NSCursor.closedHand.set()
        }
        pressWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: workItem)
    }

    override func mouseDragged(with event: NSEvent) {
        guard
            let window,
            let startMouse = mouseDownLocation,
            let startOrigin = windowOriginAtMouseDown
        else {
            return
        }

        let currentMouse = NSEvent.mouseLocation
        let deltaX = currentMouse.x - startMouse.x
        let deltaY = currentMouse.y - startMouse.y
        maximumDistance = max(maximumDistance, hypot(deltaX, deltaY))

        guard longPressRecognized else { return }
        window.setFrameOrigin(
            NSPoint(x: startOrigin.x + deltaX, y: startOrigin.y + deltaY)
        )
    }

    override func mouseUp(with event: NSEvent) {
        pressWorkItem?.cancel()
        pressWorkItem = nil

        if longPressRecognized {
            window?.saveFrame(usingName: "LaterDoPanelFrame")
            onDragStateChanged?(false)
            NSCursor.openHand.set()
        } else if maximumDistance < 5 {
            onClick?()
        }

        mouseDownLocation = nil
        windowOriginAtMouseDown = nil
        longPressRecognized = false
        maximumDistance = 0
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
}
