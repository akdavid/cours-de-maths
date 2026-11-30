import Foundation

// Types du contrat de données (donnees.json, version 1).
// Décodage avec `keyDecodingStrategy = .convertFromSnakeCase`.

struct Epreuve: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let titre: String
    let date: JourCalendaire
    let dateConfirmee: Bool
    let detail: String
}

struct Bloc: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let titre: String
    let nbSeances: Int
}

struct DocumentLie: Codable, Sendable, Hashable {
    var titre: String
    var page: String?
    var pdf: String?
}

struct Seance: Codable, Sendable, Hashable, Identifiable {
    let numero: Int
    let titre: String
    var bloc: String?
    let semaine: JourCalendaire
    var page: String?
    var pdf: String?
    var documents: [DocumentLie]

    var id: Int { numero }

    /// Vrai si la séance a une page ou un PDF publiés.
    var aUneFiche: Bool { page != nil || pdf != nil }

    init(numero: Int, titre: String, bloc: String?, semaine: JourCalendaire,
         page: String? = nil, pdf: String? = nil, documents: [DocumentLie] = []) {
        self.numero = numero
        self.titre = titre
        self.bloc = bloc
        self.semaine = semaine
        self.page = page
        self.pdf = pdf
        self.documents = documents
    }

    enum CodingKeys: String, CodingKey {
        case numero, titre, bloc, semaine, page, pdf, documents
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        numero = try c.decode(Int.self, forKey: .numero)
        titre = try c.decode(String.self, forKey: .titre)
        bloc = try c.decodeIfPresent(String.self, forKey: .bloc)
        semaine = try c.decode(JourCalendaire.self, forKey: .semaine)
        page = try c.decodeIfPresent(String.self, forKey: .page)
        pdf = try c.decodeIfPresent(String.self, forKey: .pdf)
        documents = try c.decodeIfPresent([DocumentLie].self, forKey: .documents) ?? []
    }
}

struct Marge: Codable, Sendable, Hashable {
    let semaine: JourCalendaire
    let titre: String
}

struct Notion: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let titre: String
    let seance: Int
}

enum TypeQuestion: String, Codable, Sendable, Hashable {
    case nombre
    case qcm
    case inconnu

    init(from decoder: Decoder) throws {
        let brut = try decoder.singleValueContainer().decode(String.self)
        self = TypeQuestion(rawValue: brut) ?? .inconnu
    }
}

struct Question: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let notion: String
    let enonce: String
    let type: TypeQuestion
    let reponse: String
    let unite: String?
    let choix: [String]?
    let explication: String
    let difficulte: Int

    /// Difficulté d'une question qui n'en indique pas (JSON) ou créée sans (code) : moyenne.
    static let difficulteParDefaut = 2

    init(id: String, notion: String, enonce: String, type: TypeQuestion, reponse: String,
         unite: String? = nil, choix: [String]? = nil, explication: String,
         difficulte: Int = Question.difficulteParDefaut) {
        self.id = id
        self.notion = notion
        self.enonce = enonce
        self.type = type
        self.reponse = reponse
        self.unite = unite
        self.choix = choix
        self.explication = explication
        self.difficulte = min(max(difficulte, 1), 3)
    }

    enum CodingKeys: String, CodingKey {
        case id, notion, enonce, type, reponse, unite, choix, explication, difficulte
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        notion = try c.decode(String.self, forKey: .notion)
        enonce = try c.decode(String.self, forKey: .enonce)
        type = try c.decode(TypeQuestion.self, forKey: .type)
        reponse = try c.decode(String.self, forKey: .reponse)
        unite = try c.decodeIfPresent(String.self, forKey: .unite)
        choix = try c.decodeIfPresent([String].self, forKey: .choix)
        explication = try c.decode(String.self, forKey: .explication)
        let d = try c.decodeIfPresent(Int.self, forKey: .difficulte) ?? Question.difficulteParDefaut
        difficulte = min(max(d, 1), 3)
    }
}

/// Enveloppe de décodage tolérant : un élément illisible devient nil au lieu de tout faire échouer.
private struct Tolerant<T: Decodable>: Decodable {
    let valeur: T?
    init(from decoder: Decoder) throws {
        valeur = try? T(from: decoder)
    }
}

