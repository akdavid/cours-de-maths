import Foundation
import Observation

/// L'espace du prof : connexion avec la clé GitHub de la page admin, copies scannées envoyées dans son
/// dépôt privé. Une copie est d'abord écrite sur l'iPhone et n'en part qu'une fois reçue par GitHub :
/// sans réseau, elle attend.
@MainActor
@Observable
final class EspaceProf {
    private(set) var connecte: Bool
    /// Vérification de la clé en cours.
    private(set) var verification = false
    private(set) var enAttente: [CopieScannee] = []
    /// nil : pas encore lues.
    private(set) var envoyees: [CopieScannee]?
    private(set) var envoiEnCours: CopieScannee?
    /// Pages en cours de mise en PDF.
    private(set) var preparation = false
    var erreur: String?

    @ObservationIgnored private let coffre: any Coffre
    @ObservationIgnored private let chargeur: any ChargeurDistant
    @ObservationIgnored private let dossiers: Dossiers
    @ObservationIgnored private let horloge: any Horloge

    init(coffre: any Coffre, chargeur: any ChargeurDistant, dossiers: Dossiers, horloge: any Horloge) {
        self.coffre = coffre
        self.chargeur = chargeur
        self.dossiers = dossiers
        self.horloge = horloge
        connecte = coffre.lire() != nil
        relireEnAttente()
    }

    // MARK: Connexion

    func connecter(_ saisie: String) async {
        guard !verification else { return }
        erreur = nil
        guard let cle = DepotProf.nettoyer(saisie) else {
            erreur = DepotProf.Erreur.cleRefusee.texte
            return
        }
        verification = true
        defer { verification = false }
        do {
            let donnees = try await demander(DepotProf.requeteAcces(cle: cle))
            guard DepotProf.peutEcrire(donnees) else { throw DepotProf.Erreur.lectureSeule }
            guard coffre.garder(cle) else {
                erreur = "L'iPhone n'a pas pu garder la clé. Réessaie."
                return
            }
            connecte = true
        } catch { signaler(error) }
    }

    /// Les copies pas encore envoyées restent sur l'iPhone, pour la prochaine connexion.
    func deconnecter() {
        coffre.oublier()
        connecte = false
        envoyees = nil
        erreur = nil
    }

    // MARK: Copies

    /// Met les pages en PDF, une par une pour ménager la mémoire, puis envoie.
    func ajouter(seance: Int, nombre: Int, page: (Int) async -> Data?) async {
        guard nombre > 0, !preparation else { return }
        erreur = nil
        preparation = true
        var pages: [Data] = []
        for i in 0..<nombre {
            if let p = await page(i) { pages.append(p) }
            await Task.yield()
        }
        let copie = CopieScannee(seance: seance, date: horloge.maintenant)
        do {
            guard pages.count == nombre, let pdf = CopiePDF.assembler(pages) else { throw CocoaError(.fileReadCorruptFile) }
            try dossiers.ecrire(pdf, vers: fichier(copie), exclureDeLaSauvegarde: true)
        } catch {
            preparation = false
            erreur = "Une page n'a pas pu être lue. Recommence le scan."
            return
        }
        preparation = false
        relireEnAttente()
        await envoyerTout()
    }

    /// Envoie les copies en attente, la plus ancienne d'abord. S'arrête à la première erreur.
    func envoyerTout() async {
        guard envoiEnCours == nil, let cle = coffre.lire() else { return }
        defer { envoiEnCours = nil }
        while let copie = enAttente.last {
            envoiEnCours = copie
            erreur = nil
            guard let pdf = dossiers.lire(fichier(copie)) else {
                relireEnAttente()
                if enAttente.contains(copie) { return }
                continue
            }
            do {
                _ = try await demander(DepotProf.requeteEnvoi(copie, pdf: pdf, cle: cle))
            } catch DepotProf.Erreur.dejaLa {
                // Reçue la fois d'avant, sans que l'iPhone ait eu la réponse. À vérifier avant de l'effacer.
                guard let liste = try? await lireListe(cle: cle), liste.contains(copie) else {
                    erreur = DepotProf.Erreur.autre(422).texte
                    return
                }
            } catch {
                signaler(error)
                return
            }
            dossiers.supprimer(fichier(copie))
            relireEnAttente()
            if envoyees?.contains(copie) != true { envoyees = [copie] + (envoyees ?? []) }
        }
    }

    func supprimer(_ copie: CopieScannee) {
        guard copie != envoiEnCours else { return }
        dossiers.supprimer(fichier(copie))
        relireEnAttente()
    }

    /// À l'ouverture de l'écran : ce qui attendait part, puis la liste est relue.
    func actualiser() async {
        guard connecte else { return }
        await envoyerTout()
        guard connecte, let cle = coffre.lire() else { return }
        do { envoyees = try await lireListe(cle: cle) } catch { if erreur == nil { signaler(error) } }
    }

    // MARK: Outils

    private var dossier: URL { dossiers.racine.appending(path: "copies-prof", directoryHint: .isDirectory) }
    private func fichier(_ copie: CopieScannee) -> URL { dossier.appending(path: copie.nomFichier) }

    private func relireEnAttente() {
        let noms = (try? FileManager.default.contentsOfDirectory(atPath: dossier.path(percentEncoded: false))) ?? []
        enAttente = noms.compactMap(CopieScannee.init(nomFichier:)).sorted { ($0.jour, $0.heure) > ($1.jour, $1.heure) }
    }

    private func lireListe(cle: String) async throws -> [CopieScannee] {
        do { return DepotProf.copies(try await demander(DepotProf.requeteListe(cle: cle))) }
        // Le dossier n'existe qu'à partir de la première copie.
        catch DepotProf.Erreur.depotInvisible { return [] }
    }

    private func demander(_ requete: URLRequest) async throws -> Data {
        let (donnees, reponse) = try await chargeur.charger(requete)
        if let e = DepotProf.erreur(statut: reponse.statusCode) { throw e }
        return donnees
    }

    private func signaler(_ e: any Error) {
        let connue = e as? DepotProf.Erreur ?? .horsConnexion
        // Clé expirée ou supprimée : retour à l'écran de connexion. Les copies en attente restent.
        if connue == .cleRefusee, connecte { deconnecter() }
        erreur = connue.texte
    }
}
