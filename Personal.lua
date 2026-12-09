-- KODE PvP - Capa personal: tus combates contra cualquier jugador enemigo,
-- tenga o no el addon. Todo se guarda en tu ordenador; solo se comparte un
-- resumen (estadisticas "declaradas") si lo permites.
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local P = {}
ns.Personal = P

local KILL_DEDUPE = 15     -- un mismo asesinato puede llegar por objetivo y por honor
local DEATH_WINDOW = 20    -- enemigos vistos en los ultimos 20 s cuentan para tu muerte
local MAX_EVENTS = 500

P.session = { kills = 0, deaths = 0, revenges = 0, start = 0, best = 0, streak = 0 }
local lastKill, lastAlert = {}, {}

local function newPersonal()
  return { kills = 0, deaths = 0, streak = 0, best = 0, revenges = 0,
    byZone = {}, byClass = {}, opp = {}, events = {} }
end

-- Se crea al primer uso (otros modulos pueden consultarla antes de READY)
-- Un historial por tipo de reino (PvP / PvE): son comunidades separadas
local function db()
  local key = (ns.me.rt == "pve") and "personalPve" or "personal"
  if P.checkedKey ~= key then P.checked = nil; P.checkedKey = key end
  local p = ns.db[key]
  if not p then p = newPersonal(); ns.db[key] = p end
  if not P.checked then
    for k, v in pairs(newPersonal()) do if p[k] == nil then p[k] = v end end
    P.checked = true
  end
  return p
end

function P.data() return db() end

local function opponent(snap)
  local key = snap.key or ns.charKey(snap.char)
  if not key then return nil end
  local o = db().opp[key]
  if not o then o = { char = ns.charDisplay(snap.char), kills = 0, deaths = 0 }; db().opp[key] = o end
  if snap.class and snap.class ~= "" then o.class = snap.class end
  if snap.lvl then o.lvl = snap.lvl end
  if snap.fac and snap.fac ~= "" then o.fac = snap.fac end
  o.last = ns.now()
  return o, key
end

local function bump(tbl, key, field)
  if not key or key == "" then return end
  tbl[key] = tbl[key] or { k = 0, d = 0 }
  tbl[key][field] = tbl[key][field] + 1
end

