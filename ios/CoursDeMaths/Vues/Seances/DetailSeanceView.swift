import SwiftUI

/// Détail d'une séance : page web, PDF hors connexion, documents liés, automatismes.
struct DetailSeanceView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(Connectivite.self) private var connectivite
    @Environment(PDFStore.self) private var pdf
    let numero: Int
    @State private var pageOuverte: PageWeb?

    var body: some View {
        if let seance = modele.seance(numero) {
            contenu(seance)
                .fullScreenCover(item: $pageOuverte) { page in
                    VueSafari(url: page.url).ignoresSafeArea()
                }
                .task(id: connectivite.enLigne) {
                    guard connectivite.enLigne else { return }
                    for chemin in cheminsPDF(seance) {
                        await pdf.rafraichirSiModifie(chemin, titre: seance.titre)
                    }
                }
        } else {
            ContentUnavailableView("Séance introuvable", systemImage: "book.closed")
        }
    }

    private func cheminsPDF(_ s: Seance) -> [String] {
        ([s.pdf] + s.documents.map(\.pdf)).compactMap { $0 }
    }

    private func contenu(_ seance: Seance) -> some View {
        let calendrier = modele.calendrier
        let situation = calendrier.situation(seance, aujourdhui: modele.aujourdhui)
        let notions = modele.index.notionsParSeance[seance.numero] ?? []
        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("SÉANCE \(seance.numero)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(seance.titre)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.titre")
                    if !calendrier.semainePerimee(seance, aujourdhui: modele.aujourdhui) {
                        Text(FormatDate.semaineDetaillee(seance.semaine))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 8) {
                        if let bloc = modele.bloc(seance.bloc) {
                            BadgeBloc(bloc: bloc)
                        }
                        CapsuleStatut(situation: situation)
                            .accessibilityIdentifier("detail.situation")
                    }
                    if seance.etat == .moitie, let reste = seance.reste, !Normaliseur.rogner(reste).isEmpty {
                        Text("Il reste à voir\u{00A0}: \(Normaliseur.rogner(reste)).")
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                if seance.aUneFiche {
                    if let page = seance.page {
                        LignePage(titre: "Lire la page web", chemin: page, identifiant: "detail.page") { pageOuverte = PageWeb(url: $0) }
                    }
                    if let chemin = seance.pdf {
                        LignePDF(chemin: chemin, titre: seance.titre, libelle: nil, identifiant: "detail.pdf",
                                 nomFichier: PDFPartage.nom(seance: seance.numero, titre: seance.titre))
                    }
                } else {
                    let passee = situation.estDerriere
                    VStack(spacing: 8) {
                        Image(systemName: passee ? "doc" : "doc.badge.clock")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(EtatFiche.texteSansFiche(passee: passee)).font(.headline)
                        Text(passee ? "Cette séance n'a pas de fiche sur le site."
                                    : "Elle sera publiée sur le site avant la séance.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("detail.ficheAVenir")
                }
            } header: {
                EnTeteSection(texte: "Fiche de la séance")
            }

            if !seance.documents.isEmpty {
                Section {
                    ForEach(Array(seance.documents.enumerated()), id: \.offset) { i, doc in
                        if let page = doc.page {
                            LignePage(titre: "\(doc.titre) · page web", chemin: page, identifiant: "detail.document.\(i)") {
                                pageOuverte = PageWeb(url: $0)
                            }
                        }
                        if let chemin = doc.pdf {
                            LignePDF(chemin: chemin, titre: doc.titre, libelle: "\(doc.titre) · PDF",
                                     identifiant: doc.page == nil ? "detail.document.\(i)" : "detail.document.\(i).pdf",
                                     nomFichier: PDFPartage.nom(seance: seance.numero, titre: doc.titre))
                        }
                    }
                } header: {
                    EnTeteSection(texte: "Documents liés")
                }
            }

            if !notions.isEmpty {
                Section {
                    ForEach(notions) { notion in
                        ligneNotion(notion)
                    }
                } header: {
                    EnTeteSection(texte: "Automatismes de la séance")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Séance \(seance.numero)")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func ligneNotion(_ notion: Notion) -> some View {
        let questions = modele.index.questions(notion: notion.id)
        let disponible = modele.estDisponible(notion)
        VStack(alignment: .leading, spacing: 8) {
            Text(notion.titre).font(.body)
            if !disponible, let date = Deblocage.dateDeblocage(notion: notion, contenu: modele.contenu.contenu) {
                Label("Disponible le \(FormatDate.jourSemaineMois(date))", systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if questions.isEmpty {
                Text("Questions bientôt disponibles")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                BarreMaitrise(repartition: modele.repartition(notion: notion.id))
                Button {
                    modele.lancerSerie(notion: notion.id)
                } label: {
                    Label("S'entraîner sur cette notion", systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }
}

/// « Lire la page web » : SFSafariViewController, désactivé hors connexion.
struct LignePage: View {
    @Environment(Connectivite.self) private var connectivite
    let titre: String
    let chemin: String
    let identifiant: String
    let ouvrir: (URL) -> Void

    var body: some View {
        let url = AdresseSite.url(pour: chemin)
        let actif = connectivite.enLigne && url != nil
        Button {
            if let url { ouvrir(url) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "safari")
                    .font(.title3)
                    .foregroundStyle(actif ? Palette.accent : Palette.texteSecondaire)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(titre)
                        .foregroundStyle(actif ? Palette.accent : Palette.texteSecondaire)
                    if !connectivite.enLigne {
                        Text("Il faut une connexion pour la page web.")
                            .font(.footnote)
                            .foregroundStyle(Palette.texteSecondaire)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(uiColor: .tertiaryLabel))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .disabled(!actif)
        .accessibilityLabel(titre)
        .accessibilityValue(connectivite.enLigne ? "" : "Il faut une connexion pour la page web.")
        .accessibilityIdentifier(identifiant)
    }
}
