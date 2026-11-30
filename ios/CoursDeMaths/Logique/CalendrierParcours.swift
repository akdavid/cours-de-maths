import Foundation

/// Statut d'un élément du calendrier par rapport à aujourd'hui.
enum StatutElement: Sendable, Hashable {
    case aVenir
    case cetteSemaine
    case passee

    var libelle: String {
        switch self {
        case .aVenir: "À venir"
        case .cetteSemaine: "Cette semaine"
        case .passee: "Passée"
        }
    }
}

/// Ce qu'on dit d'une séance qui n'a pas (encore) de fiche, partout dans l'app (Aujourd'hui, Séances, détail).
enum EtatFiche {
    /// « Fiche à venir » avant ou pendant la semaine de la séance ; « Pas de fiche en ligne » une fois
    /// la séance passée.
    static func texteSansFiche(passee: Bool) -> String {
        passee ? "Pas de fiche en ligne" : "Fiche à venir"
    }
}

/// Une ligne du calendrier : séance, marge ou épreuve, sur un intervalle [début, fin[.
struct ElementCalendrier: Sendable, Hashable, Identifiable {
    enum Nature: Sendable, Hashable {
        case seance(Seance)
        case marge(Marge)
        case epreuve(Epreuve)
    }

    let nature: Nature
    let debut: JourCalendaire
    let fin: JourCalendaire

    /// 0 séance, 1 marge, 2 épreuve (ordre de tri à début égal).
    var genre: Int {
        switch nature {
        case .seance: 0
        case .marge: 1
        case .epreuve: 2
        }
    }

    var id: String {
        switch nature {
        case .seance(let s): "seance-\(s.numero)"
        case .marge(let m): "marge-\(m.semaine)"
        case .epreuve(let e): "epreuve-\(e.id)"
        }
    }

    /// Identifiant d'accessibilité de la ligne.
    var identifiantLigne: String {
        switch nature {
        case .seance, .marge: "semaine.\(debut)"
        case .epreuve(let e): "epreuve.\(e.id)"
        }
    }

    /// Clé de regroupement par mois : AAAAMM.
    var cleMois: Int { debut.annee * 100 + debut.mois }

    var seance: Seance? {
        if case .seance(let s) = nature { return s }
        return nil
    }

    var marge: Marge? {
        if case .marge(let m) = nature { return m }
        return nil
    }

    var epreuve: Epreuve? {
        if case .epreuve(let e) = nature { return e }
        return nil
    }
}

/// Avancement d'un bloc A à E.
struct ProgressionBloc: Sendable, Hashable, Identifiable {
    enum Statut: Sendable, Hashable {
        case aVenir(debut: JourCalendaire?)
        case enCours
        case termine
    }

    let bloc: Bloc
    let passees: Int
    let statut: Statut

    var id: String { bloc.id }

    var fraction: Double {
        guard bloc.nbSeances > 0 else { return 0 }
        return min(1, Double(passees) / Double(bloc.nbSeances))
    }
}

/// Le calendrier du parcours, calculé à partir du contenu.
struct CalendrierParcours: Sendable {
    let elements: [ElementCalendrier]
    let blocs: [Bloc]
    let seances: [Seance]

    init(contenu: Contenu) {
        blocs = contenu.blocs
        seances = contenu.seances.sorted { $0.numero < $1.numero }

        // Séances et marges : fin = min(début + 7, début de la séance ou marge suivante).
        var semaines: [(debut: JourCalendaire, genre: Int, nature: ElementCalendrier.Nature)] =
            contenu.seances.map { ($0.semaine, 0, .seance($0)) } + contenu.marges.map { ($0.semaine, 1, .marge($0)) }
        semaines.sort { ($0.debut, $0.genre) < ($1.debut, $1.genre) }
        var liste: [ElementCalendrier] = []
        for (i, s) in semaines.enumerated() {
            var fin = s.debut.ajoutant(jours: 7)
            if let suivant = semaines[(i + 1)...].first(where: { $0.debut > s.debut }) {
                fin = min(fin, suivant.debut)
            }
            liste.append(ElementCalendrier(nature: s.nature, debut: s.debut, fin: fin))
        }
        for e in contenu.epreuves {
            if e.dateConfirmee {
                liste.append(ElementCalendrier(nature: .epreuve(e), debut: e.date, fin: e.date.lendemain))
            } else {
                let lundi = e.date.lundiDeLaSemaine
                liste.append(ElementCalendrier(nature: .epreuve(e), debut: lundi, fin: lundi.ajoutant(jours: 7)))
            }
        }
        elements = liste.enumerated()
            .sorted { ($0.element.debut, $0.element.genre, $0.offset) < ($1.element.debut, $1.element.genre, $1.offset) }
            .map(\.element)
    }

