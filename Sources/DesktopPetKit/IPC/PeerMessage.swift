import Foundation

public enum PetIdentity: String, Codable {
    case banjo
    case sento
}

public struct PeerMessage: Codable {
    public let identity: PetIdentity
    public let windowCenterX: Double
    public let windowCenterY: Double
    public let isDragging: Bool

    public init(identity: PetIdentity, x: Double, y: Double, isDragging: Bool = false) {
        self.identity = identity
        self.windowCenterX = x
        self.windowCenterY = y
        self.isDragging = isDragging
    }
}
