import AppKit

/// Only used when two pet windows overlap — routes clicks to the correct sprite.
/// Drag and right-click are handled entirely by PetHostingView directly.
@MainActor
public final class GlobalMouseRouter {
    public struct PetEntry {
        let window: PetWindow
        let hostingView: PetHostingView
    }

    private var entries: [PetEntry] = []
    private var globalMonitor: Any?
    private var mouseDownScreenPt: NSPoint = .zero
    private var pendingEntry: PetEntry?
    private var movedDuringPress = false

    public init() {}

    public func register(window: PetWindow, hostingView: PetHostingView) {
        entries.append(PetEntry(window: window, hostingView: hostingView))
    }

    public func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [weak self] event in
            Task { @MainActor [weak self] in self?.handle(event) }
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            mouseDownScreenPt = event.locationInScreen
            movedDuringPress = false
            pendingEntry = entry(at: mouseDownScreenPt)

        case .leftMouseDragged:
            let pt = event.locationInScreen
            if abs(pt.x - mouseDownScreenPt.x) > 2 || abs(pt.y - mouseDownScreenPt.y) > 2 {
                movedDuringPress = true
            }

        case .leftMouseUp:
            defer { pendingEntry = nil }
            guard let entry = pendingEntry, !movedDuringPress else { return }
            let windowPt = entry.window.convertPoint(fromScreen: mouseDownScreenPt)
            entry.hostingView.receiveClick(locationInWindow: windowPt)

        default: break
        }
    }

    private func entry(at screenPt: NSPoint) -> PetEntry? {
        for entry in entries.reversed() {
            let windowPt = entry.window.convertPoint(fromScreen: screenPt)
            let viewPt = entry.hostingView.convert(windowPt, from: nil)
            if entry.hostingView.isHitOnSprite(viewPt) {
                return entry
            }
        }
        return nil
    }
}

extension NSEvent {
    var locationInScreen: NSPoint {
        if let w = window {
            return NSPoint(x: w.frame.origin.x + locationInWindow.x,
                           y: w.frame.origin.y + locationInWindow.y)
        }
        return locationInWindow
    }
}
