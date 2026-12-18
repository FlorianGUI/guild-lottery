#!/usr/bin/env python3
"""Aperçu hors jeu de l'addon TombolaGuilde.

Exécute les fichiers Lua de l'addon (Lua 5.1 via lupa) avec des bouchons de
l'API WoW, joue un scénario complet (création, ouverture, achats, tirage,
clôture) et enregistre une image de chaque écran dans tools/apercu/sortie/.

Ce n'est pas le rendu exact du jeu (police, échelle), mais la géométrie des
cadres, les textures et les textes sont ceux calculés par l'addon.

Usage : python3 tools/apercu/apercu.py
Dépendances : lupa, Pillow
"""
import os
import re
import sys

from lupa.lua51 import LuaRuntime
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ICI = os.path.dirname(os.path.abspath(__file__))
RACINE = os.path.dirname(os.path.dirname(ICI))
ADDON = os.path.join(RACINE, "TombolaGuilde")
SORTIE = os.path.join(ICI, "sortie")
SW, SH = 1152, 864

POLICES = [
    "/usr/share/fonts/truetype/google-fonts/ofl/opensans/OpenSans[wdth,wght].ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
]
_fonts = {}


def police(size):
    size = max(6, int(round(size)))
    if size not in _fonts:
        for p in POLICES:
            if os.path.exists(p):
                _fonts[size] = ImageFont.truetype(p, size)
                break
        else:
            _fonts[size] = ImageFont.load_default()
    return _fonts[size]


# --- Texte avec |cAARRGGBB, |r et |T...|t ----------------------------------
TOKEN = re.compile(r"\|c([0-9a-fA-F]{8})|\|r|\|T([^|]*)\|t|\|n|\n|([^|\n]+|\|)")


def segments(text):
    """Découpe en (type, valeur, couleur)."""
    out, col = [], None
    for m in TOKEN.finditer(text or ""):
        if m.group(1):
            col = tuple(int(m.group(1)[i:i + 2], 16) for i in (2, 4, 6))
        elif m.group(0) == "|r":
            col = None
        elif m.group(2) is not None:
            out.append(("icon", m.group(2), col))
        elif m.group(0) in ("\n", "|n"):
            out.append(("nl", None, col))
        else:
            for w in re.split(r"( )", m.group(3)):
                if w:
                    out.append(("txt", w, col))
    return out


def icon_size(spec, size):
    parts = spec.split(":")
    h = float(parts[1]) if len(parts) > 1 and parts[1] else size
    w = float(parts[2]) if len(parts) > 2 and parts[2] else h
    if h == 0:
        h = size
    if w == 0:
        w = h
    return w, h


def layout(size, text, width, spacing=0):
    """Retourne les lignes [(items, largeur)] et la hauteur."""
    f = police(size)
    lh = size * 1.25
    lines, cur, cw = [], [], 0.0
    for kind, val, col in segments(text):
        if kind == "nl":
            lines.append((cur, cw)); cur, cw = [], 0.0
            continue
        if kind == "icon":
            w, h = icon_size(val, size)
        else:
            w = f.getlength(val)
        if width and width > 0 and cw + w > width + 0.5 and cur and val != " ":
            while cur and cur[-1][1] == " ":
                cw -= cur[-1][3]; cur.pop()
            lines.append((cur, cw)); cur, cw = [], 0.0
            if val == " ":
                continue
        cur.append((kind, val, col, w))
        cw += w
    lines.append((cur, cw))
    if not text:
        return [], 0.0, 0.0
    h = len(lines) * lh + max(0, len(lines) - 1) * spacing
    return lines, max(l[1] for l in lines), h


def measure(size, text, width, spacing=0):
    _, w, h = layout(size, text, width or 0, spacing or 0)
    return w, h


# --- Textures ----------------------------------------------------------------
_tex = {}


def charger(path):
    if path in _tex:
        return _tex[path]
    p = path.replace("\\", "/")
    m = re.search(r"AddOns/TombolaGuilde/(.*)$", p)
    img = None
    if m:
        local = os.path.join(ADDON, m.group(1))
        if os.path.exists(local):
            img = Image.open(local).convert("RGBA")
        else:
            print("texture manquante :", m.group(1))
    _tex[path] = img
    return img


def icone_inline(spec, size):
    parts = spec.split(":")
    img = charger(parts[0])
    w, h = icon_size(spec, size)
    if img is None:
        return None
    if len(parts) >= 11:
        cw, ch, l, r, t, b = (float(x) for x in parts[5:11])
        img = img.crop((int(l), int(t), int(r), int(b)))
    return img.resize((max(1, int(round(w))), max(1, int(round(h)))), Image.LANCZOS)


