import AppKit
import DesktopPetKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: PetWindowController!
    private var router: GlobalMouseRouter!
    private var peer: PeerConnection!
    private var peerCenter: CGPoint?

    private enum TogetherState { case apart, chasing, together }
    private var togetherState: TogetherState = .apart
    private var togetherTick = 0
    private var chaseTick = 0
    private var stateTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screen = NSScreen.main!
        let frame = screen.visibleFrame
        let origin = NSPoint(x: frame.maxX - 340, y: frame.minY + 20)

        controller = PetWindowController(character: .banjo, position: origin)

        router = GlobalMouseRouter()
        router.register(window: controller.window, hostingView: controller.hostingView)
        router.start()

        peer = PeerConnection(identity: .banjo)
        peer.onPeerPosition = { [weak self] center in self?.peerCenter = center }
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
        peer.sendPosition(controller.windowCenter)
        guard let peerPos = peerCenter else { return }

        let myCenter = controller.windowCenter
        let dist = hypot(myCenter.x - peerPos.x, myCenter.y - peerPos.y) - 320

        switch togetherState {
        case .apart:
            if dist < 10 {
                togetherState = .together
                togetherTick = 0
                controller.animator.triggerProximityHearts()
            } else if dist > 350 {
                togetherState = .chasing
                chaseTick = 0
            }

        case .together:
            if dist > 30 { togetherState = .apart; return }
            togetherTick += 1
            if togetherTick % 4 == 0 {
                switch (togetherTick / 4) % 3 {
                case 0: controller.animator.triggerProximityHearts()
                case 1: controller.animator.triggerProximityJump()
                default: break
                }
            }

        case .chasing:
            if dist < 10 {
                togetherState = .together
                togetherTick = 0
                controller.animator.triggerProximityHearts()
                return
            }
            if dist < 350 { togetherState = .apart; return }
            chaseTick += 1
            if chaseTick % 3 == 0 {
                let dx = peerPos.x - myCenter.x
                let hopDist = min(20.0, dist * 0.4)
                let dir: CGFloat = dx > 0 ? 1 : -1
                let newOrigin = NSPoint(
                    x: controller.window.frame.origin.x + dir * hopDist,
                    y: controller.window.frame.origin.y
                )
                controller.window.setFrameOrigin(newOrigin)
                controller.animator.triggerProximityJump()
            }
        }
    }
}
