#!/usr/bin/env bash
# Génère un PDF imprimable à côté de chaque fichier Markdown donné en argument.
# Nécessite pandoc et XeLaTeX. Exemple : ./build-pdf.sh seances/01-positionnement/test-positionnement.md
# Dans le Markdown, la ligne <!-- saut de page --> force un saut de page dans le PDF,
# et <!-- espace 3cm --> laisse 3 cm vides pour répondre (voir outils/saut-de-page.lua).
# Les pénalités club/widow empêchent de couper un paragraphe, donc un énoncé, entre deux pages.
set -euo pipefail
cd "$(dirname "$0")"
for f in "$@"; do
  pandoc "$f" -o "${f%.md}.pdf" --pdf-engine=xelatex \
    --lua-filter=outils/saut-de-page.lua \
    -V header-includes='\clubpenalty=10000 \widowpenalty=10000' \
    -V lang=fr -V papersize=a4 -V geometry:margin=2cm -V fontsize=11pt
  echo "OK : ${f%.md}.pdf"
done
