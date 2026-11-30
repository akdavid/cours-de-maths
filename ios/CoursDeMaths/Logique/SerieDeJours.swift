import Foundation

/// État d'une pastille de la semaine (lundi à dimanche).
enum EtatPastille: Sendable, Hashable {
    /// Au moins une série terminée ce jour-là.
    case fait
    /// Aujourd'hui, pas encore fait.
    case aujourdhui
    /// Jour passé sans série.
    case manque
    /// Jour à venir.
    case aVenir
}

enum SerieDeJours {
    /// Jours consécutifs en remontant depuis aujourd'hui (s'il est actif), sinon depuis hier.
    static func actuelle(joursActifs: Set<JourCalendaire>, aujourdhui: JourCalendaire) -> Int {
        var jour: JourCalendaire
        if joursActifs.contains(aujourdhui) {
            jour = aujourdhui
        } else if joursActifs.contains(aujourdhui.veille) {
            jour = aujourdhui.veille
        } else {
            return 0
        }
        var n = 0
        while joursActifs.contains(jour) {
            n += 1
            jour = jour.veille
        }
        return n
    }

    /// La plus longue suite de jours consécutifs.
    static func record(joursActifs: Set<JourCalendaire>) -> Int {
        let numeros = joursActifs.map(\.numero).sorted()
        var meilleur = 0
        var courant = 0
        var precedent: Int?
        for n in numeros {
            if let p = precedent, n == p + 1 {
                courant += 1
            } else {
                courant = 1
            }
            meilleur = max(meilleur, courant)
            precedent = n
        }
        return meilleur
    }

    static func semaine(joursActifs: Set<JourCalendaire>, aujourdhui: JourCalendaire) -> [(jour: JourCalendaire, etat: EtatPastille)] {
        let lundi = aujourdhui.lundiDeLaSemaine
        return (0..<7).map { d in
            let jour = lundi.ajoutant(jours: d)
            let etat: EtatPastille
            if joursActifs.contains(jour) {
                etat = .fait
            } else if jour == aujourdhui {
                etat = .aujourdhui
            } else if jour < aujourdhui {
                etat = .manque
            } else {
                etat = .aVenir
            }
            return (jour, etat)
        }
    }
}
