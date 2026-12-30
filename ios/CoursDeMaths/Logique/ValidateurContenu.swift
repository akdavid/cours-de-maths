import Foundation
import os

/// Ce qui a été retiré du contenu pendant l'assainissement.
struct RapportValidation: Sendable, Hashable {
    var retraits: [String] = []

    var estVide: Bool { retraits.isEmpty }

    mutating func noter(_ texte: String) { retraits.append(texte) }
}

enum ErreurContenu: Error, Sendable, Hashable {
    /// Version plus récente que celle que l'app comprend.
    case versionNonSupportee(Int)
    case versionInvalide(Int)
    case decodage(String)
    case seancesVides
    case numerosEnDouble
    case blocsVides
}

struct ContenuValide: Sendable {
    let contenu: Contenu
    let rapport: RapportValidation
}

enum ValidateurContenu {
    static let versionSupportee = 1
    static let journal = Logger(subsystem: "io.github.akdavid.coursdemaths", category: "contenu")

    private struct EnTete: Decodable {
        let version: Int
    }

    /// Décode puis valide des octets JSON.
    static func charger(_ donnees: Data) -> Result<ContenuValide, ErreurContenu> {
        let decodeur = Contenu.decodeur()
        guard let entete = try? decodeur.decode(EnTete.self, from: donnees) else {
            return .failure(.decodage("version absente ou JSON illisible"))
        }
        if entete.version > versionSupportee { return .failure(.versionNonSupportee(entete.version)) }
        if entete.version < 1 { return .failure(.versionInvalide(entete.version)) }
        let contenu: Contenu
        do {
            contenu = try decodeur.decode(Contenu.self, from: donnees)
        } catch {
            return .failure(.decodage(String(describing: error)))
        }
        return valider(contenu)
    }

