import Foundation
import Observation
import UserNotifications

enum StatutAutorisation: Sendable, Hashable {
    /// Jamais demandée.
    case inconnue
    case accordee
    case refusee
}

/// Une notification locale à planifier, décrite par des valeurs simples.
struct DemandeRappel: Sendable, Hashable {
    let id: String
    let titre: String
    let corps: String
    let composantes: DateComponents
    let userInfo: [String: String]
}

/// L'annonce d'une nouvelle consigne : tout de suite, ou à l'heure `a` si la nuit est tombée.
struct Annonce: Sendable, Hashable {
    let titre: String
    let corps: String
    let a: DateComponents?
}

/// Enveloppe d'UNUserNotificationCenter.
protocol CentreNotifications: Sendable {
    func autorisation() async -> StatutAutorisation
    func demanderAutorisation() async throws -> Bool
    func enAttente() async -> [String]
    func retirer(ids: [String]) async
    func ajouter(_ demande: DemandeRappel) async throws
    func annoncer(_ annonce: Annonce) async throws
    func retirerLivrees() async
}

struct CentreNotificationsSysteme: CentreNotifications {
    func autorisation() async -> StatutAutorisation {
        let reglages = await UNUserNotificationCenter.current().notificationSettings()
        switch reglages.authorizationStatus {
        case .notDetermined: return .inconnue
        case .denied: return .refusee
        default: return .accordee
        }
    }

    func demanderAutorisation() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func enAttente() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
    }

    func retirer(ids: [String]) async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    func ajouter(_ demande: DemandeRappel) async throws {
        let contenu = UNMutableNotificationContent()
        contenu.title = demande.titre
        contenu.body = demande.corps
        contenu.sound = .default
        contenu.userInfo = demande.userInfo
        let declencheur = UNCalendarNotificationTrigger(dateMatching: demande.composantes, repeats: false)
        let requete = UNNotificationRequest(identifier: demande.id, content: contenu, trigger: declencheur)
        try await UNUserNotificationCenter.current().add(requete)
    }

    func annoncer(_ annonce: Annonce) async throws {
        let contenu = UNMutableNotificationContent()
        contenu.title = annonce.titre
        contenu.body = annonce.corps
        contenu.sound = .default
        contenu.userInfo = ["action": RappelService.actionConsignes]
        let declencheur = annonce.a.map { UNCalendarNotificationTrigger(dateMatching: $0, repeats: false) }
        let requete = UNNotificationRequest(identifier: RappelService.idConsignes, content: contenu, trigger: declencheur)
        try await UNUserNotificationCenter.current().add(requete)
    }

    func retirerLivrees() async {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }
}

/// Mode test : jamais de demande d'autorisation système, rien n'est planifié.
struct CentreNotificationsInactif: CentreNotifications {
    func autorisation() async -> StatutAutorisation { .inconnue }
    func demanderAutorisation() async throws -> Bool { false }
    func enAttente() async -> [String] { [] }
    func retirer(ids: [String]) async {}
    func ajouter(_ demande: DemandeRappel) async throws {}
    func annoncer(_ annonce: Annonce) async throws {}
    func retirerLivrees() async {}
}

/// Ce qu'il faut savoir pour planifier les rappels.
struct ContexteRappel: Sendable {
    var serieFaiteAujourdhui: Bool
    var dateAnticipee: JourCalendaire?
    /// Consignes du prof pas encore cochées.
    var consignesRestantes = 0
}

/// Le rappel quotidien : 60 notifications individuelles, une par jour (iOS en garde 64 en attente).
/// Elles sont replanifiées à chaque ouverture de l'app : un élève qui ne l'ouvre pas pendant
/// deux semaines (pause de Noël) continue de recevoir ses rappels. Le dernier rappel planifié
/// l'invite à ouvrir l'app pour les prolonger.
///
/// Un rappel par jour de l'iPhone, à l'heure de l'iPhone : « 19 h » sonne à 19 h à l'heure du téléphone,
/// même en voyage hors de la métropole, y compris après un changement de fuseau (les composantes de la
/// date ne portent ni calendrier ni fuseau). Chaque rappel est ensuite rattaché au jour de Paris où il
/// sonne, comme partout dans l'app : c'est ce jour-là qui décide s'il est retiré (série du jour déjà
/// faite) et qui donne le J−n. Aux Antilles, le rappel de 19 h sonne à 1 h du matin à Paris : il compte
/// pour le lendemain à Paris, et celui du soir même n'est pas perdu.
@MainActor
@Observable
final class RappelService {
    nonisolated static let prefixe = "rappel-"
    nonisolated static let nombreDeJours = 60
    nonisolated static let action = "serie-du-jour"
    nonisolated static let idConsignes = "consignes"
    nonisolated static let actionConsignes = "consignes"

