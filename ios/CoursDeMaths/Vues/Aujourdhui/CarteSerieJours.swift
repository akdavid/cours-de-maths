import SwiftUI

/// Carte « Série de jours » : flamme, record, pastilles de la semaine.
struct CarteSerieJours: View {
    let serie: Int
    let record: Int
    let semaine: [(jour: JourCalendaire, etat: EtatPastille)]
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        Carte(espacement: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    titre
                    Spacer(minLength: 8)
                    texteRecord
                }
                VStack(alignment: .leading, spacing: 4) {
                    titre
                    texteRecord
                }
            }
            PastillesSemaine(jours: semaine)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(texteOral)
        .accessibilityIdentifier("aujourdhui.serieJours")
    }

    private var titre: some View {
        // Aux tailles d'accessibilité, la flamme passe au-dessus : à côté, elle prendrait la place du texte.
        let disposition = tailleTexte.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return disposition {
            Image(systemName: "flame.fill")
                .foregroundStyle(serie > 0 ? Palette.serie : Color.secondary)
                .accessibilityHidden(true)
            if serie > 0 {
                Text(serie == 1 ? "1 jour d'affilée" : "\(serie) jours d'affilée")
                    .font(.headline)
                    .contentTransition(.numericText())
            } else {
                Text("Commence ta série aujourd'hui.")
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var texteRecord: some View {
        if record > 0 {
            Text("Record\u{00A0}: \(FormatDate.pluriel(record, "jour"))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var texteOral: String {
        var t = serie > 0 ? "Série de \(FormatDate.pluriel(serie, "jour"))." : "Commence ta série aujourd'hui."
        if record > 0 { t += " Record : \(FormatDate.pluriel(record, "jour"))." }
        let faits = semaine.filter { $0.etat == .fait }.map { FormatDate.nomJour($0.jour) }
        if faits.isEmpty {
            t += " Cette semaine : aucun jour fait pour l'instant."
        } else if faits.count == 1 {
            t += " Cette semaine : \(faits[0]) fait."
        } else {
            t += " Cette semaine : \(faits.dropLast().joined(separator: ", ")) et \(faits.last ?? "") faits."
        }
        return t
    }
}
