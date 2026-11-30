import Foundation
import Observation
import os

/// Une entrée de pdf/index.json : seule source pour la taille affichée.
struct EntreeIndexPDF: Codable, Sendable, Hashable {
    var taille: Int
    var telechargeLe: Date
    var etag: String?
}

enum EtatPDF: Sendable, Hashable {
    case absent
    case enCours
    case disponible(URL, taille: Int)
    case echec(String)
}

/// Les PDF gardés hors connexion, rangés sous pdf/<chemin relatif du site>.
@MainActor
@Observable
final class PDFStore {
    private(set) var etats: [String: EtatPDF] = [:]
    private(set) var index: [String: EntreeIndexPDF] = [:]

    @ObservationIgnored private let dossiers: Dossiers
    @ObservationIgnored private let telechargeur: any TelechargeurPDF
    @ObservationIgnored private let horloge: any Horloge
    /// Un téléchargement en cours, avec son jeton : une tâche annulée qui se termine après coup
    /// ne touche ni à l'entrée ni à l'état de celle qui l'a remplacée.
    private struct Telechargement {
        let jeton: UUID
        let tache: Task<Void, Never>
    }
    @ObservationIgnored private var taches: [String: Telechargement] = [:]
    @ObservationIgnored private let journal = Logger(subsystem: "io.github.akdavid.coursdemaths", category: "pdf")

    static let messagePasUnPDF = "Le fichier reçu n'est pas un PDF."
    static let messageEchec = "Téléchargement impossible."

    init(dossiers: Dossiers, telechargeur: any TelechargeurPDF, horloge: any Horloge = HorlogeSysteme()) {
        self.dossiers = dossiers
        self.telechargeur = telechargeur
        self.horloge = horloge
        if let donnees = dossiers.lire(dossiers.fichierIndexPDF),
           let lu = try? PDFStore.decodeur().decode([String: EntreeIndexPDF].self, from: donnees) {
            var propre: [String: EntreeIndexPDF] = [:]
            var etatsInitiaux: [String: EtatPDF] = [:]
            for (chemin, entree) in lu {
                let url = dossiers.fichierPDF(chemin: chemin)
                if dossiers.existe(url) {
                    propre[chemin] = entree
                    etatsInitiaux[chemin] = .disponible(url, taille: entree.taille)
                }
            }
            index = propre
            etats = etatsInitiaux
        }
    }

    func etat(_ chemin: String) -> EtatPDF { etats[chemin] ?? .absent }

    func urlLocale(_ chemin: String) -> URL? {
        if case .disponible(let url, _) = etat(chemin) { return url }
        return nil
    }

    var nombre: Int { index.count }
    var tailleTotale: Int { index.values.reduce(0) { $0 + $1.taille } }

    func telecharger(_ chemin: String, titre: String) {
        guard taches[chemin] == nil else { return }
        guard let url = AdresseSite.url(pour: chemin) else {
            etats[chemin] = .echec(PDFStore.messageEchec)
            return
        }
        etats[chemin] = .enCours
        let jeton = UUID()
        let tache = Task<Void, Never> { [weak self] in
            guard let self else { return }
            await self.executer(chemin: chemin, url: url, titre: titre, etag: nil, jeton: jeton)
        }
        taches[chemin] = Telechargement(jeton: jeton, tache: tache)
    }

    /// Attend la fin d'un téléchargement en cours (tests).
    func attendre(_ chemin: String) async {
        await taches[chemin]?.tache.value
    }

    func annuler(_ chemin: String) {
        taches[chemin]?.tache.cancel()
        taches[chemin] = nil
        etats[chemin] = index[chemin] != nil ? .disponible(dossiers.fichierPDF(chemin: chemin), taille: index[chemin]?.taille ?? 0) : .absent
    }

    func supprimer(_ chemin: String) {
        taches[chemin]?.tache.cancel()
        taches[chemin] = nil
        dossiers.supprimer(dossiers.fichierPDF(chemin: chemin))
        index[chemin] = nil
        etats[chemin] = .absent
        sauvegarderIndex()
    }

