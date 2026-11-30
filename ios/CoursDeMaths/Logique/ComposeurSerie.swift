import Foundation

/// Une question dans une série, avec son mode et ses choix mélangés (qcm).
struct ElementSerie: Sendable, Hashable, Identifiable {
    let question: Question
    let mode: ModeQuestion
    let choixMelanges: [String]?

    var id: String { question.id }
}

/// Compose une série : dues d'abord, puis nouvelles en tourniquet, puis révision libre.
enum ComposeurSerie {
    static let tailleParDefaut = 10

    /// - Parameters:
    ///   - candidats: questions des notions disponibles (ou d'une seule notion).
    ///   - ordreNotions: notions de la plus récente à la plus ancienne.
    ///   - prioritaires: ids placés en tête, dans cet ordre (mode démo des tests d'interface).
    static func composer<G: RandomNumberGenerator>(
        candidats: [Question],
        etats: [String: EtatQuestion],
        aujourdhui: JourCalendaire,
        taille: Int = tailleParDefaut,
        ordreNotions: [String],
        generateur: inout G,
        prioritaires: [String] = []
    ) -> [ElementSerie] {
        var vus = Set<String>()
        let uniques = candidats.filter { vus.insert($0.id).inserted }
        let taille = max(0, taille)

        // Questions imposées en tête.
        var tete: [Question] = []
        for id in prioritaires {
            if let q = uniques.first(where: { $0.id == id }), !tete.contains(where: { $0.id == id }) {
                tete.append(q)
            }
        }
        tete = Array(tete.prefix(taille))
        let idsTete = Set(tete.map(\.id))
        let reste = uniques.filter { !idsTete.contains($0.id) }
        let places = taille - tete.count

        // 1. Dues.
        let dues = trierParEcheance(
            reste.filter { q in etats[q.id].map { $0.echeance <= aujourdhui } ?? false }.shuffled(using: &generateur),
            etats: etats)
        let duesRetenues = Array(dues.prefix(places))

        // 2. Nouvelles, en tourniquet entre les notions (la plus récente d'abord).
        var placesRestantes = places - duesRetenues.count
        let nouvellesToutes = reste.filter { etats[$0.id] == nil }
        var parNotion: [String: [Question]] = Dictionary(grouping: nouvellesToutes, by: \.notion)
        let notionsConnues = ordreNotions.filter { parNotion[$0] != nil }
        let autres = parNotion.keys.filter { !ordreNotions.contains($0) }.sorted()
        let ordre = notionsConnues + autres
        for n in ordre {
            let melangees = (parNotion[n] ?? []).shuffled(using: &generateur)
            parNotion[n] = melangees.enumerated()
                .sorted { ($0.element.difficulte, $0.offset) < ($1.element.difficulte, $1.offset) }
                .map(\.element)
        }
        var nouvelles: [Question] = []
        var curseurs = [String: Int]()
        var progres = true
        while placesRestantes > 0 && progres {
            progres = false
            for n in ordre where placesRestantes > 0 {
                let i = curseurs[n, default: 0]
                if let liste = parNotion[n], i < liste.count {
                    nouvelles.append(liste[i])
                    curseurs[n] = i + 1
                    placesRestantes -= 1
                    progres = true
                }
            }
        }

        // 3. Révision libre.
        let libresToutes = trierParEcheance(
            reste.filter { q in etats[q.id].map { $0.echeance > aujourdhui } ?? false }.shuffled(using: &generateur),
            etats: etats)
        let libres = Array(libresToutes.prefix(max(0, placesRestantes)))

        // 4. Ordre de présentation : éviter deux questions de suite sur la même notion.
        var file: [(Question, ModeQuestion)] =
            duesRetenues.map { ($0, .due) } + nouvelles.map { ($0, .nouvelle) } + libres.map { ($0, .revisionLibre) }
        var ordonnees: [(Question, ModeQuestion)] = []
        var precedente: String? = tete.last?.notion
        while !file.isEmpty {
            let i = file.firstIndex { $0.0.notion != precedente } ?? 0
            let element = file.remove(at: i)
            ordonnees.append(element)
            precedente = element.0.notion
        }

        let enTete = tete.map { ($0, MoteurLeitner.mode(etat: etats[$0.id], aujourdhui: aujourdhui)) }

        // 5. Choix mélangés pour les qcm.
        return (enTete + ordonnees).map { question, mode in
            let choix = question.type == .qcm ? question.choix?.shuffled(using: &generateur) : nil
            return ElementSerie(question: question, mode: mode, choixMelanges: choix)
        }
    }

    /// Tri stable par échéance croissante, puis boîte croissante.
    private static func trierParEcheance(_ questions: [Question], etats: [String: EtatQuestion]) -> [Question] {
        questions.enumerated().sorted { a, b in
            let ea = etats[a.element.id], eb = etats[b.element.id]
            let ca = (ea?.echeance.numero ?? 0, ea?.boite ?? 0, a.offset)
            let cb = (eb?.echeance.numero ?? 0, eb?.boite ?? 0, b.offset)
            return ca < cb
        }.map(\.element)
    }
}

/// Aperçu « 3 à revoir · 7 nouvelles ».
struct ApercuSerie: Sendable, Hashable {
    var total: Int
    var aRevoir: Int
    var nouvelles: Int

    init(elements: [ElementSerie]) {
        total = elements.count
        aRevoir = elements.filter { $0.mode == .due }.count
        nouvelles = elements.filter { $0.mode == .nouvelle }.count
    }

    /// Durée estimée : nombre de questions / 2, arrondi au supérieur.
    var minutes: Int { (total + 1) / 2 }
}
