import Foundation
import UIKit

/// Réponse d'un téléchargement de PDF.
enum ReponsePDF: Sendable {
    /// 304 : le fichier local est à jour.
    case nonModifie
    /// Octets reçus, avec l'etag et le statut HTTP.
    case recu(Data, etag: String?, statut: Int)
}

protocol TelechargeurPDF: Sendable {
    func telecharger(url: URL, etag: String?, titre: String) async throws -> ReponsePDF
}

/// Téléchargement réel par URLSession.download(for:).
struct TelechargeurPDFReseau: TelechargeurPDF {
    let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func telecharger(url: URL, etag: String?, titre: String) async throws -> ReponsePDF {
        var requete = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        if let etag { requete.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let (fichier, reponse) = try await session.download(for: requete)
        defer { try? FileManager.default.removeItem(at: fichier) }
        guard let http = reponse as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 304 { return .nonModifie }
        let donnees = try Data(contentsOf: fichier)
        return .recu(donnees, etag: http.value(forHTTPHeaderField: "ETag"), statut: http.statusCode)
    }
}

/// Mode tests d'interface : un PDF d'une page généré sur place, au titre de la séance.
struct TelechargeurPDFLocal: TelechargeurPDF {
    var delai: Duration = .milliseconds(300)

    func telecharger(url: URL, etag: String?, titre: String) async throws -> ReponsePDF {
        try await Task.sleep(for: delai)
        let donnees = await MainActor.run { TelechargeurPDFLocal.generer(titre: titre) }
        return .recu(donnees, etag: "\"local\"", statut: 200)
    }

    @MainActor
    static func generer(titre: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let rendu = UIGraphicsPDFRenderer(bounds: page)
        return rendu.pdfData { contexte in
            contexte.beginPage()
            let style = NSMutableParagraphStyle()
            style.alignment = .left
            let attributsTitre: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 28, weight: .bold),
                .foregroundColor: UIColor.black,
                .paragraphStyle: style,
            ]
            let attributsTexte: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16),
                .foregroundColor: UIColor.darkGray,
                .paragraphStyle: style,
            ]
            (titre as NSString).draw(in: CGRect(x: 56, y: 72, width: 483, height: 120), withAttributes: attributsTitre)
            ("Fiche de démonstration, générée pour les tests." as NSString)
                .draw(in: CGRect(x: 56, y: 200, width: 483, height: 60), withAttributes: attributsTexte)
        }
    }
}
