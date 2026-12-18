local ADDON, TG = ...
_G.TombolaGuilde = TG

TG.PREFIX = "TGUILDE"
TG.VERSION = "1.0.0"
TG.testMode = false
TG.UI = {}

local floor = math.floor
local TEXPATH = "Interface\\AddOns\\TombolaGuilde\\Textures\\"
TG.TEXPATH = TEXPATH

local DEFAULTS = {
  options = {
    minimap = { hide = false, angle = 215 },
    officerRank = 1,      -- rang maximal (0 = maître de guilde) autorisé à administrer
    announce = false,     -- annonces dans le canal de guilde
  },
  history = {},
  handled = {},
  dataMod = 0,
  test = { history = {}, handled = {}, dataMod = 0 },
}

local function CopyDefaults(dst, src)
  for k, v in pairs(src) do
    if dst[k] == nil then
      if type(v) == "table" then
        dst[k] = {}
        CopyDefaults(dst[k], v)
      else
        dst[k] = v
      end
    elseif type(v) == "table" and type(dst[k]) == "table" then
      CopyDefaults(dst[k], v)
    end
  end
end

---------------------------------------------------------------------------
-- Utilitaires
---------------------------------------------------------------------------
function TG:Msg(text)
  print("|cffffd100Tombola de Guilde|r : " .. tostring(text))
end

-- Texture standard du jeu utilisée si une image de l'addon manque
local FALLBACK = "Interface\\Buttons\\WHITE8X8"

-- Applique une texture de l'addon (zone utile w × h du canevas cw × ch)
function TG.SetTex(tex, name)
  local d = TG.TEX[name]
  if not d then
    tex:SetTexture(FALLBACK)
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetVertexColor(0.25, 0.18, 0.1, 0.8)
    return
  end
  tex:SetTexture(TEXPATH .. name .. d.ext)
  tex:SetTexCoord(0, d.w / d.cw, 0, d.h / d.ch)
end

-- Applique une partie d'une texture (coordonnées en pixels de l'image)
function TG.SetTexPart(tex, name, x0, x1, y0, y1)
  local d = TG.TEX[name]
  if not d then return TG.SetTex(tex, name) end
  tex:SetTexture(TEXPATH .. name .. d.ext)
  tex:SetTexCoord(x0 / d.cw, x1 / d.cw, y0 / d.ch, y1 / d.ch)
end

-- Texture en ligne dans un texte (hauteur h en pixels)
function TG.Icon(name, h)
  local d = TG.TEX[name]
  h = h or 14
  if not d then return "" end
  local w = floor(h * d.w / d.h + 0.5)
  return string.format("|T%s%s%s:%d:%d:0:0:%d:%d:0:%d:0:%d|t", TEXPATH, name, d.ext, h, w, d.cw, d.ch, d.w, d.h)
end

