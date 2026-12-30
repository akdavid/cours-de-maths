import SwiftUI

/// La TabView, la feuille Réglages et le plein écran de la série.
struct RacineView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(Routeur.self) private var routeur
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var routeur = routeur
        TabView(selection: $routeur.onglet) {
            NavigationStack {
                AujourdhuiView().destinationsApp()
            }
            .tabItem { Label("Aujourd'hui", systemImage: "sun.max") }
            // Les consignes qui restent, visibles depuis tous les onglets.
            .badge(modele.consignesRestantes)
            .tag(Routeur.Onglet.aujourdhui)

            NavigationStack {
                AutomatismesView().destinationsApp()
            }
            .tabItem { Label("Automatismes", systemImage: "bolt") }
            .tag(Routeur.Onglet.automatismes)

            NavigationStack {
                ListeSeancesView().destinationsApp()
            }
            .tabItem { Label("Séances", systemImage: "book.closed") }
            .tag(Routeur.Onglet.seances)

            NavigationStack {
                CalendrierView().destinationsApp()
            }
            .tabItem { Label("Calendrier", systemImage: "calendar") }
            .tag(Routeur.Onglet.calendrier)
        }
        .sheet(isPresented: $routeur.reglagesAffiches, onDismiss: { modele.reglagesFermes() }) {
            ReglagesView()
                .presentationDetents([.large])
        }
        .fullScreenCover(item: $routeur.serieEnCours) { serie in
            SerieView(serie: serie)
        }
        .task {
            await modele.demarrer()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await modele.passerAuPremierPlan() }
            // Fermée depuis le sélecteur d'apps, l'app ne passe pas toujours par .background.
            case .inactive, .background: modele.quitterLePremierPlan()
            @unknown default: break
            }
            if phase == .background, !modele.config.modeTest { ActualisationFond.planifier() }
        }
        .task(id: ConsignesALEcran(textes: modele.consignes.map(\.texte), visible: scenePhase == .active)) {
            if scenePhase == .active { await modele.marquerConsignesVues() }
        }
    }
}

private struct ConsignesALEcran: Equatable {
    let textes: [String]
    let visible: Bool
}

/// Les destinations empilées, communes aux onglets.
struct DestinationRoute: View {
    let route: Route

    var body: some View {
        switch route {
        case .seance(let n): DetailSeanceView(numero: n)
        case .notion(let id): DetailNotionView(notionId: id)
        case .notes: NotesView()
        case .pdf(let chemin, let titre, let nom): LecteurPDFView(chemin: chemin, titre: titre, nomFichier: nom)
        }
    }
}

extension View {
    func destinationsApp() -> some View {
        navigationDestination(for: Route.self) { DestinationRoute(route: $0) }
    }
}
