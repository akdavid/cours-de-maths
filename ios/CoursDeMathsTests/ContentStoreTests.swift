import Foundation
import Testing
@testable import CoursDeMaths

@MainActor
private func store(_ tmp: DossierTemporaire, _ chargeur: any ChargeurDistant, ignorerCache: Bool = false) -> ContentStore {
    ContentStore(dossiers: tmp.dossiers, chargeur: chargeur, horloge: HorlogeFixe(jour: "2026-12-05", heure: 20),
                 ignorerCache: ignorerCache)
}

private extension ContentStore.EtatMiseAJour {
    var estAJour: Bool { if case .aJour = self { true } else { false } }
    var estHorsConnexion: Bool { if case .horsConnexion = self { true } else { false } }
    func estEchec(_ m: ContentStore.MessageEchec) -> Bool {
        if case .echec(let x, _) = self { x == m } else { false }
    }
}

@MainActor
@Suite("ContentStore : cache et mise à jour")
struct ContentStoreTests {
    @Test func premierLancementSansCache() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let chargeur = ChargeurFactice()
        let s = store(tmp, chargeur)
        #expect(s.source == .embarque)
        #expect(s.contenu.misAJour == D.j("2026-11-29"))
        #expect(s.contenu.seances.count == 26)
        #expect(s.etatMiseAJour == .inactif)
        #expect(await chargeur.appels == 0)
    }

    @Test func reponse200ValideEcritLeCache() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let distant = FabriqueContenu.distant()
        let chargeur = ChargeurFactice([.ok(distant, etag: "\"v2\"")])
        let s = store(tmp, chargeur)
        await s.mettreAJour(raison: .lancement)

        #expect(s.source == .reseau)
        #expect(s.etatMiseAJour.estAJour)
        #expect(s.contenu.misAJour == D.j("2026-12-05"))
        #expect(s.derniereVerification != nil)
        #expect(s.dernierDiff == DiffContenu(nouvellesQuestions: 1, nouvellesFiches: 1))
        #expect(s.dernierDiff?.message == "Nouveau contenu\u{00A0}: 1 question et 1 fiche en plus.")
        #expect(try Data(contentsOf: tmp.dossiers.fichierContenu) == distant)
        let meta = try ContentStore.decodeurMeta().decode(MetaCache.self, from: Data(contentsOf: tmp.dossiers.fichierMeta))
        #expect(meta.etag == "\"v2\"")
        #expect(meta.misAJour == D.j("2026-12-05"))
        let requete = await chargeur.derniereRequete
        #expect(requete?.url == AdresseSite.urlDonnees)
        #expect(requete?.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(requete?.value(forHTTPHeaderField: "If-None-Match") == nil)
        let exclu = try tmp.dossiers.fichierContenu.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        #expect(exclu == true)
    }

    @Test func relanceHorsLigneSurLeCache() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let premier = store(tmp, ChargeurFactice([.ok(FabriqueContenu.distant(), etag: "\"v2\"")]))
        await premier.mettreAJour(raison: .lancement)

        let second = store(tmp, ChargeurHorsLigne())
        #expect(second.source == .cache)
        #expect(second.contenu.misAJour == D.j("2026-12-05"))
        #expect(second.etagConnu == "\"v2\"")
        await second.mettreAJour(raison: .lancement)
        #expect(second.etatMiseAJour.estHorsConnexion)
        #expect(second.contenu.misAJour == D.j("2026-12-05"))
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed])
    func horsConnexion(_ code: URLError.Code) async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = store(tmp, ChargeurFactice([.erreur(URLError(code))]))
        let avant = s.contenu
        await s.mettreAJour(raison: .manuelle)
        #expect(s.contenu == avant)
        #expect(s.etatMiseAJour.estHorsConnexion)
        #expect(s.derniereVerification != nil)
    }

    @Test(arguments: [404, 500, 503])
    func siteIndisponible(_ statut: Int) async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = store(tmp, ChargeurFactice([.statut(statut)]))
        let avant = s.contenu
        await s.mettreAJour(raison: .manuelle)
        #expect(s.contenu == avant)
        #expect(s.etatMiseAJour.estEchec(.siteIndisponible))
        #expect(s.source == .embarque)
    }

    @Test func jsonInvalideNeToucheRienALOctetPres() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let distant = FabriqueContenu.distant()
        let s = store(tmp, ChargeurFactice([.ok(distant, etag: "\"v2\""), .ok(Data("{\"version\": 1, \"mis".utf8))]))
        await s.mettreAJour(raison: .lancement)
        let avant = s.contenu
        await s.mettreAJour(raison: .manuelle)
        #expect(s.contenu == avant)
        #expect(s.etatMiseAJour.estEchec(.contenuInvalide))
        #expect(try Data(contentsOf: tmp.dossiers.fichierContenu) == distant)
    }

    @Test func versionDeuxAppTropAncienne() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let distant = FabriqueContenu.distant()
        let s = store(tmp, ChargeurFactice([.ok(distant), .ok(FabriqueContenu.distant(misAJour: "2026-12-12", version: 2))]))
        await s.mettreAJour(raison: .lancement)
        await s.mettreAJour(raison: .manuelle)
        #expect(s.etatMiseAJour == .appTropAncienne)
        #expect(s.contenu.misAJour == D.j("2026-12-05"))
        #expect(try Data(contentsOf: tmp.dossiers.fichierContenu) == distant)
    }

    @Test func contenuDistantPlusAncienIgnore() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = store(tmp, ChargeurFactice([.ok(FabriqueContenu.distant(misAJour: "2026-11-01"))]))
        await s.mettreAJour(raison: .manuelle)
        #expect(s.contenu.misAJour == D.j("2026-11-29"))
        #expect(s.source == .embarque)
        #expect(s.etatMiseAJour.estAJour)
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierContenu))
    }

    @Test func cacheTronqueSupprime() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let distant = FabriqueContenu.distant()
        try tmp.dossiers.ecrire(distant.prefix(distant.count / 2), vers: tmp.dossiers.fichierContenu, exclureDeLaSauvegarde: true)
        try tmp.dossiers.ecrire(Data("{}".utf8), vers: tmp.dossiers.fichierMeta, exclureDeLaSauvegarde: true)
        let s = ContentStore(dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(), horloge: HorlogeFixe(jour: "2026-12-05"))
        #expect(s.source == .embarque)
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierContenu))
        #expect(!tmp.dossiers.existe(tmp.dossiers.fichierMeta))
    }

    @Test func cachePlusAncienQueLInstantane() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        try tmp.dossiers.ecrire(FabriqueContenu.distant(misAJour: "2026-11-01"), vers: tmp.dossiers.fichierContenu,
                                exclureDeLaSauvegarde: true)
        let s = ContentStore(dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(), horloge: HorlogeFixe(jour: "2026-12-05"))
        #expect(s.source == .embarque)
        #expect(s.contenu.misAJour == D.j("2026-11-29"))
    }

    @Test func reponseTropGrosseRefuseeSansToucherAuCache() async throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let distant = FabriqueContenu.distant()
        let enorme = Data(repeating: 0x20, count: ContentStore.tailleMax + 1)
        let s = store(tmp, ChargeurFactice([.ok(distant, etag: "\"v2\""), .ok(enorme, etag: "\"v3\"")]))
        await s.mettreAJour(raison: .lancement)
        let avant = s.contenu
        await s.mettreAJour(raison: .manuelle)
        #expect(s.etatMiseAJour.estEchec(.contenuInvalide))
        #expect(s.contenu == avant)
        #expect(try Data(contentsOf: tmp.dossiers.fichierContenu) == distant)
        let meta = try ContentStore.decodeurMeta().decode(MetaCache.self, from: Data(contentsOf: tmp.dossiers.fichierMeta))
        #expect(meta.etag == "\"v2\"")
    }

    @Test func aDateEgaleLeCacheEstPrefereALInstantane() throws {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        // Même date que l'instantané (2026-11-29), mais une question de plus : c'est bien le cache qui est pris.
        try tmp.dossiers.ecrire(FabriqueContenu.distant(misAJour: "2026-11-29"), vers: tmp.dossiers.fichierContenu,
                                exclureDeLaSauvegarde: true)
        let s = ContentStore(dossiers: tmp.dossiers, chargeur: ChargeurHorsLigne(), horloge: HorlogeFixe(jour: "2026-12-05"))
        #expect(s.source == .cache)
        #expect(s.contenu.misAJour == D.j("2026-11-29"))
        #expect(s.contenu.automatismes.contains { $0.id == "pourcentages-15" })
    }

    @Test func reponse304AvecIfNoneMatch() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let chargeur = ChargeurFactice([.ok(FabriqueContenu.distant(), etag: "\"abc\""), .statut(304)])
        let s = store(tmp, chargeur)
        await s.mettreAJour(raison: .lancement)
        let avant = s.contenu
        await s.mettreAJour(raison: .manuelle)
        #expect(await chargeur.derniereRequete?.value(forHTTPHeaderField: "If-None-Match") == "\"abc\"")
        #expect(s.etatMiseAJour.estAJour)
        #expect(s.contenu == avant)
        #expect(s.dernierDiff == nil)
    }

    @Test func pasDIfNoneMatchDepuisLInstantane() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        try? tmp.dossiers.ecrire(Data(#"{"etag": "\"vieux\"", "misAJour": "2026-11-01", "telechargeLe": "2026-11-01T10:00:00Z"}"#.utf8),
                                 vers: tmp.dossiers.fichierMeta, exclureDeLaSauvegarde: true)
        let chargeur = ChargeurFactice([.statut(304)])
        let s = store(tmp, chargeur)
        await s.mettreAJour(raison: .lancement)
        #expect(await chargeur.derniereRequete?.value(forHTTPHeaderField: "If-None-Match") == nil)
    }

    @Test func deuxAppelsSimultanesUnSeulChargement() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let chargeur = ChargeurFactice([.statut(304), .statut(304)], delai: .milliseconds(300))
        let s = store(tmp, chargeur)
        async let a: Void = s.mettreAJour(raison: .lancement)
        async let b: Void = s.mettreAJour(raison: .manuelle)
        _ = await (a, b)
        #expect(await chargeur.appels == 1)
        #expect(s.etatMiseAJour.estAJour)
    }

    @Test func delaiDepasse() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = store(tmp, ChargeurFactice([.erreur(URLError(.timedOut))]))
        await s.mettreAJour(raison: .manuelle)
        #expect(s.etatMiseAJour.estEchec(.siteIndisponible))
        #expect(s.source == .embarque)
    }

    @Test func doitVerifierApresSixHeures() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        let s = store(tmp, ChargeurFactice([.statut(304)]))
        #expect(s.doitVerifier(maintenant: Date()))
        await s.mettreAJour(raison: .lancement)
        let t = s.derniereVerification!
        #expect(!s.doitVerifier(maintenant: t.addingTimeInterval(3_600)))
        #expect(s.doitVerifier(maintenant: t.addingTimeInterval(6 * 3_600 + 1)))
    }

    @Test func modeTestsUIIgnoreLeCacheEtNAppelleJamaisLeReseau() async {
        let tmp = DossierTemporaire()
        defer { tmp.supprimer() }
        try? tmp.dossiers.ecrire(FabriqueContenu.distant(), vers: tmp.dossiers.fichierContenu, exclureDeLaSauvegarde: true)
        #expect(store(tmp, ChargeurHorsLigne()).source == .cache)

        let chargeur = ChargeurFactice([.ok(FabriqueContenu.distant())])
        var config = ConfigurationLancement()
        config.uiTests = true
        let dependances = Dependances(
            horloge: HorlogeFixe(jour: "2026-12-02"), dossiers: tmp.dossiers, chargeur: chargeur,
            telechargeurPDF: TelechargeurPDFFactice([]), centreNotifications: CentreNotificationsFactice(),
            userDefaults: DefaultsTemporaires.neufs(), connectiviteForcee: true, graine: 42, serieDemo: false,
            ignorerCache: true, reseauAutorise: false, toutDebloquerForce: true)
        let modele = ModeleApp(config: config, dependances: dependances)
        #expect(modele.contenu.source == .embarque)
        await modele.demarrer()
        await modele.passerAuPremierPlan()
        await modele.mettreAJourContenu(raison: .manuelle)
        #expect(await chargeur.appels == 0)
        #expect(modele.reglages.toutDebloquer)
        #expect(modele.notionsDisponibles.count == 22)
    }

    @Test func arguments() {
        let c = ConfigurationLancement.depuis(arguments: ["app", "--ui-tests", "--date-simulee", "2027-03-10", "--serie-demo",
                                                         "--sombre", "--hors-connexion"], environnement: [:])
        #expect(c.uiTests && c.serieDemo && c.sombre && c.horsConnexion)
        #expect(c.dateSimulee == D.j("2027-03-10"))
        #expect(!ConfigurationLancement.depuis(arguments: ["app", "--serie-demo"], environnement: [:]).serieDemo)
        let hote = ConfigurationLancement.depuis(arguments: ["app"], environnement: ["XCTestConfigurationFilePath": "x"])
        #expect(hote.hoteTestsUnitaires && hote.modeTest)
    }
}
