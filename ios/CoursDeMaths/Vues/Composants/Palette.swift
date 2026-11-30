import SwiftUI
import UIKit

/// Couleurs de l'app (Assets.xcassets, clair et sombre).
enum Palette {
    static let accent = Color.accentColor
    static let surAccent = Color("SurAccent")
    static let heroDebut = Color("HeroDebut")
    static let heroFin = Color("HeroFin")
    static let juste = Color("Juste")
    static let faux = Color("Faux")
    static let serie = Color("Serie")

    static func nomBloc(_ id: String?) -> String? {
        guard let id, ["A", "B", "C", "D", "E"].contains(id) else { return nil }
        return "Bloc\(id)"
    }

    /// Couleur d'un bloc, gris neutre sinon (séance 1).
    static func bloc(_ id: String?) -> Color {
        guard let nom = nomBloc(id) else { return Color(uiColor: .systemGray) }
        return Color(nom)
    }

    /// Fond teinté : la couleur à 12 % en clair, 20 % en sombre.
    static func teinte(_ nom: String) -> Color {
        Color(uiColor: UIColor { traits in
            let base = UIColor(named: nom) ?? .systemBlue
            return base.resolvedColor(with: traits)
                .withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.20 : 0.12)
        })
    }

    static func teinteBloc(_ id: String?) -> Color {
        guard let nom = nomBloc(id) else { return teinteGrise }
        return teinte(nom)
    }

    static let teinteAccent = teinte("AccentColor")
    static let teinteJuste = teinte("Juste")
    static let teinteFaux = teinte("Faux")
    static let teinteSerie = teinte("Serie")

    static let teinteGrise = Color(uiColor: UIColor { traits in
        UIColor.systemGray.resolvedColor(with: traits)
            .withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.24 : 0.14)
    })

    /// Gris secondaire du système, même à l'intérieur d'un bouton (où `.secondary` prendrait la teinte).
    static let texteSecondaire = Color(uiColor: .secondaryLabel)

    static let fondEcran = Color(uiColor: .systemGroupedBackground)
    static let fondCarte = Color(uiColor: .secondarySystemGroupedBackground)
}

extension EnvironmentValues {
    /// Vrai pendant les tests d'interface : pas d'animation continue.
    @Entry var modeTestsUI: Bool = false
}
