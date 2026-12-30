import XCTest

/// Parcours de l'app avec l'instantané embarqué, sans réseau (--ui-tests).
///
/// Les touchers sont robustes à une machine chargée : on attend qu'une touche soit active avant
/// de la toucher, on vérifie la saisie après chaque frappe, et un toucher perdu est rejoué
/// seulement si l'écran n'a pas changé.
@MainActor
final class CoursDeMathsUITests: XCTestCase {
    /// Attente d'un élément ou d'un état de l'écran.
    private let attente: TimeInterval = 25
    /// Attente du résultat d'un toucher avant de le rejouer.
    private let attenteToucher: TimeInterval = 10

    // MARK: - Lancement et captures

    private func lancer(_ arguments: [String] = [], date: String = "2026-12-02") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-tests", "--date-simulee", date] + arguments
        // Sans le miroir des journaux système sur la sortie standard : chaque requête d'accessibilité
        // de XCTest y écrivait plusieurs lignes (plus de 80 Mo par passage dans le .xcresult).
        app.launchEnvironment["OS_ACTIVITY_DT_MODE"] = "NO"
        app.launch()
        return app
    }

    private func capture(_ app: XCUIApplication, _ nom: String) {
        let piece = XCTAttachment(screenshot: app.screenshot())
        piece.name = nom
        piece.lifetime = .keepAlways
        add(piece)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    // MARK: - Attentes

    private func attendre(_ e: XCUIElement, _ message: String = "") {
        XCTAssertTrue(e.waitForExistence(timeout: attente), message.isEmpty ? "\(e)" : message)
    }

    /// Attend qu'une condition sur l'écran devienne vraie (sans échouer).
    private func attendreQue(_ delai: TimeInterval, _ condition: () -> Bool) -> Bool {
        let fin = Date().addingTimeInterval(delai)
        repeat {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        } while Date() < fin
        return condition()
    }

    /// Attend qu'un élément existe et soit actif (une touche du pavé reste désactivée
    /// tant que la frappe précédente n'a pas été dessinée).
    @discardableResult
    private func attendreActif(_ e: XCUIElement, delai: TimeInterval? = nil) -> Bool {
        let predicat = NSPredicate(format: "exists == true AND enabled == true")
        let attente = XCTNSPredicateExpectation(predicate: predicat, object: e)
        return XCTWaiter().wait(for: [attente], timeout: delai ?? self.attente) == .completed
    }

    private func attendreLibelle(_ e: XCUIElement, contient texte: String) {
        XCTAssertTrue(attendreQue(attente) { e.exists && e.label.contains(texte) },
                      "« \(texte) » attendu dans \(e.exists ? e.label : "(absent)")")
    }

    // MARK: - Touchers

    /// Touche `e` jusqu'à ce que `condition` soit vraie. Le toucher n'est rejoué que si `e`
    /// est encore là et touchable : jamais de double toucher sur l'écran suivant.
    private func toucher(_ e: XCUIElement, essais: Int = 3, _ description: String,
                         jusqua condition: () -> Bool) {
        for _ in 0..<essais {
            if attendreActif(e, delai: attenteToucher), e.isHittable {
                e.tap()
            }
            if attendreQue(attenteToucher, condition) { return }
        }
        XCTFail("Après avoir touché \(e) : \(description)")
    }

    /// Touche `e` jusqu'à voir apparaître `attendu`.
    private func toucher(_ e: XCUIElement, puisAttendre attendu: XCUIElement, essais: Int = 3) {
        toucher(e, essais: essais, "\(attendu) n'est pas apparu") { attendu.exists }
    }

    /// Sélectionne un onglet, puis vérifie que sa barre de navigation est affichée.
    private func onglet(_ app: XCUIApplication, _ nom: String) {
        let barre = app.tabBars.buttons[nom]
        let bouton = barre.waitForExistence(timeout: 5) ? barre : app.buttons[nom].firstMatch
        attendre(bouton, "Onglet \(nom) introuvable")
        toucher(bouton, puisAttendre: app.navigationBars[nom])
    }

    /// Bouton retour de la barre de navigation.
    private func retour(_ app: XCUIApplication, puisAttendre attendu: XCUIElement) {
        let bouton = app.navigationBars.buttons.element(boundBy: 0)
        attendre(bouton)
        toucher(bouton, essais: 2, "\(attendu) n'est pas réapparu") { attendu.exists }
    }

    /// Fait défiler jusqu'à rendre l'élément visible et touchable.
    @discardableResult
    private func defilerJusqua(_ e: XCUIElement, dans app: XCUIApplication, versLeBas: Bool = true,
                               essais: Int = 15) -> XCUIElement {
        var n = 0
        while !(e.exists && e.isHittable) && n < essais {
            if versLeBas { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
            n += 1
        }
        XCTAssertTrue(e.exists, "Élément introuvable après défilement : \(e)")
        return e
    }

    // MARK: - Pavé numérique

    /// La lecture VoiceOver de la saisie, comme LecteurMaths.saisieOrale dans l'app.
    private func oral(_ saisie: String) -> String {
        guard !saisie.isEmpty else { return "vide" }
        var s = ""
        for c in saisie {
            switch c {
            case "\u{2212}", "-": s += " moins "
            case "/": s += " sur "
            case ",": s += " virgule "
            default: s.append(c)
            }
        }
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private func identifiantTouche(_ c: Character) -> String {
        switch c {
        case "/": "pave.fraction"
        case ",": "pave.virgule"
        case "\u{2212}", "-": "pave.moins"
        default: "pave.\(c)"
        }
    }

    /// La saisie affichée correspond-elle à `texte` (avec ou sans l'unité) ?
    private func saisieVaut(_ app: XCUIApplication, _ texte: String, unite: String?) -> Bool {
        let champ = element(app, "serie.saisie")
        guard champ.exists, let valeur = champ.value as? String else { return false }
        let attendu = oral(texte)
        if valeur == attendu { return true }
        if let unite { return valeur == attendu + " " + unite }
        return false
    }

    /// Tape `texte` au pavé, touche par touche, en vérifiant la saisie après chaque frappe.
    private func taper(_ app: XCUIApplication, _ texte: String, unite: String? = nil) {
        var deja = ""
        for c in texte {
            let cible = deja + String(c)
            let touche = element(app, identifiantTouche(c))
            toucher(touche, "la saisie devait être « \(cible) » (« \(deja) » avant)") {
                saisieVaut(app, cible, unite: unite)
            }
            deja = cible
        }
    }

    /// Efface la dernière frappe et attend la saisie `reste`.
    private func effacer(_ app: XCUIApplication, reste: String, unite: String? = nil) {
        toucher(element(app, "pave.effacer"), "la saisie devait redevenir « \(reste) »") {
            saisieVaut(app, reste, unite: unite)
        }
    }

    private func valider(_ app: XCUIApplication, puisAttendre attendu: XCUIElement) {
        toucher(element(app, "pave.valider"), puisAttendre: attendu)
    }

    /// Choisit la réponse d'un qcm par son libellé VoiceOver.
    private func choisir(_ app: XCUIApplication, _ libelle: String) {
        let choix = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'qcm.choix.' AND label == %@", libelle))
            .firstMatch
        attendre(choix, "Choix « \(libelle) » introuvable")
        toucher(choix, puisAttendre: element(app, "retour.titre"))
    }

    /// « Continuer » jusqu'à la question `suivante`, ou jusqu'au bilan après la dernière.
    private func continuer(_ app: XCUIApplication, versQuestion suivante: Int?, sur total: Int = 10) {
        let bouton = element(app, "retour.continuer")
        attendre(bouton)
        if let suivante {
            let progression = element(app, "serie.progression")
            toucher(bouton, "question \(suivante) attendue") {
                progression.exists && progression.label == "Question \(suivante) sur \(total)"
                    && !element(app, "retour.titre").exists
            }
        } else {
            XCTAssertEqual(bouton.label, "Voir le bilan")
            toucher(bouton, puisAttendre: element(app, "bilan.score"))
        }
    }

    // MARK: - Réponses de la série de démonstration

    // Avec --serie-demo, la série est imposée (ConfigurationLancement.questionsDemo, dans l'app) :
    // relatifs-03, calcul-litteral-04, pourcentages-02, durees-02, puis les six questions ci-dessous.

    /// Réponses « nombre » : ce qu'on tape au pavé, et l'unité affichée à côté du champ.
    private let reponsesNombre: [String: (saisie: String, unite: String?)] = [
        "fractions-02": ("5/7", nil), "division-06": ("2,5", "€"),
        "puissances-10-06": ("2400000", "€"), "equations-13": ("\u{2212}2/3", nil),
    ]

    /// Réponses des qcm, telles que VoiceOver les lit.
    private let reponsesQCM: [String: String] = [
        "relatifs-05": "moins 8", "calcul-base-05": "2,9",
    ]

    // MARK: - Tests

    func testParcoursDesOnglets() {
        let app = lancer()

        let compte = element(app, "aujourdhui.compteARebours")
        attendre(compte)
        XCTAssertTrue(compte.label.contains("201"), compte.label)
        let semaine = element(app, "aujourdhui.semaine")
        XCTAssertTrue(semaine.label.contains("Division et nombres relatifs"), semaine.label)
        XCTAssertTrue(element(app, "aujourdhui.automatismes").exists)
        capture(app, "01-aujourdhui")

        onglet(app, "Automatismes")
        attendre(app.staticTexts["Maîtrise par notion"])
        defilerJusqua(element(app, "maitrise.relatifs"), dans: app)
        capture(app, "02-automatismes")

        onglet(app, "Séances")
        attendre(element(app, "seance.2"))
        // Les séances passées (le test et son corrigé) viennent juste après la semaine en cours.
        attendre(element(app, "seance.1"))
        capture(app, "03-seances")
        defilerJusqua(element(app, "seance.26"), dans: app)
        defilerJusqua(element(app, "seance.1"), dans: app, versLeBas: false)

        onglet(app, "Calendrier")
        let ligne = element(app, "semaine.2026-11-30")
        attendre(ligne)
        XCTAssertTrue(ligne.label.contains("Cette semaine"), ligne.label)
        defilerJusqua(element(app, "calendrier.parcours"), dans: app, versLeBas: false)
        capture(app, "04-calendrier")
        // L'évaluation ponctuelle : « fin mai », jamais un jour précis.
        let ponctuelle = defilerJusqua(element(app, "epreuve.ponctuelle"), dans: app)
        XCTAssertTrue(ponctuelle.label.contains("date à confirmer"), ponctuelle.label)
        XCTAssertFalse(ponctuelle.label.contains("24 mai"), ponctuelle.label)
        capture(app, "04b-calendrier-epreuves")

        onglet(app, "Aujourd'hui")
        let reglages = element(app, "aujourdhui.reglages")
        attendre(reglages)
        toucher(reglages, puisAttendre: app.switches["reglages.rappel"])
        XCTAssertTrue(app.staticTexts["Rappel quotidien"].firstMatch.exists)
        let debloquer = app.switches["reglages.toutDebloquer"]
        attendre(debloquer)
        XCTAssertEqual(debloquer.value as? String, "1")
        capture(app, "05-reglages")
        // La carte d'Aujourd'hui reste dans la hiérarchie sous la feuille : on attend que la feuille parte.
        let interrupteur = app.switches["reglages.rappel"]
        toucher(app.buttons["OK"], "la feuille Réglages devait se fermer") { !interrupteur.exists && compte.exists }
    }

    func testSerieAutomatismes() {
        let app = lancer(["--serie-demo"])

        let bouton = element(app, "aujourdhui.automatismes")
        attendre(bouton)
        let enonce = element(app, "serie.enonce")
        toucher(bouton, puisAttendre: enonce)
        let titre = element(app, "retour.titre")
        let progression = element(app, "serie.progression")
        var vuFaux = false
        var vuAutreForme = false
        var justes = 0

        for i in 1...10 {
            attendreLibelle(progression, contient: "Question \(i) sur 10")
            attendre(enonce)
            let id = enonce.value as? String ?? ""
            XCTAssertEqual(app.keyboards.count, 0, "Pas de clavier système")

            switch (i, id) {
            case (1, _):
                // Question 1 : (−6) × (−5), au pavé. VoiceOver lit l'énoncé par le lecteur maths.
                XCTAssertEqual(id, "relatifs-03")
                XCTAssertTrue(enonce.label.contains("(moins 6) fois (moins 5)"), enonce.label)
                capture(app, "10-question-nombre")
                // Saisie invalide : un message, la réponse ne compte pas.
                taper(app, "3/")
                let erreur = element(app, "saisie.erreur")
                valider(app, puisAttendre: erreur)
                XCTAssertEqual(erreur.label, "Ta fraction n'est pas complète.")
                XCTAssertFalse(titre.exists)
                XCTAssertEqual(progression.label, "Question 1 sur 10")
                // Correction au pavé.
                effacer(app, reste: "3")
                XCTAssertTrue(attendreQue(attenteToucher) { !erreur.exists }, "Le message d'erreur devait disparaître")
                effacer(app, reste: "")
                taper(app, "30")
                valider(app, puisAttendre: titre)
                XCTAssertEqual(titre.label, "Juste")
                XCTAssertTrue(element(app, "retour.explication").exists)
                capture(app, "11-retour-juste")
                justes += 1

            case (2, _):
                // Question 2 : qcm, choix mélangés, pas de pavé.
                XCTAssertEqual(id, "calcul-litteral-04")
                XCTAssertTrue(enonce.label.contains("Développe 4(x moins 3)."), enonce.label)
                let choix = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'qcm.choix.'"))
                XCTAssertEqual(choix.count, 4)
                XCTAssertFalse(element(app, "pave.valider").exists)
                capture(app, "12-question-qcm")
                choisir(app, "4x moins 12")
                XCTAssertEqual(titre.label, "Juste")
                justes += 1

            case (_, "pourcentages-02"):
                // Réponse fausse connue : 25 au lieu de 30 € (20 % de 150 €).
                taper(app, "25", unite: "€")
                valider(app, puisAttendre: titre)
                XCTAssertEqual(titre.label, "Faux")
                let attendue = element(app, "retour.attendue")
                attendre(attendue)
                XCTAssertTrue(attendue.label.contains("30"), attendue.label)
                XCTAssertTrue(attendue.isHittable, "La réponse attendue doit être visible")
                XCTAssertTrue(element(app, "retour.demain").exists)
                capture(app, "12b-retour-faux")
                vuFaux = true

            case (_, "durees-02"):
                // Bonne réponse sous une autre forme : 1/4 pour 0,25 h (15 min).
                taper(app, "1/4", unite: "h")
                valider(app, puisAttendre: titre)
                XCTAssertEqual(titre.label, "Juste")
                let forme = element(app, "retour.formeDifferente")
                attendre(forme)
                XCTAssertTrue(forme.label.contains("est bien égale à"), forme.label)
                capture(app, "12c-retour-autre-forme")
                vuAutreForme = true
                justes += 1

            default:
                if let r = reponsesNombre[id] {
                    taper(app, r.saisie, unite: r.unite)
                    valider(app, puisAttendre: titre)
                } else if let libelle = reponsesQCM[id] {
                    choisir(app, libelle)
                } else {
                    XCTFail("Question inconnue du test : « \(id) »")
                }
                XCTAssertEqual(titre.label, "Juste", "Question \(id)")
                justes += 1
            }
            continuer(app, versQuestion: i < 10 ? i + 1 : nil)
        }
        XCTAssertTrue(vuFaux, "La série de démonstration doit contenir pourcentages-02")
        XCTAssertTrue(vuAutreForme, "La série de démonstration doit contenir durees-02")

        // Bilan.
        let score = element(app, "bilan.score")
        attendre(score)
        XCTAssertTrue(score.label.contains("\(justes) bonnes réponses sur 10"), score.label)
        capture(app, "13-bilan")
        // « Terminer » est épinglé en bas : visible sans défiler.
        let terminer = element(app, "bilan.terminer")
        attendre(terminer)
        XCTAssertTrue(terminer.isHittable)
        app.swipeUp(velocity: .slow)
        capture(app, "13b-bilan-bas")
        toucher(terminer, "le bilan devait se fermer") { !score.exists && bouton.exists }

        attendreLibelle(bouton, contient: "Fait")
        let serieJours = element(app, "aujourdhui.serieJours")
        XCTAssertTrue(serieJours.label.contains("Série de 1 jour"), serieJours.label)
        capture(app, "14-aujourdhui-fait")
        app.swipeUp(velocity: .slow)
        capture(app, "15-aujourdhui-bas")
    }

    /// Un trait au doigt sur `e`, en coordonnées de 0 à 1.
    private func tracer(_ e: XCUIElement, de depart: CGVector, a arrivee: CGVector) {
        e.coordinate(withNormalizedOffset: depart)
            .press(forDuration: 0.05, thenDragTo: e.coordinate(withNormalizedOffset: arrivee))
    }

    func testBrouillonPendantLeQuiz() {
        let app = lancer(["--serie-demo"])
        // Sur un petit iPhone, le bouton est sous le bas de l'écran.
        attendre(element(app, "aujourdhui.compteARebours"))
        let bouton = defilerJusqua(element(app, "aujourdhui.automatismes"), dans: app)
        let enonce = element(app, "serie.enonce")
        toucher(bouton, puisAttendre: enonce)

        // Question 1, au pavé : le brouillon s'ouvre, l'énoncé et le pavé restent à l'écran.
        let feuille = element(app, "brouillon.feuille")
        let ouvrir = element(app, "brouillon.ouvrir")
        let pave = element(app, "pave.0")
        toucher(ouvrir, puisAttendre: feuille)
        XCTAssertEqual(feuille.value as? String, "vide")
        XCTAssertTrue(enonce.isHittable)
        XCTAssertTrue(pave.isHittable)

        /// Les cadres à l'écran, dans le journal du test : de quoi vérifier la mise en page sans capture.
        func mesurer(_ moment: String) {
            let cadres = ["serie.enonce", "qcm.choix.0", "qcm.choix.3", "brouillon.feuille", "serie.saisie", "pave.0"]
                .map { id -> String in
                    let e = element(app, id)
                    guard e.exists else { return "\(id) absent" }
                    let f = e.frame
                    return "\(id) y \(Int(f.minY))-\(Int(f.maxY)) l \(Int(f.width))"
                }
            print("MESURE \(moment), écran \(Int(app.frame.height)) : " + cadres.joined(separator: " | "))
        }

        func attendreTraits(_ valeur: String) {
            XCTAssertTrue(attendreQue(attenteToucher) { feuille.value as? String == valeur },
                          "« \(valeur) » attendu, « \(feuille.value as? String ?? "") » trouvé")
        }
        tracer(feuille, de: CGVector(dx: 0.2, dy: 0.2), a: CGVector(dx: 0.2, dy: 0.8))
        attendreTraits("1 trait")
        tracer(feuille, de: CGVector(dx: 0.5, dy: 0.2), a: CGVector(dx: 0.8, dy: 0.8))
        attendreTraits("2 traits")
        capture(app, "16-brouillon")
        mesurer("pavé")

        // La gomme retire le premier trait, l'annulation le rend.
        let gomme = element(app, "brouillon.gomme")
        toucher(gomme, "la gomme devait être choisie") { gomme.isSelected }
        tracer(feuille, de: CGVector(dx: 0.1, dy: 0.5), a: CGVector(dx: 0.3, dy: 0.5))
        attendreTraits("1 trait")
        toucher(element(app, "brouillon.annuler"), "le trait gommé devait revenir") {
            feuille.value as? String == "2 traits"
        }

        // Agrandi : le pavé laisse sa place, puis revient, sans perdre les traits.
        let hauteur = feuille.frame.height
        let agrandir = element(app, "brouillon.agrandir")
        toucher(agrandir, "la feuille devait s'agrandir") { !pave.exists && feuille.frame.height > hauteur + 100 }
        capture(app, "16b-brouillon-agrandi")
        mesurer("agrandi")
        toucher(agrandir, puisAttendre: pave)
        attendreTraits("2 traits")

        // Répondre sans fermer le brouillon : il s'efface pour la correction.
        let titre = element(app, "retour.titre")
        taper(app, "30")
        valider(app, puisAttendre: titre)
        XCTAssertEqual(titre.label, "Juste")
        XCTAssertFalse(feuille.exists)

        // Question 2, un qcm : la feuille est de nouveau là, vide, sous les choix.
        continuer(app, versQuestion: 2)
        attendre(feuille)
        XCTAssertEqual(feuille.value as? String, "vide")
        capture(app, "16c-brouillon-qcm")
        mesurer("qcm")
        XCTAssertTrue(element(app, "qcm.choix.0").isHittable)
        toucher(element(app, "brouillon.fermer"), puisAttendre: ouvrir)
        XCTAssertFalse(feuille.exists)
    }

    func testOuvertureSeance() {
        let app = lancer()
        onglet(app, "Séances")

        let s2 = element(app, "seance.2")
        attendre(s2)
        let titre = element(app, "detail.titre")
        toucher(s2, puisAttendre: titre)
        XCTAssertEqual(titre.label, "Division et nombres relatifs")
        let page = element(app, "detail.page")
        attendre(page)
        XCTAssertTrue(page.isEnabled)
        XCTAssertEqual(page.label, "Lire la page web")
        let pdf = element(app, "detail.pdf")
        attendre(pdf)
        XCTAssertEqual(pdf.label, "Télécharger le PDF")
        capture(app, "20-detail-seance")

        // Télécharger : le toucher n'est rejoué que si la ligne propose encore « Télécharger ».
        toucher(pdf, "le PDF devait être téléchargé") { pdf.exists && pdf.label.contains("Ouvrir le PDF") }
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "detail.pdf").count, 1,
                       "Une seule ligne « detail.pdf » pour VoiceOver")
        let vue = element(app, "pdf.vue")
        toucher(pdf, puisAttendre: vue)
        attendre(element(app, "pdf.partager"))
        XCTAssertTrue(element(app, "pdf.imprimer").exists)
        capture(app, "21-lecteur-pdf")
        retour(app, puisAttendre: titre)
        retour(app, puisAttendre: s2)

        let s1 = defilerJusqua(element(app, "seance.1"), dans: app, versLeBas: false)
        let document = element(app, "detail.document.0")
        toucher(s1, puisAttendre: document)
        XCTAssertTrue(document.label.contains("Corrigé détaillé"), document.label)
        capture(app, "23-seance-1-documents")
        retour(app, puisAttendre: s1)

        let s5 = defilerJusqua(element(app, "seance.5"), dans: app)
        let aVenir = element(app, "detail.ficheAVenir")
        toucher(s5, puisAttendre: aVenir)
        XCTAssertTrue(aVenir.label.contains("Fiche à venir"), aVenir.label)
        capture(app, "22-seance-sans-fiche")
    }

    /// L'avancement noté par le prof, les consignes et les notes (--suivi-demo).
    func testSuiviDuProf() {
        let app = lancer(["--suivi-demo"], date: "2026-12-30")
        // Les consignes : visibles sans défiler (leur nombre, sur l'onglet, se vérifie sur la capture :
        // iOS n'expose pas la pastille).
        let consigne = element(app, "aujourdhui.aFaire.0")
        attendre(consigne)
        XCTAssertTrue(consigne.isHittable && element(app, "aujourdhui.aFaire.1").isHittable, "Consignes hors de l'écran")
        XCTAssertTrue(element(app, "aujourdhui.automatismes").isHittable, "Automatismes du jour hors de l'écran")
        XCTAssertEqual(consigne.value as? String, "À faire")
        capture(app, "50-aujourdhui-suivi")

        // Cocher les deux : la carte se replie ; la rouvrir et décocher la seconde.
        let prof = element(app, "aujourdhui.aFaire.prof"), prevenir = element(app, "aujourdhui.aFaire.prevenir")
        XCTAssertFalse(prof.exists, "Rien à dire au prof tant que rien n'est coché")
        attendre(prevenir)
        toucher(consigne, "la consigne devait être cochée") { consigne.value as? String == "Fait" }
        attendre(prof)
        XCTAssertTrue(prof.isHittable)
        capture(app, "50b-une-consigne-faite")
        let toutFait = element(app, "aujourdhui.aFaire.toutFait")
        toucher(element(app, "aujourdhui.aFaire.1"), puisAttendre: toutFait)
        XCTAssertFalse(consigne.exists)
        capture(app, "50c-tout-est-fait")
        toucher(toutFait, puisAttendre: consigne)
        let seconde = element(app, "aujourdhui.aFaire.1")
        toucher(seconde, "la consigne devait être décochée") { seconde.exists && seconde.value as? String == "À faire" }
        XCTAssertFalse(toutFait.exists)
        // Notifications refusées (mode test) : la proposition ne revient pas.
        toucher(prevenir, "la proposition devait disparaître") { !prevenir.exists }

        let semaine = defilerJusqua(element(app, "aujourdhui.semaine"), dans: app)
        XCTAssertTrue(semaine.label.contains("Ta prochaine séance"), semaine.label)
        XCTAssertTrue(semaine.label.contains("Proportionnalité"), semaine.label)
        XCTAssertTrue(semaine.label.contains("on termine la séance\u{00A0}3"), semaine.label)
        XCTAssertFalse(semaine.label.contains("14 décembre"), semaine.label)
        XCTAssertTrue(element(app, "aujourdhui.aFaire.1.lien").label.contains("Autres matières"))
        let notes = defilerJusqua(element(app, "aujourdhui.notes"), dans: app)
        capture(app, "51-consignes")
        toucher(notes, puisAttendre: element(app, "notes.note.0"))
        XCTAssertTrue(element(app, "notes.demande.1").label.contains("En cours"))
        capture(app, "52-notes")
        retour(app, puisAttendre: notes)

        onglet(app, "Séances")
        attendre(app.staticTexts["Prochaine séance"])
        let s3 = element(app, "seance.3")
        attendre(s3)
        XCTAssertTrue(s3.label.contains("À moitié"), s3.label)
        capture(app, "53-seances-suivi")
        toucher(s3, puisAttendre: element(app, "detail.situation"))
        XCTAssertEqual(element(app, "detail.situation").label, "À moitié")
        capture(app, "54-detail-a-moitie")
        retour(app, puisAttendre: s3)

        onglet(app, "Calendrier")
        let parcours = defilerJusqua(element(app, "calendrier.parcours"), dans: app, versLeBas: false)
        XCTAssertTrue(parcours.label.contains("2,5 séances faites sur 26"), parcours.label)
        capture(app, "55-parcours-suivi")
        let ligne = defilerJusqua(element(app, "semaine.2026-12-14"), dans: app)
        XCTAssertTrue(ligne.label.contains("Prochaine séance. Reportée."), ligne.label)
        capture(app, "56-calendrier-suivi")
    }

    /// L'espace prof, avec un faux GitHub (--prof-demo) : connexion, scan, envoi, déconnexion.
    func testEspaceProf() {
        let app = lancer(["--suivi-demo", "--prof-demo"], date: "2026-12-30")
        toucher(element(app, "aujourdhui.reglages"), puisAttendre: app.switches["reglages.rappel"])
        let entree = defilerJusqua(element(app, "reglages.prof"), dans: app)
        let cle = element(app, "prof.cle"), scanner = element(app, "prof.scanner")
        toucher(entree, puisAttendre: cle)
        capture(app, "60-prof-connexion")

        cle.tap()
        cle.typeText("mauvaise\n")
        attendre(element(app, "prof.erreur"))
        XCTAssertFalse(scanner.exists, "Une mauvaise clé ne doit rien ouvrir")
        cle.tap()
        cle.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + "cle-d-essai\n")
        attendre(scanner)
        XCTAssertTrue(scanner.label.contains("séance\u{00A0}4"), scanner.label)
        attendre(element(app, "prof.copie.3"))
        XCTAssertFalse(element(app, "prof.copie.4").exists)
        capture(app, "61-prof-connecte")

        toucher(scanner, puisAttendre: element(app, "prof.copie.4"))
        XCTAssertTrue(element(app, "prof.copie.4").label.contains("Mercredi 30 décembre"), element(app, "prof.copie.4").label)
        XCTAssertFalse(element(app, "prof.renvoyer").exists, "Rien ne doit rester en attente")
        capture(app, "62-prof-copie-envoyee")

        let sortir = defilerJusqua(element(app, "prof.deconnecter"), dans: app)
        toucher(sortir, puisAttendre: app.alerts.buttons["Se déconnecter"])
        app.alerts.buttons["Se déconnecter"].tap()
        attendre(cle)
        XCTAssertFalse(scanner.exists)
    }

    func testHorsConnexion() {
        let app = lancer(["--hors-connexion"])
        onglet(app, "Séances")
        attendre(element(app, "bandeau.horsConnexion"))
        let page = element(app, "detail.page")
        toucher(element(app, "seance.2"), puisAttendre: page)
        XCTAssertFalse(page.isEnabled)
        XCTAssertEqual(page.value as? String, "Il faut une connexion pour la page web.")
        XCTAssertTrue(element(app, "detail.pdf").label.contains("Télécharger le PDF"))
        capture(app, "30-hors-connexion")
    }

    func testApparenceEtTaille() {
        let sombre = lancer(["--sombre"], date: "2027-03-10")
        attendre(element(sombre, "aujourdhui.compteARebours"))
        capture(sombre, "40-aujourdhui-sombre")
        onglet(sombre, "Calendrier")
        let ligne = element(sombre, "semaine.2027-03-08")
        attendre(ligne)
        XCTAssertTrue(ligne.label.contains("Cette semaine"), ligne.label)
        capture(sombre, "41-calendrier-sombre")
        onglet(sombre, "Automatismes")
        attendre(sombre.staticTexts["Maîtrise par notion"])
        capture(sombre, "41b-automatismes-sombre")
        sombre.terminate()

        // Grandes tailles de texte : le pavé reste touchable, et au retour « Faux »,
        // la réponse attendue est visible sans chercher un défilement caché.
        for (taille, suffixe) in [("UICTContentSizeCategoryAccessibilityL", "grande-taille"),
                                  ("UICTContentSizeCategoryAccessibilityXXXL", "tres-grande-taille")] {
            let app = lancer(["--serie-demo", "-UIPreferredContentSizeCategoryName", taille])
            attendre(element(app, "aujourdhui.compteARebours"))
            capture(app, "42-aujourdhui-\(suffixe)")
            let bouton = defilerJusqua(element(app, "aujourdhui.automatismes"), dans: app)
            toucher(bouton, puisAttendre: element(app, "serie.enonce"))
            let valider = element(app, "pave.valider")
            attendre(valider)
            XCTAssertTrue(element(app, "pave.0").isHittable)
            capture(app, "43-question-\(suffixe)")
            taper(app, "1")
            XCTAssertTrue(valider.isHittable)
            let titre = element(app, "retour.titre")
            toucher(valider, puisAttendre: titre)
            XCTAssertEqual(titre.label, "Faux")
            let attendue = element(app, "retour.attendue")
            attendre(attendue)
            XCTAssertTrue(attendreQue(attenteToucher) { attendue.isHittable }, "Réponse attendue cachée")
            XCTAssertTrue(element(app, "retour.continuer").isHittable)
            capture(app, "44-retour-\(suffixe)")
            app.terminate()
        }
    }
}
