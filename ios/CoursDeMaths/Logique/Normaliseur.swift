import Foundation

/// Erreur de saisie : la réponse n'est pas comptée, on affiche un message.
enum ErreurSaisie: Error, Sendable, Hashable {
    case vide
    case fractionIncomplete
    case divisionParZero
    case invalide
    case tropGrand

    var message: String {
        switch self {
        case .vide: "Écris ta réponse avant de valider."
        case .fractionIncomplete: "Ta fraction n'est pas complète."
        case .divisionParZero: "Le dénominateur ne peut pas être 0."
        case .invalide: "Ce n'est pas un nombre que je sais lire. Exemples\u{00A0}: 12\u{00A0}; −3,5\u{00A0}; 3/4."
        case .tropGrand: "Ce nombre est trop grand."
        }
    }
}

/// Lit une réponse « nombre » et la compare en rationnels exacts.
enum Normaliseur {
    static let blancs: Set<Character> = [" ", "\u{00A0}", "\u{202F}", "\u{2009}", "\t", "\n"]
    /// Signes lus comme le moins : moins mathématique, tiret demi-cadratin, trait d'union (simple,
    /// insécable, petit, pleine chasse).
    static let signesMoins: Set<Character> = ["\u{2212}", "\u{2013}", "\u{2010}", "\u{2011}", "\u{FE63}", "\u{FF0D}"]
    /// Autres écritures acceptées pour l'euro, seulement quand l'unité de la question est €.
    static let synonymesEuro = ["euros", "euro", "EUR"]
    static let maxChiffresSignificatifs = 15

    /// Analyse une saisie : virgule ou point, signe − ou -, fraction a/b,
    /// espaces des milliers (par groupes de 3 chiffres), unité finale ignorée si c'est celle de la question
    /// (et « euro », « euros », « EUR » quand c'est €). Une autre unité rend la saisie illisible :
    /// « 30 % » n'est pas une réponse à une question en euros.
    /// Le point est toujours une virgule décimale : « 1.000 » vaut 1.
    static func analyser(_ saisie: String, unite: String? = nil) -> Result<Rationnel, ErreurSaisie> {
        var s = rogner(saisie)
        guard !s.isEmpty else { return .failure(.vide) }

        s = retirerUnite(s, unite: unite)
        s = rogner(s)
        guard !s.isEmpty else { return .failure(.vide) }

        s = String(s.map { c -> Character in
            if signesMoins.contains(c) { return "-" }
            return c == "," ? "." : c
        })

        var morceaux: [Substring] = []
        for brut in s.split(separator: "/", omittingEmptySubsequences: false) {
            guard let propre = retirerEspaces(rogner(String(brut))) else { return .failure(.invalide) }
            morceaux.append(Substring(propre))
        }
        switch morceaux.count {
        case 1:
            return lirePart(morceaux[0])
        case 2:
            let numerateur: Rationnel
            switch lirePart(morceaux[0]) {
            case .success(let r): numerateur = r
            case .failure(let e): return .failure(e)
            }
            let brut = morceaux[1]
            if brut.isEmpty || brut == "-" || brut == "+" { return .failure(.fractionIncomplete) }
            let denominateur: Rationnel
            switch lirePart(brut) {
            case .success(let r): denominateur = r
            case .failure(let e): return .failure(e)
            }
            guard !denominateur.estNul else { return .failure(.divisionParZero) }
            guard let quotient = numerateur.divise(par: denominateur) else { return .failure(.tropGrand) }
            return .success(quotient)
        default:
            return .failure(.invalide)
        }
    }

    /// Compare la saisie à la réponse attendue.
    /// - qcm : égalité exacte du texte ;
    /// - nombre : égalité des rationnels réduits.
    static func estJuste(saisie: String, question: Question) -> Result<Bool, ErreurSaisie> {
        switch question.type {
        case .qcm:
            return .success(saisie == question.reponse)
        case .nombre:
            guard case .success(let attendu) = analyser(question.reponse, unite: question.unite) else {
                return .success(false)
            }
            return analyser(saisie, unite: question.unite).map { $0 == attendu }
        case .inconnu:
            return .success(false)
        }
    }

    // MARK: Étapes

