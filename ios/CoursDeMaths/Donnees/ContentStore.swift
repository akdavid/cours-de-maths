import Foundation
import Observation
import os

/// Métadonnées du cache : contenu/meta.json.
struct MetaCache: Codable, Sendable, Hashable {
    var etag: String?
    var misAJour: JourCalendaire
    var telechargeLe: Date
}

/// Le contenu du cours : cache, instantané embarqué, mise à jour depuis le site.
@MainActor
@Observable
final class ContentStore {
    enum Source: Sendable, Hashable {
        case embarque
        case cache
        case reseau

        var libelle: String {
            switch self {
            case .embarque: "Contenu fourni avec l'app"
            case .cache: "Dernière version enregistrée"
            case .reseau: "Site du cours"
            }
        }
    }

    enum MessageEchec: Sendable, Hashable {
        case siteIndisponible
        case contenuInvalide

        var texte: String {
            switch self {
            case .siteIndisponible: "Le site ne répond pas pour l'instant."
            case .contenuInvalide: "Le contenu reçu est illisible. L'app garde la version enregistrée."
            }
        }
    }

    enum EtatMiseAJour: Sendable, Hashable {
        case inactif
        case enCours
        case aJour(Date)
        case horsConnexion(Date)
        case echec(MessageEchec, Date)
        case appTropAncienne
    }

    enum Raison: Sendable {
        case lancement
        case premierPlan
        case manuelle
        case arrierePlan
    }

    static let tailleMax = 5_000_000
    /// Une heure : une consigne publiée par le prof arrive dès la prochaine ouverture. Sans changement,
    /// le site répond seulement « 304 » (quelques octets).
    static let delaiPremierPlan: TimeInterval = 3_600

    private(set) var contenu: Contenu
    private(set) var index: IndexContenu
    private(set) var source: Source
    private(set) var etatMiseAJour: EtatMiseAJour = .inactif
    private(set) var derniereVerification: Date?
    private(set) var dernierDiff: DiffContenu?
    /// Renseigné seulement si l'instantané embarqué était illisible (ne doit pas arriver).
    private(set) var erreurInstantane: String?

    @ObservationIgnored private let dossiers: Dossiers
    @ObservationIgnored private let chargeur: any ChargeurDistant
    @ObservationIgnored private let horloge: any Horloge
    @ObservationIgnored private var meta: MetaCache?
    @ObservationIgnored private var tacheEnCours: Task<Void, Never>?
    @ObservationIgnored private let journal = Logger(subsystem: "io.github.akdavid.coursdemaths", category: "contenu")

    /// Synchrone : charge le meilleur contenu local, sans accès réseau.
    init(dossiers: Dossiers, chargeur: any ChargeurDistant, horloge: any Horloge,
         ignorerCache: Bool = false, instantane: Data? = ContentStore.donneesInstantane()) {
        self.dossiers = dossiers
        self.chargeur = chargeur
        self.horloge = horloge

        var embarque: ContenuValide?
        var erreur: String?
        if let instantane {
            switch ValidateurContenu.charger(instantane) {
            case .success(let v): embarque = v
            case .failure(let e): erreur = "Instantané illisible\u{00A0}: \(e)"
            }
        } else {
            erreur = "Instantané absent"
        }

        var cache: ContenuValide?
        var metaLue: MetaCache?
        if !ignorerCache, let donnees = dossiers.lire(dossiers.fichierContenu) {
            switch ValidateurContenu.charger(donnees) {
            case .success(let v):
                cache = v
                if let m = dossiers.lire(dossiers.fichierMeta) {
                    metaLue = try? ContentStore.decodeurMeta().decode(MetaCache.self, from: m)
                }
            case .failure(let e):
                Logger(subsystem: "io.github.akdavid.coursdemaths", category: "contenu")
                    .error("Cache illisible, supprimé : \(String(describing: e), privacy: .public)")
                dossiers.supprimer(dossiers.fichierContenu)
                dossiers.supprimer(dossiers.fichierMeta)
            }
        }

        let choisi: Contenu
        let sourceChoisie: Source
        if let cache, embarque.map({ cache.contenu.misAJour >= $0.contenu.misAJour }) ?? true {
            choisi = cache.contenu
            sourceChoisie = .cache
            meta = metaLue
        } else if let embarque {
            choisi = embarque.contenu
            sourceChoisie = .embarque
            meta = nil
        } else {
            choisi = .vide
            sourceChoisie = .embarque
            meta = nil
        }
        contenu = choisi
        source = sourceChoisie
        index = IndexContenu(contenu: choisi)
        erreurInstantane = erreur
        if let erreur { journal.error("\(erreur, privacy: .public)") }
    }

