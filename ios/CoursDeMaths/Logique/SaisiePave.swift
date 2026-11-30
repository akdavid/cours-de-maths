import Foundation

/// État du pavé numérique personnalisé.
/// Le texte garde « − » (U+2212) et « , » pour l'affichage.
struct SaisiePave: Sendable, Hashable {
    enum Touche: Sendable, Hashable {
        case chiffre(Int)
        case virgule
        case moins
        case fraction
        case effacer
        case toutEffacer
    }

    static let longueurMax = 12
    static let signeMoins = "\u{2212}"

    private(set) var texte: String

    init(texte: String = "") {
        self.texte = texte
    }

    /// La part en cours de saisie : après « / » s'il y en a un.
    private var partCourante: Substring {
        if let i = texte.lastIndex(of: "/") {
            return texte[texte.index(after: i)...]
        }
        return texte[...]
    }

    private var longueur: Int { texte.count }
    private var partEstZero: Bool { partCourante == "0" || partCourante == "\u{2212}0" }

    var peutChiffre: Bool { longueur < SaisiePave.longueurMax || partEstZero }

    var peutVirgule: Bool {
        guard !partCourante.contains(",") else { return false }
        let ajout = (partCourante.isEmpty || partCourante == "\u{2212}") ? 2 : 1
        return longueur + ajout <= SaisiePave.longueurMax
    }

    var peutMoins: Bool {
        (texte.isEmpty || texte.hasSuffix("/")) && longueur < SaisiePave.longueurMax
    }

    var peutFraction: Bool {
        guard !texte.contains("/"), let dernier = texte.last else { return false }
        return dernier.isASCII && dernier.isNumber && longueur < SaisiePave.longueurMax
    }

    var peutEffacer: Bool { !texte.isEmpty }
    var peutValider: Bool { !texte.isEmpty }
    var estVide: Bool { texte.isEmpty }

    func estPermise(_ touche: Touche) -> Bool {
        switch touche {
        case .chiffre: peutChiffre
        case .virgule: peutVirgule
        case .moins: peutMoins
        case .fraction: peutFraction
        case .effacer, .toutEffacer: peutEffacer
        }
    }

    /// Applique une touche. Renvoie false si elle est interdite dans l'état courant.
    @discardableResult
    mutating func taper(_ touche: Touche) -> Bool {
        guard estPermise(touche) else { return false }
        switch touche {
        case .chiffre(let n):
            guard (0...9).contains(n) else { return false }
            if partEstZero { texte.removeLast() }
            texte.append(String(n))
        case .virgule:
            if partCourante.isEmpty || partCourante == "\u{2212}" {
                texte.append("0,")
            } else {
                texte.append(",")
            }
        case .moins:
            texte.append(SaisiePave.signeMoins)
        case .fraction:
            texte.append("/")
        case .effacer:
            texte.removeLast()
        case .toutEffacer:
            texte = ""
        }
        return true
    }

    mutating func effacer() { taper(.effacer) }
    mutating func toutEffacer() { taper(.toutEffacer) }
}
