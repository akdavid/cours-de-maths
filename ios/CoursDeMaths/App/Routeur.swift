import Foundation
import Observation

/// Destinations empilées dans les onglets.
enum Route: Hashable {
    case seance(Int)
    case notion(String)
    /// Les points à retravailler et les demandes notés pendant les séances.
    case notes
    /// `nomFichier` : nom du PDF partagé ou imprimé, sans extension (« Séance 02 – Division et nombres relatifs »).
    case pdf(chemin: String, titre: String, nomFichier: String)
}

/// État de navigation global.
@MainActor
@Observable
final class Routeur {
    enum Onglet: Hashable {
        case aujourdhui
        case automatismes
        case seances
        case calendrier
    }

    var onglet: Onglet = .aujourdhui
    /// La série présentée en plein écran.
    var serieEnCours: SerieEnCours?
    var reglagesAffiches = false
    /// Série du jour demandée (notification) pendant que la feuille Réglages était ouverte :
    /// présentée à la fin de sa fermeture.
    var serieDuJourApresReglages = false

    func fermerSerie() {
        serieEnCours = nil
    }
}
