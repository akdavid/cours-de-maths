import Foundation
import Testing
@testable import CoursDeMaths

private func r(_ n: Int64, _ d: Int64 = 1) -> Rationnel {
    guard let v = Rationnel(n, d) else { preconditionFailure("Rationnel invalide") }
    return v
}

@Suite("Normaliseur : saisies acceptées")
struct NormaliseurAccepteTests {
    static let cas: [(String, String?, Rationnel)] = [
        ("0,75", nil, r(3, 4)), ("0.75", nil, r(3, 4)), ("3/4", nil, r(3, 4)), ("6/8", nil, r(3, 4)), (",75", nil, r(3, 4)),
        ("\u{2212}12", nil, r(-12)), ("-12", nil, r(-12)), ("\u{2013} 12", nil, r(-12)),
        // Autres traits lus comme le moins : insécable, petit, pleine chasse.
        ("\u{2011}12", nil, r(-12)), ("\u{FE63}12", nil, r(-12)), ("\u{FF0D}12", nil, r(-12)),
        ("3/\u{2011}4", nil, r(-3, 4)),
        ("1 000", nil, r(1000)), ("1\u{00A0}000", nil, r(1000)), ("1\u{202F}000", nil, r(1000)),
        ("1 000,5", nil, r(2001, 2)),
        // Seule l'unité de la question est ignorée (et « euro(s) », « EUR » pour €).
        ("12 €", "€", r(12)), ("12€", "€", r(12)), ("12 euros", "€", r(12)), ("12 euro", "€", r(12)),
        ("12 EUR", "€", r(12)), ("12 eur", "€", r(12)),
        ("40 %", "%", r(40)), ("40%", "%", r(40)), ("15 min", "min", r(15)),
        ("   7  ", nil, r(7)),
        ("+5", nil, r(5)),
        ("5,", nil, r(5)),
        ("007", nil, r(7)),
        ("\u{2212}3/4", nil, r(-3, 4)), ("3/\u{2212}4", nil, r(-3, 4)), ("-0,75", nil, r(-3, 4)),
        ("0/5", nil, r(0)),
        ("0,333333", nil, r(333_333, 1_000_000)),
        ("1,25 h", "h", r(5, 4)),
        ("1,25 H", "h", r(5, 4)),
        ("123456789012345", nil, r(123_456_789_012_345)),
        // Espaces des milliers : par groupes de 3 chiffres seulement.
        ("12 345 678", nil, r(12_345_678)), ("\u{2212} 1 000", nil, r(-1000)), ("3 / 4", nil, r(3, 4)),
        ("1 000/4", nil, r(250)),
        // Zéros finaux de la partie décimale : ils ne comptent pas comme chiffres significatifs.
        ("2,50000000000000000", nil, r(5, 2)), ("7,50", "€", r(15, 2)), ("0,000", nil, r(0)),
        // Le point est toujours une virgule décimale.
        ("1.000", nil, r(1)),
    ]

    @Test(arguments: cas)
    func accepte(_ saisie: String, _ unite: String?, _ attendu: Rationnel) {
        #expect(Normaliseur.analyser(saisie, unite: unite) == .success(attendu), "saisie « \(saisie) »")
    }
}

@Suite("Normaliseur : erreurs de saisie")
struct NormaliseurErreurTests {
    static let cas: [(String, String?, ErreurSaisie)] = [
        ("", nil, .vide), ("   ", nil, .vide), ("€", "€", .vide), (" % ", "%", .vide), ("euros", "€", .vide),
        ("3/", nil, .fractionIncomplete), ("3/-", nil, .fractionIncomplete), ("3/\u{2212}", nil, .fractionIncomplete),
        ("1/0", nil, .divisionParZero), ("1/0,0", nil, .divisionParZero),
        ("abc", nil, .invalide), ("1e3", nil, .invalide), ("--3", nil, .invalide), ("3-", nil, .invalide),
        ("1,2,3", nil, .invalide), ("1.000,5", nil, .invalide), ("1//2", nil, .invalide), ("1/2/3", nil, .invalide),
        ("\u{2212}", nil, .invalide), ("/", nil, .invalide),
        ("12 kg", nil, .invalide),
        // Une unité qui n'est pas celle de la question n'est pas ignorée.
        ("12 €", nil, .invalide), ("40 %", nil, .invalide), ("30 %", "€", .invalide), ("30 €", "%", .invalide),
        ("12 euros", nil, .invalide), ("12 euros", "%", .invalide), ("3 kg", "g", .invalide), ("2 h", "min", .invalide),
        // Une espace ailleurs qu'entre des groupes de 3 chiffres : « 1 2 » n'est pas 12.
        ("1 2", nil, .invalide), ("1234 567", nil, .invalide), ("12 34", nil, .invalide), ("1  000", nil, .invalide),
        ("0,5 25", nil, .invalide), ("1 000 0", nil, .invalide),
        ("99999999999999999999", nil, .tropGrand),
        ("1234567890123456", nil, .tropGrand),
        // Grands produits croisés : dépassement Int64 pendant le calcul, sans plantage.
        ("999999999999999/0,00000000000001", nil, .tropGrand),
        ("0,000000000000001/999999999999999", nil, .tropGrand),
        ("\u{2212}999999999999999/0,000000000000007", nil, .tropGrand),
    ]

