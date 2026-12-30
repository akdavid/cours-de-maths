import Foundation

extension ConfigurationLancement {
    /// L'instantané embarqué ; avec --suivi-demo, l'avancement, les consignes et les notes en plus.
    var instantane: Data? {
        let donnees = ContentStore.donneesInstantane()
        #if DEBUG
        if suiviDemo { return donnees.flatMap(SuiviDemo.ajouter) }
        #endif
        return donnees
    }
}

#if DEBUG
/// Un suivi fixe pour les tests d'interface : séances 1 et 2 faites, 3 à moitié. L'instantané, lui, n'en
/// contient pas : l'avancement réel vient toujours du site.
enum SuiviDemo {
    static var suivi: [String: Any] { [
        "prochaine": NSNull(),
        "a_faire": [
            ["texte": "Fais les exercices A et B sur la fraction d'une quantité.", "page": "seances/03-fractions-puissances/fiche.html"],
            ["texte": "Lis le programme des autres matières et note ce que tu veux changer.", "page": "autres-matieres.html"],
        ],
        "notes": [
            ["texte": "Un solde qui baisse de 300 € : 0 − 300 = −300. Un seul signe moins."],
            ["texte": "Diviser par 8, c'est prendre la moitié trois fois : 12 000 → 6 000 → 3 000 → 1 500."],
        ],
        "demandes": [
            ["texte": "Poser un calcul avec le doigt pendant le quiz.", "fait": true],
            ["texte": "Refaire un exercice sur les fractions.", "fait": false],
        ],
    ] }

    static func ajouter(_ instantane: Data) -> Data? {
        guard var objet = (try? JSONSerialization.jsonObject(with: instantane)) as? [String: Any],
              var seances = objet["seances"] as? [[String: Any]] else { return nil }
        for i in seances.indices {
            switch seances[i]["numero"] as? Int {
            case 1, 2: seances[i]["etat"] = "faite"
            case 3:
                seances[i]["etat"] = "moitie"
                seances[i]["reste"] = "les puissances de 10 (parties 5 à 7)"
            default: break
            }
        }
        objet["seances"] = seances
        objet["suivi"] = suivi
        return try? JSONSerialization.data(withJSONObject: objet)
    }
}
#endif
