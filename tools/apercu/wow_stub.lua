-- Bouchons minimalistes de l'API WoW pour exécuter l'addon hors du jeu
-- (Lua 5.1) et calculer la géométrie des cadres pour un rendu d'aperçu.
-- MEASURE(size, text, width) est fourni par apercu.py.

STUB = { objects = {}, timers = {}, events = {}, warnings = {}, popup = nil, now = 1797800000 }
local O = STUB.objects
local SW, SH = 1152, 864

local function warn(msg)
  if not STUB.warnings[msg] then
    STUB.warnings[msg] = true
    print("[stub] " .. msg)
  end
end

---------------------------------------------------------------------------
-- Objets
---------------------------------------------------------------------------
local Base = {}
local function method_missing(t, k)
  local v = rawget(Base, k)
  if v ~= nil then return v end
  local cls = rawget(t, "__class")
  if cls and cls[k] then return cls[k] end
  if type(k) == "string" and k:match("^[A-Z]") then
    warn("méthode non simulée : " .. tostring(rawget(t, "kind")) .. ":" .. k)
    return function() end
  end
  return nil
end
local MT = { __index = method_missing }

local Frame, Texture, FontString = {}, {}, {}

local function new(kind, cls, parent, extra)
  local o = { kind = kind, __class = cls, points = {}, shown = true, alpha = 1, id = #O + 1,
    parent = parent, scripts = {}, children = {} }
  for k, v in pairs(extra or {}) do o[k] = v end
  setmetatable(o, MT)
  O[#O + 1] = o
  if parent then parent.children[#parent.children + 1] = o end
  return o
end

-- Région (commun) ---------------------------------------------------------
function Base:SetPoint(point, a, b, c, d)
  local rel, relPoint, x, y
  if type(a) == "number" or a == nil and type(b) == "number" then
    rel, relPoint, x, y = nil, point, a or 0, b or 0
  elseif type(a) == "string" and a:match("^[A-Z]+$") and (b == nil or type(b) == "number") then
    -- SetPoint("TOPLEFT", "TOPRIGHT") n'existe pas ; a est un nom global
    rel = _G[a]; relPoint, x, y = point, b or 0, c or 0
  else
    rel = a
    if type(rel) == "string" then rel = _G[rel] end
    if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0
    else relPoint, x, y = point, b or 0, c or 0 end
  end
  self.points[point] = { rel = rel or self.parent or UIParent, relPoint = relPoint or point, x = x or 0, y = y or 0 }
end
function Base:ClearAllPoints() self.points = {} end
function Base:SetAllPoints(rel)
  rel = rel or self.parent
  self.points = {}
  self.points.TOPLEFT = { rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 }
  self.points.BOTTOMRIGHT = { rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 }
end
function Base:SetSize(w, h) self.w = w; self.h = h end
function Base:SetWidth(w) self.w = w end
function Base:SetHeight(h) self.h = h end
function Base:GetWidth() local r = STUB.rect(self); return r and (r.r - r.l) or (self.w or 0) end
function Base:GetHeight() local r = STUB.rect(self); return r and (r.t - r.b) or (self.h or 0) end
function Base:GetSize() return self:GetWidth(), self:GetHeight() end
function Base:Show()
  local was = self:IsVisible()
  self.shown = true
  if not was and self:IsVisible() and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Base:Hide()
  local was = self:IsVisible()
  self.shown = false
  if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Base:SetShown(s) if s then self:Show() else self:Hide() end end
function Base:IsShown() return self.shown end
function Base:IsVisible()
  local o = self
  while o do
    if not o.shown then return false end
    o = o.parent
  end
  return true
end
function Base:SetAlpha(a) self.alpha = a end
function Base:GetAlpha() return self.alpha end
function Base:GetParent() return self.parent end
function Base:SetParent(p) self.parent = p end
function Base:GetCenter() local r = STUB.rect(self); return (r.l + r.r) / 2, (r.t + r.b) / 2 end
function Base:GetEffectiveScale() return 1 end
function Base:GetName() return self.name end
function Base:GetObjectType() return self.kind end

-- Cadres ------------------------------------------------------------------
function Frame:CreateTexture(name, layer, _, sub)
  return new("Texture", Texture, self, { layer = layer or "ARTWORK", sub = sub or 0, vc = { 1, 1, 1, 1 } })
end
function Frame:CreateFontString(name, layer, template)
  local f = new("FontString", FontString, self, { layer = layer or "OVERLAY", sub = 0, text = "", size = 12,
    color = { 1, 0.82, 0 }, justifyH = "CENTER", justifyV = "MIDDLE", spacing = 0 })
  if template and _G[template] and _G[template].size then f.size = _G[template].size end
  return f
end
function Frame:SetScript(ev, fn) self.scripts[ev] = fn end
function Frame:GetScript(ev) return self.scripts[ev] end
function Frame:HookScript(ev, fn)
  local old = self.scripts[ev]
  self.scripts[ev] = function(...) if old then old(...) end fn(...) end
end
function Frame:RegisterEvent(ev) STUB.events[ev] = STUB.events[ev] or {}; table.insert(STUB.events[ev], self) end
function Frame:UnregisterEvent() end
function Frame:SetFrameStrata(s) self.strata = s end
function Frame:GetFrameStrata() return self.strata or (self.parent and self.parent:GetFrameStrata()) or "MEDIUM" end
function Frame:SetFrameLevel(l) self.level = l end
function Frame:GetFrameLevel()
  if self.level then return self.level end
  return (self.parent and self.parent.GetFrameLevel and self.parent:GetFrameLevel() or 0) + 1
end
function Frame:Enable() self.enabled = true end
function Frame:Disable() self.enabled = false end
function Frame:SetEnabled(e) self.enabled = e and true or false end
function Frame:IsEnabled() return self.enabled ~= false end
function Frame:Click(button)
  if self.enabled ~= false and self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end
end
function Frame:SetScrollChild(c)
  self.scrollChild = c; c.parent = self; c.clipper = self
  c.points = { TOPLEFT = { rel = self, relPoint = "TOPLEFT", x = 0, y = 0 } }
end
function Frame:SetChecked(c) self.checked = c and true or false; if self.checkTex then self.checkTex.shown = self.checked end end
function Frame:GetChecked() return self.checked end
-- zones de saisie
function Frame:SetText(t)
  self.text = tostring(t or "")
  if self.textFS then self.textFS:SetText(self.text) end
  if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, true) end
end
function Frame:GetText() return self.text or "" end
function Frame:HasFocus() return self.focus or false end
function Frame:ClearFocus() self.focus = false end
function Frame:SetFocus() self.focus = true end
function Frame:SetFont(font, size) self.size = size; if self.textFS then self.textFS.size = size end end
function Frame:SetTextColor(r, g, b) self.color = { r, g, b }; if self.textFS then self.textFS:SetTextColor(r, g, b) end end
function Frame:GetNumber() return tonumber(self.text) or 0 end
for _, m in ipairs({ "SetAutoFocus", "SetFontObject", "SetTextInsets", "SetMultiLine", "SetMaxLetters", "SetNumeric",
  "EnableMouse", "SetMovable", "SetClampedToScreen", "RegisterForDrag", "StartMoving", "StopMovingOrSizing",
  "SetToplevel", "RegisterForClicks", "SetMotionScriptsWhileDisabled", "SetHitRectInsets", "EnableMouseWheel",
  "SetUserPlaced", "SetDontSavePosition", "Raise", "SetVerticalScroll", "SetHighlightTexture" }) do
  Frame[m] = function() end
end

-- Textures ----------------------------------------------------------------
function Texture:SetTexture(path) self.file = path; self.color = nil; return true end
function Texture:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 }; self.file = nil end
function Texture:SetTexCoord(l, r, t, b) self.tc = { l, r, t, b } end
function Texture:SetVertexColor(r, g, b, a) self.vc = { r, g, b, a or 1 } end
function Texture:SetDesaturated(d) self.desat = d end
function Texture:SetBlendMode() end
function Texture:SetDrawLayer(l, s) self.layer = l; self.sub = s or 0 end

