local ADDON, TG = ...
local UI = TG.UI
local floor = math.floor

---------------------------------------------------------------------------
-- Couleurs et polices (reprises des maquettes)
---------------------------------------------------------------------------
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local C = {
  gold = { 0.98, 0.76, 0.33 },     -- libellés sur fond sombre
  white = { 0.97, 0.94, 0.87 },    -- valeurs sur fond sombre
  ink = { 0.16, 0.10, 0.04 },      -- texte sur parchemin
  inkSoft = { 0.40, 0.30, 0.17 },  -- texte secondaire sur parchemin
  green = { 0.17, 0.48, 0.13 },    -- validé, sur parchemin
  greenLight = { 0.42, 0.86, 0.32 },
  red = { 0.62, 0.10, 0.05 },      -- avertissement, sur parchemin
  redLight = { 1, 0.45, 0.32 },    -- avertissement, sur fond sombre
  olive = { 0.55, 0.43, 0.08 },    -- nom du gagnant
  grey = { 0.62, 0.62, 0.62 },
}

local function Hex(c)
  return string.format("|cff%02x%02x%02x", floor(c[1] * 255), floor(c[2] * 255), floor(c[3] * 255))
end

-- Texte : taille en pixels, couleur, ombre (pour le texte clair sur fond sombre)
local function FS(parent, text, size, color, shadow)
  local f = parent:CreateFontString(nil, "OVERLAY")
  f:SetFont(FONT, size or 13, "")
  f:SetText(text or "")
  f:SetJustifyH("LEFT")
  local c = color or C.white
  f:SetTextColor(c[1], c[2], c[3])
  if shadow then
    f:SetShadowColor(0, 0, 0, 0.9)
    f:SetShadowOffset(1, -1)
  else
    f:SetShadowOffset(0, 0)
  end
  return f
end
UI.FS = FS

---------------------------------------------------------------------------
-- Cadres (découpage en 9 parties de cadre_fonce / cadre_clair)
---------------------------------------------------------------------------
local SLICE = 14   -- taille du coin dans la texture (pixels)

local function NineSlice(f, name, corner, layer)
  local d = TG.TEX[name]
  local cs = corner or 12
  local w, h = d and d.w or 64, d and d.h or 64
  local xs = { { 0, SLICE }, { SLICE, w - SLICE }, { w - SLICE, w } }
  local ys = { { 0, SLICE }, { SLICE, h - SLICE }, { h - SLICE, h } }
  local t = {}
  for i = 1, 3 do
    t[i] = {}
    for j = 1, 3 do
      local tex = f:CreateTexture(nil, layer or "BACKGROUND")
      TG.SetTexPart(tex, name, xs[i][1], xs[i][2], ys[j][1], ys[j][2])
      t[i][j] = tex
    end
  end
  -- coins
  t[1][1]:SetPoint("TOPLEFT"); t[1][1]:SetSize(cs, cs)
  t[3][1]:SetPoint("TOPRIGHT"); t[3][1]:SetSize(cs, cs)
  t[1][3]:SetPoint("BOTTOMLEFT"); t[1][3]:SetSize(cs, cs)
  t[3][3]:SetPoint("BOTTOMRIGHT"); t[3][3]:SetSize(cs, cs)
  -- bords
  t[2][1]:SetPoint("TOPLEFT", t[1][1], "TOPRIGHT"); t[2][1]:SetPoint("BOTTOMRIGHT", t[3][1], "BOTTOMLEFT")
  t[2][3]:SetPoint("TOPLEFT", t[1][3], "TOPRIGHT"); t[2][3]:SetPoint("BOTTOMRIGHT", t[3][3], "BOTTOMLEFT")
  t[1][2]:SetPoint("TOPLEFT", t[1][1], "BOTTOMLEFT"); t[1][2]:SetPoint("BOTTOMRIGHT", t[1][3], "TOPRIGHT")
  t[3][2]:SetPoint("TOPLEFT", t[3][1], "BOTTOMLEFT"); t[3][2]:SetPoint("BOTTOMRIGHT", t[3][3], "TOPRIGHT")
  -- centre
  t[2][2]:SetPoint("TOPLEFT", t[1][1], "BOTTOMRIGHT"); t[2][2]:SetPoint("BOTTOMRIGHT", t[3][3], "TOPLEFT")
  f.slices = t
  return t
end

-- Panneau : "fonce" (configuration) ou "clair" (parchemin)
local function Panel(parent, w, h, kind)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(w, h)
  NineSlice(p, kind == "clair" and "cadre_clair" or "cadre_fonce", 12)
  return p
end

