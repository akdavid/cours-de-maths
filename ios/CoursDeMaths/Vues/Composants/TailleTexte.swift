import SwiftUI

extension Typographie {
    /// Longueur maximale d'un bloc insécable selon la taille du texte choisie sur l'iPhone :
    /// 20 caractères jusqu'à « Grand » (réglage par défaut), 12 de « Très grand » à « Très très très grand ».
    /// Aux tailles d'accessibilité, nil : seules les unités restent collées à leur nombre, sinon un calcul
    /// plus large que l'écran serait coupé au milieu d'un nombre.
    static func longueurMax(pour taille: DynamicTypeSize) -> Int? {
        if taille.isAccessibilitySize { return nil }
        return taille >= .xLarge ? longueurMaxGrandTexte : longueurMaxInsecable
    }

    /// `insecables(_:longueurMax:)` pour la taille de texte de la vue (`@Environment(\.dynamicTypeSize)`).
    static func insecables(_ texte: String, taille: DynamicTypeSize) -> String {
        insecables(texte, longueurMax: longueurMax(pour: taille))
    }

    /// Un texte tapé par le prof avec des espaces ordinaires (consigne, note).
    static func texteCourant(_ texte: String, taille: DynamicTypeSize) -> String {
        insecables(nombresEtPonctuation(texte), taille: taille)
    }
}
