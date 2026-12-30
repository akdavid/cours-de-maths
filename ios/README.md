# App iPhone « Maths STMG »

Automatismes du jour, séances et calendrier du cours, pour s'entraîner 5 minutes par jour sans calculatrice. SwiftUI, iOS 17 et plus, iPhone seulement, en portrait. Swift 6 en mode strict, sans aucune dépendance tierce.

Le contenu (séances, notions, questions) vient de `https://akdavid.github.io/cours-de-maths/app/donnees.json`. L'app garde la dernière version valide en cache. Au premier lancement ou hors connexion, elle prend ce cache, ou à défaut l'instantané embarqué `CoursDeMaths/Resources/donnees.json`.

Le site écrit `app/donnees.json` à chaque `quarto render` (script `outils/donnees-appli.lua`), donc à chaque push sur `main`. Rien n'est à recopier à la main :

- les séances, les liens des fiches et des PDF, les blocs, les pauses et les deux épreuves viennent des Markdown (`progression.md` et le journal du `README.md`), comme le tableau de bord du site. Quand l'académie publiera la date de l'évaluation ponctuelle, il suffira de l'écrire dans le titre en gras du README : l'app la passera en « date confirmée » ;
- l'avancement réel des séances (`etat` et `reste` de chaque séance) et la clé `suivi` (rendez-vous, consignes, notes, demandes) viennent de `suivi.json`, écrit par la page admin du site. L'app les lit depuis le build 3. Sans la clé `suivi` (instantané embarqué, ancien cache), elle se repère aux dates du calendrier ;
- les notions et les questions d'automatismes viennent de l'instantané embarqué (clés `notions` et `automatismes`), seul endroit où elles sont écrites. Pour ajouter des questions, on les ajoute là, puis on pousse : l'app installée les reçoit sans nouveau build. Les autres clés de l'instantané ne servent qu'au tout premier lancement hors connexion.

Le dossier `ios/` doit donc être dans le dépôt : sans l'instantané, le site n'écrit pas `app/donnees.json` (il prévient pendant le rendu), et l'app garde son contenu.

## Prérequis

Xcode 26.3 et XcodeGen (`brew install xcodegen`).

## Générer le projet

```sh
cd ios && xcodegen generate
```

À relancer après tout ajout ou retrait de fichier. Le projet généré (`CoursDeMaths.xcodeproj`) est commité.

L'icône se régénère avec `python3 scripts/generer_icone.py` (Python 3 et PIL).

## Lancer

- Ouvrir `CoursDeMaths.xcodeproj`, choisir un simulateur iPhone, puis Run.
- Tests en ligne de commande :

  ```sh
  xcodebuild -project CoursDeMaths.xcodeproj -scheme CoursDeMaths \
    -destination 'platform=iOS Simulator,name=iPhone 17' test
  ```

- Arguments de lancement utiles (schéma > Run > Arguments) :
  - `--ui-tests` : instantané embarqué seul, aucun réseau, dossier temporaire, toutes les notions débloquées, sans animation ;
  - `--date-simulee 2027-03-10` : fait comme si on était ce jour-là. La vraie progression, les vrais réglages et les vrais rappels ne sont pas touchés (dossier temporaire neuf, réglages à part effacés à chaque lancement, aucun rappel planifié) : sans risque, même sur l'iPhone de l'élève ;
  - `--serie-demo`, `--hors-connexion`, `--sombre` ;
  - `--suivi-demo` (avec `--ui-tests`, en Debug) : un avancement, des consignes et des notes fictifs, pour voir ces écrans sans réseau ;
  - `--prof-demo` (avec `--ui-tests`, en Debug) : l'espace prof avec un faux GitHub. Clé d'essai : `ProfDemo.cle`.

## Espace prof

Réglages > Espace prof. Le prof s'y connecte avec la clé GitHub de la page admin (`DepotProf`, `EspaceProf`), gardée dans le trousseau de l'iPhone (`Trousseau`). Il scanne la copie d'une séance avec le scanner d'iOS (`ScannerView`) ou choisit des photos. Les pages forment un PDF (`CopiePDF`), écrit d'abord sur l'iPhone, puis envoyé dans le dossier `copies/` de son dépôt GitHub privé. Sans réseau, la copie attend et part à la prochaine ouverture de l'écran. Sur le Mac, `outils/recuperer-copies.sh` les range dans `prof/copies/`.

