import SwiftUI

/// Onglet « Aujourd'hui ».
struct AujourdhuiView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(ReglagesStore.self) private var reglages
    @Environment(Connectivite.self) private var connectivite
    @Environment(Routeur.self) private var routeur
    /// Résultat d'une actualisation manuelle qui n'a pas abouti.
    @State private var messageActualisation: String?

    var body: some View {
        let aujourdhui = modele.aujourdhui
        // Avec des consignes, elles passent en premier : c'est ce que l'élève vient chercher.
        // Le compte à rebours descend, et la ligne de la date en garde l'essentiel (« J−173 »).
        let avecConsignes = !modele.consignes.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ligneDate(aujourdhui, avecJours: avecConsignes)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)

                if avecConsignes {
                    CarteAFaire(consignes: modele.consignes)
                } else {
                    CarteCompteARebours(epreuves: modele.contenu.contenu.epreuves, aujourdhui: aujourdhui)
                }

                if let messageActualisation {
                    Label(messageActualisation, systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                        .accessibilityIdentifier("aujourdhui.messageActualisation")
                }

                if !avecConsignes { CarteSemaine() }

                BoutonAutomatismesDuJour()
                    .padding(.top, 4)

                if avecConsignes { CarteSemaine() }

                if let suivi = modele.contenu.contenu.suivi, !(suivi.notes.isEmpty && suivi.demandes.isEmpty) {
                    CarteNotes(suivi: suivi)
                }

                if avecConsignes {
                    CarteCompteARebours(epreuves: modele.contenu.contenu.epreuves, aujourdhui: aujourdhui)
                }

                CarteSerieJours(serie: modele.serieActuelle,
                                record: modele.record,
                                semaine: SerieDeJours.semaine(joursActifs: modele.progres.joursActifs, aujourdhui: aujourdhui))

                Text(modele.encouragement)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("aujourdhui.encouragement")

                if modele.afficherCarteRappel {
                    CarteRappel()
                }

                if !connectivite.enLigne {
                    Text("Hors connexion · contenu du \(FormatDate.complet(modele.contenu.contenu.misAJour))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Palette.fondEcran)
        .navigationTitle("Aujourd'hui")
        .refreshable {
            await modele.mettreAJourContenu(raison: .manuelle)
            messageActualisation = AujourdhuiView.message(apres: modele.contenu.etatMiseAJour)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    routeur.reglagesAffiches = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Réglages")
                .accessibilityIdentifier("aujourdhui.reglages")
            }
        }
    }

    /// « Mercredi 30 décembre », ou « Mercredi 30 décembre · J−173 » quand le compte à rebours est plus bas.
    private func ligneDate(_ jour: JourCalendaire, avecJours: Bool) -> Text {
        let date = FormatDate.majuscule(FormatDate.jourSemaineMois(jour))
        guard avecJours, let n = CompteARebours.joursAvant(epreuve: modele.epreuveAnticipee, aujourdhui: jour), n > 0 else {
            return Text(date)
        }
        return Text("\(date) · J\u{2212}\(n)")
            .accessibilityLabel("\(date), \(FormatDate.pluriel(n, "jour")) avant l'épreuve anticipée")
    }
}

extension AujourdhuiView {
    /// Le message à afficher après « tirer pour actualiser », nil si tout s'est bien passé.
    static func message(apres etat: ContentStore.EtatMiseAJour) -> String? {
        switch etat {
        case .horsConnexion: "Pas de connexion\u{00A0}: tu vois la dernière version enregistrée."
        case .echec(.siteIndisponible, _): "Mise à jour impossible\u{00A0}: le site ne répond pas. Réessaie plus tard."
        case .echec(let m, _): m.texte
        case .appTropAncienne: "Ce contenu demande une version plus récente de l'app."
        case .inactif, .enCours, .aJour: nil
        }
    }
}

/// Bouton « Automatismes du jour » et sa légende.
struct BoutonAutomatismesDuJour: View {
    @Environment(ModeleApp.self) private var modele

