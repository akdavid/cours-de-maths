import Foundation

/// Typographie française des énoncés : l'unité ne part jamais seule à la ligne,
/// et une opération courte (« 3 × 5 = 15 ») ne se coupe pas.
enum Typographie {
    static let insecable: Character = "\u{00A0}"

    /// Unités précédées d'un nombre : « 7,50 € », « 20 % », « 1 h 15 min », « 3 kg ».
    static let unites: Set<String> = ["€", "%", "h", "min", "s", "kg", "g", "km", "m", "cm", "L"]

    /// Opérateurs entourés d'espaces : × ÷ = + − et le trait d'union employé comme moins.
    static let operateurs: Set<Character> = ["×", "÷", "=", "+", "\u{2212}", "-"]

    /// Au-delà, un terme n'est plus une « expression courte » : la ligne peut se couper à côté.
    static let longueurMaxTerme = 10

    /// Longueur au-delà de laquelle un calcul enchaîné (« 8 × 2 + 10 × 5 + 14 × 3 = 16 + 50 + 42 = 108 »)
    /// peut se couper : d'abord avant « = », puis avant « + » ou « − », puis avant « × » ou « ÷ ».
    /// Sinon il déborderait de la ligne. Taille de texte par défaut (jusqu'à « Grand »).
    static let longueurMaxInsecable = 20

    /// La même limite dès la taille « Très grand » : une ligne y tient moins de caractères.
    static let longueurMaxGrandTexte = 12

    /// Remplace par une espace insécable l'espace normale entre un nombre et son unité, et celles
    /// qui entourent un opérateur placé entre deux nombres ou expressions courtes, tant que le bloc
    /// insécable ne dépasse pas `longueurMax` caractères. Avec `longueurMax` à nil (tailles d'accessibilité),
    /// seules les unités restent collées à leur nombre : un calcul se coupe à n'importe quelle espace,
    /// jamais au milieu d'un nombre.
    static func insecables(_ texte: String, longueurMax: Int? = longueurMaxInsecable) -> String {
        let c = Array(texte)
        // Les espaces des unités comptent dans la longueur d'un morceau, mais restent toujours insécables.
        let positions: Set<Int>
        if let longueurMax {
            positions = limiterLongueur(positionsSecables(c).union(positionsOperateurs(c)), longueurMax: longueurMax, dans: c)
        } else {
            positions = positionsSecables(c)
        }
        guard !positions.isEmpty else { return texte }
        var caracteres = c
        for i in positions { caracteres[i] = insecable }
        return String(caracteres)
    }

