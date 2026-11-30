import Foundation
import Testing
@testable import CoursDeMaths

private func resume(_ jour: String, justes: Int = 8) -> ResumeSerie {
    ResumeSerie(id: UUID(), jour: D.j(jour), debut: D.paris(jour, 18), fin: D.paris(jour, 18, 4), nbQuestions: 10,
                nbJustes: justes, notions: ["relatifs"], erreurs: ["relatifs-02"], portee: "jour")
}

@MainActor
@Suite("ProgressStore")
struct ProgressStoreTests {
    @Test func allerRetour() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        s.enregistrer(questionId: "relatifs-01", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-02"),
                      maintenant: D.paris("2026-12-02", 18))
        s.terminerSerie(resume("2026-12-02"))
        let relu = ProgressStore(dossiers: tmp.dossiers)
        #expect(relu.progression == s.progression)
        #expect(relu.etat("relatifs-01")?.boite == 2)
        #expect(relu.progression.series.count == 1)
    }

    @Test func chaqueReponseEstSauvegardeeToutDeSuite() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        s.enregistrer(questionId: "a", juste: false, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        let relu = ProgressStore(dossiers: tmp.dossiers)
        #expect(relu.etat("a")?.boite == 1)
        #expect(relu.etat("a")?.echeance == D.j("2026-12-03"))
        #expect(relu.progression.series.isEmpty)
    }

    @Test func fichierCorrompuMisDeCote() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        try Data("{ pas du json".utf8).write(to: tmp.dossiers.fichierProgression)
        let s = ProgressStore(dossiers: tmp.dossiers)
        #expect(s.progression == Progression())
        #expect(tmp.fichiers().contains { $0.hasPrefix("progression-illisible-") && $0.hasSuffix(".json") })
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierProgression))
        s.enregistrer(questionId: "a", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        #expect(ProgressStore(dossiers: tmp.dossiers).etat("a") != nil)
    }

    @Test func reinitialiser() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        s.enregistrer(questionId: "a", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        s.terminerSerie(resume("2026-12-02"))
        s.reinitialiser()
        #expect(s.etats.isEmpty)
        #expect(s.progression.series.isEmpty)
        #expect(s.joursActifs.isEmpty)
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierProgression))
    }

    @Test func joursActifsDesSeriesTerminees() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        s.enregistrer(questionId: "a", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-01"), maintenant: Date())
        #expect(s.joursActifs.isEmpty)
        s.terminerSerie(resume("2026-12-01"))
        s.terminerSerie(resume("2026-12-02"))
        s.terminerSerie(resume("2026-12-02"))
        #expect(s.joursActifs == [D.j("2026-12-01"), D.j("2026-12-02")])
        #expect(s.series(du: D.j("2026-12-02")).count == 2)
    }

    @Test func progressionSauvegardeeDansICloud() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        s.enregistrer(questionId: "a", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        let exclu = try tmp.dossiers.fichierProgression.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        #expect(exclu == false)
    }

    @Test func serieArreteeNeComptePas() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let horloge = HorlogeApp(source: HorlogeFixe(jour: "2026-12-02", heure: 18))
        let elements = (1...3).map {
            ElementSerie(question: FabriqueContenu.question("q\($0)", notion: "n", reponse: "2"), mode: .nouvelle,
                         choixMelanges: nil)
        }
        let serie = SerieEnCours(elements: elements, portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        // Saisie invalide : rien n'est compté.
        serie.taper(.chiffre(3))
        serie.taper(.fraction)
        serie.valider()
        #expect(serie.erreurSaisie == .fractionIncomplete)
        #expect(progres.etats.isEmpty)
        #expect(serie.phase == .question)
        serie.taper(.effacer)
        #expect(serie.erreurSaisie == nil)
        serie.taper(.effacer)
        serie.taper(.chiffre(2))
        serie.valider()
        #expect(progres.etat("q1")?.boite == 2)
        // On arrête : la réponse donnée est gardée, la série ne compte pas comme jour actif.
        #expect(progres.joursActifs.isEmpty)
        #expect(progres.etat("q2") == nil)
        #expect(serie.reponsesPourCompter == 2)
        #expect(!serie.arreter())
        #expect(progres.progression.series.isEmpty)
    }

    @Test func ecritureImpossibleSignaleeEtRetentee() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        #expect(!s.sauvegardeEnEchec)
        // Un dossier à la place de progression.json : l'écriture échoue.
        let bloquant = tmp.dossiers.fichierProgression
        try FileManager.default.createDirectory(at: bloquant, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: bloquant.appending(path: "occupe"))
        s.enregistrer(questionId: "a", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        #expect(s.sauvegardeEnEchec)
        #expect(s.etat("a") != nil)
        // Rien ne change tant que l'obstacle est là.
        s.reessayerSauvegarde()
        #expect(s.sauvegardeEnEchec)
        // Place libérée : le nouvel essai (passage en arrière-plan) réussit et écrit tout.
        try FileManager.default.removeItem(at: bloquant)
        s.reessayerSauvegarde()
        #expect(!s.sauvegardeEnEchec)
        #expect(ProgressStore(dossiers: tmp.dossiers).etat("a") != nil)
        // Nouvel échec, puis la réponse suivante réessaie d'elle-même.
        try FileManager.default.removeItem(at: bloquant)
        try FileManager.default.createDirectory(at: bloquant, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: bloquant.appending(path: "occupe"))
        s.enregistrer(questionId: "b", juste: false, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        #expect(s.sauvegardeEnEchec)
        try FileManager.default.removeItem(at: bloquant)
        s.enregistrer(questionId: "c", juste: true, mode: .nouvelle, aujourdhui: D.j("2026-12-02"), maintenant: Date())
        #expect(!s.sauvegardeEnEchec)
        let relu = ProgressStore(dossiers: tmp.dossiers)
        #expect(relu.etat("b") != nil && relu.etat("c") != nil)
    }

    @Test func memeIdentifiantRemplaceLaSerie() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = ProgressStore(dossiers: tmp.dossiers)
        var r = resume("2026-12-02")
        r.partielle = true
        r.nbQuestions = 5
        s.terminerSerie(r)
        r.partielle = false
        r.nbQuestions = 10
        s.terminerSerie(r)
        #expect(s.progression.series.count == 1)
        #expect(s.progression.series.first?.partielle == false)
        #expect(s.progression.series.first?.nbQuestions == 10)
        s.terminerSerie(resume("2026-12-02"))
        #expect(s.progression.series.count == 2)
        #expect(s.joursActifs == [D.j("2026-12-02")])
    }
}

/// Les résumés reçus par le rappel `surTerminee` d'une série, et leur nature (provisoire ou définitif).
@MainActor
final class RegistreSeries {
    var resumes: [ResumeSerie] = []
    var natures: [SerieEnCours.Enregistrement] = []

    func noter(_ resume: ResumeSerie, _ nature: SerieEnCours.Enregistrement) {
        resumes.append(resume)
        natures.append(nature)
    }
}

/// Une série arrêtée après au moins 5 réponses compte pour la journée (série partielle).
@MainActor
@Suite("Série arrêtée en cours de route")
struct SeriePartielleTests {
    private func elements(_ n: Int) -> [ElementSerie] {
        (1...n).map {
            ElementSerie(question: FabriqueContenu.question("q\($0)", notion: "n", reponse: "2"), mode: .nouvelle,
                         choixMelanges: nil)
        }
    }

    /// Répond `n` questions (au pavé ou au qcm) et passe à la suivante après chacune.
    private func repondre(_ serie: SerieEnCours, _ n: Int) {
        for _ in 0..<n {
            guard let element = serie.courant else { return }
            if element.question.type == .qcm {
                serie.choisir(element.choixMelanges?.first ?? element.question.reponse)
            } else {
                serie.taper(.chiffre(2))
                serie.valider()
            }
            serie.continuer()
        }
    }