    private(set) var autorisation: StatutAutorisation = .inconnue
    /// Vrai une fois l'autorisation lue : avant, « inconnue » ne veut pas dire « jamais demandée ».
    private(set) var autorisationLue = false

    @ObservationIgnored let centre: any CentreNotifications
    @ObservationIgnored private let reglages: ReglagesStore
    @ObservationIgnored private let horloge: any Horloge
    /// Calendrier de l'iPhone (grégorien, bouddhiste, japonais…) et son fuseau : celui dans lequel iOS lira
    /// les composantes des rappels.
    @ObservationIgnored private let calendrierLocal: Calendar
    @ObservationIgnored var contexte: @MainActor () -> ContexteRappel
    @ObservationIgnored private var derniere: Task<Void, Never>?
    @ObservationIgnored private var differee: Task<Void, Never>?

    init(centre: any CentreNotifications, reglages: ReglagesStore, horloge: any Horloge,
         calendrierLocal: Calendar = .autoupdatingCurrent,
         contexte: @escaping @MainActor () -> ContexteRappel = { ContexteRappel(serieFaiteAujourdhui: false, dateAnticipee: nil) }) {
        self.centre = centre
        self.reglages = reglages
        self.horloge = horloge
        self.calendrierLocal = calendrierLocal
        self.contexte = contexte
    }

    /// Calendrier grégorien, comme les dates de JourCalendaire, dans le fuseau actuel du téléphone :
    /// il situe chaque jour avant de l'exprimer dans le calendrier de l'iPhone.
    private var calendrierGregorien: Calendar {
        var gregorien = Calendar(identifier: .gregorian)
        gregorien.timeZone = calendrierLocal.timeZone
        return gregorien
    }

    /// Le rappel était activé, mais iOS n'a jamais demandé la permission sur cet iPhone (réglages
    /// restaurés sur un nouveau téléphone) : rien ne pouvait être planifié. L'interrupteur a été éteint ;
    /// Aujourd'hui et les Réglages invitent à le réactiver, ce qui demande la permission.
    var rappelSuspendu: Bool { reglages.rappelSuspendu }

    /// Retire l'avertissement du rappel suspendu : « Plus tard » sur la carte, activation ou désactivation.
    func oublierSuspension() {
        if reglages.rappelSuspendu { reglages.rappelSuspendu = false }
    }

    func lireAutorisation() async {
        autorisation = await centre.autorisation()
        autorisationLue = true
    }

    /// Ce que l'activation a donné.
    enum ResultatActivation: Sendable, Hashable {
        case active
        /// L'élève vient de répondre « Ne pas autoriser » dans la fenêtre système.
        case refuseeALaDemande
        /// Refus antérieur : seule la page de l'app dans les Réglages de l'iPhone peut l'annuler.
        case dejaRefusee
    }

    /// Demande la permission si besoin, puis active et planifie. Renvoie false si refusé.
    @discardableResult
    func activer() async -> Bool {
        await activerEnDetail() == .active
    }

    /// Comme `activer()`, en distinguant un refus à l'instant d'un refus antérieur.
    func activerEnDetail() async -> ResultatActivation {
        let statut = await demanderPermission()
        oublierSuspension()
        guard autorisation == .accordee else {
            reglages.rappelActif = false
            await replanifier()
            return statut == .refusee ? .dejaRefusee : .refuseeALaDemande
        }
        reglages.rappelActif = true
        await replanifier()
        return .active
    }

    /// Demande la permission si elle ne l'a jamais été. Renvoie ce qu'elle était avant.
    private func demanderPermission() async -> StatutAutorisation {
        let statut = await centre.autorisation()
        if statut == .inconnue {
            let accorde = (try? await centre.demanderAutorisation()) ?? false
            autorisation = accorde ? .accordee : .refusee
        } else {
            autorisation = statut
        }
        return statut
    }

    /// Permission d'annoncer les nouvelles consignes, sans activer le rappel quotidien.
    func autoriserAnnonces() async -> ResultatActivation {
        let statut = await demanderPermission()
        reglages.alerteConsignes = true
        guard autorisation == .accordee else { return statut == .refusee ? .dejaRefusee : .refuseeALaDemande }
        return .active
    }

