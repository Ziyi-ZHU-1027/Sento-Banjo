import AppKit
import SwiftUI

public final class PetHostingView: NSHostingView<AnyView> {
    public var alphaMap: [[Bool]] = []
    public let spriteSize: Int = 32
    public let displaySize: CGFloat = 320
    public var onDragStateChanged: ((Bool) -> Void)?

    private var mouseDownLocation: NSPoint = .zero
    private var isDragging = false

    public func isHitOnSprite(_ point: NSPoint) -> Bool {
        guard !alphaMap.isEmpty else { return false }
        let scale = CGFloat(spriteSize) / displaySize
        let px = Int(point.x * scale)
        let py = spriteSize - 1 - Int(point.y * scale)
        guard px >= 0, px < spriteSize, py >= 0, py < spriteSize else { return false }
        return alphaMap[px][py]
    }

    // Only accept events on non-transparent pixels
    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard isHitOnSprite(point) else { return nil }
        return super.hitTest(point)
    }

    public override func mouseDown(with event: NSEvent) {
        mouseDownLocation = event.locationInWindow
        isDragging = false
    }

    public override func mouseDragged(with event: NSEvent) {
        let loc = event.locationInWindow
        let dx = abs(loc.x - mouseDownLocation.x)
        let dy = abs(loc.y - mouseDownLocation.y)
        if dx > 1 || dy > 1 {
            if !isDragging {
                isDragging = true
                onDragStateChanged?(true)
                window?.orderFrontRegardless()
            }
            window?.performDrag(with: event)
        }
    }

    public override func mouseUp(with event: NSEvent) {
        if isDragging {
            isDragging = false
            onDragStateChanged?(false)
            return
        }
        // Tap — forward to SwiftUI
        guard let wn = window?.windowNumber, wn != 0 else { return }
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: mouseDownLocation,
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: wn, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ) else { return }
        super.mouseDown(with: down)
        super.mouseUp(with: event)
    }

    public override func rightMouseDown(with event: NSEvent) {
        NSApp.activate(ignoringOtherApps: true)
        let menu = NSMenu()
        let quit = NSMenuItem(title: "退出桌宠", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApp
        menu.addItem(quit)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    public func receiveClick(locationInWindow: NSPoint) {
        guard let wn = window?.windowNumber, wn != 0 else { return }
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: locationInWindow,
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: wn, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: locationInWindow,
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: wn, context: nil, eventNumber: 0, clickCount: 1, pressure: 0
        ) else { return }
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
        // Allow clicks to pass through when hitTest returns nil
        ignoresMouseEvents = false
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }

    // If hitTest returns nil (transparent area), pass event to next window
    public override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            let pt = contentView?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            if contentView?.hitTest(pt) == nil {
                // Transparent pixel — let system pass event through
                return
            }
        }
        super.sendEvent(event)
    }
}