    func statut(_ element: ElementCalendrier, aujourdhui: JourCalendaire) -> StatutElement {
        if aujourdhui < element.debut { return .aVenir }
        if aujourdhui < element.fin { return .cetteSemaine }
        return .passee
    }

    func statut(seance: Seance, aujourdhui: JourCalendaire) -> StatutElement {
        guard let e = elements.first(where: { $0.seance?.numero == seance.numero }) else { return .aVenir }
        return statut(e, aujourdhui: aujourdhui)
    }

    /// L'unique séance ou marge « Cette semaine », s'il y en a une.
    func elementCourant(aujourdhui: JourCalendaire) -> ElementCalendrier? {
        elements.first { $0.genre != 2 && statut($0, aujourdhui: aujourdhui) == .cetteSemaine }
    }

    /// La première séance qui commence après aujourd'hui.
    func prochaineSeance(aujourdhui: JourCalendaire) -> Seance? {
        seances.filter { $0.semaine > aujourdhui }.min { $0.semaine < $1.semaine }
    }

    /// La séance qui suit une séance donnée dans le temps.
    func seanceSuivante(apres seance: Seance) -> Seance? {
        seances.filter { $0.semaine > seance.semaine }.min { $0.semaine < $1.semaine }
    }

    /// La première séance après une date (pour « Reprise : séance 5… »).
    func seanceSuivante(apres jour: JourCalendaire) -> Seance? {
        seances.filter { $0.semaine > jour }.min { $0.semaine < $1.semaine }
    }

    /// La séance courante, sinon la dernière séance passée.
    func seanceDeReference(aujourdhui: JourCalendaire) -> Seance? {
        if let s = elementCourant(aujourdhui: aujourdhui)?.seance { return s }
        return seances.filter { statut(seance: $0, aujourdhui: aujourdhui) == .passee }.max { $0.semaine < $1.semaine }
    }

    var nombreDeSeances: Int { seances.count }

    /// Position du marqueur « Tu es ici » sur la barre, entre 0 et 1.
    func positionMarqueur(aujourdhui: JourCalendaire) -> Double {
        let total = max(1, blocs.reduce(0) { $0 + $1.nbSeances })
        guard let s = seanceDeReference(aujourdhui: aujourdhui) else { return 0 }
        let p = (Double(s.numero) - 2 + 0.5) / Double(total)
        return min(1, max(0, p))
    }

    func progressionBlocs(aujourdhui: JourCalendaire) -> [ProgressionBloc] {
        blocs.map { bloc in
            let du = seances.filter { $0.bloc == bloc.id }
            let passees = du.filter { statut(seance: $0, aujourdhui: aujourdhui) == .passee }.count
            let enCours = du.contains { statut(seance: $0, aujourdhui: aujourdhui) == .cetteSemaine }
            let etat: ProgressionBloc.Statut
            if enCours {
                etat = .enCours
            } else if !du.isEmpty && passees == du.count {
                etat = .termine
            } else {
                etat = .aVenir(debut: du.map(\.semaine).min())
            }
            return ProgressionBloc(bloc: bloc, passees: passees, statut: etat)
        }
    }

    /// Éléments regroupés par mois, dans l'ordre.
    func parMois() -> [(cle: Int, elements: [ElementCalendrier])] {
        var resultat: [(cle: Int, elements: [ElementCalendrier])] = []
        for e in elements {
            if let dernier = resultat.last, dernier.cle == e.cleMois {
                resultat[resultat.count - 1].elements.append(e)
            } else {
                resultat.append((e.cleMois, [e]))
            }
        }
        return resultat
    }
}
