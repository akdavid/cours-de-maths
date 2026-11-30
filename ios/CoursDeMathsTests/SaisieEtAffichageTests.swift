import Foundation
import SwiftUI
import Testing
@testable import CoursDeMaths

private func saisie(_ touches: [SaisiePave.Touche]) -> SaisiePave {
    var s = SaisiePave()
    for t in touches { s.taper(t) }
    return s
}

@Suite("Pavé numérique")
struct SaisiePaveTests {
    @Test func moinsPermisAVideEtApresFraction() {
        var s = SaisiePave()
        #expect(s.peutMoins)
        s.taper(.moins)
        #expect(s.texte == "\u{2212}")
        s.taper(.chiffre(3))
        #expect(!s.peutMoins)
        let accepteMoins = s.taper(.moins)
        #expect(!accepteMoins)
        s.taper(.fraction)
        #expect(s.peutMoins)
        s.taper(.moins)
        s.taper(.chiffre(4))
        #expect(s.texte == "\u{2212}3/\u{2212}4")
    }

    @Test func virguleAVideDonneZeroVirgule() {
        var s = SaisiePave()
        s.taper(.virgule)
        #expect(s.texte == "0,")
        #expect(!s.peutVirgule)
        let accepteVirgule = s.taper(.virgule)
        #expect(!accepteVirgule)
        s.taper(.chiffre(5))
        #expect(s.texte == "0,5")
    }

    @Test func virguleApresMoins() {
        let s = saisie([.moins, .virgule, .chiffre(5)])
        #expect(s.texte == "\u{2212}0,5")
    }

    @Test func virguleDansLeDenominateur() {
        let s = saisie([.chiffre(1), .fraction, .virgule, .chiffre(5)])
        #expect(s.texte == "1/0,5")
    }

    @Test func fractionRefuseeAVideApresVirguleEtEnDouble() {
        #expect(!SaisiePave().peutFraction)
        #expect(!saisie([.chiffre(3), .virgule]).peutFraction)
        let s = saisie([.chiffre(3), .fraction, .chiffre(4)])
        #expect(!s.peutFraction)
        #expect(saisie([.chiffre(3)]).peutFraction)
        #expect(!saisie([.moins]).peutFraction)
    }

    @Test func zeroInitialRemplace() {
        #expect(saisie([.chiffre(0), .chiffre(5)]).texte == "5")
        #expect(saisie([.moins, .chiffre(0), .chiffre(5)]).texte == "\u{2212}5")
        #expect(saisie([.chiffre(3), .fraction, .chiffre(0), .chiffre(4)]).texte == "3/4")
        #expect(saisie([.chiffre(1), .chiffre(0), .chiffre(5)]).texte == "105")
        #expect(saisie([.chiffre(0), .virgule, .chiffre(0), .chiffre(5)]).texte == "0,05")
    }

    @Test func longueurLimiteeA12() {
        var s = SaisiePave()
        for _ in 0..<20 { s.taper(.chiffre(7)) }
        #expect(s.texte.count == SaisiePave.longueurMax)
        #expect(!s.peutVirgule)
        #expect(!s.peutFraction)
    }

    @Test func effacerEtToutEffacer() {
        var s = saisie([.chiffre(1), .chiffre(2), .fraction])
        s.effacer()
        #expect(s.texte == "12")
        s.toutEffacer()
        #expect(s.texte.isEmpty)
        #expect(!s.peutEffacer)
        let accepteEffacer = s.taper(.effacer)
        #expect(!accepteEffacer)
    }

    @Test func peutValiderSuitLeTexte() {
        var s = SaisiePave()
        #expect(!s.peutValider)
        s.taper(.chiffre(4))
        #expect(s.peutValider)
        s.effacer()
        #expect(!s.peutValider)
    }

