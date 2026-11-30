import Foundation
import Testing
@testable import CoursDeMaths

private let contenu = FabriqueContenu.contenuInstantane

private func disponibles(_ instant: Date, toutDebloquer: Bool = false) -> Set<String> {
    let jour = JourCalendaire(date: HorlogeFixe(date: instant).maintenant, fuseau: JourCalendaire.fuseauParis)
    return Deblocage.notionsDisponibles(contenu: contenu, aujourdhui: jour, toutDebloquer: toutDebloquer)
}

@Suite("Jour calendaire")
struct JourCalendaireTests {
    @Test func lectureEtEcriture() throws {
        let j = D.j("2026-11-29")
        #expect(j.description == "2026-11-29")
        #expect(JourCalendaire("2027-13-01") == nil)
        #expect(JourCalendaire("2027-02-30") == nil)
        #expect(JourCalendaire("2028-02-29") != nil)
        #expect(JourCalendaire("2026-1-29") == nil)
        let donnees = try JSONEncoder().encode([j])
        #expect(String(decoding: donnees, as: UTF8.self) == #"["2026-11-29"]"#)
    }

    @Test func jourAParis() {
        #expect(JourCalendaire(date: D.iso("2026-11-29T23:30:00Z")) == D.j("2026-11-30"))
        #expect(JourCalendaire(date: D.iso("2026-11-29T22:59:59Z")) == D.j("2026-11-29"))
        #expect(JourCalendaire(date: D.iso("2027-03-28T22:00:00Z")) == D.j("2027-03-29"))
    }

    @Test func semaineEtArithmetique() {
        #expect(D.j("2026-11-29").jourDeLaSemaine == 7)
        #expect(D.j("2026-11-30").estUnLundi)
        #expect(D.j("2026-12-03").lundiDeLaSemaine == D.j("2026-11-30"))
        #expect(D.j("2026-11-29").lundiDeLaSemaine == D.j("2026-11-23"))
        #expect(D.j("2026-12-31").ajoutant(jours: 1) == D.j("2027-01-01"))
        #expect(D.j("2026-11-29").joursJusqua(D.j("2027-06-21")) == 204)
        #expect(D.j("2027-06-21").joursJusqua(D.j("2026-11-29")) == -204)
    }

    @Test func debutAMinuitParis() {
        #expect(D.j("2027-03-29").debut() == D.iso("2027-03-28T22:00:00Z"))
        #expect(D.j("2026-11-30").debut() == D.iso("2026-11-29T23:00:00Z"))
    }
}

@Suite("Déblocage des notions", .serialized)
struct DeblocageTests {
    @Test func premierJourSeuleCalculBase() {
        #expect(disponibles(D.paris("2026-11-29", 12)) == ["calcul-base"])
    }

    @Test func minuitAParis() {
        let avant = disponibles(D.iso("2026-11-29T22:59:59Z"))
        #expect(!avant.contains("division") && !avant.contains("relatifs"))
        let apres = disponibles(D.iso("2026-11-29T23:00:00Z"))
        #expect(apres.contains("division") && apres.contains("relatifs"))
        #expect(!apres.contains("fractions"))
    }

    @Test func changementDHeure() {
        #expect(!disponibles(D.iso("2027-03-28T21:59:59Z")).contains("derivation"))
        #expect(disponibles(D.iso("2027-03-28T22:00:00Z")).contains("derivation"))
    }

    /// Le jour vient toujours d'un fuseau explicite (Paris par défaut), jamais de TimeZone.current.
    /// On le vérifie par injection, sans modifier NSTimeZone.default : les autres suites tournent
    /// en parallèle et liraient ce fuseau global.
    @Test func fuseauInjecteEtParisParDefaut() {
        let instants = [D.iso("2026-11-29T22:59:59Z"), D.iso("2026-11-29T23:00:00Z"),
                        D.iso("2027-03-28T21:59:59Z"), D.iso("2027-03-28T22:00:00Z")]
        // Par défaut, le jour est celui de Paris.
        for instant in instants {
            #expect(JourCalendaire(date: instant) == JourCalendaire(date: instant, fuseau: JourCalendaire.fuseauParis))
        }
        #expect(JourCalendaire.fuseauParis.identifier == "Europe/Paris")
        // Le fuseau injecté change bien le jour : à 23 h UTC le 29 novembre, c'est déjà le 30 à Paris,
        // encore le 29 à Los Angeles, et le 30 à Auckland depuis le matin.
        let instant = D.iso("2026-11-29T23:00:00Z")
        #expect(JourCalendaire(date: instant) == D.j("2026-11-30"))
        #expect(JourCalendaire(date: instant, fuseau: TimeZone(identifier: "America/Los_Angeles")!) == D.j("2026-11-29"))
        #expect(JourCalendaire(date: instant, fuseau: TimeZone(identifier: "Pacific/Auckland")!) == D.j("2026-11-30"))
        // L'horloge de l'app (HorlogeApp) et le déblocage passent par le jour de Paris.
        #expect(disponibles(instants[0]) != disponibles(instants[1]))
    }

