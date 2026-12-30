import SwiftUI

/// Onglet « Séances » : la prochaine, celles qui sont faites, celles à venir. Sans avancement noté par
/// le prof : cette semaine, passées, à venir.
struct ListeSeancesView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(ContentStore.self) private var contenu
    @Environment(Connectivite.self) private var connectivite

    var body: some View {
        let calendrier = modele.calendrier
        let aujourdhui = modele.aujourdhui
        let seances = calendrier.seances
        let note = calendrier.avancementNote
        let courant = note ? nil : calendrier.elementCourant(aujourdhui: aujourdhui)
        let aVenir = seances.filter {
            [.aVenir, .reportee].contains(calendrier.situation($0, aujourdhui: aujourdhui))
        }
        let passees = seances.filter { calendrier.situation($0, aujourdhui: aujourdhui).estDerriere }.reversed()

        Group {
            if seances.isEmpty {
                ContentUnavailableView("Aucune séance", systemImage: "book.closed")
            } else {
                List {
                    if !connectivite.enLigne {
                        BandeauHorsConnexion(sousTitre: "Les PDF téléchargés restent lisibles.")
                            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                            .listRowBackground(Color.clear)
                    }

                    if let prochaine = calendrier.seanceAFaire {
                        Section {
                            LigneSeance(seance: prochaine, sousTitre: sousTitre(prochaine))
                                .listRowBackground(Palette.teinteAccent)
                        } header: {
                            EnTeteSection(texte: "Prochaine séance")
                        }
                    }

                    if let courant {
                        Section {
                            if let seance = courant.seance {
                                LigneSeance(seance: seance, sousTitre: sousTitre(seance))
                                    .listRowBackground(Palette.teinteAccent)
                            } else if let marge = courant.marge {
                                HStack(spacing: 12) {
                                    Image(systemName: "cup.and.saucer.fill")
                                        .foregroundStyle(Palette.serie)
                                        .frame(width: 36, height: 36)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(marge.titre).font(.headline).italic()
                                        Text("Pas de séance cette semaine").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                                .listRowBackground(Palette.teinteAccent)
                                .accessibilityElement(children: .combine)
                            }
                        } header: {
                            EnTeteSection(texte: "Cette semaine")
                        }
                    }

                    // Les séances passées juste après la semaine en cours : leurs fiches et corrigés
                    // sont les seuls déjà publiés.
                    if !passees.isEmpty {
                        Section {
                            ForEach(Array(passees)) { s in
                                LigneSeance(seance: s, sousTitre: sousTitre(s), passee: true)
                            }
                        } header: {
                            EnTeteSection(texte: note ? "Faites" : "Passées")
                        }
                    }

                    if !aVenir.isEmpty {
                        Section {
                            ForEach(aVenir) { s in
                                LigneSeance(seance: s, sousTitre: sousTitre(s))
                            }
                        } header: {
                            EnTeteSection(texte: "À venir")
                        } footer: {
                            pied
                        }
                    } else {
                        Section {} footer: { pied }
                    }
                }
                .listStyle(.insetGrouped)
                .refreshable {
                    await modele.mettreAJourContenu(raison: .manuelle)
                }
            }
        }
        .navigationTitle("Séances")
    }

    private func sousTitre(_ s: Seance) -> String {
        if s.numero == 1 || s.bloc == nil {
            return "\(FormatDate.majuscule(FormatDate.jourSemaineMois(s.semaine))) · Test"
        }
        let bloc = "Bloc \(s.bloc ?? "")"
        // Une semaine passée sans que la séance ait eu lieu ne s'affiche pas : elle serait fausse.
        if modele.calendrier.semainePerimee(s, aujourdhui: modele.aujourdhui) { return bloc }
        return "\(FormatDate.semaineDu(s.semaine)) · \(bloc)"
    }

    private var pied: some View {
        Text(textePied)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }

    private var textePied: String {
        let version = FormatDate.complet(contenu.contenu.misAJour)
        switch contenu.etatMiseAJour {
        case .horsConnexion:
            return "Hors connexion\u{00A0}: tu vois la dernière version enregistrée."
        case .echec(let m, _):
            if m == .siteIndisponible {
                return "Mise à jour impossible\u{00A0}: le site ne répond pas. Nouvel essai au prochain lancement."
            }
            return m.texte
        case .appTropAncienne:
            return "Ce contenu demande une version plus récente de l'app."
        case .aJour(let date):
            return "Contenu du \(version) · vérifié \(FormatDate.momentRelatif(date, aujourdhui: modele.aujourdhui))"
        case .inactif, .enCours:
            if !connectivite.enLigne { return "Hors connexion\u{00A0}: tu vois la dernière version enregistrée." }
            switch contenu.source {
            case .embarque: return "Contenu fourni avec l'app (\(version))"
            case .cache, .reseau: return "Contenu du \(version)"
            }
        }
    }
}

