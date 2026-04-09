import AppKit

public struct HeartParticle: Identifiable {
    public let id = UUID()
    public var x: CGFloat
    public var y: CGFloat
    public var vx: CGFloat
    public var vy: CGFloat
    public var alpha: CGFloat
    public var size: CGFloat
    public var life: Int
}

@MainActor
public final class PetAnimator: ObservableObject {
    @Published public var jumpOffset: CGFloat = 0
    @Published public var hearts: [HeartParticle] = []
    @Published public var currentImage: NSImage

    public let character: PetCharacter

    public private(set) var isJumping = false
    public private(set) var isHappy = false
    public private(set) var isBlinking = false
    private var tapCount = 0

    private var timer: Timer?
    private var jumpTick: Int = 0
    private var happyTick: Int = 0
    private var blinkCountdown: Int = 0
    private var blinkClosedTick: Int = 0

    public init(character: PetCharacter) {
        self.character = character
        self.currentImage = character.blinkImage
        blinkCountdown = randomBlinkInterval()
        startLoop()
    }

    private func randomBlinkInterval() -> Int {
        return Int.random(in: 120...300)
    }

    private func startLoop() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.onTick() }
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func onTick() {
        // Blink
        if !isBlinking {
            blinkCountdown -= 1
            if blinkCountdown <= 0 {
                isBlinking = true
                blinkClosedTick = 0
            }
        } else {
            blinkClosedTick += 1
            if blinkClosedTick >= 3 {
                isBlinking = false
                blinkCountdown = randomBlinkInterval()
            }
        }

        // Jump
        if isJumping {
            jumpTick += 1
            jumpOffset = -sin(CGFloat(jumpTick) / 10.0 * .pi) * 50
            if jumpTick >= 10 {
                isJumping = false
                jumpOffset = 0
                jumpTick = 0
            }
        }

        // Happy timeout
        if isHappy {
            happyTick += 1
            if happyTick >= 120 {
                isHappy = false
                happyTick = 0
            }
        }

        // Resolve image: blinkImage = open eyes (normal), idleImage = closed eyes
        currentImage = isBlinking ? character.idleImage : character.blinkImage

        // Update hearts
        hearts = hearts.compactMap { h in
            var h = h
            h.x += h.vx
            h.y += h.vy
            h.alpha -= 0.006
            h.life -= 1
            return h.life > 0 ? h : nil
        }
    }

    public func triggerInteraction() {
        guard !isJumping else { return }
        tapCount += 1
        triggerJump()
        if tapCount >= 20 {
            tapCount = 0
            triggerHearts()
        }
    }

    public func triggerProximityJump() {
        guard !isJumping else { return }
        isJumping = true
        jumpTick = 0
    }

    public func triggerProximityHearts() {
        for _ in 0..<3 {
            hearts.append(HeartParticle(
                x: CGFloat.random(in: 80...220),
                y: CGFloat.random(in: 40...140),
                vx: CGFloat.random(in: -1.5...1.5),
                vy: -CGFloat.random(in: 2.0...3.5),
                alpha: 1.0,
                size: CGFloat.random(in: 12...22),
                life: Int.random(in: 150...200)
            ))
        }
    }

    private func triggerJump() {
        isJumping = true
        jumpTick = 0
    }

    private func triggerHearts() {
        isHappy = true
        happyTick = 0
        for _ in 0..<5 {
            hearts.append(HeartParticle(
                x: CGFloat.random(in: 80...220),
                y: CGFloat.random(in: 60...180),
                vx: CGFloat.random(in: -1.5...1.5),
                vy: -CGFloat.random(in: 1.5...3.0),
                alpha: 1.0,
                size: CGFloat.random(in: 16...28),
                life: Int.random(in: 150...200)
            ))
        }
    }
}
