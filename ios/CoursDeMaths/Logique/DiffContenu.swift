import Foundation

/// Ce qu'apporte un nouveau contenu par rapport à l'ancien.
struct DiffContenu: Sendable, Hashable {
    var nouvellesQuestions: Int
    var nouvellesFiches: Int

    var estVide: Bool { nouvellesQuestions == 0 && nouvellesFiches == 0 }

    static func entre(_ ancien: Contenu, _ nouveau: Contenu) -> DiffContenu {
        let anciennesQuestions = Set(ancien.automatismes.map(\.id))
        let questions = nouveau.automatismes.filter { !anciennesQuestions.contains($0.id) }.count

        let anciennesFiches = Set(ancien.seances.filter(\.aUneFiche).map(\.numero))
        var fiches = nouveau.seances.filter { $0.aUneFiche && !anciennesFiches.contains($0.numero) }.count

        let anciensDocuments = Set(ancien.seances.flatMap { s in s.documents.map { "\(s.numero)|\($0.titre)" } })
        fiches += nouveau.seances.flatMap { s in s.documents.map { "\(s.numero)|\($0.titre)" } }
            .filter { !anciensDocuments.contains($0) }.count

        return DiffContenu(nouvellesQuestions: questions, nouvellesFiches: fiches)
    }

    /// « Nouveau contenu : 12 questions et 1 fiche en plus. »
    var message: String {
        guard !estVide else { return "Le contenu est à jour." }
        var morceaux: [String] = []
        if nouvellesQuestions > 0 { morceaux.append(FormatDate.pluriel(nouvellesQuestions, "question")) }
        if nouvellesFiches > 0 { morceaux.append(FormatDate.pluriel(nouvellesFiches, "fiche")) }
        return "Nouveau contenu\u{00A0}: " + morceaux.joined(separator: " et ") + " en plus."
    }
}