    @Test func toutDebloquer() {
        let toutes = disponibles(D.paris("2026-11-29"), toutDebloquer: true)
        #expect(toutes.count == 22)
        #expect(toutes == Set(contenu.notions.map(\.id)))
    }

    @Test func seanceInexistante() {
        let orpheline = Notion(id: "orpheline", titre: "Orpheline", seance: 99)
        #expect(!Deblocage.estDisponible(notion: orpheline, contenu: contenu, aujourdhui: D.j("2027-12-01"),
                                         toutDebloquer: false))
        #expect(Deblocage.estDisponible(notion: orpheline, contenu: contenu, aujourdhui: D.j("2027-12-01"),
                                        toutDebloquer: true))
        #expect(Deblocage.dateDeblocage(notion: orpheline, contenu: contenu) == nil)
    }

    @Test func dateDeDeblocageAffichee() {
        let pourcentages = contenu.notions.first { $0.id == "pourcentages" }!
        let date = Deblocage.dateDeblocage(notion: pourcentages, contenu: contenu)
        #expect(date == D.j("2027-01-04"))
        #expect(date.map { "Disponible le \(FormatDate.jourSemaineMois($0))" } == "Disponible le lundi 4 janvier")
    }

    @Test func questionsDisponiblesPremiersJours() {
        let premier = disponibles(D.paris("2026-11-29"))
        // Le 29 novembre, seulement calcul-base ; le 30, s'y ajoutent division et relatifs (14 questions chacune).
        #expect(contenu.automatismes.filter { premier.contains($0.notion) }.count == 14)
        let second = disponibles(D.paris("2026-11-30"))
        #expect(contenu.automatismes.filter { second.contains($0.notion) }.count == 42)
    }
}

@Suite("Calendrier du parcours")
struct CalendrierParcoursTests {
    let calendrier = CalendrierParcours(contenu: contenu)

    enum Attendu: Sendable {
        case seance(Int)
        case marge(String)
        case aucun
    }

    @Test(arguments: [
        ("2026-11-29", Attendu.seance(1)), ("2026-11-30", .seance(2)), ("2026-12-20", .seance(4)),
        ("2026-12-21", .marge("Pause de Noël")), ("2027-01-04", .seance(5)),
        ("2027-02-17", .marge("Marge : vacances d'hiver ou rattrapage")),
        ("2027-04-14", .marge("Marge : vacances de printemps ou rattrapage")),
        ("2027-05-26", .seance(23)), ("2027-06-21", .aucun), ("2027-06-22", .aucun),
    ])
    func elementCourant(_ date: String, _ attendu: Attendu) {
        let e = calendrier.elementCourant(aujourdhui: D.j(date))
        switch attendu {
        case .seance(let n): #expect(e?.seance?.numero == n, "\(date)")
        case .marge(let t): #expect(e?.marge?.titre == t, "\(date)")
        case .aucun: #expect(e == nil, "\(date)")
        }
    }

    @Test func statutDeLaSeance1() {
        let s1 = contenu.seances.first { $0.numero == 1 }!
        #expect(calendrier.statut(seance: s1, aujourdhui: D.j("2026-11-29")) == .cetteSemaine)
        #expect(calendrier.statut(seance: s1, aujourdhui: D.j("2026-11-30")) == .passee)
        #expect(calendrier.statut(seance: s1, aujourdhui: D.j("2026-11-28")) == .aVenir)
    }

    @Test func epreuvePonctuelleDansLaSemaineDu24Mai() {
        let ligne = calendrier.elements.first { $0.epreuve?.id == "ponctuelle" }
        #expect(ligne?.debut == D.j("2027-05-24"))
        #expect(ligne?.fin == D.j("2027-05-31"))
        #expect(LigneSemaine.precision(FabriqueContenu.ponctuelle) == "Fin mai, date à confirmer (le 26 mai en 2026).")
        #expect(LigneSemaine.periodeDuMois(D.j("2027-05-26")) == "fin mai")
        #expect(LigneSemaine.periodeDuMois(D.j("2027-05-15")) == "mi-mai")
        #expect(LigneSemaine.periodeDuMois(D.j("2027-06-02")) == "début juin")
        let anticipee = calendrier.elements.first { $0.epreuve?.id == "anticipee" }
        #expect(anticipee?.debut == D.j("2027-06-21"))
        #expect(LigneSemaine.precision(FabriqueContenu.anticipee) == "Lundi 21 juin 2027 · 8 h – 10 h")
        // Juste après la séance 23 dans la liste.
        if let i = calendrier.elements.firstIndex(where: { $0.epreuve?.id == "ponctuelle" }) {
            #expect(calendrier.elements[i - 1].seance?.numero == 23)
        }
        #expect(calendrier.statut(ligne!, aujourdhui: D.j("2027-05-26")) == .cetteSemaine)
    }

