import Foundation

/// Transforme une écriture mathématique Unicode en texte lu par VoiceOver.
enum LecteurMaths {
    private static let exposants: [Character: String] = [
        "⁰": "0", "¹": "1", "²": "2", "³": "3", "⁴": "4", "⁵": "5", "⁶": "6", "⁷": "7", "⁸": "8", "⁹": "9",
        "⁻": "moins ", "⁺": "plus ", "ⁿ": "n",
    ]
    private static let indices: [Character: String] = [
        "₀": "0", "₁": "1", "₂": "2", "₃": "3", "₄": "4", "₅": "5", "₆": "6", "₇": "7", "₈": "8", "₉": "9",
        "₊": " plus ", "₋": " moins ", "ₙ": "n", "ₖ": "k", "ₚ": "p",
    ]

    static func texteOral(_ texte: String) -> String {
        let c = Array(texte)
        var sortie = ""
        var i = 0
        while i < c.count {
            let ch = c[i]
            if exposants[ch] != nil {
                var j = i
                var lu = ""
                while j < c.count, let v = exposants[c[j]] {
                    lu += v
                    j += 1
                }
                let brut = String(c[i..<j])
                let baseDix = chiffresFinaux(de: sortie) == "10"
                if !baseDix && brut == "²" {
                    sortie += " au carré"
                } else if !baseDix && brut == "³" {
                    sortie += " au cube"
                } else {
                    sortie += " puissance " + lu
                }
                i = j
                continue
            }
            if indices[ch] != nil {
                var j = i
                var lu = ""
                while j < c.count, let v = indices[c[j]] {
                    lu += v
                    j += 1
                }
                sortie += " indice " + lu
                i = j
                continue
            }
            switch ch {
            case "×": sortie += " fois "
            case "÷": sortie += " divisé par "
            case "\u{2212}": sortie += " moins "
            case "=": sortie += " égale "
            case ";": sortie += ","
            case "/":
                let avant = i > 0 ? c[i - 1] : " "
                let apres = i + 1 < c.count ? c[i + 1] : " "
                let avantOK = avant.isNumber || avant == ")"
                let apresOK = apres.isNumber || apres == "\u{2212}" || apres == "("
                if avantOK && apresOK {
                    sortie += " sur "
                } else {
                    sortie.append(ch)
                }
            default:
                sortie.append(ch)
            }
            i += 1
        }
        return nettoyer(sortie)
    }

    /// Lecture orale de la saisie du pavé : « moins 12 », « 3 sur 4 », « 0 virgule 75 ».
    static func saisieOrale(_ saisie: String) -> String {
        guard !saisie.isEmpty else { return "vide" }
        var sortie = ""
        for ch in saisie {
            switch ch {
            case "\u{2212}", "-": sortie += " moins "
            case "/": sortie += " sur "
            case ",": sortie += " virgule "
            default: sortie.append(ch)
            }
        }
        return nettoyer(sortie)
    }

    private static func chiffresFinaux(de s: String) -> String {
        var chiffres = ""
        for ch in s.reversed() {
            guard ch.isASCII, ch.isNumber else { break }
            chiffres.insert(ch, at: chiffres.startIndex)
        }
        return chiffres
    }

    private static func nettoyer(_ s: String) -> String {
        var t = s
        while t.contains("  ") { t = t.replacingOccurrences(of: "  ", with: " ") }
        t = t.replacingOccurrences(of: "( ", with: "(")
        t = t.replacingOccurrences(of: " )", with: ")")
        t = t.replacingOccurrences(of: " ,", with: ",")
        t = t.replacingOccurrences(of: " .", with: ".")
        return t.trimmingCharacters(in: .whitespaces)
    }
}
