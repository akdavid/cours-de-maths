import SwiftUI

/// Détail d'une notion : boîtes, prochaine révision, entraînement ciblé.
struct DetailNotionView: View {
    @Environment(ModeleApp.self) private var modele
    let notionId: String

    var body: some View {
        if let notion = modele.index.notionParId[notionId] {
            contenu(notion)
        } else {
            ContentUnavailableView("Notion introuvable", systemImage: "questionmark.circle")
        }
    }

    private func contenu(_ notion: Notion) -> some View {
        let questions = modele.index.questions(notion: notion.id)
        let etats = modele.progres.etats
        let boites = Maitrise.boites(questions: questions, etats: etats)
        let disponible = modele.estDisponible(notion)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(notion.titre)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !questions.isEmpty {
                        BarreMaitrise(repartition: Maitrise.repartition(questions: questions, etats: etats))
                    }
                }
                .padding(.vertical, 4)
                if let seance = modele.seance(notion.seance) {
                    NavigationLink(value: Route.seance(seance.numero)) {
                        Label("Séance \(seance.numero) · \(seance.titre)", systemImage: "book.closed")
                    }
                }
            }

            if questions.isEmpty {
                Section {
                    Text("Questions bientôt disponibles")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 12) {
                        ForEach(1...5, id: \.self) { b in
                            colonne(titre: "Boîte \(b)", valeur: boites.parBoite[b], accent: b >= 4)
                        }
                        colonne(titre: "À découvrir", valeur: boites.aDecouvrir, accent: false)
                    }
                    .padding(.vertical, 6)
                    if let prochaine = Maitrise.prochaineRevision(questions: questions, etats: etats, aujourdhui: modele.aujourdhui) {
                        LabeledContent("Prochaine révision",
                                       value: "\(texteJour(prochaine.jour)), \(FormatDate.pluriel(prochaine.nombre, "question"))")
                    }
                } header: {
                    EnTeteSection(texte: "Tes boîtes")
                }

                Section {
                    Button {
                        modele.lancerSerie(notion: notion.id)
                    } label: {
                        Label("S'entraîner sur cette notion", systemImage: "bolt.fill")
                    }
                    .buttonStyle(.principal)
                    .disabled(!disponible)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    if !disponible, let date = Deblocage.dateDeblocage(notion: notion, contenu: modele.contenu.contenu) {
                        Text("Disponible le \(FormatDate.jourSemaineMois(date))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .listRowBackground(Color.clear)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(notion.titre)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func colonne(titre: String, valeur: Int, accent: Bool) -> some View {
        VStack(spacing: 4) {
            Text("\(valeur)")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(accent ? Palette.accent : .primary)
            Text(titre)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .padding(.vertical, 6)
        .background(Palette.fondEcran, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func texteJour(_ jour: JourCalendaire) -> String {
        switch modele.aujourdhui.joursJusqua(jour) {
        case ...0: "aujourd'hui"
        case 1: "demain"
        default: "le \(FormatDate.jourSemaineMois(jour))"
        }
    }
}
