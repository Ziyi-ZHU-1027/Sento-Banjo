import AppKit
import DesktopPetKit

extension PetCharacter {
    public static let sento: PetCharacter = {
        PetCharacter(
            name: "Sento",
            idleImage: loadSentoImage("sento_idle"),
            blinkImage: loadSentoImage("sento_blink")
        )
    }()

    private static func loadSentoImage(_ name: String) -> NSImage {
        let subpath = "Assets.xcassets/\(name).imageset/\(name).png"
        guard let url = Bundle.module.url(forResource: subpath, withExtension: nil),
              let image = NSImage(contentsOf: url) else {
            fatalError("Could not load image: \(name)")
        }
        return image
    }
}
