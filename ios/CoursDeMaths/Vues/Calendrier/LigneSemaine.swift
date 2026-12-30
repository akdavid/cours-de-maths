import SwiftUI

/// Une ligne du calendrier : séance, marge ou épreuve.
struct LigneSemaine: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(\.dynamicTypeSize) private var tailleTexte
    let element: ElementCalendrier
    let statut: StatutElement
    /// L'avancement noté par le prof ; nil pour une marge, une épreuve, ou s'il n'est pas noté.
    var situation: SituationSeance?

    /// En très grande taille de texte, la date passe au-dessus du titre au lieu de le comprimer.
    private var empile: Bool { tailleTexte.isAccessibilitySize }

    var body: some View {
        Group {
            switch element.nature {
            case .seance(let s):
                NavigationLink(value: Route.seance(s.numero)) {
                    contenuSeance(s)
                }
            case .marge(let m):
                contenuMarge(m)
            case .epreuve(let e):
                contenuEpreuve(e)
            }
        }
        .listRowBackground(fond)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(texteOral)
        .accessibilityAddTraits(element.seance != nil ? .isButton : [])
        .accessibilityIdentifier(element.identifiantLigne)
    }

    /// Semaine en cours : fond teinté et liseré de 4 pt à gauche. Épreuve : fond teinté.
    @ViewBuilder
    private var fond: some View {
        if statut == .cetteSemaine {
            HStack(spacing: 0) {
                Palette.accent.frame(width: 4)
                Palette.teinteAccent
            }
            .background(Palette.fondCarte)
        } else if element.epreuve != nil {
            Palette.teinteAccent.background(Palette.fondCarte)
        } else {
            Palette.fondCarte
        }
    }

    /// Une séance reportée reste à faire : elle n'est pas grisée.
    private var couleurPrincipale: HierarchicalShapeStyle {
        statut == .passee && !(situation.map { !$0.estDerriere } ?? false) ? .secondary : .primary
    }

    /// Ce que la ligne d'une séance affiche en plus de sa date. La prochaine séance, prévue une semaine
    /// passée, est dite « Reportée » ; une séance à venir n'a besoin de rien.
    private var etiquettes: [SituationSeance] {
        guard let situation else { return statut == .cetteSemaine ? [.cetteSemaine] : [] }
        switch situation {
        case .faite, .moitie: return [situation]
        case .reportee: return [.reportee]
        case .prochaine: return statut == .passee ? [.prochaine, .reportee] : [.prochaine]
        case .aVenir, .cetteSemaine, .passee: return statut == .cetteSemaine ? [.cetteSemaine] : []
        }
    }

    private func colonneDate(_ jour: JourCalendaire) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(FormatDate.joursCourts[jour.jourDeLaSemaine - 1])
                .font(.caption2.weight(.medium))
            Text("\(FormatDate.numero(jour)) \(FormatDate.moisCourts[jour.mois - 1])")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .fixedSize()
        .frame(minWidth: empile ? 0 : 56, alignment: .leading)
    }

    /// Date non confirmée : « fin mai » avec une horloge, jamais un jour précis.
    private func colonneDateEstimee(_ jour: JourCalendaire) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "calendar.badge.clock")
                .font(.caption2.weight(.medium))
            Text(LigneSemaine.periodeDuMois(jour))
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(.secondary)
        .fixedSize()
        .frame(minWidth: empile ? 0 : 56, alignment: .leading)
        .accessibilityHidden(true)
    }

    /// « début mai », « mi-mai », « fin mai ».
    nonisolated static func periodeDuMois(_ jour: JourCalendaire) -> String {
        let mois = FormatDate.moisCourts[jour.mois - 1]
        switch jour.jour {
        case ...10: return "début \(mois)"
        case 11...20: return "mi-\(mois)"
        default: return "fin \(mois)"
        }
    }

    /// Date et titre côte à côte, ou l'une au-dessus de l'autre en très grande taille de texte.
    @ViewBuilder
    private func disposition<VueDate: View, VueTitre: View, VueFin: View>(
        @ViewBuilder date: () -> VueDate, @ViewBuilder titre: () -> VueTitre, @ViewBuilder fin: () -> VueFin
    ) -> some View {
        if empile {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    date()
                    Spacer(minLength: 0)
                    fin()
                }
                titre()
            }
            .padding(.vertical, 2)
        } else {
            HStack(spacing: 10) {
                date()
                titre()
                Spacer(minLength: 4)
                fin()
            }
            .padding(.vertical, 2)
        }
    }

    private func contenuSeance(_ s: Seance) -> some View {
        disposition {
            colonneDate(element.debut)
        } titre: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Séance \(s.numero)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(s.titre)
                    .font(.body)
                    .foregroundStyle(couleurPrincipale)
                    .fixedSize(horizontal: false, vertical: true)
                if !etiquettes.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { capsules }
                        VStack(alignment: .leading, spacing: 4) { capsules }
                    }
                    .padding(.top, 2)
                }
            }
        } fin: {
            if let bloc = modele.bloc(s.bloc) {
                BadgeBloc(bloc: bloc, compact: true)
            }
        }
    }

    private var capsules: some View {
        ForEach(etiquettes, id: \.self) { CapsuleStatut(situation: $0) }
    }

    private func contenuMarge(_ m: Marge) -> some View {
        disposition {
            colonneDate(element.debut)
        } titre: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "cup.and.saucer")
                        .foregroundStyle(Palette.serie)
                    Text(m.titre)
                        .italic()
                        .foregroundStyle(couleurPrincipale)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Pas de séance cette semaine")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if statut == .cetteSemaine {
                    CapsuleStatut(statut: .cetteSemaine).padding(.top, 2)
                }
            }
        } fin: {
            EmptyView()
        }
    }

    private func contenuEpreuve(_ e: Epreuve) -> some View {
        disposition {
            if e.dateConfirmee {
                colonneDate(e.date)
            } else {
                colonneDateEstimee(e.date)
            }
        } titre: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "flag.checkered")
                        .foregroundStyle(Palette.accent)
                    Text(e.titre)
                        .font(.body.weight(.bold))
                        .foregroundStyle(couleurPrincipale)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(LigneSemaine.precision(e))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } fin: {
            EmptyView()
        }
    }

    /// « Lundi 21 juin 2027 · 8 h – 10 h », ou le détail du contenu si la date n'est pas confirmée
    /// (« Fin mai, date à confirmer (le 26 mai en 2026). »).
    nonisolated static func precision(_ e: Epreuve) -> String {
        guard e.dateConfirmee else {
            let detail = Normaliseur.rogner(e.detail)
            return detail.isEmpty ? "Date à confirmer" : detail
        }
        var t = FormatDate.majuscule(FormatDate.completAvecJour(e.date))
        if let horaire = horaire(e.detail) { t += " · \(horaire)" }
        return t
    }

    /// Extrait « 8 h – 10 h » de « …, de 8 h à 10 h, … ».
    nonisolated static func horaire(_ detail: String) -> String? {
        guard let de = detail.range(of: "de "), let a = detail.range(of: " à ", range: de.upperBound..<detail.endIndex) else {
            return nil
        }
        let debut = detail[de.upperBound..<a.lowerBound]
        let reste = detail[a.upperBound...]
        let fin = reste.prefix { $0 != "," && $0 != "." }
        guard debut.contains("h"), fin.contains("h"), debut.count <= 8, fin.count <= 8 else { return nil }
        return "\(debut) – \(fin)"
    }

    private var texteOral: String {
        var t: String
        switch element.nature {
        case .seance(let s):
            t = "\(FormatDate.semaineDetaillee(element.debut)). Séance \(s.numero), \(s.titre)."
            if let b = s.bloc { t += " Bloc \(b)." }
        case .marge(let m):
            t = "\(FormatDate.semaineDu(element.debut)). \(m.titre). Pas de séance cette semaine."
        case .epreuve(let e):
            let precision = LigneSemaine.precision(e)
            t = "\(e.titre). \(precision)" + (precision.hasSuffix(".") ? "" : ".")
        }
        if situation != nil {
            for e in etiquettes { t += " \(e.libelle)." }
            if statut == .cetteSemaine && !etiquettes.contains(.cetteSemaine) { t += " Cette semaine." }
            return t
        }
        switch statut {
        case .cetteSemaine: t += " Cette semaine."
        case .passee: t += " Passée."
        case .aVenir: break
        }
        return t
    }
}