    @Test func messageDeLAlerte() {
        #expect(SerieView.messageArret(reponses: 1, manquantes: 4, restantes: 9)
            == "Ta réponse est enregistrée. Encore 4 réponses et ta journée compte.")
        #expect(SerieView.messageArret(reponses: 4, manquantes: 1, restantes: 6)
            == "Tes réponses sont enregistrées. Encore 1 réponse et ta journée compte.")
        #expect(SerieView.messageArret(reponses: 6, manquantes: 0, restantes: 4)
            == "Tes 6 réponses sont enregistrées et ta journée compte.")
        // Une série précédente compte déjà pour aujourd'hui : rien ne manque.
        #expect(SerieView.messageArret(reponses: 2, manquantes: 3, restantes: 8, dejaCompte: true)
            == "Tes réponses sont enregistrées. Ta journée compte déjà.")
        #expect(SerieView.messageArret(reponses: 1, manquantes: 4, restantes: 9, dejaCompte: true)
            == "Ta réponse est enregistrée. Ta journée compte déjà.")
        #expect(SerieView.messageArret(reponses: 6, manquantes: 0, restantes: 4, dejaCompte: true)
            == "Tes 6 réponses sont enregistrées et ta journée compte.")
        // Après minuit, il peut rester trop peu de questions pour atteindre le seuil du jour.
        #expect(SerieView.messageArret(reponses: 7, manquantes: 5, restantes: 3)
            == "Tes réponses sont enregistrées. Il ne reste pas assez de questions pour que ta journée compte\u{00A0}: lance une nouvelle série.")
        #expect(SerieView.messageArret(reponses: 10, manquantes: 5, restantes: 0)
            == "Tes réponses sont enregistrées. Il ne reste pas assez de questions pour que ta journée compte\u{00A0}: lance une nouvelle série.")
        #expect(SerieView.messageArret(reponses: 10, manquantes: 5, restantes: 0, dejaCompte: true)
            == "Tes réponses sont enregistrées. Ta journée compte déjà.")
        // Juste assez de questions : le message habituel.
        #expect(SerieView.messageArret(reponses: 5, manquantes: 5, restantes: 5)
            == "Tes réponses sont enregistrées. Encore 5 réponses et ta journée compte.")
    }

    @Test func moinsDeCinqReponsesNeComptentPas() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let horloge = HorlogeApp(source: HorlogeFixe(jour: "2026-12-02", heure: 18))
        let registre = RegistreSeries()
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) {
            registre.noter($0, $1)
        }
        #expect(serie.reponsesPourCompter == 5)
        repondre(serie, 4)
        #expect(serie.reponsesPourCompter == 1)
        serie.enregistrerSiInterrompue()
        #expect(!serie.arreter())
        #expect(progres.progression.series.isEmpty)
        #expect(progres.joursActifs.isEmpty)
        #expect(registre.resumes.isEmpty)
        // Les réponses, elles, sont gardées.
        #expect(progres.etats.count == 4)
    }

    @Test func cinqReponsesEtLaJourneeCompte() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let horloge = HorlogeApp(source: HorlogeFixe(jour: "2026-12-02", heure: 18))
        let registre = RegistreSeries()
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) {
            registre.noter($0, $1)
        }
        repondre(serie, 5)
        #expect(serie.reponsesPourCompter == 0)
        #expect(serie.arreter())
        #expect(serie.phase == .bilan)
        #expect(serie.estPartielle)
        let r = try #require(progres.progression.series.first)
        #expect(progres.progression.series.count == 1)
        #expect(r.partielle && r.nbQuestions == 5 && r.nbJustes == 5 && r.portee == "jour")
        #expect(progres.joursActifs == [D.j("2026-12-02")])
        #expect(registre.resumes == [r])
        // Arrêter à nouveau (ou fermer le bilan) n'enregistre rien de plus.
        #expect(!serie.arreter())
        serie.enregistrerSiInterrompue()
        #expect(progres.progression.series.count == 1)
        #expect(registre.resumes.count == 1)
        // Relu au lancement suivant : la série partielle est gardée telle quelle.
        #expect(ProgressStore(dossiers: tmp.dossiers).progression.series == [r])
    }

    /// Passage en arrière-plan, puis retour et fin de la série : un seul résumé, la journée ne compte qu'une fois.
    @Test func arrierePlanPuisFinSansDoubleComptage() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let horloge = HorlogeApp(source: HorlogeFixe(jour: "2026-12-02", heure: 18))
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        repondre(serie, 6)
        serie.enregistrerSiInterrompue()
        #expect(progres.progression.series.count == 1)
        #expect(progres.progression.series.first?.partielle == true)
        #expect(progres.progression.series.first?.nbQuestions == 6)
        #expect(serie.phase == .question)
        repondre(serie, 1)
        serie.enregistrerSiInterrompue()
        #expect(progres.progression.series.count == 1)
        #expect(progres.progression.series.first?.nbQuestions == 7)
        repondre(serie, 3)
        #expect(serie.phase == .bilan)
        #expect(!serie.estPartielle)
        #expect(progres.progression.series.count == 1)
        #expect(progres.progression.series.first?.partielle == false)
        #expect(progres.progression.series.first?.nbQuestions == 10)
        // « Encore une série » : une nouvelle série, un nouveau résumé, toujours un seul jour actif.
        serie.recommencer(avec: elements(10))
        repondre(serie, 5)
        #expect(serie.arreter())
        #expect(progres.progression.series.count == 2)
        #expect(progres.joursActifs.count == 1)
        #expect(SerieDeJours.actuelle(joursActifs: progres.joursActifs, aujourdhui: D.j("2026-12-02")) == 1)
    }

    /// Une série de 3 questions seulement (début d'année) : il faut répondre aux 3, comme pour la terminer.
    @Test func seuilDUneCourteSerie() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let horloge = HorlogeApp(source: HorlogeFixe(jour: "2026-12-02", heure: 18))
        let serie = SerieEnCours(elements: elements(3), portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        #expect(serie.reponsesPourCompter == 3)
        repondre(serie, 2)
        #expect(!serie.arreter())
        #expect(progres.progression.series.isEmpty)
    }

    /// Au niveau de l'app : la série partielle marque les automatismes du jour comme faits
    /// et retire le rappel du jour, comme une série terminée.
    @Test func serieDuJourPartielleRetireLeRappelDuJour() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice(statut: .accordee)
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02", heure: 12), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: centre,
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true,
            // Rappel de 19 h à l'heure de Paris, quel que soit le fuseau de la machine de test.
            calendrierLocal: D.calendrierParis)
        let modele = ModeleApp(config: ConfigurationLancement(), dependances: dependances)
        await modele.rappel.activer()
        #expect(await centre.enAttenteTriees.first?.id == "rappel-2026-12-02")

        modele.lancerSerieDuJour()
        let serie = try #require(modele.routeur.serieEnCours)
        repondre(serie, 5)
        #expect(!modele.serieFaiteAujourdhui)
        #expect(serie.arreter())
        #expect(modele.serieFaiteAujourdhui)
        let fait = try #require(modele.derniereSerieAujourdhui)
        #expect(fait.partielle)
        #expect(modele.serieActuelle == 1)
        #expect(BoutonAutomatismesDuJour.legendeFait(fait) == "Fait aujourd'hui\u{00A0}: \(fait.nbJustes) sur 5 (série arrêtée). Tu peux refaire une série.")
        // La série a demandé sa propre replanification (tâche) : deux appels, l'un derrière l'autre,
        // garantissent qu'elle est finie.
        await modele.rappel.replanifier()
        await modele.rappel.replanifier()
        let ids = await centre.enAttenteTriees.map(\.id)
        #expect(!ids.contains("rappel-2026-12-02"))
        #expect(ids.first == "rappel-2026-12-03")
    }

    /// L'app quitte le premier plan pendant une série du jour de 5 réponses : seul le rappel du jour est
    /// retiré, sans la replanification complète (60 retraits puis 60 ajouts) qu'iOS pourrait interrompre.
    @Test func arrierePlanRetireSeulementLeRappelDuJour() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice(statut: .accordee)
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02", heure: 12), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: centre,
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true, calendrierLocal: D.calendrierParis)
        let modele = ModeleApp(config: ConfigurationLancement(), dependances: dependances)
        await modele.rappel.activer()
        #expect(await centre.enAttenteTriees.count == 60)
        let ajoutsAvant = await centre.ajouts

        modele.lancerSerieDuJour()
        let serie = try #require(modele.routeur.serieEnCours)
        repondre(serie, 5)
        modele.quitterLePremierPlan()
        #expect(modele.serieFaiteAujourdhui)
        // La tâche lancée par la série passe avant le second appel (file des planifications).
        await modele.rappel.retirerRappelDuJour()
        await modele.rappel.retirerRappelDuJour()
        let ids = await centre.enAttenteTriees.map(\.id)
        #expect(ids.count == 59)
        #expect(!ids.contains("rappel-2026-12-02"))
        // Aucun rappel réajouté : il n'y a pas eu de replanification complète.
        #expect(await centre.ajouts == ajoutsAvant)
    }

    /// L'app quitte le premier plan pendant une série de 5 réponses (.inactive puis .background, ou
    /// .inactive seul si l'élève la ferme depuis le sélecteur d'apps) : la journée compte, une seule fois.
    @Test func arrierePlanDeLApp() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02", heure: 18), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: CentreNotificationsFactice(),
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true)
        let modele = ModeleApp(config: ConfigurationLancement(), dependances: dependances)
        modele.lancerSerieDuJour()
        let serie = try #require(modele.routeur.serieEnCours)
        repondre(serie, 5)
        modele.quitterLePremierPlan()
        // Relu comme au lancement suivant (app fermée depuis le sélecteur d'apps).
        let relu = ProgressStore(dossiers: tmp.dossiers)
        #expect(relu.joursActifs == [D.j("2026-12-02")])
        #expect(relu.progression.series.first?.partielle == true)
        // Puis .background, et une réponse de plus avant un nouveau passage : toujours un seul résumé.
        modele.quitterLePremierPlan()
        repondre(serie, 1)
        modele.quitterLePremierPlan()
        let final = ProgressStore(dossiers: tmp.dossiers).progression.series
        #expect(final.count == 1)
        #expect(final.first?.nbQuestions == 6)
    }

    // MARK: Passage de minuit pendant la série

    /// Le cas de la relecture : 6 réponses à 21 h, téléphone verrouillé, puis 2 réponses le lendemain
    /// et « Arrêter ». La veille garde ses 6 réponses (série de jours intacte), le lendemain ne compte pas.
    @Test func reprisLeLendemainLaVeilleGardeSonJour() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 21)
        let horloge = HorlogeApp(source: source)
        let registre = RegistreSeries()
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) {
            registre.noter($0, $1)
        }
        repondre(serie, 6)
        serie.enregistrerSiInterrompue()
        let veille = try #require(progres.progression.series.first)
        #expect(veille.jour == D.j("2026-12-02") && veille.nbQuestions == 6 && veille.partielle)

        // Le lendemain matin (la tâche de minuit a mis l'horloge à jour) : rien encore aujourd'hui.
        source.regler(jour: "2026-12-03", heure: 8)
        horloge.rafraichir()
        #expect(serie.reponsesDuJour == 0)
        #expect(serie.reponsesPourCompter == 5)
        // Retour au premier plan puis nouveau départ en arrière-plan : la veille ne change pas de jour.
        serie.enregistrerSiInterrompue()
        #expect(progres.progression.series == [veille])

        repondre(serie, 2)
        #expect(serie.reponsesDuJour == 2)
        #expect(serie.reponsesPourCompter == 3)
        #expect(!serie.arreter())
        let series = progres.progression.series
        #expect(series.count == 1)
        #expect(series.first?.id == veille.id && series.first?.jour == D.j("2026-12-02"))
        #expect(series.first?.nbQuestions == 6)
        #expect(progres.joursActifs == [D.j("2026-12-02")])
        #expect(SerieDeJours.actuelle(joursActifs: progres.joursActifs, aujourdhui: D.j("2026-12-03")) == 1)
        #expect(registre.resumes.allSatisfy { $0.jour == D.j("2026-12-02") })
        // Les réponses du lendemain sont gardées dans les boîtes.
        #expect(progres.etats.count == 8)
    }

    /// Six réponses avant minuit, six après : chaque jour compte, avec ses propres réponses.
    @Test func assezDeReponsesDeChaqueCoteDeMinuit() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 50)
        let horloge = HorlogeApp(source: source)
        let registre = RegistreSeries()
        let serie = SerieEnCours(elements: elements(12), portee: "jour", progres: progres, horloge: horloge) {
            registre.noter($0, $1)
        }
        repondre(serie, 6)
        #expect(progres.progression.series.isEmpty)
        // Minuit passe sans que l'app le remarque : la réponse suivante s'en charge.
        source.regler(jour: "2026-12-03", heure: 0, minute: 5)
        repondre(serie, 1)
        let veille = try #require(progres.progression.series.first)
        #expect(progres.progression.series.count == 1)
        #expect(veille.jour == D.j("2026-12-02") && veille.nbQuestions == 6 && veille.partielle)
        #expect(veille.fin == D.paris("2026-12-02", 23, 50))
        #expect(serie.reponsesDuJour == 1)

        repondre(serie, 5)
        #expect(serie.phase == .bilan)
        #expect(!serie.estPartielle)
        let series = progres.progression.series
        #expect(series.count == 2)
        #expect(series.map(\.jour) == [D.j("2026-12-02"), D.j("2026-12-03")])
        #expect(series.map(\.nbQuestions) == [6, 6])
        #expect(series.map(\.partielle) == [true, false])
        #expect(series[0].id != series[1].id)
        // L'app est restée au premier plan : la 7e question était à l'écran depuis 23 h 50.
        #expect(series[1].debut == D.paris("2026-12-02", 23, 50))
        #expect(series[1].fin == D.paris("2026-12-03", 0, 5))
        #expect(serie.dureeTotale == 15 * 60)
        #expect(progres.joursActifs == [D.j("2026-12-02"), D.j("2026-12-03")])
        #expect(SerieDeJours.actuelle(joursActifs: progres.joursActifs, aujourdhui: D.j("2026-12-03")) == 2)
        #expect(registre.resumes.last == series[1])
    }

    /// Moins de 5 réponses avant minuit : elles ne comptent pour aucun jour ; le lendemain compte
    /// à partir de 5 réponses données ce jour-là.
    @Test func troisReponsesAvantMinuitPuisCinqApres() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 58)
        let horloge = HorlogeApp(source: source)
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        repondre(serie, 3)
        source.regler(jour: "2026-12-03", heure: 0, minute: 2)
        horloge.rafraichir()
        #expect(serie.reponsesPourCompter == 5)
        repondre(serie, 4)
        #expect(serie.reponsesPourCompter == 1)
        #expect(!serie.arreter())
        #expect(progres.progression.series.isEmpty)
        repondre(serie, 1)
        #expect(serie.arreter())
        #expect(serie.estPartielle)
        let r = try #require(progres.progression.series.first)
        #expect(progres.progression.series.count == 1)
        #expect(r.jour == D.j("2026-12-03") && r.nbQuestions == 5 && r.partielle)
        #expect(progres.joursActifs == [D.j("2026-12-03")])
    }

    /// Toutes les réponses données la veille, « Voir le bilan » touché après minuit :
    /// la série terminée compte pour la veille, pas pour le lendemain.
    @Test func bilanOuvertApresMinuit() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 59)
        let horloge = HorlogeApp(source: source)
        let serie = SerieEnCours(elements: elements(5), portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        repondre(serie, 4)
        serie.taper(.chiffre(2))
        serie.valider()
        source.regler(jour: "2026-12-03", heure: 0, minute: 1)
        serie.continuer()
        #expect(serie.phase == .bilan)
        #expect(!serie.estPartielle)
        let r = try #require(progres.progression.series.first)
        #expect(progres.progression.series.count == 1)
        #expect(r.jour == D.j("2026-12-02") && r.nbQuestions == 5 && !r.partielle)
        #expect(progres.joursActifs == [D.j("2026-12-02")])
        // Rien pour aujourd'hui : le bilan le dit, sauf si une autre série compte déjà aujourd'hui.
        #expect(!serie.aCompteAujourdhui)
        #expect(BilanView.commenceeAvantMinuit(serie: serie, dejaCompte: false))
        #expect(!BilanView.commenceeAvantMinuit(serie: serie, dejaCompte: true))
    }

    /// Le défaut de la relecture : 7 réponses à 23 h 55 dans une série de 10, puis la croix à 0 h 05.
    /// Il ne reste que 3 questions, le seuil du jour (5) est hors d'atteinte : l'alerte le dit, et le bilan
    /// aussi si l'élève finit quand même la série.
    @Test func septReponsesAvantMinuitTroisApres() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 55)
        let horloge = HorlogeApp(source: source)
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        repondre(serie, 7)
        source.regler(jour: "2026-12-03", heure: 0, minute: 5)
        horloge.rafraichir()
        #expect(serie.reponsesPourCompter == 5)
        #expect(serie.questionsRestantes == 3)
        let message = SerieView.messageArret(reponses: serie.reponses.count, manquantes: serie.reponsesPourCompter,
                                             restantes: serie.questionsRestantes)
        #expect(message.contains("Il ne reste pas assez de questions"))
        #expect(!message.contains("Encore"))

        repondre(serie, 3)
        #expect(serie.phase == .bilan)
        #expect(!serie.estPartielle)
        #expect(!serie.aCompteAujourdhui)
        #expect(BilanView.commenceeAvantMinuit(serie: serie, dejaCompte: false))
        // La veille garde ses 7 réponses ; rien n'est enregistré pour le lendemain.
        let series = progres.progression.series
        #expect(series.count == 1)
        #expect(series.first?.jour == D.j("2026-12-02") && series.first?.nbQuestions == 7)
        #expect(series.first?.partielle == true)
        #expect(progres.joursActifs == [D.j("2026-12-02")])
        #expect(BilanView.texteCommenceeAvantMinuit
            == "Cette série a commencé avant minuit\u{00A0}: fais-en une autre pour que ta journée compte.")

        // « Encore une série » : une série neuve, qui compte de nouveau normalement.
        serie.recommencer(avec: elements(10))
        #expect(serie.questionsRestantes == 10)
        repondre(serie, 10)
        #expect(serie.aCompteAujourdhui)
        #expect(!BilanView.commenceeAvantMinuit(serie: serie, dejaCompte: false))
        #expect(progres.joursActifs == [D.j("2026-12-02"), D.j("2026-12-03")])
    }

    /// Les 10 réponses données la veille, la croix touchée après minuit sur le retour de la dernière
    /// question : plus aucune question, l'alerte ne promet pas « encore 5 réponses ».
    @Test func derniereQuestionRepondueLaVeille() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 58)
        let horloge = HorlogeApp(source: source)
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) { _, _ in }
        repondre(serie, 9)
        serie.taper(.chiffre(2))
        serie.valider()
        source.regler(jour: "2026-12-03", heure: 0, minute: 1)
        horloge.rafraichir()
        #expect(serie.questionsRestantes == 0)
        #expect(serie.reponsesPourCompter == 5)
        let message = SerieView.messageArret(reponses: serie.reponses.count, manquantes: serie.reponsesPourCompter,
                                             restantes: serie.questionsRestantes)
        #expect(message == "Tes réponses sont enregistrées. Il ne reste pas assez de questions pour que ta journée compte\u{00A0}: lance une nouvelle série.")
        // « Arrêter » : la série se ferme ; la veille compte, avec ses 10 réponses.
        #expect(!serie.arreter())
        let r = try #require(progres.progression.series.first)
        #expect(progres.progression.series.count == 1)
        #expect(r.jour == D.j("2026-12-02") && r.nbQuestions == 10 && !r.partielle)
    }

    /// 6 réponses de 23 h 40 à 23 h 50, téléphone verrouillé, retour à 8 h, 5 réponses jusqu'à 8 h 05 :
    /// la durée du bilan (15 min) et celle du résumé du lendemain (5 min) ne comptent pas la nuit.
    @Test func dureeSansLaNuit() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 40)
        let horloge = HorlogeApp(source: source)
        let registre = RegistreSeries()
        let serie = SerieEnCours(elements: elements(11), portee: "jour", progres: progres, horloge: horloge) {
            registre.noter($0, $1)
        }
        repondre(serie, 3)
        source.regler(jour: "2026-12-02", heure: 23, minute: 50)
        repondre(serie, 3)
        // Verrouillage : enregistrement provisoire de la veille.
        serie.enregistrerSiInterrompue()
        #expect(registre.natures == [.provisoire])
        // Retour au premier plan à 8 h, réponses jusqu'à 8 h 05.
        source.regler(jour: "2026-12-03", heure: 8)
        serie.reprendre()
        source.regler(jour: "2026-12-03", heure: 8, minute: 5)
        repondre(serie, 5)
        #expect(serie.phase == .bilan)
        #expect(serie.aCompteAujourdhui)
        let series = progres.progression.series
        #expect(series.count == 2)
        #expect(series[0].debut == D.paris("2026-12-02", 23, 40) && series[0].fin == D.paris("2026-12-02", 23, 50))
        #expect(series[1].debut == D.paris("2026-12-03", 8) && series[1].fin == D.paris("2026-12-03", 8, 5))
        #expect(series[1].duree == 5 * 60)
        #expect(serie.dureeTotale == 15 * 60)
        #expect(FormatDate.duree(serie.dureeTotale) == "15\u{00A0}min")
        // La veille est close au changement de jour (définitif), le lendemain au bilan.
        #expect(registre.natures == [.provisoire, .definitif, .definitif])
        #expect(registre.resumes.map(\.jour) == [D.j("2026-12-02"), D.j("2026-12-02"), D.j("2026-12-03")])
    }

    /// Un passage en arrière-plan n'enregistre qu'à titre provisoire, y compris le résumé de la veille
    /// clos à ce moment-là ; la fin de la série, elle, est définitive.
    @Test func naturesDesEnregistrements() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let progres = ProgressStore(dossiers: tmp.dossiers)
        let source = HorlogeReglable(jour: "2026-12-02", heure: 23, minute: 50)
        let horloge = HorlogeApp(source: source)
        let registre = RegistreSeries()
        let serie = SerieEnCours(elements: elements(10), portee: "jour", progres: progres, horloge: horloge) {
            registre.noter($0, $1)
        }
        repondre(serie, 5)
        source.regler(jour: "2026-12-03", heure: 0, minute: 10)
        serie.enregistrerSiInterrompue()
        #expect(registre.natures == [.provisoire])
        #expect(registre.resumes.first?.jour == D.j("2026-12-02"))
        repondre(serie, 5)
        #expect(serie.phase == .bilan)
        #expect(registre.natures == [.provisoire, .definitif])
        #expect(progres.progression.series.map(\.jour) == [D.j("2026-12-02"), D.j("2026-12-03")])
    }
}

