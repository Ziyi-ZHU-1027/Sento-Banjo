import AppKit
import DesktopPetKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: PetWindowController!
    private var router: GlobalMouseRouter!
    private var peer: PeerConnection!
    private var peerCenter: CGPoint?
    private var peerIsDragging = false
    private var selfIsDragging = false

    private enum TogetherState { case apart, chasing, together }
    private var togetherState: TogetherState = .apart
    private var togetherTick = 0
    private var chaseTick = 0
    private var stateTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let frame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let origin = NSPoint(x: frame.maxX - 680, y: frame.minY + 20)

        controller = PetWindowController(character: .sento, position: origin)
        controller.hostingView.onDragStateChanged = { [weak self] dragging in
            self?.selfIsDragging = dragging
        }

        router = GlobalMouseRouter()
        router.register(window: controller.window, hostingView: controller.hostingView)
        router.start()

        peer = PeerConnection(identity: .sento)
        peer.onPeerPosition = { [weak self] center, isDragging in
            self?.peerCenter = center
            self?.peerIsDragging = isDragging
        }
        peer.start()
        startStateLoop()
    }

    func applicationWillTerminate(_ notification: Notification) {
        peer.stop()
    }

    private func startStateLoop() {
        stateTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.updateState() }
        }
        RunLoop.main.add(stateTimer!, forMode: .common)
    }

    @MainActor
    private func updateState() {
        peer.sendPosition(controller.windowCenter, isDragging: selfIsDragging)
        guard let peerPos = peerCenter else { return }

        let myCenter = controller.windowCenter
        let dist = hypot(myCenter.x - peerPos.x, myCenter.y - peerPos.y) - 320

        switch togetherState {

        case .apart:
            if dist < 10 {
                togetherState = .together
                togetherTick = 0
            } else if dist > 30 && !selfIsDragging {
                togetherState = .chasing
                chaseTick = 0
            }

        case .together:
            if dist > 30 {
                togetherState = .apart
                return
            }
            togetherTick += 1
            if togetherTick % 4 == 0 {
                let cycle = (togetherTick / 4) % 3
                switch cycle {
                case 1: controller.animator.triggerProximityJump()
                case 2: controller.animator.triggerProximityHearts()
                default: break
                }
            }

        case .chasing:
            // If I'm being dragged, stop chasing
            if selfIsDragging {
                togetherState = .apart
                return
            }
            if dist < 10 {
                togetherState = .together
                togetherTick = 0
                return
            }
            if dist < 30 {
                togetherState = .apart
                return
            }
            chaseTick += 1
            if chaseTick % 3 == 0 {
                let dx = peerPos.x - myCenter.x
                let dy = peerPos.y - myCenter.y
                let hopDist = min(20.0, dist * 0.4)
                let angle = atan2(dy, dx)
                controller.window.setFrameOrigin(NSPoint(
                    x: controller.window.frame.origin.x + cos(angle) * hopDist,
                    y: controller.window.frame.origin.y + sin(angle) * hopDist
                ))
                controller.animator.triggerProximityJump()
            }
        }
    }
}
