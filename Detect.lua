-- KODE PvP - Deteccion de duelos, muertes y victorias
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local D = {}
ns.Detect = D

local PROX_RANGE = 50        -- yardas: distancia maxima para contar como participante
local PROX_TIME = 6          -- segundos de margen al comparar posiciones
local POS_KEEP = 24 * 3600   -- historial de posicion: 24 h
local POS_MAX = 20000
local DEATH_KEEP = 48 * 3600
local ENEMY_WINDOW = 60      -- enemigos vistos en el ultimo minuto

local inCombat, lastCombatEnd = false, 0
local plateAlive = {}   -- enemigo -> ts en que lo vi vivo en su placa
local recentTarget = {} -- enemigo -> ts en que fue mi objetivo
local checkPlateDeath   -- (se define mas abajo)
D.recentPlayers = {}         -- clave personaje -> instantanea (cualquier jugador visto)

---------------------------------------------------------------------------
-- Jugadores vistos (objetivo, raton, placas de nombre)
---------------------------------------------------------------------------
local function snapshot(unit)
  local ok, exists = ns.try(UnitExists, unit)
  if not ok or not ns.isTrue(exists) then return nil end
  local okP, isP = ns.try(UnitIsPlayer, unit)
  if not okP or not ns.isTrue(isP) then return nil end
  local _, name, realm = ns.try(UnitName, unit)
  name, realm = ns.S(name), ns.S(realm)
  if name == "" then return nil end
  local s = { char = realm ~= "" and (name .. "-" .. realm) or name }
  local okL, lvl = ns.try(UnitLevel, unit); s.lvl = okL and tonumber(ns.S(lvl)) or nil
  if s.lvl and s.lvl <= 0 then s.lvl = nil end
  local okC, _, cls = ns.try(UnitClass, unit); s.class = okC and ns.S(cls) or ""
  local okF, fac = ns.try(UnitFactionGroup, unit); s.fac = okF and ns.S(fac) or ""
  local okD, dead = ns.try(UnitIsDeadOrGhost, unit); s.dead = okD and ns.isTrue(dead)
  s.ts = ns.now()
  s.key = ns.charKey(s.char)
  return s
end

D.snapshot = snapshot

D.attackers = {} -- clave -> ts: enemigos vistos con su objetivo puesto en mi

local function notePlayer(unit)
  local s = snapshot(unit)
  if s and s.key ~= ns.me.key then
    D.recentPlayers[s.key] = s
    -- ¿Me tiene de objetivo? (objetivo del objetivo)
    if s.fac ~= "" and s.fac ~= ns.me.fac then
      local ok, isMe = ns.try(UnitIsUnit, unit .. "target", "player")
      if ok and ns.isTrue(isMe) then D.attackers[s.key] = s.ts end
    end
    ns.fire("P_SEEN", s, unit)
  end
  return s
end