def dessiner(lua, chemin):
    dl = lua.eval("STUB.drawlist()")
    canvas = Image.new("RGBA", (SW, SH), (24, 22, 20, 255))
    # fond façon donjon
    d0 = ImageDraw.Draw(canvas)
    for y in range(0, SH, 48):
        d0.line([(0, y), (SW, y)], fill=(34, 32, 30, 255))
    for i in range(1, len(dl) + 1):
        e = dl[i]
        l, r, t, b = e.l, e.r, e.t, e.b
        x0, y0, x1, y1 = l, SH - t, r, SH - b
        if x1 - x0 < 0.5 or y1 - y0 < 0.5:
            continue
        layer = Image.new("RGBA", (SW, SH), (0, 0, 0, 0))
        if e.kind == "Texture":
            if e.file:
                img = charger(e.file)
                if img is None:
                    continue
                if e.tl is not None:
                    W_, H_ = img.size
                    box = (e.tl * W_, e.tt * H_, e.tr * W_, e.tb * H_)
                    img = img.crop(tuple(int(round(v)) for v in box))
                w, h = int(round(x1 - x0)), int(round(y1 - y0))
                if w < 1 or h < 1:
                    continue
                img = img.resize((w, h), Image.LANCZOS)
                if e.desat:
                    g = img.convert("LA").convert("RGBA")
                    g.putalpha(img.getchannel("A"))
                    img = g
                if (e.vr, e.vg, e.vb) != (1, 1, 1):
                    rr, gg, bb, aa = img.split()
                    rr = rr.point(lambda v, k=e.vr: v * k)
                    gg = gg.point(lambda v, k=e.vg: v * k)
                    bb = bb.point(lambda v, k=e.vb: v * k)
                    img = Image.merge("RGBA", (rr, gg, bb, aa))
                a = e.alpha * (e.va or 1)
                if a < 1:
                    img.putalpha(img.getchannel("A").point(lambda v, k=a: v * k))
                layer.alpha_composite(img, (int(round(x0)), int(round(y0))))
            elif e.cr_ is not None:
                a = int(255 * e.ca_ * e.alpha)
                ImageDraw.Draw(layer).rectangle([x0, y0, x1 - 1, y1 - 1],
                                                fill=(int(e.cr_ * 255), int(e.cg_ * 255), int(e.cb_ * 255), a))
        else:
            texte(layer, e, x0, y0, x1, y1)
        if e.cl is not None:
            mask = Image.new("L", (SW, SH), 0)
            ImageDraw.Draw(mask).rectangle([e.cl, SH - e.ct, e.cr, SH - e.cb], fill=255)
            layer.putalpha(Image.composite(layer.getchannel("A"), Image.new("L", (SW, SH), 0), mask))
        canvas.alpha_composite(layer)
    canvas.convert("RGB").save(chemin, quality=92)


def texte(layer, e, x0, y0, x1, y1):
    size = e.size
    lines, _, h = layout(size, e.text, e.wrapw or 0, e.spacing)
    if not lines:
        return
    f = police(size)
    lh = size * 1.25
    jv = e.jv or "MIDDLE"
    if jv == "TOP":
        y = y0
    elif jv == "BOTTOM":
        y = y1 - h
    else:
        y = (y0 + y1) / 2 - h / 2
    base = (int(e.r_ * 255), int(e.g_ * 255), int(e.b_ * 255), int(255 * e.alpha))
    d = ImageDraw.Draw(layer)
    for items, lw in lines:
        jh = e.jh or "CENTER"
        if jh == "LEFT":
            x = x0
        elif jh == "RIGHT":
            x = x1 - lw
        else:
            x = (x0 + x1) / 2 - lw / 2
        for kind, val, col, w in items:
            if kind == "icon":
                ic = icone_inline(val, size)
                if ic is not None:
                    layer.alpha_composite(ic, (int(x), int(y + (lh - ic.height) / 2)))
            else:
                c = col + (base[3],) if col else base
                if e.shadow:
                    d.text((x + 1, y + 1 + size * 0.05), val, font=f, fill=(0, 0, 0, int(200 * e.alpha)))
                d.text((x, y + size * 0.05), val, font=f, fill=c)
            x += w
        y += lh + e.spacing


