import Foundation

/// Fixtures JSON du contrat, en chaînes Swift.
enum ContratJSON {
    /// L'exemple de la mission (séances 1 à 5), avec les deux questions d'exemple.
    static let exemple = #"""
    {
      "version": 1,
      "mis_a_jour": "2026-11-29",
      "epreuves": [
        {"id": "ponctuelle", "titre": "Évaluation ponctuelle de maths", "date": "2027-05-26", "date_confirmee": false, "detail": "Fin mai, date à confirmer (le 26 mai en 2026)."},
        {"id": "anticipee", "titre": "Épreuve anticipée de maths", "date": "2027-06-21", "date_confirmee": true, "detail": "Lundi 21 juin 2027, de 8 h à 10 h, sans calculatrice."}
      ],
      "blocs": [{"id": "A", "titre": "Calcul", "nb_seances": 2}, {"id": "B", "titre": "Proportions et calcul littéral", "nb_seances": 4}, {"id": "C", "titre": "Fonctions et statistiques", "nb_seances": 3}, {"id": "D", "titre": "Programme de première", "nb_seances": 10}, {"id": "E", "titre": "Préparation des épreuves", "nb_seances": 6}],
      "seances": [
        {"numero": 1, "titre": "Test de positionnement", "bloc": null, "semaine": "2026-11-29", "page": "seances/01-positionnement/test-positionnement.html", "pdf": "seances/01-positionnement/test-positionnement.pdf", "documents": [{"titre": "Corrigé détaillé", "page": "seances/01-positionnement/corrige.html", "pdf": "seances/01-positionnement/corrige.pdf"}]},
        {"numero": 2, "titre": "Division et nombres relatifs", "bloc": "A", "semaine": "2026-11-30", "page": "seances/02-division-relatifs/fiche.html", "pdf": "seances/02-division-relatifs/fiche.pdf", "documents": []},
        {"numero": 3, "titre": "Fractions et puissances de 10", "bloc": "A", "semaine": "2026-12-07", "page": "seances/03-fractions-puissances/fiche.html", "pdf": "seances/03-fractions-puissances/fiche.pdf", "documents": []},
        {"numero": 4, "titre": "Proportionnalité", "bloc": "B", "semaine": "2026-12-14", "page": "seances/04-proportionnalite/fiche.html", "pdf": "seances/04-proportionnalite/fiche.pdf", "documents": []},
        {"numero": 5, "titre": "Pourcentages", "bloc": "B", "semaine": "2027-01-04", "page": null, "pdf": null, "documents": []},
        {"numero": 6, "titre": "Calcul littéral", "bloc": "B", "semaine": "2027-01-11", "page": null, "pdf": null, "documents": []}
      ],
      "marges": [{"semaine": "2026-12-21", "titre": "Pause de Noël"}, {"semaine": "2026-12-28", "titre": "Pause de Noël"}, {"semaine": "2027-02-15", "titre": "Marge : vacances d'hiver ou rattrapage"}, {"semaine": "2027-04-12", "titre": "Marge : vacances de printemps ou rattrapage"}],
      "notions": [{"id": "calcul-base", "titre": "Calcul de base", "seance": 1}, {"id": "relatifs", "titre": "Nombres relatifs", "seance": 2}, {"id": "calcul-litteral", "titre": "Calcul littéral", "seance": 6}],
      "automatismes": [
        {"id": "relatifs-01", "notion": "relatifs", "enonce": "Calcule (−3) × (−4).", "type": "nombre", "reponse": "12", "unite": null, "choix": null, "explication": "Deux facteurs négatifs : le produit est positif. 3 × 4 = 12.", "difficulte": 1},
        {"id": "calcul-litteral-05", "notion": "calcul-litteral", "enonce": "Développe 3(x + 2).", "type": "qcm", "reponse": "3x + 6", "unite": null, "choix": ["3x + 2", "3x + 6", "x + 6", "3x + 5"], "explication": "On multiplie 3 par chaque terme : 3 × x + 3 × 2 = 3x + 6.", "difficulte": 1}
      ]
    }
    """#

    /// Un contenu minimal valide ; `$SEANCES`, `$QUESTIONS`, `$VERSION` et `$NOTIONS` sont remplaçables.
    static func minimal(version: String = "1",
                        seances: String = #"[{"numero": 1, "titre": "Test", "bloc": null, "semaine": "2026-11-29", "page": null, "pdf": null}]"#,
                        notions: String = #"[{"id": "base", "titre": "Base", "seance": 1}]"#,
                        questions: String = "[]",
                        blocs: String = #"[{"id": "A", "titre": "Calcul", "nb_seances": 2}]"#,
                        epreuves: String = "[]",
                        extra: String = "") -> Data {
        Data("""
        {
          "version": \(version),
          "mis_a_jour": "2026-11-29",
          "epreuves": \(epreuves),
          "blocs": \(blocs),
          "seances": \(seances),
          "marges": [],
          "notions": \(notions),
          "automatismes": \(questions)\(extra)
        }
        """.utf8)
    }

    /// Une question « nombre » valide de la notion « base ».
    static func question(id: String, type: String = "nombre", reponse: String = "12", choix: String = "null",
                         notion: String = "base") -> String {
        #"{"id": "\#(id)", "notion": "\#(notion)", "enonce": "Calcule.", "type": "\#(type)", "reponse": "\#(reponse)", "unite": null, "choix": \#(choix), "explication": "Parce que.", "difficulte": 1}"#
    }
}
