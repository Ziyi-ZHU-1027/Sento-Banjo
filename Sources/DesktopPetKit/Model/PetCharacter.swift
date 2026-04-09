import AppKit

public struct PetCharacter {
    public let name: String
    public let idleImage: NSImage
    public let blinkImage: NSImage

    public init(name: String, idleImage: NSImage, blinkImage: NSImage) {
        self.name = name
        self.idleImage = idleImage
        self.blinkImage = blinkImage
    }
}