    @Test func regroupementParMois() {
        let mois = calendrier.parMois()
        #expect(mois.first?.cle == 202_611)
        #expect(mois.first?.elements.compactMap(\.seance?.numero) == [1, 2])
        #expect(mois.map(\.cle) == mois.map(\.cle).sorted())
        #expect(Set(mois.map(\.cle)).count == mois.count)
        #expect(mois.last?.cle == 202_706)
        #expect(FormatDate.moisAnnee(cle: 202_611) == "Novembre 2026")
        let total = mois.map(\.elements.count).reduce(0, +)
        #expect(total == 32)
    }

    @Test func progressionDesBlocsLe20Janvier() {
        let p = calendrier.progressionBlocs(aujourdhui: D.j("2027-01-20"))
        let a = p.first { $0.bloc.id == "A" }!, b = p.first { $0.bloc.id == "B" }!
        #expect(a.statut == .termine && a.passees == 2)
        // Séances 4, 5 et 6 passées ; la 7 a lieu cette semaine.
        #expect(b.statut == .enCours && b.passees == 3)
        let c = p.first { $0.bloc.id == "C" }!
        #expect(c.statut == .aVenir(debut: D.j("2027-01-25")))
    }

    @Test func progressionDesBlocsLe13Janvier() {
        let b = calendrier.progressionBlocs(aujourdhui: D.j("2027-01-13")).first { $0.bloc.id == "B" }!
        #expect(b.statut == .enCours && b.passees == 2)
        #expect(b.fraction == 0.5)
    }

    @Test func marqueurTuEsIci() {
        #expect(calendrier.positionMarqueur(aujourdhui: D.j("2026-11-29")) == 0)
        #expect(abs(calendrier.positionMarqueur(aujourdhui: D.j("2026-11-30")) - 0.5 / 25) < 1e-9)
        #expect(abs(calendrier.positionMarqueur(aujourdhui: D.j("2026-12-22")) - 2.5 / 25) < 1e-9)
        #expect(abs(calendrier.positionMarqueur(aujourdhui: D.j("2027-07-01")) - 24.5 / 25) < 1e-9)
    }

    @Test func seanceDeReferenceEtProchaine() {
        #expect(calendrier.seanceDeReference(aujourdhui: D.j("2026-12-22"))?.numero == 4)
        #expect(calendrier.prochaineSeance(aujourdhui: D.j("2026-12-22"))?.numero == 5)
        #expect(calendrier.prochaineSeance(aujourdhui: D.j("2027-06-22")) == nil)
    }
}

@Suite("Compte à rebours")
struct CompteAReboursTests {
    let epreuves = [FabriqueContenu.ponctuelle, FabriqueContenu.anticipee]

    @Test func premierJour() {
        let j = D.j("2026-11-29")
        #expect(CompteARebours.etat(epreuve: FabriqueContenu.anticipee, aujourdhui: j) == .dansJours(204))
        #expect(CompteARebours.etat(epreuve: FabriqueContenu.ponctuelle, aujourdhui: j) == .estimation(semaines: 25))
        #expect(CompteARebours.epreuveHeros(epreuves: epreuves, aujourdhui: j)?.id == "anticipee")
        #expect(CompteARebours.epreuvesSecondaires(epreuves: epreuves, aujourdhui: j).map(\.id) == ["ponctuelle"])
        // Date non confirmée : jamais de compte à rebours chiffré, comme sur le site.
        #expect(CompteARebours.texteEstimation(semaines: 25) == "Date à confirmer")
        #expect(CompteARebours.texteCourt(.estimation(semaines: 22)) == "Date à confirmer")
        #expect(CompteARebours.texteOralEstimation(semaines: 25) == nil)
    }

