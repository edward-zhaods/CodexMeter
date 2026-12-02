import AppKit
import SwiftUI

@MainActor
enum PetPixels {
    static let frameCount = 4
    static let portraitSize = CGSize(width: 24, height: 18)
    private static let scale = 2

    private struct PortraitKey: Hashable {
        let kind: PetKind
        let working: Bool
        let frame: Int
    }

    private static var portraits: [PortraitKey: CGImage] = [:]

    static func portrait(for kind: PetKind, mood: PetMood, frame: Int) -> NSImage {
        makeImage(portraitPixels(for: kind, mood: mood, frame: frame), size: portraitSize)
    }

    static func statusBarImage(moods: [PetKind: PetMood], frame: Int) -> NSImage {
        let gap: CGFloat = 3
        let kinds = PetKind.active
        let size = CGSize(width: portraitSize.width * CGFloat(kinds.count) + gap * CGFloat(max(0, kinds.count - 1)),
                          height: portraitSize.height)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: Int(size.width) * scale, height: Int(size.height) * scale,
                bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return NSImage(size: size) }

        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        context.interpolationQuality = .none
        for (index, kind) in kinds.enumerated() {
            let mood = moods[kind] ?? .idle
            guard let sprite = portraitPixels(for: kind, mood: mood, frame: frame) else { continue }
            let x = CGFloat(index) * (portraitSize.width + gap)
            context.setAlpha(mood == .offline ? 0.38 : 1)
            context.draw(sprite, in: CGRect(x: x, y: 0, width: portraitSize.width, height: portraitSize.height))
        }
        return makeImage(context.makeImage(), size: size)
    }

    private static func portraitPixels(for kind: PetKind, mood: PetMood, frame: Int) -> CGImage? {
        let working = mood == .working
        let phase = working ? (frame % frameCount + frameCount) % frameCount : 0
        let key = PortraitKey(kind: kind, working: working, frame: phase)
        if let cached = portraits[key] { return cached }

        let renderer = ImageRenderer(content: Canvas { context, size in
            OfficePeopleArt(ink: OfficeInk(context: context), tick: phase)
                .drawPortrait(for: kind, at: CGPoint(x: size.width / 2, y: size.height - 1), working: working)
        }
        .frame(width: portraitSize.width, height: portraitSize.height))
        renderer.scale = CGFloat(scale)
        guard let image = renderer.cgImage else { return nil }
        portraits[key] = image
        return image
    }

    private static func makeImage(_ bitmap: CGImage?, size: CGSize) -> NSImage {
        let image = NSImage(size: size)
        if let bitmap {
            let representation = NSBitmapImageRep(cgImage: bitmap)
            representation.size = size
            image.addRepresentation(representation)
        }
        return image
    }
}
