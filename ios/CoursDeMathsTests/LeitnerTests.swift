import Foundation
import Testing
@testable import CoursDeMaths

private let moteur = MoteurLeitner()
private let maintenant = D.iso("2026-12-02T11:00:00Z")

private func etat(boite: Int, echeance: String, vues: Int = 3, justes: Int = 2) -> EtatQuestion {
    EtatQuestion(boite: boite, echeance: D.j(echeance), vues: vues, justes: justes,
                 derniereReponse: D.iso("2026-11-01T10:00:00Z"))
}

@Suite("Leitner : promotion, rétrogradation, échéances")
struct MoteurLeitnerTests {
    let j = D.j("2026-12-02")

    @Test func nouvelleJuste() {
        let e = moteur.appliquer(etat: nil, juste: true, mode: .nouvelle, aujourdhui: j, maintenant: maintenant)
        #expect(e.boite == 2)
        #expect(e.echeance == j.ajoutant(jours: 2))
        #expect(e.vues == 1 && e.justes == 1)
        #expect(e.derniereReponse == maintenant)
    }

    @Test func nouvelleFausse() {
        let e = moteur.appliquer(etat: nil, juste: false, mode: .nouvelle, aujourdhui: j, maintenant: maintenant)
        #expect(e.boite == 1)
        #expect(e.echeance == j.lendemain)
        #expect(e.vues == 1 && e.justes == 0)
    }

    @Test(arguments: [(2, 3, 4), (3, 4, 8), (4, 5, 16), (5, 5, 16), (1, 2, 2)])
    func promotion(_ avant: Int, _ apres: Int, _ jours: Int) {
        let e = moteur.appliquer(etat: etat(boite: avant, echeance: "2026-12-02"), juste: true, mode: .due,
                                 aujourdhui: j, maintenant: maintenant)
        #expect(e.boite == apres)
        #expect(e.echeance == j.ajoutant(jours: jours))
        #expect(e.vues == 4 && e.justes == 3)
    }

    @Test(arguments: [4, 5, 2])
    func retrogradation(_ boite: Int) {
        let e = moteur.appliquer(etat: etat(boite: boite, echeance: "2026-12-01"), juste: false, mode: .due,
                                 aujourdhui: j, maintenant: maintenant)
        #expect(e.boite == 1)
        #expect(e.echeance == j.lendemain)
        #expect(e.vues == 4 && e.justes == 2)
    }

    @Test func revisionLibreJusteNeChangeNiBoiteNiEcheance() {
        let avant = etat(boite: 3, echeance: "2026-12-05")
        let e = moteur.appliquer(etat: avant, juste: true, mode: .revisionLibre, aujourdhui: j, maintenant: maintenant)
        #expect(e.boite == 3)
        #expect(e.echeance == avant.echeance)
        #expect(e.vues == avant.vues + 1)
        #expect(e.justes == avant.justes + 1)
        #expect(e.derniereReponse == maintenant)
    }

    @Test func revisionLibreFausseRetombeEnBoite1() {
        let e = moteur.appliquer(etat: etat(boite: 3, echeance: "2026-12-05"), juste: false, mode: .revisionLibre,
                                 aujourdhui: j, maintenant: maintenant)
        #expect(e.boite == 1)
        #expect(e.echeance == j.lendemain)
    }

    @Test func dueSiEcheanceAtteinte() {
        #expect(MoteurLeitner.mode(etat: etat(boite: 2, echeance: "2026-12-02"), aujourdhui: j) == .due)
        #expect(MoteurLeitner.mode(etat: etat(boite: 2, echeance: "2026-11-20"), aujourdhui: j) == .due)
        #expect(MoteurLeitner.mode(etat: etat(boite: 2, echeance: "2026-12-03"), aujourdhui: j) == .revisionLibre)
        #expect(MoteurLeitner.mode(etat: nil, aujourdhui: j) == .nouvelle)
    }

    @Test func passageDAnnee() {
        let jour = D.j("2026-12-31")
        let e = moteur.appliquer(etat: etat(boite: 2, echeance: "2026-12-31"), juste: true, mode: .due,
                                 aujourdhui: jour, maintenant: maintenant)
        #expect(e.echeance == D.j("2027-01-04"))
    }

    @Test func changementsDHeure() {
        let mars = moteur.appliquer(etat: etat(boite: 1, echeance: "2027-03-27"), juste: false, mode: .due,
                                    aujourdhui: D.j("2027-03-27"), maintenant: maintenant)
        #expect(mars.echeance == D.j("2027-03-28"))
        let octobre = moteur.appliquer(etat: etat(boite: 1, echeance: "2027-10-30"), juste: true, mode: .due,
                                       aujourdhui: D.j("2027-10-30"), maintenant: maintenant)
        #expect(octobre.boite == 2)
        #expect(octobre.echeance == D.j("2027-11-01"))
    }

