import SwiftUI

/// Carte « À faire avant la prochaine séance » : les consignes notées par le prof sur le site, à cocher.
/// Quand tout est coché, elle se replie sur une ligne pour laisser la place au reste.
struct CarteAFaire: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(Connectivite.self) private var connectivite
    @Environment(RappelService.self) private var rappel
    @Environment(ReglagesStore.self) private var reglages
    @Environment(\.dynamicTypeSize) private var tailleTexte
    @State private var pageOuverte: PageWeb?
    @State private var depliee = false
    let consignes: [Consigne]

    var body: some View {
        let toutFait = modele.consignesRestantes == 0
        Carte(espacement: 8) {
            if toutFait {
                enTeteToutFait
            } else {
                EnTeteCarte(texte: "À faire avant la prochaine séance", couleur: Palette.accent)
            }
            if !toutFait || depliee {
                ForEach(Array(consignes.enumerated()), id: \.offset) { i, consigne in
                    if i > 0 || toutFait { Divider() }
                    ligne(consigne, rang: i)
                }
            }
            if modele.consignesRestantes < consignes.count {
                Divider()
                ShareLink(item: modele.messageProf) {
                    ligneAction("Le dire à mon prof", symbole: "paperplane")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Prépare un message avec ce qui est fait. Tu choisis comment l'envoyer.")
                .accessibilityIdentifier("aujourdhui.aFaire.prof")
            }
            // Seulement tant qu'iOS n'a jamais demandé l'autorisation ; ensuite, c'est dans les Réglages.
            if rappel.autorisationLue, rappel.autorisation == .inconnue, reglages.alerteConsignes {
                Divider()
                Button {
                    Task { _ = await rappel.autoriserAnnonces() }
                } label: {
                    ligneAction("Me prévenir des nouvelles consignes", symbole: "bell")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("aujourdhui.aFaire.prevenir")
            }
        }
        .fullScreenCover(item: $pageOuverte) { page in
            VueSafari(url: page.url).ignoresSafeArea()
        }
    }

    private func ligneAction(_ texte: String, symbole: String) -> some View {
        Label(texte, systemImage: symbole)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.accent)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .padding(.vertical, tailleTexte.isAccessibilitySize ? 0 : -6)
    }

    private var enTeteToutFait: some View {
        Button {
            depliee.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Palette.juste)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tout est fait, bravo\u{00A0}!")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Rien d'autre avant la prochaine séance.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.texteSecondaire)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: depliee ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tout est fait, bravo. Rien d'autre avant la prochaine séance.")
        .accessibilityHint(depliee ? "Replie la liste des consignes." : "Affiche la liste des consignes.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("aujourdhui.aFaire.toutFait")
    }

    private func ligne(_ consigne: Consigne, rang: Int) -> some View {
        let faite = modele.estFaite(consigne)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    // Cocher la dernière replie la carte ; en décocher une la rouvre.
                    depliee = false
                    modele.basculer(consigne)
                }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: faite ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(faite ? Palette.juste : Palette.accent)
                    Text(Typographie.texteCourant(consigne.texte, taille: tailleTexte))
                        .font(.subheadline)
                        .strikethrough(faite)
                        .foregroundStyle(faite ? Palette.texteSecondaire : Color.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: faite) { _, nouveau in nouveau }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(LecteurMaths.texteOral(consigne.texte))
            .accessibilityValue(faite ? "Fait" : "À faire")
            .accessibilityHint(faite ? "Décoche la consigne." : "Coche la consigne.")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("aujourdhui.aFaire.\(rang)")

            if let page = consigne.page, let url = AdresseSite.url(pour: page) {
                lien(modele.contenu.contenu.nomPage(page), url: url, rang: rang)
                    .padding(.leading, tailleTexte.isAccessibilitySize ? 0 : 32)
            }
        }
    }

    private func lien(_ nom: String, url: URL, rang: Int) -> some View {
        Button {
            pageOuverte = PageWeb(url: url)
        } label: {
            HStack(spacing: 6) {
                Text(nom)
                    .multilineTextAlignment(.leading)
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(connectivite.enLigne ? Palette.accent : Palette.texteSecondaire)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        // 44 points à toucher, sans écarter les lignes d'autant.
        .padding(.bottom, tailleTexte.isAccessibilitySize ? 0 : -6)
        .buttonStyle(.plain)
        .disabled(!connectivite.enLigne)
        .accessibilityValue(connectivite.enLigne ? "" : "Il faut une connexion pour la page web.")
        .accessibilityIdentifier("aujourdhui.aFaire.\(rang).lien")
    }
}

/// Carte « Ce qu'on a noté ensemble » : ouvre les points à retravailler et les demandes.
struct CarteNotes: View {
    let suivi: SuiviCours

    var body: some View {
        NavigationLink(value: Route.notes) {
            Carte {
                HStack(spacing: 12) {
                    Image(systemName: "note.text")
                        .font(.title3)
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ce qu'on a noté ensemble")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(CarteNotes.resume(suivi))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("aujourdhui.notes")
    }

    /// « 4 points à retravailler · 1 demande » (morceaux non nuls).
    nonisolated static func resume(_ suivi: SuiviCours) -> String {
        var morceaux: [String] = []
        if !suivi.notes.isEmpty {
            morceaux.append(FormatDate.pluriel(suivi.notes.count, "point") + " à retravailler")
        }
        if !suivi.demandes.isEmpty { morceaux.append(FormatDate.pluriel(suivi.demandes.count, "demande")) }
        return morceaux.joined(separator: " · ")
    }
}

/// Les points à retravailler et les demandes de l'élève, notés pendant les séances.
struct NotesView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        let suivi = modele.contenu.contenu.suivi ?? SuiviCours()
        Group {
            if suivi.notes.isEmpty && suivi.demandes.isEmpty {
                ContentUnavailableView("Rien de noté pour l'instant", systemImage: "note.text")
            } else {
                List {
                    if !suivi.notes.isEmpty {
                        Section {
                            ForEach(Array(suivi.notes.enumerated()), id: \.offset) { i, note in
                                Text(Typographie.texteCourant(note.texte, taille: tailleTexte))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.vertical, 2)
                                    .accessibilityLabel(LecteurMaths.texteOral(note.texte))
                                    .accessibilityIdentifier("notes.note.\(i)")
                            }
                        } header: {
                            EnTeteSection(texte: "À retravailler")
                        }
                    }
                    if !suivi.demandes.isEmpty {
                        Section {
                            ForEach(Array(suivi.demandes.enumerated()), id: \.offset) { i, demande in
                                ligneDemande(demande)
                                    .accessibilityIdentifier("notes.demande.\(i)")
                            }
                        } header: {
                            EnTeteSection(texte: "Tes demandes")
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Nos notes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func ligneDemande(_ demande: Demande) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: demande.fait ? "checkmark.circle.fill" : "clock")
                .foregroundStyle(demande.fait ? Palette.juste : Palette.texteSecondaire)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Typographie.texteCourant(demande.texte, taille: tailleTexte))
                    .fixedSize(horizontal: false, vertical: true)
                Text(demande.fait ? "Fait" : "En cours")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(LecteurMaths.texteOral(demande.texte)) \(demande.fait ? "Fait" : "En cours").")
    }
}
