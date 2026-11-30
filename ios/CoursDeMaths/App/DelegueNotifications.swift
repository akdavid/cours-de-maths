import Foundation
import UserNotifications

/// Pas de bannière quand l'app est ouverte ; un tap sur le rappel ouvre la série du jour.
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
        guard action == RappelService.action else { return }
        await MainActor.run {
            self.modele?.ouvrirSerieDuJourDepuisNotification()
        }
    }
}