local function recentEnemies(window)
  local out, now = {}, ns.now()
  for _, s in pairs(D.recentPlayers) do
    if s.fac ~= "" and s.fac ~= ns.me.fac and now - s.ts <= (window or ENEMY_WINDOW) then
      out[#out + 1] = s
    end
  end
  table.sort(out, function(a, b) return a.ts > b.ts end)
  return out
end
D.recentEnemies = recentEnemies

ns.on("UPDATE_MOUSEOVER_UNIT", function() notePlayer("mouseover") end)
ns.on("NAME_PLATE_UNIT_ADDED", function(unit) notePlayer(unit) end)

---------------------------------------------------------------------------
-- Objetivo: detectar que un jugador enemigo seleccionado muere
---------------------------------------------------------------------------
local target -- { snap, aliveSeen, reported }

ns.on("PLAYER_TARGET_CHANGED", function()
  local s = notePlayer("target")
  if s then
    if s.key then recentTarget[s.key] = ns.now() end
    target = { snap = s, aliveSeen = not s.dead, reported = false }
  else
    target = nil
  end
end)

local function checkTarget()
  if not target or target.reported then return end
  local ok, dead = ns.try(UnitIsDeadOrGhost, "target")
  if not ok or ns.isSecret(dead) then return end
  if not dead then target.aliveSeen = true; return end
  if not target.aliveSeen then return end
  target.reported = true
  local s = target.snap
  ns.dbg("OBJETIVO", "Ha muerto mi objetivo " .. s.char .. " (" .. s.fac .. ")")
  local recentCombat = inCombat or (ns.now() - lastCombatEnd <= 10)
  if s.fac ~= "" and s.fac ~= ns.me.fac and recentCombat and not ns.inInstance() then
    ns.Ledger.create("K", { vchar = s.char, how = "target", char = ns.me.char, lvl = ns.me.lvl, fac = ns.me.fac,
      vlvl = s.lvl, vclass = s.class })
    ns.fire("P_KILL", s, "target")
  end
end

---------------------------------------------------------------------------
-- Mensaje de muerte con honor
---------------------------------------------------------------------------
local function fmtToPattern(fmt)
  if type(fmt) ~= "string" or ns.isSecret(fmt) then return nil end
  local order, idx = {}, 0
  local p = fmt:gsub("%%(%d?)%$?([sd])", function(n, t)
    idx = idx + 1
    order[#order + 1] = tonumber(n) or idx
    return t == "d" and "\002" or "\001"
  end)
  p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("\001", "(.+)")
  p = p:gsub("\002", "(%%d+)")
  return "^" .. p .. "$", order
end

local function matchFmt(msg, fmt)
  local pat, order = fmtToPattern(fmt)
  if not pat then return nil end
  local caps = { msg:match(pat) }
  if #caps == 0 then return nil end
  local res = {}
  for i, c in ipairs(caps) do res[order[i] or i] = c end
  return res
end
D.matchFmt = matchFmt

ns.on("CHAT_MSG_COMBAT_HONOR_GAIN", function(msg)
  if ns.isSecret(msg) or type(msg) ~= "string" then
    ns.dbg("HONOR", "Mensaje de honor no legible")
    return
  end
  ns.dbg("HONOR", msg)
  if ns.inInstance() then return end
  -- Se guardan los ultimos mensajes de honor (para revisar el formato de Forever)
  ns.db.honorLog = ns.db.honorLog or {}
  table.insert(ns.db.honorLog, 1, msg)
  while #ns.db.honorLog > 10 do table.remove(ns.db.honorLog) end
  for _, g in ipairs({ "COMBATLOG_HONORGAIN", "COMBATLOG_HONORGAIN_NO_RANK", "COMBATLOG_HONORGAIN_EXHAUSTION1" }) do
    local r = matchFmt(msg, _G[g])
    if r and r[1] then
      local vchar = ns.charDisplay(r[1])
      local snap = D.recentPlayers[ns.charKey(vchar) or ""] or { char = vchar, key = ns.charKey(vchar), fac = "" }
      D.addKill(snap, "honor")
      return
    end
  end
  -- Formato desconocido: buscar en el mensaje el nombre de un enemigo visto hace poco
  local now, best = ns.now(), nil
  for _, s in pairs(D.recentPlayers) do
    if s.fac ~= "" and s.fac ~= ns.me.fac and now - s.ts <= 120 then
      local name = ns.charName(s.char)
      if name and name ~= "" and msg:find(name, 1, true) and (not best or s.ts > best.ts) then best = s end
    end
  end
  -- Sin nombre en el mensaje: el enemigo que acaba de morir cerca, o mi objetivo / quien me atacaba
  if not best then
    for _, s in pairs(D.recentPlayers) do
      if s.fac ~= "" and s.fac ~= ns.me.fac and s.dead and now - s.ts <= 15 and (not best or s.ts > best.ts) then best = s end
    end
  end
  if not best then
    local bt = 0
    for key, t in pairs(recentTarget) do
      local s = D.recentPlayers[key]
      if s and s.fac ~= "" and s.fac ~= ns.me.fac and now - t <= 30 and t > bt then best, bt = s, t end
    end
    if not best then -- solo si no habia objetivo: quien me estaba atacando
      for key, t in pairs(D.attackers) do
        local s = D.recentPlayers[key]
        if s and now - t <= 30 and t > bt then best, bt = s, t end
      end
    end
  end
  if best then D.addKill(best, "honor") end
end)

---------------------------------------------------------------------------
-- Duelos
---------------------------------------------------------------------------
ns.on("CHAT_MSG_SYSTEM", function(msg)
  if ns.isSecret(msg) or type(msg) ~= "string" then return end
  local r = matchFmt(msg, DUEL_WINNER_KNOCKOUT) or matchFmt(msg, DUEL_WINNER_RETREAT)
  if not r or not r[1] or not r[2] then return end
  local wkey, lkey = ns.charKey(r[1]), ns.charKey(r[2])
  local me = ns.me
  -- El mensaje puede traer "Nombre Reino" o solo "Nombre"
  local function isMe(k, raw) return k == me.key or ns.charName(raw) == me.name and not raw:find(T("[%s%-]")) end
  local iWin, iLose = isMe(wkey, r[1]), isMe(lkey, r[2])
  ns.dbg("DUELO", msg)
  if not iWin and not iLose then return end
  local opp = D.recentPlayers[iWin and lkey or wkey]
  local function side(win)
    if (win and iWin) or (not win and iLose) then return me.char, me.lvl, me.class end
    local raw = win and r[1] or r[2]
    return (opp and opp.char) or ns.charDisplay(raw), opp and opp.lvl, opp and opp.class
  end
  local wc, wl, wcl = side(true)
  local lc, ll, lcl = side(false)
  ns.Ledger.create("U", { wchar = wc, wlvl = wl, wclass = wcl, lchar = lc, llvl = ll, lclass = lcl, zone = me.zone })
end)

---------------------------------------------------------------------------
-- Combate e historial de posicion (solo en combate, para confirmar muertes)
---------------------------------------------------------------------------
ns.on("PLAYER_REGEN_DISABLED", function() inCombat = true end)
ns.on("PLAYER_REGEN_ENABLED", function() inCombat = false; lastCombatEnd = ns.now() end)

local function samplePosition()
  if not ns.ready then return end
  local now = ns.now()
  if not inCombat and now - lastCombatEnd > 10 then return end
  if ns.inInstance() then return end
  local x, y, inst = ns.worldPos()
  if not x then return end
  local pos = ns.db.pos
  local last = pos[#pos]
  if last and last.ts == now then return end
  pos[#pos + 1] = { ts = now, x = x, y = y, i = inst, c = ns.me.char, l = ns.me.lvl, f = ns.me.fac }
end

local function prune()
  local db, now = ns.db, ns.now()
  local keep = {}
  for _, p in ipairs(db.pos) do
    if now - p.ts <= POS_KEEP then keep[#keep + 1] = p end
  end
  while #keep > POS_MAX do table.remove(keep, 1) end
  db.pos = keep
  local deaths = {}
  for _, d in ipairs(db.localDeaths) do
    if now - d.ts <= DEATH_KEEP then deaths[#deaths + 1] = d end
  end
  db.localDeaths = deaths
  for id, t in pairs(db.evalDeaths) do
    if now - t > 3 * 24 * 3600 then db.evalDeaths[id] = nil end
  end
end

function D.combatRecent(secs)
  return inCombat or (ns.now() - lastCombatEnd <= (secs or 10))
end

local function scanNameplates()
  if not C_NamePlate or not C_NamePlate.GetNamePlates then return end
  local ok, plates = pcall(C_NamePlate.GetNamePlates)
  if not ok or type(plates) ~= "table" then return end
  for _, np in ipairs(plates) do
    local unit = np.namePlateUnitToken or (np.UnitFrame and np.UnitFrame.unit)
    if unit then notePlayer(unit); checkPlateDeath(unit) end
  end
end

---------------------------------------------------------------------------
-- Muerte propia
---------------------------------------------------------------------------
local lastDeath = 0

local function publishDeath(d)
  if d.published then return end
  local r = ns.Ledger.create("D", {
    char = d.char, lvl = d.lvl, class = d.class, fac = d.fac, zone = d.zone,
    x = d.x, y = d.y, inst = d.inst, enemies = d.enemies,
  }, d.ts)
  if r then d.published = r.id end
end

ns.on("PLAYER_DEAD", function()
  local now = ns.now()
  if now - lastDeath < 5 then return end -- el evento puede llegar repetido
  lastDeath = now
  if ns.inInstance() then return end
  local me = ns.me
  local x, y, inst = ns.worldPos()
  local names = {}
  for i, s in ipairs(recentEnemies()) do
    if i > 6 then break end
    names[#names + 1] = ns.charName(s.char)
  end
  local d = {
    ts = now, char = me.char, lvl = me.lvl, class = me.class, fac = me.fac, zone = me.zone,
    x = x, y = y, inst = inst, enemies = table.concat(names, " "),
  }
  table.insert(ns.db.localDeaths, d)
  ns.dbg("MUERTE", string.format("%s en %s (%s,%s) enemigos: %s", me.char, me.zone, ns.S(x), ns.S(y), d.enemies))
  -- Se publica si habia enemigos cerca; si no, se guarda por si alguien la reclama
  if #names > 0 then publishDeath(d) end
  ns.fire("P_DEATH", d)
end)

---------------------------------------------------------------------------
-- Cruce por proximidad: ¿estaba yo cerca y en combate cuando murio X?
---------------------------------------------------------------------------
local function hasMyKill(vkey, ts)
  for _, r in pairs(ns.db.recs) do
    if r.t == "K" and ns.authorOf(r.id) == ns.me.tag and ns.charKey(r.vchar) == vkey
      and math.abs(r.ts - ts) <= 60 then
      return true
    end
  end
  return false
end

-- Crea mi prueba de asesinato si no tengo ya una de ese enemigo en el ultimo minuto
local function addKill(snap, how)
  if not snap or not snap.char or ns.inInstance() then return false end
  local key = snap.key or ns.charKey(snap.char)
  if not key or hasMyKill(key, ns.now()) then return false end
  ns.Ledger.create("K", { vchar = snap.char, how = how, char = ns.me.char, lvl = ns.me.lvl, fac = ns.me.fac,
    vlvl = snap.lvl, vclass = snap.class })
  ns.fire("P_KILL", snap, how)
  return true
end
D.addKill = addKill

-- ¿Va este personaje en mi grupo o banda?
local function inMyGroup(char)
  if not char then return false end
  local name = ns.charName(char)
  for _, n in ipairs({ char, name }) do
    local okP, inP = ns.try(UnitInParty, n)
    if okP and ns.isTrue(inP) then return true end
    local okR, inR = ns.try(UnitInRaid, n)
    if okR and ns.truthy(inR) then return true end
  end
  return false
end

-- Asesinato en grupo: si un companero de grupo con el addon registra un asesinato
-- y yo estaba en combate, el asesinato tambien es mio (los dos lo hemos matado).
local function onGroupKill(r)
  if r.t ~= "K" or r.death or ns.authorOf(r.id) == ns.me.tag then return end
  if r.how == "group" then return end -- no encadenar
  if ns.now() - (r.ts or 0) > 120 then return end -- solo asesinatos de ahora
  if r.fac and r.fac ~= "" and r.fac ~= ns.me.fac then return end
  if not inMyGroup(r.char) then return end
  local recentCombat = inCombat or (ns.now() - lastCombatEnd <= 30)
  if not recentCombat then return end
  local key = ns.charKey(r.vchar or "")
  local snap = (key and D.recentPlayers[key]) or { char = r.vchar, key = key, lvl = r.vlvl, class = r.vclass, fac = "" }
  if not snap.lvl then snap.lvl = r.vlvl end
  addKill(snap, "group")
end
D.onGroupKill = onGroupKill

-- Enemigos vistos en las placas que mueren delante de mi mientras peleo: cuenta si
-- me estaban atacando o eran mi objetivo hace poco (sin registro de combate no se
-- sabe quien da el golpe final).
checkPlateDeath = function(unit)
  local okP, isP = ns.try(UnitIsPlayer, unit)
  if not okP or not ns.isTrue(isP) then return end
  local s = snapshot(unit)
  if not s or s.fac == "" or s.fac == ns.me.fac then return end
  if not s.dead then plateAlive[s.key] = ns.now(); return end
  local alive = plateAlive[s.key]
  if not alive or ns.now() - alive > 10 then return end
  plateAlive[s.key] = nil
  local recentCombat = inCombat or (ns.now() - lastCombatEnd <= 10)
  if not recentCombat then return end
  local mine = (D.attackers[s.key] and ns.now() - D.attackers[s.key] <= 30)
    or (recentTarget[s.key] and ns.now() - recentTarget[s.key] <= 30)
  if mine then addKill(s, "near") end
end
D.checkPlateDeath = checkPlateDeath

function D.evaluateDeath(r)
  local db = ns.db
  if r.t ~= "D" or db.evalDeaths[r.id] then return end
  if ns.authorOf(r.id) == ns.me.tag then return end
  if ns.now() - r.ts > POS_KEEP then return end
  db.evalDeaths[r.id] = ns.now()
  if not r.x or not r.y then return end
  local best, bestDist
  for i = #db.pos, 1, -1 do
    local p = db.pos[i]
    if p.ts < r.ts - PROX_TIME then break end
    if p.ts <= r.ts + PROX_TIME and p.i == r.inst and p.f ~= r.fac then
      local dist = math.sqrt((p.x - r.x) ^ 2 + (p.y - r.y) ^ 2)
      if not bestDist or dist < bestDist then best, bestDist = p, dist end
    end
  end
  if not best or bestDist > PROX_RANGE then return end
  if hasMyKill(ns.charKey(r.char), r.ts) then return end -- ya lo detecte por honor u objetivo
  ns.dbg("PROXIMIDAD", string.format("Estaba a %.0f m de %s al morir", bestDist, r.char))
  ns.Ledger.create("K", {
    vchar = r.char, death = r.id, how = "prox", char = best.c, lvl = best.l, fac = best.f,
    dist = math.floor(bestDist + 0.5),
  })
end

---------------------------------------------------------------------------
-- Reclamaciones contra mi: marcar "visto" y aportar mi muerte como prueba
---------------------------------------------------------------------------
function D.onClaim(r)
  local me = ns.me
  if r.t ~= "M" or r.vtag ~= me.tag or r.how == "duel" then return end
  if r.fac and r.fac == me.fac then return end -- mundo abierto solo contra la otra faccion
  for _, v in pairs(ns.db.recs) do
    if v.t == "V" and v.claim == r.id and ns.authorOf(v.id) == me.tag then return end
  end
  ns.Ledger.create("V", { claim = r.id, verdict = "S", char = me.char, lvl = me.lvl })
  -- Si mori poco antes de la reclamacion, publico esa muerte (sirve de prueba)
  for i = #ns.db.localDeaths, 1, -1 do
    local d = ns.db.localDeaths[i]
    if d.ts >= r.ts - 900 and d.ts <= r.ts + 60 then
      publishDeath(d)
      break
    end
  end
  ns.notify("claims", string.format(T("|cffffff00%s|r dice que te ha vencido. Escribe |cffffff00/kpvp|r para aceptarlo o rechazarlo."), ns.short(ns.authorOf(r.id))))
end

-- Alguien dice que me ha matado (honor/objetivo): si mori en ese momento
-- y no publique la muerte (no vi enemigos), la publico ahora como prueba
function D.onKill(r)
  if r.t ~= "K" or r.death or ns.charKey(r.vchar) ~= ns.me.key then return end
  for i = #ns.db.localDeaths, 1, -1 do
    local d = ns.db.localDeaths[i]
    if math.abs(d.ts - r.ts) <= 30 then publishDeath(d); return end
  end
end

ns.listen("RECORDS_ADDED", function(recs)
  if not ns.ready then return end
  for _, r in ipairs(recs) do
    if r.t == "D" then D.evaluateDeath(r)
    elseif r.t == "M" then D.onClaim(r)
    elseif r.t == "K" then D.onKill(r); onGroupKill(r) end
  end
end)

ns.listen("READY", function()
  prune()
  -- Repasa registros que quiza llegaron antes de tener mi historial cargado
  C_Timer.After(10, function()
    for _, r in pairs(ns.db.recs) do
      if r.t == "D" then D.evaluateDeath(r) elseif r.t == "M" then D.onClaim(r) end
    end
  end)
  C_Timer.NewTicker(1, function()
    samplePosition()
    if inCombat then scanNameplates() end
  end)
  C_Timer.NewTicker(0.5, checkTarget)
  C_Timer.NewTicker(600, prune)
end)
end) -- ns.defer