/// Ligne d'une séance dans la liste.
struct LigneSeance: View {
    @Environment(PDFStore.self) private var pdf
    @Environment(\.dynamicTypeSize) private var tailleTexte
    let seance: Seance
    let sousTitre: String
    /// Séance passée : sans fiche, elle n'en aura plus (« Pas de fiche en ligne », pas « Fiche à venir »).
    var passee = false

    var body: some View {
        let disponible = seance.pdf.map { pdf.urlLocale($0) != nil } ?? false
        NavigationLink(value: Route.seance(seance.numero)) {
            Group {
                if tailleTexte.isAccessibilitySize {
                    // Très grande taille : le numéro et l'état au-dessus, le titre sur toute la largeur.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            NumeroSeance(seance: seance)
                            Spacer(minLength: 4)
                            etat(disponible: disponible)
                        }
                        textes
                    }
                } else {
                    HStack(spacing: 12) {
                        NumeroSeance(seance: seance)
                        textes
                        Spacer(minLength: 4)
                        etat(disponible: disponible)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("seance.\(seance.numero)")
        .swipeActions(edge: .trailing) {
            if let chemin = seance.pdf {
                if disponible {
                    Button("Supprimer le PDF", role: .destructive) { pdf.supprimer(chemin) }
                } else {
                    Button("Télécharger") { pdf.telecharger(chemin, titre: seance.titre) }
                        .tint(Palette.accent)
                }
            }
        }
    }

    private var textes: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(seance.titre)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
            Text(sousTitre)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if seance.etat == .moitie {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: "circle.lefthalf.filled")
                        .accessibilityHidden(true)
                    Text(LigneSeance.texteMoitie(seance))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote)
                .foregroundStyle(Palette.serie)
            }
            if !seance.aUneFiche {
                // Sur sa propre ligne : ajouté au sous-titre (« Semaine du 4 janvier · Bloc B »),
                // il le ferait passer sur deux lignes dès la taille de texte par défaut.
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Image(systemName: passee ? "doc" : "doc.badge.clock")
                        .accessibilityHidden(true)
                    Text(EtatFiche.texteSansFiche(passee: passee))
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }

    /// « À moitié, reste : les puissances de 10 ».
    nonisolated static func texteMoitie(_ s: Seance) -> String {
        let reste = s.reste.map { Normaliseur.rogner($0) } ?? ""
        return "À moitié" + (reste.isEmpty ? "" : ", reste\u{00A0}: \(reste)")
    }

    /// Une icône de largeur fixe, jamais un libellé : le sous-titre ne passe pas sur deux lignes.
    /// VoiceOver lit l'état.
    @ViewBuilder
    private func etat(disponible: Bool) -> some View {
        Group {
            if disponible {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Palette.juste)
                    .accessibilityLabel("disponible hors connexion")
            }
        }
        .font(.body)
        .frame(minWidth: 24)
    }
}
