import SwiftUI

/// Barre à deux teintes : foncée pour l'avancement (le pourcentage affiché), claire pour ce qu'il
/// reste à consolider sur les questions déjà réussies. Les questions à revoir et à découvrir restent
/// en gris. Dessous, une légende : « ● 12 % acquis  ● 5 en cours ». Le pourcentage avance dès la
/// première bonne réponse (voir `RepartitionMaitrise.avancement`).
struct BarreMaitrise: View {
    let repartition: RepartitionMaitrise
    var afficherPourcentage = true
    var hauteur: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let total = max(1, repartition.total)
                let largeur = geo.size.width
                let reussies = CGFloat(repartition.maitrisees + repartition.enCours) / CGFloat(total)
                let acquis = CGFloat(repartition.avancement)
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Palette.accent)
                        .frame(width: largeur * acquis)
                    Rectangle()
                        .fill(Palette.accent.opacity(0.35))
                        .frame(width: largeur * max(0, reussies - acquis))
                    Rectangle()
                        .fill(Color(uiColor: .systemFill))
                }
            }
            .frame(height: hauteur)
            .clipShape(Capsule())
            if afficherPourcentage {
                legende
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Maîtrise")
        .accessibilityValue(BarreMaitrise.texteOral(repartition))
    }

    /// « ● 40 % acquis  ● 2 en cours · 1 à revoir » : chaque pastille reprend la teinte de la barre.
    private var legende: some View {
        let l = BarreMaitrise.legende(repartition)
        var texte = pastille(Palette.accent) + Text(verbatim: " " + l.maitrise)
        if let enCours = l.enCours {
            texte = texte + Text(verbatim: "   ") + pastille(Palette.accent.opacity(0.35)) + Text(verbatim: " " + enCours)
        }
        if let aRevoir = l.aRevoir {
            texte = texte + Text(verbatim: " · " + aRevoir)
        }
        return texte
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func pastille(_ couleur: Color) -> Text {
        Text(Image(systemName: "circle.fill"))
            .font(.system(size: 9))
            .foregroundStyle(couleur)
    }

    /// Les textes de la légende visible, sans les pastilles.
    struct Legende: Hashable, Sendable {
        /// « 40 % acquis », toujours là (« 0 % acquis » au début).
        var maitrise: String
        /// « 2 en cours », s'il y en a.
        var enCours: String?
        /// « 1 à revoir », s'il y en a.
        var aRevoir: String?
    }

    /// La source des textes de la légende visible (`legende`).
    nonisolated static func legende(_ r: RepartitionMaitrise) -> Legende {
        Legende(maitrise: "\(r.pourcentage ?? 0)\u{00A0}% acquis",
                enCours: r.enCours > 0 ? "\(r.enCours) en cours" : nil,
                aRevoir: r.aRevoir > 0 ? "\(r.aRevoir) à revoir" : nil)
    }

    /// « 47 % acquis. 2 maîtrisées, 1 en cours, 2 à découvrir. » (« 1 à revoir » s'il y en a).
    nonisolated static func texteOral(_ r: RepartitionMaitrise) -> String {
        var morceaux = [FormatDate.pluriel(r.maitrisees, "maîtrisée"), "\(r.enCours) en cours"]
        if r.aRevoir > 0 { morceaux.append("\(r.aRevoir) à revoir") }
        morceaux.append("\(r.aDecouvrir) à découvrir")
        return "\(r.pourcentage ?? 0) % acquis. " + morceaux.joined(separator: ", ") + "."
    }
}

/// Bandeau « Hors connexion ».
struct BandeauHorsConnexion: View {
    let sousTitre: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wifi.slash")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Hors connexion").font(.subheadline.weight(.semibold))
                Text(sousTitre).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Palette.teinteGrise, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bandeau.horsConnexion")
    }
}

/// Les 7 pastilles L M M J V S D de la semaine en cours.
struct PastillesSemaine: View {
    let jours: [(jour: JourCalendaire, etat: EtatPastille)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(jours.enumerated()), id: \.offset) { i, element in
                VStack(spacing: 6) {
                    pastille(element.etat)
                    Text(FormatDate.initiales[i])
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(element.etat == .aujourdhui ? Palette.accent : .secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func pastille(_ etat: EtatPastille) -> some View {
        let cote: CGFloat = 28
        switch etat {
        case .fait:
            Circle().fill(Palette.serie)
                .frame(width: cote, height: cote)
                .overlay(Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white))
        case .aujourdhui:
            Circle().strokeBorder(Palette.accent, lineWidth: 2.5).frame(width: cote, height: cote)
        case .manque:
            Circle().strokeBorder(Color(uiColor: .systemGray3), lineWidth: 2).frame(width: cote, height: cote)
        case .aVenir:
            Circle().fill(Color(uiColor: .quaternarySystemFill)).frame(width: cote, height: cote)
        }
    }
}
