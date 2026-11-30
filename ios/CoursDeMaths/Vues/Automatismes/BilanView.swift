import SwiftUI

/// Bilan de fin de série.
struct BilanView: View {
    let serie: SerieEnCours
    @Environment(ModeleApp.self) private var modele
    @Environment(Routeur.self) private var routeur
    @State private var deplie: Set<String> = []
    @State private var toutesLesErreurs = false
    @State private var anneauAnime = false
    @Environment(\.accessibilityReduceMotion) private var reduireAnimations
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        let justes = serie.nombreDeJustes
        let total = max(serie.reponses.count, 1)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(serie.estPartielle ? "Série arrêtée" : "Série terminée")
                        .font(.largeTitle.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    if serie.estPartielle {
                        Text("\(FormatDate.pluriel(serie.reponses.count, "question")) sur \(serie.total)\u{00A0}: ta journée compte.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("bilan.partielle")
                    } else if BilanView.commenceeAvantMinuit(serie: serie,
                                                             dejaCompte: modele.progres.joursActifs.contains(modele.aujourdhui)) {
                        Text(BilanView.texteCommenceeAvantMinuit)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("bilan.avantMinuit")
                    }
                }
                .padding(.top, 12)

                if modele.progres.sauvegardeEnEchec {
                    AvertissementSauvegarde()
                }

                VStack(spacing: 14) {
                    anneau(justes: justes, total: total)
                    Text(message(justes: justes, total: total))
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)

                statistiques

                if !serie.erreurs.isEmpty {
                    sectionARevoir
                }

                sectionNotions

                if modele.progres.progression.series.count == 1 && !modele.reglages.rappelActif
                    && !modele.reglages.carteRappelMasquee {
                    CarteRappel()
                }

                if !modele.encoreUneSerie(serie).isEmpty {
                    Button("Encore une série") {
                        serie.recommencer(avec: modele.encoreUneSerie(serie))
                    }
                    .buttonStyle(.secondaire)
                    .accessibilityIdentifier("bilan.encore")
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        // Le contenu qui défile ne passe pas sous l'heure et la batterie : la barre d'état a le fond de
        // l'écran (une vue de hauteur nulle dont le fond s'étend dans la zone de sécurité du haut).
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(Palette.fondEcran)
        }
        // « Terminer » reste visible, quelle que soit la longueur du bilan.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button("Terminer") { routeur.fermerSerie() }
                .buttonStyle(.principal)
                .accessibilityIdentifier("bilan.terminer")
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(.bar)
        }
        .onAppear {
            if reduireAnimations { anneauAnime = true } else {
                withAnimation(.easeOut(duration: 0.8)) { anneauAnime = true }
            }
        }
    }

    /// Une série commencée avant minuit n'a rien enregistré pour aujourd'hui : ses réponses du jour
    /// n'atteignent pas le seuil (celles de la veille comptent pour la veille). Rien à dire si une autre
    /// série compte déjà pour aujourd'hui.
    static func commenceeAvantMinuit(serie: SerieEnCours, dejaCompte: Bool) -> Bool {
        serie.phase == .bilan && !serie.aCompteAujourdhui && !dejaCompte
    }

    static let texteCommenceeAvantMinuit =
        "Cette série a commencé avant minuit\u{00A0}: fais-en une autre pour que ta journée compte."

    private func anneau(justes: Int, total: Int) -> some View {
        let fraction = Double(justes) / Double(total)
        return ZStack {
            Circle()
                .stroke(Color(uiColor: .systemFill), lineWidth: 14)
            Circle()
                .trim(from: 0, to: anneauAnime ? fraction : 0)
                .stroke(Palette.juste, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(justes) / \(serie.reponses.count)")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .padding(24)
        }
        .frame(width: 168, height: 168)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(FormatDate.pluriel(justes, "bonne réponse", "bonnes réponses")) sur \(serie.reponses.count)")
        .accessibilityIdentifier("bilan.score")
    }

    private func message(justes: Int, total: Int) -> String {
        let taux = Double(justes) / Double(total)
        if justes == total { return "Sans faute. Bravo." }
        if taux >= 0.8 { return "Très bien." }
        if taux >= 0.5 { return "Bon travail. Les questions ratées reviendront demain." }
        return "Les réflexes se construisent en répétant. Les questions ratées reviendront demain."
    }

    private var statistiques: some View {
        let duree = FormatDate.duree(serie.dureeTotale)
        let jours = modele.serieActuelle
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                stat(icone: "clock", couleur: .secondary, valeur: duree, libelle: "durée")
                stat(icone: "flame.fill", couleur: Palette.serie, valeur: jours == 1 ? "1 jour" : "\(jours) jours", libelle: "d'affilée")
                if serie.gainMaitrise > 0 {
                    stat(icone: "star.fill", couleur: Palette.accent, valeur: "+\(serie.gainMaitrise)", libelle: "maîtrisées")
                }
            }
            VStack(spacing: 10) {
                stat(icone: "clock", couleur: .secondary, valeur: duree, libelle: "durée")
                stat(icone: "flame.fill", couleur: Palette.serie, valeur: jours == 1 ? "1 jour" : "\(jours) jours", libelle: "d'affilée")
                if serie.gainMaitrise > 0 {
                    stat(icone: "star.fill", couleur: Palette.accent, valeur: "+\(serie.gainMaitrise)", libelle: "maîtrisées")
                }
            }
        }
    }

    private func stat(icone: String, couleur: Color, valeur: String, libelle: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icone)
                .foregroundStyle(couleur)
                .accessibilityHidden(true)
            Text(valeur)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(libelle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Palette.fondCarte, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Au-delà de 3 erreurs, la liste se replie : « Voir les N autres ».
    private static let erreursVisibles = 3

    private var sectionARevoir: some View {
        let erreurs = serie.erreurs
        let visibles = toutesLesErreurs ? erreurs : Array(erreurs.prefix(BilanView.erreursVisibles))
        let cachees = erreurs.count - visibles.count
        return VStack(alignment: .leading, spacing: 10) {
            EnTeteSection(texte: "À revoir")
            VStack(spacing: 0) {
                ForEach(Array(visibles.enumerated()), id: \.offset) { i, r in
                    if i > 0 { Divider().padding(.leading, 16) }
                    ligneErreur(r)
                }
                if cachees > 0 {
                    Divider().padding(.leading, 16)
                    Button {
                        toutesLesErreurs = true
                    } label: {
                        Text(cachees == 1 ? "Voir l'autre question" : "Voir les \(cachees) autres questions")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.accent)
                    .accessibilityIdentifier("bilan.voirTout")
                }
            }
            .background(Palette.fondCarte, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func ligneErreur(_ r: SerieEnCours.ReponseDonnee) -> some View {
        let ouvert = deplie.contains(r.id)
        let attendue = FormatReponse.attendue(r.question)
        return Button {
            if ouvert { deplie.remove(r.id) } else { deplie.insert(r.id) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text(Typographie.insecables(r.question.enonce, taille: tailleTexte))
                        .font(.body)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(ouvert ? 180 : 0))
                }
                Text(Typographie.insecables("Ta réponse\u{00A0}: \(r.saisieAffichee) · attendue\u{00A0}: \(attendue)",
                                            taille: tailleTexte))
                    .font(.subheadline)
                    .foregroundStyle(Palette.faux)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if ouvert {
                    Text(Typographie.insecables(r.question.explication, taille: tailleTexte))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(LecteurMaths.texteOral(r.question.enonce)) Ta réponse : \(LecteurMaths.texteOral(r.saisieAffichee)). Attendue : \(LecteurMaths.texteOral(attendue)).")
        .accessibilityHint(ouvert ? LecteurMaths.texteOral(r.question.explication) : "Touche pour voir l'explication.")
        .accessibilityAddTraits(.isButton)
    }

    private var sectionNotions: some View {
        VStack(alignment: .leading, spacing: 10) {
            EnTeteSection(texte: "Tes notions")
            VStack(spacing: 0) {
                ForEach(Array(serie.notionsTouchees.enumerated()), id: \.offset) { i, id in
                    if i > 0 { Divider().padding(.leading, 16) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(modele.index.notionParId[id]?.titre ?? id)
                            .font(.body)
                        BarreMaitrise(repartition: modele.repartition(notion: id))
                    }
                    .padding(16)
                    .accessibilityElement(children: .combine)
                }
            }
            .background(Palette.fondCarte, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}
