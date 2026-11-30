import SwiftUI

/// Retour immédiat : juste ou faux, réponse attendue, explication.
/// Il s'affiche sous l'énoncé, dans la zone qui défile : il garde toute sa hauteur,
/// même en très grande taille de texte. « Continuer » est épinglé en bas (BoutonContinuer).
struct PanneauRetour: View {
    let element: ElementSerie
    let resultat: SerieEnCours.Resultat
    @Environment(\.dynamicTypeSize) private var tailleTexte

    /// Texte secondaire lisible sur le fond teinté (le gris système y descend sous 4,5:1 en clair).
    private var secondaire: Color { Color.primary.opacity(0.8) }

    var body: some View {
        let q = element.question
        let attendue = FormatReponse.attendue(q)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: resultat.juste ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.title3)
                    .accessibilityHidden(true)
                Text(resultat.juste ? "Juste" : "Faux")
                    .font(.title3.weight(.bold))
                    .accessibilityIdentifier("retour.titre")
            }
            .foregroundStyle(resultat.juste ? Palette.juste : Palette.faux)

            if resultat.juste {
                if resultat.formeDifferente {
                    Text(insecables("Ta réponse \(resultat.saisieAffichee) est bien égale à \(attendue)."))
                        .font(.subheadline)
                        .foregroundStyle(secondaire)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Ta réponse \(LecteurMaths.texteOral(resultat.saisieAffichee)) est bien égale à \(LecteurMaths.texteOral(attendue)).")
                        .accessibilityIdentifier("retour.formeDifferente")
                }
            } else {
                Text(insecables("Réponse attendue\u{00A0}: \(attendue)"))
                    .font(.body.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Réponse attendue : \(LecteurMaths.texteOral(attendue))")
                    .accessibilityIdentifier("retour.attendue")
                Text(insecables("Ta réponse\u{00A0}: \(resultat.saisieAffichee)"))
                    .font(.subheadline)
                    .foregroundStyle(secondaire)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Ta réponse : \(LecteurMaths.texteOral(resultat.saisieAffichee))")
            }

            Text(insecables(q.explication))
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(LecteurMaths.texteOral(q.explication))
                .accessibilityIdentifier("retour.explication")

            if !resultat.juste {
                Text("Cette question reviendra demain.")
                    .font(.caption)
                    .foregroundStyle(secondaire)
                    .accessibilityIdentifier("retour.demain")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(resultat.juste ? Palette.teinteJuste : Palette.teinteFaux,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func insecables(_ texte: String) -> String {
        Typographie.insecables(texte, taille: tailleTexte)
    }
}
