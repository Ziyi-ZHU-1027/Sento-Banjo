import AppKit

/// Routes clicks to the correct pet when windows overlap.
/// Drag and right-click are handled directly by PetHostingView.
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

    public init() {}

    public func register(window: PetWindow, hostingView: PetHostingView) {
        entries.append(PetEntry(window: window, hostingView: hostingView))
    }

    public func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp]
        ) { [weak self] event in
            Task { @MainActor [weak self] in self?.handle(event) }
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            let pt = event.locationInScreen
            mouseDownScreenPt = pt
            pendingEntry = entry(at: pt)

        case .leftMouseUp:
            guard let entry = pendingEntry else { return }
            pendingEntry = nil
            // Only forward click if mouse didn't move much (not a drag)
            let pt = event.locationInScreen
            let dx = abs(pt.x - mouseDownScreenPt.x)
            let dy = abs(pt.y - mouseDownScreenPt.y)
            guard dx < 4, dy < 4 else { return }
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