-- Textes ------------------------------------------------------------------
function FontString:SetFont(_, size) self.size = size; return true end
function FontString:GetFont() return "Fonts\\FRIZQT__.TTF", self.size, "" end
function FontString:SetFontObject(fo) if type(fo) == "table" and fo.size then self.size = fo.size end end
function FontString:SetText(t) self.text = tostring(t or "") end
function FontString:GetText() return self.text end
function FontString:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function FontString:SetJustifyH(j) self.justifyH = j end
function FontString:SetJustifyV(j) self.justifyV = j end
function FontString:SetShadowColor() end
function FontString:SetShadowOffset(x, y) self.shadow = (x ~= 0 or y ~= 0) end
function FontString:SetWordWrap(w) self.wrap = w end
function FontString:SetSpacing(s) self.spacing = s end
function FontString:SetNonSpaceWrap() end
function FontString:GetStringWidth() local w = MEASURE(self.size, self.text, 0, self.spacing); return w end
function FontString:GetStringHeight()
  local _, h = MEASURE(self.size, self.text, self.w or 0, self.spacing); return h
end

function CreateFrame(kind, name, parent, template)
  local f = new(kind, Frame, parent or UIParent, { name = name, enabled = true })
  if name then _G[name] = f end
  if kind == "EditBox" then
    local fs = f:CreateFontString(nil, "OVERLAY"); fs:SetPoint("TOPLEFT", 6, -4); fs:SetJustifyH("LEFT")
    fs:SetTextColor(1, 1, 1); f.textFS = fs
  end
  if template == "UICheckButtonTemplate" then
    local box = f:CreateTexture(nil, "BACKGROUND"); box:SetPoint("TOPLEFT", 3, -3); box:SetPoint("BOTTOMRIGHT", -3, 3); box:SetColorTexture(0.2, 0.15, 0.1, 0.9)
    local ck = f:CreateTexture(nil, "ARTWORK"); ck:SetPoint("TOPLEFT", 4, -4); ck:SetPoint("BOTTOMRIGHT", -4, 4)
    ck:SetColorTexture(0.25, 0.75, 0.2, 1); ck.shown = false
    f.checkTex = ck
  elseif template == "UIPanelButtonTemplate" then
    local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.5, 0.1, 0.05, 1)
    local fs = f:CreateFontString(nil, "OVERLAY"); fs:SetPoint("CENTER")
    f.SetText = function(self, t) fs:SetText(t) end
  end
  return f
