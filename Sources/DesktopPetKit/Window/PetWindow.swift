import AppKit
import SwiftUI

public final class PetHostingView: NSHostingView<AnyView> {
    public var alphaMap: [[Bool]] = []
    public let spriteSize: Int = 32
    public let displaySize: CGFloat = 320

    private var mouseDownLocation: NSPoint = .zero
    private var isDragging = false

    public func isHitOnSprite(_ point: NSPoint) -> Bool {
        guard !alphaMap.isEmpty else { return true }
        let scale = CGFloat(spriteSize) / displaySize
        let px = Int(point.x * scale)
        let py = spriteSize - 1 - Int(point.y * scale)
        guard px >= 0, px < spriteSize, py >= 0, py < spriteSize else { return false }
        return alphaMap[px][py]
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard isHitOnSprite(point) else { return nil }
        return super.hitTest(point)
    }

    // MARK: - Mouse handling (drag vs click)

    public override func mouseDown(with event: NSEvent) {
        mouseDownLocation = event.locationInWindow
        isDragging = false
    }

    public override func mouseDragged(with event: NSEvent) {
        let loc = event.locationInWindow
        let dx = abs(loc.x - mouseDownLocation.x)
        let dy = abs(loc.y - mouseDownLocation.y)
        if dx > 1 || dy > 1 {
            isDragging = true
            window?.orderFrontRegardless()
            window?.performDrag(with: event)
        }
    }

    public override func mouseUp(with event: NSEvent) {
        guard !isDragging else { return }
        // Forward as tap to SwiftUI
        let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: mouseDownLocation,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )!
        super.mouseDown(with: down)
        super.mouseUp(with: event)
    }

    // Right click — show quit menu
    public override func rightMouseDown(with event: NSEvent) {
        NSApp.activate(ignoringOtherApps: true)
        let menu = NSMenu()
        let quit = NSMenuItem(title: "退出桌宠", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApp
        menu.addItem(quit)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    public func receiveClick(locationInWindow: NSPoint) {
        let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: locationInWindow,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        )!
        let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: locationInWindow,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window?.windowNumber ?? 0,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0
        )!
        super.mouseDown(with: down)
        super.mouseUp(with: up)
    }
}

public final class PetWindow: NSPanel {
    public init(size: CGSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .stationary]
        isMovableByWindowBackground = false
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        // Accept mouse events without becoming key
        acceptsMouseMovedEvents = true
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }
}
