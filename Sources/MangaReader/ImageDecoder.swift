#if canImport(UIKit)
import UIKit
import ImageIO
import MangaCore

/// Decodifica imágenes con ImageIO respetando `ImageLimits`: lee las dimensiones sin decodificar,
/// rechaza las absurdas y decodifica las grandes ya reducidas (en JPEG y HEIC, sin pasar nunca por
/// el tamaño completo). Llamar fuera del hilo principal: decodifica en el momento.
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

    /// Bytes que ocupa la imagen decodificada, para el coste de la caché en memoria.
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
