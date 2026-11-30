import Foundation
import Observation

/// Source de l'heure, injectable pour les tests.
protocol Horloge: Sendable {
    var maintenant: Date { get }
}

struct HorlogeSysteme: Horloge {
    var maintenant: Date { Date() }
}

/// Toujours la même date.
struct HorlogeFixe: Horloge {
    let date: Date
    var maintenant: Date { date }
}

/// Démarre à une date donnée puis avance au rythme réel (argument --date-simulee).
/// Le jour reste celui de la date simulée, mais les durées de série sont vraies.
struct HorlogeSimulee: Horloge {
    let depart: Date
    let lancement: Date

    init(depart: Date, lancement: Date = Date()) {
        self.depart = depart
        self.lancement = lancement
    }

    var maintenant: Date { depart.addingTimeInterval(Date().timeIntervalSince(lancement)) }
}

/// Le jour courant à Paris, observable par les vues.
///
/// Le jour change à minuit heure de Paris, même si l'iPhone est réglé sur un autre fuseau :
/// une tâche se réveille à chaque minuit de Paris. NSCalendarDayChanged (minuit local) et le retour
/// au premier plan déclenchent aussi une vérification.
@MainActor
@Observable
final class HorlogeApp {
    @ObservationIgnored let source: any Horloge
    private(set) var aujourdhui: JourCalendaire
    /// Centre où s'abonner à NSCalendarDayChanged (un centre à part dans les tests).
    @ObservationIgnored private let centreNotifications: NotificationCenter
    /// Jeton de l'observateur NSCalendarDayChanged, retiré à la destruction.
    @ObservationIgnored nonisolated(unsafe) private var observateur: (any NSObjectProtocol)?
    /// Tâche qui se réveille à chaque minuit de Paris, annulée à la destruction.
    @ObservationIgnored nonisolated(unsafe) private var minuitParis: Task<Void, Never>?

    init(source: any Horloge, centreNotifications: NotificationCenter = .default) {
        self.source = source
        self.centreNotifications = centreNotifications
        aujourdhui = JourCalendaire(date: source.maintenant, fuseau: JourCalendaire.fuseauParis)
        observateur = centreNotifications.addObserver(forName: .NSCalendarDayChanged, object: nil,
                                                      queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.rafraichir()
            }
        }
        minuitParis = Task { [weak self] in
            while !Task.isCancelled {
                guard let delai = self?.secondesAvantMinuitParis() else { return }
                try? await Task.sleep(for: .seconds(delai))
                self?.rafraichir()
            }
        }
    }

    // Les deux propriétés ne sont écrites que dans init : les lire ici, hors de l'acteur principal,
    // est sûr (plus aucune autre référence à l'horloge).
    deinit {
        minuitParis?.cancel()
        if let observateur { centreNotifications.removeObserver(observateur) }
    }

    /// La tâche de minuit (tests : elle est annulée quand l'horloge disparaît).
    var tacheMinuit: Task<Void, Never>? { minuitParis }

    var maintenant: Date { source.maintenant }

    /// Délai jusqu'au prochain minuit de Paris, plus une seconde de marge.
    func secondesAvantMinuitParis() -> Double {
        let instant = source.maintenant
        let demain = JourCalendaire(date: instant, fuseau: JourCalendaire.fuseauParis).ajoutant(jours: 1)
        return max(1, demain.debut(dans: JourCalendaire.fuseauParis).timeIntervalSince(instant) + 1)
    }

    func rafraichir() {
        let jour = JourCalendaire(date: source.maintenant, fuseau: JourCalendaire.fuseauParis)
        if jour != aujourdhui { aujourdhui = jour }
    }
}
