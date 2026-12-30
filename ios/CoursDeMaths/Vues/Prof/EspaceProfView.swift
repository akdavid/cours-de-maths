import AVFoundation
import PhotosUI
import SwiftUI

/// L'espace du prof, depuis les Réglages : connexion, puis scan des copies de séance.
struct EspaceProfView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(EspaceProf.self) private var prof

    /// La page admin explique, étape par étape, comment créer la clé.
    private static let pageAdmin = AdresseSite.base.appending(path: "admin.html")

    @State private var saisie = ""
    @State private var seanceChoisie: Int?
    @State private var scannerOuvert = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var cameraRefusee = false
    @State private var confirmationDeconnexion = false

    var body: some View {
        Form {
            if prof.connecte {
                sectionScanner
                if !prof.enAttente.isEmpty { sectionEnAttente }
                sectionEnvoyees
                sectionCompte
            } else {
                sectionConnexion
            }
        }
        .navigationTitle("Espace prof")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prof.actualiser() }
        .fullScreenCover(isPresented: $scannerOuvert) {
            ScannerView { resultat in
                scannerOuvert = false
                switch resultat {
                case .pages(let scan):
                    let seance = seance
                    Task {
                        await prof.ajouter(seance: seance, nombre: scan.pageCount) { i in
                            autoreleasepool { CopiePDF.page(scan.imageOfPage(at: i)) }
                        }
                    }
                case .annule: break
                case .echec: prof.erreur = "Le scanner s'est arrêté. Réessaie."
                }
            }
            .ignoresSafeArea()
        }
        .onChange(of: photos) { _, choix in
            guard !choix.isEmpty else { return }
            photos = []
            let seance = seance
            Task {
                await prof.ajouter(seance: seance, nombre: choix.count) { i in
                    guard let photo = try? await choix[i].loadTransferable(type: Data.self) else { return nil }
                    return CopiePDF.page(photo)
                }
            }
        }
        .alert("Appareil photo refusé", isPresented: $cameraRefusee) {
            Button("Ouvrir les Réglages") { OuvrirReglagesSysteme.ouvrir() }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Pour scanner une copie, autorise l'appareil photo pour Maths STMG dans les Réglages de l'iPhone.")
        }
    }

    // MARK: Connexion

    private var sectionConnexion: some View {
        Section {
            SecureField("Clé GitHub", text: $saisie)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(connecter)
                .accessibilityLabel("Clé GitHub")
                .accessibilityIdentifier("prof.cle")
            Button(action: connecter) {
                HStack {
                    Text("Se connecter")
                    Spacer()
                    if prof.verification { ProgressView() }
                }
            }
            .disabled(saisie.isEmpty || prof.verification)
            .accessibilityIdentifier("prof.connecter")
            texteErreur
        } header: {
            EnTeteSection(texte: "Connexion")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("Réservé au prof. Colle la clé qui ouvre la page admin du site. Elle reste dans le trousseau de cet iPhone, jusqu'à la déconnexion.")
                Link("Comment créer la clé", destination: Self.pageAdmin)
                    .font(.footnote.weight(.semibold))
            }
        }
    }

    private func connecter() {
        Task {
            // Une clé collée avec un retour à la ligne valide avant que le champ ait transmis son texte.
            try? await Task.sleep(for: .milliseconds(50))
            guard !saisie.isEmpty else { return }
            await prof.connecter(saisie)
            guard prof.connecte else { return }
            saisie = ""
            await prof.actualiser()
        }
    }

    // MARK: Scanner

    /// Par défaut, la prochaine séance du parcours : le scan se fait en général avant de la valider.
    private var seance: Int {
        seanceChoisie ?? modele.calendrier.seanceAFaire?.numero ?? modele.contenu.contenu.seances.first?.numero ?? 1
    }

    private var occupe: Bool { prof.preparation || prof.envoiEnCours != nil }

    private var sectionScanner: some View {
        Section {
            Picker("Séance", selection: Binding(get: { seance }, set: { seanceChoisie = $0 })) {
                ForEach(modele.contenu.contenu.seances) { s in
                    Text("\(s.numero) · \(s.titre)").tag(s.numero)
                }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("prof.seance")

            if ScannerView.disponible || modele.config.profDemo {
                Button { scanner() } label: {
                    Label("Scanner la copie de la séance\u{00A0}\(seance)", systemImage: "doc.viewfinder")
                }
                .accessibilityIdentifier("prof.scanner")
            }
            PhotosPicker(selection: $photos, maxSelectionCount: 20, selectionBehavior: .ordered, matching: .images) {
                Label("Choisir des photos", systemImage: "photo.on.rectangle")
            }
            .accessibilityIdentifier("prof.photos")

            if prof.preparation || prof.envoiEnCours != nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(prof.preparation ? "Préparation du PDF…" : "Envoi en cours…").foregroundStyle(.secondary)
                }
            }
            texteErreur
        } header: {
            EnTeteSection(texte: "Copie de séance")
        } footer: {
            Text("Toutes les pages d'un scan forment un seul PDF. Il part dans ton dépôt GitHub privé, jamais sur le site.")
        }
        .disabled(occupe)
    }

    private func scanner() {
        #if DEBUG
        if modele.config.profDemo {
            let seance = seance
            Task { await prof.ajouter(seance: seance, nombre: 2) { ProfDemo.page($0) } }
            return
        }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted: cameraRefusee = true
        default: scannerOuvert = true
        }
    }

    @ViewBuilder private var texteErreur: some View {
        if let erreur = prof.erreur {
            Label(erreur, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(Palette.faux)
                .accessibilityIdentifier("prof.erreur")
        }
    }

    // MARK: Listes

    private var sectionEnAttente: some View {
        Section {
            ForEach(prof.enAttente) { ligne($0) }
                .onDelete { rangs in rangs.map { prof.enAttente[$0] }.forEach(prof.supprimer) }
            Button("Envoyer maintenant") { Task { await prof.envoyerTout() } }
                .accessibilityIdentifier("prof.renvoyer")
        } header: {
            EnTeteSection(texte: "Pas encore envoyées")
        } footer: {
            Text("Gardées sur cet iPhone. Elles partiront à la prochaine ouverture de cet écran, avec du réseau.")
        }
        .disabled(occupe)
    }

    private var sectionEnvoyees: some View {
        Section {
            if let copies = prof.envoyees {
                if copies.isEmpty {
                    Text("Aucune copie pour l'instant.").foregroundStyle(.secondary)
                } else {
                    ForEach(copies) { ligne($0) }
                }
            } else if prof.erreur == nil {
                ProgressView()
            } else {
                Text("Liste indisponible.").foregroundStyle(.secondary)
            }
        } header: {
            EnTeteSection(texte: "Envoyées")
        }
    }

    private func ligne(_ copie: CopieScannee) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(copie.titre)
            Text(copie.moment).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("prof.copie.\(copie.seance)")
    }

    // MARK: Compte

    private var sectionCompte: some View {
        Section {
            Link(destination: Self.pageAdmin) {
                Label("Page admin du site", systemImage: "arrow.up.right.square")
            }
            Button("Se déconnecter", role: .destructive) { confirmationDeconnexion = true }
                .accessibilityIdentifier("prof.deconnecter")
                .alert("Se déconnecter\u{00A0}?", isPresented: $confirmationDeconnexion) {
                    Button("Annuler", role: .cancel) {}
                    Button("Se déconnecter", role: .destructive) {
                        saisie = ""
                        prof.deconnecter()
                    }
                } message: {
                    Text(prof.enAttente.isEmpty
                         ? "La clé sera effacée de cet iPhone."
                         : "La clé sera effacée de cet iPhone. Les copies pas encore envoyées y restent, jusqu'à ta prochaine connexion.")
                }
        }
        .disabled(occupe)
    }
}
