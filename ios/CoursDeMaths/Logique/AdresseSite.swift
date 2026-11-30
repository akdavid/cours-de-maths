import Foundation

/// Adresses du site du cours. Seuls les chemins relatifs simples sont acceptés.
enum AdresseSite {
    static let base = URL(string: "https://akdavid.github.io/cours-de-maths/")!
    static let hote = "akdavid.github.io"
    static let prefixeChemin = "/cours-de-maths/"

    static var urlDonnees: URL { base.appending(path: "app/donnees.json") }

    private static let caracteresAutorises: Set<Character> =
        Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/-")

    static func cheminValide(_ chemin: String) -> Bool {
        guard !chemin.isEmpty,
              !chemin.hasPrefix("/"),
              !chemin.contains(".."),
              !chemin.contains("://"),
              !chemin.contains("\\"),
              chemin.allSatisfy({ caracteresAutorises.contains($0) }) else { return false }
        return true
    }

    static func url(pour chemin: String) -> URL? {
        guard cheminValide(chemin) else { return nil }
        let url = base.appending(path: chemin)
        guard url.scheme == "https",
              url.host() == hote,
              url.path(percentEncoded: false).hasPrefix(prefixeChemin) else { return nil }
        return url
    }
}
