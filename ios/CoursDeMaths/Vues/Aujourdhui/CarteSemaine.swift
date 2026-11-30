import SwiftUI

/// Carte « Cette semaine » : la séance de la semaine, une marge, ou la prochaine séance.
struct CarteSemaine: View {
    @Environment(ModeleApp.self) private var modele

    var body: some View {
        let calendrier = modele.calendrier
        let aujourdhui = modele.aujourdhui
        let courant = calendrier.elementCourant(aujourdhui: aujourdhui)
        Group {
            if let seance = courant?.seance {
                lienSeance(seance, entete: "Cette semaine", suivante: calendrier.seanceSuivante(apres: seance))
            } else if let marge = courant?.marge, let element = courant {
                carteMarge(marge, reprise: calendrier.seanceSuivante(apres: element.debut))
            } else if let prochaine = calendrier.prochaineSeance(aujourdhui: aujourdhui) {
                lienSeance(prochaine, entete: "Prochaine séance", suivante: nil)
            } else {
                Carte {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(Palette.juste)
                        .accessibilityHidden(true)
                    Text("Parcours de première terminé").font(.headline)
                    Text("Toutes les fiches restent disponibles dans Séances.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("aujourdhui.semaine")
            }
        }
    }

    private func lienSeance(_ seance: Seance, entete: String, suivante: Seance?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: Route.seance(seance.numero)) {
                Carte(espacement: 8) {
                    EnTeteCarte(texte: entete, couleur: Palette.accent)
                    HStack(spacing: 8) {
                        Text("Séance \(seance.numero)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if let bloc = modele.bloc(seance.bloc) {
                            BadgeBloc(bloc: bloc)
                        }
                    }
                    Text(seance.titre)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(FormatDate.semaineDetaillee(seance.semaine))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Divider().padding(.vertical, 2)
                    HStack {
                        if seance.aUneFiche {
                            Text("Ouvrir la séance")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Palette.accent)
                        } else {
                            Text(EtatFiche.texteSansFiche(passee: false))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(texteOral(seance, entete: entete))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("aujourdhui.semaine")

            if let suivante {
                Text("Ensuite\u{00A0}: séance \(suivante.numero) · \(suivante.titre), \(FormatDate.semaineDu(suivante.semaine).lowercasedPremier)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func carteMarge(_ marge: Marge, reprise: Seance?) -> some View {
        Carte(espacement: 8) {
            EnTeteCarte(texte: "Cette semaine", couleur: Palette.accent)
            HStack(spacing: 10) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.serie)
                    .accessibilityHidden(true)
                Text(marge.titre).font(.headline)
            }
            Text("Pas de séance cette semaine\u{00A0}: garde le rythme avec les automatismes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let reprise {
                Divider().padding(.vertical, 2)
                Text("Reprise\u{00A0}: séance \(reprise.numero) · \(reprise.titre), \(FormatDate.semaineDu(reprise.semaine).lowercasedPremier)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("aujourdhui.semaine")
    }

    private func texteOral(_ s: Seance, entete: String) -> String {
        var t = "\(entete). Séance \(s.numero), \(s.titre)."
        if let bloc = modele.bloc(s.bloc) { t += " Bloc \(bloc.id), \(bloc.titre)." }
        t += " \(FormatDate.semaineDetaillee(s.semaine))."
        t += s.aUneFiche ? " Ouvrir la séance." : " \(EtatFiche.texteSansFiche(passee: false))."
        return t
    }
}

extension String {
    /// Première lettre en minuscule : « Semaine du… » devient « semaine du… ».
    var lowercasedPremier: String {
        guard let premier = first else { return self }
        return premier.lowercased() + dropFirst()
    }
}
