import SwiftUI

/// Conteneur arrondi sur le fond secondaire.
struct Carte<Contenu: View>: View {
    var espacement: CGFloat = 10
    @ViewBuilder var contenu: Contenu

    var body: some View {
        VStack(alignment: .leading, spacing: espacement) {
            contenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Palette.fondCarte, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// En-tête de carte en petites capitales : « CETTE SEMAINE ».
struct EnTeteCarte: View {
    let texte: String
    var couleur: Color = .secondary

    var body: some View {
        Text(texte.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(couleur)
            .accessibilityAddTraits(.isHeader)
    }
}

/// En-tête de section de liste, sans mise en capitales.
struct EnTeteSection: View {
    let texte: String

    var body: some View {
        Text(texte)
            .font(.headline)
            .foregroundStyle(.primary)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Message discret quand progression.json n'a pas pu être écrit (bilan, Réglages).
struct AvertissementSauvegarde: View {
    static let texte = "Ta progression n'a pas pu être enregistrée sur l'iPhone (espace de stockage plein\u{00A0}?). "
        + "L'app réessaie à chaque réponse\u{00A0}: libère un peu de place pour ne rien perdre."

    var body: some View {
        Label {
            Text(AvertissementSauvegarde.texte)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Palette.faux)
                .accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sauvegarde.echec")
    }
}
