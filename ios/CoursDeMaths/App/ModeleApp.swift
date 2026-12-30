import Foundation
import Observation

/// Façade des stores : les valeurs dérivées (notions disponibles, aperçu de la série, série de jours)
/// sont calculées ici à partir des fonctions pures, sans rien dupliquer dans l'état.
@MainActor
@Observable
final class ModeleApp {
    @ObservationIgnored let config: ConfigurationLancement
    @ObservationIgnored let dependances: Dependances
    let contenu: ContentStore
    let progres: ProgressStore
    let reglages: ReglagesStore
    let pdf: PDFStore
    let connectivite: Connectivite
    let rappel: RappelService
    let horloge: HorlogeApp
    let routeur: Routeur
    let prof: EspaceProf

    init(config: ConfigurationLancement, dependances: Dependances) {
        self.config = config
        self.dependances = dependances
        let horloge = HorlogeApp(source: dependances.horloge)
        let contenu = ContentStore(dossiers: dependances.dossiers, chargeur: dependances.chargeur,
                                   horloge: dependances.horloge, ignorerCache: dependances.ignorerCache,
                                   instantane: config.instantane)
        let progres = ProgressStore(dossiers: dependances.dossiers)
        let reglages = ReglagesStore(defaults: dependances.userDefaults)
        if dependances.toutDebloquerForce { reglages.toutDebloquer = true }
        self.horloge = horloge
        self.contenu = contenu
        self.progres = progres
        self.reglages = reglages
        pdf = PDFStore(dossiers: dependances.dossiers, telechargeur: dependances.telechargeurPDF,
                       horloge: dependances.horloge)
        connectivite = Connectivite(forcee: dependances.connectiviteForcee)
        rappel = RappelService(centre: dependances.centreNotifications, reglages: reglages, horloge: dependances.horloge,
                               calendrierLocal: dependances.calendrierLocal)
        routeur = Routeur()
        prof = EspaceProf(coffre: dependances.coffre, chargeur: dependances.chargeurProf ?? dependances.chargeur,
                          dossiers: dependances.dossiers, horloge: dependances.horloge)
        rappel.contexte = { [weak self] in
            guard let self else { return ContexteRappel(serieFaiteAujourdhui: false, dateAnticipee: nil) }
            return ContexteRappel(serieFaiteAujourdhui: self.serieFaiteAujourdhui,
                                  dateAnticipee: self.epreuveAnticipee?.date,
                                  consignesRestantes: self.consignesRestantes)
        }
    }

    // MARK: Dérivés

    var aujourdhui: JourCalendaire { horloge.aujourdhui }
    var index: IndexContenu { contenu.index }
    var calendrier: CalendrierParcours { contenu.index.calendrier }

    var epreuveAnticipee: Epreuve? {
        contenu.contenu.epreuves.first { $0.id == "anticipee" }
            ?? contenu.contenu.epreuves.filter(\.dateConfirmee).max { $0.date < $1.date }
    }

    var notionsDisponibles: Set<String> {
        Deblocage.notionsDisponibles(contenu: contenu.contenu, aujourdhui: aujourdhui,
                                     toutDebloquer: reglages.toutDebloquer)
    }

    func estDisponible(_ notion: Notion) -> Bool {
        Deblocage.estDisponible(notion: notion, contenu: contenu.contenu, aujourdhui: aujourdhui,
                                toutDebloquer: reglages.toutDebloquer)
    }

    /// Notions disponibles, dans l'ordre des séances.
    var notionsDebloquees: [Notion] {
        let dispo = notionsDisponibles
        return index.notionsOrdonnees.filter { dispo.contains($0.id) }
    }

    /// Notions verrouillées, dans l'ordre des séances.
    var notionsVerrouillees: [Notion] {
        let dispo = notionsDisponibles
        return index.notionsOrdonnees.filter { !dispo.contains($0.id) }
    }

    var candidatsDuJour: [Question] {
        let dispo = notionsDisponibles
        return contenu.contenu.automatismes.filter { dispo.contains($0.notion) }
    }

    /// Notions de la plus récente à la plus ancienne.
    var ordreNotionsRecentes: [String] {
        index.notionsOrdonnees.enumerated()
            .sorted { ($0.element.seance, -$0.offset) > ($1.element.seance, -$1.offset) }
            .map(\.element.id)
    }

    /// Toutes les séries terminées aujourd'hui, ciblées comprises (graine du tirage).
    var seriesAujourdhui: [ResumeSerie] { progres.series(du: aujourdhui) }
    /// Les séries « Automatismes du jour » terminées aujourd'hui, ou arrêtées après assez de réponses
    /// (partielles). Une série « S'entraîner sur cette notion » ne compte pas : elle ne marque pas les
    /// automatismes comme faits et n'annule pas le rappel. Elle compte en revanche pour la série de jours
    /// (joursActifs).
    var seriesDuJourAujourdhui: [ResumeSerie] { seriesAujourdhui.filter { $0.portee == "jour" } }
    var serieFaiteAujourdhui: Bool { !seriesDuJourAujourdhui.isEmpty }
    var derniereSerieAujourdhui: ResumeSerie? { seriesDuJourAujourdhui.last }

