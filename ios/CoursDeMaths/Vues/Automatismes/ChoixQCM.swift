import SwiftUI

/// Les choix d'un qcm, dans l'ordre mélangé. Un tap choisit et valide.
struct ChoixQCM: View {
    let serie: SerieEnCours
    let element: ElementSerie
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        let choix = element.choixMelanges ?? element.question.choix ?? []
        VStack(spacing: 10) {
            ForEach(Array(choix.enumerated()), id: \.offset) { i, texte in
                bouton(texte, index: i)
            }
        }
    }

    private enum Apparence {
        case neutre
        case choisiJuste
        case choisiFaux
        case bonneReponse
        case estompe
    }

    private func apparence(_ texte: String) -> Apparence {
        guard case .retour = serie.phase else { return .neutre }
        let bonne = texte == element.question.reponse
        if texte == serie.choixFait { return bonne ? .choisiJuste : .choisiFaux }
        if bonne { return .bonneReponse }
        return .estompe
    }

    private func bouton(_ texte: String, index: Int) -> some View {
        let a = apparence(texte)
        return Button {
            serie.choisir(texte)
        } label: {
            HStack(spacing: 12) {
                Text(Typographie.insecables(texte, taille: tailleTexte))
                    .font(.system(.title3, design: .rounded, weight: .medium))
                    .foregroundStyle(couleurTexte(a))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                switch a {
                case .choisiJuste, .bonneReponse:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.juste)
                case .choisiFaux:
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.faux)
                default:
                    EmptyView()
                }
            }
            .font(.title3)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(fond(a), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(bordure(a), lineWidth: a == .neutre || a == .estompe ? 1 : 2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(a == .estompe ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(serie.phase == .question)
        .accessibilityLabel(LecteurMaths.texteOral(texte))
        .accessibilityValue(valeurOrale(a))
        .accessibilityIdentifier("qcm.choix.\(index)")
    }

    private func couleurTexte(_ a: Apparence) -> Color {
        switch a {
        case .choisiJuste: Palette.juste
        case .choisiFaux: Palette.faux
        default: .primary
        }
    }

    private func fond(_ a: Apparence) -> Color {
        switch a {
        case .choisiJuste: Palette.teinteJuste
        case .choisiFaux: Palette.teinteFaux
        default: Palette.fondCarte
        }
    }

    private func bordure(_ a: Apparence) -> Color {
        switch a {
        case .choisiJuste, .bonneReponse: Palette.juste
        case .choisiFaux: Palette.faux
        default: Color(uiColor: .separator)
        }
    }

    private func valeurOrale(_ a: Apparence) -> String {
        switch a {
        case .choisiJuste: "ton choix, juste"
        case .choisiFaux: "ton choix, faux"
        case .bonneReponse: "bonne réponse"
        default: ""
        }
    }
}
