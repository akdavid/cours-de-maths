import Foundation
import Observation
import SwiftUI

/// Une série d'automatismes en cours, propre à la vue plein écran.
@MainActor
@Observable
final class SerieEnCours: Identifiable {
    enum Phase: Hashable {
        case question
        case retour(Resultat)
        case bilan
    }

    struct Resultat: Hashable {
        var juste: Bool
        var saisieAffichee: String
        var formeDifferente: Bool
    }

    /// Nature d'un enregistrement du résumé : provisoire quand l'app quitte le premier plan (la série
    /// continue, le même résumé sera remplacé), définitif à l'arrêt, au bilan ou au changement de jour.
    enum Enregistrement: Sendable, Hashable {
        case provisoire
        case definitif
    }

    struct ReponseDonnee: Hashable, Identifiable {
        var question: Question
        var saisieAffichee: String
        var juste: Bool
        var mode: ModeQuestion
        var id: String { question.id }
    }

    let id = UUID()
    let portee: String
    private(set) var elements: [ElementSerie]
    private(set) var index = 0
    private(set) var saisie = SaisiePave()
    private(set) var erreurSaisie: ErreurSaisie?
    private(set) var phase: Phase = .question
    private(set) var reponses: [ReponseDonnee] = []
    private(set) var choixFait: String?
    private(set) var debut: Date
    private(set) var fin: Date?

    // Le résumé en cours. Une série compte pour le jour (à Paris) où ses réponses ont été données :
    // commencée avant minuit et reprise le lendemain, elle laisse un résumé pour la veille (s'il y avait
    // assez de réponses ce jour-là) et en ouvre un autre pour le lendemain, qui ne compte qu'à partir
    // du seuil. Faite d'une traite, elle n'a qu'un résumé.

    /// Identifiant du résumé en cours : le même pour un enregistrement partiel (passage en arrière-plan)
    /// puis pour l'arrêt ou le bilan, qui le remplacent. Neuf au changement de jour et à chaque « Encore une série ».
    private(set) var idResume = UUID()
    /// Jour des réponses du résumé en cours : celui de sa première réponse (nil avant).
    private var jourResume: JourCalendaire?
    /// Indice, dans `reponses`, de la première réponse du résumé en cours.
    private var premiereReponseDuResume = 0
    /// Début du résumé en cours : celui de la série ; après un changement de jour, fixé à la première
    /// réponse du lendemain (nil avant), au dernier moment où l'élève avait la question sous les yeux :
    /// affichage de la question ou retour au premier plan. La nuit ne compte donc pas dans sa durée.
    private var debutResume: Date?
    /// Heure de la dernière réponse : fin du résumé de la veille, au changement de jour.
    private var derniereReponseA: Date?
    /// Dernier moment où la question en cours était à l'écran, app au premier plan : début de la série,
    /// réponse, question suivante, retour au premier plan (`reprendre()`).
    private var derniereActivite: Date
    /// Durée cumulée des résumés déjà clos (jours précédents) de cette série.
    private var dureeResumesClos: TimeInterval = 0
    /// Vrai si le bilan a enregistré un résumé pour aujourd'hui. Faux pour une série commencée avant
    /// minuit dont les réponses du jour n'atteignent pas le seuil : elle ne compte pas pour aujourd'hui.
    private(set) var aCompteAujourdhui = false
    /// Questions passées en boîte 4 ou 5 pendant la série (gain net).
    private(set) var gainMaitrise = 0

    // Déclencheurs des retours haptiques.
    private(set) var frappes = 0
    private(set) var nbJustes = 0
    private(set) var nbFaux = 0

    @ObservationIgnored private let progres: ProgressStore
    @ObservationIgnored private let horloge: HorlogeApp
    @ObservationIgnored private let surTerminee: @MainActor (ResumeSerie, Enregistrement) -> Void

    /// `surTerminee` reçoit chaque résumé enregistré, et s'il est provisoire (passage en arrière-plan).
    init(elements: [ElementSerie], portee: String, progres: ProgressStore, horloge: HorlogeApp,
         surTerminee: @escaping @MainActor (ResumeSerie, Enregistrement) -> Void) {
        self.elements = elements
        self.portee = portee
        self.progres = progres
        self.horloge = horloge
        self.surTerminee = surTerminee
        let maintenant = horloge.maintenant
        debut = maintenant
        debutResume = maintenant
        derniereActivite = maintenant
    }

    var courant: ElementSerie? { elements.indices.contains(index) ? elements[index] : nil }
    var total: Int { elements.count }
    var estDerniere: Bool { index >= elements.count - 1 }
    var nombreDeJustes: Int { reponses.filter(\.juste).count }
    var erreurs: [ReponseDonnee] { reponses.filter { !$0.juste } }

    /// La notion de la série « S'entraîner sur cette notion », s'il y en a une.
    var notionCiblee: String? {
        portee.hasPrefix("notion:") ? String(portee.dropFirst("notion:".count)) : nil
    }

