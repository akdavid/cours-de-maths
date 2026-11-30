import Foundation

enum EtatCompte: Sendable, Hashable {
    case dansJours(Int)
    /// Date non confirmée : nombre de semaines arrondi jusqu'à la date estimée (jamais affiché).
    case estimation(semaines: Int)
    case demain
    case aujourdhui
    case passee
}

enum CompteARebours {
    /// Une épreuve non confirmée reste affichée jusqu'à sa date estimée + 7 jours.
    static let delaiEstimation = 7

    static func etat(epreuve: Epreuve, aujourdhui: JourCalendaire) -> EtatCompte {
        let n = aujourdhui.joursJusqua(epreuve.date)
        if epreuve.dateConfirmee {
            switch n {
            case ..<0: return .passee
            case 0: return .aujourdhui
            case 1: return .demain
            default: return .dansJours(n)
            }
        }
        if n < -delaiEstimation { return .passee }
        let semaines = Int((Double(max(0, n)) / 7).rounded())
        return .estimation(semaines: semaines)
    }

    static func estVisible(epreuve: Epreuve, aujourdhui: JourCalendaire) -> Bool {
        etat(epreuve: epreuve, aujourdhui: aujourdhui) != .passee
    }

    /// La prochaine épreuve à date confirmée ; à défaut, la prochaine épreuve estimée.
    static func epreuveHeros(epreuves: [Epreuve], aujourdhui: JourCalendaire) -> Epreuve? {
        let visibles = epreuves.filter { estVisible(epreuve: $0, aujourdhui: aujourdhui) }
            .sorted { $0.date < $1.date }
        return visibles.first { $0.dateConfirmee } ?? visibles.first
    }

    /// Les autres épreuves à venir, par ordre de date.
    static func epreuvesSecondaires(epreuves: [Epreuve], aujourdhui: JourCalendaire) -> [Epreuve] {
        let heros = epreuveHeros(epreuves: epreuves, aujourdhui: aujourdhui)
        return epreuves.filter { estVisible(epreuve: $0, aujourdhui: aujourdhui) && $0.id != heros?.id }
            .sorted { $0.date < $1.date }
    }

    /// Jamais de compte à rebours chiffré vers une épreuve dont la date n'est pas confirmée (comme sur le
    /// site) : « Date à confirmer », puis, autour de la date estimée, « Estimation : cette semaine ou la
    /// suivante », sans nombre.
    static func texteEstimation(semaines: Int) -> String {
        semaines <= 1 ? "Estimation\u{00A0}: cette semaine ou la suivante" : "Date à confirmer"
    }

    /// Ce que VoiceOver ajoute au détail d'une épreuve non confirmée (qui dit déjà « date à confirmer ») :
    /// rien, sauf autour de la date estimée.
    static func texteOralEstimation(semaines: Int) -> String? {
        semaines <= 1 ? "Estimation : cette semaine ou la suivante." : nil
    }

    /// « dans 178 jours », « demain », « aujourd'hui » ; « Date à confirmer » sans date confirmée.
    static func texteCourt(_ etat: EtatCompte) -> String {
        switch etat {
        case .dansJours(let n): "dans \(n) jours"
        case .estimation(let s): texteEstimation(semaines: s)
        case .demain: "demain"
        case .aujourdhui: "aujourd'hui"
        case .passee: "passée"
        }
    }

    /// Jours restants avant l'épreuve anticipée (pour la carte du parcours).
    static func joursAvant(epreuve: Epreuve?, aujourdhui: JourCalendaire) -> Int? {
        guard let epreuve else { return nil }
        let n = aujourdhui.joursJusqua(epreuve.date)
        return n >= 0 ? n : nil
    }
}
