import SwiftUI

/// Série d'automatismes en plein écran : questions, retour immédiat, bilan.
struct SerieView: View {
    @Bindable var serie: SerieEnCours
    @Environment(ModeleApp.self) private var modele
    @Environment(Routeur.self) private var routeur
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    @State private var confirmationArret = false

    var body: some View {
        GeometryReader { geo in
            let compacte = geo.size.height < 700
            VStack(spacing: 0) {
                if serie.phase == .bilan {
                    BilanView(serie: serie)
                        .transition(.opacity)
                } else {
                    BarreHautSerie(serie: serie) { demanderArret() }
                    ZoneQuestion(serie: serie, compacte: compacte)
                }
            }
            .animation(reduireAnimations ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.9),
                       value: serie.phase)
            .animation(reduireAnimations ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.9),
                       value: serie.index)
        }
        .background(Palette.fondEcran.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: serie.frappes)
        .sensoryFeedback(.success, trigger: serie.nbJustes)
        .sensoryFeedback(.error, trigger: serie.nbFaux)
        // Une alerte plutôt qu'un confirmationDialog : sous iOS 26, celui-ci s'ouvre en popover
        // au milieu de l'écran et cache le bouton « Continuer la série ».
        .alert("Arrêter la série\u{00A0}?", isPresented: $confirmationArret) {
            Button("Continuer la série", role: .cancel) {}
            Button("Arrêter", role: .destructive) {
                // Assez de réponses : la série partielle est enregistrée et son bilan s'affiche.
                if !serie.arreter() { routeur.fermerSerie() }
            }
        } message: {
            Text(SerieView.messageArret(reponses: serie.reponses.count, manquantes: serie.reponsesPourCompter,
                                        restantes: serie.questionsRestantes,
                                        dejaCompte: modele.progres.joursActifs.contains(modele.aujourdhui)))
        }
    }

    /// Le message de l'alerte « Arrêter la série ? » : ce qui est gardé, et si la journée compte.
    /// `restantes` : questions encore sans réponse dans la série (après minuit, il peut en rester trop peu
    /// pour atteindre le seuil du jour). `dejaCompte` : une série précédente compte déjà pour aujourd'hui.
    nonisolated static func messageArret(reponses: Int, manquantes: Int, restantes: Int,
                                         dejaCompte: Bool = false) -> String {
        if manquantes == 0 {
            let donnees = reponses == 1 ? "Ta réponse est enregistrée" : "Tes \(reponses) réponses sont enregistrées"
            return donnees + " et ta journée compte."
        }
        let donnees = reponses == 1 ? "Ta réponse est enregistrée" : "Tes réponses sont enregistrées"
        if dejaCompte { return donnees + ". Ta journée compte déjà." }
        if manquantes > restantes {
            return donnees + ". Il ne reste pas assez de questions pour que ta journée compte\u{00A0}: lance une nouvelle série."
        }
        return donnees + ". Encore \(FormatDate.pluriel(manquantes, "réponse")) et ta journée compte."
    }

    private func demanderArret() {
        if serie.reponses.isEmpty {
            routeur.fermerSerie()
        } else {
            confirmationArret = true
        }
    }
}