    /// « 12 000 », « 5 à 7 » et « exercice : » d'un texte tapé avec des espaces ordinaires ne se coupent pas.
    static func nombresEtPonctuation(_ texte: String) -> String {
        texte
            .replacingOccurrences(of: #"(?<=\d) (?=\d{3}(?!\d))"#, with: "\u{00A0}", options: .regularExpression)
            .replacingOccurrences(of: #"(?<=\d) à (?=\d)"#, with: "\u{00A0}à\u{00A0}", options: .regularExpression)
            .replacingOccurrences(of: #" (?=[:;!?»])|(?<=«) "#, with: "\u{00A0}", options: .regularExpression)
    }

    /// Nombre d'espaces normales avant une unité (contrôle du contenu). Les espaces autour des
    /// opérateurs n'en font pas partie : l'app les rend insécables à l'affichage.
    static func nombreDEspacesSecables(_ texte: String) -> Int {
        positionsSecables(Array(texte)).count
    }

    private static func positionsSecables(_ c: [Character]) -> Set<Int> {
        var positions: Set<Int> = []
        for i in c.indices where c[i] == " " && i > 0 && c[i - 1].isNumber {
            var j = i + 1
            var mot = ""
            if j < c.count, c[j] == "€" || c[j] == "%" {
                mot = String(c[j])
                j += 1
            } else {
                while j < c.count, c[j].isLetter {
                    mot.append(c[j])
                    j += 1
                }
            }
            guard unites.contains(mot) else { continue }
            if j < c.count, c[j].isLetter || c[j].isNumber { continue }
            positions.insert(i)
        }
        return positions
    }

    /// Les espaces de part et d'autre de « a op b », quand « a » et « b » sont des termes courts.
    private static func positionsOperateurs(_ c: [Character]) -> Set<Int> {
        var positions: Set<Int> = []
        for i in c.indices where operateurs.contains(c[i]) {
            // L'opérateur est isolé : un blanc de chaque côté, dont au moins une espace normale à remplacer.
            guard i >= 2, i + 2 < c.count, estBlanc(c[i - 1]), estBlanc(c[i + 1]),
                  c[i - 1] == " " || c[i + 1] == " " else { continue }
            guard estTermeCourtAvant(i - 1, dans: c), estTermeCourt(terme(apres: i + 1, dans: c)) else { continue }
            if c[i - 1] == " " { positions.insert(i - 1) }
            if c[i + 1] == " " { positions.insert(i + 1) }
        }
        return positions
    }

    /// Rend sécable l'espace avant « = » dans un calcul trop long pour une ligne, puis, si un morceau
    /// reste trop long, l'espace avant « + » et « − », puis avant « × » et « ÷ ». Les opérateurs hors
    /// parenthèses passent d'abord : « (6 × 10⁵) × (4 × 10⁻²) » se coupe entre les parenthèses avant
    /// de se couper dedans. La ligne suivante commence par l'opérateur. Une espace d'unité n'est jamais
    /// rendue sécable : elle précède une unité, pas un opérateur.
    private static func limiterLongueur(_ positions: Set<Int>, longueurMax: Int, dans c: [Character]) -> Set<Int> {
        var p = positions
        let groupes: [Set<Character>] = [["="], ["+", "\u{2212}", "-"], ["×", "÷"]]
        // Profondeur de parenthèses de chaque caractère.
        var profondeurs: [Int] = []
        var profondeur = 0
        for caractere in c {
            if caractere == ")" { profondeur = max(0, profondeur - 1) }
            profondeurs.append(profondeur)
            if caractere == "(" { profondeur += 1 }
        }
        for niveau in 0...(profondeurs.max() ?? 0) {
            for groupe in groupes {
                for (debut, fin) in morceaux(c, insecables: p) where fin - debut > longueurMax {
                    // Un opérateur isolé (pas le signe de « −10 ») dont l'espace d'avant est protégée.
                    for i in (debut + 1)..<fin where groupe.contains(c[i]) && profondeurs[i] == niveau
                        && p.contains(i - 1) && i + 1 < c.count && estBlanc(c[i + 1]) {
                        p.remove(i - 1)
                    }
                }
            }
        }
        return p
    }

    /// Les morceaux de texte entre deux espaces normales qui restent sécables.
    private static func morceaux(_ c: [Character], insecables p: Set<Int>) -> [(Int, Int)] {
        var resultat: [(Int, Int)] = []
        var debut = 0
        for i in c.indices where c[i] == " " && !p.contains(i) {
            if i > debut { resultat.append((debut, i)) }
            debut = i + 1
        }
        if debut < c.count { resultat.append((debut, c.count)) }
        return resultat
    }

    private static func estBlanc(_ c: Character) -> Bool {
        c == " " || c == insecable || c == "\u{202F}"
    }

    /// Le terme qui précède l'opérateur ; une unité (le « € » de « 150 € × 2 ») vaut pour le nombre
    /// qu'elle suit.
    private static func estTermeCourtAvant(_ fin: Int, dans c: [Character]) -> Bool {
        let mot = terme(avant: fin, dans: c)
        let debut = fin - mot.count
        if unites.contains(mot), debut >= 2, estBlanc(c[debut - 1]), c[debut - 2].isNumber { return true }
        return estTermeCourt(mot)
    }

    /// Le mot qui se termine juste avant la position `fin` (exclue).
    private static func terme(avant fin: Int, dans c: [Character]) -> String {
        var debut = fin
        while debut > 0, !estBlanc(c[debut - 1]) { debut -= 1 }
        return String(c[debut..<fin])
    }

    /// Le mot qui commence juste après la position `debut` (exclue).
    private static func terme(apres debut: Int, dans c: [Character]) -> String {
        var fin = debut + 1
        while fin < c.count, !estBlanc(c[fin]) { fin += 1 }
        return String(c[(debut + 1)..<fin])
    }

    /// Un nombre ou une petite expression : « 15, », « (−6) », « 3x », « 4(x », « x² », « uₙ », « ax »,
    /// « f(x) ». Pas un mot : « puis », « prix ». La ponctuation qui suit (virgule, point…) ne compte pas.
    static func estTermeCourt(_ brut: String) -> Bool {
        let ponctuation: Set<Character> = [",", ".", ";", ":", "!", "?", "»", "«"]
        var t = Substring(brut)
        while let d = t.last, ponctuation.contains(d) { t.removeLast() }
        guard !t.isEmpty, t.count <= longueurMaxTerme else { return false }
        if t.contains(where: \.isNumber) { return true }
        // Sans chiffre : une variable, avec parenthèses, exposants ou indices (« x », « (x », « uₙ »).
        let lettres = t.filter { c in
            c.isLetter && c.unicodeScalars.first?.properties.generalCategory != .modifierLetter
        }
        if lettres.count == 1 { return true }
        // Un monôme (« ax », « bx », « (xB », « yA) ») ou une fonction appliquée à une lettre (« f(x) »,
        // « C'(x) », « P_A(B) ») : deux ou trois lettres, sans autre signe que parenthèses, prime et indice.
        let signes: Set<Character> = ["(", ")", "'", "’", "_"]
        return (2...3).contains(lettres.count) && t.allSatisfy { $0.isLetter || signes.contains($0) }
    }
}