    var serieActuelle: Int { SerieDeJours.actuelle(joursActifs: progres.joursActifs, aujourdhui: aujourdhui) }
    var record: Int { SerieDeJours.record(joursActifs: progres.joursActifs) }

    func graine(pour portee: String) -> UInt64 {
        if let g = dependances.graine { return g }
        var h: UInt64 = UInt64(aujourdhui.aaaammjj) ^ UInt64(seriesAujourdhui.count)
        if portee != "jour" {
            for octet in portee.utf8 { h = (h &* 31) &+ UInt64(octet) }
        }
        return h
    }

    func composer(candidats: [Question], portee: String, prioritaires: [String] = []) -> [ElementSerie] {
        var generateur = GenerateurAleatoire(graine: graine(pour: portee))
        return ComposeurSerie.composer(candidats: candidats, etats: progres.etats, aujourdhui: aujourdhui,
                                       ordreNotions: ordreNotionsRecentes, generateur: &generateur,
                                       prioritaires: prioritaires)
    }

    func composerSerieDuJour() -> [ElementSerie] {
        let demo = dependances.serieDemo && seriesAujourdhui.isEmpty
        return composer(candidats: candidatsDuJour, portee: "jour",
                        prioritaires: demo ? ConfigurationLancement.questionsDemo : [])
    }

    func composerSerie(notion id: String) -> [ElementSerie] {
        composer(candidats: index.questions(notion: id), portee: "notion:\(id)")
    }

    /// Même graine que la série réellement lancée : l'aperçu est identique.
    var apercuDuJour: ApercuSerie { ApercuSerie(elements: composerSerieDuJour()) }

    func repartition(notion id: String) -> RepartitionMaitrise {
        Maitrise.repartition(questions: index.questions(notion: id), etats: progres.etats)
    }

    /// Répartition sur toutes les questions disponibles.
    var repartitionGlobale: RepartitionMaitrise {
        Maitrise.repartition(questions: candidatsDuJour, etats: progres.etats)
    }

    var encouragement: String {
        let jours = progres.joursActifs
        let ctx = ContexteEncouragement(aujourdhui: aujourdhui,
                                        epreuves: contenu.contenu.epreuves,
                                        serieTermineeAujourdhui: serieFaiteAujourdhui,
                                        serieActuelle: serieActuelle,
                                        dernierJourActif: jours.max())
        return Encouragements.phrase(contexte: ctx)
    }

    /// Carte « Un rappel chaque jour ? ». Toujours affichée si le rappel a été suspendu faute
    /// d'autorisation sur cet iPhone (réglages restaurés) : c'est là que l'élève le réactive.
    var afficherCarteRappel: Bool {
        guard !reglages.rappelActif else { return false }
        return rappel.rappelSuspendu || (!reglages.carteRappelMasquee && !progres.progression.series.isEmpty)
    }

    func seance(_ numero: Int) -> Seance? { index.seanceParNumero[numero] }

    func bloc(_ id: String?) -> Bloc? { id.flatMap { index.blocParId[$0] } }

    // MARK: Consignes du prof

    var consignes: [Consigne] { contenu.contenu.suivi?.aFaire ?? [] }

    func estFaite(_ consigne: Consigne) -> Bool { reglages.consignesFaites.contains(consigne.texte) }

    var consignesRestantes: Int { consignes.filter { !estFaite($0) }.count }

    /// Coche ou décoche une consigne. Rien n'est envoyé : l'élève le dit au prof avec `messageProf`, s'il veut.
    func basculer(_ consigne: Consigne) {
        if reglages.consignesFaites.remove(consigne.texte) == nil { reglages.consignesFaites.insert(consigne.texte) }
        rappel.replanifierDiffere()
    }

    /// Oublie les coches des consignes que le prof a retirées : la même consigne, redonnée plus tard,
    /// est de nouveau à faire.
    func oublierConsignesRetirees() {
        guard contenu.contenu.suivi != nil else { return }
        let restent = reglages.consignesFaites.intersection(consignes.map(\.texte))
        if restent != reglages.consignesFaites { reglages.consignesFaites = restent }
    }

    var messageProf: String { MessageProf.texte(consignes: consignes.map(\.texte), faites: reglages.consignesFaites) }

    /// L'app est à l'écran : ses consignes sont vues, elles ne feront pas l'objet d'une notification.
    func marquerConsignesVues() async {
        guard contenu.contenu.suivi != nil else { return }
        let textes = Set(consignes.map(\.texte))
        guard textes != reglages.consignesVues else { return }
        reglages.consignesVues = textes
        await rappel.oublierAnnonce()
    }

