import Foundation
import Observation
import os

/// La progression de l'élève : boîtes Leitner et séries terminées, dans progression.json.
@MainActor
@Observable
final class ProgressStore {
    private(set) var progression: Progression
    /// La dernière écriture de progression.json a échoué (disque plein…) : la progression en mémoire
    /// n'est pas encore sur l'iPhone. Nouvel essai à chaque réponse et au passage en arrière-plan ;
    /// le bilan et les Réglages le signalent.
    private(set) var sauvegardeEnEchec = false

    @ObservationIgnored private let dossiers: Dossiers
    @ObservationIgnored private let moteur = MoteurLeitner()
    @ObservationIgnored private let journal = Logger(subsystem: "io.github.akdavid.coursdemaths", category: "progression")

    init(dossiers: Dossiers) {
        self.dossiers = dossiers
        let url = dossiers.fichierProgression
        var erreurLecture: String?
        if let donnees = dossiers.lire(url) {
            do {
                progression = try ProgressStore.decodeur().decode(Progression.self, from: donnees)
            } catch {
                let horodatage = Int(Date().timeIntervalSince1970)
                let destination = dossiers.racine.appending(path: "progression-illisible-\(horodatage).json")
                try? FileManager.default.moveItem(at: url, to: destination)
                erreurLecture = String(describing: error)
                progression = Progression()
            }
        } else {
            progression = Progression()
        }
        if let erreurLecture {
            journal.error("Progression illisible, mise de côté : \(erreurLecture, privacy: .public)")
        }
    }

    var etats: [String: EtatQuestion] { progression.questions }

    /// Les jours (à Paris) où au moins une série a été terminée, ou arrêtée après assez de réponses
    /// (série partielle). Un ensemble : plusieurs séries le même jour ne comptent qu'une fois.
    var joursActifs: Set<JourCalendaire> { Set(progression.series.map(\.jour)) }

    func etat(_ id: String) -> EtatQuestion? { progression.questions[id] }

    func series(du jour: JourCalendaire) -> [ResumeSerie] {
        progression.series.filter { $0.jour == jour }
    }

    /// Applique le moteur Leitner puis sauvegarde immédiatement.
    func enregistrer(questionId: String, juste: Bool, mode: ModeQuestion, aujourdhui: JourCalendaire, maintenant: Date) {
        let nouvel = moteur.appliquer(etat: progression.questions[questionId], juste: juste, mode: mode,
                                      aujourdhui: aujourdhui, maintenant: maintenant)
        progression.questions[questionId] = nouvel
        sauvegarder()
    }

    /// Enregistre une série terminée ou partielle. Une série déjà enregistrée sous le même identifiant
    /// (enregistrement partiel au passage en arrière-plan, puis arrêt ou bilan) est remplacée :
    /// une série ne compte jamais deux fois.
    func terminerSerie(_ resume: ResumeSerie) {
        if let i = progression.series.lastIndex(where: { $0.id == resume.id }) {
            progression.series[i] = resume
        } else {
            progression.series.append(resume)
        }
        if progression.series.count > Progression.maxSeries {
            progression.series.removeFirst(progression.series.count - Progression.maxSeries)
        }
        sauvegarder()
    }

    func reinitialiser() {
        progression = Progression()
        dossiers.supprimer(dossiers.fichierProgression)
        sauvegardeEnEchec = false
    }

    /// Nouvel essai si la dernière écriture a échoué (passage en arrière-plan).
    func reessayerSauvegarde() {
        guard sauvegardeEnEchec else { return }
        sauvegarder()
    }

    private func sauvegarder() {
        do {
            let donnees = try ProgressStore.encodeur().encode(progression)
            try dossiers.ecrire(donnees, vers: dossiers.fichierProgression, exclureDeLaSauvegarde: false)
            if sauvegardeEnEchec { sauvegardeEnEchec = false }
        } catch {
            if !sauvegardeEnEchec { sauvegardeEnEchec = true }
            journal.error("Sauvegarde impossible : \(String(describing: error), privacy: .public)")
        }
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
