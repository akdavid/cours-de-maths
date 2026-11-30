import SwiftUI

/// Carte héros : compte à rebours jusqu'à l'épreuve anticipée.
struct CarteCompteARebours: View {
    let epreuves: [Epreuve]
    let aujourdhui: JourCalendaire

    private var heros: Epreuve? { CompteARebours.epreuveHeros(epreuves: epreuves, aujourdhui: aujourdhui) }
    private var secondaires: [Epreuve] { CompteARebours.epreuvesSecondaires(epreuves: epreuves, aujourdhui: aujourdhui) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let heros {
                Text(heros.titre.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                grandChiffre(heros)
                Text(sousTitre(heros))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                if !secondaires.isEmpty {
                    Rectangle().fill(.white.opacity(0.25)).frame(height: 1).padding(.vertical, 4)
                    ForEach(secondaires) { e in
                        ligneSecondaire(e)
                    }
                }
            } else {
                Text("Épreuves de première terminées")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                Text("La suite se prépare pour la terminale.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(colors: [Palette.heroDebut, Palette.heroFin], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(texteOral)
        .accessibilityIdentifier("aujourdhui.compteARebours")
    }

    @ViewBuilder
    private func grandChiffre(_ e: Epreuve) -> some View {
        let etat = CompteARebours.etat(epreuve: e, aujourdhui: aujourdhui)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch etat {
            case .dansJours(let n):
                Text("\(n)")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("jours").font(.title3.weight(.semibold))
            case .demain:
                Text("1")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                Text("jour").font(.title3.weight(.semibold))
            case .aujourdhui:
                Text("Jour J").font(.system(.largeTitle, design: .rounded, weight: .bold))
            case .estimation(let s):
                Text(CompteARebours.texteEstimation(semaines: s)).font(.title3.weight(.bold))
            case .passee:
                EmptyView()
            }
        }
        .foregroundStyle(.white)
    }

    private func sousTitre(_ e: Epreuve) -> String {
        switch CompteARebours.etat(epreuve: e, aujourdhui: aujourdhui) {
        case .demain: "C'est demain."
        case .aujourdhui: "C'est aujourd'hui. Bon courage."
        default: e.detail
        }
    }

    @ViewBuilder
    private func ligneSecondaire(_ e: Epreuve) -> some View {
        let etat = CompteARebours.etat(epreuve: e, aujourdhui: aujourdhui)
        VStack(alignment: .leading, spacing: 6) {
            Text(e.titre)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            if e.dateConfirmee {
                Text("\(e.detail) \(FormatDate.majuscule(CompteARebours.texteCourt(etat))).")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(e.detail)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                if case .estimation(let s) = etat {
                    CapsuleStatut(texte: CompteARebours.texteEstimation(semaines: s), style: .hero, icone: "calendar.badge.clock")
                }
            }
        }
    }

    private var texteOral: String {
        guard let heros else {
            return "Épreuves de première terminées. La suite se prépare pour la terminale."
        }
        var morceaux: [String] = []
        switch CompteARebours.etat(epreuve: heros, aujourdhui: aujourdhui) {
        case .dansJours(let n): morceaux.append("\(heros.titre) dans \(n) jours. \(heros.detail)")
        case .demain: morceaux.append("\(heros.titre) demain. \(heros.detail)")
        case .aujourdhui: morceaux.append("\(heros.titre) aujourd'hui. Bon courage.")
        case .estimation(let s):
            morceaux.append("\(heros.titre) : \(heros.detail)")
            if let estimation = CompteARebours.texteOralEstimation(semaines: s) { morceaux.append(estimation) }
        case .passee: break
        }
        for e in secondaires {
            switch CompteARebours.etat(epreuve: e, aujourdhui: aujourdhui) {
            case .estimation(let s):
                var detail = Normaliseur.rogner(e.detail)
                if detail.hasSuffix(".") { detail.removeLast() }
                morceaux.append("\(e.titre) : \(detail.isEmpty ? "date à confirmer" : detail).")
                if let estimation = CompteARebours.texteOralEstimation(semaines: s) { morceaux.append(estimation) }
            case let etat:
                morceaux.append("\(e.titre) \(CompteARebours.texteCourt(etat)).")
            }
        }
        return morceaux.joined(separator: " ")
    }
}