    @Test func intervallesConfigurables() {
        let m = MoteurLeitner(intervalles: [1, 3, 7, 14, 30])
        let e = m.appliquer(etat: etat(boite: 2, echeance: "2026-12-02"), juste: true, mode: .due,
                            aujourdhui: j, maintenant: maintenant)
        #expect(e.echeance == j.ajoutant(jours: 7))
    }
}

@Suite("Composition des séries")
struct ComposeurSerieTests {
    let j = D.j("2026-12-02")

    private func q(_ id: String, _ notion: String, difficulte: Int = 1, type: TypeQuestion = .nombre) -> Question {
        if type == .qcm {
            return FabriqueContenu.question(id, notion: notion, type: .qcm, reponse: "b", choix: ["a", "b", "c", "d"],
                                            difficulte: difficulte)
        }
        return FabriqueContenu.question(id, notion: notion, difficulte: difficulte)
    }

    private func composer(_ candidats: [Question], _ etats: [String: EtatQuestion] = [:], graine: UInt64 = 42,
                          ordre: [String] = [], prioritaires: [String] = []) -> [ElementSerie] {
        var g = GenerateurAleatoire(graine: graine)
        return ComposeurSerie.composer(candidats: candidats, etats: etats, aujourdhui: j, ordreNotions: ordre,
                                       generateur: &g, prioritaires: prioritaires)
    }

    @Test func troisDuesPuisSeptNouvelles() {
        let dues = [q("d1", "a"), q("d2", "b"), q("d3", "c")]
        let nouvelles = (1...20).map { q("n\($0)", $0 % 2 == 0 ? "e" : "f") }
        let etats = Dictionary(uniqueKeysWithValues: dues.map { ($0.id, etat(boite: 2, echeance: "2026-12-01")) })
        let serie = composer(dues + nouvelles, etats, ordre: ["f", "e", "c", "b", "a"])
        #expect(serie.count == 10)
        #expect(serie.prefix(3).allSatisfy { $0.mode == .due })
        #expect(serie.dropFirst(3).allSatisfy { $0.mode == .nouvelle })
        #expect(ApercuSerie(elements: serie) == ApercuSerie(elements: serie))
        let apercu = ApercuSerie(elements: serie)
        #expect(apercu.aRevoir == 3 && apercu.nouvelles == 7 && apercu.minutes == 5)
    }

    @Test func douzeDuesDonnentLesDixPlusAnciennes() {
        var questions: [Question] = []
        var etats: [String: EtatQuestion] = [:]
        // 9 échéances distinctes, de J−10 à J−2.
        for i in 0..<9 {
            let id = "v\(i)"
            questions.append(q(id, "n\(i % 3)"))
            etats[id] = EtatQuestion(boite: 2, echeance: j.ajoutant(jours: -10 + i), vues: 1, justes: 1,
                                     derniereReponse: maintenant)
        }
        // 3 échéances égales (aujourd'hui), boîtes 3, 1 et 2 : la boîte 1 passe.
        for (id, boite) in [("t3", 3), ("t1", 1), ("t2", 2)] {
            questions.append(q(id, "n9"))
            etats[id] = EtatQuestion(boite: boite, echeance: j, vues: 1, justes: 1, derniereReponse: maintenant)
        }
        let serie = composer(questions, etats)
        #expect(serie.count == 10)
        #expect(serie.allSatisfy { $0.mode == .due })
        let ids = Set(serie.map(\.id))
        #expect(ids == Set((0..<9).map { "v\($0)" } + ["t1"]))
    }

    @Test func nouvellesPuisRevisionLibre() {
        let nouvelles = (1...4).map { q("n\($0)", "a") }
        var vues: [Question] = []
        var etats: [String: EtatQuestion] = [:]
        for i in 1...8 {
            let id = "v\(i)"
            vues.append(q(id, "b"))
            etats[id] = EtatQuestion(boite: 3, echeance: j.ajoutant(jours: i), vues: 2, justes: 2,
                                     derniereReponse: maintenant)
        }
        let serie = composer(nouvelles + vues, etats)
        #expect(serie.count == 10)
        #expect(serie.filter { $0.mode == .nouvelle }.count == 4)
        let libres = serie.filter { $0.mode == .revisionLibre }.map(\.id)
        #expect(Set(libres) == Set((1...6).map { "v\($0)" }))
        #expect(ApercuSerie(elements: serie).aRevoir == 0)
    }

