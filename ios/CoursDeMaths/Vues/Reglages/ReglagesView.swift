import SwiftUI

/// Réglages, en feuille depuis Aujourd'hui.
struct ReglagesView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(ReglagesStore.self) private var reglages
    @Environment(RappelService.self) private var rappel
    @Environment(ContentStore.self) private var contenu
    @Environment(PDFStore.self) private var pdf
    @Environment(\.dismiss) private var dismiss

    @State private var alerteRefus = false
    /// Valeur affichée par l'interrupteur pendant la demande d'autorisation (affichage optimiste).
    @State private var rappelDemande: Bool?
    @State private var annoncesDemandees: Bool?
    @State private var confirmationReinitialiser = false
    @State private var confirmationSupprimerPDF = false
    @State private var miseAJourEnCours = false
    @State private var resultatMiseAJour: String?

    var body: some View {
        @Bindable var reglages = reglages
        NavigationStack {
            Form {
                sectionRappel
                sectionConsignes
                sectionContenu
                sectionAutomatismes
                sectionHorsConnexion
                sectionAPropos
                sectionProf
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .alert("Notifications refusées", isPresented: $alerteRefus) {
                Button("Ouvrir les Réglages") { OuvrirReglagesSysteme.ouvrir() }
                Button("OK", role: .cancel) {}
            } message: {
                Text("Pour les recevoir, autorise les notifications de Maths STMG dans les Réglages de l'iPhone.")
            }
        }
    }

    // MARK: Rappel

    private var sectionRappel: some View {
        Section {
            Toggle("Me rappeler chaque jour", isOn: Binding(
                get: { rappelDemande ?? reglages.rappelActif },
                set: { actif in
                    rappelDemande = actif
                    Task {
                        if actif {
                            // L'alerte maison seulement si la permission était déjà refusée :
                            // après un refus dans la fenêtre système, l'élève vient de répondre.
                            if await rappel.activerEnDetail() == .dejaRefusee { alerteRefus = true }
                        } else {
                            await rappel.desactiver()
                        }
                        rappelDemande = nil
                    }
                }))
            .accessibilityIdentifier("reglages.rappel")

            if reglages.rappelActif {
                DatePicker("Heure", selection: Binding(
                    get: { reglages.dateRappel() },
                    set: { date in
                        reglages.definirHeure(date)
                        rappel.replanifierDiffere()
                    }), displayedComponents: .hourAndMinute)
            }
        } header: {
            EnTeteSection(texte: "Rappel quotidien")
        } footer: {
            if reglages.rappelActif && rappel.autorisation == .refusee {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Les notifications sont désactivées pour Maths STMG. Tu peux les autoriser dans les Réglages de l'iPhone.")
                    Button("Ouvrir les Réglages de l'iPhone") { OuvrirReglagesSysteme.ouvrir() }
                        .font(.footnote.weight(.semibold))
                }
            } else if !reglages.rappelActif && rappel.rappelSuspendu {
                Label(ReglagesView.texteRappelSuspendu, systemImage: "exclamationmark.triangle")
                    .accessibilityIdentifier("reglages.rappelSuspendu")
            } else {
                Text("Une notification par jour à l'heure choisie, seulement si tu n'as pas encore fait tes automatismes.")
            }
        }
    }

    // MARK: Consignes

    private var sectionConsignes: some View {
        Section {
            Toggle("Me prévenir des nouvelles consignes", isOn: Binding(
                get: { annoncesDemandees ?? (reglages.alerteConsignes && rappel.autorisation == .accordee) },
                set: { actif in
                    guard actif else {
                        reglages.alerteConsignes = false
                        return
                    }
                    annoncesDemandees = true
                    Task {
                        if await rappel.autoriserAnnonces() == .dejaRefusee { alerteRefus = true }
                        annoncesDemandees = nil
                    }
                }))
            .accessibilityIdentifier("reglages.consignes")
        } header: {
            EnTeteSection(texte: "Consignes")
        } footer: {
            Text("Même fermée, l'app vérifie le site de temps en temps\u{00A0}: la notification peut arriver quelques heures après. Garde l'app dans le sélecteur d'apps, sinon l'iPhone ne vérifie plus.")
        }
    }

    // MARK: Contenu

    private var sectionContenu: some View {
        Section {
            Button {
                Task {
                    miseAJourEnCours = true
                    resultatMiseAJour = nil
                    await modele.mettreAJourContenu(raison: .manuelle)
                    miseAJourEnCours = false
                    resultatMiseAJour = texteResultat
                }
            } label: {
                HStack {
                    Text("Mettre à jour le contenu")
                    Spacer()
                    if miseAJourEnCours { ProgressView() }
                }
            }
            .disabled(miseAJourEnCours)
            .accessibilityIdentifier("reglages.miseAJour")

            if let resultatMiseAJour {
                Text(resultatMiseAJour)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            LabeledContent("Version du contenu", value: FormatDate.complet(contenu.contenu.misAJour))
            LabeledContent("Provenance", value: contenu.source.libelle)
            LabeledContent("Dernière vérification", value: texteVerification)
            if let erreur = contenu.erreurInstantane {
                Text(erreur).font(.footnote).foregroundStyle(Palette.faux)
            }
        } header: {
            EnTeteSection(texte: "Contenu")
        }
    }

    private var texteVerification: String {
        guard let date = contenu.derniereVerification else { return "Jamais" }
        return FormatDate.majuscule(FormatDate.momentRelatif(date, aujourdhui: modele.aujourdhui))
            .replacingOccurrences(of: " à ", with: ", ")
    }

    private var texteResultat: String {
        switch contenu.etatMiseAJour {
        case .aJour: contenu.dernierDiff?.message ?? "Le contenu est à jour."
        case .horsConnexion: "Pas de connexion\u{00A0}: réessaie plus tard."
        case .echec(let m, _): m.texte
        case .appTropAncienne: "Ce contenu demande une version plus récente de l'app."
        case .inactif, .enCours: modele.dependances.reseauAutorise ? "Le contenu est à jour." : "Mise à jour désactivée en mode test."
        }
    }

    // MARK: Automatismes

    private var sectionAutomatismes: some View {
        Section {
            Toggle("Débloquer toutes les notions", isOn: Binding(
                get: { reglages.toutDebloquer },
                set: { reglages.toutDebloquer = $0 }))
            .accessibilityIdentifier("reglages.toutDebloquer")

            Button("Réinitialiser ma progression", role: .destructive) {
                confirmationReinitialiser = true
            }
            .accessibilityIdentifier("reglages.reinitialiser")
            // Des alertes plutôt que des confirmationDialog : sous iOS 26, ceux-ci s'ouvrent en popover
            // sans bouton « Annuler » visible (comme l'arrêt d'une série).
            .alert("Réinitialiser ta progression\u{00A0}?", isPresented: $confirmationReinitialiser) {
                Button("Annuler", role: .cancel) {}
                Button("Réinitialiser", role: .destructive) {
                    Task { await modele.reinitialiserProgression() }
                }
            } message: {
                Text("Les boîtes, l'historique des séries, ta série de jours et les consignes cochées seront effacés. C'est définitif.")
            }

            if modele.progres.sauvegardeEnEchec {
                AvertissementSauvegarde()
            }
        } header: {
            EnTeteSection(texte: "Automatismes")
        } footer: {
            Text("Pour t'entraîner en avance sur des notions pas encore vues en séance.")
        }
    }

    // MARK: Hors connexion

    private var sectionHorsConnexion: some View {
        Section {
            LabeledContent("PDF téléchargés",
                           value: pdf.nombre == 0 ? "Aucun" : "\(pdf.nombre) · \(FormatDate.taille(pdf.tailleTotale))")
            Button("Supprimer les PDF téléchargés", role: .destructive) {
                confirmationSupprimerPDF = true
            }
            .disabled(pdf.nombre == 0)
            .alert(pdf.nombre == 1 ? "Supprimer le PDF\u{00A0}?" : "Supprimer les \(pdf.nombre)\u{00A0}PDF\u{00A0}?",
                   isPresented: $confirmationSupprimerPDF) {
                Button("Annuler", role: .cancel) {}
                Button("Supprimer", role: .destructive) { pdf.supprimerTout() }
            } message: {
                Text(pdf.nombre == 1 ? "Tu pourras le télécharger à nouveau." : "Tu pourras les télécharger à nouveau.")
            }
        } header: {
            EnTeteSection(texte: "Hors connexion")
        }
    }

    // MARK: À propos

    private var sectionAPropos: some View {
        Section {
            LabeledContent("Maths STMG", value: "Version \(ReglagesView.version)")
            Link(destination: AdresseSite.base) {
                Label("Site du cours", systemImage: "arrow.up.right.square")
            }
            .accessibilityIdentifier("reglages.site")
            Text("Pour s'entraîner chaque jour aux automatismes du bac STMG, en lien avec les séances du cours.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text("Confidentialité").font(.subheadline.weight(.semibold))
                Text("Ta progression reste sur ton iPhone. L'app ne collecte aucune donnée et ne contient aucun traceur.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } header: {
            EnTeteSection(texte: "À propos")
        }
    }

    // MARK: Espace prof

    private var sectionProf: some View {
        Section {
            NavigationLink {
                EspaceProfView()
            } label: {
                Label("Espace prof", systemImage: "graduationcap")
            }
            .accessibilityIdentifier("reglages.prof")
        }
    }

    static let texteRappelSuspendu = "Ton rappel était activé, mais les notifications ne sont pas encore autorisées "
        + "sur cet iPhone. Active l'interrupteur pour les autoriser et retrouver ton rappel."

    static var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = info?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
