import UIKit
import ImageIO

/// Des photos de pages à un PDF léger : 2 200 points de haut suffisent pour relire une écriture au crayon.
enum CopiePDF {
    static let coteMax: CGFloat = 2200
    static let qualite: CGFloat = 0.6

    /// Page venue du scanner.
    static func page(_ image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixels.width > 0, pixels.height > 0 else { return nil }
        let k = min(1, coteMax / max(pixels.width, pixels.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let taille = CGSize(width: (pixels.width * k).rounded(), height: (pixels.height * k).rounded())
        return UIGraphicsImageRenderer(size: taille, format: format)
            .jpegData(withCompressionQuality: qualite) { _ in image.draw(in: CGRect(origin: .zero, size: taille)) }
    }

    /// Photo de la photothèque : réduite sans être ouverte en entier, et redressée.
    static func page(_ photo: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: coteMax,
        ]
        guard let source = CGImageSourceCreateWithData(photo as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: qualite)
    }

    /// Un PDF, une page par image, à la largeur d'une feuille A4. Les JPEG y entrent tels quels.
    static func assembler(_ pages: [Data]) -> Data? {
        let images = pages.compactMap { page -> CGImage? in
            guard let source = CGDataProvider(data: page as CFData) else { return nil }
            return CGImage(jpegDataProviderSource: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
        guard !images.isEmpty, images.count == pages.count else { return nil }
        let largeur: CGFloat = 595
        return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: largeur, height: 842)).pdfData { contexte in
            for image in images {
                let cadre = CGRect(x: 0, y: 0, width: largeur, height: largeur * CGFloat(image.height) / CGFloat(image.width))
                contexte.beginPage(withBounds: cadre, pageInfo: [:])
                UIImage(cgImage: image).draw(in: cadre)
            }
        }
    }
}
