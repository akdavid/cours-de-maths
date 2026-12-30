import Foundation
import Testing
@testable import CoursDeMaths

/// L'instantané avec le suivi de démonstration : séances 1 et 2 faites, 3 à moitié.
private let contenuSuivi: Contenu = {
    guard let d = SuiviDemo.ajouter(FabriqueContenu.instantane),
          case .success(let v) = ValidateurContenu.charger(d) else { preconditionFailure("Suivi de démonstration invalide") }
    return v.contenu
}()

private func seance(_ n: Int) -> Seance { contenuSuivi.seances.first { $0.numero == n }! }

@Suite("Suivi : décodage et validation")
struct SuiviDecodageTests {
    static func contenu(_ seances: String, suivi: String) throws -> ContenuValide {
        try ValidateurContenu.charger(ContratJSON.minimal(seances: seances, extra: ",\n\"suivi\": \(suivi)")).get()
    }

    static let deuxSeances = #"""
    [{"numero": 1, "titre": "Test", "bloc": null, "semaine": "2026-11-29", "etat": "faite", "reste": null},
     {"numero": 2, "titre": "Relatifs", "bloc": "A", "semaine": "2026-11-30", "etat": "annulee"}]
    """#

    @Test func ancienContenuSansSuivi() throws {
        let c = FabriqueContenu.contenuInstantane
        #expect(c.suivi == nil)
        #expect(c.seances.allSatisfy { $0.etat == nil && $0.reste == nil })
        #expect(!CalendrierParcours(contenu: c).avancementNote)
    }

    @Test func contenuDuSite() throws {
        #expect(seance(1).etat == .faite && seance(3).etat == .moitie && seance(4).etat == nil)
        #expect(seance(3).reste == "les puissances de 10 (parties 5\u{00A0}à\u{00A0}7)")
        let s = try #require(contenuSuivi.suivi)
        #expect(s.prochaine == nil)
        #expect(s.aFaire.count == 2 && s.notes.count == 2)
        #expect(s.demandes.map(\.fait) == [true, false])
    }

    @Test func etatInconnuVautPasEncoreFaite() throws {
        let c = try SuiviDecodageTests.contenu(SuiviDecodageTests.deuxSeances, suivi: "{}").contenu
        #expect(c.seances.map(\.etat) == [.faite, nil])
        #expect(c.suivi == SuiviCours())
    }

    @Test func lignesIllisiblesOuVidesEcartees() throws {
        let v = try SuiviDecodageTests.contenu(SuiviDecodageTests.deuxSeances, suivi: #"""
        {"prochaine": "  ", "a_faire": [{"texte": "Relis la fiche."}, {"texte": "  "}, 3, {"page": "a.html"},
          {"texte": "Va voir.", "page": "https://exemple.fr/"}],
         "notes": "rien", "demandes": [{"texte": "Un quiz", "fait": false}, {"texte": "Sans état"}]}
        """#)
        let s = try #require(v.contenu.suivi)
        #expect(s.prochaine == nil)
        #expect(s.aFaire == [Consigne(texte: "Relis la fiche.", page: nil), Consigne(texte: "Va voir.", page: nil)])
        #expect(s.notes.isEmpty)
        #expect(s.demandes == [Demande(texte: "Un quiz", fait: false)])
        #expect(v.rapport.retraits.contains { $0.contains("consigne") })
    }

    @Test func resteSansPointFinal() throws {
        let c = try SuiviDecodageTests.contenu(#"""
        [{"numero": 1, "titre": "Test", "bloc": null, "semaine": "2026-11-29", "etat": "moitie", "reste": " les fractions. "},
         {"numero": 2, "titre": "Relatifs", "bloc": "A", "semaine": "2026-11-30", "etat": "moitie", "reste": " "}]
        """#, suivi: "{}").contenu
        #expect(c.seances.map(\.reste) == ["les fractions", nil])
    }

    /// Un suivi illisible ne fait pas perdre le reste du contenu : l'app revient aux dates.
    @Test func suiviIllisibleIgnore() throws {
        let c = try SuiviDecodageTests.contenu(SuiviDecodageTests.deuxSeances, suivi: "[1, 2]").contenu
        #expect(c.suivi == nil && c.seances.count == 2)
    }

    @Test func allerRetour() throws {
        let d = try Contenu.encodeur().encode(contenuSuivi)
        #expect(try Contenu.decodeur().decode(Contenu.self, from: d) == contenuSuivi)
    }
}

@Suite("Suivi : avancement réel")
struct AvancementTests {
    let calendrier = CalendrierParcours(contenu: contenuSuivi)
    let jour = D.j("2026-12-30")

    @Test func prochaineSeanceEtSeanceATerminer() {
        #expect(calendrier.avancementNote)
        #expect(calendrier.seanceAFaire?.numero == 4)
        #expect(calendrier.seanceATerminer?.numero == 3)
        #expect(calendrier.nombreFaites == 2.5)
    }

    @Test func situations() {
        func s(_ n: Int, _ j: String = "2026-12-30") -> SituationSeance { calendrier.situation(seance(n), aujourdhui: D.j(j)) }
        #expect(s(1) == .faite && s(2) == .faite && s(3) == .moitie)
        #expect(s(4) == .prochaine && s(5) == .aVenir)
        // Le calendrier avance, pas les séances : la 4 reste la prochaine, la 5 est reportée.
        #expect(s(4, "2027-01-12") == .prochaine && s(5, "2027-01-12") == .reportee && s(6, "2027-01-12") == .aVenir)
        #expect(calendrier.semainePerimee(seance(4), aujourdhui: jour))
        #expect(!calendrier.semainePerimee(seance(5), aujourdhui: jour))
        #expect(!calendrier.semainePerimee(seance(2), aujourdhui: jour))
    }

    @Test func progressionDesBlocs() {
        let p = calendrier.progressionBlocs(aujourdhui: jour)
        #expect(p.map(\.faites) == [1.5, 0, 0, 0, 0])
        #expect(p[0].statut == .enCours && p[0].fraction == 0.75)
        #expect(p[1].statut == .aSuivre)
        #expect(p[2].statut == .aVenir(debut: D.j("2027-01-25")))
        // Une date de début passée ne s'affiche plus.
        #expect(calendrier.progressionBlocs(aujourdhui: D.j("2027-02-03"))[2].statut == .aVenir(debut: nil))
        #expect(abs(calendrier.positionMarqueur(aujourdhui: jour) - 1.5 / 25) < 1e-9)
    }

    @Test func toutEstFait() {
        var c = contenuSuivi
        for i in c.seances.indices { c.seances[i].etat = .faite }
        let cal = CalendrierParcours(contenu: c)
        #expect(cal.seanceAFaire == nil && cal.seanceATerminer == nil && cal.nombreFaites == 26)
        #expect(cal.positionMarqueur(aujourdhui: jour) == 1)
        #expect(cal.progressionBlocs(aujourdhui: jour).allSatisfy { $0.statut == .termine && $0.fraction == 1 })
    }

    @Test func etiquetteDeLaCarte() {
        func e(_ n: Int, _ j: String, _ rdv: String? = nil) -> String {
            calendrier.etiquetteProchaine(seance(n), rendezVous: rdv, aujourdhui: D.j(j))
        }
        #expect(e(4, "2026-12-30") == "Ta prochaine séance")
        #expect(e(5, "2026-12-30") == "Après la pause")
        #expect(e(5, "2026-12-30", "samedi à 10 h") == "Ta prochaine séance")
        #expect(e(5, "2027-01-05") == "Cette semaine")
        #expect(e(6, "2027-01-05") == "La semaine prochaine")
        #expect(e(7, "2027-01-05") == "Prochaine séance")
    }

    @Test func seanceFaiteEnAvanceDebloqueSesNotions() {
        var c = contenuSuivi
        let i = c.seances.firstIndex { $0.numero == 6 }!
        let notion = c.notions.first { $0.seance == 6 }!
        #expect(!Deblocage.estDisponible(notion: notion, contenu: c, aujourdhui: jour, toutDebloquer: false))
        c.seances[i].etat = .moitie
        #expect(Deblocage.estDisponible(notion: notion, contenu: c, aujourdhui: jour, toutDebloquer: false))
    }

    @Test func textes() {
        #expect(CarteSemaine.debut(seance(3)) == "Pour commencer, on termine la séance\u{00A0}3\u{00A0}: les puissances de 10 (parties 5\u{00A0}à\u{00A0}7).")
        #expect(CarteSemaine.debut(Seance(numero: 3, titre: "F", bloc: "A", semaine: jour, etat: .moitie))
                == "Pour commencer, on termine la séance\u{00A0}3.")
        #expect(LigneSeance.texteMoitie(seance(3)) == "À moitié, reste\u{00A0}: les puissances de 10 (parties 5\u{00A0}à\u{00A0}7)")
        #expect(FormatDate.seancesFaites(2.5) == "2,5 séances faites" && FormatDate.seancesFaites(1.5) == "1,5 séance faite")
        #expect(FormatDate.nombre(3) == "3" && FormatDate.nombre(0.5) == "0,5")
        #expect(CarteNotes.resume(contenuSuivi.suivi!) == "2 points à retravailler · 2 demandes")
        #expect(CarteNotes.resume(SuiviCours(notes: [NoteCours(texte: "x")])) == "1 point à retravailler")
        #expect(contenuSuivi.nomPage("autres-matieres.html") == "Autres matières")
        #expect(contenuSuivi.nomPage("seances/03-fractions-puissances/fiche.html") == "Séance 3 · La fiche")
        #expect(contenuSuivi.nomPage("seances/01-positionnement/corrige.html") == "Séance 1 · Corrigé détaillé")
        #expect(contenuSuivi.nomPage("inconnue.html") == "Ouvrir la page")
    }

    @Test func espacesDesTextesDuProf() {
        #expect(Typographie.nombresEtPonctuation("12 000 → 6 000 : 1 000 000 !")
                == "12\u{00A0}000 → 6\u{00A0}000\u{00A0}: 1\u{00A0}000\u{00A0}000\u{00A0}!")
        #expect(Typographie.nombresEtPonctuation("les 3 exercices, 15 1000") == "les 3 exercices, 15 1000")
    }
}

@Suite("Consignes à cocher")
@MainActor
struct ConsignesTests {
    /// L'app avec le suivi de démonstration (2 consignes), sans réseau.
    private func modele(_ defaults: UserDefaults, chargeur: any ChargeurDistant = ChargeurInterdit(),
                        dossiers: Dossiers) -> ModeleApp {
        var config = ConfigurationLancement()
        config.suiviDemo = true
        let dependances = Dependances(horloge: HorlogeFixe(jour: "2026-12-30"), dossiers: dossiers, chargeur: chargeur,
                                      telechargeurPDF: TelechargeurPDFLocal(), centreNotifications: CentreNotificationsInactif(),
                                      userDefaults: defaults, connectiviteForcee: true, graine: 42, serieDemo: false,
                                      ignorerCache: true, reseauAutorise: true, toutDebloquerForce: false)
        return ModeleApp(config: config, dependances: dependances)
    }

    @Test func cocherDecocherEtRetrouverAuLancementSuivant() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let defaults = DefaultsTemporaires.neufs()
        let m = modele(defaults, dossiers: tmp.dossiers)
        #expect(m.consignes.count == 2 && m.consignesRestantes == 2)
        m.basculer(m.consignes[0])
        #expect(m.estFaite(m.consignes[0]) && !m.estFaite(m.consignes[1]) && m.consignesRestantes == 1)
        let suivant = modele(defaults, dossiers: tmp.dossiers)
        #expect(suivant.estFaite(suivant.consignes[0]) && suivant.consignesRestantes == 1)
        suivant.basculer(suivant.consignes[0])
        #expect(suivant.consignesRestantes == 2)
    }

    @Test func consigneRetireePuisRedonneeEstDeNouveauAFaire() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = modele(DefaultsTemporaires.neufs(), dossiers: tmp.dossiers)
        m.basculer(m.consignes[1])
        m.reglages.consignesFaites.insert("Une ancienne consigne")
        m.oublierConsignesRetirees()
        #expect(m.reglages.consignesFaites == [m.consignes[1].texte])
    }

    @Test func reinitialiserDecocheTout() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = modele(DefaultsTemporaires.neufs(), dossiers: tmp.dossiers)
        m.basculer(m.consignes[0])
        await m.reinitialiserProgression()
        #expect(m.consignesRestantes == 2)
    }

    /// Le rappel cite les consignes qui restent, seulement pendant les 7 prochains jours.
    @Test(arguments: [(0, nil), (1, " Il te reste 1 consigne avant la prochaine séance."),
                      (2, " Il te reste 2 consignes avant la prochaine séance.")] as [(Int, String?)])
    func rappelDuSoir(_ restantes: Int, _ suite: String?) {
        let reglages = ReglagesStore(defaults: DefaultsTemporaires.neufs())
        let service = RappelService(centre: CentreNotificationsInactif(), reglages: reglages,
                                    horloge: HorlogeFixe(jour: "2026-12-30", heure: 12, minute: 0),
                                    calendrierLocal: D.calendrierParis) {
            ContexteRappel(serieFaiteAujourdhui: false, dateAnticipee: D.j("2027-06-21"), consignesRestantes: restantes)
        }
        let corps = service.demandes().map(\.corps)
        #expect(corps.count == 60)
        #expect(corps[0] == "Tes automatismes du jour t'attendent. J\u{2212}173 avant l'épreuve anticipée." + (suite ?? ""))
        #expect(corps[6].contains("consigne") == (restantes > 0))
        #expect(corps[7...].allSatisfy { !$0.contains("consigne") })
    }
}

@Suite("Dire au prof, être prévenu")
@MainActor
struct AnnoncesTests {
    private static let nouvelle = "Finis la série 1 de la séance 4."

    /// L'app avec 2 consignes ; le site en envoie 3.
    private func modele(_ tmp: DossierTemporaire, _ centre: CentreNotificationsFactice, heure: Int = 15) throws -> ModeleApp {
        let base = try #require(ContentStore.donneesInstantane().flatMap(SuiviDemo.ajouter))
        var objet = try #require(try JSONSerialization.jsonObject(with: base) as? [String: Any])
        var suivi = try #require(objet["suivi"] as? [String: Any])
        suivi["a_faire"] = (suivi["a_faire"] as? [Any] ?? []) + [["texte": Self.nouvelle]]
        objet["suivi"] = suivi
        let site = try JSONSerialization.data(withJSONObject: objet)
        var config = ConfigurationLancement()
        config.suiviDemo = true
        return ModeleApp(config: config, dependances: Dependances(
            horloge: HorlogeFixe(jour: "2026-12-30", heure: heure), dossiers: tmp.dossiers,
            chargeur: ChargeurFactice([.ok(site), .ok(site)]), telechargeurPDF: TelechargeurPDFFactice([]),
            centreNotifications: centre, userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42,
            serieDemo: false, ignorerCache: true, reseauAutorise: true, toutDebloquerForce: false,
            calendrierLocal: D.calendrierParis))
    }

    @Test func messagePourLeProf() {
        #expect(MessageProf.texte(consignes: ["A.", "B."], faites: ["A."])
            == "Maths\u{00A0}: j'ai fait 1 consigne sur 2.\n✅ A.\n⬜️ B.")
        #expect(MessageProf.texte(consignes: ["A.", "B."], faites: ["A.", "B.", "ancienne"])
            == "Maths\u{00A0}: j'ai tout fait\u{00A0}!\n✅ A.\n✅ B.")
    }

    @Test func seuleLaNouvelleConsigneEstAnnonceeUneFois() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice(statut: .accordee)
        let m = try modele(tmp, centre)
        await m.marquerConsignesVues()
        await m.verifierEnArrierePlan()
        await m.verifierEnArrierePlan()
        #expect(m.consignes.count == 3)
        #expect(await centre.annonces == [Annonce(titre: "Nouvelle consigne", corps: Self.nouvelle, a: nil)])
    }

    @Test(arguments: [(21, false), (22, true), (3, true), (7, true), (8, false)])
    func laNuitLAnnonceAttend8h(_ heure: Int, _ attend: Bool) async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice(statut: .accordee)
        let m = try modele(tmp, centre, heure: heure)
        await m.marquerConsignesVues()
        await m.verifierEnArrierePlan()
        #expect(await centre.annonces.map(\.a) == [attend ? DateComponents(hour: 8, minute: 0) : nil])
    }

    @Test func rienSansAutorisationNiSiCestDesactive() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let muet = CentreNotificationsFactice(statut: .refusee)
        let m = try modele(tmp, muet)
        await m.verifierEnArrierePlan()
        #expect(await muet.annonces.isEmpty && m.reglages.consignesVues.isEmpty)

        let centre = CentreNotificationsFactice(statut: .accordee)
        let n = try modele(tmp, centre)
        n.reglages.alerteConsignes = false
        await n.verifierEnArrierePlan()
        #expect(await centre.annonces.isEmpty)
    }

    /// Accepter les annonces n'active pas le rappel quotidien.
    @Test func autoriserLesAnnoncesSeules() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice()
        let m = try modele(tmp, centre)
        #expect(await m.rappel.autoriserAnnonces() == .active)
        #expect(m.rappel.autorisation == .accordee && !m.reglages.rappelActif && m.reglages.alerteConsignes)
        #expect(await centre.enAttenteTriees.isEmpty)
    }

    @Test func toucherLAnnonceOuvreAujourdhui() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = try modele(tmp, CentreNotificationsFactice())
        m.routeur.onglet = .calendrier
        m.routeur.reglagesAffiches = true
        m.ouvrirConsignesDepuisNotification()
        #expect(m.routeur.onglet == .aujourdhui && !m.routeur.reglagesAffiches && m.routeur.serieEnCours == nil)
    }
}