end

---------------------------------------------------------------------------
-- Géométrie
---------------------------------------------------------------------------
local HX = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, TOPRIGHT = 1, RIGHT = 1, BOTTOMRIGHT = 1 }
local VY = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, BOTTOMLEFT = 0, BOTTOM = 0, BOTTOMRIGHT = 0 }

local resolving = {}
function STUB.rect(o)
  if o == UIParent then return { l = 0, r = SW, b = 0, t = SH } end
  if o.cache and o.cache.gen == STUB.gen then return o.cache end
  if resolving[o] then return nil end
  resolving[o] = true
  local L, R, CX, T, B, CY
  for p, pt in pairs(o.points) do
    local rr = pt.rel and STUB.rect(pt.rel)
    if rr then
      local ax = rr.l + (rr.r - rr.l) * HX[pt.relPoint] + pt.x
      local ay = rr.b + (rr.t - rr.b) * VY[pt.relPoint] + pt.y
      local hx, vy = HX[p], VY[p]
      if hx == 0 then L = ax elseif hx == 1 then R = ax else CX = ax end
      if vy == 1 then T = ay elseif vy == 0 then B = ay else CY = ay end
    end
  end
  local w, h = o.w, o.h
  if o.kind == "FontString" then
    local mw, mh = MEASURE(o.size, o.text, (L and R) and (R - L) or (o.w or 0), o.spacing)
    if not w and not (L and R) then w = mw end
    if not h and not (T and B) then h = mh end
  end
  w, h = w or 0, h or 0
  if L and R then elseif L then R = L + w elseif R then L = R - w elseif CX then L = CX - w / 2; R = CX + w / 2 else L, R = 0, w end
  if T and B then elseif T then B = T - h elseif B then T = B + h elseif CY then B = CY - h / 2; T = CY + h / 2 else B, T = 0, h end
  resolving[o] = nil
  o.cache = { l = L, r = R, t = T, b = B, gen = STUB.gen }
  return o.cache
end

local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, TOOLTIP = 7 }