# --- Scénario ----------------------------------------------------------------
def main():
    os.makedirs(SORTIE, exist_ok=True)
    lua = LuaRuntime(unpack_returned_tuples=True)
    g = lua.globals()
    g.MEASURE = lambda size, text, width, spacing=0: measure(size, text, width, spacing)
    lua.execute(open(os.path.join(ICI, "wow_stub.lua"), encoding="utf-8").read())
    ns = lua.table()
    toc = open(os.path.join(ADDON, "TombolaGuilde.toc"), encoding="utf-8").read()
    for ligne in toc.splitlines():
        ligne = ligne.strip()
        if ligne.endswith(".lua"):
            src = open(os.path.join(ADDON, ligne), encoding="utf-8").read()
            fn = lua.execute("return function(src, name) return assert(loadstring(src, '@' .. name)) end")(src, ligne)
            fn("TombolaGuilde", ns)
    lua.execute("""
      STUB.fire('ADDON_LOADED', 'TombolaGuilde')
      STUB.fire('PLAYER_LOGIN')
      STUB.runTimers()
    """)
    TG = g.TombolaGuilde
    run = lua.execute

    def shot(nom):
        run("TombolaGuilde.UI.Refresh(); STUB.runTimers()")
        dessiner(lua, os.path.join(SORTIE, nom + ".jpg"))
        print("écran :", nom)

    # 1. Participant sans tombola, puis organisateur : formulaire de création
    run("TombolaGuilde.UI.Show()")
    shot("01-tombola-vide")
    run("TombolaGuilde.UI.SetView('admin')")
    shot("02-administrer-creer")

    # 2. Création et ouverture
    run("""
      local v = STUB.adminView
      local TG = TombolaGuilde
      assert(TG:CreateTombola("Grande Tombola d'Hiver", "1", "3", "Tirage au sort ce vendredi à 21h00 sur Discord.\\nBonne chance à tous !"))
      assert(TG:OpenTombola())
      for _, p in ipairs({ {"Vaelen",1}, {"Kromgar",2}, {"Sylva",3}, {"Grommash",2} }) do TG:AddPending(p[1], p[2]) end
      TG:ValidatePending("Sylva", 1); TG:ValidatePending("Grommash", 2)
      TG:Touch(TG:Current())
    """)
    shot("03-administrer-ouvert")

    # 3. Vue d'un membre (rang 3) avec un ticket validé et un demandé
    run("""
      local TG = TombolaGuilde
      local t = TG:Current()
      t.tickets["Membre"] = { v = 1, p = 1 }
      STUB.player = "Membre"; TG.me = "Membre"; STUB.rank = 3
      TG.mailOpen = true
      TG.UI.SetView('participant')
    """)
    shot("04-tombola-membre")
    run("TombolaGuilde.UI.SetView('history')")
    shot("05-historique-membre")
    run("""
      local TG = TombolaGuilde
      STUB.player = "Organisateur"; TG.me = "Organisateur"; STUB.rank = 0
      TG.mailOpen = false
      TG.UI.SetView('participant')
    """)
    shot("06-tombola-organisateur")

    # 4. Fermeture, tirage, clôture
    run("""
      local TG = TombolaGuilde
      local t = TG:Current()
      t.tickets["Membre"] = nil
      for _, n in ipairs({ "Jaina", "Uther", "Sylvanas", "Anduin", "Thrall" }) do TG:AddPending(n, n == "Sylvanas" and 2 or 1) end
      for n, tk in pairs(t.tickets) do if n ~= "Kromgar" then TG:ValidatePending(n) end end
      TG.UI.SetView('admin')
      TG.UI.StepAction('close'); STUB.acceptPopup()
    """)
    shot("07-administrer-tirage")
    run("""
      local TG = TombolaGuilde
      math.randomseed(14)
      TG.UI.StepAction('draw'); STUB.acceptPopup()
    """)
    shot("08-administrer-cloturer")
    run("""
      local TG = TombolaGuilde
      local t = TG:Current()
      TG.UI.StepAction('finish')
      assert(STUB.popup == nil, 'la clôture ne doit pas être proposée sans confirmations')
      t.gainSent = true; t.depositDone = true
      TG.UI.StepAction('finish'); STUB.acceptPopup()
      assert(TG:Current() == nil, 'tombola archivée')
      -- historique fictif pour l'écran
      local D = TG:Data()
      table.insert(D.history, { name = "Festival des Brasseurs", winner = "Grommash", gain = 185000, pot = 370000, status = "Clôturée", at = 0 })
      table.insert(D.history, { name = "Tournoi d'Été", winner = "Jaina", gain = 450000, pot = 900000, status = "Clôturée", at = 0 })
      TG.UI.SetView('history')
    """)
    shot("09-historique")

    # 5. Mode test (bannière et outils)
    run("""
      local TG = TombolaGuilde
      TG:SetTestMode(true)
      assert(TG:CreateTombola("Tombola de test", "2", "5", ""))
      TG:OpenTombola(); TG:TestFill(); TG:TestLate()
      TG.UI.SetView('admin')
    """)
    shot("10-mode-test")

    if lua.eval("next(STUB.warnings)") is not None:
        print("Avertissements :", list(lua.eval("STUB.warnings").keys()))


if __name__ == "__main__":
    sys.exit(main())