function TG:Money(copper, h)
  copper = copper or 0
  local g = floor(copper / 10000)
  local s = floor((copper % 10000) / 100)
  local c = copper % 100
  local out = {}
  if g > 0 or (s == 0 and c == 0) then out[#out + 1] = g .. TG.Icon("piece_or", h) end
  if s > 0 then out[#out + 1] = s .. TG.Icon("piece_argent", h) end
  if c > 0 then out[#out + 1] = c .. " pc" end
  return table.concat(out, " ")
end

function TG:Date(ts)
  if not ts or ts == 0 then return "-" end
  return date("%d/%m/%Y %H:%M", ts)
end

-- Échappement pour la synchronisation
local ESC = { ["%"] = "%p", ["|"] = "%b", ["~"] = "%t", [";"] = "%s", [","] = "%c", ["\n"] = "%n", [":"] = "%d" }
local UNESC = { p = "%", b = "|", t = "~", s = ";", c = ",", n = "\n", d = ":" }
function TG.esc(s) return (tostring(s or ""):gsub("[%%|~;,\n:]", ESC)) end
function TG.unesc(s) return (tostring(s or ""):gsub("%%(%a)", UNESC)) end
function TG.split(s, sep)
  local out, i = {}, 1
  while true do
    local a, b = s:find(sep, i, true)
    if not a then out[#out + 1] = s:sub(i); break end
    out[#out + 1] = s:sub(i, a - 1)
    i = b + 1
  end
  return out
end

---------------------------------------------------------------------------
-- Accès aux données
---------------------------------------------------------------------------
function TG:Data()
  if self.testMode then return TombolaGuildeDB.test end
  return TombolaGuildeDB
end

function TG:Current() return self:Data().current end

-- Nom du joueur courant (un "Testeur" en mode test, pour jouer le rôle d'un membre)
function TG:Me()
  if self.testMode then return "Testeur" end
  return self.me
end

function TG:IsOfficer()
  if self.testMode then return true end
  if not IsInGuild or not IsInGuild() then return false end
  local _, _, rankIndex = GetGuildInfo("player")
  if rankIndex == nil then return false end
  return rankIndex <= (TombolaGuildeDB.options.officerRank or 1)
end

function TG:IsCreator(t)
  t = t or self:Current()
  return t ~= nil and t.creator == self.me
end

function TG:Counts(t)
  local v, p = 0, 0
  for _, tk in pairs(t.tickets) do v = v + tk.v; p = p + tk.p end
  return v, p
end

function TG:Pot(t)
  local v = self:Counts(t)
  return v * t.price
end

function TG:MyTickets(t, name)
  local tk = t and t.tickets[name or self:Me()]
  if tk then return tk.v, tk.p end
  return 0, 0
end

function TG:SortedNames(t, onlyValid)
  local names = {}
  for n, tk in pairs(t.tickets) do
    if not onlyValid or tk.v > 0 then names[#names + 1] = n end
  end
  table.sort(names)
  return names
end

function TG:OutstandingRefunds(t)
  local n = 0
  for _, r in ipairs(t.refunds or {}) do if not r.done then n = n + 1 end end
  return n
end

function TG:Announce(text)
  if self.testMode or not TombolaGuildeDB.options.announce then return end
  if IsInGuild and IsInGuild() then pcall(SendChatMessage, text, "GUILD") end
end

function TG:Touch(t)
  local D = self:Data()
  local now = GetServerTime()
  if t then
    t.rev = (t.rev or 0) + 1
    t.lastMod = math.max((t.lastMod or 0) + 1, now)
  end
  D.dataMod = math.max((D.dataMod or 0) + 1, now)
  if self.Broadcast then self:Broadcast() end
  self:RefreshUI()
end

function TG:RefreshUI()
  if self.UI.Refresh then self.UI.Refresh() end
end

---------------------------------------------------------------------------
-- Actions de l'organisateur
---------------------------------------------------------------------------
function TG:CanManage(t)
  t = t or self:Current()
  return t ~= nil and self:IsOfficer() and (self.testMode or t.creator == self.me)
end

function TG:CreateTombola(name, priceGold, max, desc)
  if not self:IsOfficer() then return false, "Réservé au maître de guilde et aux officiers." end
  local D = self:Data()
  if D.current then return false, "Une tombola est déjà en cours." end
  name = strtrim(name or "")
  if name == "" then return false, "Saisissez le nom de la tombola." end
  priceGold = floor(tonumber(priceGold) or 0)
  max = floor(tonumber(max) or 0)
  if priceGold < 1 then return false, "Le prix du ticket doit être d'au moins 1 po." end
  if max < 1 or max > 20 then return false, "Le nombre de tickets max doit être compris entre 1 et 20." end
  local now = GetServerTime()
  D.current = {
    id = "T" .. now .. floor(math.random() * 90 + 10),
    name = name, price = priceGold * 10000, max = max, desc = desc or "",
    creator = self.me, state = "created", createdAt = now,
    rev = 1, lastMod = now, tickets = {}, flagged = {}, refunds = {}, refSeq = 0,
  }
  self:Touch(D.current)
  return true
end

function TG:OpenTombola()
  local t = self:Current()
  if not self:CanManage(t) or t.state ~= "created" then return false end
  t.state = "open"
  t.openedAt = GetServerTime()
  self:Touch(t)
  self:Announce(string.format("La tombola « %s » est ouverte ! Ticket : %d po, %d max par joueur.", t.name, t.price / 10000, t.max))
  return true
end

function TG:CloseTombola()
  local t = self:Current()
  if not self:CanManage(t) or t.state ~= "open" then return false end
  t.state = "closed"
  t.closedAt = GetServerTime()
  self:Touch(t)
  self:Announce(string.format("La tombola « %s » est fermée. Le tirage au sort aura lieu bientôt !", t.name))
  return true
end

function TG:DrawWinner()
  local t = self:Current()
  if not self:CanManage(t) or t.state ~= "closed" then return false end
  local names = self:SortedNames(t, true)
  local total = self:Counts(t)
  if total == 0 then return false, "Aucun ticket validé : tirage impossible." end
  local pick = math.random(1, total)
  local acc = 0
  for _, n in ipairs(names) do
    acc = acc + t.tickets[n].v
    if pick <= acc then t.winner = { name = n, no = pick }; break end
  end
  t.pot = total * t.price
  t.gain = floor(t.pot / 2)
  t.guildShare = t.pot - t.gain
  t.state = "drawn"
  self:Touch(t)
  self:Announce(string.format("Tirage de « %s » : le gagnant est %s (ticket n°%d) ! Gain : %s.", t.name, t.winner.name, t.winner.no, GetCoinText and GetCoinText(t.gain, " ") or t.gain))
  return true
end

function TG:ArchiveCurrent(status)
  local D = self:Data()
  local t = D.current
  if not t then return false end
  table.insert(D.history, 1, {
    id = t.id, name = t.name, winner = t.winner and t.winner.name or "",
    gain = t.gain or 0, pot = t.pot or self:Pot(t), status = status, at = GetServerTime(),
  })
  while #D.history > 30 do table.remove(D.history) end
  D.current = nil
  D.dataMod = math.max((D.dataMod or 0) + 1, GetServerTime())
  if self.Broadcast then self:Broadcast() end
  self:RefreshUI()
  return true
end

function TG:FinishTombola()
  local t = self:Current()
  if not self:CanManage(t) or t.state ~= "drawn" then return false end
  if not (t.gainSent and t.depositDone) then return false, "Confirmez l'envoi du gain et le dépôt à la banque de guilde." end
  if self:OutstandingRefunds(t) > 0 then return false, "Des remboursements restent à effectuer." end
  return self:ArchiveCurrent("Clôturée")
end

function TG:AddRefund(t, name, amount, kind, reason)
  t.refSeq = (t.refSeq or 0) + 1
  t.refunds[#t.refunds + 1] = { id = t.refSeq, name = name, amount = amount, kind = kind, reason = reason, done = false }
end

function TG:CancelTombola()
  local t = self:Current()
  if not self:CanManage(t) or not (t.state == "created" or t.state == "open" or t.state == "closed") then return false end
  for _, n in ipairs(self:SortedNames(t, true)) do
    local tk = t.tickets[n]
    if tk.v > 0 then self:AddRefund(t, n, tk.v * t.price, "send", "Tombola annulée") end
    tk.v = 0
  end
  for _, tk in pairs(t.tickets) do tk.p = 0 end
  t.state = "cancelled"
  self:Touch(t)
  if self:OutstandingRefunds(t) == 0 then self:ArchiveCurrent("Annulée") end
  return true
end

function TG:ArchiveCancelled()
  local t = self:Current()
  if not self:CanManage(t) or t.state ~= "cancelled" then return false end
  if self:OutstandingRefunds(t) > 0 then return false, "Des remboursements restent à effectuer." end
  return self:ArchiveCurrent("Annulée")
end

-- Gestion des tickets
local function Ticket(t, name)
  local tk = t.tickets[name]
  if not tk then tk = { v = 0, p = 0 }; t.tickets[name] = tk end
  return tk
end

function TG:ValidatePending(name, n)
  local t = self:Current()
  if not self:CanManage(t) or not (t.state == "open" or t.state == "closed") then return false end
  local tk = t.tickets[name]
  if not tk or tk.p == 0 then return false end
  n = math.min(n or tk.p, tk.p)
  tk.p = tk.p - n
  tk.v = tk.v + n
  self:Touch(t)
  return true
end

function TG:RejectPending(name)
  local t = self:Current()
  if not self:CanManage(t) then return false end
  local tk = t.tickets[name]
  if not tk or tk.p == 0 then return false end
  tk.p = 0
  if tk.v == 0 then t.tickets[name] = nil end
  self:Touch(t)
  return true
end

function TG:CancelValid(name)
  local t = self:Current()
  if not self:CanManage(t) or not (t.state == "open" or t.state == "closed") then return false end
  local tk = t.tickets[name]
  if not tk or tk.v == 0 then return false end
  tk.v = tk.v - 1
  if tk.v == 0 and tk.p == 0 then t.tickets[name] = nil end
  self:AddRefund(t, name, t.price, "send", "Ticket annulé")
  self:Touch(t)
  return true
end

-- Ajoute des tickets en attente (demande d'achat reçue)
function TG:AddPending(name, qty)
  local t = self:Current()
  if not t or t.state ~= "open" or name == t.creator then return false end
  local tk = Ticket(t, name)
  if tk.v + tk.p + qty > t.max then
    if tk.v == 0 and tk.p == 0 then t.tickets[name] = nil end
    return false
  end
  tk.p = tk.p + qty
  return true
end

---------------------------------------------------------------------------
-- Sérialisation (synchronisation entre joueurs)
---------------------------------------------------------------------------
function TG:Serialize()
  local D = TombolaGuildeDB
  local esc = TG.esc
  local a, b, c = "", "", ""
  local t = D.current
  if t then
    local w = t.winner
    a = table.concat({
      t.id, esc(t.name), t.price, t.max, esc(t.desc), esc(t.creator), t.state,
      t.createdAt or 0, t.openedAt or 0, t.closedAt or 0, t.rev or 1, t.lastMod or 0,
      esc(w and w.name or ""), w and w.no or 0, t.gainSent and 1 or 0, t.depositDone and 1 or 0,
      t.pot or 0, t.gain or 0,
    }, ",")
    local tk = {}
    for name, v in pairs(t.tickets) do tk[#tk + 1] = esc(name) .. ":" .. v.v .. ":" .. v.p end
    b = table.concat(tk, ";")
  end
  local h = {}
  for i, e in ipairs(D.history) do
    if i > 10 then break end
    h[#h + 1] = table.concat({ esc(e.id), esc(e.name), esc(e.winner), e.gain or 0, e.pot or 0, esc(e.status), e.at or 0 }, ",")
  end
  c = table.concat(h, ";")
  return "V1|" .. (D.dataMod or 0) .. "|" .. a .. "|" .. b .. "|" .. c
end

function TG:Deserialize(str)
  local unesc = TG.unesc
  local p = TG.split(str, "|")
  if p[1] ~= "V1" or #p < 5 then return nil end
  local out = { mod = tonumber(p[2]) or 0, history = {} }
  if p[3] ~= "" then
    local f = TG.split(p[3], ",")
    if #f < 18 then return nil end
    local t = {
      id = f[1], name = unesc(f[2]), price = tonumber(f[3]), max = tonumber(f[4]), desc = unesc(f[5]),
      creator = unesc(f[6]), state = f[7], createdAt = tonumber(f[8]), openedAt = tonumber(f[9]),
      closedAt = tonumber(f[10]), rev = tonumber(f[11]), lastMod = tonumber(f[12]),
      gainSent = f[15] == "1", depositDone = f[16] == "1", pot = tonumber(f[17]), gain = tonumber(f[18]),
      tickets = {}, flagged = {}, refunds = {}, refSeq = 0,
    }
    if t.openedAt == 0 then t.openedAt = nil end
    if t.closedAt == 0 then t.closedAt = nil end
    if f[13] ~= "" then t.winner = { name = unesc(f[13]), no = tonumber(f[14]) } end
    if t.gain and t.pot then t.guildShare = t.pot - t.gain end
    if p[4] ~= "" then
      for _, e in ipairs(TG.split(p[4], ";")) do
        local x = TG.split(e, ":")
        if #x == 3 then t.tickets[unesc(x[1])] = { v = tonumber(x[2]) or 0, p = tonumber(x[3]) or 0 } end
      end
    end
    out.current = t
  end
  if p[5] ~= "" then
    for _, e in ipairs(TG.split(p[5], ";")) do
      local x = TG.split(e, ",")
      if #x >= 7 then
        out.history[#out.history + 1] = { id = unesc(x[1]), name = unesc(x[2]), winner = unesc(x[3]),
          gain = tonumber(x[4]) or 0, pot = tonumber(x[5]) or 0, status = unesc(x[6]), at = tonumber(x[7]) or 0 }
      end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Initialisation
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    TombolaGuildeDB = TombolaGuildeDB or {}
    CopyDefaults(TombolaGuildeDB, DEFAULTS)
  elseif event == "PLAYER_LOGIN" then
    TG.me = UnitName("player")
    -- le mode test ne persiste jamais d'une session à l'autre
    TG.testMode = false
    if TG.OnLogin then TG:OnLogin() end
  end
end)

SLASH_TOMBOLA1 = "/tombola"
SlashCmdList["TOMBOLA"] = function(msg)
  msg = strtrim((msg or ""):lower())
  if msg == "test" then
    TG:SetTestMode(not TG.testMode)
  elseif msg == "test reset" then
    TombolaGuildeDB.test = { history = {}, handled = {}, dataMod = 0 }
    TG:Msg("Données de test réinitialisées.")
    TG:RefreshUI()
  elseif msg == "options" or msg == "option" then
    TG:OpenOptions()
  elseif msg == "aide" or msg == "help" or msg == "?" then
    TG:Msg("/tombola : ouvrir ou fermer la fenêtre · /tombola options · /tombola test (simulation) · /tombola test reset")
  else
    TG.UI.Toggle()
  end
end