    func supprimerTout() {
        for t in taches.values { t.tache.cancel() }
        taches = [:]
        for chemin in index.keys {
            dossiers.supprimer(dossiers.fichierPDF(chemin: chemin))
        }
        index = [:]
        etats = [:]
        sauvegarderIndex()
    }

    /// Requête conditionnelle (If-None-Match) sur un PDF déjà téléchargé. Erreurs silencieuses.
    func rafraichirSiModifie(_ chemin: String, titre: String) async {
        guard taches[chemin] == nil, let entree = index[chemin], let url = AdresseSite.url(pour: chemin) else { return }
        do {
            let reponse = try await telechargeur.telecharger(url: url, etag: entree.etag, titre: titre)
            guard case .recu(let donnees, let etag, let statut) = reponse, statut == 200,
                  PDFStore.estUnPDF(donnees), index[chemin] != nil else { return }
            try enregistrer(donnees, chemin: chemin, etag: etag)
        } catch {
            journal.debug("Rafraîchissement silencieux échoué : \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: Privé

    /// Vrai tant que ce téléchargement est celui en cours pour ce chemin.
    private func estCourant(_ chemin: String, _ jeton: UUID) -> Bool {
        taches[chemin]?.jeton == jeton
    }

    private func executer(chemin: String, url: URL, titre: String, etag: String?, jeton: UUID) async {
        defer { if estCourant(chemin, jeton) { taches[chemin] = nil } }
        do {
            let reponse = try await telechargeur.telecharger(url: url, etag: etag, titre: titre)
            try Task.checkCancellation()
            guard estCourant(chemin, jeton) else { return }
            switch reponse {
            case .nonModifie:
                if let entree = index[chemin] {
                    etats[chemin] = .disponible(dossiers.fichierPDF(chemin: chemin), taille: entree.taille)
                } else {
                    etats[chemin] = .echec(PDFStore.messageEchec)
                }
            case .recu(let donnees, let etagRecu, let statut):
                guard statut == 200 else {
                    etats[chemin] = .echec(PDFStore.messageEchec)
                    return
                }
                guard PDFStore.estUnPDF(donnees) else {
                    etats[chemin] = .echec(PDFStore.messagePasUnPDF)
                    return
                }
                try enregistrer(donnees, chemin: chemin, etag: etagRecu)
            }
        } catch is CancellationError {
            // L'état a déjà été remis par annuler().
        } catch let erreur as URLError where erreur.code == .cancelled {
            // Idem.
        } catch {
            journal.notice("Téléchargement du PDF impossible : \(String(describing: error), privacy: .public)")
            if estCourant(chemin, jeton) { etats[chemin] = .echec(PDFStore.messageEchec) }
        }
    }

    private func enregistrer(_ donnees: Data, chemin: String, etag: String?) throws {
        try dossiers.creer(dossiers.dossierPDF, exclureDeLaSauvegarde: true)
        let destination = dossiers.fichierPDF(chemin: chemin)
        try dossiers.ecrire(donnees, vers: destination, exclureDeLaSauvegarde: true)
        index[chemin] = EntreeIndexPDF(taille: donnees.count, telechargeLe: horloge.maintenant, etag: etag)
        etats[chemin] = .disponible(destination, taille: donnees.count)
        sauvegarderIndex()
    }

    private func sauvegarderIndex() {
        do {
            let donnees = try PDFStore.encodeur().encode(index)
            try dossiers.ecrire(donnees, vers: dossiers.fichierIndexPDF, exclureDeLaSauvegarde: true)
        } catch {
            journal.error("Index des PDF non enregistré : \(String(describing: error), privacy: .public)")
        }
    }

    nonisolated static func estUnPDF(_ donnees: Data) -> Bool {
        donnees.prefix(4) == Data("%PDF".utf8)
    }

    nonisolated static func encodeur() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    nonisolated static func decodeur() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
