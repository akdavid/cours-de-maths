import Foundation

/// Le message que l'élève envoie au prof depuis la carte « À faire », avec l'app de son choix.
enum MessageProf {
    static func texte(consignes: [String], faites: Set<String>) -> String {
        let n = consignes.filter(faites.contains).count
        let titre = n == consignes.count ? "Maths\u{00A0}: j'ai tout fait\u{00A0}!"
            : "Maths\u{00A0}: j'ai fait \(FormatDate.pluriel(n, "consigne")) sur \(consignes.count)."
        return ([titre] + consignes.map { (faites.contains($0) ? "✅ " : "⬜️ ") + $0 }).joined(separator: "\n")
    }
}