    /// Réveil par iOS, app fermée : cherche de nouvelles consignes et les annonce (voir `ActualisationFond`).
    func verifierEnArrierePlan() async {
        let avant = consignes
        await mettreAJourContenu(raison: .arrierePlan)
        let connues = reglages.consignesVues.union(reglages.consignesFaites)
        let nouvelles = consignes.map(\.texte).filter { !connues.contains($0) }
        if await rappel.annoncerConsignes(nouvelles) { reglages.consignesVues.formUnion(nouvelles) }
        // Le rappel du soir compte les consignes qui restent.
        if consignes != avant { await rappel.replanifier() }
    }

    // MARK: Actions

    func lancerSerieDuJour() {
        horloge.rafraichir()
        let elements = composerSerieDuJour()
        presenter(elements, portee: "jour")
    }

    func lancerSerie(notion id: String) {
        horloge.rafraichir()
        presenter(composerSerie(notion: id), portee: "notion:\(id)")
    }

    /// « Encore une série » : de nouvelles questions de même portée.
    func encoreUneSerie(_ serie: SerieEnCours) -> [ElementSerie] {
        if let id = serie.notionCiblee { return composerSerie(notion: id) }
        return composerSerieDuJour()
    }

    private func presenter(_ elements: [ElementSerie], portee: String) {
        guard !elements.isEmpty else { return }
        routeur.serieEnCours = SerieEnCours(elements: elements, portee: portee, progres: progres, horloge: horloge) {
            [weak self] _, nature in
            guard let self else { return }
            switch nature {
            // L'app quitte le premier plan et peut être fermée d'un instant à l'autre : un seul retrait,
            // celui du rappel du jour, plutôt que la replanification complète (retrait des 60 rappels
            // puis 60 ajouts), qui laisserait l'élève sans rappel si elle était interrompue.
            case .provisoire: Task { await self.rappel.retirerRappelDuJour() }
            case .definitif: Task { await self.rappel.replanifier() }
            }
        }
    }

    /// Ouvert depuis une notification. Si la feuille Réglages est ouverte, la série n'est présentée
    /// qu'une fois la feuille fermée (`reglagesFermes()`) : fermer l'une et présenter l'autre dans la
    /// même passe peut être ignoré par SwiftUI.
    func ouvrirSerieDuJourDepuisNotification() {
        routeur.onglet = .aujourdhui
        guard routeur.serieEnCours == nil else { return }
        if routeur.reglagesAffiches {
            routeur.serieDuJourApresReglages = true
            routeur.reglagesAffiches = false
        } else {
            lancerSerieDuJour()
        }
    }

    /// Ouvert depuis l'annonce d'une nouvelle consigne : elles sont en haut de cet onglet.
    func ouvrirConsignesDepuisNotification() {
        routeur.reglagesAffiches = false
        routeur.onglet = .aujourdhui
    }

    /// `onDismiss` de la feuille Réglages : présente la série du jour demandée pendant qu'elle était ouverte.
    func reglagesFermes() {
        guard routeur.serieDuJourApresReglages else { return }
        routeur.serieDuJourApresReglages = false
        if routeur.serieEnCours == nil { lancerSerieDuJour() }
    }

    func mettreAJourContenu(raison: ContentStore.Raison) async {
        guard dependances.reseauAutorise || config.horsConnexion else { return }
        await contenu.mettreAJour(raison: raison)
        oublierConsignesRetirees()
    }

    /// `.task` de la racine.
    func demarrer() async {
        await rappel.lireAutorisation()
        if !config.modeTest {
            await mettreAJourContenu(raison: .lancement)
        }
        await rappel.replanifier()
    }

    /// Passage de scenePhase à `.active`.
    func passerAuPremierPlan() async {
        horloge.rafraichir()
        routeur.serieEnCours?.reprendre()
        if !config.modeTest, contenu.doitVerifier(maintenant: horloge.maintenant) {
            await mettreAJourContenu(raison: .premierPlan)
        }
        await rappel.lireAutorisation()
        await rappel.replanifier()
        await rappel.retirerLivrees()
    }

    /// Passage de scenePhase à `.inactive` (sélecteur d'apps, centre de contrôle) ou à `.background` :
    /// iOS peut ensuite fermer l'app sans prévenir. Une série en cours avec assez de réponses aujourd'hui
    /// est enregistrée comme partielle (le même résumé, remplacé à chaque fois : elle ne compte qu'une fois),
    /// et une sauvegarde de la progression qui avait échoué est retentée.
    func quitterLePremierPlan() {
        routeur.serieEnCours?.enregistrerSiInterrompue()
        progres.reessayerSauvegarde()
    }

    /// « Activer » sur la carte du rappel (Aujourd'hui, premier bilan). L'heure n'est pas touchée :
    /// 19 h par défaut, ou celle déjà choisie dans les Réglages.
    func activerRappelDepuisCarte() async -> RappelService.ResultatActivation {
        await rappel.activerEnDetail()
    }

    /// « Plus tard » sur la carte du rappel : elle n'est plus proposée, et l'avertissement du rappel suspendu est retiré.
    func masquerCarteRappel() {
        reglages.carteRappelMasquee = true
        rappel.oublierSuspension()
    }

    func reinitialiserProgression() async {
        progres.reinitialiser()
        reglages.consignesFaites = []
        await rappel.replanifier()
    }
}
