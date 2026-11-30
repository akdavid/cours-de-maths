import Foundation

/// Comment une question entre dans une série.
enum ModeQuestion: String, Codable, Sendable, Hashable {
    /// Déjà vue, échéance atteinte.
    case due
    /// Jamais vue.
    case nouvelle
    /// Déjà vue, pas encore due : ni promotion ni changement d'échéance si juste.
    case revisionLibre
}

/// Répétition espacée de type Leitner, boîtes 1 à 5.
struct MoteurLeitner: Sendable {
    static let boiteMaitrise = 4
    static let boiteMax = 5

    /// Intervalle en jours pour les boîtes 1 à 5.
    var intervalles: [Int] = [1, 2, 4, 8, 16]

    func intervalle(boite: Int) -> Int {
        let b = min(max(boite, 1), MoteurLeitner.boiteMax)
        return intervalles.indices.contains(b - 1) ? intervalles[b - 1] : 1
    }

    static func mode(etat: EtatQuestion?, aujourdhui: JourCalendaire) -> ModeQuestion {
        guard let etat else { return .nouvelle }
        return etat.echeance <= aujourdhui ? .due : .revisionLibre
    }

    func appliquer(etat: EtatQuestion?, juste: Bool, mode: ModeQuestion,
                   aujourdhui: JourCalendaire, maintenant: Date) -> EtatQuestion {
        guard let etat else {
            let boite = juste ? 2 : 1
            return EtatQuestion(boite: boite,
                                echeance: aujourdhui.ajoutant(jours: intervalle(boite: boite)),
                                vues: 1,
                                justes: juste ? 1 : 0,
                                derniereReponse: maintenant)
        }
        var e = etat
        e.vues += 1
        if juste { e.justes += 1 }
        e.derniereReponse = maintenant
        guard juste else {
            e.boite = 1
            e.echeance = aujourdhui.ajoutant(jours: intervalle(boite: 1))
            return e
        }
        switch mode {
        case .due, .nouvelle:
            e.boite = min(e.boite + 1, MoteurLeitner.boiteMax)
            e.echeance = aujourdhui.ajoutant(jours: intervalle(boite: e.boite))
        case .revisionLibre:
            break
        }
        return e
    }
}
