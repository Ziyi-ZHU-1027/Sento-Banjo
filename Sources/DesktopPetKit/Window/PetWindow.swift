import AppKit
import SwiftUI

public final class PetHostingView: NSHostingView<AnyView> {
    public var alphaMap: [[Bool]] = []
    public let spriteSize: Int = 32
    public let displaySize: CGFloat = 320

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

    public func receiveClick(locationInWindow: NSPoint) {
        let syntheticDown = NSEvent.mouseEvent(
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
        let syntheticUp = NSEvent.mouseEvent(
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
        super.mouseDown(with: syntheticDown)
        super.mouseUp(with: syntheticUp)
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
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}