struct Contenu: Codable, Sendable, Hashable {
    var version: Int
    var misAJour: JourCalendaire
    var epreuves: [Epreuve]
    var blocs: [Bloc]
    var seances: [Seance]
    var marges: [Marge]
    var notions: [Notion]
    var automatismes: [Question]
    /// Questions illisibles écartées au décodage (non encodé).
    var questionsIgnorees: Int = 0
    /// Épreuves illisibles écartées au décodage (non encodé).
    var epreuvesIgnorees: Int = 0

    init(version: Int, misAJour: JourCalendaire, epreuves: [Epreuve], blocs: [Bloc], seances: [Seance],
         marges: [Marge], notions: [Notion], automatismes: [Question]) {
        self.version = version
        self.misAJour = misAJour
        self.epreuves = epreuves
        self.blocs = blocs
        self.seances = seances
        self.marges = marges
        self.notions = notions
        self.automatismes = automatismes
    }

    enum CodingKeys: String, CodingKey {
        case version, misAJour, epreuves, blocs, seances, marges, notions, automatismes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        misAJour = try c.decode(JourCalendaire.self, forKey: .misAJour)
        // Une épreuve illisible est écartée seule : elle ne fait pas rejeter tout le fichier.
        let epreuvesBrutes = try c.decode([Tolerant<Epreuve>].self, forKey: .epreuves)
        epreuves = epreuvesBrutes.compactMap(\.valeur)
        epreuvesIgnorees = epreuvesBrutes.count - epreuves.count
        blocs = try c.decode([Bloc].self, forKey: .blocs)
        seances = try c.decode([Seance].self, forKey: .seances)
        marges = try c.decodeIfPresent([Marge].self, forKey: .marges) ?? []
        notions = try c.decodeIfPresent([Notion].self, forKey: .notions) ?? []
        let brutes = try c.decodeIfPresent([Tolerant<Question>].self, forKey: .automatismes) ?? []
        automatismes = brutes.compactMap(\.valeur)
        questionsIgnorees = brutes.count - automatismes.count
    }

    /// Contenu vide de secours, si même l'instantané embarqué était illisible.
    static let vide = Contenu(version: 1, misAJour: JourCalendaire(numero: 0), epreuves: [], blocs: [],
                              seances: [], marges: [], notions: [], automatismes: [])

    static func decodeur() -> JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }

    static func encodeur() -> JSONEncoder {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return e
    }
}

/// Index calculé une fois par version du contenu.
struct IndexContenu: Sendable {
    let seanceParNumero: [Int: Seance]
    let notionParId: [String: Notion]
    let questionsParNotion: [String: [Question]]
    let notionsParSeance: [Int: [Notion]]
    let blocParId: [String: Bloc]
    /// Notions dans l'ordre des séances, puis l'ordre du fichier.
    let notionsOrdonnees: [Notion]
    let calendrier: CalendrierParcours

    init(contenu: Contenu) {
        var seances: [Int: Seance] = [:]
        for s in contenu.seances where seances[s.numero] == nil { seances[s.numero] = s }
        seanceParNumero = seances

        var notions: [String: Notion] = [:]
        for n in contenu.notions where notions[n.id] == nil { notions[n.id] = n }
        notionParId = notions

        questionsParNotion = Dictionary(grouping: contenu.automatismes, by: \.notion)

        var parSeance: [Int: [Notion]] = [:]
        for n in contenu.notions { parSeance[n.seance, default: []].append(n) }
        notionsParSeance = parSeance

        var blocs: [String: Bloc] = [:]
        for b in contenu.blocs where blocs[b.id] == nil { blocs[b.id] = b }
        blocParId = blocs

        notionsOrdonnees = contenu.notions.enumerated()
            .sorted { ($0.element.seance, $0.offset) < ($1.element.seance, $1.offset) }
            .map(\.element)

        calendrier = CalendrierParcours(contenu: contenu)
    }

    func questions(notion: String) -> [Question] { questionsParNotion[notion] ?? [] }
}
