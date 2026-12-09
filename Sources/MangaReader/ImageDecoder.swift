#if canImport(UIKit)
import UIKit
import ImageIO
import MangaCore

/// Decodes images with ImageIO within `ImageLimits`: reads the dimensions without decoding,
/// rejects absurd ones and decodes large ones already scaled down (for JPEG and HEIC, never going
/// through full size). Call off the main thread: it decodes right away.
enum ImageDecoder {
    static func image(data: Data, target: ImageLimits.Target) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        return decode(source, target: target)
    }

    static func image(contentsOf url: URL, target: ImageLimits.Target) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else { return nil }
        return decode(source, target: target)
    }

    /// Bytes the decoded image takes, used as the memory cache's cost.
    static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }

    private static func decode(_ source: CGImageSource, target: ImageLimits.Target) -> UIImage? {
        guard CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              let size = ImageLimits.decodedSize(width: width, height: height, target: target)
        else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: size.longestSide,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
#endif
