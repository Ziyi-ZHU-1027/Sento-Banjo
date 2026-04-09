import Foundation

public enum PetIdentity: String, Codable {
    case banjo
    case sento
}

public struct PeerMessage: Codable {
    public let identity: PetIdentity
    public let windowCenterX: Double
    public let windowCenterY: Double

    public init(identity: PetIdentity, x: Double, y: Double) {
        self.identity = identity
        self.windowCenterX = x
        self.windowCenterY = y
    }
}