    /// Les notions touchées, dans l'ordre d'apparition.
    var notionsTouchees: [String] {
        var vues = Set<String>()
        return reponses.map(\.question.notion).filter { vues.insert($0).inserted }
    }

    /// Réponses à partir desquelles une série arrêtée compte pour la journée (série partielle).
    static let reponsesMinimum = 5

    /// Seuil de cette série : 5 réponses, ou toutes si elle compte moins de 5 questions.
    var seuilPourCompter: Int { min(SerieEnCours.reponsesMinimum, total) }

    /// Réponses données aujourd'hui (à Paris) dans cette série. Après minuit, celles de la veille
    /// n'en font plus partie : elles comptent pour la veille.
    var reponsesDuJour: Int {
        guard jourResume == horloge.aujourdhui else { return 0 }
        return reponses.count - premiereReponseDuResume
    }

    /// Réponses qu'il manque pour que la série compte aujourd'hui si l'élève l'arrête (0 : elle compte déjà).
    var reponsesPourCompter: Int { max(0, seuilPourCompter - reponsesDuJour) }

    /// Questions de la série encore sans réponse.
    var questionsRestantes: Int { max(0, elements.count - reponses.count) }

    /// Durée de la série pour le bilan : la somme des durées de ses résumés (un par jour), sans la nuit
    /// d'une série reprise le lendemain.
    var dureeTotale: TimeInterval {
        let finEnCours = fin ?? horloge.maintenant
        let enCours = debutResume.map { max(0, finEnCours.timeIntervalSince($0)) } ?? 0
        return dureeResumesClos + enCours
    }

    /// Vrai si le bilan est celui d'une série arrêtée avant la dernière question.
    var estPartielle: Bool { phase == .bilan && reponses.count < elements.count }

    /// Juste ou faux pour chaque question déjà répondue.
    func resultat(index i: Int) -> Bool? {
        reponses.indices.contains(i) ? reponses[i].juste : nil
    }

    // MARK: Actions

    func taper(_ touche: SaisiePave.Touche) {
        guard phase == .question else { return }
        if saisie.taper(touche) {
            erreurSaisie = nil
            frappes += 1
        }
    }

    func valider() {
        guard phase == .question, let element = courant, element.question.type == .nombre else { return }
        let texte = saisie.texte
        switch Normaliseur.estJuste(saisie: texte, question: element.question) {
        case .failure(let erreur):
            erreurSaisie = erreur
            AccessibilityNotification.Announcement(erreur.message).post()
        case .success(let juste):
            let affichee = FormatReponse.afficherSaisie(texte)
            let differente = juste && FormatReponse.formeDifferente(saisie: texte, reponse: element.question.reponse)
            repondre(element, saisieAffichee: affichee, juste: juste, formeDifferente: differente)
        }
    }

    func choisir(_ choix: String) {
        guard phase == .question, let element = courant, element.question.type == .qcm else { return }
        choixFait = choix
        let juste = (try? Normaliseur.estJuste(saisie: choix, question: element.question).get()) ?? false
        repondre(element, saisieAffichee: choix, juste: juste, formeDifferente: false)
    }

    func continuer() {
        guard case .retour = phase else { return }
        if index + 1 < elements.count {
            index += 1
            saisie = SaisiePave()
            erreurSaisie = nil
            choixFait = nil
            phase = .question
            derniereActivite = horloge.maintenant
        } else {
            terminer()
        }
    }

    /// Recommence avec de nouvelles questions (« Encore une série »).
    func recommencer(avec nouveaux: [ElementSerie]) {
        guard !nouveaux.isEmpty else { return }
        elements = nouveaux
        index = 0
        saisie = SaisiePave()
        erreurSaisie = nil
        choixFait = nil
        reponses = []
        gainMaitrise = 0
        fin = nil
        debut = horloge.maintenant
        idResume = UUID()
        jourResume = nil
        premiereReponseDuResume = 0
        debutResume = debut
        derniereReponseA = nil
        derniereActivite = debut
        dureeResumesClos = 0
        aCompteAujourdhui = false
        phase = .question
    }

    /// « Arrêter » dans l'alerte. Avec assez de réponses aujourd'hui, la série est enregistrée comme
    /// partielle : elle compte pour la journée (jour actif, automatismes du jour faits, rappel du jour
    /// retiré) et son bilan s'affiche. Renvoie false sinon : la vue ferme alors la série. Les réponses
    /// d'avant minuit restent comptées pour la veille si elles atteignaient le seuil.
    @discardableResult
    func arreter() -> Bool {
        guard phase != .bilan, !reponses.isEmpty else { return false }
        horloge.rafraichir()
        changerDeJourSiBesoin()
        guard reponsesPourCompter == 0 else { return false }
        terminer()
        return true
    }

