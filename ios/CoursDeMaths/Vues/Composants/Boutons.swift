import SwiftUI

/// Bouton principal : pleine largeur, fond accent, texte SurAccent.
struct StyleBoutonPrincipal: ButtonStyle {
    @Environment(\.isEnabled) private var actif
    var hauteurMin: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.surAccent)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: hauteurMin)
            .background(Palette.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(actif ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

/// Bouton secondaire : même format, fond accent teinté, texte accent.
struct StyleBoutonSecondaire: ButtonStyle {
    @Environment(\.isEnabled) private var actif
    var hauteurMin: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: hauteurMin)
            .background(Palette.teinteAccent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(actif ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

extension ButtonStyle where Self == StyleBoutonPrincipal {
    static var principal: StyleBoutonPrincipal { StyleBoutonPrincipal() }
}

extension ButtonStyle where Self == StyleBoutonSecondaire {
    static var secondaire: StyleBoutonSecondaire { StyleBoutonSecondaire() }
}