    nonisolated static func donneesInstantane(bundle: Bundle = .main) -> Data? {
        guard let url = bundle.url(forResource: "donnees", withExtension: "json") else { return nil }
        return try? Data(contentsOf: url)
    }

    var etagConnu: String? { meta?.etag }

    /// Vrai si la dernière vérification date de plus d'une heure.
    func doitVerifier(maintenant: Date) -> Bool {
        guard let derniereVerification else { return true }
        return maintenant.timeIntervalSince(derniereVerification) > ContentStore.delaiPremierPlan
    }

    /// Ne lance jamais d'erreur. Un appel concurrent attend la même tâche.
    func mettreAJour(raison: Raison) async {
        if let tache = tacheEnCours {
            await tache.value
            return
        }
        let tache = Task { await self.executerMiseAJour() }
        tacheEnCours = tache
        await tache.value
        tacheEnCours = nil
    }

    private func executerMiseAJour() async {
        etatMiseAJour = .enCours
        var requete = URLRequest(url: AdresseSite.urlDonnees, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        requete.httpMethod = "GET"
        requete.setValue("application/json", forHTTPHeaderField: "Accept")
        if source != .embarque, let etag = meta?.etag {
            requete.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        do {
            let (donnees, reponse) = try await chargeur.charger(requete)
            let maintenant = horloge.maintenant
            derniereVerification = maintenant
            switch reponse.statusCode {
            case 304:
                dernierDiff = nil
                etatMiseAJour = .aJour(maintenant)
            case 200:
                traiter(donnees, etag: reponse.value(forHTTPHeaderField: "ETag"), maintenant: maintenant)
            default:
                journal.notice("Mise à jour : statut HTTP \(reponse.statusCode)")
                etatMiseAJour = .echec(.siteIndisponible, maintenant)
            }
        } catch let erreur as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(erreur.code) {
            let maintenant = horloge.maintenant
            derniereVerification = maintenant
            etatMiseAJour = .horsConnexion(maintenant)
        } catch {
            let maintenant = horloge.maintenant
            derniereVerification = maintenant
            journal.notice("Mise à jour impossible : \(String(describing: error), privacy: .public)")
            etatMiseAJour = .echec(.siteIndisponible, maintenant)
        }
    }

    private func traiter(_ donnees: Data, etag: String?, maintenant: Date) {
        guard donnees.count <= ContentStore.tailleMax else {
            etatMiseAJour = .echec(.contenuInvalide, maintenant)
            return
        }
        switch ValidateurContenu.charger(donnees) {
        case .failure(.versionNonSupportee):
            etatMiseAJour = .appTropAncienne
        case .failure(let e):
            journal.error("Contenu distant invalide : \(String(describing: e), privacy: .public)")
            etatMiseAJour = .echec(.contenuInvalide, maintenant)
        case .success(let valide):
            let nouveau = valide.contenu
            guard nouveau.misAJour >= contenu.misAJour else {
                journal.notice("Contenu distant plus ancien que le contenu courant : ignoré")
                dernierDiff = nil
                etatMiseAJour = .aJour(maintenant)
                return
            }
            let nouvelleMeta = MetaCache(etag: etag, misAJour: nouveau.misAJour, telechargeLe: maintenant)
            do {
                try dossiers.creer(dossiers.dossierContenu, exclureDeLaSauvegarde: true)
                try dossiers.ecrire(donnees, vers: dossiers.fichierContenu, exclureDeLaSauvegarde: true)
                try dossiers.ecrire(ContentStore.encodeurMeta().encode(nouvelleMeta), vers: dossiers.fichierMeta,
                                    exclureDeLaSauvegarde: true)
            } catch {
                journal.error("Écriture du cache impossible : \(String(describing: error), privacy: .public)")
            }
            meta = nouvelleMeta
            dernierDiff = DiffContenu.entre(contenu, nouveau)
            if nouveau != contenu {
                contenu = nouveau
                index = IndexContenu(contenu: nouveau)
            }
            source = .reseau
            etatMiseAJour = .aJour(maintenant)
        }
    }

    nonisolated static func encodeurMeta() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    nonisolated static func decodeurMeta() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
