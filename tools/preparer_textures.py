#!/usr/bin/env python3
"""Prépare les textures de l'addon à partir des images HD de Design/Images.

Les images sources sont grandes (jusqu'à 2048 px) et certaines contiennent du texte.
Ce script produit dans TombolaGuilde/Textures des fichiers :
  - aux dimensions en puissances de deux ;
  - sans texte (les libellés sont écrits par l'addon) ;
  - découpés en morceaux (gauche / milieu / droite, ou cadre en 9 parties)
    pour s'étirer à n'importe quelle largeur en jeu.
Il met ensuite à jour Textures.lua (dimensions utiles w,h et du canevas cw,ch).

Usage : python3 tools/preparer_textures.py   (depuis la racine du dépôt)
Dépendances : Pillow, numpy
"""
import os
import re
from collections import deque

import numpy as np
from PIL import Image

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(RACINE, "Design", "Images")
DST = os.path.join(RACINE, "TombolaGuilde", "Textures")
LUA = os.path.join(RACINE, "TombolaGuilde", "Textures.lua")

entrees = {}  # nom -> (w, h, cw, ch, ext)


def p2(n):
    v = 1
    while v < n:
        v *= 2
    return v


def ouvrir(nom):
    return Image.open(os.path.join(SRC, nom)).convert("RGBA")


def enregistrer(img, nom, ext=".png"):
    """Place l'image en haut à gauche d'un canevas en puissances de deux."""
    w, h = img.size
    cw, ch = p2(w), p2(h)
    canevas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    canevas.paste(img, (0, 0))
    chemin = os.path.join(DST, nom + ext)
    if ext == ".jpg":
        canevas.convert("RGB").save(chemin, quality=90)
    else:
        canevas.save(chemin)
    entrees[nom] = (w, h, cw, ch, ext)


def redim(img, w=None, h=None):
    if w is None:
        w = round(img.width * h / img.height)
    if h is None:
        h = round(img.height * w / img.width)
    return img.resize((max(1, w), max(1, h)), Image.LANCZOS)


