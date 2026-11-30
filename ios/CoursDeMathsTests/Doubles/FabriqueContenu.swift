import Foundation
@testable import CoursDeMaths

/// Petits contenus valides construits en code, et variantes de l'instantané embarqué.
enum FabriqueContenu {
    static let anticipee = Epreuve(id: "anticipee", titre: "Épreuve anticipée de maths", date: D.j("2027-06-21"),
                                   dateConfirmee: true,
                                   detail: "Lundi 21 juin 2027, de 8 h à 10 h, sans calculatrice.")
    static let ponctuelle = Epreuve(id: "ponctuelle", titre: "Évaluation ponctuelle de maths", date: D.j("2027-05-26"),
                                    dateConfirmee: false, detail: "Fin mai, date à confirmer (le 26 mai en 2026).")

    static func question(_ id: String, notion: String, type: TypeQuestion = .nombre, reponse: String = "1",
                         unite: String? = nil, choix: [String]? = nil, difficulte: Int = 1) -> Question {
        Question(id: id, notion: notion, enonce: "Énoncé \(id)", type: type, reponse: reponse, unite: unite,
                 choix: choix, explication: "Explication \(id)", difficulte: difficulte)
    }

    /// Trois séances, deux notions, quatre questions.
    static func petit(misAJour: String = "2026-11-29") -> Contenu {
        Contenu(
            version: 1,
            misAJour: D.j(misAJour),
            epreuves: [anticipee, ponctuelle],
            blocs: [Bloc(id: "A", titre: "Calcul", nbSeances: 2)],
            seances: [
                Seance(numero: 1, titre: "Test", bloc: nil, semaine: D.j("2026-11-29"),
                       page: "seances/01/test.html", pdf: "seances/01/test.pdf"),
                Seance(numero: 2, titre: "Relatifs", bloc: "A", semaine: D.j("2026-11-30"),
                       page: "seances/02/fiche.html", pdf: "seances/02/fiche.pdf"),
                Seance(numero: 3, titre: "Fractions", bloc: "A", semaine: D.j("2026-12-07")),
            ],
            marges: [],
            notions: [Notion(id: "base", titre: "Base", seance: 1), Notion(id: "relatifs", titre: "Relatifs", seance: 2)],
            automatismes: [
                question("base-01", notion: "base", reponse: "433"),
                question("base-02", notion: "base", type: .qcm, reponse: "22", choix: ["50", "22", "15"]),
                question("relatifs-01", notion: "relatifs", reponse: "12"),
                question("relatifs-02", notion: "relatifs", reponse: "−5"),
            ])
    }

    /// L'instantané embarqué dans l'app (octets bruts).
    static var instantane: Data {
        guard let d = ContentStore.donneesInstantane() else { preconditionFailure("Instantané absent du bundle") }
        return d
    }

    /// L'instantané décodé et validé.
    static var contenuInstantane: Contenu {
        guard case .success(let v) = ValidateurContenu.charger(instantane) else {
            preconditionFailure("Instantané invalide")
        }
        return v.contenu
    }

    /// Une variante de l'instantané : on modifie l'objet JSON puis on le resérialise.
    static func variante(_ modifier: (inout [String: Any]) -> Void) -> Data {
        guard var objet = (try? JSONSerialization.jsonObject(with: instantane)) as? [String: Any] else {
            preconditionFailure("Instantané illisible")
        }
        modifier(&objet)
        guard let d = try? JSONSerialization.data(withJSONObject: objet, options: [.sortedKeys]) else {
            preconditionFailure("Variante non sérialisable")
        }
        return d
    }

    /// Contenu distant plus récent : une question et une fiche (séance 5) en plus.
    static func distant(misAJour: String = "2026-12-05", version: Int = 1) -> Data {
        variante { o in
            o["mis_a_jour"] = misAJour
            o["version"] = version
            var questions = o["automatismes"] as? [[String: Any]] ?? []
            questions.append([
                "id": "pourcentages-15", "notion": "pourcentages", "enonce": "Calcule 10 % de 80 €.",
                "type": "nombre", "reponse": "8", "unite": "€", "choix": NSNull(),
                "explication": "10 %, c'est diviser par 10 : 80 ÷ 10 = 8.", "difficulte": 1,
            ])
            o["automatismes"] = questions
            var seances = o["seances"] as? [[String: Any]] ?? []
            if let i = seances.firstIndex(where: { ($0["numero"] as? Int) == 5 }) {
                seances[i]["page"] = "seances/05-pourcentages/fiche.html"
                seances[i]["pdf"] = "seances/05-pourcentages/fiche.pdf"
            }
            o["seances"] = seances
        }
    }
}
