import BackgroundTasks
import Foundation

/// La vérification du site quand l'app est fermée, pour annoncer une nouvelle consigne sans serveur.
/// iOS choisit le moment (batterie, réseau, habitudes de l'élève) : de une heure à une journée environ.
/// Il ne réveille plus l'app si l'élève l'a fermée depuis le sélecteur d'apps, ou s'il a désactivé
/// « Actualiser en arrière-plan ». Indisponible dans le simulateur.
enum ActualisationFond {
    /// Le même que dans project.yml (BGTaskSchedulerPermittedIdentifiers).
    static let identifiant = "io.github.akdavid.coursdemaths.consignes"

    static func planifier() {
        let demande = BGAppRefreshTaskRequest(identifier: identifiant)
        demande.earliestBeginDate = Date(timeIntervalSinceNow: 3_600)
        try? BGTaskScheduler.shared.submit(demande)
    }
}
