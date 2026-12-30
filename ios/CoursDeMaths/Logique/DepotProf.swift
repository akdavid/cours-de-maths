import Foundation

/// Une copie scannée. Tout est dans le nom du fichier : « seance-04-2027-01-06-183012.pdf » (heure de Paris).
struct CopieScannee: Hashable, Sendable, Identifiable {
    let seance: Int
    let jour: JourCalendaire
    /// « HHMMSS »
    let heure: String

    var id: String { nomFichier }
    var nomFichier: String { String(format: "seance-%02d-%@-%@.pdf", seance, jour.description, heure) }
    var titre: String { "Séance\u{00A0}\(seance)" }
    var moment: String {
        "\(FormatDate.majuscule(FormatDate.jourSemaineMois(jour))), \(Int(heure.prefix(2)) ?? 0)\u{00A0}h\u{00A0}\(heure.dropFirst(2).prefix(2))"
    }

    init(seance: Int, date: Date) {
        self.seance = seance
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = JourCalendaire.fuseauParis
        let c = calendrier.dateComponents([.hour, .minute, .second], from: date)
        jour = JourCalendaire(date: date)
        heure = String(format: "%02d%02d%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    init?(nomFichier: String) {
        guard let m = nomFichier.wholeMatch(of: /seance-(\d{2})-(\d{4}-\d{2}-\d{2})-(\d{6})\.pdf/),
              let seance = Int(m.1), let jour = JourCalendaire(String(m.2)) else { return nil }
        self.seance = seance
        self.jour = jour
        heure = String(m.3)
    }
}

/// Le dépôt GitHub privé du prof : les adresses, les requêtes et la lecture des réponses.
/// Les copies vont dans `copies/`. Sur le Mac, `outils/recuperer-copies.sh` les range dans `prof/copies/`.
enum DepotProf {
    static let nom = "akdavid/cours-de-maths-prof"
    static let api = URL(string: "https://api.github.com/repos/\(nom)")!

    enum Erreur: Error, Equatable {
        case cleRefusee, depotInvisible, lectureSeule, horsConnexion, dejaLa, autre(Int)

        var texte: String {
            switch self {
            case .cleRefusee: "Cette clé est fausse ou expirée."
            case .depotInvisible: "Cette clé ne voit pas le dépôt privé. Sur GitHub, dans les réglages de la clé, ajoute cours-de-maths-prof."
            case .lectureSeule: "Cette clé ne peut pas envoyer de copie. Sur GitHub, règle «\u{00A0}Contents\u{00A0}» sur «\u{00A0}Read and write\u{00A0}»."
            case .horsConnexion: "Pas de connexion."
            case .dejaLa: "Cette copie est déjà envoyée."
            case .autre(let code): "GitHub ne répond pas comme prévu (code\u{00A0}\(code)). Réessaie plus tard."
            }
        }
    }

    /// La clé collée, sans les espaces ni les retours à la ligne. Une clé ne contient que ces caractères.
    static func nettoyer(_ saisie: String) -> String? {
        let cle = saisie.trimmingCharacters(in: .whitespacesAndNewlines)
        return cle.wholeMatch(of: /[A-Za-z0-9_\-]+/) == nil ? nil : cle
    }

    static func requete(_ url: URL, cle: String) -> URLRequest {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        r.setValue("Bearer \(cle)", forHTTPHeaderField: "Authorization")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        return r
    }

    static func requeteAcces(cle: String) -> URLRequest { requete(api, cle: cle) }

    static func requeteListe(cle: String) -> URLRequest { requete(api.appending(path: "contents/copies"), cle: cle) }

    static func requeteEnvoi(_ copie: CopieScannee, pdf: Data, cle: String) throws -> URLRequest {
        var r = requete(api.appending(path: "contents/copies/\(copie.nomFichier)"), cle: cle)
        r.httpMethod = "PUT"
        r.timeoutInterval = 120
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONEncoder().encode([
            "message": "Copie de la séance \(copie.seance)", "content": pdf.base64EncodedString(), "branch": "main",
        ])
        return r
    }

    static func erreur(statut: Int) -> Erreur? {
        switch statut {
        case 200..<300: nil
        case 401: .cleRefusee
        case 403, 404: .depotInvisible
        case 422: .dejaLa
        default: .autre(statut)
        }
    }

    /// GitHub n'envoie pas toujours `permissions` : seul un refus explicite compte.
    static func peutEcrire(_ donnees: Data) -> Bool {
        struct Depot: Decodable { let permissions: [String: Bool]? }
        return (try? JSONDecoder().decode(Depot.self, from: donnees))?.permissions?["push"] != false
    }

    /// Les copies du dossier, la plus récente d'abord. Les autres fichiers sont ignorés.
    static func copies(_ donnees: Data) -> [CopieScannee] {
        struct Fichier: Decodable { let name: String }
        return ((try? JSONDecoder().decode([Fichier].self, from: donnees)) ?? [])
            .compactMap { CopieScannee(nomFichier: $0.name) }
            .sorted { ($0.jour, $0.heure) > ($1.jour, $1.heure) }
    }
}
