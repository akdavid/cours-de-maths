#!/usr/bin/env python3
"""Génère l'icône de l'app « Maths STMG » (1024 × 1024, RVB sans transparence).

Fond : dégradé vertical #3A63D8 → #1E3A8A.
Motif : un signe « ÷ » en formes géométriques, sans police. Barre blanche aux bouts
arrondis, disque blanc au-dessus, disque ambre #FFC24D (la couleur de la série) au-dessous.
On dessine à 4096 px puis on réduit en LANCZOS.

Usage : python3 scripts/generer_icone.py   (depuis le dossier ios/)
"""
from pathlib import Path

from PIL import Image, ImageDraw

TAILLE = 1024
ECHELLE = 4
GRAND = TAILLE * ECHELLE

HAUT = (0x3A, 0x63, 0xD8)
BAS = (0x1E, 0x3A, 0x8A)
BLANC = (255, 255, 255)
AMBRE = (0xFF, 0xC2, 0x4D)

DESTINATION = (Path(__file__).resolve().parent.parent
               / "CoursDeMaths" / "Assets.xcassets" / "AppIcon.appiconset" / "icone-1024.png")


def degrade() -> Image.Image:
    image = Image.new("RGB", (GRAND, GRAND))
    dessin = ImageDraw.Draw(image)
    for y in range(GRAND):
        t = y / (GRAND - 1)
        couleur = tuple(round(h + (b - h) * t) for h, b in zip(HAUT, BAS))
        dessin.line([(0, y), (GRAND, y)], fill=couleur)
    return image


def main() -> None:
    image = degrade()
    dessin = ImageDraw.Draw(image)
    c = GRAND / 2
    s = ECHELLE

    # Barre horizontale 560 × 104, rayon 52.
    largeur, hauteur = 560 * s, 104 * s
    dessin.rounded_rectangle(
        [c - largeur / 2, c - hauteur / 2, c + largeur / 2, c + hauteur / 2],
        radius=52 * s, fill=BLANC)

    # Deux disques de 150 px, centrés à 215 px au-dessus et au-dessous du centre.
    rayon = 75 * s
    ecart = 215 * s
    dessin.ellipse([c - rayon, c - ecart - rayon, c + rayon, c - ecart + rayon], fill=BLANC)
    dessin.ellipse([c - rayon, c + ecart - rayon, c + rayon, c + ecart + rayon], fill=AMBRE)

    finale = image.resize((TAILLE, TAILLE), Image.Resampling.LANCZOS).convert("RGB")
    DESTINATION.parent.mkdir(parents=True, exist_ok=True)
    finale.save(DESTINATION, "PNG", optimize=True)
    print(f"Icône écrite : {DESTINATION} ({finale.size[0]} × {finale.size[1]}, {finale.mode})")


if __name__ == "__main__":
    main()
