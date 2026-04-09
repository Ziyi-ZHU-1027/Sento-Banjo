import AppKit
import SwiftUI

@MainActor
public final class PetWindowController {
    public let window: PetWindow
    public let hostingView: PetHostingView
    public let animator: PetAnimator

    public var windowCenter: NSPoint {
        NSPoint(x: window.frame.midX, y: window.frame.midY)
    }

    public init(character: PetCharacter, position: NSPoint) {
        animator = PetAnimator(character: character)
        window = PetWindow(size: CGSize(width: 320, height: 320))

        let petView = AnyView(PetView(animator: animator))
        hostingView = PetHostingView(rootView: petView)
        hostingView.frame = NSRect(origin: .zero, size: CGSize(width: 320, height: 320))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = .clear
        hostingView.alphaMap = Self.buildAlphaMap(from: character.blinkImage)

        window.contentView = hostingView
        window.setFrameOrigin(position)
        window.orderFrontRegardless()
    }

    private static func buildAlphaMap(from image: NSImage) -> [[Bool]] {
        let size = 32
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var pixelData = [UInt8](repeating: 0, count: size * size * 4)
        guard let context = CGContext(
            data: &pixelData,
            width: size, height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
        var map = [[Bool]](repeating: [Bool](repeating: false, count: size), count: size)
        for y in 0..<size {
            for x in 0..<size {
                let idx = (y * size + x) * 4
                map[x][y] = pixelData[idx + 3] > 10
            }
        }
        return map
    }
}
