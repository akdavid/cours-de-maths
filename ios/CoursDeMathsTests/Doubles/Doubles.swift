import Foundation
import os
@testable import CoursDeMaths

// MARK: - Dates

/// Raccourcis de dates pour les tests.
enum D {
    /// « AAAA-MM-JJ » → JourCalendaire (le test échoue franchement si la date est invalide).
    static func j(_ s: String) -> JourCalendaire {
        guard let jour = JourCalendaire(s) else { preconditionFailure("Date de test invalide : \(s)") }
        return jour
    }

    /// Instant ISO 8601, par exemple « 2026-11-29T23:00:00Z ».
    static func iso(_ s: String) -> Date {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        guard let date = f.date(from: s) else { preconditionFailure("Instant de test invalide : \(s)") }
        return date
    }

    /// Ce jour à `heure`:`minute`, heure de Paris.
    static func paris(_ s: String, _ heure: Int = 12, _ minute: Int = 0) -> Date {
        j(s).date(heure: heure, minute: minute, dans: JourCalendaire.fuseauParis)
    }

    static var calendrierParis: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = JourCalendaire.fuseauParis
        return c
    }
}

extension HorlogeFixe {
    init(iso: String) {
        self.init(date: D.iso(iso))
    }

    /// Midi (ou l'heure donnée), heure de Paris, ce jour-là.
    init(jour: String, heure: Int = 12, minute: Int = 0) {
        self.init(date: D.paris(jour, heure, minute))
    }
}

/// Une horloge qu'on règle à la main : passage de minuit pendant une série.
final class HorlogeReglable: Horloge {
    private let date: OSAllocatedUnfairLock<Date>

    /// Ce jour à `heure`:`minute`, heure de Paris.
    init(jour: String, heure: Int = 12, minute: Int = 0) {
        date = OSAllocatedUnfairLock(initialState: D.paris(jour, heure, minute))
    }

    var maintenant: Date { date.withLock { $0 } }

    /// Va à ce jour, à `heure`:`minute`, heure de Paris.
    func regler(jour: String, heure: Int, minute: Int = 0) {
        let nouvelle = D.paris(jour, heure, minute)
        date.withLock { $0 = nouvelle }
    }
}

/// Un centre de notifications à part, qui note les observateurs ajoutés et retirés.
final class CentreNotificationsEspion: NotificationCenter, @unchecked Sendable {
    private(set) var ajoutes: [ObjectIdentifier] = []
    private(set) var retires: [ObjectIdentifier] = []

    override func addObserver(forName name: NSNotification.Name?, object obj: Any?, queue: OperationQueue?,
                              using block: @escaping @Sendable (Notification) -> Void) -> any NSObjectProtocol {
        let jeton = super.addObserver(forName: name, object: obj, queue: queue, using: block)
        ajoutes.append(ObjectIdentifier(jeton))
        return jeton
    }

    override func removeObserver(_ observer: Any) {
        retires.append(ObjectIdentifier(observer as AnyObject))
        super.removeObserver(observer)
    }
}

// MARK: - Réseau

/// Réponses scriptées, compteur d'appels, dernière requête capturée.
actor ChargeurFactice: ChargeurDistant {
    enum Reponse: Sendable {
        case http(statut: Int, donnees: Data, entetes: [String: String])
        case erreur(URLError)

        static func ok(_ donnees: Data, etag: String? = nil) -> Reponse {
            var entetes = ["Content-Type": "application/json"]
            if let etag { entetes["ETag"] = etag }
            return .http(statut: 200, donnees: donnees, entetes: entetes)
        }

        static func statut(_ code: Int) -> Reponse {
            .http(statut: code, donnees: Data(), entetes: [:])
        }
    }

    private var file: [Reponse]
    private let delai: Duration?
    private(set) var appels = 0
    private(set) var requetes: [URLRequest] = []

    init(_ reponses: [Reponse] = [], delai: Duration? = nil) {
        file = reponses
        self.delai = delai
    }

    var derniereRequete: URLRequest? { requetes.last }

    func ajouter(_ reponse: Reponse) {
        file.append(reponse)
    }

    func charger(_ requete: URLRequest) async throws -> (Data, HTTPURLResponse) {
        appels += 1
        requetes.append(requete)
        if let delai { try await Task.sleep(for: delai) }
        guard !file.isEmpty else { throw URLError(.badServerResponse) }
        switch file.removeFirst() {
        case .erreur(let e):
            throw e
        case .http(let statut, let donnees, let entetes):
            guard let url = requete.url,
                  let reponse = HTTPURLResponse(url: url, statusCode: statut, httpVersion: "HTTP/1.1",
                                                headerFields: entetes) else { throw URLError(.badURL) }
            return (donnees, reponse)
        }
    }
}

