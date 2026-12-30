import SwiftUI
import UserNotifications

@main
struct CoursDeMathsApp: App {
    @State private var modele: ModeleApp
    private let delegue: DelegueNotifications

    init() {
        let config = ConfigurationLancement.processus
        if config.uiTests {
            UIView.setAnimationsEnabled(false)
        }
        let modele = ModeleApp(config: config, dependances: .pour(config))
        _modele = State(initialValue: modele)
        delegue = DelegueNotifications(modele: modele)
        if !config.modeTest {
            UNUserNotificationCenter.current().delegate = delegue
        }
    }

    var body: some Scene {
        WindowGroup {
            if modele.config.hoteTestsUnitaires {
                // L'app sert d'hôte aux tests unitaires : rien d'autre ne démarre.
                Color.clear
            } else {
                let sansAnimation = modele.config.uiTests
                RacineView()
                    .environment(modele)
                    .environment(modele.contenu)
                    .environment(modele.progres)
                    .environment(modele.reglages)
                    .environment(modele.pdf)
                    .environment(modele.connectivite)
                    .environment(modele.rappel)
                    .environment(modele.horloge)
                    .environment(modele.routeur)
                    .environment(modele.prof)
                    .environment(\.modeTestsUI, modele.config.uiTests)
                    .environment(\.locale, Locale(identifier: "fr_FR"))
                    .preferredColorScheme(modele.config.sombre ? .dark : nil)
                    .tint(Palette.accent)
                    // Tests d'interface : aucune animation SwiftUI, en plus de UIView.setAnimationsEnabled(false).
                    // Les touchers ne tombent plus pendant une transition.
                    .transaction { transaction in
                        if sansAnimation {
                            transaction.animation = nil
                            transaction.disablesAnimations = true
                        }
                    }
            }
        }
        .backgroundTask(.appRefresh(ActualisationFond.identifiant)) { [modele] in
            ActualisationFond.planifier()
            await modele.verifierEnArrierePlan()
        }
    }
}