    /// L'app quitte le premier plan (sélecteur d'apps, verrouillage) : iOS peut la fermer sans que
    /// l'élève touche « Arrêter ». Avec assez de réponses aujourd'hui, la série est enregistrée dès
    /// maintenant comme partielle, sans quitter la question en cours ; l'arrêt ou le bilan remplaceront
    /// ce résumé (même identifiant). Appelée plusieurs fois, elle ne compte toujours qu'une fois.
    func enregistrerSiInterrompue() {
        guard phase != .bilan, !reponses.isEmpty else { return }
        horloge.rafraichir()
        changerDeJourSiBesoin(.provisoire)
        guard reponsesPourCompter == 0 else { return }
        enregistrer(resumeEnCours(fin: horloge.maintenant), .provisoire)
    }

    /// Retour au premier plan : la question est de nouveau sous les yeux de l'élève. Si minuit est passé
    /// entre-temps, le résumé du lendemain partira d'ici, pas de l'heure où l'app a été quittée.
    func reprendre() {
        guard phase != .bilan else { return }
        horloge.rafraichir()
        derniereActivite = horloge.maintenant
    }

    // MARK: Privé

    private func repondre(_ element: ElementSerie, saisieAffichee: String, juste: Bool, formeDifferente: Bool) {
        let id = element.question.id
        let avant = progres.etat(id)?.estMaitrisee ?? false
        horloge.rafraichir()
        changerDeJourSiBesoin()
        if jourResume == nil {
            jourResume = horloge.aujourdhui
            if debutResume == nil { debutResume = min(derniereActivite, horloge.maintenant) }
        }
        derniereReponseA = horloge.maintenant
        derniereActivite = horloge.maintenant
        progres.enregistrer(questionId: id, juste: juste, mode: element.mode,
                            aujourdhui: horloge.aujourdhui, maintenant: horloge.maintenant)
        let apres = progres.etat(id)?.estMaitrisee ?? false
        gainMaitrise += (apres ? 1 : 0) - (avant ? 1 : 0)
        reponses.append(ReponseDonnee(question: element.question, saisieAffichee: saisieAffichee,
                                      juste: juste, mode: element.mode))
        phase = .retour(Resultat(juste: juste, saisieAffichee: saisieAffichee, formeDifferente: formeDifferente))
        if juste { nbJustes += 1 } else { nbFaux += 1 }

        let explication = LecteurMaths.texteOral(element.question.explication)
        let annonce: String
        if juste {
            annonce = "Juste. " + explication
        } else {
            let attendue = FormatReponse.attendue(element.question)
            annonce = "Faux. Réponse attendue : \(LecteurMaths.texteOral(attendue)). " + explication
        }
        AccessibilityNotification.Announcement(annonce).post()
    }

    /// Bilan, après la dernière question ou un arrêt qui compte. Les réponses du jour sont enregistrées
    /// si elles atteignent le seuil : c'est toujours le cas d'une série faite d'une traite.
    private func terminer() {
        horloge.rafraichir()
        changerDeJourSiBesoin()
        let maintenant = horloge.maintenant
        fin = maintenant
        phase = .bilan
        if reponsesDuJour > 0, reponsesPourCompter == 0 {
            aCompteAujourdhui = true
            enregistrer(resumeEnCours(fin: maintenant), .definitif)
        }
    }

    /// Minuit (Paris) est passé depuis la première réponse du résumé en cours. Les réponses de la veille
    /// gardent leur jour : leur résumé est enregistré (ou complété) s'il atteint le seuil, sinon elles ne
    /// comptent pour aucune journée. Les réponses suivantes ouvrent un nouveau résumé, pour aujourd'hui.
    /// `nature` : provisoire quand l'app quitte le premier plan (la série n'est pas finie).
    private func changerDeJourSiBesoin(_ nature: Enregistrement = .definitif) {
        guard let jour = jourResume, jour != horloge.aujourdhui else { return }
        let nombre = reponses.count - premiereReponseDuResume
        let finVeille = derniereReponseA ?? horloge.maintenant
        if nombre >= seuilPourCompter {
            enregistrer(resumeEnCours(fin: finVeille), nature)
        }
        dureeResumesClos += max(0, finVeille.timeIntervalSince(debutResume ?? finVeille))
        idResume = UUID()
        jourResume = nil
        premiereReponseDuResume = reponses.count
        debutResume = nil
    }

    private func enregistrer(_ resume: ResumeSerie, _ nature: Enregistrement) {
        progres.terminerSerie(resume)
        surTerminee(resume, nature)
    }

    /// Le résumé des réponses du résumé en cours, au jour où elles ont été données. Partiel s'il reste
    /// des questions sans réponse dans la série.
    private func resumeEnCours(fin: Date) -> ResumeSerie {
        let donnees = reponses[premiereReponseDuResume...]
        var vues = Set<String>()
        let debut = min(debutResume ?? fin, fin)
        return ResumeSerie(id: idResume,
                           jour: jourResume ?? horloge.aujourdhui,
                           debut: debut,
                           fin: fin,
                           nbQuestions: donnees.count,
                           nbJustes: donnees.filter(\.juste).count,
                           notions: donnees.map(\.question.notion).filter { vues.insert($0).inserted },
                           erreurs: donnees.filter { !$0.juste }.map(\.question.id),
                           portee: portee,
                           partielle: reponses.count < elements.count)
    }
}
