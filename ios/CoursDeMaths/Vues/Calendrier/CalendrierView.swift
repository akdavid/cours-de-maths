import SwiftUI

/// Onglet « Calendrier » : le parcours, puis les semaines par mois.
struct CalendrierView: View {
    @Environment(ModeleApp.self) private var modele
    @State private var positionne = false

    var body: some View {
        let calendrier = modele.calendrier
        let aujourdhui = modele.aujourdhui
        let cible = idCible(calendrier, aujourdhui: aujourdhui)
        ScrollViewReader { proxy in
            List {
                Section {
                    CarteParcours()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                ForEach(calendrier.parMois(), id: \.cle) { mois in
                    Section {
                        ForEach(mois.elements) { element in
                            LigneSemaine(element: element, statut: calendrier.statut(element, aujourdhui: aujourdhui),
                                         situation: calendrier.avancementNote
                                             ? element.seance.map { calendrier.situation($0, aujourdhui: aujourdhui) } : nil)
                                .id(element.id)
                        }
                    } header: {
                        EnTeteSection(texte: FormatDate.moisAnnee(cle: mois.cle))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Calendrier")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Aujourd'hui") {
                        guard let cible else { return }
                        withAnimation { proxy.scrollTo(cible, anchor: .center) }
                    }
                    .disabled(cible == nil)
                }
            }
            .task {
                guard !positionne, let cible else { return }
                positionne = true
                try? await Task.sleep(for: .milliseconds(80))
                proxy.scrollTo(cible, anchor: .center)
            }
        }
    }

    /// La semaine en cours, sinon le prochain élément.
    private func idCible(_ calendrier: CalendrierParcours, aujourdhui: JourCalendaire) -> String? {
        if let e = calendrier.elementCourant(aujourdhui: aujourdhui) { return e.id }
        return calendrier.elements.first { calendrier.statut($0, aujourdhui: aujourdhui) != .passee }?.id
            ?? calendrier.elements.last?.id
    }
}
