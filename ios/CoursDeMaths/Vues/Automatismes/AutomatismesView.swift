import SwiftUI

/// Onglet « Automatismes ».
struct AutomatismesView: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(\.dynamicTypeSize) private var tailleTexte
    @State private var commentDeplie = false
    /// « 20 notions à venir » : repliées, pour ne pas repousser les dernières séries tout en bas.
    @State private var aVenirDeplie = false

    var body: some View {
        Group {
            if modele.candidatsDuJour.isEmpty {
                ContentUnavailableView {
                    Label("Pas encore de questions", systemImage: "bolt.slash")
                } description: {
                    Text("Les questions de ta prochaine séance arriveront avec la mise à jour du contenu.")
                } actions: {
                    Button("Mettre à jour") {
                        Task { await modele.mettreAJourContenu(raison: .manuelle) }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                liste
            }
        }
        .background(Palette.fondEcran)
        .navigationTitle("Automatismes")
    }

    private var liste: some View {
        List {
            Section {
                carteSerieDuJour
                    .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
            }

            Section {
                ligneChiffres
            }

            Section {
                ForEach(modele.notionsDebloquees) { notion in
                    LigneNotion(notion: notion)
                }
            } header: {
                EnTeteSection(texte: "Maîtrise par notion")
            }

            Section {
                let series = Array(modele.progres.progression.series.suffix(5).reversed())
                if series.isEmpty {
                    Text("Ta première série apparaîtra ici.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(series) { s in
                        ligneSerie(s)
                    }
                }
            } header: {
                EnTeteSection(texte: "Dernières séries")
            }

            let verrouillees = modele.notionsVerrouillees
            if !verrouillees.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $aVenirDeplie) {
                        ForEach(verrouillees) { notion in
                            ligneVerrouillee(notion)
                        }
                    } label: {
                        Text(FormatDate.pluriel(verrouillees.count, "notion à venir", "notions à venir"))
                    }
                    .accessibilityIdentifier("automatismes.aVenir")
                } header: {
                    EnTeteSection(texte: "À venir")
                }
            }

            Section {
                DisclosureGroup("Comment ça marche\u{00A0}?", isExpanded: $commentDeplie) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Chaque bonne réponse fait monter la question d'une boîte\u{00A0}: elle revient de plus en plus tard (après 1, 2, 4, 8 puis 16\u{00A0}jours). Une erreur la renvoie dans la boîte\u{00A0}1\u{00A0}: elle revient demain. Une question est maîtrisée à partir de la boîte\u{00A0}4.")
                        Text("Dans les barres, la teinte foncée est le pourcentage acquis. Il avance à chaque palier\u{00A0}: une question en boîte\u{00A0}2 compte pour un tiers, en boîte\u{00A0}3 pour deux tiers, et en entier une fois maîtrisée. La teinte claire montre ce qu'il te reste à consolider sur les questions déjà réussies. Une question ratée sort de la barre jusqu'à ce que tu la réussisses.")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await modele.mettreAJourContenu(raison: .manuelle)
        }
    }

    private var carteSerieDuJour: some View {
        let apercu = modele.apercuDuJour
        let fait = modele.derniereSerieAujourdhui
        return VStack(alignment: .leading, spacing: 10) {
            // Aux tailles d'accessibilité, la capsule passe sous l'en-tête : à côté, elle serait coupée
            // au milieu des mots.
            let disposition = tailleTexte.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            disposition {
                EnTeteCarte(texte: "Série du jour", couleur: Palette.accent)
                if !tailleTexte.isAccessibilitySize { Spacer() }
                if modele.reglages.toutDebloquer {
                    CapsuleStatut(texte: "Toutes les notions débloquées", style: .accent, icone: "lock.open")
                }
            }
            Text("\(FormatDate.pluriel(apercu.total, "question")) tirées des notions déjà vues en séance.")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            if let fait {
                Text("Fait aujourd'hui\u{00A0}: \(fait.nbJustes) sur \(fait.nbQuestions)\(fait.partielle ? " (série arrêtée)" : "")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if apercu.total > 0 {
                Text(composition(apercu))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Group {
                if fait != nil {
                    Button("Refaire une série") { modele.lancerSerieDuJour() }
                        .buttonStyle(.secondaire)
                } else {
                    Button {
                        modele.lancerSerieDuJour()
                    } label: {
                        Label("Commencer", systemImage: "bolt.fill")
                    }
                    .buttonStyle(.principal)
                }
            }
            .disabled(apercu.total == 0)
            .accessibilityIdentifier("automatismes.commencer")
            .padding(.top, 4)
        }
    }

    private func composition(_ a: ApercuSerie) -> String {
        var morceaux: [String] = []
        if a.aRevoir > 0 { morceaux.append("\(a.aRevoir) à revoir") }
        if a.nouvelles > 0 { morceaux.append(FormatDate.pluriel(a.nouvelles, "nouvelle")) }
        let libres = a.total - a.aRevoir - a.nouvelles
        if morceaux.isEmpty && libres > 0 { morceaux.append("\(libres) en révision libre") }
        return morceaux.joined(separator: " · ")
    }

    private var ligneChiffres: some View {
        let r = modele.repartitionGlobale
        let valeurs: [Chiffre] = [
            Chiffre(valeur: r.maitrisees, libelle: "maîtrisées", couleur: Palette.accent),
            Chiffre(valeur: r.enCours, libelle: "en cours", couleur: Palette.accent.opacity(0.7)),
            Chiffre(valeur: r.aRevoir, libelle: "à revoir", couleur: Palette.faux),
            Chiffre(valeur: r.aDecouvrir, libelle: "à découvrir", couleur: .secondary),
        ]
        return Group {
            if tailleTexte.isAccessibilitySize {
                colonneChiffres(valeurs)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(valeurs) { chiffre($0) }
                    }
                    colonneChiffres(valeurs)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private struct Chiffre: Identifiable {
        let valeur: Int
        let libelle: String
        let couleur: Color
        var id: String { libelle }
    }

    private func chiffre(_ c: Chiffre) -> some View {
        VStack(spacing: 2) {
            Text("\(c.valeur)")
                .font(.system(.title, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(c.couleur)
                .contentTransition(.numericText())
            Text(c.libelle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Variante verticale (grandes tailles de texte) : le nombre puis son libellé, sur une ligne.
    private func colonneChiffres(_ valeurs: [Chiffre]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(valeurs) { c in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(c.valeur)")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(c.couleur)
                    Text(c.libelle)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ligneVerrouillee(_ notion: Notion) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "lock")
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(notion.titre)
                    .foregroundStyle(.secondary)
                if let date = Deblocage.dateDeblocage(notion: notion, contenu: modele.contenu.contenu) {
                    Text("Disponible le \(FormatDate.jourSemaineMois(date))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue("Verrouillée")
    }

    private func ligneSerie(_ s: ResumeSerie) -> some View {
        HStack {
            Text(FormatDate.relatif(s.jour, aujourdhui: modele.aujourdhui))
            Spacer()
            Text("\(s.nbJustes) sur \(s.nbQuestions)\(s.partielle ? " · arrêtée" : "") · \(FormatDate.dureeCourte(s.duree))")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// Ligne « Maîtrise par notion ».
struct LigneNotion: View {
    @Environment(ModeleApp.self) private var modele
    @Environment(\.dynamicTypeSize) private var tailleTexte
    let notion: Notion

    var body: some View {
        let questions = modele.index.questions(notion: notion.id)
        let r = modele.repartition(notion: notion.id)
        // Aux tailles d'accessibilité, « Séance N » passe sous le titre, qui garde toute la largeur.
        let disposition = tailleTexte.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        NavigationLink(value: Route.notion(notion.id)) {
            VStack(alignment: .leading, spacing: 6) {
                disposition {
                    Text(notion.titre)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                    if !tailleTexte.isAccessibilitySize { Spacer(minLength: 8) }
                    Text("Séance\u{00A0}\(notion.seance)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if questions.isEmpty {
                    Text("Questions bientôt disponibles")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    BarreMaitrise(repartition: r)
                }
            }
            .padding(.vertical, 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(notion.titre)
        .accessibilityValue(questions.isEmpty ? "Questions bientôt disponibles" : BarreMaitrise.texteOral(r))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("maitrise.\(notion.id)")
    }
}