    var body: some View {
        let apercu = modele.apercuDuJour
        let fait = modele.derniereSerieAujourdhui
        VStack(spacing: 8) {
            Group {
                if let fait {
                    Button {
                        modele.lancerSerieDuJour()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.fill").accessibilityHidden(true)
                            Text("Automatismes du jour")
                            Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                            Text("Fait")
                        }
                    }
                    .buttonStyle(.secondaire)
                    .accessibilityLabel("Automatismes du jour, Fait")
                    .accessibilityHint(BoutonAutomatismesDuJour.legendeFait(fait))
                } else {
                    Button {
                        modele.lancerSerieDuJour()
                    } label: {
                        Label("Automatismes du jour", systemImage: "bolt.fill")
                    }
                    .buttonStyle(.principal)
                }
            }
            .disabled(apercu.total == 0)
            .accessibilityIdentifier("aujourdhui.automatismes")

            Text(legende(apercu, fait: fait))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(fait != nil)
        }
    }

    private func legende(_ a: ApercuSerie, fait: ResumeSerie?) -> String {
        if let fait { return BoutonAutomatismesDuJour.legendeFait(fait) }
        return BoutonAutomatismesDuJour.legende(a)
    }

    /// « Fait aujourd'hui : 8 sur 10. » (« série arrêtée » pour une série partielle).
    nonisolated static func legendeFait(_ fait: ResumeSerie) -> String {
        let arretee = fait.partielle ? " (série arrêtée)" : ""
        return "Fait aujourd'hui\u{00A0}: \(fait.nbJustes) sur \(fait.nbQuestions)\(arretee). Tu peux refaire une série."
    }

    /// « 10 questions · environ 5 minutes · 3 à revoir · 7 nouvelles » (morceaux non nuls).
    nonisolated static func legende(_ a: ApercuSerie) -> String {
        guard a.total > 0 else { return "Pas encore de questions disponibles." }
        var morceaux = [FormatDate.pluriel(a.total, "question"), "environ " + FormatDate.pluriel(a.minutes, "minute")]
        if a.aRevoir > 0 { morceaux.append("\(a.aRevoir) à revoir") }
        if a.nouvelles > 0 { morceaux.append(FormatDate.pluriel(a.nouvelles, "nouvelle")) }
        return morceaux.joined(separator: " · ")
    }
}

/// Carte « Un rappel chaque jour ? », ou « Ton rappel est en pause » si le rappel a été suspendu
/// faute d'autorisation sur cet iPhone (réglages restaurés).
struct CarteRappel: View {
    @Environment(ModeleApp.self) private var modele
    @State private var alerteRefus = false
    @State private var enCours = false

    var body: some View {
        let suspendu = modele.rappel.rappelSuspendu
        Carte(espacement: 12) {
            HStack(spacing: 10) {
                Image(systemName: suspendu ? "bell.slash" : "bell.badge")
                    .font(.title3)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text(suspendu ? "Ton rappel est en pause" : "Un rappel chaque jour\u{00A0}?").font(.headline)
            }
            Text(suspendu
                 ? "Les notifications ne sont pas encore autorisées sur cet iPhone. Touche «\u{00A0}Activer\u{00A0}» pour les autoriser."
                 : "Une notification à l'heure de ton choix, seulement si tu n'as pas encore fait tes automatismes.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { boutons }
                VStack(spacing: 8) { boutons }
            }
        }
        .alert("Notifications refusées", isPresented: $alerteRefus) {
            Button("Ouvrir les Réglages") { OuvrirReglagesSysteme.ouvrir() }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Pour recevoir le rappel, autorise les notifications de Maths STMG dans les Réglages de l'iPhone.")
        }
    }

    @ViewBuilder
    private var boutons: some View {
        Button("Activer") {
            enCours = true
            Task {
                let resultat = await modele.activerRappelDepuisCarte()
                enCours = false
                if resultat == .dejaRefusee { alerteRefus = true }
            }
        }
        .buttonStyle(StyleBoutonPrincipal(hauteurMin: 44))
        .disabled(enCours)
        Button("Plus tard") {
            modele.masquerCarteRappel()
        }
        .buttonStyle(StyleBoutonSecondaire(hauteurMin: 44))
    }
}

/// Ouvre la page de l'app dans les Réglages de l'iPhone.
enum OuvrirReglagesSysteme {
    @MainActor
    static func ouvrir() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
