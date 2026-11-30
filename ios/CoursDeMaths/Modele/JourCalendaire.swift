import Foundation

/// Un jour civil, sans heure. Pour l'app, le « jour » est toujours celui de Paris.
///
/// L'arithmétique est purement calendaire (nombre de jours depuis le 1er janvier 1970),
/// donc insensible aux changements d'heure et au fuseau de l'iPhone.
struct JourCalendaire: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    let annee: Int
    let mois: Int
    let jour: Int

    /// Le fuseau de référence de l'app.
    static let fuseauParis: TimeZone = TimeZone(identifier: "Europe/Paris") ?? TimeZone(secondsFromGMT: 3600)!

    init?(annee: Int, mois: Int, jour: Int) {
        guard (1...12).contains(mois),
              jour >= 1,
              jour <= JourCalendaire.nombreDeJours(annee: annee, mois: mois) else { return nil }
        self.annee = annee
        self.mois = mois
        self.jour = jour
    }

    private init(valide annee: Int, _ mois: Int, _ jour: Int) {
        self.annee = annee
        self.mois = mois
        self.jour = jour
    }

    /// Lit une chaîne « AAAA-MM-JJ ». Une date inexistante renvoie nil.
    init?(_ chaine: String) {
        let morceaux = chaine.split(separator: "-", omittingEmptySubsequences: false)
        guard morceaux.count == 3,
              morceaux[0].count == 4, morceaux[1].count == 2, morceaux[2].count == 2,
              morceaux.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let a = Int(morceaux[0]), let m = Int(morceaux[1]), let j = Int(morceaux[2]) else { return nil }
        self.init(annee: a, mois: m, jour: j)
    }

    /// Le jour civil de `date` dans `fuseau` (Paris par défaut).
    init(date: Date, fuseau: TimeZone = JourCalendaire.fuseauParis) {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = fuseau
        let c = calendrier.dateComponents([.year, .month, .day], from: date)
        self.init(valide: c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    init(numero: Int) {
        let (a, m, j) = JourCalendaire.civil(depuisEpoque: numero)
        self.init(valide: a, m, j)
    }

    // MARK: Codable

    init(from decoder: Decoder) throws {
        let conteneur = try decoder.singleValueContainer()
        let chaine = try conteneur.decode(String.self)
        guard let valeur = JourCalendaire(chaine) else {
            throw DecodingError.dataCorruptedError(in: conteneur, debugDescription: "Date invalide : \(chaine)")
        }
        self = valeur
    }

    func encode(to encoder: Encoder) throws {
        var conteneur = encoder.singleValueContainer()
        try conteneur.encode(description)
    }

    // MARK: Calculs

    var description: String {
        String(format: "%04d-%02d-%02d", annee, mois, jour)
    }

    /// Nombre de jours depuis le 1er janvier 1970.
    var numero: Int { JourCalendaire.joursDepuisEpoque(annee: annee, mois: mois, jour: jour) }

    /// 1 = lundi … 7 = dimanche.
    var jourDeLaSemaine: Int { ((numero + 3) % 7 + 7) % 7 + 1 }

    var estUnLundi: Bool { jourDeLaSemaine == 1 }

    func ajoutant(jours: Int) -> JourCalendaire { JourCalendaire(numero: numero + jours) }

    var lundiDeLaSemaine: JourCalendaire { ajoutant(jours: 1 - jourDeLaSemaine) }

    var lendemain: JourCalendaire { ajoutant(jours: 1) }
    var veille: JourCalendaire { ajoutant(jours: -1) }

    /// Nombre de jours civils de `self` jusqu'à `autre` (négatif si `autre` est passé).
    func joursJusqua(_ autre: JourCalendaire) -> Int { autre.numero - numero }

    /// Minuit au début de ce jour, dans `fuseau`.
    func debut(dans fuseau: TimeZone = JourCalendaire.fuseauParis) -> Date {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = fuseau
        return calendrier.date(from: DateComponents(year: annee, month: mois, day: jour))
            ?? Date(timeIntervalSince1970: Double(numero) * 86_400)
    }

    /// Ce jour à une heure donnée, dans `fuseau`.
    func date(heure: Int, minute: Int = 0, dans fuseau: TimeZone = JourCalendaire.fuseauParis) -> Date {
        var calendrier = Calendar(identifier: .gregorian)
        calendrier.timeZone = fuseau
        return calendrier.date(from: DateComponents(year: annee, month: mois, day: jour, hour: heure, minute: minute))
            ?? debut(dans: fuseau)
    }

    /// AAAAMMJJ, pour la graine des séries.
    var aaaammjj: Int { annee * 10_000 + mois * 100 + jour }

    static func < (a: JourCalendaire, b: JourCalendaire) -> Bool {
        (a.annee, a.mois, a.jour) < (b.annee, b.mois, b.jour)
    }

    // MARK: Calendrier grégorien

    static func estBissextile(_ annee: Int) -> Bool {
        (annee % 4 == 0 && annee % 100 != 0) || annee % 400 == 0
    }

    static func nombreDeJours(annee: Int, mois: Int) -> Int {
        switch mois {
        case 2: return estBissextile(annee) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Algorithme « days from civil » (H. Hinnant).
    static func joursDepuisEpoque(annee a0: Int, mois m: Int, jour j: Int) -> Int {
        let a = m <= 2 ? a0 - 1 : a0
        let ere = (a >= 0 ? a : a - 399) / 400
        let ade = a - ere * 400
        let mp = (m + 9) % 12
        let jda = (153 * mp + 2) / 5 + j - 1
        let jde = ade * 365 + ade / 4 - ade / 100 + jda
        return ere * 146_097 + jde - 719_468
    }

    static func civil(depuisEpoque z0: Int) -> (Int, Int, Int) {
        let z = z0 + 719_468
        let ere = (z >= 0 ? z : z - 146_096) / 146_097
        let jde = z - ere * 146_097
        let ade = (jde - jde / 1_460 + jde / 36_524 - jde / 146_096) / 365
        let a = ade + ere * 400
        let jda = jde - (365 * ade + ade / 4 - ade / 100)
        let mp = (5 * jda + 2) / 153
        let j = jda - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (m <= 2 ? a + 1 : a, m, j)
    }
}
