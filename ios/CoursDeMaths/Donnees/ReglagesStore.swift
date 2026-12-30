import Foundation
import Observation

/// Réglages de l'élève, adossés à UserDefaults.
@MainActor
@Observable
final class ReglagesStore {
    enum Cle {
        static let rappelActif = "rappel.actif"
        static let rappelMinutes = "rappel.minutes"
        static let toutDebloquer = "notions.toutDebloquer"
        static let carteRappelMasquee = "aujourdhui.carteRappelMasquee"
        static let rappelSuspendu = "rappel.suspendu"
        static let consignesFaites = "consignes.faites"
        static let consignesVues = "consignes.vues"
        static let alerteConsignes = "consignes.alerte"
    }

    static let minutesParDefaut = 19 * 60

    @ObservationIgnored private let defaults: UserDefaults

    var rappelActif: Bool {
        didSet { defaults.set(rappelActif, forKey: Cle.rappelActif) }
    }

    /// Minutes depuis minuit (1140 = 19:00).
    var rappelMinutes: Int {
        didSet { defaults.set(rappelMinutes, forKey: Cle.rappelMinutes) }
    }

    var toutDebloquer: Bool {
        didSet { defaults.set(toutDebloquer, forKey: Cle.toutDebloquer) }
    }

    var carteRappelMasquee: Bool {
        didSet { defaults.set(carteRappelMasquee, forKey: Cle.carteRappelMasquee) }
    }

    /// Le rappel a été éteint faute d'autorisation sur cet iPhone (voir `RappelService`) :
    /// Aujourd'hui et les Réglages le signalent jusqu'à ce que l'élève le réactive ou dise « Plus tard ».
    var rappelSuspendu: Bool {
        didSet { defaults.set(rappelSuspendu, forKey: Cle.rappelSuspendu) }
    }

    /// Les consignes du prof que l'élève a cochées, reconnues à leur texte. Elles restent sur l'iPhone.
    var consignesFaites: Set<String> {
        didSet { defaults.set(consignesFaites.sorted(), forKey: Cle.consignesFaites) }
    }

    /// Les consignes déjà vues dans l'app ou annoncées par une notification : elles ne le sont pas deux fois.
    var consignesVues: Set<String> {
        didSet { defaults.set(consignesVues.sorted(), forKey: Cle.consignesVues) }
    }

    /// Prévenir d'une nouvelle consigne. Vrai par défaut : rien ne s'affiche sans l'autorisation d'iOS.
    var alerteConsignes: Bool {
        didSet { defaults.set(alerteConsignes, forKey: Cle.alerteConsignes) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        rappelActif = defaults.bool(forKey: Cle.rappelActif)
        let minutes = defaults.object(forKey: Cle.rappelMinutes) as? Int ?? ReglagesStore.minutesParDefaut
        rappelMinutes = min(max(minutes, 0), 24 * 60 - 1)
        toutDebloquer = defaults.bool(forKey: Cle.toutDebloquer)
        carteRappelMasquee = defaults.bool(forKey: Cle.carteRappelMasquee)
        rappelSuspendu = defaults.bool(forKey: Cle.rappelSuspendu)
        consignesFaites = Set(defaults.stringArray(forKey: Cle.consignesFaites) ?? [])
        consignesVues = Set(defaults.stringArray(forKey: Cle.consignesVues) ?? [])
        alerteConsignes = defaults.object(forKey: Cle.alerteConsignes) as? Bool ?? true
    }

    /// L'heure du rappel, sous forme de Date (aujourd'hui, heure locale) pour le DatePicker.
    func dateRappel(calendrier: Calendar = .current) -> Date {
        calendrier.date(bySettingHour: rappelMinutes / 60, minute: rappelMinutes % 60, second: 0, of: Date()) ?? Date()
    }

    func definirHeure(_ date: Date, calendrier: Calendar = .current) {
        let c = calendrier.dateComponents([.hour, .minute], from: date)
        let minutes = (c.hour ?? 19) * 60 + (c.minute ?? 0)
        if minutes != rappelMinutes { rappelMinutes = minutes }
    }
}