    @Test func serieCourteSiPeuDeCandidats() {
        let candidats = (1...6).map { q("c\($0)", "base") }
        let serie = composer(candidats)
        #expect(serie.count == 6)
        #expect(ApercuSerie(elements: serie).minutes == 3)
        #expect(composer([]).isEmpty)
    }

    @Test func aucunDoublonEtSeulementLesCandidats() {
        let base = (1...8).map { q("c\($0)", $0 % 2 == 0 ? "a" : "b") }
        let candidats = base + base.prefix(4)
        let serie = composer(candidats)
        #expect(serie.count == 8)
        #expect(Set(serie.map(\.id)).count == serie.count)
        #expect(Set(serie.map(\.id)).isSubset(of: Set(base.map(\.id))))
    }

    @Test func tourniquetCommenceParLaNotionLaPlusRecente() {
        let candidats = (1...5).map { q("anc\($0)", "ancienne") } + (1...5).map { q("rec\($0)", "recente") }
        let serie = composer(candidats, ordre: ["recente", "ancienne"])
        #expect(serie.first?.question.notion == "recente")
        // Alternance stricte : 5 de chaque.
        for (a, b) in zip(serie, serie.dropFirst()) {
            #expect(a.question.notion != b.question.notion)
        }
    }

    @Test func nouvellesParDifficulteCroissante() {
        let candidats = [q("d3", "a", difficulte: 3), q("d1", "a", difficulte: 1), q("d2", "a", difficulte: 2)]
        let serie = composer(candidats)
        #expect(serie.map(\.id) == ["d1", "d2", "d3"])
    }

    @Test func deuxNotionsConsecutivesDifferentesQuandCEstPossible() {
        let candidats = (1...6).map { q("a\($0)", "a") } + (1...4).map { q("b\($0)", "b") }
        let serie = composer(candidats, ordre: ["a", "b"])
        let notions = serie.map(\.question.notion)
        #expect(notions.count == 10)
        // Avec 6 « a » et 4 « b », on ne peut éviter qu'une seule répétition, à la fin.
        let repetitions = zip(notions, notions.dropFirst()).filter { $0 == $1 }.count
        #expect(repetitions <= 1)
    }

    @Test func memeGraineMemeSerie() {
        let candidats = (1...20).map { q("c\($0)", "n\($0 % 4)", type: $0 % 3 == 0 ? .qcm : .nombre) }
        let a = composer(candidats, graine: 1)
        let b = composer(candidats, graine: 1)
        #expect(a == b)
        let autres = (2...8).map { composer(candidats, graine: UInt64($0)).map(\.id) }
        #expect(autres.contains { $0 != a.map(\.id) })
    }

    @Test func serieDemoEnTete() {
        let contenu = FabriqueContenu.contenuInstantane
        let serie = composer(contenu.automatismes, prioritaires: ConfigurationLancement.questionsDemo)
        // Les dix questions de démonstration existent dans l'instantané et forment toute la série, dans l'ordre.
        #expect(serie.map(\.id) == ConfigurationLancement.questionsDemo)
        #expect(serie[0].question.type == .nombre)
        #expect(serie[1].question.type == .qcm)
        #expect(Set(serie.map(\.id)).count == 10)
    }

    @Test func choixMelangesSontUnePermutation() {
        let candidats = (1...10).map { q("c\($0)", "n\($0 % 3)", type: .qcm) }
        for graine in 1...5 {
            for e in composer(candidats, graine: UInt64(graine)) {
                let choix = e.question.choix ?? []
                #expect(e.choixMelanges?.sorted() == choix.sorted())
            }
        }
        #expect(composer([q("x", "a")]).first?.choixMelanges == nil)
    }
}

@Suite("Maîtrise")
struct MaitriseTests {
    @Test func repartitionEtPourcentage() {
        let questions = (1...5).map { FabriqueContenu.question("q\($0)", notion: "fractions") }
        let etats: [String: EtatQuestion] = [
            "q1": etat(boite: 4, echeance: "2026-12-10"),
            "q2": etat(boite: 5, echeance: "2026-12-20"),
            "q3": etat(boite: 2, echeance: "2026-12-03"),
            "autre": etat(boite: 5, echeance: "2026-12-03"),
        ]
        let r = Maitrise.repartition(questions: questions, etats: etats)
        #expect(r.maitrisees == 2 && r.enCours == 1 && r.aDecouvrir == 2)
        // (2 × 3/3 + 1 × 1/3) sur 5 questions : 46,7 %.
        #expect(r.pourcentage == 47)
        #expect(BarreMaitrise.texteOral(r) == "47 % acquis. 2 maîtrisées, 1 en cours, 2 à découvrir.")
        // La légende visible : pourcentage collé à « % », morceaux non nuls seulement.
        #expect(BarreMaitrise.legende(r) == .init(maitrise: "47\u{00A0}% acquis", enCours: "1 en cours", aRevoir: nil))
    }

