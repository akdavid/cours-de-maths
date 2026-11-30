import UIKit

/// Impression d'un PDF local.
enum Impression {
    @MainActor
    static func imprimer(url: URL, titre: String) {
        let controleur = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.jobName = titre
        info.outputType = .general
        controleur.printInfo = info
        controleur.printingItem = url
        controleur.present(animated: true)
    }
}
