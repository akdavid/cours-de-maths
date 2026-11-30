import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// Ligne PDF selon son état : absent, en cours, présent, échec, hors connexion.
struct LignePDF: View {
    @Environment(PDFStore.self) private var pdf
    @Environment(Connectivite.self) private var connectivite
    let chemin: String
    let titre: String
    /// Libellé de base (« Corrigé détaillé · PDF ») ; nil pour la fiche de la séance.
    let libelle: String?
    let identifiant: String
    /// Nom du fichier partagé ou imprimé, sans extension.
    let nomFichier: String

    var body: some View {
        let etat = pdf.etat(chemin)
        Group {
            switch etat {
            case .disponible(let url, let taille):
                let partage = PDFPartage(source: url, nom: nomFichier)
                // Les modificateurs d'accessibilité portent sur le lien lui-même (le bouton de la ligne) :
                // pas d'élément englobant, VoiceOver ne lit la ligne qu'une fois.
                NavigationLink(value: Route.pdf(chemin: chemin, titre: titre, nomFichier: nomFichier)) {
                    ligne(icone: "doc.richtext", titre: libelle ?? "Ouvrir le PDF",
                          legende: "Disponible hors connexion · \(FormatDate.taille(taille))", couleur: Palette.accent)
                }
                .contextMenu {
                    ShareLink(item: partage, preview: partage.apercu) {
                        Label("Partager", systemImage: "square.and.arrow.up")
                    }
                    Button { Impression.imprimer(url: url, titre: nomFichier) } label: { Label("Imprimer", systemImage: "printer") }
                    Button(role: .destructive) { pdf.supprimer(chemin) } label: {
                        Label("Supprimer du téléphone", systemImage: "trash")
                    }
                }
                .accessibilityLabel(libelle ?? "Ouvrir le PDF")
                .accessibilityValue("Disponible hors connexion · \(FormatDate.taille(taille))")
                .accessibilityIdentifier(identifiant)

            case .enCours:
                HStack(spacing: 12) {
                    ProgressView().frame(width: 28)
                    Text("Téléchargement…").foregroundStyle(.secondary)
                    Spacer()
                    Button("Annuler") { pdf.annuler(chemin) }
                        .buttonStyle(.borderless)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(identifiant)

            case .echec:
                Button { pdf.telecharger(chemin, titre: titre) } label: {
                    ligne(icone: "arrow.clockwise", titre: "Téléchargement impossible. Réessayer",
                          legende: nil, couleur: Palette.faux)
                }
                .disabled(!connectivite.enLigne)
                .accessibilityIdentifier(identifiant)

            case .absent:
                if connectivite.enLigne {
                    Button { pdf.telecharger(chemin, titre: titre) } label: {
                        ligne(icone: "arrow.down.circle", titre: libelle ?? "Télécharger le PDF",
                              legende: "Pour le lire hors connexion et l'imprimer.", couleur: Palette.accent)
                    }
                    .accessibilityLabel(libelle.map { "Télécharger \($0)" } ?? "Télécharger le PDF")
                    .accessibilityHint("Pour le lire hors connexion et l'imprimer.")
                    .accessibilityIdentifier(identifiant)
                } else {
                    ligne(icone: "arrow.down.circle", titre: libelle ?? "Télécharger le PDF",
                          legende: "Le PDF n'est pas encore sur ton téléphone. Connecte-toi pour le télécharger.",
                          couleur: .secondary)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(identifiant)
                }
            }
        }
    }

    private func ligne(icone: String, titre: String, legende: String?, couleur: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icone)
                .font(.title3)
                .foregroundStyle(couleur)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(titre).foregroundStyle(couleur == .secondary ? Palette.texteSecondaire : couleur)
                if let legende {
                    Text(legende)
                        .font(.footnote)
                        .foregroundStyle(Palette.texteSecondaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

/// Le PDF à partager, sous un nom parlant (« Séance 02 – Division et nombres relatifs.pdf ») :
/// sur le site, toutes les fiches s'appellent fiche.pdf. La copie nommée n'est faite qu'au moment du partage.
struct PDFPartage: Transferable, Sendable {
    let source: URL
    let nom: String

    var apercu: SharePreview<Never, Never> { SharePreview(nom) }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { partage in
            SentTransferredFile(try partage.copieNommee())
        }
    }

    /// Copie le PDF dans un dossier temporaire propre à ce partage, sous son nom parlant.
    func copieNommee() throws -> URL {
        let gestionnaire = FileManager.default
        let dossier = gestionnaire.temporaryDirectory
            .appendingPathComponent("partage", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try gestionnaire.createDirectory(at: dossier, withIntermediateDirectories: true)
        let destination = dossier.appendingPathComponent(PDFPartage.nomDeFichier(nom))
        try gestionnaire.copyItem(at: source, to: destination)
        return destination
    }

    /// « Séance 02 – Division et nombres relatifs ».
    static func nom(seance: Int, titre: String) -> String {
        let numero = seance < 10 ? "0\(seance)" : "\(seance)"
        return "Séance \(numero) – \(titre)"
    }

    /// Le nom sans caractère interdit dans un nom de fichier, avec l'extension .pdf.
    static func nomDeFichier(_ nom: String) -> String {
        let interdits = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.newlines).union(.controlCharacters)
        let propre = nom.unicodeScalars.map { interdits.contains($0) ? "-" : String($0) }.joined()
            .trimmingCharacters(in: .whitespaces)
        return (propre.isEmpty ? "document" : propre) + ".pdf"
    }
}
