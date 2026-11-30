#!/bin/zsh
# Archive l'app en Release et l'envoie sur App Store Connect, pour TestFlight.
#
#   scripts/testflight.sh            archive puis envoi
#   scripts/testflight.sh --archive  archive seulement (rien n'est envoyé)
#
# Prérequis : le compte Apple Developer dans Xcode > Réglages > Comptes, l'app créée dans
# App Store Connect, et CURRENT_PROJECT_VERSION incrémenté dans project.yml depuis le dernier envoi.
#
# L'identifiant d'équipe Apple (10 caractères, Xcode > Réglages > Comptes) n'est pas dans le dépôt
# public : il est lu dans la variable EQUIPE_APPLE, sinon dans ios/equipe.local (ignoré par git).
set -euo pipefail
ios=${0:A:h:h}
sortie="$ios/build"
cd "$ios"
equipe=${EQUIPE_APPLE:-}
if [[ -z "$equipe" && -f equipe.local ]]; then equipe=$(tr -d '[:space:]' < equipe.local); fi
if [[ ! "$equipe" =~ '^[A-Z0-9]{10}$' ]]; then
  echo "Identifiant d'équipe Apple introuvable : écrire les 10 caractères dans ios/equipe.local, ou EQUIPE_APPLE=… scripts/testflight.sh" >&2
  exit 1
fi
xcodegen generate
rm -rf "$sortie/CoursDeMaths.xcarchive" "$sortie/export" "$sortie/ExportOptions.plist"
mkdir -p "$sortie"
xcodebuild archive \
  -project CoursDeMaths.xcodeproj -scheme CoursDeMaths -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$sortie/CoursDeMaths.xcarchive" \
  DEVELOPMENT_TEAM="$equipe" \
  -allowProvisioningUpdates
if [[ "${1:-}" == "--archive" ]]; then
  echo "Archive prête : $sortie/CoursDeMaths.xcarchive"
  exit 0
fi
cp ExportOptions.plist "$sortie/ExportOptions.plist"
/usr/libexec/PlistBuddy -c "Add :teamID string $equipe" "$sortie/ExportOptions.plist"
xcodebuild -exportArchive \
  -archivePath "$sortie/CoursDeMaths.xcarchive" \
  -exportOptionsPlist "$sortie/ExportOptions.plist" \
  -exportPath "$sortie/export" \
  -allowProvisioningUpdates
echo "Envoyé sur App Store Connect. Le build apparaît dans TestFlight après le traitement d'Apple (10 à 30 min)."