    @Test func saisieDuPaveLueParLeNormaliseur() {
        let s = saisie([.moins, .chiffre(3), .fraction, .chiffre(4)])
        #expect(Normaliseur.analyser(s.texte) == .success(Rationnel(-3, 4)!))
        let v = saisie([.virgule, .chiffre(7), .chiffre(5)])
        #expect(Normaliseur.analyser(v.texte) == .success(Rationnel(3, 4)!))
    }
}

@Suite("Affichage des réponses")
struct FormatReponseTests {
    @Test func milliersEtUnite() {
        #expect(FormatReponse.afficher(reponse: "2500000", unite: "€") == "2\u{202F}500\u{202F}000\u{00A0}€")
        #expect(FormatReponse.afficher(reponse: "1000", unite: nil) == "1\u{202F}000")
        #expect(FormatReponse.afficher(reponse: "7,50", unite: "€") == "7,50\u{00A0}€")
    }

    @Test func montantsEnEurosADeuxDecimales() {
        #expect(FormatReponse.afficher(reponse: "7,5", unite: "€") == "7,50\u{00A0}€")
        #expect(FormatReponse.afficher(reponse: "2,5", unite: "€") == "2,50\u{00A0}€")
        #expect(FormatReponse.afficher(reponse: "30", unite: "€") == "30\u{00A0}€")
        #expect(FormatReponse.afficher(reponse: "1,25", unite: "h") == "1,25\u{00A0}h")
        #expect(FormatReponse.afficher(reponse: "1,5", unite: "h") == "1,5\u{00A0}h")
        #expect(FormatReponse.afficher(reponse: "1,5", unite: nil) == "1,5")
    }

    @Test func reponseAttendueDUnQcmTelleQuelle() {
        let qcm = Question(id: "q", notion: "n", enonce: "Développe 3(x + 2).", type: .qcm, reponse: "3x + 6",
                           choix: ["3x + 2", "3x + 6"], explication: "e")
        #expect(FormatReponse.attendue(qcm) == "3x + 6")
        let rangement = Question(id: "r", notion: "n", enonce: "Range.", type: .qcm, reponse: "0,405 ; 0,45 ; 0,5 ; 0,54",
                                 choix: ["0,405 ; 0,45 ; 0,5 ; 0,54", "0,5 ; 0,45 ; 0,405 ; 0,54"], explication: "e")
        #expect(FormatReponse.attendue(rangement) == "0,405 ; 0,45 ; 0,5 ; 0,54")
        #expect(LecteurMaths.texteOral(FormatReponse.attendue(rangement)) == "0,405, 0,45, 0,5, 0,54")
        let nombre = Question(id: "m", notion: "n", enonce: "Combien ?", type: .nombre, reponse: "2,5", unite: "€",
                              explication: "e")
        #expect(FormatReponse.attendue(nombre) == "2,50\u{00A0}€")
    }

    @Test func signeEtVirgule() {
        #expect(FormatReponse.afficher(reponse: "-5", unite: nil) == "\u{2212}5")
        #expect(FormatReponse.afficher(reponse: "0.35", unite: nil) == "0,35")
        #expect(FormatReponse.afficher(reponse: "3/4", unite: nil) == "3/4")
        #expect(FormatReponse.afficher(reponse: "-3/4", unite: nil) == "\u{2212}3/4")
        #expect(FormatReponse.afficher(reponse: "433", unite: nil) == "433")
    }

    @Test func messageEstBienEgaleSeulementSiLaFormeDiffere() {
        #expect(FormatReponse.formeDifferente(saisie: "0,75", reponse: "3/4"))
        #expect(FormatReponse.formeDifferente(saisie: "6/8", reponse: "3/4"))
        #expect(!FormatReponse.formeDifferente(saisie: "12", reponse: "12"))
        #expect(!FormatReponse.formeDifferente(saisie: "\u{2212}5", reponse: "−5"))
        #expect(!FormatReponse.formeDifferente(saisie: "2500000", reponse: "2500000"))
        #expect(!FormatReponse.formeDifferente(saisie: "0,35", reponse: "0,35"))
        // Les zéros finaux ne font pas une autre forme : « 7,50 » pour 7,5 €.
        #expect(!FormatReponse.formeDifferente(saisie: "7,50", reponse: "7,5"))
        #expect(!FormatReponse.formeDifferente(saisie: "2,50", reponse: "2,5"))
        #expect(!FormatReponse.formeDifferente(saisie: "5,", reponse: "5"))
        #expect(!FormatReponse.formeDifferente(saisie: "5,00", reponse: "5"))
        #expect(FormatReponse.formeDifferente(saisie: "15/2", reponse: "7,5"))
        #expect(FormatReponse.formeDifferente(saisie: "5/4", reponse: "1,25"))
        #expect(FormatReponse.formeDifferente(saisie: "50", reponse: "5"))
    }

