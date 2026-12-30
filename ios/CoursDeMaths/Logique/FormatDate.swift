import Foundation

/// Dates en français (fr_FR), indépendamment de la langue de l'iPhone.
enum FormatDate {
    static let mois = ["janvier", "février", "mars", "avril", "mai", "juin",
                       "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    static let moisCourts = ["janv.", "févr.", "mars", "avr.", "mai", "juin",
                             "juil.", "août", "sept.", "oct.", "nov.", "déc."]
    static let joursSemaine = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"]
    static let joursCourts = ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."]
    static let initiales = ["L", "M", "M", "J", "V", "S", "D"]

    static func numero(_ j: JourCalendaire) -> String { j.jour == 1 ? "1er" : "\(j.jour)" }

    static func nomJour(_ j: JourCalendaire) -> String { joursSemaine[j.jourDeLaSemaine - 1] }

    /// « 30 novembre »
    static func jourMois(_ j: JourCalendaire) -> String { "\(numero(j)) \(mois[j.mois - 1])" }

    /// « lundi 30 novembre »
    static func jourSemaineMois(_ j: JourCalendaire) -> String { "\(nomJour(j)) \(jourMois(j))" }

    /// « 29 novembre 2026 »
    static func complet(_ j: JourCalendaire) -> String { "\(jourMois(j)) \(j.annee)" }

    /// « lundi 21 juin 2027 »
    static func completAvecJour(_ j: JourCalendaire) -> String { "\(nomJour(j)) \(complet(j))" }

    /// « lun. 30 nov. »
    static func court(_ j: JourCalendaire) -> String {
        "\(joursCourts[j.jourDeLaSemaine - 1]) \(numero(j)) \(moisCourts[j.mois - 1])"
    }

    /// « Semaine du 30 novembre »
    static func semaineDu(_ j: JourCalendaire) -> String { "Semaine du \(jourMois(j))" }

    /// « Semaine du lundi 30 novembre », ou « Dimanche 29 novembre » si ce n'est pas un lundi.
    static func semaineDetaillee(_ j: JourCalendaire) -> String {
        j.estUnLundi ? "Semaine du \(jourSemaineMois(j))" : majuscule(jourSemaineMois(j))
    }

    /// « Novembre 2026 »
    static func moisAnnee(cle: Int) -> String {
        let annee = cle / 100
        let m = min(max(cle % 100, 1), 12)
        return majuscule(mois[m - 1]) + " \(annee)"
    }

    /// « Hier », « Aujourd'hui », sinon « Mercredi 2 décembre ».
    static func relatif(_ j: JourCalendaire, aujourdhui: JourCalendaire) -> String {
        switch j.joursJusqua(aujourdhui) {
        case 0: "Aujourd'hui"
        case 1: "Hier"
        case -1: "Demain"
        default: majuscule(jourSemaineMois(j))
        }
    }

    static func majuscule(_ s: String) -> String {
        guard let premier = s.first else { return s }
        return premier.uppercased() + s.dropFirst()
    }

    /// « 19:00 »
    static func heure(minutes: Int) -> String {
        String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60)
    }

    /// Heure d'une date à Paris : « 20:14 ».
    static func heure(_ date: Date) -> String {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = JourCalendaire.fuseauParis
        let c = calendrier.dateComponents([.hour, .minute], from: date)
        return heure(minutes: (c.hour ?? 0) * 60 + (c.minute ?? 0))
    }

    /// « aujourd'hui à 20:14 », « hier à 08:02 », « le 29 novembre à 20:14 ».
    static func momentRelatif(_ date: Date, aujourdhui: JourCalendaire) -> String {
        let jour = JourCalendaire(date: date)
        let h = heure(date)
        switch jour.joursJusqua(aujourdhui) {
        case 0: return "aujourd'hui à \(h)"
        case 1: return "hier à \(h)"
        default: return "le \(jourMois(jour)) à \(h)"
        }
    }

    /// « 4 min 12 s » ; à partir d'une heure, « 8 h 15 min » (sans les secondes).
    static func duree(_ secondes: TimeInterval) -> String {
        let total = max(0, Int(secondes.rounded()))
        if total >= 3_600 { return heuresMinutes(total / 60) }
        let m = total / 60
        let s = total % 60
        if m == 0 { return "\(s)\u{00A0}s" }
        return s == 0 ? "\(m)\u{00A0}min" : "\(m)\u{00A0}min \(s)\u{00A0}s"
    }

    /// « 4 min » (au moins 1 min) ; à partir d'une heure, « 1 h 5 min ».
    static func dureeCourte(_ secondes: TimeInterval) -> String {
        let minutes = max(1, Int((secondes / 60).rounded()))
        return minutes >= 60 ? heuresMinutes(minutes) : "\(minutes)\u{00A0}min"
    }

    /// « 2 h », « 8 h 15 min », « 1 h 5 min ».
    private static func heuresMinutes(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        return m == 0 ? "\(h)\u{00A0}h" : "\(h)\u{00A0}h \(m)\u{00A0}min"
    }

    /// « 32 Ko », « 1,2 Mo ».
    static func taille(_ octets: Int) -> String {
        if octets < 1_000_000 {
            return "\(max(1, Int((Double(octets) / 1_000).rounded())))\u{00A0}Ko"
        }
        let mo = Double(octets) / 1_000_000
        return String(format: "%.1f\u{00A0}Mo", mo).replacingOccurrences(of: ".", with: ",")
    }

    /// « 2,5 », « 3 ».
    static func nombre(_ n: Double) -> String {
        n == n.rounded() ? "\(Int(n))" : String(format: "%.1f", n).replacingOccurrences(of: ".", with: ",")
    }

    /// « 1,5 séance faite », « 2,5 séances faites ».
    static func seancesFaites(_ n: Double) -> String {
        "\(nombre(n)) \(n >= 2 ? "séances faites" : "séance faite")"
    }

    /// Accord simple : « 1 jour », « 4 jours ».
    static func pluriel(_ n: Int, _ singulier: String, _ pluriel: String? = nil) -> String {
        "\(n) " + (abs(n) >= 2 ? (pluriel ?? singulier + "s") : singulier)
    }
}
