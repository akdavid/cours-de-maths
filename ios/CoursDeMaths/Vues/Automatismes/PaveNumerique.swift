import SwiftUI

/// Pavé numérique personnalisé : 4 colonnes, 4 rangées.
struct PaveNumerique: View {
    let serie: SerieEnCours
    let hauteurTouche: CGFloat

    var body: some View {
        let saisie = serie.saisie
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                touche("1", .chiffre(1), id: "pave.1")
                touche("2", .chiffre(2), id: "pave.2")
                touche("3", .chiffre(3), id: "pave.3")
                toucheEffacer(actif: saisie.peutEffacer)
            }
            GridRow {
                touche("4", .chiffre(4), id: "pave.4")
                touche("5", .chiffre(5), id: "pave.5")
                touche("6", .chiffre(6), id: "pave.6")
                touche("\u{2212}", .moins, id: "pave.moins", libelle: "moins")
            }
            GridRow {
                touche("7", .chiffre(7), id: "pave.7")
                touche("8", .chiffre(8), id: "pave.8")
                touche("9", .chiffre(9), id: "pave.9")
                touche("/", .fraction, id: "pave.fraction", libelle: "barre de fraction")
            }
            GridRow {
                touche(",", .virgule, id: "pave.virgule", libelle: "virgule")
                touche("0", .chiffre(0), id: "pave.0")
                Button {
                    serie.valider()
                } label: {
                    Text("Valider")
                        .font(.headline)
                        .foregroundStyle(Palette.surAccent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .opacity(saisie.peutValider ? 1 : 0.4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(StyleTouche(fond: .clear))
                .frame(height: hauteurTouche)
                .gridCellColumns(2)
                .disabled(!saisie.peutValider)
                .accessibilityLabel("valider")
                .accessibilityIdentifier("pave.valider")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func touche(_ texte: String, _ t: SaisiePave.Touche, id: String, libelle: String? = nil) -> some View {
        let permise = serie.saisie.estPermise(t)
        return Button {
            serie.taper(t)
        } label: {
            Text(texte)
                .font(.system(.title2, design: .rounded, weight: .medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opacity(permise ? 1 : 0.3)
                .contentShape(Rectangle())
        }
        .buttonStyle(StyleTouche())
        .frame(height: hauteurTouche)
        .disabled(!permise)
        .accessibilityLabel(libelle ?? texte)
        .accessibilityIdentifier(id)
    }

    private func toucheEffacer(actif: Bool) -> some View {
        Button {
            serie.taper(.effacer)
        } label: {
            Image(systemName: "delete.left")
                .font(.title3.weight(.medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opacity(actif ? 1 : 0.3)
                .contentShape(Rectangle())
        }
        .buttonStyle(StyleTouche())
        .frame(height: hauteurTouche)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.5).onEnded { _ in serie.taper(.toutEffacer) }
        )
        .disabled(!actif)
        .accessibilityLabel("effacer")
        .accessibilityIdentifier("pave.effacer")
        .accessibilityAction(named: "Tout effacer") { serie.taper(.toutEffacer) }
    }
}

/// Style d'une touche du pavé.
struct StyleTouche: ButtonStyle {
    var fond: Color = Palette.fondCarte

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color(uiColor: .systemFill) : fond,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
