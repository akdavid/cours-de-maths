import SwiftUI

/// Champ de réponse : ce n'est pas un TextField, le clavier système n'apparaît jamais.
struct ZoneReponse: View {
    let serie: SerieEnCours
    let unite: String?
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    @Environment(\.modeTestsUI) private var modeTestsUI

    var body: some View {
        let texte = serie.saisie.texte
        let enQuestion = serie.phase == .question
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                if texte.isEmpty {
                    if enQuestion { curseur }
                    Text("Ta réponse")
                        .foregroundStyle(.tertiary)
                } else {
                    Text(texte)
                        .monospacedDigit()
                        .foregroundStyle(couleurTexte)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if enQuestion { curseur }
                }
            }
            .font(.system(.title, design: .rounded, weight: .semibold))
            Spacer(minLength: 0)
            if let unite, !unite.isEmpty {
                Text(unite)
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(Palette.fondCarte, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(couleurBordure, lineWidth: 2)
        )
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ta réponse")
        .accessibilityValue(LecteurMaths.saisieOrale(texte) + (unite.map { " \($0)" } ?? ""))
        .accessibilityIdentifier("serie.saisie")
    }

    private var couleurTexte: Color {
        if case .retour(let r) = serie.phase { return r.juste ? Palette.juste : Palette.faux }
        return .primary
    }

    private var couleurBordure: Color {
        if case .retour(let r) = serie.phase { return r.juste ? Palette.juste : Palette.faux }
        if serie.erreurSaisie != nil { return Palette.faux }
        return Palette.accent.opacity(0.6)
    }

    @ViewBuilder
    private var curseur: some View {
        if reduireAnimations || modeTestsUI {
            Rectangle().fill(Palette.accent).frame(width: 2, height: 30)
        } else {
            TimelineView(.periodic(from: .now, by: 0.55)) { contexte in
                let visible = Int(contexte.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0
                Rectangle().fill(Palette.accent).frame(width: 2, height: 30).opacity(visible ? 1 : 0)
            }
            .frame(width: 2, height: 30)
        }
    }
}