    /// Annonce les nouvelles consignes. Renvoie false si rien n'a pu être affiché ou planifié.
    func annoncerConsignes(_ textes: [String]) async -> Bool {
        guard reglages.alerteConsignes, !textes.isEmpty, await centre.autorisation() == .accordee else { return false }
        let annonce = Annonce(titre: textes.count == 1 ? "Nouvelle consigne" : "\(textes.count) nouvelles consignes",
                              corps: textes.joined(separator: " "), a: heureDAnnonce())
        return (try? await centre.annoncer(annonce)) != nil
    }

    /// iOS réveille l'app quand il veut, souvent la nuit : de 22 h à 8 h, l'annonce attend 8 h.
    private func heureDAnnonce() -> DateComponents? {
        let heure = calendrierLocal.component(.hour, from: horloge.maintenant)
        return heure >= 22 || heure < 8 ? DateComponents(hour: 8, minute: 0) : nil
    }

    /// L'élève a l'app sous les yeux : une annonce prévue pour 8 h n'a plus lieu d'être.
    func oublierAnnonce() async {
        await centre.retirer(ids: [RappelService.idConsignes])
    }

    func desactiver() async {
        oublierSuspension()
        reglages.rappelActif = false
        await replanifier()
    }

    /// Retire les rappels en attente puis, si le rappel est actif et autorisé, planifie les 60 suivants.
    /// Les appels sont exécutés l'un après l'autre.
    func replanifier() async {
        let precedente = derniere
        let tache = Task { [weak self] in
            await precedente?.value
            await self?.executerPlanification()
        }
        derniere = tache
        await tache.value
    }

