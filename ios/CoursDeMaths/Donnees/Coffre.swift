import Foundation
import Security

/// Où la clé GitHub du prof est gardée.
protocol Coffre: Sendable {
    func lire() -> String?
    @discardableResult func garder(_ cle: String) -> Bool
    func oublier()
}

/// Le trousseau de l'iPhone : chiffré, lisible seulement téléphone déverrouillé, jamais copié sur iCloud.
struct Trousseau: Coffre {
    var service = "espace-prof"

    private var base: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "cle-github"]
    }

    func lire() -> String? {
        var requete = base
        requete[kSecReturnData] = true
        var resultat: CFTypeRef?
        guard SecItemCopyMatching(requete as CFDictionary, &resultat) == errSecSuccess,
              let donnees = resultat as? Data else { return nil }
        return String(data: donnees, encoding: .utf8)
    }

    func garder(_ cle: String) -> Bool {
        oublier()
        var element = base
        element[kSecValueData] = Data(cle.utf8)
        element[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(element as CFDictionary, nil) == errSecSuccess
    }

    func oublier() { SecItemDelete(base as CFDictionary) }
}

/// En mémoire : tests et dates simulées.
final class CoffreMemoire: Coffre, @unchecked Sendable {
    private let verrou = NSLock()
    private var cle: String?

    init(_ cle: String? = nil) { self.cle = cle }
    func lire() -> String? { verrou.withLock { cle } }
    func garder(_ cle: String) -> Bool { verrou.withLock { self.cle = cle }; return true }
    func oublier() { verrou.withLock { cle = nil } }
}
