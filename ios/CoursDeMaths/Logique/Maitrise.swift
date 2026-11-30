/// Répartition des questions d'une notion :
/// - maîtrisées : boîte 4 ou 5 ;
/// - en cours : boîte 2 ou 3, la dernière réponse était juste ;
/// - à revoir : boîte 1, la dernière réponse était fausse ;
/// - à découvrir : jamais vues.
struct RepartitionMaitrise: Sendable, Hashable {
    var maitrisees: Int
    var enCours: Int
    var aRevoir: Int = 0
    var aDecouvrir: Int

    var total: Int { maitrisees + enCours + aRevoir + aDecouvrir }

    /// nil si la notion n'a aucune question.
    var pourcentage: Int? {
        guard total > 0 else { return nil }
        return Int((100 * Double(maitrisees) / Double(total)).rounded())
    }

    static let vide = RepartitionMaitrise(maitrisees: 0, enCours: 0, aRevoir: 0, aDecouvrir: 0)

    static func + (a: RepartitionMaitrise, b: RepartitionMaitrise) -> RepartitionMaitrise {
        RepartitionMaitrise(maitrisees: a.maitrisees + b.maitrisees,
                            enCours: a.enCours + b.enCours,
                            aRevoir: a.aRevoir + b.aRevoir,
                            aDecouvrir: a.aDecouvrir + b.aDecouvrir)
    }
}

enum Maitrise {
    /// Ne compte que les questions présentes dans le contenu courant. Une question ratée (boîte 1)
    /// n'est pas « en cours » : elle ne remplit pas la barre.
    static func repartition(questions: [Question], etats: [String: EtatQuestion]) -> RepartitionMaitrise {
        var r = RepartitionMaitrise.vide
        for q in questions {
            if let e = etats[q.id] {
                if e.estMaitrisee {
                    r.maitrisees += 1
                } else if e.boite <= 1 {
                    r.aRevoir += 1
                } else {
                    r.enCours += 1
                }
            } else {
                r.aDecouvrir += 1
            }
        }
        return r
    }

    /// Effectifs par boîte (indices 1 à 5) et nombre de questions à découvrir.
    static func boites(questions: [Question], etats: [String: EtatQuestion]) -> (parBoite: [Int], aDecouvrir: Int) {
        var parBoite = [Int](repeating: 0, count: 6)
        var aDecouvrir = 0
        for q in questions {
            if let e = etats[q.id] {
                parBoite[min(max(e.boite, 1), 5)] += 1
            } else {
                aDecouvrir += 1
            }
        }
        return (parBoite, aDecouvrir)
    }

    /// Prochaine échéance (> aujourd'hui) et nombre de questions dues ce jour-là.
    /// Si des questions sont déjà dues, renvoie aujourd'hui.
    static func prochaineRevision(questions: [Question], etats: [String: EtatQuestion],
                                  aujourdhui: JourCalendaire) -> (jour: JourCalendaire, nombre: Int)? {
        let echeances = questions.compactMap { etats[$0.id]?.echeance }
        guard !echeances.isEmpty else { return nil }
        let dues = echeances.filter { $0 <= aujourdhui }.count
        if dues > 0 { return (aujourdhui, dues) }
        guard let prochaine = echeances.min() else { return nil }
        return (prochaine, echeances.filter { $0 == prochaine }.count)
    }
}