/// Téléchargements de PDF scriptés.
actor TelechargeurPDFFactice: TelechargeurPDF {
    enum Reponse: Sendable {
        case pdf(Data, etag: String?)
        case autre(Data, statut: Int)
        case nonModifie
        case erreur(URLError)
    }

    private var file: [Reponse]
    private(set) var appels = 0
    private(set) var etagsRecus: [String?] = []

    init(_ reponses: [Reponse]) {
        file = reponses
    }

    func telecharger(url: URL, etag: String?, titre: String) async throws -> ReponsePDF {
        appels += 1
        etagsRecus.append(etag)
        guard !file.isEmpty else { throw URLError(.badServerResponse) }
        switch file.removeFirst() {
        case .pdf(let d, let e): return .recu(d, etag: e, statut: 200)
        case .autre(let d, let s): return .recu(d, etag: nil, statut: s)
        case .nonModifie: return .nonModifie
        case .erreur(let e): throw e
        }
    }

    /// Un petit PDF valide (les 4 premiers octets sont « %PDF »).
    static func pdfMinimal(_ texte: String = "fiche") -> Data {
        Data("%PDF-1.4\n% \(texte)\n%%EOF\n".utf8)
    }
}

// MARK: - Notifications

/// Statut réglable, demandes enregistrées, file d'attente simulée.
actor CentreNotificationsFactice: CentreNotifications {
    var statut: StatutAutorisation
    var reponseDemande: Bool
    private(set) var demandes = 0
    private(set) var file: [String: DemandeRappel] = [:]
    private(set) var livreesRetirees = 0
    /// Nombre total d'ajouts et d'appels à `retirer` : une replanification complète en fait beaucoup.
    private(set) var ajouts = 0
    private(set) var appelsRetirer = 0

    init(statut: StatutAutorisation = .inconnue, reponseDemande: Bool = true) {
        self.statut = statut
        self.reponseDemande = reponseDemande
    }

    func regler(statut: StatutAutorisation) {
        self.statut = statut
    }

    func autorisation() async -> StatutAutorisation { statut }

    func demanderAutorisation() async throws -> Bool {
        demandes += 1
        statut = reponseDemande ? .accordee : .refusee
        return reponseDemande
    }

    func enAttente() async -> [String] { Array(file.keys) }

    func retirer(ids: [String]) async {
        appelsRetirer += 1
        for id in ids { file[id] = nil }
    }

    func ajouter(_ demande: DemandeRappel) async throws {
        ajouts += 1
        file[demande.id] = demande
    }

    private(set) var annonces: [Annonce] = []
    func annoncer(_ annonce: Annonce) async throws { annonces.append(annonce) }

    func retirerLivrees() async {
        livreesRetirees += 1
    }

    /// Les demandes en attente, triées par identifiant (donc par date).
    var enAttenteTriees: [DemandeRappel] {
        file.values.sorted { $0.id < $1.id }
    }
}

// MARK: - Fichiers

/// Un dossier temporaire neuf. Appeler `supprimer()` en fin de test (avec `defer`).
struct DossierTemporaire {
    let url: URL
    let dossiers: Dossiers

    init() {
        url = FileManager.default.temporaryDirectory
            .appending(path: "tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        dossiers = Dossiers(racine: url)
    }

    func supprimer() {
        try? FileManager.default.removeItem(at: url)
    }

    func fichiers() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))) ?? []
    }
}

/// UserDefaults isolés, dans une suite au nom unique.
enum DefaultsTemporaires {
    static func neufs() -> UserDefaults {
        let nom = "tests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: nom) ?? .standard
        d.removePersistentDomain(forName: nom)
        return d
    }
}
