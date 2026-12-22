import SwiftUI

/// Ouvre le brouillon pendant une question.
struct BoutonBrouillon: View {
    let surOuvrir: () -> Void

    var body: some View {
        Button(action: surOuvrir) {
            Label("Brouillon", systemImage: "scribble")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Palette.teinteAccent, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityHint("Ouvre une zone où poser le calcul au doigt.")
        .accessibilityIdentifier("brouillon.ouvrir")
    }
}

/// La zone où poser le calcul au doigt : une rangée d'outils (gomme, annuler, tout effacer, agrandir,
/// fermer), puis la feuille.
struct ZoneBrouillon: View {
    @Binding var brouillon: Brouillon
    /// Agrandi, il prend aussi la place de la réponse et du pavé.
    @Binding var agrandi: Bool
    let surFermer: () -> Void
    @State private var gomme = false

    private static let epaisseur: CGFloat = 3

    var body: some View {
        let forme = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 0) {
            outils
            Divider()
            feuille
        }
        .background(Palette.fondCarte)
        .clipShape(forme)
        .overlay(forme.strokeBorder(Color(uiColor: .separator), lineWidth: 1).allowsHitTesting(false))
        // Plus rien à gommer (tout effacé, question suivante) : le doigt écrit de nouveau.
        .onChange(of: brouillon.estVide) { _, vide in
            if vide { gomme = false }
        }
    }

    // MARK: Feuille

    private var feuille: some View {
        let traits = brouillon.traits
        return Canvas { contexte, _ in
            for trait in traits {
                contexte.stroke(ZoneBrouillon.chemin(trait), with: .color(.primary),
                                style: StrokeStyle(lineWidth: ZoneBrouillon.epaisseur, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 80, maxHeight: .infinity)
        .clipped()
        .contentShape(Rectangle())
        // Distance nulle : un simple point (une virgule) laisse aussi une trace.
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { valeur in
                    if gomme {
                        brouillon.gommer(valeur.location, depuis: valeur.startLocation)
                    } else {
                        brouillon.tracer(valeur.location, depuis: valeur.startLocation)
                    }
                }
                .onEnded { _ in brouillon.terminerGeste() }
        )
        .accessibilityElement()
        .accessibilityLabel("Brouillon")
        .accessibilityValue(brouillon.estVide ? "vide" : FormatDate.pluriel(traits.count, "trait"))
        .accessibilityIdentifier("brouillon.feuille")
        .overlay {
            if brouillon.estVide {
                Text("Pose ton calcul ici, au doigt.")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: Outils

    private var outils: some View {
        HStack(spacing: 0) {
            outil("eraser", libelle: "Gomme", id: "brouillon.gomme", actif: gomme) { gomme.toggle() }
                .disabled(brouillon.estVide)
                .accessibilityAddTraits(gomme ? .isSelected : [])
            outil("arrow.uturn.backward", libelle: "Annuler", id: "brouillon.annuler") { brouillon.annuler() }
                .disabled(!brouillon.peutAnnuler)
            outil("trash", libelle: "Tout effacer", id: "brouillon.effacer") { brouillon.toutEffacer() }
                .disabled(brouillon.estVide)
            Spacer(minLength: 0)
            outil(agrandi ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                  libelle: agrandi ? "Réduire le brouillon" : "Agrandir le brouillon",
                  id: "brouillon.agrandir") { agrandi.toggle() }
            outil("xmark", libelle: "Fermer le brouillon", id: "brouillon.fermer", action: surFermer)
        }
        .padding(.horizontal, 4)
    }

    private func outil(_ icone: String, libelle: String, id: String, actif: Bool = false,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icone)
                .font(.body.weight(.medium))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: 44, height: 36)
                .background(actif ? Palette.teinteAccent : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .frame(width: 48, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .tint(Palette.accent)
        .accessibilityLabel(libelle)
        .accessibilityIdentifier(id)
    }

    // MARK: Tracé

    /// Le tracé lissé d'un trait : une courbe qui passe par le milieu de chaque paire de points.
    nonisolated static func chemin(_ points: [CGPoint]) -> Path {
        var chemin = Path()
        guard let premier = points.first else { return chemin }
        chemin.move(to: premier)
        guard points.count > 1 else {
            // Un point seul : un segment minuscule, que les bouts ronds dessinent comme un point.
            chemin.addLine(to: CGPoint(x: premier.x + 0.1, y: premier.y))
            return chemin
        }
        var precedent = premier
        for point in points.dropFirst() {
            let milieu = CGPoint(x: (precedent.x + point.x) / 2, y: (precedent.y + point.y) / 2)
            chemin.addQuadCurve(to: milieu, control: precedent)
            precedent = point
        }
        chemin.addLine(to: precedent)
        return chemin
    }
}
