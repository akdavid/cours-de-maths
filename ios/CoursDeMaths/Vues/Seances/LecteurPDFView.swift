import PDFKit
import SwiftUI

/// Lecteur PDF : PDFView, capsule de page, partage et impression.
struct LecteurPDFView: View {
    @Environment(PDFStore.self) private var pdf
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    @Environment(\.dismiss) private var dismiss
    let chemin: String
    let titre: String
    /// Nom du fichier partagé ou imprimé, sans extension.
    let nomFichier: String

    @State private var page = 1
    @State private var nombrePages = 1
    @State private var capsuleVisible = true
    @State private var masquage: Task<Void, Never>?
    /// Chargé une seule fois : recréer le document à chaque rendu ramènerait la vue à la page 1.
    @State private var document: PDFDocument?
    @State private var chargementFait = false

    var body: some View {
        Group {
            if let url = pdf.urlLocale(chemin), let document {
                VuePDF(document: document, page: $page)
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityIdentifier("pdf.vue")
                    .overlay(alignment: .bottom) {
                        Text("Page \(page) sur \(nombrePages)")
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.regularMaterial, in: Capsule())
                            .padding(.bottom, 16)
                            .opacity(capsuleVisible || reduireAnimations ? 1 : 0)
                            .animation(.easeInOut(duration: 0.3), value: capsuleVisible)
                            .accessibilityHidden(true)
                    }
                    .onAppear {
                        nombrePages = max(1, document.pageCount)
                        montrerCapsule()
                    }
                    .onChange(of: page) { _, _ in montrerCapsule() }
                    .toolbar {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            let partage = PDFPartage(source: url, nom: nomFichier)
                            ShareLink(item: partage, preview: partage.apercu) {
                                Image(systemName: "square.and.arrow.up")
                            }
                            .accessibilityLabel("Partager")
                            .accessibilityIdentifier("pdf.partager")
                            Button {
                                Impression.imprimer(url: url, titre: nomFichier)
                            } label: {
                                Image(systemName: "printer")
                            }
                            .accessibilityLabel("Imprimer")
                            .accessibilityIdentifier("pdf.imprimer")
                        }
                    }
            } else if !chargementFait {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label("Impossible d'ouvrir ce PDF", systemImage: "doc.questionmark")
                } description: {
                    Text("Le fichier enregistré est peut-être abîmé.")
                } actions: {
                    Button("Le télécharger à nouveau") {
                        pdf.supprimer(chemin)
                        pdf.telecharger(chemin, titre: titre)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .background(Palette.fondEcran)
        .task(id: pdf.urlLocale(chemin)) {
            document = pdf.urlLocale(chemin).flatMap { PDFDocument(url: $0) }
            chargementFait = true
        }
        .navigationTitle(titre)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func montrerCapsule() {
        capsuleVisible = true
        masquage?.cancel()
        guard !reduireAnimations else { return }
        masquage = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            capsuleVisible = false
        }
    }
}

/// PDFView de PDFKit : zoom automatique, défilement vertical continu.
struct VuePDF: UIViewRepresentable {
    let document: PDFDocument
    @Binding var page: Int

    func makeCoordinator() -> Coordinateur { Coordinateur(page: $page) }

    func makeUIView(context: Context) -> PDFView {
        let vue = PDFView()
        vue.document = document
        vue.autoScales = true
        vue.displayMode = .singlePageContinuous
        vue.displayDirection = .vertical
        vue.backgroundColor = .systemGroupedBackground
        vue.accessibilityIdentifier = "pdf.vue"
        context.coordinator.observer(vue)
        return vue
    }

    func updateUIView(_ vue: PDFView, context: Context) {
        if vue.document !== document { vue.document = document }
    }

    /// Retire l'observateur de changement de page quand la vue disparaît.
    static func dismantleUIView(_ vue: PDFView, coordinator: Coordinateur) {
        coordinator.arreter()
    }

    @MainActor
    final class Coordinateur: NSObject {
        var page: Binding<Int>
        private var observateur: NSObjectProtocol?

        init(page: Binding<Int>) {
            self.page = page
        }

        func observer(_ vue: PDFView) {
            observateur = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: vue, queue: .main) {
                [weak self, weak vue] _ in
                MainActor.assumeIsolated {
                    guard let self, let vue, let courante = vue.currentPage, let doc = vue.document else { return }
                    self.page.wrappedValue = doc.index(for: courante) + 1
                }
            }
        }

        func arreter() {
            if let observateur { NotificationCenter.default.removeObserver(observateur) }
            observateur = nil
        }
    }
}
