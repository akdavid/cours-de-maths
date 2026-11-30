import Foundation

/// Ce qu'il faut savoir pour choisir le mot d'encouragement.
struct ContexteEncouragement: Sendable {
    var aujourdhui: JourCalendaire
    var epreuves: [Epreuve]
    var serieTermineeAujourdhui: Bool
    var serieActuelle: Int
    var dernierJourActif: JourCalendaire?
}

enum Encouragements {
    static let phrasesDuJour = [
        "Trois fois 15 minutes valent mieux qu'une fois 45 minutes.",
        "Sans calculatrice\u{00A0}: c'est comme ça que les réflexes reviennent.",
        "Une erreur aujourd'hui, c'est une question qui reviendra demain. C'est fait pour.",
        "Lis la question jusqu'au bout avant de calculer.",
        "Un calcul par ligne\u{00A0}: le signe = relie deux nombres égaux.",
        "Les automatismes valent 6 points sur 20 à l'épreuve anticipée.",
        "La régularité compte plus que la durée.",
        "Ce qui demande un effort aujourd'hui deviendra un réflexe.",
        "Cinq minutes maintenant, c'est du temps gagné en juin.",
        "Doubler, prendre la moitié\u{00A0}: c'est souvent le plus rapide de tête.",
    ]

    static let origine = JourCalendaire(annee: 2026, mois: 1, jour: 1)!

    /// Le premier cas qui s'applique.
    static func phrase(contexte c: ContexteEncouragement) -> String {
        // 1. Jour d'une épreuve confirmée.
        if c.epreuves.contains(where: { $0.dateConfirmee && $0.date == c.aujourdhui }) {
            return "C'est le jour J. Lis chaque question jusqu'au bout. Bon courage."
        }
        // 2. Série terminée aujourd'hui.
        if c.serieTermineeAujourdhui {
            return "C'est fait pour aujourd'hui. À demain."
        }
        // 3. Épreuve anticipée dans 1 à 14 jours.
        if let anticipee = c.epreuves.first(where: { $0.id == "anticipee" }) {
            let n = c.aujourdhui.joursJusqua(anticipee.date)
            if (1...14).contains(n) {
                return "Dernière ligne droite\u{00A0}: une série par jour jusqu'au \(FormatDate.jourMois(anticipee.date))."
            }
        }
        // 4. Série de 3 jours ou plus.
        if c.serieActuelle >= 3 {
            return "\(c.serieActuelle) jours d'affilée\u{00A0}: les réflexes s'installent."
        }
        // 5. Reprise après au moins 3 jours.
        if let dernier = c.dernierJourActif, dernier.joursJusqua(c.aujourdhui) >= 3 {
            return "On reprend tranquillement\u{00A0}: une série de 10 questions, et c'est reparti."
        }
        // 6. Phrase du jour.
        return phraseDuJour(c.aujourdhui)
    }

    static func phraseDuJour(_ jour: JourCalendaire) -> String {
        let n = origine.joursJusqua(jour)
        let i = ((n % phrasesDuJour.count) + phrasesDuJour.count) % phrasesDuJour.count
        return phrasesDuJour[i]
    }
}
