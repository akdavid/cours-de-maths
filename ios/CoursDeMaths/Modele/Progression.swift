import Foundation

/// État Leitner d'une question déjà vue.
struct EtatQuestion: Codable, Sendable, Hashable {
    var boite: Int
    var echeance: JourCalendaire
    var vues: Int
    var justes: Int
    var derniereReponse: Date

    var estMaitrisee: Bool { boite >= MoteurLeitner.boiteMaitrise }
}

/// Résumé d'une série terminée (bilan atteint), ou arrêtée après assez de réponses pour compter
/// (`partielle`, voir `SerieEnCours.reponsesPourCompter`).
struct ResumeSerie: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var jour: JourCalendaire
    var debut: Date
    var fin: Date
    var nbQuestions: Int
    var nbJustes: Int
    var notions: [String]
    var erreurs: [String]
    /// « jour » ou « notion:<id> ».
    var portee: String
    /// Série arrêtée avant la dernière question : `nbQuestions` compte alors les réponses données.
    var partielle: Bool = false

    var duree: TimeInterval { max(0, fin.timeIntervalSince(debut)) }
}

/// Progression persistée dans progression.json (schéma 1).
struct Progression: Codable, Sendable, Hashable {
    static let schemaActuel = 1
    static let maxSeries = 1_000

    var schema: Int = Progression.schemaActuel
    var questions: [String: EtatQuestion] = [:]
    var series: [ResumeSerie] = []
}

// MARK: Décodage tolérant
//
// Une clé absente prend sa valeur par défaut : un progression.json écrit par une version
// précédente de l'app (ou à laquelle une version future ajoute un champ) reste lisible,
// au lieu d'être mis de côté avec toute la progression de l'élève.

extension EtatQuestion {
    enum CodingKeys: String, CodingKey {
        case boite, echeance, vues, justes, derniereReponse
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        boite = try c.decodeIfPresent(Int.self, forKey: .boite) ?? 1
        echeance = try c.decode(JourCalendaire.self, forKey: .echeance)
        vues = try c.decodeIfPresent(Int.self, forKey: .vues) ?? 0
        justes = try c.decodeIfPresent(Int.self, forKey: .justes) ?? 0
        derniereReponse = try c.decodeIfPresent(Date.self, forKey: .derniereReponse) ?? .distantPast
    }
}

extension ResumeSerie {
    enum CodingKeys: String, CodingKey {
        case id, jour, debut, fin, nbQuestions, nbJustes, notions, erreurs, portee, partielle
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        jour = try c.decode(JourCalendaire.self, forKey: .jour)
        debut = try c.decodeIfPresent(Date.self, forKey: .debut) ?? jour.debut()
        fin = try c.decodeIfPresent(Date.self, forKey: .fin) ?? debut
        nbQuestions = try c.decodeIfPresent(Int.self, forKey: .nbQuestions) ?? 0
        nbJustes = try c.decodeIfPresent(Int.self, forKey: .nbJustes) ?? 0
        notions = try c.decodeIfPresent([String].self, forKey: .notions) ?? []
        erreurs = try c.decodeIfPresent([String].self, forKey: .erreurs) ?? []
        portee = try c.decodeIfPresent(String.self, forKey: .portee) ?? "jour"
        partielle = try c.decodeIfPresent(Bool.self, forKey: .partielle) ?? false
    }
}

extension Progression {
    enum CodingKeys: String, CodingKey {
        case schema, questions, series
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decodeIfPresent(Int.self, forKey: .schema) ?? Progression.schemaActuel
        questions = try c.decodeIfPresent([String: EtatQuestion].self, forKey: .questions) ?? [:]
        series = try c.decodeIfPresent([ResumeSerie].self, forKey: .series) ?? []
    }
}