Le scanner n'existe pas dans le simulateur : le bouton n'y apparaît qu'avec `--prof-demo`, qui dessine deux pages. Il s'essaie sur un vrai iPhone.

## Publier sur TestFlight

L'identifiant d'équipe Apple Developer (10 caractères, visible dans Xcode > Réglages > Comptes ou sur developer.apple.com > Membership) ne va pas dans le dépôt public : `DEVELOPMENT_TEAM` reste vide dans `project.yml`. Écrire l'identifiant dans `ios/equipe.local` (ignoré par git), ou le passer dans la variable `EQUIPE_APPLE`. `scripts/testflight.sh` le transmet à `xcodebuild` et l'ajoute à une copie de `ExportOptions.plist`. La signature est automatique (`-allowProvisioningUpdates`) : Xcode crée lui-même l'identifiant de bundle, le certificat et le profil App Store.

1. **Une seule fois, dans cet ordre** :
   1. `scripts/testflight.sh --archive` : la première archive enregistre l'identifiant de bundle `io.github.akdavid.coursdemaths` sur le compte. Rien n'est envoyé.
   2. Dans [App Store Connect](https://appstoreconnect.apple.com) > Apps > « + » > Nouvelle app : plateforme iOS, nom « Maths STMG » (s'il est déjà pris sur l'App Store, choisir une variante : le nom affiché sur l'iPhone ne change pas), langue principale français, identifiant de bundle `io.github.akdavid.coursdemaths`, SKU libre (par exemple `coursdemaths`), accès complet.
2. **À chaque envoi**, incrémenter `CURRENT_PROJECT_VERSION` dans `project.yml` (1, 2, 3…). Le script relance `xcodegen generate`.
3. Archiver et envoyer : `scripts/testflight.sh` depuis `ios/` (archive Release, puis envoi : méthode `app-store-connect`, destination `upload`). Avec `ITSAppUsesNonExemptEncryption = NO`, il n'y a pas de question sur le chiffrement.
4. Le build apparaît dans l'onglet TestFlight après le traitement d'Apple (10 à 30 minutes). Y renseigner les « Informations de test » : description, e-mail de contact et, pour les testeurs externes, l'URL de confidentialité `https://akdavid.github.io/cours-de-maths/application.html#confidentialite`.
   - **Testeur externe** (choix retenu) : groupe externe avec un lien public, donné sur la page « Appli » du site (`application.md`). App Store Connect n'affiche « Tests externes » qu'après la création d'un groupe interne. Le premier build passe par la « Beta App Review » (24 à 48 h environ).
   - **Testeur interne** : inviter l'élève comme utilisateur de l'équipe App Store Connect (le rôle « Marketing » suffit), puis l'ajouter au groupe interne. Pas de vérification d'Apple, mais l'élève doit d'abord accepter l'invitation dans l'équipe.
5. L'élève installe l'app TestFlight, accepte l'invitation, puis installe « Maths STMG ».
6. **Un build TestFlight expire au bout de 90 jours.** Prévoir un nouvel envoi au moins tous les 2 mois jusqu'au 21 juin 2027 (un envoi début décembre expire début mars). Le contenu, lui, se met à jour sans nouveau build.

Avant d'inviter l'élève, vérifier que le site publie bien le contenu : `curl -I https://akdavid.github.io/cours-de-maths/app/donnees.json` doit répondre 200 avec un type JSON. Tant qu'il répond 404, l'app fonctionne avec l'instantané embarqué, sans mise à jour du contenu.

## Confidentialité

La progression reste sur l'iPhone (Application Support, sauvegardée par iCloud avec le téléphone). L'app ne collecte aucune donnée et ne contient aucun traceur. L'espace prof, fermé par une clé, envoie les copies que le prof scanne dans son propre dépôt GitHub privé, et rien d'autre. Le manifeste `PrivacyInfo.xcprivacy` ne déclare que UserDefaults (raison CA92.1).