    @Test func uneQuestionRateeNeRemplitPasLaBarre() {
        let questions = (1...4).map { FabriqueContenu.question("q\($0)", notion: "pourcentages") }
        // Série où tout est faux : les questions passent en boîte 1.
        let etats: [String: EtatQuestion] = [
            "q1": etat(boite: 1, echeance: "2026-12-03"),
            "q2": etat(boite: 1, echeance: "2026-12-03"),
            "q3": etat(boite: 3, echeance: "2026-12-06"),
        ]
        let r = Maitrise.repartition(questions: questions, etats: etats)
        #expect(r.maitrisees == 0 && r.enCours == 1 && r.aRevoir == 2 && r.aDecouvrir == 1)
        #expect(r.total == 4)
        // Une question en boîte 3 (deux tiers) sur 4 : 16,7 %.
        #expect(r.pourcentage == 17)
        #expect(BarreMaitrise.texteOral(r) == "17 % acquis. 0 maîtrisée, 1 en cours, 2 à revoir, 1 à découvrir.")
        #expect(BarreMaitrise.legende(r) == .init(maitrise: "17\u{00A0}% acquis", enCours: "1 en cours", aRevoir: "2 à revoir"))
        // Tout faux : rien dans la barre, ni foncé ni clair.
        let toutFaux = Maitrise.repartition(questions: Array(questions.prefix(2)), etats: etats)
        #expect(toutFaux.maitrisees + toutFaux.enCours == 0)
        #expect(toutFaux.aRevoir == 2)
        #expect(toutFaux.pourcentage == 0)
    }

    /// Le défaut corrigé : « 0 % » pendant les six premiers jours, malgré des séries réussies.
    @Test func lePourcentageAvanceDesLaPremiereBonneReponse() {
        let questions = (1...14).map { FabriqueContenu.question("q\($0)", notion: "fractions") }
        let premiere = Maitrise.repartition(questions: questions, etats: ["q1": etat(boite: 2, echeance: "2026-12-04")])
        #expect(premiere.maitrisees == 0)
        #expect(premiere.pourcentage == 2)

        // Cinq bonnes réponses le premier jour, puis les mêmes deux jours plus tard.
        let jour1 = Dictionary(uniqueKeysWithValues: (1...5).map { ("q\($0)", etat(boite: 2, echeance: "2026-12-04")) })
        let jour3 = Dictionary(uniqueKeysWithValues: (1...5).map { ("q\($0)", etat(boite: 3, echeance: "2026-12-08")) })
        #expect(Maitrise.repartition(questions: questions, etats: jour1).pourcentage == 12)
        #expect(Maitrise.repartition(questions: questions, etats: jour3).pourcentage == 24)
    }

    @Test func pourcentageJamaisZeroNiCentTropTot() {
        #expect(RepartitionMaitrise(maitrisees: 0, enCours: 1, aDecouvrir: 299).pourcentage == 1)
        #expect(RepartitionMaitrise(maitrisees: 299, enCours: 1, enCoursAvancees: 1, aDecouvrir: 0).pourcentage == 99)
        #expect(RepartitionMaitrise(maitrisees: 300, enCours: 0, aDecouvrir: 0).pourcentage == 100)
    }

    @Test func laSommeGardeLAvancement() {
        let a = RepartitionMaitrise(maitrisees: 1, enCours: 2, enCoursAvancees: 1, aDecouvrir: 1)
        let somme = a + a
        #expect(somme.enCoursAvancees == 2)
        #expect(somme.pourcentage == a.pourcentage)
    }

    @Test func notionSansQuestion() {
        let r = Maitrise.repartition(questions: [], etats: [:])
        #expect(r.total == 0)
        #expect(r.pourcentage == nil)
        #expect(BarreMaitrise.legende(r) == .init(maitrise: "0\u{00A0}% acquis", enCours: nil, aRevoir: nil))
    }

    @Test func boitesEtProchaineRevision() {
        let questions = (1...4).map { FabriqueContenu.question("q\($0)", notion: "n") }
        let etats = ["q1": etat(boite: 1, echeance: "2026-12-03"), "q2": etat(boite: 1, echeance: "2026-12-03"),
                     "q3": etat(boite: 3, echeance: "2026-12-08")]
        let b = Maitrise.boites(questions: questions, etats: etats)
        #expect(b.parBoite[1] == 2 && b.parBoite[3] == 1 && b.aDecouvrir == 1)
        let p = Maitrise.prochaineRevision(questions: questions, etats: etats, aujourdhui: D.j("2026-12-02"))
        #expect(p?.jour == D.j("2026-12-03") && p?.nombre == 2)
    }
}