    /// Aucun chiffre dans ce qui est dit d'une épreuve non confirmée, à aucune date avant sa disparition.
    @Test func estimationSansChiffre() {
        let p = FabriqueContenu.ponctuelle
        var jour = D.j("2026-11-29")
        while CompteARebours.estVisible(epreuve: p, aujourdhui: jour) {
            guard case .estimation(let s) = CompteARebours.etat(epreuve: p, aujourdhui: jour) else {
                Issue.record("estimation attendue le \(jour)")
                return
            }
            #expect(!CompteARebours.texteEstimation(semaines: s).contains { $0.isNumber }, "\(jour)")
            #expect(!(CompteARebours.texteOralEstimation(semaines: s) ?? "").contains { $0.isNumber }, "\(jour)")
            jour = jour.lendemain
        }
    }

    @Test func deuxDecembre() {
        #expect(CompteARebours.etat(epreuve: FabriqueContenu.anticipee, aujourdhui: D.j("2026-12-02")) == .dansJours(201))
    }

    @Test func derniersJours() {
        #expect(CompteARebours.etat(epreuve: FabriqueContenu.anticipee, aujourdhui: D.j("2027-06-20")) == .demain)
        #expect(CompteARebours.etat(epreuve: FabriqueContenu.anticipee, aujourdhui: D.j("2027-06-21")) == .aujourdhui)
        #expect(CompteARebours.etat(epreuve: FabriqueContenu.anticipee, aujourdhui: D.j("2027-06-22")) == .passee)
    }

    @Test func ponctuelleConfirmee() {
        let confirmee = Epreuve(id: "ponctuelle", titre: "Évaluation ponctuelle de maths", date: D.j("2027-05-26"),
                                dateConfirmee: true, detail: "Mercredi 26 mai 2027.")
        #expect(CompteARebours.etat(epreuve: confirmee, aujourdhui: D.j("2026-11-29")) == .dansJours(178))
        #expect(CompteARebours.texteCourt(.dansJours(178)) == "dans 178 jours")
        // La prochaine épreuve confirmée devient l'épreuve héros.
        #expect(CompteARebours.epreuveHeros(epreuves: [confirmee, FabriqueContenu.anticipee],
                                            aujourdhui: D.j("2026-11-29"))?.id == "ponctuelle")
    }

    @Test func ponctuelleNonConfirmeeMasqueeApresSeptJours() {
        let p = FabriqueContenu.ponctuelle
        #expect(CompteARebours.estVisible(epreuve: p, aujourdhui: D.j("2027-06-02")))
        #expect(!CompteARebours.estVisible(epreuve: p, aujourdhui: D.j("2027-06-03")))
        #expect(CompteARebours.etat(epreuve: p, aujourdhui: D.j("2027-05-24")) == .estimation(semaines: 0))
        #expect(CompteARebours.texteEstimation(semaines: 0) == "Estimation\u{00A0}: cette semaine ou la suivante")
        #expect(CompteARebours.texteOralEstimation(semaines: 1) == "Estimation : cette semaine ou la suivante.")
    }

    @Test func toutesPassees() {
        #expect(CompteARebours.epreuveHeros(epreuves: epreuves, aujourdhui: D.j("2027-06-22")) == nil)
    }
}

@Suite("Série de jours")
struct SerieDeJoursTests {
    let j = D.j("2026-12-02")

    @Test func troisJoursDontAujourdhui() {
        let actifs: Set = [j.ajoutant(jours: -2), j.veille, j]
        #expect(SerieDeJours.actuelle(joursActifs: actifs, aujourdhui: j) == 3)
    }

    @Test func serieEncoreProlongeable() {
        let actifs: Set = [j.ajoutant(jours: -2), j.veille]
        #expect(SerieDeJours.actuelle(joursActifs: actifs, aujourdhui: j) == 2)
    }

    @Test func trouDeDeuxJours() {
        let actifs: Set = [j.ajoutant(jours: -3), j.ajoutant(jours: -4)]
        #expect(SerieDeJours.actuelle(joursActifs: actifs, aujourdhui: j) == 0)
        #expect(SerieDeJours.actuelle(joursActifs: [], aujourdhui: j) == 0)
    }

    @Test func recordEnDentsDeScie() {
        let base = D.j("2026-11-01")
        let actifs = Set([0, 1, 2, 5, 6, 7, 8, 9, 12, 14, 15].map { base.ajoutant(jours: $0) })
        #expect(SerieDeJours.record(joursActifs: actifs) == 5)
        #expect(SerieDeJours.record(joursActifs: []) == 0)
    }

