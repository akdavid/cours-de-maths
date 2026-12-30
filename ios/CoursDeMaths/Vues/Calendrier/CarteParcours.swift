import SwiftUI

/// Carte « Le parcours » : barre A → E et lignes de blocs.
struct CarteParcours: View {
    @Environment(ModeleApp.self) private var modele

    var body: some View {
        let calendrier = modele.calendrier
        let aujourdhui = modele.aujourdhui
        let progression = calendrier.progressionBlocs(aujourdhui: aujourdhui)
        let reference = calendrier.seanceDeReference(aujourdhui: aujourdhui)
        let jours = CompteARebours.joursAvant(epreuve: modele.epreuveAnticipee, aujourdhui: aujourdhui)
        let position = calendrier.positionMarqueur(aujourdhui: aujourdhui)

        VStack(alignment: .leading, spacing: 14) {
            EnTeteCarte(texte: "Le parcours", couleur: Palette.accent)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    titre(calendrier, reference: reference)
                    Spacer(minLength: 8)
                    sousTitre(jours)
                }
                VStack(alignment: .leading, spacing: 4) {
                    titre(calendrier, reference: reference)
                    sousTitre(jours)
                }
            }

            barre(progression, position: position)

            VStack(spacing: 0) {
                ForEach(Array(progression.enumerated()), id: \.element.id) { i, p in
                    if i > 0 { Divider().padding(.leading, 40) }
                    ligneBloc(p)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.fondCarte, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(texteOral(progression, calendrier: calendrier))
        .accessibilityIdentifier("calendrier.parcours")
    }

    /// « 2,5 séances faites sur 26 », ou « Séance 4 sur 26 » si l'avancement n'est pas noté.
    private func titre(_ calendrier: CalendrierParcours, reference: Seance?) -> some View {
        Text(calendrier.avancementNote
             ? "\(FormatDate.seancesFaites(calendrier.nombreFaites)) sur \(calendrier.nombreDeSeances)"
             : "Séance \(reference?.numero ?? 1) sur \(calendrier.nombreDeSeances)")
            .font(.headline)
            .monospacedDigit()
    }

    @ViewBuilder
    private func sousTitre(_ jours: Int?) -> some View {
        if let jours {
            Text(jours == 0 ? "Épreuve anticipée aujourd'hui" : "\(FormatDate.pluriel(jours, "jour")) avant l'épreuve anticipée")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func barre(_ progression: [ProgressionBloc], position: Double) -> some View {
        let total = max(1, progression.reduce(0) { $0 + $1.bloc.nbSeances })
        return VStack(spacing: 2) {
            GeometryReader { geo in
                let espace: CGFloat = 2
                let utile = geo.size.width - espace * CGFloat(max(0, progression.count - 1))
                HStack(spacing: espace) {
                    ForEach(progression) { p in
                        let largeur = utile * CGFloat(p.bloc.nbSeances) / CGFloat(total)
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Palette.bloc(p.bloc.id).opacity(0.2))
                            Rectangle().fill(Palette.bloc(p.bloc.id))
                                .frame(width: largeur * CGFloat(p.fraction))
                        }
                        .frame(width: max(0, largeur))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))

            GeometryReader { geo in
                let x = min(max(geo.size.width * position, 6), geo.size.width - 6)
                Triangle()
                    .fill(Color.primary)
                    .frame(width: 10, height: 7)
                    .position(x: x, y: 4)
                Text("Tu es ici")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .position(x: min(max(x, 28), geo.size.width - 28), y: 18)
            }
            .frame(height: 26)
        }
    }

    private func ligneBloc(_ p: ProgressionBloc) -> some View {
        HStack(alignment: .top, spacing: 12) {
            BadgeBloc(bloc: p.bloc, compact: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(p.bloc.titre)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: separe(p) ? 4 : 8) {
                        nombreSeances(p)
                        // « 10 séances · À venir… » : le point médian, avec un écart égal de chaque côté.
                        if separe(p) {
                            Text("·")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        statut(p)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        nombreSeances(p)
                        statut(p)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }

    /// Un bloc à venir : son statut est un simple texte, séparé du nombre de séances par un point médian.
    private func separe(_ p: ProgressionBloc) -> Bool {
        if case .aVenir = p.statut { return true }
        return false
    }

    private func nombreSeances(_ p: ProgressionBloc) -> some View {
        Text(FormatDate.pluriel(p.bloc.nbSeances, "séance"))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    @ViewBuilder
    private func statut(_ p: ProgressionBloc) -> some View {
        switch p.statut {
        case .termine:
            Label("Terminé", systemImage: "checkmark.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.juste)
        case .enCours:
            pastille("En cours · \(FormatDate.nombre(p.faites)) sur \(p.bloc.nbSeances)")
        case .aSuivre:
            pastille("À suivre")
        case .aVenir(let debut):
            Text(debut.map { "À venir, dès le \(FormatDate.jourMois($0))" } ?? "À venir")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func pastille(_ texte: String) -> some View {
        Text(texte)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Palette.teinteAccent, in: Capsule())
    }

    private func texteOral(_ progression: [ProgressionBloc], calendrier: CalendrierParcours) -> String {
        let blocs = progression.map { p -> String in
            let etat: String
            switch p.statut {
            case .termine: etat = "terminé"
            case .enCours:
                etat = "en cours, \(FormatDate.seancesFaites(p.faites)) sur \(p.bloc.nbSeances)"
            case .aSuivre: etat = "à suivre"
            case .aVenir(let d): etat = d.map { "à venir, dès le \(FormatDate.jourMois($0))" } ?? "à venir"
            }
            return "bloc \(p.bloc.id), \(p.bloc.titre), \(etat)"
        }
        let total = calendrier.avancementNote
            ? "\(FormatDate.seancesFaites(calendrier.nombreFaites)) sur \(calendrier.nombreDeSeances). " : ""
        return "Parcours : " + total + blocs.joined(separator: ". ") + "."
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
