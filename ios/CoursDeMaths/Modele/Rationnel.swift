import Foundation

/// Un nombre rationnel exact, toujours réduit, dénominateur strictement positif.
/// Zéro s'écrit 0/1. Les opérations renvoient nil en cas de dépassement.
struct Rationnel: Sendable, Hashable, CustomStringConvertible {
    let num: Int64
    let den: Int64

    /// Crée et réduit `num/den`. Renvoie nil si `den` vaut 0 ou en cas de dépassement.
    init?(_ num: Int64, _ den: Int64) {
        guard den != 0, num != .min, den != .min else { return nil }
        if num == 0 {
            self.num = 0
            self.den = 1
            return
        }
        let g = Rationnel.pgcd(num, den)
        var n = num / g
        var d = den / g
        if d < 0 {
            n = -n
            d = -d
        }
        self.num = n
        self.den = d
    }

    init(entier: Int64) {
        num = entier == .min ? .min + 1 : entier
        den = 1
    }

    static let zero = Rationnel(entier: 0)

    var estNul: Bool { num == 0 }

    var description: String { den == 1 ? "\(num)" : "\(num)/\(den)" }

    /// PGCD positif (pgcd(0, 0) = 1 pour éviter une division par zéro).
    static func pgcd(_ a: Int64, _ b: Int64) -> Int64 {
        var x = a.magnitude
        var y = b.magnitude
        while y != 0 {
            (x, y) = (y, x % y)
        }
        if x == 0 { return 1 }
        return Int64(clamping: x)
    }

    /// self × autre, sans dépassement (nil sinon).
    func multiplie(par autre: Rationnel) -> Rationnel? {
        let g1 = Rationnel.pgcd(num, autre.den)
        let g2 = Rationnel.pgcd(autre.num, den)
        let (n, o1) = (num / g1).multipliedReportingOverflow(by: autre.num / g2)
        let (d, o2) = (den / g2).multipliedReportingOverflow(by: autre.den / g1)
        guard !o1, !o2 else { return nil }
        return Rationnel(n, d)
    }

    /// self ÷ autre. Nil si `autre` est nul ou en cas de dépassement.
    func divise(par autre: Rationnel) -> Rationnel? {
        guard !autre.estNul else { return nil }
        guard let inverse = Rationnel(autre.den, autre.num) else { return nil }
        return multiplie(par: inverse)
    }
}