-- Liste des éléments visibles à dessiner, dans l'ordre
function STUB.drawlist()
  STUB.gen = (STUB.gen or 0) + 1
  local out = {}
  for _, o in ipairs(O) do
    if (o.kind == "Texture" or o.kind == "FontString") and o:IsVisible() and o.layer ~= "HIGHLIGHT" then
      local f = o.parent
      local r = STUB.rect(o)
      local alpha, p = o.alpha, f
      local clip
      while p do
        alpha = alpha * (p.alpha or 1)
        if p.clipper and not clip then clip = STUB.rect(p.clipper) end
        p = p.parent
      end
      local e = {
        kind = o.kind, l = r.l, r = r.r, t = r.t, b = r.b, alpha = alpha,
        strata = STRATA[f:GetFrameStrata()] or 3, level = f:GetFrameLevel(), layer = LAYERS[o.layer] or 3,
        sub = o.sub or 0, id = o.id,
      }
      if clip then e.cl, e.cr, e.ct, e.cb = clip.l, clip.r, clip.t, clip.b end
      if o.kind == "Texture" then
        e.file = o.file
        if o.color then e.cr_, e.cg_, e.cb_, e.ca_ = o.color[1], o.color[2], o.color[3], o.color[4] end
        if o.tc then e.tl, e.tr, e.tt, e.tb = o.tc[1], o.tc[2], o.tc[3], o.tc[4] end
        e.vr, e.vg, e.vb, e.va = o.vc[1], o.vc[2], o.vc[3], o.vc[4] or 1
        e.desat = o.desat and true or false
      else
        e.text = o.text; e.size = o.size
        e.r_, e.g_, e.b_ = o.color[1], o.color[2], o.color[3]
        e.jh = o.justifyH; e.jv = o.justifyV; e.shadow = o.shadow and true or false
        e.spacing = o.spacing or 0
        e.wrapw = (o.w or (o.points.LEFT and o.points.RIGHT) or (o.points.TOPLEFT and o.points.TOPRIGHT)) and (r.r - r.l) or 0
      end
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b)
    if a.strata ~= b.strata then return a.strata < b.strata end
    if a.level ~= b.level then return a.level < b.level end
    if a.layer ~= b.layer then return a.layer < b.layer end
    if a.sub ~= b.sub then return a.sub < b.sub end
    return a.id < b.id
  end)
  return out
end

---------------------------------------------------------------------------
-- API globale
---------------------------------------------------------------------------
UIParent = new("Frame", Frame, nil, { name = "UIParent" })
UIParent.level = 0
Minimap = CreateFrame("Frame", "Minimap", UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", -20, -20)
GameTooltip = CreateFrame("Frame", "GameTooltip", UIParent); GameTooltip:Hide()
GameTooltip.SetOwner = function() end
GameTooltip.SetText = function() end
GameTooltip.AddLine = function() end
UISpecialFrames = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
YES, NO = "Oui", "Non"
for n, s in pairs({ GameFontNormal = 12, GameFontHighlight = 12, GameFontNormalLarge = 16, GameFontHighlightLarge = 16,
  GameFontNormalSmall = 10, GameFontNormalHuge = 20, ChatFontNormal = 14, GameFontHighlightSmall = 10 }) do
  _G[n] = { size = s, GetFont = function() return "Fonts\\FRIZQT__.TTF", s, "" end }
end

C_Timer = { After = function(d, fn) table.insert(STUB.timers, fn) end }
function STUB.runTimers()
  for _ = 1, 20 do
    local list = STUB.timers
    if #list == 0 then return end
    STUB.timers = {}
    for _, fn in ipairs(list) do fn() end
  end
end
function STUB.fire(ev, ...)
  for _, f in ipairs(STUB.events[ev] or {}) do
    if f.scripts.OnEvent then f.scripts.OnEvent(f, ev, ...) end
  end
end

C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function() return true end }
function GetServerTime() return STUB.now end
function GetTime() return STUB.now end
STUB.player = "Organisateur"; STUB.rank = 0
function UnitName() return STUB.player end
function IsInGuild() return true end
function GetGuildInfo() return "Les Tenaciens", "Maître de guilde", STUB.rank end
function GuildControlGetRankName(i) return ({ "Maître de guilde", "Officier", "Membre" })[i] end
function Ambiguate(n) return (n or ""):gsub("%-.*$", "") end
function strtrim(s) return (s or ""):match("^%s*(.-)%s*$") end
function tinsert(t, v) table.insert(t, v) end
function hooksecurefunc() end
function SendChatMessage() end
function GetCoinText(c) return tostring(math.floor(c / 10000)) .. " Or" end
StaticPopupDialogs = {}
function StaticPopup_Show(which, text, _, data) STUB.popup = { which = which, text = text, data = data } end
function STUB.acceptPopup()
  local p = STUB.popup; STUB.popup = nil
  if p then StaticPopupDialogs[p.which].OnAccept(nil, p.data) end
end
SlashCmdList = {}
Settings = {
  RegisterCanvasLayoutCategory = function(panel, name) return { ID = name, GetID = function(s) return s.ID end } end,
  RegisterAddOnCategory = function() end, OpenToCategory = function() end,
}
date = os.date