    /// Valide et assainit un contenu décodé.
    static func valider(_ brut: Contenu) -> Result<ContenuValide, ErreurContenu> {
        if brut.version > versionSupportee { return .failure(.versionNonSupportee(brut.version)) }
        if brut.version < 1 { return .failure(.versionInvalide(brut.version)) }
        guard !brut.seances.isEmpty else { return .failure(.seancesVides) }
        guard Set(brut.seances.map(\.numero)).count == brut.seances.count else { return .failure(.numerosEnDouble) }
        guard !brut.blocs.isEmpty else { return .failure(.blocsVides) }

        var rapport = RapportValidation()
        var contenu = brut
        if brut.questionsIgnorees > 0 {
            rapport.noter("\(brut.questionsIgnorees) question(s) illisible(s) ignorée(s)")
        }
        if brut.epreuvesIgnorees > 0 {
            rapport.noter("\(brut.epreuvesIgnorees) épreuve(s) illisible(s) ignorée(s)")
        }

        // Épreuves : id unique (la première est gardée).
        var idsEpreuves = Set<String>()
        contenu.epreuves = brut.epreuves.filter { e in
            guard idsEpreuves.insert(e.id).inserted else {
                rapport.noter("épreuve \(e.id) en double")
                return false
            }
            return true
        }
        contenu.epreuvesIgnorees = 0

        // Séances : bloc inconnu ramené à null, chemins invalides ramenés à null.
        let idsBlocs = Set(brut.blocs.map(\.id))
        contenu.seances = brut.seances.map { s in
            var s = s
            // « les puissances de 10. » : le point final est ajouté par les phrases de l'app.
            s.reste = s.reste.flatMap { brut in
                var t = Normaliseur.rogner(brut)
                while t.hasSuffix(".") { t.removeLast() }
                return t.isEmpty ? nil : Typographie.nombresEtPonctuation(t)
            }
            if let b = s.bloc, !idsBlocs.contains(b) {
                rapport.noter("séance \(s.numero) : bloc \(b) inconnu")
                s.bloc = nil
            }
            if let p = s.page, AdresseSite.url(pour: p) == nil {
                rapport.noter("séance \(s.numero) : page invalide")
                s.page = nil
            }
            if let p = s.pdf, AdresseSite.url(pour: p) == nil {
                rapport.noter("séance \(s.numero) : pdf invalide")
                s.pdf = nil
            }
            s.documents = s.documents.compactMap { d in
                var d = d
                if let p = d.page, AdresseSite.url(pour: p) == nil {
                    rapport.noter("séance \(s.numero), \(d.titre) : page invalide")
                    d.page = nil
                }
                if let p = d.pdf, AdresseSite.url(pour: p) == nil {
                    rapport.noter("séance \(s.numero), \(d.titre) : pdf invalide")
                    d.pdf = nil
                }
                if d.page == nil && d.pdf == nil {
                    rapport.noter("séance \(s.numero), \(d.titre) : document sans lien retiré")
                    return nil
                }
                return d
            }
            return s
        }

        // Suivi : lignes vides retirées, pages hors du site ramenées à null.
        if var suivi = contenu.suivi {
            func garni(_ t: String) -> Bool { !Normaliseur.rogner(t).isEmpty }
            suivi.prochaine = suivi.prochaine.flatMap { garni($0) ? Normaliseur.rogner($0) : nil }
            suivi.notes.removeAll { !garni($0.texte) }
            suivi.demandes.removeAll { !garni($0.texte) }
            suivi.aFaire = suivi.aFaire.filter { garni($0.texte) }.map { consigne in
                var consigne = consigne
                if let p = consigne.page, AdresseSite.url(pour: p) == nil {
                    rapport.noter("consigne : page invalide")
                    consigne.page = nil
                }
                return consigne
            }
            contenu.suivi = suivi
        }

        // Notions : séance existante (la séance 1, celle du test, est toujours acceptée : ses notions
        // sont disponibles dès le départ), id unique.
        let numeros = Set(contenu.seances.map(\.numero)).union([1])
        var idsNotions = Set<String>()
        contenu.notions = brut.notions.filter { n in
            guard numeros.contains(n.seance) else {
                rapport.noter("notion \(n.id) : séance \(n.seance) inexistante")
                return false
            }
            guard idsNotions.insert(n.id).inserted else {
                rapport.noter("notion \(n.id) en double")
                return false
            }
            return true
        }

        // Questions.
        var idsQuestions = Set<String>()
        contenu.automatismes = brut.automatismes.filter { q in
            if let motif = motifRejet(q, notions: idsNotions) {
                rapport.noter("question \(q.id) : \(motif)")
                return false
            }
            guard idsQuestions.insert(q.id).inserted else {
                rapport.noter("question \(q.id) en double")
                return false
            }
            return true
        }
        contenu.questionsIgnorees = 0

        for r in rapport.retraits {
            journal.notice("Contenu assaini : \(r, privacy: .public)")
        }
        // Signalé sans rien retirer : l'app met de toute façon une espace insécable à l'affichage.
        let aReprendre = questionsAvecEspacesSecables(contenu)
        if !aReprendre.isEmpty {
            journal.notice("Espace normale avant une unité (€, %, h…) : \(aReprendre.joined(separator: ", "), privacy: .public)")
        }
        return .success(ContenuValide(contenu: contenu, rapport: rapport))
    }

    /// Les questions dont l'énoncé, l'explication ou un choix met une espace normale (U+0020) entre
    /// un nombre et son unité, au lieu d'une espace insécable : le symbole pourrait partir seul à la ligne.
    static func questionsAvecEspacesSecables(_ contenu: Contenu) -> [String] {
        contenu.automatismes.filter { q in
            ([q.enonce, q.explication] + (q.choix ?? [])).contains { Typographie.nombreDEspacesSecables($0) > 0 }
        }.map(\.id)
    }

    static func motifRejet(_ q: Question, notions: Set<String>) -> String? {
        if q.type == .inconnu { return "type inconnu" }
        if !notions.contains(q.notion) { return "notion inconnue" }
        if Normaliseur.rogner(q.enonce).isEmpty { return "énoncé vide" }
        if Normaliseur.rogner(q.explication).isEmpty { return "explication vide" }
        switch q.type {
        case .qcm:
            guard let choix = q.choix else { return "qcm sans choix" }
            guard (2...6).contains(choix.count) else { return "qcm : \(choix.count) choix" }
            guard Set(choix).count == choix.count else { return "qcm : choix en double" }
            guard choix.contains(q.reponse) else { return "qcm : réponse absente des choix" }
        case .nombre:
            guard case .success = Normaliseur.analyser(q.reponse, unite: q.unite) else { return "réponse illisible" }
        case .inconnu:
            return "type inconnu"
        }
        return nil
    }
}
