import Foundation

/// Tout ce que les stores reçoivent de l'extérieur.
struct Dependances {
    var horloge: any Horloge
    var dossiers: Dossiers
    var chargeur: any ChargeurDistant
    var telechargeurPDF: any TelechargeurPDF
    var centreNotifications: any CentreNotifications
    var userDefaults: UserDefaults
    var connectiviteForcee: Bool?
    var graine: UInt64?
    var serieDemo: Bool
    /// Ignorer le cache du contenu (mode test).
    var ignorerCache: Bool
    /// Mises à jour du contenu permises.
    var reseauAutorise: Bool
    /// « Tout débloquer » forcé (mode test).
    var toutDebloquerForce: Bool
    /// Calendrier et fuseau de l'iPhone, pour l'heure des rappels (fixés dans les tests unitaires).
    var calendrierLocal: Calendar = .autoupdatingCurrent
    /// La clé de l'espace prof. En mémoire par défaut : les tests ne touchent pas au trousseau.
    var coffre: any Coffre = CoffreMemoire()
    /// GitHub, pour l'espace prof. nil : le même accès réseau que le contenu.
    var chargeurProf: (any ChargeurDistant)?

    static let suiteTests = "uitests"
    /// Réglages à part d'un lancement avec --date-simulee, effacés à chaque lancement.
    static let suiteDateSimulee = "date-simulee"

    static func pour(_ config: ConfigurationLancement) -> Dependances {
        let horloge: any Horloge
        if let jour = config.dateSimulee {
            horloge = HorlogeSimulee(depart: jour.date(heure: 12))
        } else {
            horloge = HorlogeSysteme()
        }

        if config.modeTest {
            let defaults = UserDefaults(suiteName: suiteTests) ?? .standard
            defaults.removePersistentDomain(forName: suiteTests)
            let chargeur: any ChargeurDistant = config.horsConnexion ? ChargeurHorsLigne() : ChargeurInterdit()
            var chargeurProf: (any ChargeurDistant)?
            #if DEBUG
            if config.profDemo { chargeurProf = ChargeurProfDemo() }
            #endif
            return Dependances(
                horloge: horloge,
                dossiers: .temporaire(prefixe: config.uiTests ? "uitests" : "hote"),
                chargeur: chargeur,
                telechargeurPDF: TelechargeurPDFLocal(),
                centreNotifications: CentreNotificationsInactif(),
                userDefaults: defaults,
                connectiviteForcee: !config.horsConnexion,
                graine: 42,
                serieDemo: config.serieDemo,
                ignorerCache: true,
                reseauAutorise: false,
                toutDebloquerForce: true,
                chargeurProf: chargeurProf)
        }

        // Avec une date simulée (lancement depuis Xcode, même sur le vrai iPhone), rien de ce qui est fait
        // ne touche la vraie progression, les vrais réglages ni les vrais rappels : une série datée du
        // 10 mars 2027 compterait sinon à jamais dans la série de jours et repousserait ses questions à mars.
        // Dossier temporaire neuf, réglages à part effacés, aucun rappel planifié.
        let simulee = config.dateSimulee != nil
        let defaults: UserDefaults
        if simulee, let aPart = UserDefaults(suiteName: suiteDateSimulee) {
            aPart.removePersistentDomain(forName: suiteDateSimulee)
            defaults = aPart
        } else {
            defaults = .standard
        }
        return Dependances(
            horloge: horloge,
            dossiers: simulee ? .temporaire(prefixe: "date-simulee") : .applicationSupport(),
            chargeur: config.horsConnexion ? ChargeurHorsLigne() : ChargeurURLSession(),
            telechargeurPDF: TelechargeurPDFReseau(),
            centreNotifications: simulee ? CentreNotificationsInactif() : CentreNotificationsSysteme(),
            userDefaults: defaults,
            connectiviteForcee: config.horsConnexion ? false : nil,
            graine: nil,
            serieDemo: false,
            ignorerCache: false,
            reseauAutorise: !config.horsConnexion,
            toutDebloquerForce: false,
            coffre: simulee ? CoffreMemoire() : Trousseau())
    }
}