    @Test(arguments: cas)
    func refuse(_ saisie: String, _ unite: String?, _ erreur: ErreurSaisie) {
        #expect(Normaliseur.analyser(saisie, unite: unite) == .failure(erreur), "saisie « \(saisie) »")
    }

    @Test func messagesEnFrancais() {
        #expect(ErreurSaisie.vide.message == "Écris ta réponse avant de valider.")
        #expect(ErreurSaisie.fractionIncomplete.message == "Ta fraction n'est pas complète.")
        #expect(ErreurSaisie.divisionParZero.message == "Le dénominateur ne peut pas être 0.")
        #expect(ErreurSaisie.tropGrand.message == "Ce nombre est trop grand.")
        #expect(ErreurSaisie.invalide.message.hasPrefix("Ce n'est pas un nombre que je sais lire."))
    }

    @Test func petitesFractionsDecimalesRestentLisibles() {
        // 999999999/7 × 10⁻⁹ s'écrit 0,999999999/7 : pas de dépassement ici.
        #expect(Normaliseur.analyser("0,999999999/7") == .success(r(999_999_999, 7_000_000_000)))
    }
}

@Suite("Normaliseur : comparaison")
struct ComparaisonTests {
    private func nombre(_ reponse: String, unite: String? = nil) -> Question {
        FabriqueContenu.question("q", notion: "n", reponse: reponse, unite: unite)
    }

    @Test(arguments: [
        ("3/4", "0,75", nil as String?), ("0,8", "4/5", nil), ("2,50", "2,5", nil), ("2500000", "2500000 €", "€"),
        ("2 500 000", "2500000", "€"), ("40 %", "40", "%"), ("12 €", "12", "€"), ("\u{2212}0,75", "-3/4", nil),
        ("12 euros", "12", "€"), ("\u{FF0D}0,75", "\u{2212}3/4", nil),
    ])
    func juste(_ saisie: String, _ reponse: String, _ unite: String?) {
        #expect(Normaliseur.estJuste(saisie: saisie, question: nombre(reponse, unite: unite)) == .success(true))
    }

    @Test(arguments: [
        ("1/3", "0,333333", nil as String?), ("\u{2212}12", "12", nil), ("0,4", "40", "%"), ("18/24", "3/5", nil),
    ])
    func faux(_ saisie: String, _ reponse: String, _ unite: String?) {
        #expect(Normaliseur.estJuste(saisie: saisie, question: nombre(reponse, unite: unite)) == .success(false))
    }

    /// « 30 % » n'est pas juste pour 30 € : l'unité de la question seule est ignorée.
    @Test func uniteDUneAutreQuestionNEstPasIgnoree() {
        #expect(Normaliseur.estJuste(saisie: "30 %", question: nombre("30", unite: "€")) == .failure(.invalide))
        #expect(Normaliseur.estJuste(saisie: "30 €", question: nombre("30", unite: "%")) == .failure(.invalide))
        #expect(Normaliseur.estJuste(saisie: "30 €", question: nombre("30")) == .failure(.invalide))
        #expect(Normaliseur.estJuste(saisie: "30", question: nombre("30", unite: "€")) == .success(true))
        // Une réponse attendue écrite avec une autre unité est illisible : la question n'est jamais juste,
        // et le validateur l'écarte du contenu.
        #expect(Normaliseur.estJuste(saisie: "30", question: nombre("30 %", unite: "€")) == .success(false))
        #expect(ValidateurContenu.motifRejet(nombre("30 %", unite: "€"), notions: ["n"]) == "réponse illisible")
    }