    @Test func espacesInsecablesAvantLesUnites() {
        #expect(Typographie.insecables("Calcule 20 % de 150 €.") == "Calcule 20\u{00A0}% de 150\u{00A0}€.")
        #expect(Typographie.insecables("1 h 15 min") == "1\u{00A0}h 15\u{00A0}min")
        #expect(Typographie.insecables("3 kg de pommes") == "3\u{00A0}kg de pommes")
        // Pas d'unité : « heures » et « hommes » ne sont pas des symboles.
        #expect(Typographie.insecables("Calcule 3 × 5 et 2 heures") == "Calcule 3\u{00A0}×\u{00A0}5 et 2 heures")
        #expect(Typographie.insecables("les 3 hommes") == "les 3 hommes")
        #expect(Typographie.nombreDEspacesSecables("7,50 € et 20 %") == 2)
        #expect(Typographie.nombreDEspacesSecables("7,50\u{00A0}€") == 0)
        // Les opérateurs ne comptent pas dans le contrôle du contenu : l'app s'en charge à l'affichage.
        #expect(Typographie.nombreDEspacesSecables("3 × 5 = 15") == 0)
    }

    /// Une opération ne se coupe pas : ni « 3 × » / « 5 = 15 », ni « 7 + 15 = » / « 22 ».
    @Test func espacesInsecablesAutourDesOperateurs() {
        let nb = "\u{00A0}"
        #expect(Typographie.insecables("3 × 5 = 15, puis 7 + 15 = 22")
            == "3\(nb)×\(nb)5\(nb)=\(nb)15, puis 7\(nb)+\(nb)15\(nb)=\(nb)22")
        #expect(Typographie.insecables("Calcule 35 ÷ 100.") == "Calcule 35\(nb)÷\(nb)100.")
        #expect(Typographie.insecables("Calcule (−6) × (−5).") == "Calcule (−6)\(nb)×\(nb)(−5).")
        #expect(Typographie.insecables("Développe 4(x − 3).") == "Développe 4(x\(nb)−\(nb)3).")
        #expect(Typographie.insecables("x + 6") == "x\(nb)+\(nb)6")
        #expect(Typographie.insecables("7 - 3 = 4") == "7\(nb)-\(nb)3\(nb)=\(nb)4")
        // Le signe d'un nombre négatif reste collé : « = −5 » ne se coupe pas non plus.
        #expect(Typographie.insecables("x = −5") == "x\(nb)=\(nb)−5")
        // Entre des mots, ce n'est pas une opération.
        #expect(Typographie.insecables("le prix + la taxe") == "le prix + la taxe")
        #expect(Typographie.insecables("2 et 3 font 5") == "2 et 3 font 5")
        // Unités et opérateurs ensemble.
        #expect(Typographie.insecables("150 € × 20 % = 30 €")
            == "150\(nb)€\(nb)×\(nb)20\(nb)%\(nb)=\(nb)30\(nb)€")
    }

    /// Un calcul enchaîné trop long pour une ligne se coupe avant « = », puis avant « + » ou « − ».
    @Test func longCalculCoupeAvantLEgal() {
        let nb = "\u{00A0}"
        #expect(Typographie.insecables("8 × 2 + 10 × 5 + 14 × 3 = 16 + 50 + 42 = 108.")
            == "8\(nb)×\(nb)2 +\(nb)10\(nb)×\(nb)5 +\(nb)14\(nb)×\(nb)3 =\(nb)16\(nb)+\(nb)50\(nb)+\(nb)42 =\(nb)108.")
    }

    /// Une chaîne de « × » trop longue se coupe avant « × », entre les parenthèses d'abord.
    @Test func longueChaineDeMultiplications() {
        let nb = "\u{00A0}"
        #expect(Typographie.insecables("Calcule (6 × 10⁵) × (4 × 10⁻²).")
            == "Calcule (6\(nb)×\(nb)10⁵) ×\(nb)(4\(nb)×\(nb)10⁻²).")
        #expect(Typographie.insecables("Calcule (6 × 10⁵) × (4 × 10⁻²).", longueurMax: 12)
            == "Calcule (6\(nb)×\(nb)10⁵) ×\(nb)(4 ×\(nb)10⁻²).")
        #expect(Typographie.insecables("Calcule (−7) × 3 × (−2) × (−1).")
            == "Calcule (−7) ×\(nb)3 ×\(nb)(−2) ×\(nb)(−1).")
        // Hors parenthèses d'abord : « ÷ » avant les « − » des parenthèses.
        #expect(Typographie.insecables("(yB − yA) ÷ (xB − xA)")
            == "(yB\(nb)−\(nb)yA) ÷\(nb)(xB\(nb)−\(nb)xA)")
        // Un calcul court reste entier dès qu'il tient dans la limite.
        #expect(Typographie.insecables("3 × 5 = 15", longueurMax: 12) == "3\(nb)×\(nb)5\(nb)=\(nb)15")
    }

    /// Tailles d'accessibilité : seules les unités restent collées, un calcul se coupe à n'importe quelle espace.
    @Test func taillesDAccessibilite() {
        let nb = "\u{00A0}"
        #expect(Typographie.insecables("Calcule (−7) × 3 × (−2) × (−1).", longueurMax: nil)
            == "Calcule (−7) × 3 × (−2) × (−1).")
        #expect(Typographie.insecables("150 € × 20 % = 30 €", longueurMax: nil) == "150\(nb)€ × 20\(nb)% = 30\(nb)€")
        #expect(Typographie.longueurMax(pour: .xSmall) == Typographie.longueurMaxInsecable)
        #expect(Typographie.longueurMax(pour: .large) == Typographie.longueurMaxInsecable)
        #expect(Typographie.longueurMax(pour: .xLarge) == Typographie.longueurMaxGrandTexte)
        #expect(Typographie.longueurMax(pour: .xxxLarge) == Typographie.longueurMaxGrandTexte)
        #expect(Typographie.longueurMax(pour: .accessibility1) == nil)
        #expect(Typographie.longueurMax(pour: .accessibility5) == nil)
    }

    /// Monômes et fonctions : « ax + b », « f(x) = 2x + 5 » ne se coupent pas non plus. Les mots, si.
    @Test func monomesEtFonctions() {
        let nb = "\u{00A0}"
        #expect(Typographie.insecables("sous la forme ax + b.") == "sous la forme ax\(nb)+\(nb)b.")
        #expect(Typographie.insecables("la forme ax² + bx + c.") == "la forme ax²\(nb)+\(nb)bx\(nb)+\(nb)c.")
        #expect(Typographie.insecables("f(x) = 2x + 5") == "f(x)\(nb)=\(nb)2x\(nb)+\(nb)5")
        #expect(Typographie.insecables("C(x) = 3x + 200") == "C(x)\(nb)=\(nb)3x\(nb)+\(nb)200")
        #expect(["C'(x)", "P_A(B)", "(xB", "yA)", "mx"].allSatisfy(Typographie.estTermeCourt))
        #expect(!Typographie.estTermeCourt("signe") && !Typographie.estTermeCourt("prix"))
        #expect(Typographie.insecables("Mets un signe − si c'est une baisse.") == "Mets un signe − si c'est une baisse.")
        // La réponse attendue passe aussi par là (panneau de retour, bilan).
        #expect(Typographie.insecables("Réponse attendue\(nb): 4x − 12") == "Réponse attendue\(nb): 4x\(nb)−\(nb)12")
    }

    /// Dans toute la banque, aucun bloc insécable ne dépasse la limite de sa taille de texte, sauf s'il
    /// n'a plus d'opérateur où couper (« = 2 400 000 € »). Aux tailles d'accessibilité, une espace
    /// insécable ne précède qu'une unité.
    @Test func instantaneSansMorceauInsecableTropLong() throws {
        let contenu = try ValidateurContenu.charger(FabriqueContenu.instantane).get().contenu
        let nb: Character = "\u{00A0}"
        let operateurs: Set<Character> = ["=", "+", "\u{2212}", "-", "×", "÷"]
        /// Un opérateur isolé après le début du bloc : il reste un endroit où couper.
        func coupable(_ bloc: [Character]) -> Bool {
            bloc.indices.dropFirst().contains { i in
                operateurs.contains(bloc[i]) && bloc[i - 1] == nb && i + 1 < bloc.count && bloc[i + 1] == nb
            }
        }
        for q in contenu.automatismes {
            for texte in [q.enonce, q.explication, FormatReponse.attendue(q)] + (q.choix ?? []) {
                // Taille par défaut : aucun morceau, mot ou calcul, ne dépasse la limite.
                let plusLong = Typographie.insecables(texte).split(separator: " ").map(\.count).max() ?? 0
                #expect(plusLong <= Typographie.longueurMaxInsecable, "\(q.id) : « \(texte) »")
                // Grand texte : un bloc plus long que la limite n'a plus d'opérateur où couper.
                let grand = Typographie.insecables(texte, longueurMax: Typographie.longueurMaxGrandTexte)
                for bloc in grand.split(separator: " ") where bloc.count > Typographie.longueurMaxGrandTexte {
                    #expect(!coupable(Array(bloc)), "\(q.id) : « \(bloc) »")
                }
                // Tailles d'accessibilité.
                let accessible = Array(Typographie.insecables(texte, longueurMax: nil))
                for i in accessible.indices where accessible[i] == nb {
                    let voisins = [i - 1, i + 1].filter(accessible.indices.contains).map { accessible[$0] }
                    #expect(!voisins.contains(where: operateurs.contains), "\(q.id) : « \(texte) »")
                }
            }
        }
    }

    @Test func instantaneSansEspaceSecableAvantUneUnite() throws {
        let contenu = try ValidateurContenu.charger(FabriqueContenu.instantane).get().contenu
        #expect(ValidateurContenu.questionsAvecEspacesSecables(contenu).isEmpty)
    }
}

@Suite("Lecteur maths (VoiceOver)")
struct LecteurMathsTests {
    @Test(arguments: [
        ("Calcule (−3) × (−4).", "Calcule (moins 3) fois (moins 4)."),
        ("10⁻²", "10 puissance moins 2"),
        ("10³", "10 puissance 3"),
        ("x²", "x au carré"),
        ("x³", "x au cube"),
        ("uₙ₊₁", "u indice n plus 1"),
        ("u₀", "u indice 0"),
        ("3/4", "3 sur 4"),
        ("Calcule 35 ÷ 100.", "Calcule 35 divisé par 100."),
        ("3 × x = 3x", "3 fois x égale 3x"),
        ("0,5 ; 0,45", "0,5, 0,45"),
    ])
    func lecture(_ ecrit: String, _ lu: String) {
        #expect(LecteurMaths.texteOral(ecrit) == lu)
    }

    @Test func saisieOrale() {
        #expect(LecteurMaths.saisieOrale("\u{2212}12") == "moins 12")
        #expect(LecteurMaths.saisieOrale("3/4") == "3 sur 4")
        #expect(LecteurMaths.saisieOrale("0,75") == "0 virgule 75")
    }
}
