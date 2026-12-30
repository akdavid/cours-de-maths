#if DEBUG
import Foundation
import UIKit

/// L'espace prof des tests d'interface (--prof-demo) : un faux GitHub et des pages dessinées.
enum ProfDemo {
    static let cle = "cle-d-essai"

    @MainActor static func page(_ i: Int) -> Data? {
        let taille = CGSize(width: 1240, height: 1754)
        let image = UIGraphicsImageRenderer(size: taille).image { c in
            UIColor.white.setFill()
            c.fill(CGRect(origin: .zero, size: taille))
            ("Page \(i + 1)" as NSString).draw(at: CGPoint(x: 120, y: 140), withAttributes: [.font: UIFont.systemFont(ofSize: 90)])
        }
        return CopiePDF.page(image)
    }
}

actor ChargeurProfDemo: ChargeurDistant {
    private var noms = ["seance-03-2026-12-20-181500.pdf", "LISEZMOI.md"]

    func charger(_ requete: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let url = requete.url else { throw URLError(.badURL) }
        guard requete.value(forHTTPHeaderField: "Authorization") == "Bearer \(ProfDemo.cle)" else { return reponse(url, 401, []) }
        if requete.httpMethod == "PUT" {
            noms.append(url.lastPathComponent)
            return reponse(url, 201, [:])
        }
        if url.lastPathComponent == "copies" { return reponse(url, 200, noms.map { ["name": $0] }) }
        return reponse(url, 200, ["permissions": ["push": true]])
    }

    private func reponse(_ url: URL, _ statut: Int, _ objet: Any) -> (Data, HTTPURLResponse) {
        ((try? JSONSerialization.data(withJSONObject: objet)) ?? Data(),
         HTTPURLResponse(url: url, statusCode: statut, httpVersion: "HTTP/1.1", headerFields: nil)!)
    }
}
#endif