    static func rogner(_ s: String) -> String {
        var t = Substring(s)
        while let c = t.first, blancs.contains(c) { t.removeFirst() }
        while let c = t.last, blancs.contains(c) { t.removeLast() }
        return String(t)
    }

    /// Retire l'unité finale de la question, s'il y en a une ; aucune autre.
    static func retirerUnite(_ s: String, unite: String?) -> String {
        guard let unite else { return s }
        let u = rogner(unite)
        guard !u.isEmpty else { return s }
        var candidates = [u]
        if estEuro(u) { candidates = ["€"] + synonymesEuro }
        candidates.sort { $0.count > $1.count }
        var resultat = s
        for u in candidates {
            if let r = resultat.range(of: u, options: [.caseInsensitive, .anchored, .backwards]) {
                resultat.removeSubrange(r)
                break
            }
        }
        return resultat
    }

    /// « € », ou une unité écrite « euro(s) » / « EUR » dans le contenu.
    static func estEuro(_ unite: String) -> Bool {
        unite == "€" || synonymesEuro.contains { $0.caseInsensitiveCompare(unite) == .orderedSame }
    }

    /// Retire les espaces permises : après le signe, et entre des groupes de 3 chiffres dans la partie
    /// entière (« 1 000 », « 12 500 000 »). Renvoie nil pour toute autre espace (« 1 2 », « 0,5 25 »).
    static func retirerEspaces(_ part: String) -> String? {
        guard part.contains(where: { blancs.contains($0) }) else { return part }
        var reste = Substring(part)
        var signe = ""
        if let c = reste.first, c == "-" || c == "+" {
            signe = String(c)
            reste = Substring(rogner(String(reste.dropFirst())))
        }
        let entiere: Substring
        let decimale: Substring?
        if let point = reste.firstIndex(of: ".") {
            entiere = reste[..<point]
            decimale = reste[point...]
        } else {
            entiere = reste
            decimale = nil
        }
        if let decimale, decimale.contains(where: { blancs.contains($0) }) { return nil }
        let groupes = entiere.split(omittingEmptySubsequences: false) { blancs.contains($0) }
        if groupes.count > 1 {
            guard let premier = groupes.first, (1...3).contains(premier.count),
                  groupes.dropFirst().allSatisfy({ $0.count == 3 }),
                  groupes.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        }
        return signe + groupes.joined() + (decimale.map(String.init) ?? "")
    }

    /// part := signe? ( chiffres ( "." chiffres? )? | "." chiffres )
    static func lirePart(_ part: Substring) -> Result<Rationnel, ErreurSaisie> {
        var reste = part[...]
        var negatif = false
        if let c = reste.first, c == "-" || c == "+" {
            negatif = c == "-"
            reste.removeFirst()
        }
        var entiers = ""
        var decimales = ""
        var virgule = false
        for c in reste {
            if c.isASCII, c.isNumber {
                if virgule { decimales.append(c) } else { entiers.append(c) }
            } else if c == "." {
                if virgule { return .failure(.invalide) }
                virgule = true
            } else {
                return .failure(.invalide)
            }
        }
        guard !entiers.isEmpty || !decimales.isEmpty else { return .failure(.invalide) }
        // Les zéros en fin de partie décimale ne changent pas la valeur : 2,500 = 2,5.
        while decimales.hasSuffix("0") { decimales.removeLast() }

        let chiffres = (entiers + decimales).drop { $0 == "0" }
        guard chiffres.count <= maxChiffresSignificatifs else { return .failure(.tropGrand) }

        var valeur: Int64 = 0
        for c in entiers + decimales {
            let chiffre = Int64(c.wholeNumberValue ?? 0)
            let (m, o1) = valeur.multipliedReportingOverflow(by: 10)
            let (a, o2) = m.addingReportingOverflow(chiffre)
            guard !o1, !o2 else { return .failure(.tropGrand) }
            valeur = a
        }
        var denominateur: Int64 = 1
        for _ in 0..<decimales.count {
            let (m, o) = denominateur.multipliedReportingOverflow(by: 10)
            guard !o else { return .failure(.tropGrand) }
            denominateur = m
        }
        guard let r = Rationnel(negatif ? -valeur : valeur, denominateur) else { return .failure(.tropGrand) }
        return .success(r)
    }
}
