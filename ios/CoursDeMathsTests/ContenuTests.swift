import Foundation
import Testing
@testable import CoursDeMaths

private func charger(_ d: Data) -> Result<ContenuValide, ErreurContenu> { ValidateurContenu.charger(d) }

private func contenu(_ d: Data) throws -> ContenuValide {
    try charger(d).get()
}

@Suite("Décodage du contrat")
struct ContenuDecodageTests {
    @Test func exempleDeLaMission() throws {
        let v = try contenu(Data(ContratJSON.exemple.utf8))
        let c = v.contenu
        #expect(v.rapport.estVide)
        #expect(c.version == 1)
        #expect(c.misAJour == D.j("2026-11-29"))
        #expect(c.epreuves.map(\.dateConfirmee) == [false, true])
        #expect(c.blocs.map(\.nbSeances) == [2, 4, 3, 10, 6])
        let s1 = c.seances[0]
        #expect(s1.bloc == nil)
        #expect(s1.documents.first?.titre == "Corrigé détaillé")
        #expect(s1.documents.first?.pdf == "seances/01-positionnement/corrige.pdf")
        let s5 = c.seances[4]
        #expect(s5.page == nil && s5.pdf == nil && s5.documents.isEmpty)
        #expect(!s5.aUneFiche)
        #expect(c.marges.count == 4)
        #expect(c.automatismes.map(\.id) == ["relatifs-01", "calcul-litteral-05"])
        let qcm = c.automatismes[1]
        #expect(qcm.type == .qcm && qcm.choix?.count == 4 && qcm.reponse == "3x + 6")
        #expect(c.automatismes[0].unite == nil && c.automatismes[0].choix == nil)
    }

