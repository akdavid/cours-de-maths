import CoreGraphics
import SwiftUI
import Testing
@testable import CoursDeMaths

private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

@Suite("Brouillon")
struct BrouillonTests {
    /// Un trait vertical de haut en bas, à l'abscisse `x`.
    private func tracerVertical(_ b: inout Brouillon, x: CGFloat) {
        b.tracer(p(x, 0), depuis: p(x, 0))
        b.tracer(p(x, 100), depuis: p(x, 0))
        b.terminerGeste()
    }

    @Test func unGesteFaitUnTrait() {
        var b = Brouillon()
        #expect(b.estVide && !b.peutAnnuler)
        b.tracer(p(1, 1), depuis: p(1, 1))
        b.tracer(p(2, 3), depuis: p(1, 1))
        b.tracer(p(4, 5), depuis: p(1, 1))
        b.terminerGeste()
        #expect(b.traits == [[p(1, 1), p(2, 3), p(4, 5)]])
    }

    /// Une virgule : le doigt se pose et se lève sans bouger.
    @Test func unSimpleToucherLaisseUnPoint() {
        var b = Brouillon()
        b.tracer(p(5, 5), depuis: p(5, 5))
        b.terminerGeste()
        #expect(b.traits == [[p(5, 5)]])
        #expect(!ZoneBrouillon.chemin(b.traits[0]).isEmpty)
    }

    @Test func deuxTouchersAuMemeEndroitFontDeuxTraits() {
        var b = Brouillon()
        for _ in 1...2 {
            b.tracer(p(5, 5), depuis: p(5, 5))
            b.terminerGeste()
        }
        #expect(b.traits.count == 2)
    }

    /// Geste interrompu par le système : sa fin n'est jamais signalée, le trait suivant ne s'y raccroche pas.
    @Test func unGesteInterrompuNeRelieDeuxTraits() {
        var b = Brouillon()
        b.tracer(p(1, 1), depuis: p(1, 1))
        b.tracer(p(2, 2), depuis: p(1, 1))
        b.tracer(p(50, 50), depuis: p(50, 50))
        #expect(b.traits == [[p(1, 1), p(2, 2)], [p(50, 50)]])
    }

    @Test func annulerRetireLeDernierTrait() {
        var b = Brouillon()
        b.annuler()
        #expect(b.estVide)
        for x in [10, 20, 30] as [CGFloat] { tracerVertical(&b, x: x) }
        b.annuler()
        #expect(b.traits.count == 2)
        b.annuler()
        b.annuler()
        #expect(b.estVide && !b.peutAnnuler)
    }

    @Test func laGommeRetireSeulementLesTraitsTouches() {
        var b = Brouillon()
        for x in [0, 100, 200] as [CGFloat] { tracerVertical(&b, x: x) }
        // Loin de tout : rien ne change, et il n'y a rien de plus à annuler.
        let avant = b.traits
        b.gommer(p(50, 50), depuis: p(50, 50))
        b.terminerGeste()
        #expect(b.traits == avant)
        // Entre deux points mesurés du trait du milieu : c'est la distance au segment qui compte.
        b.gommer(p(108, 50), depuis: p(108, 50))
        b.terminerGeste()
        #expect(b.traits.count == 2)
        #expect(b.traits.allSatisfy { $0.first?.x != 100 })
    }

    /// Un doigt rapide : deux mesures très éloignées, de part et d'autre des traits.
    @Test func laGommeRapideNeManqueAucunTraitEtSAnnuleDUnCoup() {
        var b = Brouillon()
        for x in [50, 100, 150] as [CGFloat] { tracerVertical(&b, x: x) }
        let avant = b.traits
        b.gommer(p(0, 50), depuis: p(0, 50))
        b.gommer(p(110, 50), depuis: p(0, 50))
        #expect(b.traits.count == 1)
        b.gommer(p(200, 50), depuis: p(0, 50))
        b.terminerGeste()
        #expect(b.estVide)
        b.annuler()
        #expect(b.traits == avant)
    }

    @Test func toutEffacerSAnnule() {
        var b = Brouillon()
        tracerVertical(&b, x: 10)
        let avant = b.traits
        b.toutEffacer()
        #expect(b.estVide && b.peutAnnuler)
        b.annuler()
        #expect(b.traits == avant)
    }
}