local function pushEvent(e)
  local ev = db().events
  ev[#ev + 1] = e
  while #ev > MAX_EVENTS do table.remove(ev, 1) end
end

---------------------------------------------------------------------------
-- Asesinatos
---------------------------------------------------------------------------
function P.onKill(snap, how)
  if not snap or not snap.char then return end
  local now = ns.now()
  local o, key = opponent(snap)
  if not o then return end
  if lastKill[key] and now - lastKill[key] < KILL_DEDUPE then return end
  lastKill[key] = now
  local p, s = db(), P.session
  p.kills = p.kills + 1
  p.streak = p.streak + 1
  if p.streak > p.best then p.best = p.streak end
  s.kills = s.kills + 1
  s.streak = s.streak + 1
  if s.streak > s.best then s.best = s.streak end
  o.kills = o.kills + 1
  o.lastKill = now
  bump(p.byZone, ns.me.zone, "k")
  bump(p.byClass, o.class, "k")
  local revenge = false
  if o.lastDeathBy and now - o.lastDeathBy <= ns.cfg("revengeHours") * 3600 then
    revenge = true
    o.lastDeathBy = nil
    p.revenges = p.revenges + 1
    s.revenges = s.revenges + 1
  end
  local kos = ns.db.kos[key] ~= nil
  pushEvent({ t = "K", ts = now, char = o.char, lvl = o.lvl, class = o.class, zone = ns.me.zone, how = how, revenge = revenge })
  local extra = {}
  if revenge then extra[#extra + 1] = T("|cff00ff00¡venganza!|r") end
  if kos then extra[#extra + 1] = T("|cffff8000estaba en tu lista|r") end
  ns.notify("kills", string.format(T("Has matado a |cffffff00%s|r. Racha: %d%s"), o.char, p.streak,
    #extra > 0 and (" · " .. table.concat(extra, " · ")) or ""))
  ns.fire("P_UPDATE")
  ns.fire("P_KILL_DONE", { char = o.char, key = key, streak = p.streak, revenge = revenge, kos = kos })
end

---------------------------------------------------------------------------
-- Muertes: el juego no dice quien te mato; se deduce
---------------------------------------------------------------------------
local function guessKiller(now)
  local D = ns.Detect
  local cands = {}
  for key, s in pairs(D.recentPlayers) do
    if s.fac ~= "" and s.fac ~= ns.me.fac and now - s.ts <= DEATH_WINDOW then cands[#cands + 1] = s end
  end
  if #cands == 0 then return nil, {} end
  -- 1) quien me tenia de objetivo mas recientemente, 2) mi objetivo, 3) el ultimo visto
  local best, bestScore
  local okT, tname, trealm = ns.try(UnitName, "target")
  local tkey
  if okT and ns.S(tname) ~= "" then
    tkey = ns.charKey(ns.S(trealm) ~= "" and (ns.S(tname) .. "-" .. ns.S(trealm)) or ns.S(tname))
  end
  for _, s in ipairs(cands) do
    local score = s.ts
    if D.attackers[s.key] and now - D.attackers[s.key] <= DEATH_WINDOW then score = score + 1000 end
    if tkey and s.key == tkey then score = score + 500 end
    if not bestScore or score > bestScore then best, bestScore = s, score end
  end
  local others = {}
  for _, s in ipairs(cands) do if s ~= best then others[#others + 1] = ns.fullName(s.char) end end
  return best, others
end

function P.onDeath(d)
  local now = ns.now()
  if not ns.Detect.combatRecent(15) then return end
  local killer, others = guessKiller(now)
  if not killer then return end -- muerte contra PNJ u otra causa
  local p, s = db(), P.session
  p.deaths = p.deaths + 1
  p.streak = 0
  s.deaths = s.deaths + 1
  s.streak = 0
  local o, key = opponent(killer)
  o.deaths = o.deaths + 1
  o.lastDeathBy = now
  bump(p.byZone, ns.me.zone, "d")
  bump(p.byClass, o.class, "d")
  local sure = ns.Detect.attackers[killer.key] and (now - ns.Detect.attackers[killer.key] <= DEATH_WINDOW)
  pushEvent({ t = "D", ts = now, char = o.char, lvl = o.lvl, class = o.class, zone = ns.me.zone,
    others = table.concat(others, " "), sure = sure and true or false })
  local added = false
  if ns.db.settings.kosAuto ~= false and not ns.db.kos[key] then
    ns.db.kos[key] = { char = o.char, added = now, auto = true }
    added = true
  end
  ns.notify("kills", string.format(T("Te ha matado |cffffff00%s|r%s%s%s"), o.char,
    sure and "" or T(" (probablemente)"),
    #others > 0 and (T(" con ") .. table.concat(others, ", ")) or "",
    added and T(". Añadido a tu lista de matar a la vista.") or "."))
  ns.fire("P_UPDATE")
end

---------------------------------------------------------------------------
-- Lista "matar a la vista"
---------------------------------------------------------------------------
function P.kosAdd(char, info)
  local key = ns.charKey(char)
  if not key then return false end
  ns.db.kos[key] = { char = ns.charDisplay(char), added = ns.now(), auto = false }
  if info then
    opponent({ char = char, key = key, class = info.class, lvl = info.lvl, fac = info.fac })
  end
  ns.fire("P_UPDATE")
  return true
end

function P.kosRemove(key)
  ns.db.kos[key] = nil
  ns.fire("P_UPDATE")
end

local function alert(s)
  local now = ns.now()
  if lastAlert[s.key] and now - lastAlert[s.key] < ns.cfg("kosAlertEvery") then return end
  lastAlert[s.key] = now
  local o = db().opp[s.key]
  local text = string.format(T("¡%s está cerca!%s"), ns.fullName(s.char),
    (o and o.deaths > 0) and (T(" Te ha matado ") .. o.deaths .. (o.deaths == 1 and T(" vez.") or T(" veces."))) or "")
  ns.notify("kos", "|cffff2020" .. text .. "|r", s.key)
  if ns.db.settings.kosSound ~= false then
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
  end
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, T("KODE PvP: ") .. text, ChatTypeInfo and ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 0.2, b = 0.2 })
  end
end

ns.listen("P_SEEN", function(s)
  if not ns.ready or not ns.db.kos[s.key] or s.dead then return end
  if s.fac == "" or s.fac == ns.me.fac or ns.inInstance() then return end
  if ns.db.settings.kosAlert == false then return end
  if ns.Economy and ns.Economy.shielded(s.char) then return end
  alert(s)
end)

---------------------------------------------------------------------------
-- Resumenes
---------------------------------------------------------------------------
function P.summary()
  local p = db()
  local nem, fav
  for key, o in pairs(p.opp) do
    if o.deaths > 0 and (not nem or o.deaths > nem.deaths) then nem = o end
    if o.kills > 0 and (not fav or o.kills > fav.kills) then fav = o end
  end
  return { kills = p.kills, deaths = p.deaths, best = p.best, streak = p.streak, revenges = p.revenges,
    nemesis = nem, favorite = fav }
end

-- Lo que se comparte con los demas (estadisticas declaradas)
function P.declared()
  if ns.db.settings.shareStats == false then return nil end
  local p = db()
  return p.kills, p.deaths, p.best
end

function P.sessionText()
  local s = P.session
  return string.format(T("Hoy: %d asesinatos, %d muertes%s%s"), s.kills, s.deaths,
    s.revenges > 0 and (", " .. s.revenges .. (s.revenges == 1 and T(" venganza") or T(" venganzas"))) or "",
    s.best > 1 and (T(", mejor racha ") .. s.best) or "")
end

---------------------------------------------------------------------------
-- Arranque
---------------------------------------------------------------------------
ns.listen("READY", function()
  db()
  ns.db.kos = ns.db.kos or {}
  P.session.start = ns.now()
end)
ns.listen("P_KILL", function(snap, how) P.onKill(snap, how) end)
ns.listen("P_DEATH", function(d) P.onDeath(d) end)
end) -- ns.defer
