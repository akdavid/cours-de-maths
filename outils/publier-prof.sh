#!/usr/bin/env bash
# Envoie les guides et corrigés du prof (PDF) dans un second dépôt GitHub, PRIVÉ. La page admin les y lit
# avec la clé du prof. À relancer après chaque nouveau guide : ./outils/publier-prof.sh
# Seuls prof/seance-NN-guide.pdf et prof/seance-NN-*-corrige.pdf partent : ni la copie de l'élève, ni le
# suivi, ni les documents officiels. Le script s'arrête si le dépôt n'est pas privé.
# Première fois : gh repo create akdavid/cours-de-maths-prof --private
set -euo pipefail
cd "$(dirname "$0")/.."
DEPOT="${DEPOT_PROF:-akdavid/cours-de-maths-prof}"
VISIBILITE="$(gh repo view "$DEPOT" --json visibility --jq .visibility)"
if [ "$VISIBILITE" != "PRIVATE" ]; then
  echo "Arrêt : $DEPOT n'est pas privé ($VISIBILITE). Rien n'a été envoyé." >&2
  exit 1
fi
COPIE="$(mktemp -d)"
trap 'rm -rf "$COPIE"' EXIT
gh repo clone "$DEPOT" "$COPIE" -- --quiet
find "$COPIE" -maxdepth 1 -name '*.pdf' -delete
shopt -s nullglob
for f in prof/seance-[0-9][0-9]-guide.pdf prof/seance-[0-9][0-9]-*-corrige.pdf; do
  cp "$f" "$COPIE/"
  echo "$(basename "$f")"
done
git -C "$COPIE" add -A
if git -C "$COPIE" diff --cached --quiet; then
  echo "Rien de nouveau."
  exit 0
fi
git -C "$COPIE" commit --quiet -m "Guides et corrigés du prof"
git -C "$COPIE" push --quiet origin HEAD:main
echo "Envoyé dans $DEPOT (privé)."
