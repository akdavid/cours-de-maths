import SwiftUI
import VisionKit

/// Le scanner de documents d'iOS : il cadre la feuille, la redresse et enchaîne les pages.
struct ScannerView: UIViewControllerRepresentable {
    enum Resultat {
        case pages(VNDocumentCameraScan)
        case annule
        case echec
    }

    let fin: @MainActor (Resultat) -> Void

    static var disponible: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let v = VNDocumentCameraViewController()
        v.delegate = context.coordinator
        return v
    }

    func updateUIViewController(_ v: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinateur { Coordinateur(fin: fin) }

    @MainActor
    final class Coordinateur: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        private let fin: @MainActor (Resultat) -> Void

        init(fin: @escaping @MainActor (Resultat) -> Void) { self.fin = fin }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            fin(.pages(scan))
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { fin(.annule) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) {
            fin(.echec)
        }
    }
}