def blanc_transparent(img, seuil=232):
    """Rend transparent le fond blanc des JPG, en partant des bords."""
    a = np.asarray(img).copy()
    blanc = (a[..., :3].min(-1) >= seuil)
    h, w = blanc.shape
    vu = np.zeros_like(blanc)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if blanc[y, x] and not vu[y, x]:
                vu[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if blanc[y, x] and not vu[y, x]:
                vu[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and blanc[ny, nx] and not vu[ny, nx]:
                vu[ny, nx] = True
                q.append((ny, nx))
    a[..., 3] = np.where(vu, 0, a[..., 3])
    # adoucit le contour (pixels gris clairs de l'anticrénelage)
    clair = (a[..., :3].min(-1) >= 200) & ~vu
    voisin = np.zeros_like(vu)
    voisin[1:, :] |= vu[:-1, :]
    voisin[:-1, :] |= vu[1:, :]
    voisin[:, 1:] |= vu[:, :-1]
    voisin[:, :-1] |= vu[:, 1:]
    a[..., 3] = np.where(clair & voisin, 90, a[..., 3])
    return Image.fromarray(a)


def trois_morceaux(img, x0, m0, m1, r0, x1, y0, y1, hauteur, prefixe, mw=8):
    """Découpe un bouton horizontal en gauche / milieu (bande sans texte) / droite."""
    zone = img.crop((x0, y0, x1, y1))
    s = hauteur / (y1 - y0)
    g = redim(zone.crop((0, 0, m0 - x0, y1 - y0)), h=hauteur)
    m = zone.crop((m0 - x0, 0, m1 - x0, y1 - y0)).resize((mw, hauteur), Image.LANCZOS)
    d = redim(zone.crop((r0 - x0, 0, x1 - x0, y1 - y0)), h=hauteur)
    enregistrer(g, prefixe + "_gauche")
    enregistrer(m, prefixe + "_milieu")
    enregistrer(d, prefixe + "_droite")
    return s


def neuf_parties(img, nom, largeur):
    """Cadre fermé redimensionné ; le découpage en 9 se fait en Lua (TexCoord)."""
    enregistrer(redim(img, w=largeur), nom)


def main():
    os.makedirs(DST, exist_ok=True)

    # --- Boutons d'étape : quatre états, sans texte ------------------------
    # Toutes les images d'étape 1408x704 partagent le même corps de bouton
    # (x 182-1223, y 117-591) ; on garde la lueur, la coche et le cadenas.
    X0, X1, Y0, Y1 = 100, 1300, 40, 700
    etats = {
        # nom : (source, fin du bord gauche, fin de la bande du milieu, début du bord droit)
        "etape_active": ("etape_creer_active.png", 425, 452, 985),
        "etape_validee": ("etape_creer_validee.png", 425, 452, 985),
        "etape_inactive": ("etape_ouvrir_inactive.png", 392, 416, 1005),
        "etape_verrouillee": ("etape_fermer_verrouille.png", 370, 395, 1040),
    }
    for nom, (src, m0, m1, r0) in etats.items():
        trois_morceaux(ouvrir(src), X0, m0, m1, r0, X1, Y0, Y1, 128, nom)

    # --- Bouton rouge orné (« Acheter un ticket », « Lancer le tirage ») -----
    b = ouvrir("bouton_acheter_ticket.png")
    trois_morceaux(b, 10, 150, 172, 862, 1014, 48, 208, 64, "bouton_orne", mw=8)
    enveloppe = b.crop((176, 92, 268, 164))
    enregistrer(redim(enveloppe, h=32), "icone_courrier")

    # --- Icône de dés (extraite du médaillon) ------------------------------
    med = ouvrir("medaillon_minimap.png")
    de = np.asarray(med.crop((110, 105, 420, 415))).copy()
    rgb = de[..., :3].astype(int)
    lum = rgb.max(-1)
    sat = rgb.max(-1) - rgb.min(-1)
    hh, ww = lum.shape
    yy, xx = np.mgrid[0:hh, 0:ww]
    dans = ((xx - ww / 2) ** 2 + (yy - hh / 2) ** 2) < (0.47 * ww) ** 2
    garde = dans & (lum > 95) & (sat > 25)
    de[..., 3] = np.where(garde, de[..., 3], 0)
    enregistrer(redim(Image.fromarray(de), h=64), "icone_des")

    # --- Médaillon de la minicarte -----------------------------------------
    enregistrer(redim(med.crop((24, 24, 488, 488)), w=128), "medaillon_minimap")

    # --- Bannière de titre (une seule pièce, étirée en 3 morceaux) ---------
    ban = ouvrir("banniere_titre.png")
    trois_morceaux(ban, 34, 744, 760, 760, 990, 76, 210, 128, "banniere", mw=16)

    # --- Tickets ------------------------------------------------------------
    # Dans les maquettes : doré = validé, argenté = demandé, brun = vide.
    # Les fichiers sources « ticket_vide » (argenté) et « ticket_demande »
    # (brun) sont donc échangés.
    for src, dst in (("ticket_valide.png", "ticket_valide"),
                     ("ticket_vide.png", "ticket_demande"),
                     ("ticket_demande.png", "ticket_vide")):
        t = ouvrir(src)
        bb = t.getchannel("A").point(lambda v: 255 if v > 10 else 0).getbbox()
        t = t.crop(bb)
        cote = max(t.size)
        carre = Image.new("RGBA", (cote, cote), (0, 0, 0, 0))
        carre.paste(t, ((cote - t.width) // 2, (cote - t.height) // 2))
        enregistrer(redim(carre, w=64), dst)

    # --- Fond parchemin de la fenêtre --------------------------------------
    fond = Image.open(os.path.join(SRC, "fond_parchemin.jpg")).convert("RGBA")
    enregistrer(redim(fond, w=512), "fond_parchemin", ".jpg")

    # --- Cadres de panneaux (fermés, pour un découpage en 9) ---------------
    # Foncé : haut = cadre_panneau_fonce, bas = cadre_barre_fonce
    haut = Image.open(os.path.join(SRC, "cadre_panneau_fonce.jpg")).convert("RGBA").crop((130, 85, 1918, 260))
    bas = Image.open(os.path.join(SRC, "cadre_barre_fonce.jpg")).convert("RGBA").crop((130, 250, 1918, 425))
    fonce = Image.new("RGBA", (haut.width, haut.height + bas.height))
    fonce.paste(haut, (0, 0))
    fonce.paste(bas, (0, haut.height))
    fonce = blanc_transparent(fonce)
    fonce = fonce.crop(fonce.getchannel("A").getbbox())
    neuf_parties(fonce, "cadre_fonce", 512)

    # Clair : le bas de cadre_panneau_clair, complété par son reflet vertical
    # (le haut fourni dans cadre_clair.png n'a pas la même échelle).
    bc = Image.open(os.path.join(SRC, "cadre_panneau_clair.jpg")).convert("RGBA")
    bc = blanc_transparent(bc)
    bbb = bc.getchannel("A").getbbox()
    bc = bc.crop((bbb[0], bbb[3] - 150, bbb[2], bbb[3]))
    clair = Image.new("RGBA", (bc.width, 300))
    clair.paste(bc.transpose(Image.FLIP_TOP_BOTTOM), (0, 0))
    clair.paste(bc, (0, 150))
    neuf_parties(clair, "cadre_clair", 512)

    ecrire_lua()


def ecrire_lua():
    existantes = {}
    ordre = []
    if os.path.exists(LUA):
        for ligne in open(LUA, encoding="utf-8"):
            m = re.match(r'\s*(\w+) = \{ w=(\d+), h=(\d+), cw=(\d+), ch=(\d+), ext="([^"]+)" \},', ligne)
            if m:
                n = m.group(1)
                existantes[n] = tuple(int(m.group(i)) for i in range(2, 6)) + (m.group(6),)
                ordre.append(n)
    for n, v in entrees.items():
        if n not in existantes:
            ordre.append(n)
        existantes[n] = v
    # supprime les entrées dont le fichier n'existe plus
    ordre = [n for n in ordre if os.path.exists(os.path.join(DST, n + existantes[n][4]))]
    out = ["-- Dimensions utiles (w,h) et du canevas (cw,ch) de chaque texture.",
           "-- Les entrées issues de Design/Images sont régénérées par tools/preparer_textures.py.",
           "local _, TG = ...", "TG.TEX = {"]
    for n in ordre:
        w, h, cw, ch, ext = existantes[n]
        out.append('  %s = { w=%d, h=%d, cw=%d, ch=%d, ext="%s" },' % (n, w, h, cw, ch, ext))
    out.append("}")
    open(LUA, "w", encoding="utf-8").write("\n".join(out) + "\n")
    print("%d textures générées, %d entrées dans Textures.lua" % (len(entrees), len(ordre)))


if __name__ == "__main__":
    main()