    /// Replanifie après 0,5 s sans nouveau changement (DatePicker).
    func replanifierDiffere() {
        differee?.cancel()
        differee = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.replanifier()
        }
    }

    func retirerLivrees() async {
        await centre.retirerLivrees()
    }

    /// La série du jour vient d'être enregistrée à titre provisoire (l'app quitte le premier plan) :
    /// seul le rappel d'aujourd'hui (jour de Paris) est retiré, en un appel, sans toucher aux autres.
    /// La replanification complète viendra au retour au premier plan ou à la fin de la série.
    /// Exécuté à la suite des replanifications en cours.
    func retirerRappelDuJour() async {
        let precedente = derniere
        let tache = Task { [weak self] in
            await precedente?.value
            await self?.executerRetraitDuJour()
        }
        derniere = tache
        await tache.value
    }

    private func executerRetraitDuJour() async {
        guard contexte().serieFaiteAujourdhui else { return }
        let aujourdhui = JourCalendaire(date: horloge.maintenant, fuseau: JourCalendaire.fuseauParis)
        // Un rappel qui sonne aujourd'hui à Paris sonne dans moins de 24 h : aujourd'hui ou demain sur l'iPhone
        // (trois jours par prudence, pour les fuseaux extrêmes et les changements d'heure).
        let ids = creneaux(jours: 3).filter { $0.jourParis == aujourdhui }.map(\.id)
        if !ids.isEmpty { await centre.retirer(ids: ids) }
    }

    private func executerPlanification() async {
        let enAttente = await centre.enAttente().filter { $0.hasPrefix(RappelService.prefixe) }
        if !enAttente.isEmpty { await centre.retirer(ids: enAttente) }
        guard reglages.rappelActif else { return }
        autorisation = await centre.autorisation()
        if autorisation == .inconnue {
            // Rappel activé sans permission jamais demandée sur cet iPhone (réglages restaurés) :
            // aucune notification ne sonnerait. On éteint l'interrupteur et on le signale, plutôt que
            // d'afficher la fenêtre système sans que l'élève l'ait demandé.
            reglages.rappelActif = false
            reglages.rappelSuspendu = true
            return
        }
        guard autorisation == .accordee else { return }
        for demande in demandes() {
            try? await centre.ajouter(demande)
        }
    }

    /// Un rappel possible : un jour de l'iPhone, l'instant où il sonne et le jour de Paris de cet instant.
    private struct Creneau {
        let id: String
        let instant: Date
        let jourParis: JourCalendaire
        let composantes: DateComponents
        let dernier: Bool
    }

    /// Les rappels des `jours` prochains jours de l'iPhone (60, aujourd'hui compris), dont l'heure n'est pas passée.
    private func creneaux(jours: Int = RappelService.nombreDeJours) -> [Creneau] {
        let maintenant = horloge.maintenant
        let gregorien = calendrierGregorien
        let aujourdhuiLocal = JourCalendaire(date: maintenant, fuseau: gregorien.timeZone)
        let heure = reglages.rappelMinutes / 60
        let minute = reglages.rappelMinutes % 60
        var resultat: [Creneau] = []
        for d in 0..<min(jours, RappelService.nombreDeJours) {
            let jour = aujourdhuiLocal.ajoutant(jours: d)
            // Midi évite les jours sans minuit (changement d'heure à 0 h dans certains pays).
            guard let midi = gregorien.date(from: DateComponents(year: jour.annee, month: jour.mois,
                                                                 day: jour.jour, hour: 12)),
                  let instant = gregorien.date(bySettingHour: heure, minute: minute, second: 0, of: midi),
                  instant > maintenant else { continue }
            resultat.append(Creneau(id: RappelService.prefixe + jour.description,
                                    instant: instant,
                                    jourParis: JourCalendaire(date: instant, fuseau: JourCalendaire.fuseauParis),
                                    composantes: composantes(jour: jour, midi: midi, heure: heure, minute: minute,
                                                             instant: instant, maintenant: maintenant),
                                    dernier: d == RappelService.nombreDeJours - 1))
        }
        return resultat
    }

    /// Le jour (grégorien) exprimé dans le calendrier de l'iPhone : iOS lit les composantes sans calendrier
    /// dans celui-ci (2026 grégorien, c'est 2569 bouddhiste ou Reiwa 8). Ni calendrier ni fuseau dans les
    /// composantes : le rappel sonne à l'heure locale, même après un changement de fuseau.
    ///
    /// Certains calendriers ne retrouvent pas toujours la date qu'ils ont eux-mêmes décrite : en calendrier
    /// islamique (astronomique), Foundation ne trouve aucune date pour les mois 11 et 12 de 1448 (avril à
    /// juin 2027) quand on part d'un mois antérieur, et le rappel ne sonnerait jamais. Pour ces jours-là
    /// seulement, les composantes sont grégoriennes, avec leur calendrier (et donc leur fuseau) : le rappel
    /// sonne, à l'heure du fuseau du moment de la planification.
    private func composantes(jour: JourCalendaire, midi: Date, heure: Int, minute: Int,
                             instant: Date, maintenant: Date) -> DateComponents {
        var locales = calendrierLocal.dateComponents([.era, .year, .month, .day], from: midi)
        locales.hour = heure
        locales.minute = minute
        if calendrierLocal.nextDate(after: maintenant, matching: locales, matchingPolicy: .nextTime) == instant {
            return locales
        }
        var gregoriennes = DateComponents(year: jour.annee, month: jour.mois, day: jour.jour,
                                          hour: heure, minute: minute)
        gregoriennes.calendar = calendrierGregorien
        return gregoriennes
    }

    /// Les demandes pour les 60 prochains jours de l'iPhone (aujourd'hui compris). Un rappel qui sonne
    /// aujourd'hui à Paris est omis si la série du jour est déjà faite.
    func demandes() -> [DemandeRappel] {
        let aujourdhui = JourCalendaire(date: horloge.maintenant, fuseau: JourCalendaire.fuseauParis)
        let ctx = contexte()
        return creneaux().compactMap { c in
            if ctx.serieFaiteAujourdhui && c.jourParis == aujourdhui { return nil }
            return DemandeRappel(id: c.id,
                                 titre: "Automatismes du jour",
                                 corps: c.dernier ? RappelService.corpsDernier
                                                  : RappelService.corps(jour: c.jourParis, anticipee: ctx.dateAnticipee)
                                                    + suiteConsignes(ctx.consignesRestantes, jour: c.jourParis, aujourdhui: aujourdhui),
                                 composantes: c.composantes,
                                 userInfo: ["action": RappelService.action])
        }
    }

    /// Les consignes ne sont citées que dans les rappels des 7 prochains jours : au-delà, sans ouverture
    /// de l'app, la séance a sans doute eu lieu et la phrase serait fausse.
    nonisolated static let joursConsignes = 7

    private func suiteConsignes(_ n: Int, jour: JourCalendaire, aujourdhui: JourCalendaire) -> String {
        guard n > 0, aujourdhui.joursJusqua(jour) < RappelService.joursConsignes else { return "" }
        return " Il te reste \(FormatDate.pluriel(n, "consigne")) avant la prochaine séance."
    }

    /// Sans nombre de questions : la série du jour peut en compter moins de 10 en début d'année.
    nonisolated static func corps(jour: JourCalendaire, anticipee: JourCalendaire?) -> String {
        let base = "Tes automatismes du jour t'attendent"
        guard let anticipee else { return base + "." }
        let n = jour.joursJusqua(anticipee)
        guard n > 0 else { return base + "." }
        return base + ". J\u{2212}\(n) avant l'épreuve anticipée."
    }

    /// Le dernier rappel planifié : sans ouverture de l'app, il n'y en aura plus d'autre.
    nonisolated static let corpsDernier = "Ouvre l'app pour continuer à recevoir ton rappel quotidien."
}
