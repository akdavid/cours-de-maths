import Foundation

/// Mise en forme française des réponses : « 2 500 000 € », « −12 », « 3/4 », « 0,35 », « 2,50 € ».
enum FormatReponse {
    /// Espace fine insécable entre les milliers.
    static let espaceMilliers: Character = "\u{202F}"
    /// Espace insécable avant l'unité.
    static let espaceUnite = "\u{00A0}"

    /// La réponse attendue telle qu'on l'affiche : le texte exact du choix pour un qcm,
    /// le nombre mis en forme (avec son unité) pour une question « nombre ».
    static func attendue(_ question: Question) -> String {
        switch question.type {
        case .qcm, .inconnu: question.reponse
        case .nombre: afficher(reponse: question.reponse, unite: question.unite)
        }
    }

    /// Un nombre mis en forme, suivi de son unité. Un montant en euros a toujours 2 décimales
    /// quand il en a : « 2,50 € » et non « 2,5 € ».
    static func afficher(reponse: String, unite: String?) -> String {
        guard let unite = unite.map(Normaliseur.rogner), !unite.isEmpty else { return formaterNombre(reponse) }
        return formaterNombre(reponse, centimes: estEuro(unite)) + espaceUnite + unite
    }

    static func afficherSaisie(_ saisie: String) -> String {
        formaterNombre(saisie)
    }

    /// Vrai si la forme tapée diffère de la forme attendue (pour « Ta réponse X est bien égale à Y »).
    /// Les zéros en fin de partie décimale ne comptent pas : « 7,50 » et « 7,5 » ont la même forme.
    static func formeDifferente(saisie: String, reponse: String) -> Bool {
        sansZerosFinaux(afficherSaisie(saisie)) != sansZerosFinaux(formaterNombre(reponse))
    }

    static func formaterNombre(_ brut: String, centimes: Bool = false) -> String {
        var s = String(Normaliseur.rogner(brut).filter { !Normaliseur.blancs.contains($0) })
        s = String(s.map { c -> Character in
            if c == "-" || Normaliseur.signesMoins.contains(c) { return "\u{2212}" }
            return c == "." ? "," : c
        })
        if s.contains("/") { return s }

        var signe = ""
        if s.hasPrefix("\u{2212}") {
            signe = "\u{2212}"
            s.removeFirst()
        } else if s.hasPrefix("+") {
            s.removeFirst()
        }
        let morceaux = s.split(separator: ",", omittingEmptySubsequences: false)
        guard morceaux.count <= 2, let entiere = morceaux.first,
              !entiere.isEmpty, entiere.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return signe + s
        }
        var groupee = ""
        for (i, c) in entiere.reversed().enumerated() {
            if i > 0, i % 3 == 0 { groupee.append(espaceMilliers) }
            groupee.append(c)
        }
        groupee = String(groupee.reversed())
        if morceaux.count == 2 {
            var decimales = String(morceaux[1])
            if centimes, decimales.count == 1 { decimales += "0" }
            return signe + groupee + "," + decimales
        }
        return signe + groupee
    }

    private static func estEuro(_ unite: String) -> Bool {
        Normaliseur.estEuro(unite)
    }

    /// « 7,50 » → « 7,5 » ; « 5,00 » et « 5, » → « 5 ». Les fractions restent telles quelles.
    private static func sansZerosFinaux(_ s: String) -> String {
        guard !s.contains("/"), s.contains(",") else { return s }
        var t = s
        while t.hasSuffix("0") { t.removeLast() }
        if t.hasSuffix(",") { t.removeLast() }
        return t
    }
}
