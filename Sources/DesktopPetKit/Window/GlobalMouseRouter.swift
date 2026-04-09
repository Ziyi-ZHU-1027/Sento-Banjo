import AppKit

@MainActor
public final class GlobalMouseRouter {
    public struct PetEntry {
        let window: PetWindow
        let hostingView: PetHostingView
    }

    var entries: [PetEntry] = []
    private var eventMonitor: Any?
    private var activeEntry: PetEntry?
    private var mouseDownScreenPt: NSPoint = .zero
    private var isDragging = false

    public init() {}

    public func register(window: PetWindow, hostingView: PetHostingView) {
        entries.append(PetEntry(window: window, hostingView: hostingView))
    }

    public func start() {
        // Global monitor only — NSPanel with canBecomeKey=false never receives local events
        eventMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown]
        ) { [weak self] event in
            Task { @MainActor [weak self] in self?.handle(event) }
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .rightMouseDown:
            let screenPt = event.locationInScreen
            if let entry = entry(at: screenPt) {
                showQuitMenu(for: entry.window, at: screenPt)
            }

        case .leftMouseDown:
            mouseDownScreenPt = event.locationInScreen
            isDragging = false
            activeEntry = entry(at: mouseDownScreenPt)

        case .leftMouseDragged:
            guard let entry = activeEntry else { return }
            let loc = event.locationInScreen
            let dx = abs(loc.x - mouseDownScreenPt.x)
            let dy = abs(loc.y - mouseDownScreenPt.y)
            if dx > 1 || dy > 1, !isDragging {
                isDragging = true
                entry.window.orderFrontRegardless()
                entry.window.performDrag(with: event)
            }

        case .leftMouseUp:
            defer { activeEntry = nil }
            guard let entry = activeEntry, !isDragging else { return }
            let windowPt = entry.window.convertPoint(fromScreen: mouseDownScreenPt)
            entry.hostingView.receiveClick(locationInWindow: windowPt)

        default:
            break
        }
    }

    private func showQuitMenu(for window: PetWindow, at screenPt: NSPoint) {
        NSApp.activate(ignoringOtherApps: true)
        let menu = NSMenu()
        let quit = NSMenuItem(title: "退出桌宠", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        let windowPt = window.convertPoint(fromScreen: screenPt)
        menu.popUp(positioning: nil, at: windowPt, in: window.contentView)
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
        if let window = self.window {
            return NSPoint(
                x: window.frame.origin.x + locationInWindow.x,
                y: window.frame.origin.y + locationInWindow.y
            )
        }
        return locationInWindow
    }
}
