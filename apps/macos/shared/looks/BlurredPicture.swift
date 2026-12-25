import CoreGraphics
import CoreImage
import Foundation
import ImageIO

/// A picture file blurred, no bigger than what a blur leaves to see: a blur of 24 pixels has no detail
/// finer than that, so the file is read already shrunk until the blur is some 3 pixels, and the layer
/// stretches it back. The full screen's wallpaper blurred at its own 3840×2160 held 63 MB for as long
/// as the window was full (Core Image's bitmap and the layer's copy) after a peak of some 300; at
/// 480×270 it looks the same (the owner's app after a day, 2026-12-25).
public enum BlurredPicture {
    /// The blur left in the shrunk picture, in its pixels: less shows the stretching.
    static let smallRadius: CGFloat = 3

    /// The picture at `url` blurred by `radius`, counted in the file's own pixels; nil when it does not
    /// read as a picture.
    public static func make(_ url: URL, radius: (_ width: CGFloat) -> CGFloat) -> CGImage? {
        guard let (source, size) = open(url) else { return nil }
        let wanted = max(radius(size.width), 0)
        let scale = wanted > smallRadius ? smallRadius / wanted : 1
        guard let small = read(source, side: max(size.width, size.height) * scale) else { return nil }
        guard wanted > 0 else { return small }
        return blurred(small, radius: wanted * CGFloat(small.width) / size.width)
    }

    /// The picture at `url` as it is, no bigger than what covers `pixels`.
    public static func covering(_ pixels: CGSize, _ url: URL) -> CGImage? {
        guard let (source, size) = open(url) else { return nil }
        let scale = min(1, max(pixels.width / size.width, pixels.height / size.height))
        return read(source, side: max(size.width, size.height) * scale)
    }

    /// The file's main picture and its size as shown (a photo's rotation applied).
    private static func open(_ url: URL) -> (CGImageSource, CGSize)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? CGFloat, let height = facts[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0 else { return nil }
        // Orientations 5 to 8 lie on their side.
        let turned = (facts[kCGImagePropertyOrientation] as? Int ?? 1) > 4
        return (source, turned ? CGSize(width: height, height: width) : CGSize(width: width, height: height))
    }

    private static func read(_ source: CGImageSource, side: CGFloat) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(Int(side.rounded(.up)), 1),
        ] as CFDictionary)
    }

    private static func blurred(_ image: CGImage, radius: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        // Clamped first so the edges do not fade.
        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        return CIContext().createCGImage(output, from: input.extent)
    }
}