@Suite("Progression : décodage tolérant")
struct ProgressionDecodageTests {
    @Test func clesAbsentesPrennentLeurValeurParDefaut() throws {
        // Un fichier sans « schema », avec une question sans « vues » ni « justes »
        // et une série sans « portee » ni « erreurs » : rien n'est perdu.
        let json = #"""
        {"questions": {"relatifs-01": {"boite": 3, "echeance": "2026-12-06"}},
         "series": [{"jour": "2026-12-02", "debut": "2026-12-02T17:00:00Z", "fin": "2026-12-02T17:04:00Z",
                     "nbQuestions": 10, "nbJustes": 8}],
         "champFutur": true}
        """#
        let p = try ProgressStore.decodeur().decode(Progression.self, from: Data(json.utf8))
        #expect(p.schema == Progression.schemaActuel)
        #expect(p.questions["relatifs-01"]?.boite == 3)
        #expect(p.questions["relatifs-01"]?.vues == 0)
        #expect(p.series.count == 1)
        #expect(p.series.first?.portee == "jour")
        #expect(p.series.first?.erreurs == [])
        #expect(p.series.first?.nbJustes == 8)
        // Une série d'une version précédente n'est pas partielle.
        #expect(p.series.first?.partielle == false)
    }

    @Test func allerRetourInchange() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        var p = Progression()
        p.questions["a"] = EtatQuestion(boite: 2, echeance: D.j("2026-12-04"), vues: 1, justes: 1,
                                        derniereReponse: D.paris("2026-12-02", 18))
        var partielle = resume("2026-12-03")
        partielle.partielle = true
        p.series = [resume("2026-12-02"), partielle]
        let donnees = try ProgressStore.encodeur().encode(p)
        #expect(try ProgressStore.decodeur().decode(Progression.self, from: donnees) == p)
    }
}

@MainActor
@Suite("Séries du jour et séries ciblées")
struct SeriesDuJourTests {
    @Test func uneSerieCibleeNeComptePasCommeAutomatismesDuJour() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02", heure: 18), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: CentreNotificationsFactice(),
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: false)
        let modele = ModeleApp(config: ConfigurationLancement(), dependances: dependances)
        var ciblee = resume("2026-12-02")
        ciblee.nbQuestions = 2
        ciblee.portee = "notion:relatifs"
        modele.progres.terminerSerie(ciblee)
        #expect(!modele.serieFaiteAujourdhui)
        #expect(modele.derniereSerieAujourdhui == nil)
        // Elle compte pour la série de jours.
        #expect(modele.serieActuelle == 1)

        modele.progres.terminerSerie(resume("2026-12-02"))
        #expect(modele.serieFaiteAujourdhui)
        #expect(modele.derniereSerieAujourdhui?.portee == "jour")
    }
}

/// Premier appel, deuxième appel… : chacun attend qu'on ouvre sa vanne.
actor TelechargeurAVannes: TelechargeurPDF {
    private(set) var appels = 0
    private var attentes: [Int: CheckedContinuation<Void, Never>] = [:]
    private var ouvertes: Set<Int> = []

    func ouvrir(_ n: Int) {
        ouvertes.insert(n)
        attentes.removeValue(forKey: n)?.resume()
    }

    func telecharger(url: URL, etag: String?, titre: String) async throws -> ReponsePDF {
        appels += 1
        let n = appels
        if !ouvertes.contains(n) {
            await withCheckedContinuation { attentes[n] = $0 }
        }
        return .recu(TelechargeurPDFFactice.pdfMinimal("appel \(n)"), etag: nil, statut: 200)
    }
}

@MainActor
@Suite("PDFStore")
struct PDFStoreTests {
    let chemin = "seances/02-division-relatifs/fiche.pdf"

    @Test func telechargementValide() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let pdf = TelechargeurPDFFactice.pdfMinimal()
        let s = PDFStore(dossiers: tmp.dossiers, telechargeur: TelechargeurPDFFactice([.pdf(pdf, etag: "\"p1\"")]),
                         horloge: HorlogeFixe(jour: "2026-12-02"))
        s.telecharger(chemin, titre: "Division")
        #expect(s.etat(chemin) == .enCours)
        await s.attendre(chemin)
        let destination = tmp.dossiers.dossierPDF.appending(path: "seances/02-division-relatifs/fiche.pdf")
        #expect(s.etat(chemin) == .disponible(destination, taille: pdf.count))
        #expect(s.index[chemin]?.taille == pdf.count)
        #expect(s.index[chemin]?.etag == "\"p1\"")
        #expect(s.nombre == 1 && s.tailleTotale == pdf.count)
        #expect(try Data(contentsOf: destination) == pdf)
        let exclu = try destination.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        #expect(exclu == true)
        // L'index survit à un nouveau lancement.
        let relu = PDFStore(dossiers: tmp.dossiers, telechargeur: TelechargeurPDFFactice([]))
        #expect(relu.urlLocale(chemin) == destination)
        #expect(relu.tailleTotale == pdf.count)
    }

    @Test func contenuQuiNEstPasUnPDF() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = PDFStore(dossiers: tmp.dossiers,
                         telechargeur: TelechargeurPDFFactice([.pdf(Data("<html>404</html>".utf8), etag: nil)]))
        s.telecharger(chemin, titre: "Division")
        await s.attendre(chemin)
        #expect(s.etat(chemin) == .echec(PDFStore.messagePasUnPDF))
        #expect(s.nombre == 0)
    }

    @Test func statutHTTPEnErreur() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = PDFStore(dossiers: tmp.dossiers,
                         telechargeur: TelechargeurPDFFactice([.autre(TelechargeurPDFFactice.pdfMinimal(), statut: 404),
                                                               .erreur(URLError(.notConnectedToInternet))]))
        s.telecharger(chemin, titre: "Division")
        await s.attendre(chemin)
        #expect(s.etat(chemin) == .echec(PDFStore.messageEchec))
        s.telecharger(chemin, titre: "Division")
        await s.attendre(chemin)
        #expect(s.etat(chemin) == .echec(PDFStore.messageEchec))
    }

    /// Annuler puis relancer : l'ancienne tâche, en finissant après coup, n'efface pas la nouvelle
    /// (sinon un troisième toucher lancerait un téléchargement en double).
    @Test func annulerPuisRelancerSansDoublon() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let telechargeur = TelechargeurAVannes()
        let s = PDFStore(dossiers: tmp.dossiers, telechargeur: telechargeur)
        func attendreAppels(_ n: Int) async throws {
            for _ in 0..<200 {
                if await telechargeur.appels >= n { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(await telechargeur.appels == n)
        }
        s.telecharger(chemin, titre: "Division")
        try await attendreAppels(1)
        s.annuler(chemin)
        #expect(s.etat(chemin) == .absent)
        s.telecharger(chemin, titre: "Division")
        try await attendreAppels(2)
        await telechargeur.ouvrir(1)
        try await Task.sleep(for: .milliseconds(150))
        #expect(s.etat(chemin) == .enCours)
        s.telecharger(chemin, titre: "Division")
        try await Task.sleep(for: .milliseconds(50))
        #expect(await telechargeur.appels == 2)
        await telechargeur.ouvrir(2)
        await s.attendre(chemin)
        #expect(s.urlLocale(chemin) != nil)
        #expect(s.nombre == 1)
    }

    @Test func nomDuFichierPartage() throws {
        #expect(PDFPartage.nom(seance: 2, titre: "Division et nombres relatifs") == "Séance 02 – Division et nombres relatifs")
        #expect(PDFPartage.nom(seance: 12, titre: "Indices base 100") == "Séance 12 – Indices base 100")
        #expect(PDFPartage.nomDeFichier("Séance 02 – Division et nombres relatifs")
            == "Séance 02 – Division et nombres relatifs.pdf")
        #expect(PDFPartage.nomDeFichier("Fractions : 3/4") == "Fractions - 3-4.pdf")
        #expect(PDFPartage.nomDeFichier("  ") == "document.pdf")
        // La copie porte le nom parlant, le fichier d'origine reste en place.
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let source = tmp.dossiers.dossierPDF.appending(path: "fiche.pdf")
        try tmp.dossiers.creer(tmp.dossiers.dossierPDF, exclureDeLaSauvegarde: true)
        try TelechargeurPDFFactice.pdfMinimal().write(to: source)
        let copie = try PDFPartage(source: source, nom: "Séance 02 – Division").copieNommee()
        defer { try? FileManager.default.removeItem(at: copie.deletingLastPathComponent()) }
        #expect(copie.lastPathComponent == "Séance 02 – Division.pdf")
        #expect(try Data(contentsOf: copie) == Data(contentsOf: source))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func cheminInvalide() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = PDFStore(dossiers: tmp.dossiers, telechargeur: TelechargeurPDFFactice([]))
        s.telecharger("../secret.pdf", titre: "X")
        #expect(s.etat("../secret.pdf") == .echec(PDFStore.messageEchec))
    }

    @Test func suppressions() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let autre = "seances/01-positionnement/corrige.pdf"
        let s = PDFStore(dossiers: tmp.dossiers, telechargeur: TelechargeurPDFFactice([
            .pdf(TelechargeurPDFFactice.pdfMinimal("a"), etag: nil), .pdf(TelechargeurPDFFactice.pdfMinimal("b"), etag: nil),
        ]))
        s.telecharger(chemin, titre: "A")
        await s.attendre(chemin)
        s.telecharger(autre, titre: "B")
        await s.attendre(autre)
        #expect(s.nombre == 2)
        s.supprimer(chemin)
        #expect(s.etat(chemin) == .absent)
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierPDF(chemin: chemin)))
        #expect(s.nombre == 1)
        s.supprimerTout()
        #expect(s.nombre == 0 && s.tailleTotale == 0)
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierPDF(chemin: autre)))
        #expect(PDFStore(dossiers: tmp.dossiers, telechargeur: TelechargeurPDFFactice([])).nombre == 0)
    }

    @Test func rafraichissement304LaisseLeFichierIntact() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let pdf = TelechargeurPDFFactice.pdfMinimal("v1")
        let telechargeur = TelechargeurPDFFactice([.pdf(pdf, etag: "\"v1\""), .nonModifie,
                                                   .pdf(TelechargeurPDFFactice.pdfMinimal("v2"), etag: "\"v2\"")])
        let s = PDFStore(dossiers: tmp.dossiers, telechargeur: telechargeur)
        s.telecharger(chemin, titre: "A")
        await s.attendre(chemin)
        await s.rafraichirSiModifie(chemin, titre: "A")
        #expect(try Data(contentsOf: tmp.dossiers.fichierPDF(chemin: chemin)) == pdf)
        #expect(await telechargeur.etagsRecus == [nil, "\"v1\""])
        // Un 200 remplace le fichier.
        await s.rafraichirSiModifie(chemin, titre: "A")
        #expect(try Data(contentsOf: tmp.dossiers.fichierPDF(chemin: chemin)) == TelechargeurPDFFactice.pdfMinimal("v2"))
        #expect(s.index[chemin]?.etag == "\"v2\"")
    }

    @Test func pdfGenerePourLesTestsDInterface() async throws {
        let reponse = try await TelechargeurPDFLocal(delai: .zero)
            .telecharger(url: AdresseSite.base, etag: nil, titre: "Division et nombres relatifs")
        guard case .recu(let d, _, let statut) = reponse else {
            Issue.record("PDF attendu")
            return
        }
        #expect(statut == 200)
        #expect(PDFStore.estUnPDF(d))
    }
}

@Suite("Adresses du site")
struct AdresseSiteTests {
    @Test func cheminValide() {
        #expect(AdresseSite.url(pour: "seances/02-division-relatifs/fiche.pdf")?.absoluteString
            == "https://akdavid.github.io/cours-de-maths/seances/02-division-relatifs/fiche.pdf")
    }

    @Test(arguments: ["/abs", "../x", "a/../b", "https://autre.site/x", "a b", "", "a\\b", "é.pdf", "a?b=c", "a#b"])
    func cheminRefuse(_ chemin: String) {
        #expect(AdresseSite.url(pour: chemin) == nil)
    }

    @Test func urlDonnees() {
        #expect(AdresseSite.urlDonnees.absoluteString == "https://akdavid.github.io/cours-de-maths/app/donnees.json")
        #expect(AdresseSite.base.absoluteString == "https://akdavid.github.io/cours-de-maths/")
    }
}

@MainActor
@Suite("Rappel quotidien")
struct RappelServiceTests {
    struct Banc {
        let centre: CentreNotificationsFactice
        let reglages: ReglagesStore
        let service: RappelService
        /// Les UserDefaults des réglages, pour les relire comme au lancement suivant.
        let reglagesDefaults: UserDefaults
    }

    /// `jour`, `heure` et `minute` : l'instant de la planification, heure de Paris.
    private func banc(statut: StatutAutorisation = .inconnue, accorde: Bool = true, jour: String = "2026-12-02",
                      heure: Int = 12, minute: Int = 0, serieFaite: Bool = false,
                      calendrier: Calendar = D.calendrierParis) -> Banc {
        let centre = CentreNotificationsFactice(statut: statut, reponseDemande: accorde)
        let defaults = DefaultsTemporaires.neufs()
        let reglages = ReglagesStore(defaults: defaults)
        let service = RappelService(centre: centre, reglages: reglages,
                                    horloge: HorlogeFixe(jour: jour, heure: heure, minute: minute),
                                    calendrierLocal: calendrier) {
            ContexteRappel(serieFaiteAujourdhui: serieFaite, dateAnticipee: D.j("2027-06-21"))
        }
        return Banc(centre: centre, reglages: reglages, service: service, reglagesDefaults: defaults)
    }

    @Test func activationAvecStatutIndetermine() async {
        let b = banc()
        #expect(b.reglages.rappelMinutes == 19 * 60)
        let ok = await b.service.activer()
        #expect(ok)
        #expect(b.reglages.rappelActif)
        #expect(await b.centre.demandes == 1)
        let file = await b.centre.enAttenteTriees
        #expect(file.count == 60)
        #expect(file.first?.id == "rappel-2026-12-02")
        #expect(file.last?.id == "rappel-2027-01-30")
        #expect(file.allSatisfy { $0.composantes.hour == 19 && $0.composantes.minute == 0 })
        #expect(file.allSatisfy { $0.id.hasPrefix("rappel-") })
    }

    @Test func statutRefuse() async {
        let b = banc(statut: .refusee)
        #expect(await b.service.activerEnDetail() == .dejaRefusee)
        #expect(await b.centre.demandes == 0)
        #expect(!b.reglages.rappelActif)
        #expect(b.service.autorisation == .refusee)
        #expect(await b.centre.enAttenteTriees.isEmpty)
    }

    @Test func refusAuMomentDActiver() async {
        let b = banc(statut: .inconnue, accorde: false)
        #expect(await b.service.activerEnDetail() == .refuseeALaDemande)
        #expect(!b.reglages.rappelActif)
        #expect(await b.centre.enAttenteTriees.isEmpty)
    }

    @Test func serieTermineeAujourdhui() async {
        let b = banc(serieFaite: true)
        await b.service.activer()
        let ids = await b.centre.enAttenteTriees.map(\.id)
        #expect(ids.count == 59)
        #expect(!ids.contains("rappel-2026-12-02"))
        #expect(ids.first == "rappel-2026-12-03")
        #expect(ids.last == "rappel-2027-01-30")
    }

    @Test func heurePassee() async {
        let b = banc(heure: 20)
        await b.service.activer()
        let file = await b.centre.enAttenteTriees
        let ids = file.map(\.id)
        #expect(!ids.contains("rappel-2026-12-02"))
        #expect(ids.count == 59)
        // Ni calendrier ni fuseau : iOS lit les composantes dans le calendrier et le fuseau actuels de l'iPhone.
        #expect(file.allSatisfy { $0.composantes.calendar == nil && $0.composantes.timeZone == nil })
    }

    /// Après un changement de fuseau (voyage), le rappel sonne à 19 h à l'heure locale, pas à 19 h de Paris.
    @Test func rappelSuitLeFuseauDeLIPhone() async throws {
        let b = banc(heure: 12)
        await b.service.activer()
        let premier = try #require(await b.centre.enAttenteTriees.first?.composantes)
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let date = try #require(newYork.date(from: premier))
        #expect(date == D.j("2026-12-02").date(heure: 19, dans: newYork.timeZone))
    }

    /// Aux Antilles (UTC−4), 18 h 30 le 10 juin, c'est déjà 0 h 30 le 11 à Paris. Le rappel de 19 h du soir
    /// même n'est pas perdu : il sonne à 1 h du matin à Paris, et compte pour le 11 (jour de Paris).
    @Test func rappelAuxAntilles() async throws {
        var martinique = Calendar(identifier: .gregorian)
        martinique.timeZone = try #require(TimeZone(identifier: "America/Martinique"))
        let b = banc(jour: "2027-06-11", heure: 0, minute: 30, calendrier: martinique)
        await b.service.activer()
        let file = await b.centre.enAttenteTriees
        #expect(file.count == 60)
        let premier = try #require(file.first)
        #expect(premier.id == "rappel-2027-06-10")
        #expect(martinique.date(from: premier.composantes) == D.j("2027-06-10").date(heure: 19, dans: martinique.timeZone))
        // Le J−n est celui du jour de Paris où le rappel sonne (le 11 juin, 10 jours avant le 21).
        #expect(premier.corps == "Tes automatismes du jour t'attendent. J\u{2212}10 avant l'épreuve anticipée.")
        #expect(file.map(\.id) == (0..<60).map { "rappel-" + D.j("2027-06-10").ajoutant(jours: $0).description })
    }

    /// Même cas, série du jour faite à 18 h 30 (le 11 à Paris) : le rappel du soir même, qui compte pour
    /// le 11, est retiré ; celui du lendemain soir est gardé.
    @Test func rappelAuxAntillesSerieFaite() async throws {
        var martinique = Calendar(identifier: .gregorian)
        martinique.timeZone = try #require(TimeZone(identifier: "America/Martinique"))
        let b = banc(jour: "2027-06-11", heure: 0, minute: 30, serieFaite: true, calendrier: martinique)
        await b.service.activer()
        let file = await b.centre.enAttenteTriees
        #expect(file.count == 59)
        let premier = try #require(file.first)
        #expect(premier.id == "rappel-2027-06-11")
        #expect(martinique.date(from: premier.composantes) == D.j("2027-06-11").date(heure: 19, dans: martinique.timeZone))
        #expect(premier.corps == "Tes automatismes du jour t'attendent. J\u{2212}9 avant l'épreuve anticipée.")
    }

    /// Montréal (UTC−4 en été), rappel à 20 h, app ouverte à 19 h (1 h du matin à Paris) : le rappel de
    /// 20 h est gardé.
    @Test func rappelAMontreal() async throws {
        var montreal = Calendar(identifier: .gregorian)
        montreal.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
        let b = banc(jour: "2027-06-11", heure: 1, calendrier: montreal)
        b.reglages.rappelMinutes = 20 * 60
        await b.service.activer()
        let premier = try #require(await b.centre.enAttenteTriees.first)
        #expect(premier.id == "rappel-2027-06-10")
        #expect(montreal.date(from: premier.composantes) == D.j("2027-06-10").date(heure: 20, dans: montreal.timeZone))
    }

    /// iPhone en calendrier bouddhiste ou japonais : les dates restent grégoriennes, le rappel sonne.
    @Test(arguments: [Calendar.Identifier.buddhist, .japanese])
    func calendrierDeLIPhoneNonGregorien(_ identifiant: Calendar.Identifier) async throws {
        var calendrier = Calendar(identifier: identifiant)
        calendrier.timeZone = JourCalendaire.fuseauParis
        let avant = banc(heure: 12, calendrier: calendrier)
        await avant.service.activer()
        let file = await avant.centre.enAttenteTriees
        #expect(file.count == 60)
        #expect(file.first?.id == "rappel-2026-12-02")
        let premier = try #require(file.first?.composantes)
        #expect(premier.calendar == nil && premier.timeZone == nil)
        #expect(premier.hour == 19 && premier.minute == 0)
        // Les composantes sont dans le calendrier de l'iPhone (2569 bouddhiste, Reiwa 8) : iOS y lit
        // le 2 décembre 2026, 19 h, heure de Paris.
        if identifiant == .buddhist { #expect(premier.year == 2569) }
        if identifiant == .japanese { #expect(premier.year == 8) }
        #expect(premier.month == 12 && premier.day == 2)
        let date = try #require(calendrier.date(from: premier))
        #expect(date == D.paris("2026-12-02", 19))

        let apres = banc(heure: 20, calendrier: calendrier)
        await apres.service.activer()
        #expect(await apres.centre.enAttenteTriees.first?.id == "rappel-2026-12-03")
    }

    /// Chaque rappel planifié sonne bien, à 19 h (heure de Paris) le jour de son identifiant, quel que soit
    /// le calendrier de l'iPhone. En calendrier islamique, Foundation ne retrouve pas les jours des mois 11
    /// et 12 de 1448 (avril à juin 2027) depuis un mois antérieur : ces jours-là passent en composantes
    /// grégoriennes, avec leur calendrier.
    @Test(arguments: [Calendar.Identifier.gregorian, .buddhist, .japanese, .islamic, .islamicCivil,
                      .islamicTabular, .islamicUmmAlQura, .hebrew, .persian, .chinese, .indian, .coptic],
          ["2026-12-02", "2027-03-20", "2027-04-10"])
    func chaqueRappelSonne(_ identifiant: Calendar.Identifier, _ jour: String) async throws {
        var calendrier = Calendar(identifier: identifiant)
        calendrier.timeZone = JourCalendaire.fuseauParis
        let b = banc(jour: jour, heure: 12, calendrier: calendrier)
        await b.service.activer()
        let maintenant = D.paris(jour, 12)
        let file = await b.centre.enAttenteTriees
        #expect(file.count == 60)
        for demande in file {
            let jourRappel = String(demande.id.dropFirst(RappelService.prefixe.count))
            let lecture = demande.composantes.calendar ?? calendrier
            let sonnerie = lecture.nextDate(after: maintenant, matching: demande.composantes, matchingPolicy: .nextTime)
            #expect(sonnerie == D.paris(jourRappel, 19), "\(identifiant) \(demande.id)")
        }
        // Le repli grégorien ne sert qu'aux jours que le calendrier de l'iPhone ne retrouve pas.
        let replis = file.filter { $0.composantes.calendar != nil }
        if identifiant == .islamic && jour != "2026-12-02" {
            #expect(!replis.isEmpty)
            #expect(replis.allSatisfy { $0.composantes.calendar?.identifier == .gregorian })
            #expect(file.contains { $0.composantes.calendar == nil })
        }
        if identifiant == .gregorian || identifiant == .buddhist || identifiant == .japanese {
            #expect(replis.isEmpty)
        }
    }

    /// Série du jour enregistrée à titre provisoire (l'app quitte le premier plan) : un seul retrait,
    /// celui du rappel d'aujourd'hui ; aucun autre rappel n'est retiré ni réajouté.
    @Test func retraitDuSeulRappelDuJour() async {
        let b = banc(serieFaite: true)
        // Planifiés avant que la série soit faite : on les ajoute à la main, les 60.
        let sansSerie = banc()
        for d in sansSerie.service.demandes() { try? await b.centre.ajouter(d) }
        #expect(await b.centre.enAttenteTriees.count == 60)
        let ajoutsAvant = await b.centre.ajouts
        await b.service.retirerRappelDuJour()
        let ids = await b.centre.enAttenteTriees.map(\.id)
        #expect(ids.count == 59)
        #expect(!ids.contains("rappel-2026-12-02"))
        #expect(await b.centre.ajouts == ajoutsAvant)
        #expect(await b.centre.appelsRetirer == 1)
        // Appelé de nouveau : rien ne change.
        await b.service.retirerRappelDuJour()
        #expect(await b.centre.enAttenteTriees.count == 59)
    }

    /// Une série « notion » ne retire pas le rappel du jour.
    @Test func retraitSansSerieDuJour() async {
        let b = banc(serieFaite: false)
        for d in b.service.demandes() { try? await b.centre.ajouter(d) }
        await b.service.retirerRappelDuJour()
        #expect(await b.centre.enAttenteTriees.count == 60)
        #expect(await b.centre.appelsRetirer == 0)
    }

    /// Réglages restaurés sur un nouvel iPhone : rappel activé, permission jamais demandée ici.
    @Test func rappelActifSansAutorisationSurUnNouvelIPhone() async {
        let b = banc(statut: .inconnue)
        b.reglages.rappelActif = true
        await b.service.replanifier()
        // Rien ne peut sonner : l'interrupteur est éteint et l'élève est prévenu, sans fenêtre système imposée.
        #expect(!b.reglages.rappelActif)
        #expect(b.service.rappelSuspendu)
        #expect(await b.centre.demandes == 0)
        #expect(await b.centre.enAttenteTriees.isEmpty)
        // L'avertissement survit à un relancement.
        #expect(ReglagesStore(defaults: b.reglagesDefaults).rappelSuspendu)
        // « Activer » demande la permission, planifie et retire l'avertissement.
        #expect(await b.service.activer())
        #expect(await b.centre.demandes == 1)
        #expect(!b.service.rappelSuspendu)
        #expect(await b.centre.enAttenteTriees.count == 60)
    }

    @Test func plusTardRetireLAvertissement() async {
        let b = banc(statut: .inconnue)
        b.reglages.rappelActif = true
        await b.service.replanifier()
        #expect(b.service.rappelSuspendu)
        b.service.oublierSuspension()
        #expect(!b.service.rappelSuspendu)
        #expect(!b.reglages.rappelActif)
    }

    @Test func changementDHeure() async {
        let b = banc(heure: 6)
        await b.service.activer()
        #expect(await b.centre.enAttenteTriees.allSatisfy { $0.composantes.hour == 19 })
        b.reglages.rappelMinutes = 7 * 60 + 30
        await b.service.replanifier()
        let file = await b.centre.enAttenteTriees
        #expect(file.count == 60)
        #expect(file.allSatisfy { $0.composantes.hour == 7 && $0.composantes.minute == 30 })
    }

    @Test func changementDHeureDiffere() async throws {
        let b = banc(heure: 6)
        await b.service.activer()
        b.reglages.definirHeure(D.paris("2026-12-02", 8, 15), calendrier: D.calendrierParis)
        b.service.replanifierDiffere()
        b.reglages.definirHeure(D.paris("2026-12-02", 7, 30), calendrier: D.calendrierParis)
        b.service.replanifierDiffere()
        try await Task.sleep(for: .milliseconds(900))
        let file = await b.centre.enAttenteTriees
        #expect(file.count == 60)
        #expect(file.allSatisfy { $0.composantes.hour == 7 && $0.composantes.minute == 30 })
    }

    @Test func desactivation() async {
        let b = banc()
        await b.service.activer()
        await b.service.desactiver()
        #expect(!b.reglages.rappelActif)
        #expect(await b.centre.enAttenteTriees.isEmpty)
    }

    @Test func autorisationRetireeDansLesReglages() async {
        let b = banc()
        await b.service.activer()
        await b.centre.regler(statut: .refusee)
        await b.service.replanifier()
        #expect(b.service.autorisation == .refusee)
        #expect(b.reglages.rappelActif)
        #expect(await b.centre.enAttenteTriees.isEmpty)
    }

    @Test func corpsAvecJMoinsN() async {
        let b = banc()
        await b.service.activer()
        let file = await b.centre.enAttenteTriees
        #expect(file.first?.titre == "Automatismes du jour")
        #expect(file.first?.corps == "Tes automatismes du jour t'attendent. J\u{2212}201 avant l'épreuve anticipée.")
        #expect(file[file.count - 2].corps == "Tes automatismes du jour t'attendent. J\u{2212}143 avant l'épreuve anticipée.")
        // Le dernier rappel planifié invite à ouvrir l'app pour prolonger les rappels.
        #expect(file.last?.corps == RappelService.corpsDernier)
        #expect(file.filter { $0.corps == RappelService.corpsDernier }.count == 1)
        #expect(RappelService.corps(jour: D.j("2027-06-21"), anticipee: D.j("2027-06-21"))
            == "Tes automatismes du jour t'attendent.")
        #expect(RappelService.corps(jour: D.j("2027-06-20"), anticipee: D.j("2027-06-21"))
            == "Tes automatismes du jour t'attendent. J\u{2212}1 avant l'épreuve anticipée.")
        #expect(RappelService.corps(jour: D.j("2027-06-20"), anticipee: nil) == "Tes automatismes du jour t'attendent.")
        #expect(!file.contains { $0.corps.contains("10 questions") })
    }

    @Test func userInfoSerieDuJour() async {
        let b = banc()
        await b.service.activer()
        #expect(await b.centre.enAttenteTriees.allSatisfy { $0.userInfo == ["action": "serie-du-jour"] })
    }

    @Test func autresNotificationsNonTouchees() async throws {
        let b = banc()
        let autre = DemandeRappel(id: "autre-1", titre: "x", corps: "y", composantes: DateComponents(), userInfo: [:])
        try await b.centre.ajouter(autre)
        await b.service.activer()
        await b.service.desactiver()
        #expect(await b.centre.enAttenteTriees.map(\.id) == ["autre-1"])
    }
}

@MainActor
@Suite("Carte du rappel")
struct CarteRappelTests {
    private func modele(_ tmp: DossierTemporaire, centre: CentreNotificationsFactice) -> ModeleApp {
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02", heure: 6), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: centre,
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true, calendrierLocal: D.calendrierParis)
        return ModeleApp(config: ConfigurationLancement(), dependances: dependances)
    }

    /// « Activer » sur la carte garde l'heure choisie plus tôt dans les Réglages.
    @Test func activerGardeLHeureChoisie() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice(statut: .inconnue, reponseDemande: true)
        let m = modele(tmp, centre: centre)
        m.progres.terminerSerie(resume("2026-12-01"))
        m.reglages.rappelMinutes = 7 * 60 + 45
        #expect(m.afficherCarteRappel)
        #expect(await m.activerRappelDepuisCarte() == .active)
        #expect(m.reglages.rappelActif)
        #expect(m.reglages.rappelMinutes == 7 * 60 + 45)
        let file = await centre.enAttenteTriees
        #expect(file.count == 60)
        #expect(file.first?.id == "rappel-2026-12-02")
        #expect(file.allSatisfy { $0.composantes.hour == 7 && $0.composantes.minute == 45 })
        #expect(!m.afficherCarteRappel)
    }

    /// Notifications refusées auparavant : la carte le dit (alerte vers les Réglages de l'iPhone).
    @Test func refusAnterieur() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let centre = CentreNotificationsFactice(statut: .refusee)
        let m = modele(tmp, centre: centre)
        #expect(await m.activerRappelDepuisCarte() == .dejaRefusee)
        #expect(!m.reglages.rappelActif)
        #expect(await centre.enAttenteTriees.isEmpty)
    }

    @Test func plusTard() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = modele(tmp, centre: CentreNotificationsFactice())
        m.progres.terminerSerie(resume("2026-12-01"))
        m.reglages.rappelSuspendu = true
        #expect(m.afficherCarteRappel)
        m.masquerCarteRappel()
        #expect(m.reglages.carteRappelMasquee)
        #expect(!m.rappel.rappelSuspendu)
        #expect(!m.afficherCarteRappel)
    }
}

@MainActor
@Suite("Ouverture depuis une notification")
struct OuvertureNotificationTests {
    private func modele(_ tmp: DossierTemporaire) -> ModeleApp {
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02", heure: 19), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: CentreNotificationsFactice(),
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true)
        return ModeleApp(config: ConfigurationLancement(), dependances: dependances)
    }

    @Test func sansFeuilleLaSerieSOuvreTouteDeSuite() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = modele(tmp)
        m.routeur.onglet = .calendrier
        m.ouvrirSerieDuJourDepuisNotification()
        #expect(m.routeur.onglet == .aujourdhui)
        #expect(m.routeur.serieEnCours?.portee == "jour")
    }

    /// Réglages ouverts : la feuille se ferme d'abord, la série n'est présentée qu'à la fin de la fermeture.
    @Test func feuilleReglagesFermeeAvantLaSerie() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = modele(tmp)
        m.routeur.reglagesAffiches = true
        m.ouvrirSerieDuJourDepuisNotification()
        #expect(!m.routeur.reglagesAffiches)
        #expect(m.routeur.serieEnCours == nil)
        #expect(m.routeur.serieDuJourApresReglages)
        // onDismiss de la feuille.
        m.reglagesFermes()
        #expect(m.routeur.serieEnCours?.portee == "jour")
        #expect(!m.routeur.serieDuJourApresReglages)
        // Une fermeture ordinaire des Réglages n'ouvre rien.
        m.routeur.fermerSerie()
        m.reglagesFermes()
        #expect(m.routeur.serieEnCours == nil)
    }

    @Test func serieDejaOuverteGardee() {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let m = modele(tmp)
        m.lancerSerie(notion: "relatifs")
        let enCours = m.routeur.serieEnCours
        #expect(enCours != nil)
        m.ouvrirSerieDuJourDepuisNotification()
        #expect(m.routeur.serieEnCours === enCours)
    }
}

@MainActor
@Suite("Horloge de l'app")
struct HorlogeAppTests {
    /// L'horloge détruite annule sa tâche de minuit et retire son observateur.
    @Test func liberationALaDestruction() {
        let centre = CentreNotificationsEspion()
        var horloge: HorlogeApp? = HorlogeApp(source: HorlogeFixe(jour: "2026-12-02", heure: 23, minute: 59),
                                              centreNotifications: centre)
        weak let faible = horloge
        let tache = horloge?.tacheMinuit
        #expect(tache?.isCancelled == false)
        #expect(centre.ajoutes.count == 1)
        #expect(centre.retires.isEmpty)
        horloge = nil
        #expect(faible == nil)
        #expect(tache?.isCancelled == true)
        // L'observateur NSCalendarDayChanged est retiré du centre où il avait été ajouté.
        #expect(centre.retires == centre.ajoutes)
    }
}

@MainActor
@Suite("Série de démonstration")
struct SerieDemoTests {
    /// --serie-demo : la série du jour est exactement `questionsDemo`, quelle que soit la graine
    /// (celle des tests d'interface ou celle du jour) et le jour simulé.
    @Test(arguments: [nil, 42, 7] as [UInt64?])
    func serieDemoIndependanteDuTirage(_ graine: UInt64?) {
        for jour in ["2026-11-30", "2027-03-10"] {
            let tmp = DossierTemporaire()
            defer { tmp.supprimer() }
            let dependances = Dependances(
                horloge: HorlogeFixe(jour: jour), dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(),
                telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: CentreNotificationsFactice(),
                userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: graine, serieDemo: true,
                ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true)
            let m = ModeleApp(config: ConfigurationLancement(), dependances: dependances)
            #expect(m.composerSerieDuJour().map(\.id) == ConfigurationLancement.questionsDemo, "\(jour), graine \(String(describing: graine))")
        }
    }

    /// Les réponses que le test d'interface donne aux questions de démonstration.
    @Test func reponsesDuTestDInterface() throws {
        let contenu = FabriqueContenu.contenuInstantane
        func q(_ id: String) throws -> Question { try #require(contenu.automatismes.first { $0.id == id }) }
        // Juste au pavé.
        for (id, saisie) in [("relatifs-03", "30"), ("fractions-02", "5/7"), ("division-06", "2,5"),
                             ("puissances-10-06", "2400000"), ("equations-13", "\u{2212}2/3")] {
            let question = try q(id)
            #expect(Normaliseur.estJuste(saisie: saisie, question: question) == .success(true), "\(id)")
        }
        // Faux connu, et juste sous une autre forme.
        let pourcentage = try q("pourcentages-02")
        #expect(Normaliseur.estJuste(saisie: "25", question: pourcentage) == .success(false))
        let duree = try q("durees-02")
        #expect(Normaliseur.estJuste(saisie: "1/4", question: duree) == .success(true))
        #expect(FormatReponse.formeDifferente(saisie: "1/4", reponse: duree.reponse))
        // Qcm : la bonne réponse, lue par VoiceOver comme le test la cherche.
        for (id, libelle) in [("calcul-litteral-04", "4x moins 12"), ("relatifs-05", "moins 8"), ("calcul-base-05", "2,9")] {
            let question = try q(id)
            #expect(question.type == .qcm)
            #expect(LecteurMaths.texteOral(question.reponse) == libelle, "\(id)")
        }
    }
}

@Suite("Lancement avec une date simulée")
struct DateSimuleeTests {
    /// --date-simulee sans --ui-tests (depuis Xcode, même sur le vrai iPhone) : ni la vraie progression,
    /// ni les vrais réglages, ni les vrais rappels ne sont touchés.
    @Test func dateSimuleeIsolee() throws {
        let config = ConfigurationLancement(dateSimulee: D.j("2027-03-10"))
        #expect(!config.modeTest)
        let d = Dependances.pour(config)
        let reels = Dossiers.applicationSupport()
        #expect(d.dossiers.racine != reels.racine)
        #expect(d.dossiers.racine.lastPathComponent.hasPrefix("date-simulee-"))
        #expect(d.centreNotifications is CentreNotificationsInactif)
        #expect(d.userDefaults !== UserDefaults.standard)
        #expect(JourCalendaire(date: d.horloge.maintenant) == D.j("2027-03-10"))
        // Les réglages à part repartent de zéro à chaque lancement.
        d.userDefaults.set(true, forKey: "essai")
        #expect(Dependances.pour(config).userDefaults.object(forKey: "essai") == nil)
    }

    /// Sans date simulée : la vraie progression et les vraies notifications.
    @Test func lancementOrdinaire() {
        let d = Dependances.pour(ConfigurationLancement())
        #expect(d.dossiers.racine == Dossiers.applicationSupport().racine)
        #expect(d.centreNotifications is CentreNotificationsSysteme)
        #expect(d.userDefaults === UserDefaults.standard)
    }
}
