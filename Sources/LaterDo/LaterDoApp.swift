import AppKit
import Carbon.HIToolbox
import SwiftUI

extension Notification.Name {
    static let laterDoMouseDown = Notification.Name("LaterDoMouseDown")
}

@main
struct LaterDoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: FocusablePanel?
    private let celebrationOverlay = CelebrationOverlayController()
    private var visibilityHotKey: EventHotKeyRef?
    private var hotKeyEventHandler: EventHandlerRef?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()
        showPanel()
        installVisibilityHotKey()
        installMouseDownMonitors()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let visibilityHotKey {
            UnregisterEventHotKey(visibilityHotKey)
        }
        if let hotKeyEventHandler {
            RemoveEventHandler(hotKeyEventHandler)
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
    }

    private func showPanel() {
        let panelSize = NSSize(
            width: LaterDoLayout.panelSize.width,
            height: LaterDoLayout.panelSize.height
        )
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: screenFrame.minX + 22,
            y: screenFrame.minY + 22
        )

        let panel = FocusablePanel(
            contentRect: NSRect(origin: origin, size: panelSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = FirstMouseHostingView(rootView: LaterDoRootView())
        panel.setFrameAutosaveName("LaterDoPanelFrame")
        if !panel.setFrameUsingName("LaterDoPanelFrame") {
            panel.setFrame(NSRect(origin: origin, size: panelSize), display: false)
        }

        let semicircleMigrationKey = "LaterDoSemicircleLayoutPositionAdjusted"
        if !UserDefaults.standard.bool(forKey: semicircleMigrationKey) {
            panel.setFrameOrigin(
                NSPoint(x: panel.frame.origin.x, y: panel.frame.origin.y + 142)
            )
            panel.saveFrame(usingName: "LaterDoPanelFrame")
            UserDefaults.standard.set(true, forKey: semicircleMigrationKey)
        }
        panel.orderFrontRegardless()

        self.panel = panel
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "退出待会办",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(
            withTitle: "撤销",
            action: Selector(("undo:")),
            keyEquivalent: "z"
        )

        let redoItem = editMenu.addItem(
            withTitle: "重做",
            action: Selector(("redo:")),
            keyEquivalent: "z"
        )
        redoItem.keyEquivalentModifierMask = [.command, .shift]

        editMenu.addItem(.separator())
        editMenu.addItem(
            withTitle: "剪切",
            action: #selector(NSText.cut(_:)),
            keyEquivalent: "x"
        )
        editMenu.addItem(
            withTitle: "复制",
            action: #selector(NSText.copy(_:)),
            keyEquivalent: "c"
        )
        editMenu.addItem(
            withTitle: "粘贴",
            action: #selector(NSText.paste(_:)),
            keyEquivalent: "v"
        )
        editMenu.addItem(.separator())
        editMenu.addItem(
            withTitle: "全选",
            action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a"
        )
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func installVisibilityHotKey() {
        let hotKeyID = EventHotKeyID(signature: 0x4C44544F, id: 1) // LDTO
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let delegatePointer = Unmanaged.passUnretained(self).toOpaque()
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }

                var receivedID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &receivedID
                )
                guard status == noErr, receivedID.signature == 0x4C44544F, receivedID.id == 1 else {
                    return OSStatus(eventNotHandledErr)
                }

                let delegate = Unmanaged<AppDelegate>
                    .fromOpaque(userData)
                    .takeUnretainedValue()
                DispatchQueue.main.async {
                    delegate.togglePanelVisibility()
                }
                return noErr
            },
            1,
            &eventType,
            delegatePointer,
            &hotKeyEventHandler
        )
        guard handlerStatus == noErr else { return }

        let registrationStatus = RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(cmdKey | shiftKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &visibilityHotKey
        )
        if registrationStatus != noErr, let hotKeyEventHandler {
            RemoveEventHandler(hotKeyEventHandler)
            self.hotKeyEventHandler = nil
        }
    }

    private func togglePanelVisibility() {
        guard let panel else { return }
        if panel.isVisible {
            celebrationOverlay.hide()
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
    }

    private func installMouseDownMonitors() {
        let mouseEvents: NSEvent.EventTypeMask = [
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown
        ]

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: mouseEvents
        ) { _ in
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .laterDoMouseDown,
                    object: nil,
                    userInfo: ["outsideApplication": true]
                )
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: mouseEvents
        ) { event in
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .laterDoMouseDown,
                    object: nil,
                    userInfo: ["outsideApplication": false]
                )
            }
            return event
        }
    }

    func celebrateCompletion(reduceMotion: Bool) {
        guard let panel else { return }
        let origin = NSPoint(
            x: panel.frame.minX + LaterDoLayout.iconCenterFromPanelTop.x,
            y: panel.frame.maxY - LaterDoLayout.iconCenterFromPanelTop.y
        )
        celebrationOverlay.show(
            on: panel.screen,
            originInScreen: origin,
            reduceMotion: reduceMotion
        )
    }
}

final class FocusablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }

        let selector: Selector?
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "a":
            selector = #selector(NSText.selectAll(_:))
        case "c":
            selector = #selector(NSText.copy(_:))
        case "v":
            selector = #selector(NSText.paste(_:))
        case "x":
            selector = #selector(NSText.cut(_:))
        default:
            selector = nil
        }

        if
            let selector,
            firstResponder?.tryToPerform(selector, with: nil) == true
        {
            return true
        }

        return super.performKeyEquivalent(with: event)
    }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}
