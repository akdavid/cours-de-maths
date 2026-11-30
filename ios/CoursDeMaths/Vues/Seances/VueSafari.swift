import SafariServices
import SwiftUI

/// SFSafariViewController en plein écran, teinte accent, bouton « Fermer ».
struct VueSafari: UIViewControllerRepresentable {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinateur { Coordinateur(fermer: { dismiss() }) }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = true
        let vue = SFSafariViewController(url: url, configuration: configuration)
        vue.dismissButtonStyle = .close
        vue.preferredControlTintColor = UIColor(named: "AccentColor")
        vue.delegate = context.coordinator
        return vue
    }

    func updateUIViewController(_ vue: SFSafariViewController, context: Context) {}

    @MainActor
    final class Coordinateur: NSObject, SFSafariViewControllerDelegate {
        let fermer: () -> Void

        init(fermer: @escaping () -> Void) {
            self.fermer = fermer
        }

        nonisolated func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
            MainActor.assumeIsolated {
                self.fermer()
            }
        }
    }
}

/// Une page web à présenter en plein écran.
struct PageWeb: Identifiable, Hashable {
    let url: URL
    var id: String { url.absoluteString }
}
