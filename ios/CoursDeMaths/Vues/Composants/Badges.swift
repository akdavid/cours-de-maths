import SwiftUI

/// « A · Calcul » dans une capsule teintée, ou la lettre seule dans un carré arrondi.
struct BadgeBloc: View {
    let bloc: Bloc
    var compact = false

    var body: some View {
        if compact {
            Text(bloc.id)
                .font(.caption.weight(.bold))
                .foregroundStyle(Palette.bloc(bloc.id))
                .frame(minWidth: 28, minHeight: 28)
                .background(Palette.teinteBloc(bloc.id), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityLabel("Bloc \(bloc.id)")
        } else {
            Text("\(bloc.id) · \(bloc.titre)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.bloc(bloc.id))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Palette.teinteBloc(bloc.id), in: Capsule())
                .accessibilityLabel("Bloc \(bloc.id), \(bloc.titre)")
        }
    }
}

/// « Cette semaine », « À venir », « Faite », « À moitié », « Estimation »…
struct CapsuleStatut: View {
    enum Style {
        case accent
        case juste
        case moitie
        case gris
        case grisClair
        case hero
    }

    let texte: String
    var style: Style = .gris
    var icone: String?
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        HStack(spacing: 4) {
            if let icone {
                Image(systemName: icone).accessibilityHidden(true)
            }
            Text(texte)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(couleurTexte)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(fond, in: forme)
        // Un seul élément pour VoiceOver : l'icône ne se lit pas à part.
        .accessibilityElement(children: .combine)
    }

    /// Aux tailles d'accessibilité, le texte peut passer sur plusieurs lignes : un rectangle arrondi
    /// plutôt qu'une capsule, qui deviendrait une bulle.
    private var forme: AnyShape {
        tailleTexte.isAccessibilitySize
            ? AnyShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            : AnyShape(Capsule())
    }

    private var couleurTexte: Color {
        switch style {
        case .accent: Palette.accent
        case .juste: Palette.juste
        case .moitie: Palette.serie
        case .gris: .secondary
        case .grisClair: .secondary
        case .hero: .white
        }
    }

    private var fond: Color {
        switch style {
        case .accent: Palette.teinteAccent
        case .juste: Palette.teinteJuste
        case .moitie: Palette.teinteSerie
        case .gris: Palette.teinteGrise
        case .grisClair: Color(uiColor: .quaternarySystemFill)
        case .hero: .white.opacity(0.15)
        }
    }
}

extension CapsuleStatut {
    init(statut: StatutElement) {
        switch statut {
        case .cetteSemaine: self.init(texte: statut.libelle, style: .accent)
        case .aVenir: self.init(texte: statut.libelle, style: .gris)
        case .passee: self.init(texte: statut.libelle, style: .grisClair)
        }
    }
}

extension CapsuleStatut {
    init(situation: SituationSeance) {
        let texte = situation.libelle
        switch situation {
        case .faite: self.init(texte: texte, style: .juste, icone: "checkmark")
        case .moitie: self.init(texte: texte, style: .moitie, icone: "circle.lefthalf.filled")
        case .prochaine, .cetteSemaine: self.init(texte: texte, style: .accent)
        case .reportee, .aVenir: self.init(texte: texte, style: .gris)
        case .passee: self.init(texte: texte, style: .grisClair)
        }
    }
}

/// Carré arrondi avec le numéro de séance sur deux chiffres.
struct NumeroSeance: View {
    let seance: Seance
    var cote: CGFloat = 36

    var body: some View {
        Text(String(format: "%02d", seance.numero))
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Palette.bloc(seance.bloc))
            .frame(minWidth: cote, minHeight: cote)
            .background(Palette.teinteBloc(seance.bloc), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .accessibilityHidden(true)
    }
}