-- Fine bordure de couleur
local function Border(f, r, g, b, a, layer, size)
  size = size or 1
  local lines = {}
  local function line(p1, p2, w, h)
    local t = f:CreateTexture(nil, layer or "BORDER")
    t:SetColorTexture(r, g, b, a or 1)
    t:SetPoint(p1); t:SetPoint(p2)
    if w then t:SetWidth(w) end
    if h then t:SetHeight(h) end
    lines[#lines + 1] = t
  end
  line("TOPLEFT", "TOPRIGHT", nil, size)
  line("BOTTOMLEFT", "BOTTOMRIGHT", nil, size)
  line("TOPLEFT", "BOTTOMLEFT", size, nil)
  line("TOPRIGHT", "BOTTOMRIGHT", size, nil)
  return lines
end

local function Separator(parent, y, x0, x1)
  local s = parent:CreateTexture(nil, "ARTWORK")
  s:SetPoint("TOPLEFT", x0 or 12, y)
  s:SetPoint("TOPRIGHT", x1 or -12, y)
  s:SetHeight(8)
  TG.SetTex(s, "separateur")
  s:SetAlpha(0.85)
  return s
end

---------------------------------------------------------------------------
-- Boutons
---------------------------------------------------------------------------
-- Boutons en trois morceaux. « marge » : débord de la lueur, de la coche et du
-- cadenas autour du corps du bouton, en fraction de sa hauteur.
local ETAPE_MARGE = { l = 82 / 474, r = 77 / 474, t = 77 / 474, b = 109 / 474 }
local THREE = {
  etape_active = { tex = "etape_active", marge = ETAPE_MARGE, txt = C.white },
  etape_validee = { tex = "etape_validee", marge = ETAPE_MARGE, txt = C.white },
  etape_inactive = { tex = "etape_inactive", marge = ETAPE_MARGE, txt = C.gold },
  etape_verrouillee = { tex = "etape_verrouillee", marge = ETAPE_MARGE, txt = { 0.58, 0.58, 0.56 } },
  orne = { tex = "bouton_orne", txt = C.gold },
}
local SINGLE = {
  valider = { tex = "bouton_valider", txt = C.gold },
  onglet_actif = { tex = "onglet_actif", txt = C.white },
  onglet_inactif = { tex = "onglet_inactif", txt = C.gold },
}

function UI.Button(parent, w, h, kind, text, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.text = FS(b, text or "", size or 13, C.gold, true)
  b.text:SetPoint("CENTER", 0, 0)
  b.text:SetJustifyH("CENTER")
  b.pieces = {}
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetPoint("TOPLEFT", 3, -3)
  b.hl:SetPoint("BOTTOMRIGHT", -3, 3)
  b.hl:SetColorTexture(1, 0.9, 0.6, 0.10)

  local function piece(i)
    if not b.pieces[i] then b.pieces[i] = b:CreateTexture(nil, "BACKGROUND") end
    local t = b.pieces[i]
    t:ClearAllPoints(); t:Show()
    return t
  end

  function b:SetKind(k)
    self.kind = k
    for _, t in ipairs(self.pieces) do t:Hide() end
    local th, sg = THREE[k], SINGLE[k]
    self.kindDef = th or sg
    if th then
      local H = self:GetHeight()
      local m = th.marge or { l = 0, r = 0, t = 0, b = 0 }
      local ml, mr, mt, mb = m.l * H, m.r * H, m.t * H, m.b * H
      local full = H + mt + mb
      local L, M, R = piece(1), piece(2), piece(3)
      TG.SetTex(L, th.tex .. "_gauche"); TG.SetTex(M, th.tex .. "_milieu"); TG.SetTex(R, th.tex .. "_droite")
      local dl, dr = TG.TEX[th.tex .. "_gauche"], TG.TEX[th.tex .. "_droite"]
      L:SetPoint("TOPLEFT", -ml, mt); L:SetPoint("BOTTOMLEFT", -ml, -mb)
      L:SetWidth(dl and (dl.w * full / dl.h) or 12)
      R:SetPoint("TOPRIGHT", mr, mt); R:SetPoint("BOTTOMRIGHT", mr, -mb)
      R:SetWidth(dr and (dr.w * full / dr.h) or 12)
      M:SetPoint("TOPLEFT", L, "TOPRIGHT"); M:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT")
    elseif sg then
      local t = piece(1)
      TG.SetTex(t, sg.tex)
      t:SetAllPoints()
    end
    self:SetActive(self.active ~= false)
  end

  function b:SetLabel(txt) self.text:SetText(txt) end

  -- Icône à gauche du libellé (l'ensemble reste centré)
  function b:SetIcon(name, size2)
    if not self.icon then
      self.icon = self:CreateTexture(nil, "ARTWORK")
    end
    local d = TG.TEX[name]
    local ih = size2 or 18
    self.icon:SetSize(d and (d.w * ih / d.h) or ih, ih)
    TG.SetTex(self.icon, name)
    self.icon:ClearAllPoints()
    self.icon:SetPoint("RIGHT", self.text, "LEFT", -8, 0)
    self.text:ClearAllPoints()
    self.text:SetPoint("CENTER", (self.icon:GetWidth() + 8) / 2, 0)
  end

  function b:SetActive(on)
    self.active = on and true or false
    if on then self:Enable() else self:Disable() end
    for _, t in ipairs(self.pieces) do
      if t.SetDesaturated then t:SetDesaturated(not on) end
      local v = on and 1 or 0.55
      t:SetVertexColor(v, v, v)
    end
    if self.icon then
      if self.icon.SetDesaturated then self.icon:SetDesaturated(not on) end
      self.icon:SetAlpha(on and 1 or 0.6)
    end
    local c = (self.kindDef and self.kindDef.txt) or C.gold
    -- les étapes gardent leur couleur : leur état est porté par la texture
    if not on and not (self.kind or ""):find("^etape") then c = C.grey end
    self.text:SetTextColor(c[1], c[2], c[3])
  end

  function b:SetTip(tip)
    self.tip = tip
  end
  b:SetScript("OnEnter", function(s)
    if s.tip and s.tip ~= "" then
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(s.tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetMotionScriptsWhileDisabled(true)

  b:SetKind(kind)
  return b
end

-- Zone de saisie sombre, avec texte indicatif
local function Edit(parent, w, h, multi, placeholder)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, h)
  e:SetAutoFocus(false)
  e:SetFont(FONT, 13, "")
  e:SetTextColor(C.white[1], C.white[2], C.white[3])
  e:SetTextInsets(6, 6, 3, 3)
  local bg = e:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.02, 0.01, 0.82)
  Border(e, 0.42, 0.33, 0.18, 0.9)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  if multi then
    e:SetMultiLine(true)
    e:SetMaxLetters(250)
    e:SetTextInsets(6, 6, 6, 6)
  else
    e:SetScript("OnEnterPressed", e.ClearFocus)
  end
  if placeholder then
    e.ph = FS(e, placeholder, 13, { 0.55, 0.52, 0.46 })
    e.ph:SetPoint("TOPLEFT", 6, multi and -6 or -5)
    local function upd() e.ph:SetShown(e:GetText() == "" and not e:HasFocus()) end
    e:SetScript("OnTextChanged", upd)
    e:SetScript("OnEditFocusGained", upd)
    e:SetScript("OnEditFocusLost", upd)
    e.UpdatePlaceholder = upd
  end
  return e
end

local function Scroll(parent, w, h)
  local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  sf:SetSize(w, h)
  local c = CreateFrame("Frame", nil, sf)
  c:SetSize(w, 10)
  sf:SetScrollChild(c)
  return sf, c
end

local function CheckBox(parent, text, color)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c.label = FS(c, text, 12, color or C.ink)
  c.label:SetPoint("LEFT", c, "RIGHT", 1, 0)
  return c
end

-- Rangée d'icônes de tickets : validés (doré), demandés (argenté), vides (brun)
local function TicketIcons(parent, count, size, gap)
  local t = {}
  for i = 1, count do
    local ic = parent:CreateTexture(nil, "ARTWORK")
    ic:SetSize(size, size)
    t[i] = ic
  end
  function t.Set(_, anchor, x, y, valid, pend, max)
    for i = 1, count do
      local ic = t[i]
      if i <= max then
        ic:ClearAllPoints()
        ic:SetPoint("LEFT", anchor, "RIGHT", x + (i - 1) * (size + gap), y or 0)
        if i <= valid then TG.SetTex(ic, "ticket_valide"); ic:SetAlpha(1)
        elseif i <= valid + pend then TG.SetTex(ic, "ticket_demande"); ic:SetAlpha(1)
        else TG.SetTex(ic, "ticket_vide"); ic:SetAlpha(0.75) end
        ic:Show()
      else
        ic:Hide()
      end
    end
  end
  return t
end

StaticPopupDialogs["TOMBOLA_CONFIRM"] = {
  text = "%s", button1 = YES, button2 = NO,
  OnAccept = function(self, data) if type(data) == "function" then data() end end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
function UI.Confirm(text, fn)
  StaticPopup_Show("TOMBOLA_CONFIRM", text, nil, fn)
end

local STATE_LABEL = { created = "Créée", open = "Ouvert", closed = "Fermé", drawn = "Tirage effectué", cancelled = "Annulée" }
local STATE_DETAIL = {
  created = "Créée - Prête à ouvrir",
  open = "Ouvert - Achats en cours",
  closed = "Fermé - Prêt pour le tirage",
  drawn = "Tirage effectué - Prêt à clôturer",
  cancelled = "Annulée - Remboursements en cours",
}

local function LegendText(size)
  return "Légende : " .. TG.Icon("ticket_demande", size) .. " Demandé    " .. TG.Icon("ticket_valide", size) .. " Validé"
end

---------------------------------------------------------------------------
-- Fenêtre principale
---------------------------------------------------------------------------
local W, H = 630, 665
local frame, content
local views = {}
local tabs = {}
local active = "participant"

local function BuildFrame()
  frame = CreateFrame("Frame", "TombolaGuildeFrame", UIParent)
  frame:SetSize(W, H)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("DIALOG")
  frame:SetToplevel(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:SetClampedToScreen(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:Hide()
  tinsert(UISpecialFrames, "TombolaGuildeFrame")

  -- cadre métallique sombre
  local back = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
  back:SetPoint("TOPLEFT", 2, -24); back:SetPoint("BOTTOMRIGHT", -2, 2)
  back:SetColorTexture(0.09, 0.08, 0.07, 1)
  Border(frame, 0.30, 0.28, 0.25, 1, "BACKGROUND", 2)

  -- parchemin (avec ses ornements d'angle)
  local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
  bg:SetPoint("TOPLEFT", 12, -32); bg:SetPoint("BOTTOMRIGHT", -12, 12)
  TG.SetTex(bg, "fond_parchemin")

  local top = frame:CreateTexture(nil, "ARTWORK")
  top:SetPoint("TOPLEFT", 44, 0); top:SetPoint("TOPRIGHT", -30, 0); top:SetHeight(28)
  TG.SetTex(top, "cadre_barre_titre")
  local left = frame:CreateTexture(nil, "ARTWORK")
  left:SetPoint("TOPLEFT", 0, -26); left:SetPoint("BOTTOMLEFT", 0, 4); left:SetWidth(13)
  TG.SetTex(left, "cadre_bord_gauche")
  local right = frame:CreateTexture(nil, "ARTWORK")
  right:SetPoint("TOPRIGHT", 0, -26); right:SetPoint("BOTTOMRIGHT", 0, 4); right:SetWidth(13)
  TG.SetTex(right, "cadre_bord_droit")
  local bot = frame:CreateTexture(nil, "ARTWORK")
  bot:SetPoint("BOTTOMLEFT", 10, 0); bot:SetPoint("BOTTOMRIGHT", -10, 0); bot:SetHeight(12)
  TG.SetTex(bot, "cadre_bord_bas")

  -- titre, fermeture et médaillon
  frame.title = FS(frame, "Tombola de Guilde v" .. TG.VERSION, 14, C.gold, true)
  frame.title:SetPoint("TOP", 10, -7)
  frame.title:SetJustifyH("CENTER")
  frame.testBadge = FS(frame, "MODE TEST", 13, { 1, 0.3, 0.25 }, true)
  frame.testBadge:SetPoint("TOPRIGHT", -44, -7)
  frame.testBadge:Hide()

  local close = CreateFrame("Button", nil, frame)
  close:SetSize(32, 27)
  close:SetPoint("TOPRIGHT", 2, 0)
  local ct = close:CreateTexture(nil, "ARTWORK"); ct:SetAllPoints(); TG.SetTex(ct, "bouton_fermer")
  local ch = close:CreateTexture(nil, "HIGHLIGHT"); ch:SetAllPoints(); ch:SetColorTexture(1, 1, 1, 0.15)
  close:SetScript("OnClick", function() frame:Hide() end)

  local med = CreateFrame("Frame", nil, frame)
  med:SetSize(90, 90)
  med:SetPoint("TOPLEFT", -14, 26)
  med:SetFrameLevel(frame:GetFrameLevel() + 20)
  local mt = med:CreateTexture(nil, "ARTWORK"); mt:SetAllPoints(); TG.SetTex(mt, "medaillon_minimap")

  -- bannière de titre
  local ban = CreateFrame("Frame", nil, frame)
  ban:SetSize(536, 66)
  ban:SetPoint("TOP", 0, -58)
  local bl = ban:CreateTexture(nil, "ARTWORK"); TG.SetTex(bl, "banniere_gauche")
  local dl = TG.TEX.banniere_gauche
  bl:SetPoint("TOPLEFT"); bl:SetPoint("BOTTOMLEFT"); bl:SetWidth(dl and dl.w * 66 / dl.h or 100)
  local br = ban:CreateTexture(nil, "ARTWORK"); TG.SetTex(br, "banniere_droite")
  local dr = TG.TEX.banniere_droite
  br:SetPoint("TOPRIGHT"); br:SetPoint("BOTTOMRIGHT"); br:SetWidth(dr and dr.w * 66 / dr.h or 100)
  local bm = ban:CreateTexture(nil, "ARTWORK"); TG.SetTex(bm, "banniere_milieu")
  bm:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bm:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
  frame.banner = FS(ban, "", 21, C.ink)
  frame.banner:SetPoint("CENTER", 0, 3)
  frame.banner:SetJustifyH("CENTER")

  -- zone commune aux vues (x 43 à 585, sous la bannière)
  content = CreateFrame("Frame", nil, frame)
  content:SetPoint("TOPLEFT", 44, -150)
  content:SetPoint("BOTTOMRIGHT", -44, 40)

  -- message d'état sous la fenêtre, à droite des onglets (boîte aux lettres, etc.)
  frame.footer = FS(frame, "", 12, C.redLight, true)
  frame.footer:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -8, -6)
  frame.footer:SetWidth(280)
  frame.footer:SetJustifyH("RIGHT")

  -- onglets sous la fenêtre
  local defs = { { "participant", "Tombola" }, { "admin", "Administrer" }, { "history", "Historique" } }
  for _, d in ipairs(defs) do
    local tb = UI.Button(frame, 100, 34, "onglet_inactif", d[2], 13)
    tb.key = d[1]
    tb:SetScript("OnClick", function() UI.SetView(d[1]) end)
    tabs[d[1]] = tb
  end

  -- date de la dernière synchronisation
  frame.sync = FS(frame, "", 11, { 0.75, 0.7, 0.58 }, true)
  frame.sync:SetPoint("TOPRIGHT", frame.footer, "BOTTOMRIGHT", 0, -3)
  frame.sync:SetJustifyH("RIGHT")

  -- panneau du mode test
  local tp = Panel(frame, 196, 228, "fonce")
  tp:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6, -40)
  frame.testPanel = tp
  FS(tp, "Outils du mode test", 14, C.gold, true):SetPoint("TOPLEFT", 14, -14)
  local acts = {
    { "Membre fictif : achat", function() TG:TestBuy() end },
    { "Remplir (8 joueurs)", function() TG:TestFill() end },
    { "Courriers reçus : valider", function() TG:TestArrive() end },
    { "Courrier tardif", function() TG:TestLate() end },
    { "Quitter le mode test", function() TG:SetTestMode(false) end },
  }
  for i, a in ipairs(acts) do
    local bt = UI.Button(tp, 170, 28, "valider", a[1], 12)
    bt:SetPoint("TOPLEFT", 13, -8 - i * 36)
    bt:SetScript("OnClick", a[2])
  end
  tp:Hide()
end

---------------------------------------------------------------------------
-- Vue « Tombola » (participant)
---------------------------------------------------------------------------
local function BuildParticipant(parent)
  local v = CreateFrame("Frame", nil, parent)
  v:SetAllPoints()
  v.empty = FS(v, "Aucune tombola en cours.\nRevenez plus tard !", 18, C.white, true)
  v.empty:SetPoint("CENTER", 0, 30)
  v.empty:SetJustifyH("CENTER")

  local c = CreateFrame("Frame", nil, v)
  c:SetAllPoints()
  v.c = c

  local LX, VX = 8, 226
  local function row(label, y)
    local l = FS(c, label, 17, C.gold, true)
    l:SetPoint("LEFT", c, "TOPLEFT", LX, y)
    local val = FS(c, "", 17, C.white, true)
    val:SetPoint("LEFT", c, "TOPLEFT", VX, y)
    return val, l
  end
  v.name = row("Nom de la tombola :", -8)
  v.price = row("Prix du ticket :", -47)
  v.max = row("Tickets achetables :", -86)
  v.mine, v.mineLabel = row("Mes tickets achetés :", -125)
  v.icons = TicketIcons(c, 5, 30, 4)
  v.mineDetail = FS(c, "", 12, { 0.85, 0.8, 0.68 }, true)

  v.legend = FS(c, LegendText(16), 14, { 0.88, 0.84, 0.74 }, true)
  v.legend:SetPoint("LEFT", c, "TOPLEFT", LX, -164)

  local pot = FS(c, "Cagnotte actuelle :", 17, C.gold, true)
  pot:SetPoint("LEFT", c, "TOPLEFT", LX, -214)
  local pf = CreateFrame("Frame", nil, c)
  pf:SetSize(104, 46)
  pf:SetPoint("LEFT", c, "TOPLEFT", VX - 16, -214)
  local pt = pf:CreateTexture(nil, "BACKGROUND"); pt:SetAllPoints(); TG.SetTex(pt, "cagnotte_cadre")
  v.pot = FS(pf, "", 17, C.white, true)
  v.pot:SetPoint("CENTER", 0, 0)
  v.pot:SetJustifyH("CENTER")

  local dp = Panel(c, 542, 156, "clair")
  dp:SetPoint("TOPLEFT", 0, -252)
  FS(dp, "Description :", 16, C.ink):SetPoint("TOPLEFT", 22, -18)
  v.desc = FS(dp, "", 14, C.ink)
  v.desc:SetPoint("TOPLEFT", 22, -42)
  v.desc:SetWidth(498)
  v.desc:SetHeight(100)
  v.desc:SetJustifyV("TOP")
  v.desc:SetWordWrap(true)

  v.buy = UI.Button(c, 304, 46, "orne", "Acheter un ticket", 18)
  v.buy:SetIcon("icone_courrier", 18)
  v.buy:SetPoint("TOP", c, "TOP", 0, -428)
  v.buy:SetScript("OnClick", function() TG:BuyTicket() end)

  function v:Update()
    local t = TG:Current()
    self.empty:SetShown(t == nil)
    self.c:SetShown(t ~= nil)
    if not t then return "" end
    local me = TG:Me()
    local valid, pend = TG:MyTickets(t, me)
    self.name:SetText(t.name)
    self.price:SetText(TG:Money(t.price, 17))
    self.max:SetText(t.max .. " max")
    self.mine:SetText((valid + pend) .. " / " .. t.max)
    local showIcons = t.max <= 5
    if showIcons then
      self.icons:Set(self.mine, 12, 0, valid, pend, t.max)
    else
      self.icons:Set(self.mine, 12, 0, 0, 0, 0)
    end
    self.mineDetail:ClearAllPoints()
    if showIcons then
      self.mineDetail:SetPoint("LEFT", self.mine, "RIGHT", 18 + t.max * 34, 0)
    else
      self.mineDetail:SetPoint("LEFT", self.mine, "RIGHT", 12, 0)
    end
    -- affichage demandé par la spécification : « 1 validé, 1 en attente »
    self.mineDetail:SetText(string.format("(%d validé%s, %d en attente)", valid, valid > 1 and "s" or "", pend))
    self.pot:SetText(TG:Money(TG:Pot(t), 17))
    self.desc:SetText(t.desc ~= "" and t.desc or "Aucune description.")

    local ok, msg = true, ""
    if t.state == "created" then ok, msg = false, "La tombola n'est pas encore ouverte."
    elseif t.state ~= "open" then ok, msg = false, "Les achats sont fermés."
    elseif me == t.creator then ok, msg = false, "Le créateur ne peut pas participer."
    elseif valid + pend >= t.max then ok, msg = false, "Vous avez atteint la limite de tickets."
    elseif not TG:HasMailbox() then ok, msg = false, TG.NO_MAILBOX
    end
    self.buy:SetActive(ok)
    self.buy:SetTip(ok and "L'addon pré-remplit le courrier : vérifiez-le puis cliquez sur « Envoyer »." or msg)
    return msg
  end
  return v
end

---------------------------------------------------------------------------
-- Vue « Administrer »
---------------------------------------------------------------------------
-- Barre d'étapes : { libellé, état de la texture, action }
local function StepModel(t)
  local function L(label) return { label, "etape_verrouillee" } end
  local function V(label) return { label, "etape_validee" } end
  if not t then
    return { { "Créer", "etape_active", "create" }, { "Ouvrir", "etape_inactive" }, L("Fermer"), L("Tirage au sort"), L("Clôturer") }
  elseif t.state == "created" then
    return { V("Créer"), { "Ouvrir", "etape_inactive", "open" }, L("Fermer"), L("Tirage au sort"), L("Clôturer") }
  elseif t.state == "open" then
    return { V("Créer"), { "Ouvert", "etape_active" }, { "Fermer", "etape_inactive", "close" }, L("Tirage au sort"), L("Clôturer") }
  elseif t.state == "closed" then
    return { V("Créer"), V("Ouvert"), V("Fermer"), { "Tirage au sort", "etape_active", "draw" }, L("Clôturer") }
  elseif t.state == "drawn" then
    return { V("Créer"), V("Ouvert"), V("Fermer"), V("Tirage au sort"), { "Clôturer", "etape_inactive", "finish" } }
  end
  return { L("Créer"), L("Ouvrir"), L("Fermer"), L("Tirage au sort"), L("Clôturer") }
end

local STEP_TIPS = {
  create = "Enregistrer la tombola avec les informations saisies.",
  open = "Ouvrir la tombola : les membres peuvent acheter des tickets.",
  close = "Fermer la tombola : plus aucun achat ne sera possible.",
  draw = "Tirer au sort un ticket validé.",
  finish = "Clôturer la tombola et l'archiver.",
}

local function BuildAdmin(parent)
  local v = CreateFrame("Frame", nil, parent)
  v:SetAllPoints()
  v.tab = "tickets"

  v.stateText = FS(v, "", 14, C.gold, true)
  v.stateText:SetPoint("BOTTOM", v, "TOP", 0, 4)
  v.stateText:SetJustifyH("CENTER")

  -- barre d'étapes (positions reprises des maquettes)
  local STEPS = { { 3, 78 }, { 107, 80 }, { 212, 80 }, { 318, 116 }, { 460, 80 } }
  v.steps = {}
  for i, s in ipairs(STEPS) do
    local b = UI.Button(v, s[2], 34, "etape_verrouillee", "", 14)
    b:SetPoint("TOPLEFT", s[1], -12)
    b:SetScript("OnClick", function(self2) if self2.action then UI.StepAction(self2.action) end end)
    v.steps[i] = b
    if i < 5 then
      local ar = v:CreateTexture(nil, "ARTWORK")
      ar:SetSize(12, 14)
      ar:SetPoint("LEFT", v, "TOPLEFT", s[1] + s[2] + (STEPS[i + 1][1] - s[1] - s[2] - 12) / 2, -29)
      TG.SetTex(ar, "fleche_etape")
    end
  end

  -------------------------------------------------- formulaire (création)
  local form = CreateFrame("Frame", nil, v)
  form:SetAllPoints()
  v.form = form
  local fp = Panel(form, 542, 222, "fonce")
  fp:SetPoint("TOPLEFT", 0, -70)
  local function lbl(txt, x, y) local l = FS(fp, txt, 14, C.gold, true); l:SetPoint("TOPLEFT", x, y) end
  lbl("Nom :", 18, -24)
  v.fName = Edit(fp, 398, 22, false, "[Saisir le nom de la tombola...]")
  v.fName:SetPoint("TOPLEFT", 124, -20); v.fName:SetMaxLetters(40)
  lbl("Prix du ticket :", 18, -56)
  v.fPrice = Edit(fp, 60, 22); v.fPrice:SetPoint("TOPLEFT", 124, -52)
  v.fPrice:SetNumeric(true); v.fPrice:SetMaxLetters(6); v.fPrice:SetText("1")
  local coin = fp:CreateTexture(nil, "ARTWORK"); coin:SetSize(16, 16); coin:SetPoint("TOPLEFT", 191, -55)
  TG.SetTex(coin, "piece_or")
  lbl("Tickets max :", 270, -56)
  v.fMax = Edit(fp, 60, 22); v.fMax:SetPoint("TOPLEFT", 368, -52)
  v.fMax:SetNumeric(true); v.fMax:SetMaxLetters(2); v.fMax:SetText("3")
  lbl("Description :", 18, -88)
  v.fDesc = Edit(fp, 398, 122, true, "[Description, date et heure du tirage, règles...]")
  v.fDesc:SetPoint("TOPLEFT", 124, -84)

  local gp = Panel(form, 542, 167, "clair")
  gp:SetPoint("TOPLEFT", 0, -307)
  FS(gp, "Gestion des tickets", 16, C.ink):SetPoint("TOPLEFT", 18, -16)
  local gt = FS(gp, "La gestion des tickets sera disponible après l'ouverture de la tombola.\nAucun ticket acheté pour le moment.", 13, C.inkSoft)
  gt:SetPoint("TOP", 0, -46); gt:SetWidth(500); gt:SetJustifyH("CENTER")
  local gi = gp:CreateTexture(nil, "ARTWORK"); gi:SetSize(26, 26); gi:SetPoint("TOP", 0, -88)
  TG.SetTex(gi, "ticket_vide")
  Separator(gp, -98, 140, -310)
  Separator(gp, -98, 310, -140)
  Separator(gp, -124, 18, -18)
  FS(gp, LegendText(15), 12, C.ink):SetPoint("BOTTOMLEFT", 18, 16)
  v.formHint = FS(gp, "Remplissez le formulaire puis cliquez sur « Créer ».", 12, C.inkSoft)
  v.formHint:SetPoint("BOTTOMRIGHT", -18, 18); v.formHint:SetJustifyH("RIGHT")

  -------------------------------------------------- gestion (créée / ouverte / annulée)
  local manage = CreateFrame("Frame", nil, v)
  manage:SetAllPoints()
  v.manage = manage
  local cp = Panel(manage, 542, 168, "fonce")
  cp:SetPoint("TOPLEFT", 0, -72)
  FS(cp, "Configuration de la Tombola", 16, C.gold, true):SetPoint("TOPLEFT", 18, -16)
  local function cfg(label, x, y, vx)
    FS(cp, label, 13, C.gold, true):SetPoint("TOPLEFT", x, y)
    local val = FS(cp, "", 13, C.white, true)
    val:SetPoint("TOPLEFT", vx, y)
    return val
  end
  v.cfgName = cfg("Nom :", 18, -44, 124)
  v.cfgPrice = cfg("Prix du ticket :", 18, -68, 124)
  v.cfgMax = cfg("Tickets max :", 270, -68, 368)
  v.cfgDesc = cfg("Description :", 18, -100, 124)
  v.cfgDesc:SetWidth(398); v.cfgDesc:SetHeight(54); v.cfgDesc:SetJustifyV("TOP")

  local tp = Panel(manage, 542, 220, "clair")
  tp:SetPoint("TOPLEFT", 0, -254)
  v.tp = tp
  FS(tp, "Gestion des tickets", 16, C.ink):SetPoint("TOPLEFT", 18, -16)
  v.tabTickets = UI.Button(tp, 80, 22, "valider", "Tickets", 11)
  v.tabTickets:SetPoint("TOPRIGHT", -146, -12)
  v.tabTickets:SetScript("OnClick", function() v.tab = "tickets"; UI.Refresh() end)
  v.tabRefunds = UI.Button(tp, 130, 22, "valider", "Remboursements", 11)
  v.tabRefunds:SetPoint("TOPRIGHT", -14, -12)
  v.tabRefunds:SetScript("OnClick", function() v.tab = "refunds"; UI.Refresh() end)
  v.sf, v.list = Scroll(tp, 488, 136)
  v.sf:SetPoint("TOPLEFT", 16, -42)
  v.rows = {}
  v.empty = FS(tp, "", 13, C.inkSoft)
  v.empty:SetPoint("TOP", 0, -72); v.empty:SetWidth(500); v.empty:SetJustifyH("CENTER")
  v.legend = FS(tp, LegendText(15), 12, C.ink)
  v.legend:SetPoint("BOTTOMLEFT", 18, 14)
  v.cancelBtn = UI.Button(tp, 140, 22, "valider", "Annuler la tombola", 11)
  v.cancelBtn:SetPoint("BOTTOMRIGHT", -14, 10)
  v.cancelBtn:SetScript("OnClick", function()
    UI.Confirm("Annuler la tombola « " .. (TG:Current() and TG:Current().name or "") .. " » ?\nTous les tickets validés devront être remboursés.", function() TG:CancelTombola() end)
  end)
  v.archiveBtn = UI.Button(tp, 140, 22, "valider", "Archiver", 11)
  v.archiveBtn:SetPoint("BOTTOMRIGHT", -14, 10)
  v.archiveBtn:SetScript("OnClick", function() local ok, e = TG:ArchiveCancelled(); if not ok and e then TG:Msg(e) end end)

  -------------------------------------------------- tirage (fermée / tirée)
  local draw = CreateFrame("Frame", nil, v)
  draw:SetAllPoints()
  v.draw = draw
  local sb = Panel(draw, 542, 52, "clair")
  sb:SetPoint("TOPLEFT", 0, -70)
  v.sumName = FS(sb, "", 16, C.ink); v.sumName:SetPoint("LEFT", 18, 0)
  v.sumInfo = FS(sb, "", 13, C.inkSoft); v.sumInfo:SetPoint("RIGHT", -18, 0); v.sumInfo:SetJustifyH("RIGHT")

  local mp = Panel(draw, 542, 334, "clair")
  mp:SetPoint("TOPLEFT", 0, -140)
  local div = mp:CreateTexture(nil, "ARTWORK")
  div:SetColorTexture(0.45, 0.33, 0.17, 0.55)
  div:SetPoint("TOPLEFT", 271, -18); div:SetPoint("BOTTOMLEFT", 271, 18); div:SetWidth(1)

  -- colonne gauche : tickets éligibles
  FS(mp, "Tickets éligibles (Validés) :", 15, C.ink):SetPoint("TOPLEFT", 18, -16)
  local lb = CreateFrame("Frame", nil, mp)
  lb:SetSize(236, 196); lb:SetPoint("TOPLEFT", 18, -40)
  local lbg = lb:CreateTexture(nil, "BACKGROUND"); lbg:SetAllPoints(); lbg:SetColorTexture(0.80, 0.70, 0.52, 0.45)
  Border(lb, 0.48, 0.36, 0.20, 0.9)
  v.eSf, v.eList = Scroll(lb, 206, 186)
  v.eSf:SetPoint("TOPLEFT", 6, -5)
  v.eText = FS(v.eList, "", 13, C.ink)
  v.eText:SetPoint("TOPLEFT", 0, 0); v.eText:SetWidth(204); v.eText:SetJustifyV("TOP")
  v.eText:SetSpacing(3)
  v.eTotal = FS(mp, "", 13, C.ink); v.eTotal:SetPoint("TOPLEFT", 18, -246)
  v.eNote = FS(mp, "", 12, C.red); v.eNote:SetPoint("TOPLEFT", 18, -266); v.eNote:SetWidth(240)
  v.eLegend = FS(mp, "Légende : " .. TG.Icon("ticket_valide", 15) .. " Validé", 12, C.ink)
  v.eLegend:SetPoint("BOTTOMLEFT", 18, 16)

  -- colonne droite : action et résultat
  FS(mp, "Action de tirage au sort :", 15, C.ink):SetPoint("TOPLEFT", 289, -16)
  v.drawBtn = UI.Button(mp, 234, 44, "orne", "Lancer le tirage au sort", 14)
  v.drawBtn:SetIcon("icone_des", 22)
  v.drawBtn:SetPoint("TOPLEFT", 289, -42)
  v.drawBtn:SetScript("OnClick", function() UI.StepAction("draw") end)
  v.drawHint = FS(mp, "", 12, C.inkSoft); v.drawHint:SetPoint("TOPLEFT", 291, -94); v.drawHint:SetWidth(236)

  local rp = CreateFrame("Frame", nil, mp)
  rp:SetSize(234, 120); rp:SetPoint("TOPLEFT", 289, -130)
  NineSlice(rp, "cadre_clair", 10)
  local glow = Border(rp, 1, 0.82, 0.3, 0.85, "ARTWORK", 2)
  v.resGlow = glow
  FS(rp, "Résultat du tirage :", 15, C.ink):SetPoint("TOPLEFT", 14, -12)
  v.resIcon = rp:CreateTexture(nil, "ARTWORK"); v.resIcon:SetSize(32, 32); v.resIcon:SetPoint("TOPLEFT", 14, -40)
  FS(rp, "Vainqueur :", 15, C.ink):SetPoint("TOPLEFT", 54, -36)
  v.resWinner = FS(rp, "", 13, C.inkSoft); v.resWinner:SetPoint("TOPLEFT", 54, -56); v.resWinner:SetWidth(170)
  v.resGain = FS(rp, "", 12, C.ink); v.resGain:SetPoint("TOPRIGHT", -14, -80); v.resGain:SetJustifyH("RIGHT")
  v.resBank = FS(rp, "", 12, C.ink); v.resBank:SetPoint("TOPRIGHT", -14, -98); v.resBank:SetJustifyH("RIGHT")

  v.drawNote = FS(mp, "Le vainqueur recevra un courrier en jeu avec le gain lors de la clôture.", 12, C.inkSoft)
  v.drawNote:SetPoint("TOPLEFT", 291, -264); v.drawNote:SetWidth(236)

  -- après le tirage : confirmations exigées avant la clôture (spec §8)
  local kp = CreateFrame("Frame", nil, mp)
  kp:SetSize(240, 70); kp:SetPoint("TOPLEFT", 285, -254)
  v.kp = kp
  v.chkGain = CheckBox(kp, "Gain envoyé au gagnant")
  v.chkGain:SetPoint("TOPLEFT", 0, 0)
  v.chkGain:SetScript("OnClick", function(s)
    local t = TG:Current(); if t then t.gainSent = s:GetChecked() and true or false; TG:Touch(t) end
  end)
  v.btnGain = UI.Button(kp, 76, 20, "valider", "Courrier", 11)
  v.btnGain:SetPoint("TOPRIGHT", -4, -1)
  v.btnGain:SetScript("OnClick", function() TG:SendGainMail() end)
  v.chkBank = CheckBox(kp, "Part de guilde déposée")
  v.chkBank:SetPoint("TOPLEFT", 0, -24)
  v.chkBank:SetScript("OnClick", function(s)
    local t = TG:Current(); if t then t.depositDone = s:GetChecked() and true or false; TG:Touch(t) end
  end)
  v.btnBank = UI.Button(kp, 76, 20, "valider", "Déposer", 11)
  v.btnBank:SetPoint("TOPRIGHT", -4, -25)
  v.btnBank:SetScript("OnClick", function() TG:DepositGuildShare() end)
  v.kpNote = FS(kp, "", 11, C.red); v.kpNote:SetPoint("TOPLEFT", 4, -50); v.kpNote:SetWidth(236)

  -------------------------------------------------- mise à jour
  local ROWH = 34
  local function GetRow(i)
    local r = v.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, v.list)
    r:SetSize(488, ROWH)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROWH)
    r.name = FS(r, "", 14, C.ink); r.name:SetPoint("LEFT", 4, 0); r.name:SetWidth(96)
    r.icons = TicketIcons(r, 5, 22, 2)
    r.info = FS(r, "", 12, C.inkSoft); r.info:SetPoint("LEFT", 100, 0); r.info:SetWidth(200)
    r.b1 = UI.Button(r, 78, 22, "valider", "Valider", 11); r.b1:SetPoint("RIGHT", -2, 0)
    r.b2 = UI.Button(r, 66, 22, "valider", "Refuser", 11); r.b2:SetPoint("RIGHT", r.b1, "LEFT", -4, 0)
    r.b3 = UI.Button(r, 66, 22, "valider", "Annuler", 11); r.b3:SetPoint("RIGHT", r.b2, "LEFT", -4, 0)
    local line = r:CreateTexture(nil, "BORDER"); line:SetColorTexture(0.45, 0.32, 0.16, 0.35)
    line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
    v.rows[i] = r
    return r
  end

  function v:UpdateTickets(t, canManage)
    local names = TG:SortedNames(t)
    local n = 0
    for _, name in ipairs(names) do
      n = n + 1
      local tk = t.tickets[name]
      local r = GetRow(n)
      r:Show()
      r.name:SetText(name .. " :")
      if t.max <= 5 then
        r.icons:Set(r.name, -2, 0, tk.v, tk.p, t.max)
        r.info:SetText("")
      else
        r.icons:Set(r.name, 0, 0, 0, 0, 0)
        r.info:SetText(tk.v .. " " .. TG.Icon("ticket_valide", 16) .. "   " .. tk.p .. " " .. TG.Icon("ticket_demande", 16))
      end
      local manage = canManage and (t.state == "open" or t.state == "closed")
      r.b1:SetShown(manage and tk.p > 0); r.b1:SetLabel("Valider " .. tk.p)
      r.b1:SetTip("Valider les tickets demandés une fois l'or reçu.")
      r.b2:SetShown(manage and tk.p > 0)
      r.b2:SetTip("Refuser les tickets demandés : renvoyez l'or à l'expéditeur.")
      r.b3:SetShown(manage and tk.v > 0)
      r.b3:SetTip("Annuler un ticket validé et le rembourser.")
      r.b3:ClearAllPoints()
      if tk.p > 0 then r.b3:SetPoint("RIGHT", r.b2, "LEFT", -4, 0) else r.b3:SetPoint("RIGHT", -2, 0) end
      r.b1:SetScript("OnClick", function() TG:ValidatePending(name) end)
      r.b2:SetScript("OnClick", function() TG:RejectPending(name) end)
      r.b3:SetScript("OnClick", function()
        UI.Confirm("Annuler un ticket validé de " .. name .. " ?\nIl faudra lui rembourser " .. (t.price / 10000) .. " po.", function() TG:CancelValid(name) end)
      end)
      r.b1:SetActive(true); r.b2:SetActive(true); r.b3:SetActive(true)
    end
    for i = n + 1, #v.rows do v.rows[i]:Hide() end
    v.list:SetHeight(math.max(n * ROWH, 10))
    if t.state == "created" then
      v.empty:SetText("La gestion des tickets sera disponible après l'ouverture de la tombola.\nAucun ticket acheté pour le moment.")
    else
      v.empty:SetText("Aucun ticket acheté pour le moment.")
    end
    v.empty:SetShown(n == 0)
  end

  function v:UpdateRefunds(t, canManage)
    local n = 0
    for _, rf in ipairs(t.refunds or {}) do
      n = n + 1
      local r = GetRow(n)
      r:Show()
      r.name:SetText(rf.name)
      r.icons:Set(r.name, 0, 0, 0, 0, 0)
      r.info:SetText(TG:Money(rf.amount, 14) .. "  " .. (rf.done and (Hex(C.green) .. "(fait)|r") or (Hex(C.red) .. (rf.reason or "") .. "|r")))
      r.b1:SetShown(canManage and not rf.done)
      r.b1:SetLabel(rf.kind == "return" and "Renvoyer" or "Rembourser")
      r.b1:SetScript("OnClick", function() TG:RefundByMail(rf) end)
      r.b2:Hide(); r.b3:Hide()
      r.b1:SetActive(TG:HasMailbox())
      r.b1:SetTip(TG:HasMailbox() and "Le courrier est pré-rempli : cliquez ensuite sur « Envoyer »." or TG.NO_MAILBOX)
    end
    for i = n + 1, #v.rows do v.rows[i]:Hide() end
    v.list:SetHeight(math.max(n * ROWH, 10))
    v.empty:SetText("Aucun remboursement à effectuer."); v.empty:SetShown(n == 0)
  end

  function v:Update()
    local t = TG:Current()
    local canManage = t and TG:CanManage(t)
    local footer = ""
    for i, m in ipairs(StepModel(t)) do
      local b = self.steps[i]
      b:SetKind(m[2]); b:SetLabel(m[1])
      local act = m[3]
      if act and t and not canManage then act = nil end
      b.action = act
      b:SetActive(true)
      b:SetTip(act and STEP_TIPS[act] or "")
    end
    if t then
      local who = (t.creator ~= TG.me and not TG.testMode) and ("   |cffd9c9a0(organisée par " .. t.creator .. ")|r") or ""
      self.stateText:SetText("Étape actuelle " .. Hex(C.white) .. ": " .. (STATE_DETAIL[t.state] or STATE_LABEL[t.state] or t.state) .. "|r" .. who)
    else
      self.stateText:SetText("")
    end

    self.form:SetShown(t == nil)
    self.manage:SetShown(t ~= nil and (t.state == "created" or t.state == "open" or t.state == "cancelled"))
    self.draw:SetShown(t ~= nil and (t.state == "closed" or t.state == "drawn"))
    if not t then return footer end

    if self.manage:IsShown() then
      self.cfgName:SetText(t.name)
      self.cfgPrice:SetText(TG:Money(t.price, 14))
      self.cfgMax:SetText(t.max)
      self.cfgDesc:SetText(t.desc ~= "" and t.desc or "-")
      local nref = TG:OutstandingRefunds(t)
      local hasRefunds = #(t.refunds or {}) > 0
      if t.state == "cancelled" then self.tab = "refunds" end
      if not hasRefunds and t.state ~= "cancelled" then self.tab = "tickets" end
      if self.tab == "refunds" then self:UpdateRefunds(t, canManage) else self:UpdateTickets(t, canManage) end
      self.tabTickets:SetShown(hasRefunds and t.state ~= "cancelled")
      self.tabRefunds:SetShown(hasRefunds)
      self.tabRefunds:SetLabel("Remboursements (" .. nref .. ")")
      self.tabTickets:SetActive(self.tab ~= "tickets")
      self.tabRefunds:SetActive(self.tab ~= "refunds")
      self.legend:SetShown(self.tab == "tickets")
      self.cancelBtn:SetShown(canManage and (t.state == "created" or t.state == "open"))
      self.archiveBtn:SetShown(canManage and t.state == "cancelled")
      self.archiveBtn:SetActive(nref == 0)
      if nref > 0 and canManage then
        footer = nref .. " remboursement(s) à effectuer."
        if not TG:HasMailbox() then footer = footer .. " " .. TG.NO_MAILBOX end
      end
    end

    if self.draw:IsShown() then
      local names = TG:SortedNames(t, true)
      local lines = {}
      for _, name in ipairs(names) do
        local s = name .. " : "
        local nv = t.tickets[name].v
        if nv <= 6 then
          for _ = 1, nv do s = s .. TG.Icon("ticket_valide", 15) end
        else
          s = s .. nv .. " " .. TG.Icon("ticket_valide", 15)
        end
        lines[#lines + 1] = s
      end
      self.eText:SetText(table.concat(lines, "\n"))
      self.eList:SetHeight(math.max(self.eText:GetStringHeight() + 4, 10))
      local valid, pend = TG:Counts(t)
      self.eTotal:SetText("Total : " .. Hex(C.green) .. valid .. " ticket" .. (valid > 1 and "s" or "") .. " validé" .. (valid > 1 and "s" or "") .. "|r")
      self.eNote:SetText(pend > 0 and ("Les " .. pend .. " ticket(s) demandés non validés ont été exclus.") or "Les tickets demandés non validés ont été exclus.")
      local pot = t.pot or valid * t.price
      local gain = t.gain or floor(pot / 2)
      local share = t.guildShare or (pot - gain)
      self.sumName:SetText(t.name)
      self.sumInfo:SetText("Cagnotte totale : " .. Hex(C.ink) .. TG:Money(pot, 14) .. "|r     Tickets validés : " .. Hex(C.green) .. valid .. "|r")
      local drawn = t.state == "drawn"
      if not drawn then
        self.drawBtn:SetLabel("Lancer le tirage au sort"); self.drawBtn:SetActive(canManage and valid > 0)
        self.drawBtn.icon:Show()
        self.drawHint:SetText(valid > 0 and ("Cliquez pour tirer au sort un vainqueur au hasard parmi les " .. valid .. " tickets validés.")
          or "Aucun ticket validé : le tirage est impossible.")
        TG.SetTex(self.resIcon, "de_question")
        self.resWinner:SetText("En attente du tirage...")
        self.resWinner:SetTextColor(C.inkSoft[1], C.inkSoft[2], C.inkSoft[3])
      else
        self.drawBtn:SetLabel("Tirage effectué"); self.drawBtn:SetActive(false)
        self.drawBtn.icon:Hide()
        self.drawHint:SetText("Le tirage a été effectué avec succès.")
        TG.SetTex(self.resIcon, "trophee")
        self.resWinner:SetText(t.winner and (t.winner.name .. " (Ticket #" .. t.winner.no .. ")") or "?")
        self.resWinner:SetTextColor(C.green[1], C.green[2], C.green[3])
      end
      self.resGain:SetText("Gain vainqueur : " .. TG:Money(gain, 13))
      self.resBank:SetText("Banque de guilde : " .. TG:Money(share, 13))
      self.drawNote:SetShown(not drawn)
      self.kp:SetShown(drawn and canManage)
      if drawn and canManage then
        self.chkGain:SetChecked(t.gainSent and true or false)
        self.chkBank:SetChecked(t.depositDone and true or false)
        self.btnGain:SetActive(TG:HasMailbox() and not t.gainSent)
        self.btnGain:SetTip(TG:HasMailbox() and "Pré-remplit le courrier du gain pour le gagnant." or TG.NO_MAILBOX)
        self.btnBank:SetActive((TG.testMode or TG.guildBankOpen) and not t.depositDone)
        self.btnBank:SetTip("Ouvrez la banque de guilde pour déposer la part de la guilde.")
        local nref = TG:OutstandingRefunds(t)
        if nref > 0 then
          self.kpNote:SetText(nref .. " remboursement(s) à effectuer avant la clôture.")
        elseif not (t.gainSent and t.depositDone) then
          self.kpNote:SetText("Cochez les deux cases pour pouvoir clôturer.")
        else
          self.kpNote:SetText("")
        end
        if not TG:HasMailbox() and not t.gainSent then footer = TG.NO_MAILBOX end
      end
    end
    return footer
  end
  return v
end

-- Actions des étapes
function UI.StepAction(action)
  local t = TG:Current()
  local v = views.admin
  if action == "create" then
    local ok, err = TG:CreateTombola(v.fName:GetText(), v.fPrice:GetText(), v.fMax:GetText(), v.fDesc:GetText())
    if not ok then TG:Msg("|cffff6040" .. err .. "|r")
    else
      v.fName:SetText(""); v.fDesc:SetText("")
      if v.fName.UpdatePlaceholder then v.fName.UpdatePlaceholder(); v.fDesc.UpdatePlaceholder() end
    end
  elseif action == "open" then
    TG:OpenTombola()
  elseif action == "close" then
    local _, p = TG:Counts(t)
    UI.Confirm("Fermer la tombola ? Plus aucun achat ne sera possible." ..
      (p > 0 and ("\n|cffff8060" .. p .. " ticket(s) sont encore en attente.|r\nLes courriers arrivés après la fermeture seront refusés et à rembourser.") or ""),
      function() TG:CloseTombola() end)
  elseif action == "draw" then
    if not t then return end
    local v1, p1 = TG:Counts(t)
    if v1 == 0 then TG:Msg("Aucun ticket validé : tirage impossible.") return end
    UI.Confirm(string.format("Lancer le tirage au sort ?\n%d ticket(s) validé(s) participent.%s\nCette action est irréversible.", v1,
      p1 > 0 and ("\n" .. p1 .. " ticket(s) demandé(s) seront exclus.") or ""), function()
      local ok, e = TG:DrawWinner(); if not ok and e then TG:Msg(e) end
    end)
  elseif action == "finish" then
    local ok0, err0 = true, nil
    if not (t.gainSent and t.depositDone) then ok0, err0 = false, "Confirmez l'envoi du gain et le dépôt à la banque de guilde."
    elseif TG:OutstandingRefunds(t) > 0 then ok0, err0 = false, "Des remboursements restent à effectuer." end
    if not ok0 then TG:Msg("|cffff6040" .. err0 .. "|r") return end
    UI.Confirm(string.format("Clôturer la tombola ?\nGagnant : %s\nGain versé : %s\nBanque de guilde : %s\nCette action est irréversible.",
      t.winner and t.winner.name or "?", GetCoinText and GetCoinText(t.gain or 0, " ") or tostring(t.gain),
      GetCoinText and GetCoinText(t.guildShare or 0, " ") or tostring(t.guildShare)), function()
      local ok, err = TG:FinishTombola()
      if not ok and err then TG:Msg("|cffff6040" .. err .. "|r") end
    end)
  end
end

---------------------------------------------------------------------------
-- Vue « Historique »
---------------------------------------------------------------------------
local function BuildHistory(parent)
  local v = CreateFrame("Frame", nil, parent)
  v:SetAllPoints()
  FS(v, "Tombola en cours", 16, C.white, true):SetPoint("LEFT", v, "TOPLEFT", 2, -17)
  local cp = Panel(v, 542, 74, "clair")
  cp:SetPoint("TOPLEFT", 0, -38)
  v.curName = FS(cp, "", 16, C.ink); v.curName:SetPoint("TOPLEFT", 18, -16)
  v.curState = FS(cp, "", 13, C.ink); v.curState:SetPoint("TOPLEFT", 18, -42)
  v.curPot = FS(cp, "", 13, C.ink); v.curPot:SetPoint("TOPRIGHT", -18, -17); v.curPot:SetJustifyH("RIGHT")
  v.curTickets = FS(cp, "", 13, C.ink); v.curTickets:SetPoint("TOPRIGHT", -18, -42); v.curTickets:SetJustifyH("RIGHT")

  FS(v, "Dernières tombolas clôturées", 16, C.white, true):SetPoint("LEFT", v, "TOPLEFT", 2, -148)
  local lp = Panel(v, 542, 307, "clair")
  lp:SetPoint("TOPLEFT", 0, -167)
  v.items = {}
  for i = 1, 3 do
    local it = CreateFrame("Frame", nil, lp)
    it:SetSize(510, 66); it:SetPoint("TOPLEFT", 18, -18 - (i - 1) * 82)
    it.num = FS(it, i .. ")", 16, C.ink); it.num:SetPoint("TOPLEFT", 4, 0)
    it.medal = it:CreateTexture(nil, "ARTWORK"); it.medal:SetSize(20, 26); it.medal:SetPoint("TOPLEFT", 0, -22)
    TG.SetTex(it.medal, "medaille")
    it.title = FS(it, "", 16, C.ink); it.title:SetPoint("TOPLEFT", 32, 0)
    it.status = FS(it, "", 13, C.inkSoft); it.status:SetPoint("TOPRIGHT", -2, -2); it.status:SetJustifyH("RIGHT")
    it.winner = FS(it, "", 13, C.ink); it.winner:SetPoint("TOPLEFT", 32, -21)
    it.gain = FS(it, "", 13, C.ink); it.gain:SetPoint("TOPLEFT", 32, -41)
    if i < 3 then it.sep = Separator(it, -68, -4, 0) end
    v.items[i] = it
  end
  v.none = FS(lp, "Aucune tombola clôturée pour le moment.", 14, C.inkSoft)
  v.none:SetPoint("CENTER", 0, 20)
  local note = FS(lp, "La moitié de chaque cagnotte est reversée au vainqueur et l'autre moitié à la banque de guilde.", 11, C.inkSoft)
  note:SetPoint("BOTTOMLEFT", 18, 16); note:SetWidth(500)

  function v:Update()
    local t = TG:Current()
    if t then
      self.curName:SetText(t.name)
      local dot = (t.state == "open") and (" " .. TG.Icon("point_vert", 13)) or ""
      local col = (t.state == "open") and Hex(C.green) or Hex(C.inkSoft)
      self.curState:SetText("Statut : " .. col .. (STATE_LABEL[t.state] or t.state) .. "|r" .. dot)
      self.curPot:SetText("Cagnotte actuelle : " .. TG:Money(TG:Pot(t), 14))
      local valid = TG:Counts(t)
      self.curTickets:SetText("Tickets validés : " .. Hex(C.green) .. valid .. "|r")
    else
      self.curName:SetText("Aucune tombola en cours")
      self.curState:SetText(""); self.curPot:SetText(""); self.curTickets:SetText("")
    end
    local h = TG:Data().history
    self.none:SetShown(#h == 0)
    for i = 1, 3 do
      local e, it = h[i], self.items[i]
      it:SetShown(e ~= nil)
      if e then
        it.title:SetText(e.name)
        it.status:SetText(e.status)
        if it.sep then it.sep:SetShown(h[i + 1] ~= nil) end
        if e.winner ~= "" then
          it.medal:Show()
          it.winner:SetText("Gagnant : " .. Hex(C.olive) .. e.winner .. "|r")
          it.gain:SetText("Gain : " .. TG:Money(e.gain or floor((e.pot or 0) / 2), 13) .. "    (Cagnotte : " .. TG:Money(e.pot, 13) .. ")")
        else
          it.medal:Hide()
          it.winner:SetText("Pas de gagnant")
          it.gain:SetText(e.pot and e.pot > 0 and ("Cagnotte remboursée : " .. TG:Money(e.pot, 13)) or "")
        end
      end
    end
    return ""
  end
  return v
end

---------------------------------------------------------------------------
-- Navigation
---------------------------------------------------------------------------
local TITLES = { participant = "Tombola de Guilde", admin = "Tombola de Guilde - Administrer", history = "Historique des Tombolas" }
local TAB_ORDER = { "participant", "admin", "history" }

function UI.SetView(key)
  if key == "admin" and not TG:IsOfficer() then key = "participant" end
  active = key
  UI.Refresh()
end

function UI.Refresh()
  if not frame or not frame:IsShown() then return end
  if active == "admin" and not TG:IsOfficer() then active = "participant" end
  for k, v in pairs(views) do v:SetShown(k == active) end
  -- onglets : l'onglet Administrer n'apparaît que pour les officiers
  local x = 22
  for _, k in ipairs(TAB_ORDER) do
    local tb = tabs[k]
    local visible = k ~= "admin" or TG:IsOfficer()
    tb:SetShown(visible)
    if visible then
      local on = k == active
      tb:SetHeight(on and 36 or 32)
      tb:SetKind(on and "onglet_actif" or "onglet_inactif")
      tb:SetActive(true)
      tb:ClearAllPoints()
      tb:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x, 4)
      x = x + 106
    end
  end
  frame.banner:SetText(TITLES[active])
  frame.testBadge:SetShown(TG.testMode)
  frame.testPanel:SetShown(TG.testMode)
  local footer = views[active]:Update() or ""
  frame.footer:SetText(footer)
  local cur = TG:Current()
  local last = math.max(TG.lastSync or 0, cur and cur.lastMod or 0)
  frame.sync:SetText(last > 0 and ("Dernière mise à jour : " .. TG:Date(last)) or "")
end

function UI.Show()
  if not frame then
    BuildFrame()
    views.participant = BuildParticipant(content)
    views.admin = BuildAdmin(content)
    views.history = BuildHistory(content)
  end
  frame:Show()
  TG:RequestSync()
  UI.Refresh()
end

function UI.Toggle()
  if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end