/// Bouton fermer, progression à N segments, capsule de la notion.
struct BarreHautSerie: View {
    let serie: SerieEnCours
    let surFermer: () -> Void
    @Environment(ModeleApp.self) private var modele

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: surFermer) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    // Le cercle garde 44 pt : au-delà de « Très très très grand », la croix en déborderait.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .background(Palette.fondCarte, in: Circle())
            }
            .accessibilityLabel("Arrêter la série")
            .accessibilityIdentifier("serie.fermer")

            VStack(spacing: 6) {
                Text("\(serie.index + 1) sur \(serie.total)")
                    .font(.caption.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    ForEach(0..<serie.total, id: \.self) { i in
                        segment(i)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Question \(serie.index + 1) sur \(serie.total)")
            .accessibilityIdentifier("serie.progression")

            if let notion = serie.courant.flatMap({ modele.index.notionParId[$0.question.notion] }) {
                Text(notion.titre)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Palette.teinteAccent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .frame(maxWidth: 130)
                    .fixedSize(horizontal: false, vertical: true)
                    // La barre du haut reste compacte : l'énoncé, lui, suit toutes les tailles.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityLabel("Notion : \(notion.titre)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private func segment(_ i: Int) -> some View {
        let forme = Capsule()
        if let juste = serie.resultat(index: i) {
            forme.fill(juste ? Palette.juste : Palette.faux)
        } else if i == serie.index {
            forme.fill(Palette.teinteAccent).overlay(forme.strokeBorder(Palette.accent, lineWidth: 1.5))
        } else {
            forme.fill(Color(uiColor: .systemFill))
        }
    }
}

/// Énoncé, réponse et pavé. Au retour, le panneau « Juste / Faux » prend place sous l'énoncé,
/// dans la zone qui défile, et « Continuer » reste épinglé en bas, à la place du pavé.
/// Pendant la question, un brouillon où poser le calcul au doigt s'ouvre entre l'énoncé et la
/// réponse : le pavé reste visible, l'élève recopie son résultat sans rien refermer. Agrandi, le
/// brouillon prend aussi la place de la réponse et du pavé, qui reviennent quand on le réduit.
struct ZoneQuestion: View {
    let serie: SerieEnCours
    let compacte: Bool
    @Environment(\.modeTestsUI) private var modeTestsUI
    @Environment(\.dynamicTypeSize) private var tailleTexte
    /// Reste ouvert d'une question à l'autre ; les traits, eux, s'effacent à chaque question.
    @State private var brouillonOuvert = false
    @State private var brouillonAgrandi = false
    @State private var brouillon = Brouillon()
    /// Hauteur réelle de l'énoncé (et des choix d'un qcm), par question, pour laisser le reste au
    /// brouillon. Par question : celle qui s'en va ne doit pas imposer sa hauteur à la suivante.
    @State private var hauteursEnonce: [String: CGFloat] = [:]

    private var brouillonVisible: Bool { brouillonOuvert && serie.phase == .question }
    private var brouillonPleinePage: Bool { brouillonVisible && brouillonAgrandi }
    private var hauteurTouche: CGFloat { compacte || brouillonVisible ? 48 : 56 }

    /// Brouillon ouvert, l'énoncé ne prend que sa hauteur, plafonnée (il défile au-delà).
    private func hauteurMaxEnonce(_ question: Question) -> CGFloat {
        guard brouillonVisible else { return .infinity }
        // Un qcm garde ses choix sous les yeux, sauf quand le brouillon est agrandi.
        let montreLesChoix = question.type == .qcm && !brouillonAgrandi
        let plafond: CGFloat = montreLesChoix ? (compacte ? 330 : 440) : (compacte ? 120 : 190)
        // Pas encore mesuré : toute la place permise, plutôt que de cacher les choix.
        return min(max(hauteursEnonce[question.id] ?? plafond, 60), plafond)
    }

    private static let ancreRetour = "retour"

    private var resultat: SerieEnCours.Resultat? {
        if case .retour(let r) = serie.phase { return r }
        return nil
    }

    var body: some View {
        if let element = serie.courant {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text(Typographie.insecables(element.question.enonce, taille: tailleTexte))
                                .font(compacte ? .title3 : .title2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityLabel(LecteurMaths.texteOral(element.question.enonce))
                                // En test d'interface seulement : l'identifiant de la question.
                                .accessibilityValue(modeTestsUI ? element.question.id : "")
                                .accessibilityIdentifier("serie.enonce")
                            if element.question.type == .qcm {
                                Text("Choisis la bonne réponse.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                ChoixQCM(serie: serie, element: element)
                            }
                            if let resultat {
                                PanneauRetour(element: element, resultat: resultat)
                                    .id(ZoneQuestion.ancreRetour)
                                    .transition(.opacity)
                            }
                        }
                        .padding(20)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hauteur in
                            hauteursEnonce[element.id] = hauteur
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicatorsFlash(trigger: resultat != nil)
                    .onChange(of: resultat != nil) { _, enRetour in
                        guard enRetour else { return }
                        // Le haut du panneau (Juste / Faux, réponse attendue) d'abord.
                        proxy.scrollTo(ZoneQuestion.ancreRetour, anchor: .top)
                    }
                }
                .id(element.id)
                .frame(maxHeight: hauteurMaxEnonce(element.question))
                .layoutPriority(brouillonVisible ? 1 : 0)

                if brouillonVisible {
                    ZoneBrouillon(brouillon: $brouillon, agrandi: $brouillonAgrandi) { brouillonOuvert = false }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                } else if serie.phase == .question {
                    BoutonBrouillon { brouillonOuvert = true }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                }

                if element.question.type == .nombre, !brouillonPleinePage {
                    VStack(spacing: 6) {
                        ZoneReponse(serie: serie, unite: element.question.unite)
                        LigneErreurSaisie(erreur: serie.erreurSaisie)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }

                if resultat != nil {
                    BoutonContinuer(serie: serie)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                } else if element.question.type == .nombre, !brouillonPleinePage {
                    PaveNumerique(serie: serie, hauteurTouche: hauteurTouche)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                        .transition(.opacity)
                }
            }
            .onChange(of: element.id) {
                // Une feuille neuve à chaque question, avec le pavé de nouveau à l'écran.
                brouillon = Brouillon()
                brouillonAgrandi = false
            }
        }
    }
}

/// « Continuer » ou « Voir le bilan », sous le pouce.
struct BoutonContinuer: View {
    let serie: SerieEnCours

    var body: some View {
        Button {
            serie.continuer()
        } label: {
            Text(serie.estDerniere ? "Voir le bilan" : "Continuer")
        }
        .buttonStyle(.principal)
        .accessibilityIdentifier("retour.continuer")
    }
}

/// Ligne d'erreur de saisie : la réponse n'est pas comptée.
struct LigneErreurSaisie: View {
    let erreur: ErreurSaisie?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let erreur {
                Image(systemName: "exclamationmark.circle")
                    .accessibilityHidden(true)
                Text(erreur.message)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("saisie.erreur")
            }
        }
        .font(.footnote)
        .foregroundStyle(Palette.faux)
        .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
    }
}
