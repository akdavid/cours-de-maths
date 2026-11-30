import Foundation

/// Accès réseau, derrière un protocole pour les tests.
protocol ChargeurDistant: Sendable {
    func charger(_ requete: URLRequest) async throws -> (Data, HTTPURLResponse)
}

struct ChargeurURLSession: ChargeurDistant {
    let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func charger(_ requete: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (donnees, reponse) = try await session.data(for: requete)
        guard let http = reponse as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (donnees, http)
    }
}

/// Toujours hors connexion (argument --hors-connexion).
struct ChargeurHorsLigne: ChargeurDistant {
    func charger(_ requete: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}

/// Mode tests d'interface : aucun accès réseau n'est permis.
struct ChargeurInterdit: ChargeurDistant {
    func charger(_ requete: URLRequest) async throws -> (Data, HTTPURLResponse) {
        throw URLError(.notConnectedToInternet)
    }
}