    @Test func saisieInvalideNEstPasComptee() {
        #expect(Normaliseur.estJuste(saisie: "3/", question: nombre("3")) == .failure(.fractionIncomplete))
        #expect(Normaliseur.estJuste(saisie: "", question: nombre("3")) == .failure(.vide))
    }

    @Test func qcmComparaisonExacteQuelQueSoitLOrdre() {
        let choix = ["3x + 2", "3x + 6", "x + 6", "3x + 5"]
        let q = FabriqueContenu.question("qcm", notion: "n", type: .qcm, reponse: "3x + 6", choix: choix)
        var g = GenerateurAleatoire(graine: 7)
        for _ in 0..<5 {
            for c in choix.shuffled(using: &g) {
                #expect(Normaliseur.estJuste(saisie: c, question: q) == .success(c == "3x + 6"))
            }
        }
        #expect(Normaliseur.estJuste(saisie: "3x+6", question: q) == .success(false))
        #expect(Normaliseur.estJuste(saisie: "3x + 6 ", question: q) == .success(false))
    }
}

@Suite("Rationnel")
struct RationnelTests {
    @Test func reduction() {
        #expect(r(6, 8) == r(3, 4))
        #expect(r(6, 8).num == 3 && r(6, 8).den == 4)
    }

    @Test func signeSurLeNumerateur() {
        let x = r(3, -4)
        #expect(x.num == -3 && x.den == 4)
        #expect(r(-3, -4) == r(3, 4))
    }

    @Test func zero() {
        let z = r(0, 7)
        #expect(z.num == 0 && z.den == 1)
        #expect(z == .zero)
    }

    @Test func denominateurNul() {
        #expect(Rationnel(1, 0) == nil)
    }

    @Test func egaliteEtHashCoherents() {
        let a = r(10, 4), b = r(5, 2)
        #expect(a == b)
        #expect(a.hashValue == b.hashValue)
        #expect(Set([a, b, r(-5, -2)]).count == 1)
    }

    @Test func depassementSansPlantage() {
        let grand = Rationnel(entier: Int64.max)
        #expect(grand.multiplie(par: Rationnel(entier: 2)) == nil)
        #expect(Rationnel(1, Int64.max)?.multiplie(par: r(1, 2)) == nil)
        #expect(r(3, 4).divise(par: .zero) == nil)
    }
}

@Suite("Banque de questions")
struct BanqueDeQuestionsTests {
    /// L'instantané, décodé sans assainissement.
    private static var contenuBrut: Contenu {
        guard let contenu = try? Contenu.decodeur().decode(Contenu.self, from: FabriqueContenu.instantane) else {
            preconditionFailure("Instantané illisible")
        }
        return contenu
    }

    /// Toute la banque de l'instantané, décodée sans assainissement.
    private static var banque: [Question] { contenuBrut.automatismes }

    /// Chaque réponse attendue, tapée telle quelle, est jugée juste : aucune question n'est impossible.
    @Test func chaqueReponseAttendueEstJusteContreElleMeme() {
        let contenu = BanqueDeQuestionsTests.contenuBrut
        // Aucune question écartée au décodage : toute la banque est vérifiée, quelle que soit sa taille.
        #expect(contenu.questionsIgnorees == 0)
        let questions = contenu.automatismes
        #expect(!questions.isEmpty)
        for q in questions {
            #expect(Normaliseur.estJuste(saisie: q.reponse, question: q) == .success(true), "\(q.id) : « \(q.reponse) »")
            if q.type == .nombre {
                // Aussi sous sa forme affichée (« 2,50 € », « −3/4 », « 2 400 000 € »).
                let affichee = FormatReponse.attendue(q)
                #expect(Normaliseur.estJuste(saisie: affichee, question: q) == .success(true), "\(q.id) : « \(affichee) »")
            }
        }
    }

    @Test func leValidateurGardeToutesLesQuestions() throws {
        let v = try ValidateurContenu.charger(FabriqueContenu.instantane).get()
        #expect(v.rapport.estVide, "\(v.rapport.retraits)")
        #expect(v.contenu.automatismes.count == BanqueDeQuestionsTests.banque.count)
    }
}
