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

    init(defaults: UserDefaults) {
        self.defaults = defaults
        rappelActif = defaults.bool(forKey: Cle.rappelActif)
        let minutes = defaults.object(forKey: Cle.rappelMinutes) as? Int ?? ReglagesStore.minutesParDefaut
        rappelMinutes = min(max(minutes, 0), 24 * 60 - 1)
        toutDebloquer = defaults.bool(forKey: Cle.toutDebloquer)
        carteRappelMasquee = defaults.bool(forKey: Cle.carteRappelMasquee)
        rappelSuspendu = defaults.bool(forKey: Cle.rappelSuspendu)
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
