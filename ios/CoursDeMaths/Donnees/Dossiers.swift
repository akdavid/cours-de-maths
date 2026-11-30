import Foundation

/// Fichiers de l'app sous Application Support/CoursDeMaths/ (ou un dossier temporaire en test).
struct Dossiers: Sendable {
    let racine: URL

    init(racine: URL) {
        self.racine = racine
    }

    static func applicationSupport() -> Dossiers {
        let fm = FileManager.default
        let base = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fm.temporaryDirectory
        return Dossiers(racine: base.appending(path: "CoursDeMaths", directoryHint: .isDirectory))
    }

    /// Un dossier temporaire neuf : NSTemporaryDirectory()/<prefixe>-<UUID>.
    static func temporaire(prefixe: String = "uitests") -> Dossiers {
        let url = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appending(path: "\(prefixe)-\(UUID().uuidString)", directoryHint: .isDirectory)
        return Dossiers(racine: url)
    }

    var dossierContenu: URL { racine.appending(path: "contenu", directoryHint: .isDirectory) }
    var fichierContenu: URL { dossierContenu.appending(path: "donnees.json") }
    var fichierMeta: URL { dossierContenu.appending(path: "meta.json") }
    var fichierProgression: URL { racine.appending(path: "progression.json") }
    var dossierPDF: URL { racine.appending(path: "pdf", directoryHint: .isDirectory) }
    var fichierIndexPDF: URL { dossierPDF.appending(path: "index.json") }

    func fichierPDF(chemin: String) -> URL { dossierPDF.appending(path: chemin) }

    /// Crée un dossier au besoin. Les dossiers retéléchargeables sont exclus de la sauvegarde iCloud.
    func creer(_ dossier: URL, exclureDeLaSauvegarde: Bool) throws {
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        if exclureDeLaSauvegarde { Dossiers.exclureDeLaSauvegarde(dossier) }
    }

    /// Écriture atomique, avec création des dossiers intermédiaires.
    func ecrire(_ donnees: Data, vers url: URL, exclureDeLaSauvegarde: Bool) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try donnees.write(to: url, options: .atomic)
        if exclureDeLaSauvegarde { Dossiers.exclureDeLaSauvegarde(url) }
    }

    func lire(_ url: URL) -> Data? {
        try? Data(contentsOf: url)
    }

    func existe(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    func supprimer(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func exclureDeLaSauvegarde(_ url: URL) {
        var valeurs = URLResourceValues()
        valeurs.isExcludedFromBackup = true
        var u = url
        try? u.setResourceValues(valeurs)
    }
}
