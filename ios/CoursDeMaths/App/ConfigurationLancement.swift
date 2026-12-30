import Foundation

/// Arguments de lancement, lus à la main (double tiret, pour ne pas polluer UserDefaults).
struct ConfigurationLancement: Sendable, Hashable {
    /// --ui-tests : instantané seul, aucun réseau, dossier temporaire, tout débloqué, graine 42.
    var uiTests = false
    /// L'app sert d'hôte aux tests unitaires : aucun effet de bord.
    var hoteTestsUnitaires = false
    /// --date-simulee AAAA-MM-JJ : 12 h, heure de Paris, ce jour-là.
    var dateSimulee: JourCalendaire?
    /// --serie-demo : la série du jour est imposée, ce sont les questions de `questionsDemo`, dans l'ordre.
    var serieDemo = false
    /// --suivi-demo : ajoute à l'instantané un avancement, des consignes et des notes (Debug seulement).
    var suiviDemo = false
    /// --prof-demo : l'espace prof avec un faux GitHub et des pages dessinées (Debug seulement).
    var profDemo = false
    /// --hors-connexion
    var horsConnexion = false
    /// --sombre
    var sombre = false

    var modeTest: Bool { uiTests || hoteTestsUnitaires }

    /// La série de démonstration des tests d'interface : dix questions de l'instantané, pour que le
    /// parcours ne dépende pas du tirage. D'abord une question « nombre » au pavé, puis un qcm,
    /// puis une réponse que le test donne fausse (pourcentages-02) et une bonne réponse qu'il tape
    /// sous une autre forme (durees-02 : 1/4 pour 0,25 h).
    static let questionsDemo = [
        "relatifs-03", "calcul-litteral-04", "pourcentages-02", "durees-02", "fractions-02",
        "relatifs-05", "division-06", "calcul-base-05", "puissances-10-06", "equations-13",
    ]

    static func depuis(arguments: [String], environnement: [String: String]) -> ConfigurationLancement {
        var c = ConfigurationLancement()
        c.uiTests = arguments.contains("--ui-tests")
        c.serieDemo = c.uiTests && arguments.contains("--serie-demo")
        c.suiviDemo = c.uiTests && arguments.contains("--suivi-demo")
        #if DEBUG
        c.profDemo = c.uiTests && arguments.contains("--prof-demo")
        #endif
        c.horsConnexion = arguments.contains("--hors-connexion")
        c.sombre = arguments.contains("--sombre")
        if let i = arguments.firstIndex(of: "--date-simulee"), i + 1 < arguments.count {
            c.dateSimulee = JourCalendaire(arguments[i + 1])
        }
        let cles = ["XCTestConfigurationFilePath", "XCTestBundlePath", "XCTestSessionIdentifier"]
        c.hoteTestsUnitaires = !c.uiTests && cles.contains { environnement[$0] != nil }
        return c
    }

    static var processus: ConfigurationLancement {
        let info = ProcessInfo.processInfo
        return depuis(arguments: info.arguments, environnement: info.environment)
    }
}