    @MainActor
    @Test(arguments: [("2026-12-02T22:30:00Z", "2026-12-02"), ("2026-12-02T23:10:00Z", "2026-12-03")])
    func serieTermineeCompteDansLeJourDeParis(_ fin: String, _ jourAttendu: String) {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let horloge = HorlogeApp(source: HorlogeFixe(iso: fin))
        let q = FabriqueContenu.question("q", notion: "n", reponse: "1")
        let serie = SerieEnCours(elements: [ElementSerie(question: q, mode: .nouvelle, choixMelanges: nil)],
                                 portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        serie.taper(.chiffre(1))
        serie.valider()
        serie.continuer()
        #expect(serie.phase == .bilan)
        #expect(progres.joursActifs == [D.j(jourAttendu)])
    }

    @Test func pastillesDeLaSemaine() {
        // Mercredi 2 décembre : lundi fait, mardi manqué, mercredi à faire, jeudi à dimanche à venir.
        let pastilles = SerieDeJours.semaine(joursActifs: [D.j("2026-11-30"), D.j("2026-11-29")], aujourdhui: j)
        #expect(pastilles.map(\.jour) == (0..<7).map { D.j("2026-11-30").ajoutant(jours: $0) })
        #expect(pastilles.map(\.etat) == [.fait, .manque, .aujourdhui, .aVenir, .aVenir, .aVenir, .aVenir])
        let fait = SerieDeJours.semaine(joursActifs: [j], aujourdhui: j)
        #expect(fait[2].etat == .fait)
    }
}

@Suite("Mot d'encouragement")
struct EncouragementsTests {
    let epreuves = [FabriqueContenu.ponctuelle, FabriqueContenu.anticipee]

    private func phrase(_ jour: String, faite: Bool = false, serie: Int = 0, dernier: String? = nil) -> String {
        Encouragements.phrase(contexte: ContexteEncouragement(
            aujourdhui: D.j(jour), epreuves: epreuves, serieTermineeAujourdhui: faite, serieActuelle: serie,
            dernierJourActif: dernier.map(D.j)))
    }

    @Test func prioriteDesCas() {
        #expect(phrase("2027-06-21", faite: true, serie: 9) == "C'est le jour J. Lis chaque question jusqu'au bout. Bon courage.")
        #expect(phrase("2027-06-11", faite: true, serie: 9) == "C'est fait pour aujourd'hui. À demain.")
        #expect(phrase("2027-06-11", serie: 9, dernier: "2027-06-10")
            == "Dernière ligne droite\u{00A0}: une série par jour jusqu'au 21 juin.")
        #expect(phrase("2026-12-10", serie: 4, dernier: "2026-12-09") == "4 jours d'affilée\u{00A0}: les réflexes s'installent.")
        #expect(phrase("2026-12-10", serie: 0, dernier: "2026-12-07")
            == "On reprend tranquillement\u{00A0}: une série de 10 questions, et c'est reparti.")
    }

    @Test func phraseDuJourDeterministe() {
        #expect(phrase("2026-11-29") == Encouragements.phrasesDuJour[2])
        #expect(phrase("2026-11-29") == phrase("2026-11-29"))
        #expect(Encouragements.phraseDuJour(D.j("2026-01-01")) == Encouragements.phrasesDuJour[0])
        #expect(Encouragements.phraseDuJour(D.j("2026-01-11")) == Encouragements.phrasesDuJour[0])
        #expect(phrase("2026-12-10", serie: 2, dernier: "2026-12-09") == Encouragements.phraseDuJour(D.j("2026-12-10")))
    }
}

@Suite("Durées et fiches")
struct DureesEtFichesTests {
    @Test func durees() {
        #expect(FormatDate.duree(12) == "12\u{00A0}s")
        #expect(FormatDate.duree(4 * 60 + 12) == "4\u{00A0}min 12\u{00A0}s")
        #expect(FormatDate.duree(15 * 60) == "15\u{00A0}min")
        // À partir d'une heure : les heures, sans les secondes (jamais « 495 min 12 s »).
        #expect(FormatDate.duree(495 * 60 + 12) == "8\u{00A0}h 15\u{00A0}min")
        #expect(FormatDate.duree(3_600) == "1\u{00A0}h")
        #expect(FormatDate.duree(3_659) == "1\u{00A0}h")
        #expect(FormatDate.dureeCourte(20) == "1\u{00A0}min")
        #expect(FormatDate.dureeCourte(4 * 60) == "4\u{00A0}min")
        #expect(FormatDate.dureeCourte(65 * 60) == "1\u{00A0}h 5\u{00A0}min")
        #expect(FormatDate.dureeCourte(120 * 60) == "2\u{00A0}h")
    }

    @Test func seanceSansFiche() {
        #expect(EtatFiche.texteSansFiche(passee: false) == "Fiche à venir")
        #expect(EtatFiche.texteSansFiche(passee: true) == "Pas de fiche en ligne")
    }
}
