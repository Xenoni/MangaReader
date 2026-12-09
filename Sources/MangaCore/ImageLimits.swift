import Foundation

/// The size an image is decoded at, worked out before decoding it.
///
/// An image that is small in bytes can declare huge dimensions (a "decompression bomb"):
/// 30,000 × 30,000 px is ~3.6 GB in memory and would crash the app. So the app reads the
/// dimensions first, rejects absurd ones and decodes large ones already scaled down.
public enum ImageLimits {
    public struct Target: Equatable, Sendable {
        /// Largest useful width: more doesn't show on screen.
        public let maxWidth: Int
        /// Maximum pixels of the decoded image (4 bytes per pixel).
        public let maxPixels: Int

        public init(maxWidth: Int, maxPixels: Int) {
            self.maxWidth = maxWidth
            self.maxPixels = maxPixels
        }
    }

    /// Reader pages: the width of a large iPad; 48 MP (~190 MB) at most, enough for a
    /// 1600 × 30,000 px webtoon strip without scaling it.
    public static let page = Target(maxWidth: 2_048, maxPixels: 48_000_000)
    /// Covers: they are shown small.
    public static let cover = Target(maxWidth: 800, maxPixels: 2_000_000)

    /// An original file with more pixels than this is rejected without trying to decode it.
    public static let maxSourcePixels = 200_000_000
    /// Longest side of the original file.
    public static let maxSourceSide = 100_000

    public struct Size: Equatable, Sendable {
        public let width: Int
        public let height: Int
        public var longestSide: Int { max(width, height) }
    }

    /// Size to decode a `width` × `height` image at, or `nil` if it must be rejected.
    /// Keeps the aspect ratio: first limits the width, then scales down further if still over `maxPixels`.
    public static func decodedSize(width: Int, height: Int, target: Target) -> Size? {
        guard width > 0, height > 0, width <= maxSourceSide, height <= maxSourceSide else { return nil }
        let (pixels, overflow) = width.multipliedReportingOverflow(by: height)
        guard !overflow, pixels <= maxSourcePixels else { return nil }

        var scale = min(1, Double(target.maxWidth) / Double(width))
        let scaledPixels = Double(pixels) * scale * scale
        if scaledPixels > Double(target.maxPixels) {
            scale *= (Double(target.maxPixels) / scaledPixels).squareRoot()
        }
        // Round down, so rounding can't go over the limit.
        return Size(
            width: max(1, Int((Double(width) * scale).rounded(.down))),
            height: max(1, Int((Double(height) * scale).rounded(.down)))
        )
    }
}