    @Test func clesInconnuesIgnorees() throws {
        let d = ContratJSON.minimal(
            seances: #"[{"numero": 1, "titre": "Test", "bloc": null, "semaine": "2026-11-29", "page": null, "pdf": null, "couleur": "bleu"}]"#,
            extra: #", "nouveaute": {"a": 1}, "auteurs": ["x"]"#)
        let c = try contenu(d).contenu
        #expect(c.seances.count == 1)
    }

    @Test func documentsAbsentsDonnentUnTableauVide() throws {
        let c = try contenu(ContratJSON.minimal()).contenu
        #expect(c.seances[0].documents.isEmpty)
    }

    @Test func typeInconnuIgnoreLesAutresGardees() throws {
        let questions = "[\(ContratJSON.question(id: "a", type: "glisser")), \(ContratJSON.question(id: "b"))]"
        let v = try contenu(ContratJSON.minimal(questions: questions))
        #expect(v.contenu.automatismes.map(\.id) == ["b"])
        #expect(!v.rapport.estVide)
    }

    @Test func questionMalFormeeIgnoree() throws {
        let sansReponse = #"{"id": "x", "notion": "base", "enonce": "Calcule.", "type": "nombre", "explication": "E"}"#
        let questions = "[\(sansReponse), \(ContratJSON.question(id: "b")), 42]"
        let v = try contenu(ContratJSON.minimal(questions: questions))
        #expect(v.contenu.automatismes.map(\.id) == ["b"])
        #expect(v.rapport.retraits.contains { $0.contains("illisible") })
    }

    @Test func difficulteRameneeEntre1Et3() throws {
        let q1 = #"{"id": "a", "notion": "base", "enonce": "E", "type": "nombre", "reponse": "1", "explication": "E", "difficulte": 9}"#
        let q2 = #"{"id": "b", "notion": "base", "enonce": "E", "type": "nombre", "reponse": "1", "explication": "E"}"#
        let c = try contenu(ContratJSON.minimal(questions: "[\(q1), \(q2)]")).contenu
        #expect(c.automatismes.map(\.difficulte) == [3, 2])
    }

    /// Sans « difficulte », le décodage et l'init Swift donnent la même valeur.
    @Test func difficulteParDefautAlignee() throws {
        let json = #"{"id": "b", "notion": "base", "enonce": "E", "type": "nombre", "reponse": "1", "explication": "E"}"#
        let decodee = try contenu(ContratJSON.minimal(questions: "[\(json)]")).contenu.automatismes.first
        let construite = Question(id: "b", notion: "base", enonce: "E", type: .nombre, reponse: "1", explication: "E")
        #expect(decodee?.difficulte == Question.difficulteParDefaut)
        #expect(construite.difficulte == Question.difficulteParDefaut)
        #expect(decodee == construite)
    }

    /// Une épreuve illisible est écartée seule : le reste du fichier est gardé.
    @Test func epreuveIllisibleIgnoreeSeule() throws {
        let bonne = #"{"id": "anticipee", "titre": "Épreuve anticipée", "date": "2027-06-21", "date_confirmee": true, "detail": "8 h"}"#
        let sansDate = #"{"id": "ponctuelle", "titre": "Évaluation ponctuelle", "date_confirmee": false, "detail": "Fin mai"}"#
        let dateInvalide = #"{"id": "x", "titre": "X", "date": "2027-02-30", "date_confirmee": true, "detail": ""}"#
        let v = try contenu(ContratJSON.minimal(epreuves: "[\(sansDate), \(bonne), \(dateInvalide), 7]"))
        #expect(v.contenu.epreuves.map(\.id) == ["anticipee"])
        #expect(v.contenu.epreuvesIgnorees == 0)
        #expect(v.rapport.retraits.contains("3 épreuve(s) illisible(s) ignorée(s)"))
        #expect(v.contenu.seances.count == 1)
    }

    @Test func epreuvesEnDoubleDedoublonnees() throws {
        let a = #"{"id": "anticipee", "titre": "Première", "date": "2027-06-21", "date_confirmee": true, "detail": ""}"#
        let b = #"{"id": "anticipee", "titre": "Doublon", "date": "2027-06-22", "date_confirmee": true, "detail": ""}"#
        let p = #"{"id": "ponctuelle", "titre": "Ponctuelle", "date": "2027-05-26", "date_confirmee": false, "detail": ""}"#
        let v = try contenu(ContratJSON.minimal(epreuves: "[\(a), \(p), \(b)]"))
        #expect(v.contenu.epreuves.map(\.id) == ["anticipee", "ponctuelle"])
        #expect(v.contenu.epreuves.first?.titre == "Première")
        #expect(v.rapport.retraits.contains("épreuve anticipee en double"))
    }

    @Test(arguments: ["2027-13-01", "2027-02-30", "29/11/2026"])
    func dateInvalideRejetteToutLeFichier(_ date: String) {
        let d = ContratJSON.minimal(
            seances: #"[{"numero": 1, "titre": "Test", "bloc": null, "semaine": "\#(date)", "page": null, "pdf": null}]"#)
        guard case .failure(.decodage) = charger(d) else {
            Issue.record("La date \(date) aurait dû être refusée")
            return
        }
    }

    @Test func seancesVides() {
        #expect(throws: ErreurContenu.seancesVides) { try contenu(ContratJSON.minimal(seances: "[]")) }
    }

    @Test func blocsVides() {
        #expect(throws: ErreurContenu.blocsVides) { try contenu(ContratJSON.minimal(blocs: "[]")) }
    }

    @Test func numerosEnDouble() {
        let s = #"{"numero": 1, "titre": "Test", "bloc": null, "semaine": "2026-11-29"}"#
        #expect(throws: ErreurContenu.numerosEnDouble) { try contenu(ContratJSON.minimal(seances: "[\(s), \(s)]")) }
    }

    @Test func versionZero() {
        #expect(throws: ErreurContenu.versionInvalide(0)) { try contenu(ContratJSON.minimal(version: "0")) }
    }

    @Test func versionDeuxDemandeUneAppPlusRecente() {
        #expect(throws: ErreurContenu.versionNonSupportee(2)) { try contenu(ContratJSON.minimal(version: "2")) }
    }

    @Test func champObligatoireManquant() {
        let d = Data(#"{"version": 1, "mis_a_jour": "2026-11-29", "blocs": [], "seances": []}"#.utf8)
        guard case .failure(.decodage) = charger(d) else {
            Issue.record("epreuves manquant : refus attendu")
            return
        }
        #expect(charger(Data("pas du json".utf8)).isFailure)
    }
}

extension Result {
    var isFailure: Bool {
        if case .failure = self { return true }
        return false
    }
}

@Suite("Validation et assainissement")
struct ValidateurContenuTests {
    @Test func qcmDontLaReponseNEstPasDansLesChoix() throws {
        let mauvais = ContratJSON.question(id: "a", type: "qcm", reponse: "4", choix: #"["1", "2", "3"]"#)
        let bon = ContratJSON.question(id: "b", type: "qcm", reponse: "2", choix: #"["1", "2", "3"]"#)
        let v = try contenu(ContratJSON.minimal(questions: "[\(mauvais), \(bon)]"))
        #expect(v.contenu.automatismes.map(\.id) == ["b"])
        #expect(v.rapport.retraits.count == 1)
    }

    @Test func qcmMalForme() throws {
        let unSeul = ContratJSON.question(id: "a", type: "qcm", reponse: "1", choix: #"["1"]"#)
        let doublons = ContratJSON.question(id: "b", type: "qcm", reponse: "1", choix: #"["1", "1", "2"]"#)
        let sansChoix = ContratJSON.question(id: "c", type: "qcm", reponse: "1")
        let septChoix = ContratJSON.question(id: "d", type: "qcm", reponse: "1", choix: #"["1","2","3","4","5","6","7"]"#)
        let v = try contenu(ContratJSON.minimal(questions: "[\(unSeul), \(doublons), \(sansChoix), \(septChoix)]"))
        #expect(v.contenu.automatismes.isEmpty)
        #expect(v.rapport.retraits.count == 4)
    }

    @Test func nombreAReponseIllisible() throws {
        let q = ContratJSON.question(id: "a", reponse: "douze")
        let v = try contenu(ContratJSON.minimal(questions: "[\(q), \(ContratJSON.question(id: "b"))]"))
        #expect(v.contenu.automatismes.map(\.id) == ["b"])
    }

    @Test func questionANotionInconnue() throws {
        let q = ContratJSON.question(id: "a", notion: "inconnue")
        let v = try contenu(ContratJSON.minimal(questions: "[\(q)]"))
        #expect(v.contenu.automatismes.isEmpty)
    }

    @Test func idEnDoubleOnGardeLaPremiere() throws {
        let q1 = ContratJSON.question(id: "a", reponse: "1")
        let q2 = ContratJSON.question(id: "a", reponse: "2")
        let v = try contenu(ContratJSON.minimal(questions: "[\(q1), \(q2)]"))
        #expect(v.contenu.automatismes.map(\.reponse) == ["1"])
    }

    @Test func enonceVide() throws {
        let q = #"{"id": "a", "notion": "base", "enonce": "  ", "type": "nombre", "reponse": "1", "explication": "E"}"#
        let v = try contenu(ContratJSON.minimal(questions: "[\(q)]"))
        #expect(v.contenu.automatismes.isEmpty)
    }

    @Test func cheminsInvalidesRamenesANull() throws {
        let s = #"[{"numero": 1, "titre": "Test", "bloc": "Z", "semaine": "2026-11-29", "page": "../secret", "pdf": "https://autre.site/x.pdf", "documents": [{"titre": "Corrigé", "page": "/abs", "pdf": "seances/01/corrige.pdf"}]}]"#
        let v = try contenu(ContratJSON.minimal(seances: s))
        let seance = v.contenu.seances[0]
        #expect(seance.page == nil)
        #expect(seance.pdf == nil)
        #expect(seance.bloc == nil)
        #expect(seance.documents.first?.page == nil)
        #expect(seance.documents.first?.pdf == "seances/01/corrige.pdf")
        #expect(v.rapport.retraits.count == 4)
    }

    @Test func notionASeanceInexistante() throws {
        let notions = #"[{"id": "base", "titre": "Base", "seance": 1}, {"id": "x", "titre": "X", "seance": 42}, {"id": "base", "titre": "Doublon", "seance": 1}]"#
        let v = try contenu(ContratJSON.minimal(notions: notions))
        #expect(v.contenu.notions.map(\.titre) == ["Base"])
    }
}

@Suite("Instantané embarqué")
struct InstantaneTests {
    static let attendu: [(Int, String, String?, String)] = [
        (1, "2026-11-29", nil, "Test de positionnement"),
        (2, "2026-11-30", "A", "Division et nombres relatifs"),
        (3, "2026-12-07", "A", "Fractions et puissances de 10"),
        (4, "2026-12-14", "B", "Proportionnalité"),
        (5, "2027-01-04", "B", "Pourcentages"),
        (6, "2027-01-11", "B", "Calcul littéral"),
        (7, "2027-01-18", "B", "Équations"),
        (8, "2027-01-25", "C", "Fonctions"),
        (9, "2027-02-01", "C", "Fonctions affines"),
        (10, "2027-02-08", "C", "Statistiques"),
        (11, "2027-02-22", "D", "Évolutions et coefficient multiplicateur"),
        (12, "2027-03-01", "D", "Indices base 100"),
        (13, "2027-03-08", "D", "Suites arithmétiques"),
        (14, "2027-03-15", "D", "Suites géométriques"),
        (15, "2027-03-22", "D", "Polynômes de degré 2 et 3"),
        (16, "2027-03-29", "D", "Dérivation : nombre dérivé, tangente"),
        (17, "2027-04-05", "D", "Dérivation : variations, extremums"),
        (18, "2027-04-19", "D", "Tableaux croisés, statistiques à deux variables"),
        (19, "2027-04-26", "D", "Probabilités conditionnelles"),
        (20, "2027-05-03", "D", "Variables aléatoires"),
        (21, "2027-05-10", "E", "Sujet type en conditions réelles"),
        (22, "2027-05-17", "E", "Deuxième sujet, révisions ciblées"),
        (23, "2027-05-24", "E", "Dernières révisions avant l'évaluation ponctuelle"),
        (24, "2027-05-31", "E", "Sujet zéro de l'épreuve anticipée"),
        (25, "2027-06-07", "E", "Sujet de juin 2026, automatismes chronométrés"),
        (26, "2027-06-14", "E", "Second sujet de juin 2026"),
    ]

    let valide: ContenuValide
    var c: Contenu { valide.contenu }

    init() throws {
        valide = try ValidateurContenu.charger(FabriqueContenu.instantane).get()
    }

    @Test func seValideSansRienRetirer() {
        #expect(valide.rapport.estVide, "\(valide.rapport.retraits)")
        #expect(c.questionsIgnorees == 0)
        #expect(c.version == 1)
        #expect(c.misAJour == D.j("2026-11-29"))
    }

    @Test func vingtSixSeances() {
        #expect(c.seances.map(\.numero) == Array(1...26))
        for (numero, semaine, bloc, titre) in InstantaneTests.attendu {
            let s = c.seances[numero - 1]
            #expect(s.semaine == D.j(semaine), "séance \(numero)")
            #expect(s.bloc == bloc, "séance \(numero)")
            #expect(s.titre == titre, "séance \(numero)")
            if numero == 1 {
                #expect(s.semaine.jourDeLaSemaine == 7)
            } else {
                #expect(s.semaine.estUnLundi, "séance \(numero) : pas un lundi")
            }
        }
    }

    @Test func effectifsDesBlocs() {
        #expect(c.blocs.map(\.id) == ["A", "B", "C", "D", "E"])
        for b in c.blocs {
            #expect(c.seances.filter { $0.bloc == b.id }.count == b.nbSeances, "bloc \(b.id)")
        }
        #expect(c.blocs.map(\.nbSeances) == [2, 4, 3, 10, 6])
    }

    @Test func margesEtEpreuves() {
        #expect(c.marges.map(\.semaine) == ["2026-12-21", "2026-12-28", "2027-02-15", "2027-04-12"].map(D.j))
        #expect(c.marges.map(\.titre) == ["Pause de Noël", "Pause de Noël", "Marge : vacances d'hiver ou rattrapage",
                                          "Marge : vacances de printemps ou rattrapage"])
        let anticipee = c.epreuves.first { $0.id == "anticipee" }
        #expect(anticipee?.date == D.j("2027-06-21") && anticipee?.dateConfirmee == true)
        let ponctuelle = c.epreuves.first { $0.id == "ponctuelle" }
        #expect(ponctuelle?.date == D.j("2027-05-26") && ponctuelle?.dateConfirmee == false)
    }

    @Test func fichesDesSeances() {
        for s in c.seances {
            if s.numero <= 4 {
                #expect(s.page.flatMap(AdresseSite.url(pour:)) != nil, "séance \(s.numero)")
                #expect(s.pdf.flatMap(AdresseSite.url(pour:)) != nil, "séance \(s.numero)")
            } else {
                #expect(s.page == nil && s.pdf == nil && s.documents.isEmpty, "séance \(s.numero)")
            }
        }
        #expect(c.seances[0].documents.map(\.titre) == ["Corrigé détaillé"])
        #expect(c.seances[0].documents.first?.page == "seances/01-positionnement/corrige.html")
        #expect(c.seances[1].pdf == "seances/02-division-relatifs/fiche.pdf")
    }

    @Test func notions() {
        #expect(c.notions.count == 22)
        let numeros = Set(c.seances.map(\.numero))
        #expect(c.notions.allSatisfy { numeros.contains($0.seance) })
        #expect(Set(c.notions.map(\.id)).count == 22)
    }

    /// La banque complète (donnees/automatismes.json) : chaque notion a au moins 10 questions,
    /// des trois niveaux de difficulté, au pavé et en qcm.
    @Test func questions() {
        #expect(c.automatismes.count >= 300)
        #expect(Set(c.automatismes.map(\.id)).count == c.automatismes.count)
        let notions = Set(c.notions.map(\.id))
        #expect(c.automatismes.allSatisfy { notions.contains($0.notion) })
        #expect(c.automatismes.allSatisfy { $0.id.hasPrefix($0.notion + "-") })
        for n in c.notions {
            let qs = c.automatismes.filter { $0.notion == n.id }
            #expect(qs.count >= 10, "\(n.id)")
            #expect(Set(qs.map(\.difficulte)) == [1, 2, 3], "\(n.id)")
            #expect(qs.contains { $0.type == .nombre } && qs.contains { $0.type == .qcm }, "\(n.id)")
        }
    }

    /// L'instantané a la forme des exemples du contrat : les mêmes clés JSON pour chaque question,
    /// et les deux types de question (nombre et qcm).
    @Test func memeFormeQueLesExemplesDuContrat() throws {
        func cles(_ donnees: Data) throws -> [Set<String>] {
            let objet = try #require(try JSONSerialization.jsonObject(with: donnees) as? [String: Any])
            let questions = try #require(objet["automatismes"] as? [[String: Any]])
            return questions.map { Set($0.keys) }
        }
        let modele = try #require(Set(try cles(Data(ContratJSON.exemple.utf8))).first)
        let instantane = try cles(FabriqueContenu.instantane)
        #expect(!instantane.isEmpty && instantane.allSatisfy { $0 == modele })
        let exemple = try ValidateurContenu.charger(Data(ContratJSON.exemple.utf8)).get().contenu
        for type in exemple.automatismes.map(\.type) {
            #expect(c.automatismes.contains { $0.type == type }, "\(type)")
        }
    }

    @Test func qcmEtNombresCoherents() {
        for q in c.automatismes {
            switch q.type {
            case .qcm:
                let choix = q.choix ?? []
                #expect(choix.contains(q.reponse), "\(q.id)")
                #expect(Set(choix).count == choix.count, "\(q.id)")
            case .nombre:
                #expect(Normaliseur.estJuste(saisie: q.reponse, question: q) == .success(true), "\(q.id)")
            case .inconnu:
                Issue.record("type inconnu : \(q.id)")
            }
        }
    }

    @Test func textesSansLaTeXNiTiretASCII() throws {
        let tiret = try Regex(#"[0-9 ()]-|-[0-9 ()]"#)
        for q in c.automatismes {
            for texte in [q.enonce, q.explication] + (q.choix ?? []) {
                for interdit in ["$", "\\", "^", "frac{", "\\frac"] {
                    #expect(!texte.contains(interdit), "\(q.id) : « \(interdit) » dans « \(texte) »")
                }
                #expect(texte.firstMatch(of: tiret) == nil, "\(q.id) : tiret ASCII dans « \(texte) »")
            }
        }
    }
}
