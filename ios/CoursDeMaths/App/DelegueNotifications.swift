import Foundation
import UserNotifications

/// Pas de bannière quand l'app est ouverte ; un tap sur le rappel ouvre la série du jour, un tap sur
/// l'annonce d'une consigne ouvre l'onglet Aujourd'hui.
@MainActor
final class DelegueNotifications: NSObject, UNUserNotificationCenterDelegate {
    private weak var modele: ModeleApp?

    init(modele: ModeleApp) {
        self.modele = modele
        super.init()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        []
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let action = response.notification.request.content.userInfo["action"] as? String
        await MainActor.run {
            switch action {
            case RappelService.action: self.modele?.ouvrirSerieDuJourDepuisNotification()
            case RappelService.actionConsignes: self.modele?.ouvrirConsignesDepuisNotification()
            default: break
            }
        }
    }
}
