import Foundation

/// Une notion est disponible quand le jour (à Paris) atteint la semaine de sa séance, ou dès que la
/// séance a commencé, si elle a eu lieu en avance.
enum Deblocage {
    static func estDisponible(notion: Notion, contenu: Contenu, aujourdhui: JourCalendaire,
                              toutDebloquer: Bool) -> Bool {
        if toutDebloquer { return true }
        // Les notions de la séance 1 (le test) sont disponibles dès le départ,
        // même si la séance 1 manque dans le contenu.
        if notion.seance == 1 { return true }
        guard let seance = contenu.seances.first(where: { $0.numero == notion.seance }) else { return false }
        return seance.etat != nil || aujourdhui >= seance.semaine
    }

    static func notionsDisponibles(contenu: Contenu, aujourdhui: JourCalendaire,
                                   toutDebloquer: Bool) -> Set<String> {
        Set(contenu.notions
            .filter { estDisponible(notion: $0, contenu: contenu, aujourdhui: aujourdhui, toutDebloquer: toutDebloquer) }
            .map(\.id))
    }

    /// La date affichée : « Disponible le lundi 4 janvier ».
    static func dateDeblocage(notion: Notion, contenu: Contenu) -> JourCalendaire? {
        contenu.seances.first { $0.numero == notion.seance }?.semaine
    }
}
