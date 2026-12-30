import SwiftUI

/// Carte de la prochaine séance : la première pas encore faite si le prof note l'avancement,
/// sinon la séance de la semaine, une marge, ou la prochaine séance du calendrier.
struct CarteSemaine: View {
    @Environment(ModeleApp.self) private var modele

    var body: some View {
        let calendrier = modele.calendrier
        let aujourdhui = modele.aujourdhui
        let courant = calendrier.elementCourant(aujourdhui: aujourdhui)
        Group {
            if let seance = calendrier.seanceAFaire {
                carteProchaine(seance, pause: courant?.marge)
            } else if calendrier.avancementNote {
                carteTermine
            } else if let seance = courant?.seance {
                lienSeance(seance, entete: "Cette semaine", suivante: calendrier.seanceSuivante(apres: seance))
            } else if let marge = courant?.marge, let element = courant {
                carteMarge(marge, reprise: calendrier.seanceSuivante(apres: element.debut))
            } else if let prochaine = calendrier.prochaineSeance(aujourdhui: aujourdhui) {
                lienSeance(prochaine, entete: "Prochaine séance", suivante: nil)
            } else {
                carteTermine
            }
        }
    }

    private var carteTermine: some View {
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

    /// La première séance pas encore faite, avec ce qu'il reste de la précédente.
    private func carteProchaine(_ seance: Seance, pause: Marge?) -> some View {
        let calendrier = modele.calendrier
        let aujourdhui = modele.aujourdhui
        let rendezVous = modele.contenu.contenu.suivi?.prochaine
        // Le rendez-vous noté par le prof l'emporte sur la semaine du calendrier.
        let quand = rendezVous.map(FormatDate.majuscule)
            ?? (calendrier.semainePerimee(seance, aujourdhui: aujourdhui) ? nil : FormatDate.semaineDetaillee(seance.semaine))
        return VStack(alignment: .leading, spacing: 8) {
            lienSeance(seance,
                       entete: calendrier.etiquetteProchaine(seance, rendezVous: rendezVous, aujourdhui: aujourdhui),
                       suivante: nil, quand: quand, debut: calendrier.seanceATerminer.map(CarteSemaine.debut))
            if let pause {
                Text("\(pause.titre). Cinq minutes par jour suffisent à garder le rythme.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// « Pour commencer, on termine la séance 3 : les puissances de 10. »
    nonisolated static func debut(_ aTerminer: Seance) -> String {
        let reste = aTerminer.reste.map { Normaliseur.rogner($0) } ?? ""
        return "Pour commencer, on termine la séance\u{00A0}\(aTerminer.numero)" + (reste.isEmpty ? "" : "\u{00A0}: \(reste)") + "."
    }

    private func lienSeance(_ seance: Seance, entete: String, suivante: Seance?) -> some View {
        lienSeance(seance, entete: entete, suivante: suivante, quand: FormatDate.semaineDetaillee(seance.semaine), debut: nil)
    }

    private func lienSeance(_ seance: Seance, entete: String, suivante: Seance?, quand: String?,
                            debut: String?) -> some View {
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
                    if let quand {
                        Text(quand)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let debut {
                        Text(debut)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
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
            .accessibilityLabel(texteOral(seance, entete: entete, quand: quand, debut: debut))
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

    private func texteOral(_ s: Seance, entete: String, quand: String?, debut: String?) -> String {
        var t = "\(entete). Séance \(s.numero), \(s.titre)."
        if let bloc = modele.bloc(s.bloc) { t += " Bloc \(bloc.id), \(bloc.titre)." }
        if let quand { t += " \(quand)." }
        if let debut { t += " \(debut)" }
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
