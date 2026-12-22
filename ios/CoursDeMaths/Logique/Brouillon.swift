import CoreGraphics

/// Le brouillon d'une question : des traits au doigt, une gomme et une annulation.
/// Rien n'est enregistré, et rien ne compte dans la réponse : il disparaît à la question suivante.
struct Brouillon: Sendable, Equatable {
    /// Un geste du doigt, du poser au lever.
    private struct Geste: Sendable, Equatable {
        var debut: CGPoint
        var dernier: CGPoint
        var gomme: Bool
        /// La gomme a déjà retiré un trait pendant ce geste : l'annulation rendra tout le geste d'un coup.
        var aRetire = false
    }

    /// Les traits, du plus ancien au plus récent : pour chacun, les points suivis par le doigt.
    private(set) var traits: [[CGPoint]] = []
    /// Les traits avant chaque action (trait, coup de gomme, tout effacer), pour l'annulation.
    private var historique: [[[CGPoint]]] = []
    private var geste: Geste?

    var estVide: Bool { traits.isEmpty }
    var peutAnnuler: Bool { !historique.isEmpty }

    /// Le doigt est en `point`, après s'être posé en `debut`. Un nouveau `debut` ouvre un nouveau trait,
    /// même si la fin du précédent n'a jamais été signalée (geste interrompu par le système).
    mutating func tracer(_ point: CGPoint, depuis debut: CGPoint) {
        if geste?.debut != debut || geste?.gomme != false {
            historique.append(traits)
            traits.append([debut])
            geste = Geste(debut: debut, dernier: debut, gomme: false)
        }
        guard point != geste?.dernier else { return }
        traits[traits.count - 1].append(point)
        geste?.dernier = point
    }

    /// La gomme passe en `point`, après s'être posée en `debut` : elle retire en entier chaque trait
    /// qui passe à moins de `rayon` de son chemin.
    mutating func gommer(_ point: CGPoint, depuis debut: CGPoint, rayon: CGFloat = 14) {
        if geste?.debut != debut || geste?.gomme != true {
            geste = Geste(debut: debut, dernier: debut, gomme: true)
        }
        let depart = geste?.dernier ?? debut
        let restants = traits.filter { !Brouillon.touche($0, de: depart, a: point, rayon: rayon) }
        if restants.count < traits.count {
            if geste?.aRetire == false {
                historique.append(traits)
                geste?.aRetire = true
            }
            traits = restants
        }
        geste?.dernier = point
    }

    /// Le doigt se lève.
    mutating func terminerGeste() {
        geste = nil
    }

    /// Revient avant la dernière action.
    mutating func annuler() {
        geste = nil
        if let avant = historique.popLast() { traits = avant }
    }

    /// Efface tous les traits ; l'annulation les rend.
    mutating func toutEffacer() {
        geste = nil
        guard !traits.isEmpty else { return }
        historique.append(traits)
        traits = []
    }

    // MARK: Géométrie de la gomme

    /// Le trait passe-t-il à moins de `rayon` du chemin de la gomme, de `depart` à `arrivee` ?
    /// Un doigt rapide saute des dizaines de points entre deux mesures : le chemin est parcouru par
    /// petits pas, pour ne manquer aucun trait.
    private static func touche(_ trait: [CGPoint], de depart: CGPoint, a arrivee: CGPoint, rayon: CGFloat) -> Bool {
        let longueur = distance(depart, arrivee)
        let pas = max(1, Int((longueur / max(rayon / 2, 1)).rounded(.up)))
        for k in 0...pas {
            let t = CGFloat(k) / CGFloat(pas)
            let position = CGPoint(x: depart.x + (arrivee.x - depart.x) * t,
                                   y: depart.y + (arrivee.y - depart.y) * t)
            if distance(position, auTrait: trait) <= rayon { return true }
        }
        return false
    }

    private static func distance(_ p: CGPoint, auTrait trait: [CGPoint]) -> CGFloat {
        guard let premier = trait.first else { return .infinity }
        var mini = distance(p, premier)
        for (a, b) in zip(trait, trait.dropFirst()) {
            mini = min(mini, distance(p, duSegment: a, b))
        }
        return mini
    }

    private static func distance(_ p: CGPoint, duSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let carre = dx * dx + dy * dy
        guard carre > 0 else { return distance(p, a) }
        let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / carre, 0), 1)
        return distance(p, CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }
}
