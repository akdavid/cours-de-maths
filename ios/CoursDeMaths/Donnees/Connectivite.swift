import Foundation
import Network
import Observation

/// État de la connexion, observé par NWPathMonitor (ou forcé en mode test).
@MainActor
@Observable
final class Connectivite {
    private(set) var enLigne: Bool

    @ObservationIgnored private var moniteur: NWPathMonitor?

    init(forcee: Bool? = nil) {
        if let forcee {
            enLigne = forcee
            return
        }
        enLigne = true
        moniteur = Connectivite.demarrerMoniteur { [weak self] ok in
            Task { @MainActor [weak self] in
                self?.mettreAJour(ok)
            }
        }
    }

    /// Le moniteur rappelle sur sa propre file : la fermeture est formée hors du main actor.
    private nonisolated static func demarrerMoniteur(surChangement: @escaping @Sendable (Bool) -> Void) -> NWPathMonitor {
        let moniteur = NWPathMonitor()
        moniteur.pathUpdateHandler = { chemin in
            surChangement(chemin.status == .satisfied)
        }
        moniteur.start(queue: DispatchQueue(label: "io.github.akdavid.coursdemaths.connectivite"))
        return moniteur
    }

    private func mettreAJour(_ ok: Bool) {
        if enLigne != ok { enLigne = ok }
    }
}
