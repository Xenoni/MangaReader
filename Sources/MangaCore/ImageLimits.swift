import Foundation

/// Tamaño al que se decodifica una imagen, calculado antes de decodificarla.
///
/// Una imagen pequeña en bytes puede declarar dimensiones enormes («bomba de descompresión»):
/// 30 000 × 30 000 px son ~3,6 GB en memoria y cerrarían la app. Por eso la app lee primero las
/// dimensiones, rechaza las absurdas y decodifica las grandes ya reducidas.
public enum ImageLimits {
    public struct Target: Equatable, Sendable {
        /// Ancho máximo útil: más no se aprecia en pantalla.
        public let maxWidth: Int
        /// Píxeles máximos de la imagen ya decodificada (4 bytes por píxel).
        public let maxPixels: Int

        public init(maxWidth: Int, maxPixels: Int) {
            self.maxWidth = maxWidth
            self.maxPixels = maxPixels
        }
    }

    /// Páginas del lector: ancho de un iPad grande; 48 MP (~190 MB) como mucho, suficiente para una
    /// tira de webtoon de 1600 × 30 000 px sin reducirla.
    public static let page = Target(maxWidth: 2_048, maxPixels: 48_000_000)
    /// Portadas: se ven pequeñas.
    public static let cover = Target(maxWidth: 800, maxPixels: 2_000_000)

    /// Más píxeles que esto en el archivo original se rechaza sin intentar decodificarlo.
    public static let maxSourcePixels = 200_000_000
    /// Lado máximo del archivo original.
    public static let maxSourceSide = 100_000

    public struct Size: Equatable, Sendable {
        public let width: Int
        public let height: Int
        public var longestSide: Int { max(width, height) }
    }

    /// Tamaño al que decodificar una imagen de `width` × `height`, o `nil` si hay que rechazarla.
    /// Conserva la proporción: primero limita el ancho y luego, si aún pasa de `maxPixels`, reduce más.
    public static func decodedSize(width: Int, height: Int, target: Target) -> Size? {
        guard width > 0, height > 0, width <= maxSourceSide, height <= maxSourceSide else { return nil }
        let (pixels, overflow) = width.multipliedReportingOverflow(by: height)
        guard !overflow, pixels <= maxSourcePixels else { return nil }

        var scale = min(1, Double(target.maxWidth) / Double(width))
        let scaledPixels = Double(pixels) * scale * scale
        if scaledPixels > Double(target.maxPixels) {
            scale *= (Double(target.maxPixels) / scaledPixels).squareRoot()
        }
        // Hacia abajo, para no pasarse del límite por redondeo.
        return Size(
            width: max(1, Int((Double(width) * scale).rounded(.down))),
            height: max(1, Int((Double(height) * scale).rounded(.down)))
        )
    }
}
