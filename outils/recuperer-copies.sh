#!/usr/bin/env bash
# Récupère sur le Mac les copies scannées avec l'app iPhone (Réglages > Espace prof), pour préparer la
# séance suivante. Elles sont dans le dossier copies/ du dépôt PRIVÉ du prof ; elles arrivent dans
# prof/copies/ (ignoré par git). Seules les nouvelles sont téléchargées, rien n'est effacé sur GitHub.
#   ./outils/recuperer-copies.sh
set -euo pipefail
cd "$(dirname "$0")/.."
DEPOT="${DEPOT_PROF:-akdavid/cours-de-maths-prof}"
SORTIE="${SORTIE_COPIES:-prof/copies}"
if [ "$(gh repo view "$DEPOT" --json visibility --jq .visibility)" != "PRIVATE" ]; then
  echo "Attention : $DEPOT n'est pas privé. Le repasser en privé tout de suite." >&2
  exit 1
fi
# Le dossier copies/ n'existe qu'à partir du premier scan.
LISTE="$(gh api "repos/$DEPOT/git/trees/HEAD?recursive=1" --jq '.tree[] | select(.type == "blob") | .path')"
mkdir -p "$SORTIE"
NOUVELLES=0
while IFS= read -r chemin; do
  [[ "$chemin" =~ ^copies/(seance-[0-9]{2}-[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}\.pdf)$ ]] || continue
  nom="${BASH_REMATCH[1]}"
  [ -s "$SORTIE/$nom" ] && continue
  gh api -H "Accept: application/vnd.github.raw+json" "repos/$DEPOT/contents/$chemin" > "$SORTIE/$nom.partiel"
  mv "$SORTIE/$nom.partiel" "$SORTIE/$nom"
  echo "$SORTIE/$nom"
  NOUVELLES=$((NOUVELLES + 1))
done <<< "$LISTE"
if [ "$NOUVELLES" -eq 0 ]; then echo "Pas de nouvelle copie."; else echo "$NOUVELLES nouvelle(s) copie(s)."; fi
