import AppKit
import DesktopPetKit

extension PetCharacter {
    public static let banjo: PetCharacter = {
        PetCharacter(
            name: "Banjo",
            idleImage: loadBanjoImage("banjo_idle"),
            blinkImage: loadBanjoImage("banjo_blink")
        )
    }()

    private static func loadBanjoImage(_ name: String) -> NSImage {
        let subpath = "Assets.xcassets/\(name).imageset/\(name).png"
        guard let url = Bundle.module.url(forResource: subpath, withExtension: nil),
              let image = NSImage(contentsOf: url) else {
            fatalError("Could not load image: \(name)")
        }
        return image
    }
}
