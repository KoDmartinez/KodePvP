-- KODE PvP - Radar: posicion de los aliados, avistamientos de enemigos,
-- presencia por zona (para el control de territorio) y pines en el mapa.
-- La posicion solo se envia a jugadores de tu faccion, nunca al enemigo.
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local R = {}
ns.Radar = R

local SIGHT_RESEND = 10        -- (0.17.5) mientras se le sigue viendo, se actualiza cada 10 s
local PRESENCE_FLUSH = 30 * 60 -- se publica la presencia cada 30 min o al cambiar de zona

R.allies = {}     -- tag -> { char, class, lvl, map, x, y, zone, ts, exact }
R.sightings = {}  -- clave enemigo -> { char, class, lvl, map, x, y, zone, ts, by }
local lastSent = {}

local function S(v) return ns.S(v) end
local function now() return ns.now() end

-- Posicion en el mapa de zona (coordenadas 0-1)
function R.mapPos()
  local ok, mapID = ns.try(C_Map and C_Map.GetBestMapForUnit, "player")
  if not ok or type(mapID) ~= "number" or ns.isSecret(mapID) then return nil end
  local ok2, pos = ns.try(C_Map.GetPlayerMapPosition, mapID, "player")
  if not ok2 or not pos then return mapID end
  local ok3, x, y = pcall(pos.GetXY, pos)
  if not ok3 or type(x) ~= "number" or ns.isSecret(x) then return mapID end
  return mapID, x, y
end

local function fmt3(v) return v and string.format("%.4f", v) or "" end

---------------------------------------------------------------------------
-- Capas: el juego reparte a los jugadores de una zona en varias copias ("capas").
-- El identificador de capa se saca del GUID de cualquier PNJ que veas (objetivo,
-- raton o placas): Creature-0-servidor-instancia-ZONA-pnj-... El campo ZONA es
-- el mismo para todos los que estan en la misma capa de esa zona.
---------------------------------------------------------------------------
R.layer = nil -- ultima observacion { zone, id, ts }
local LAYER_WINDOW = 300 -- se miran las observaciones de los ultimos 5 min
local layerObs = {}      -- { zone, id, npc, ts } (en orden)

local function noteLayer(unit)
  if ns.inInstance() then return end
  local okP, isP = ns.try(UnitIsPlayer, unit)
  if okP and ns.isTrue(isP) then return end
  local ok, guid = ns.try(UnitGUID, unit)
  if not ok or type(guid) ~= "string" or ns.isSecret(guid) then return end
  local f = ns.split(guid, "-")
  if (f[1] ~= T("Creature") and f[1] ~= T("Vehicle")) or not f[5] or f[5] == "" or f[5] == "0" then return end
  local zone = ns.me.zone
  if not zone or zone == "" then return end
  local before = R.myLayer()
  R.layer = { zone = zone, id = f[5], ts = now() }
  layerObs[#layerObs + 1] = { zone = zone, id = f[5], npc = f[6], ts = now() }
  while #layerObs > 40 do table.remove(layerObs, 1) end
  if R.myLayer() ~= before then
    if R.checkLayers then R.checkLayers() end
    ns.fire("RADAR_UPDATE")
  end
end
ns.on("PLAYER_TARGET_CHANGED", function() noteLayer("target") end)
ns.on("UPDATE_MOUSEOVER_UNIT", function() noteLayer("mouseover") end)
ns.on("NAME_PLATE_UNIT_ADDED", function(unit) noteLayer(unit) end)

-- Mi capa en la zona actual, solo si es fiable: en los ultimos 5 min, al menos
-- 2 PNJ distintos de esta zona y todos con el mismo identificador. Si salen
-- identificadores distintos (cambio de capa, o PNJ que no siguen la regla), no
-- se da por sabida.
function R.myLayer()
  if ns.db and ns.db.settings.layers == false then return nil end
  local zone, t = ns.me.zone, now()
  local id, npcs, n = nil, {}, 0
  for i = #layerObs, 1, -1 do
    local o = layerObs[i]
    if t - o.ts > LAYER_WINDOW then break end
    if o.zone == zone then
      if id and o.id ~= id then return nil end
      id = o.id
      if not npcs[o.npc] then npcs[o.npc] = true; n = n + 1 end
    end
  end
  if id and n >= 2 then return id end
  return nil
end

-- ¿Le estoy viendo (placa, objetivo, raton) o vamos en grupo? Entonces estamos
-- en la misma capa, diga lo que diga el identificador.
local function seeingHim(a)
  local key = a.char and ns.charKey(a.char)
  local s = key and ns.Detect and ns.Detect.recentPlayers[key]
  if s and now() - s.ts <= 180 then return true end
  local name = a.char and ns.charName(a.char)
  if name then
    local okP, inP = ns.try(UnitInParty, name)
    if okP and ns.isTrue(inP) then return true end
    local okR, inR = ns.try(UnitInRaid, name)
    if okR and ns.truthy(inR) then return true end
  end
  return false
end

-- ¿Esta este jugador del radar en mi zona pero en otra capa? Hace falta que las
-- dos capas sean fiables, que la diferencia se repita en 2 posiciones seguidas
-- y que no le este viendo ni vayamos en grupo.
function R.otherLayer(a)
  local mine = R.myLayer()
  if not mine or not a or not a.layer or a.zone ~= ns.me.zone or a.layer == mine then return false end
  if (a.layerMiss or 0) < 2 then return false end
  return not seeingHim(a)
end

-- Invitar a grupo: es la unica forma de pasar a la capa de otro jugador (el juego
-- te lleva a la capa del lider). Solo se puede con jugadores de tu faccion.
function R.inviteToLayer(a)
  if not a or not a.char then return false end
  if (a.fac or ns.me.fac) ~= ns.me.fac then
    ns.out(T("No se puede coincidir de capa con la otra facción (no se puede hacer grupo)."))
    return false
  end
  local fn = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if not fn then return false end
  local ok = pcall(fn, a.char)
  if ok then
    ns.out(T("Invitación a grupo enviada a |cffffff00") .. ns.fullName(a.char) .. T("|r. Al aceptar, el juego os pone en la misma capa ") ..
      T("(puede tardar unos segundos). Después podéis salir del grupo."))
  end
  return ok
end

-- Aviso (una vez por jugador y zona) cuando un aliado esta en mi zona en otra capa
local layerWarned = {}
local function checkLayers()
  if not ns.msgOn("layers") then return end
  for tag, a in pairs(R.allies) do
    if R.otherLayer(a) and (a.fac or ns.me.fac) == ns.me.fac and now() - a.ts <= ns.cfg("allyFresh") then
      if not layerWarned[tag] or now() - layerWarned[tag] > math.max(60, ns.msgEvery("layers")) then -- intervalo configurable por jugador
        layerWarned[tag] = now()
        ns.out(string.format(T("%s está en tu zona pero en otra capa (no os veis). Escribe |cffffff00/kpvp capa|r ") ..
          T("o haz clic en su punto del mapa para invitarle a grupo y coincidir."), ns.fullName(a.char)))
      end
    end
  end
end
R.checkLayers = checkLayers

-- /kpvp capa: invita a los aliados que estan en mi zona en otra capa
function R.joinLayers()
  if not R.myLayer() then
    ns.out(T("Todavía no sé en qué capa estás: selecciona o pasa el ratón por encima de cualquier PNJ y vuelve a probar."))
    return
  end
  local n = 0
  for _, a in pairs(R.allies) do
    if R.otherLayer(a) and (a.fac or ns.me.fac) == ns.me.fac and now() - a.ts <= ns.cfg("allyFresh") and n < 4 then
      if R.inviteToLayer(a) then n = n + 1 end
    end
  end
  if n == 0 then ns.out(T("No hay aliados con KODE PvP en tu zona en otra capa (o aún no sé su capa).")) end
end

---------------------------------------------------------------------------
-- Envio de mi posicion (opcional: exacta, solo zona o nada)
---------------------------------------------------------------------------
local lastPos, lastWX, lastWY = 0, nil, nil
local function sendPosition()
  if not ns.ready or ns.inInstance() then return end
  -- Se envia cada posEvery segundos o, si te mueves, cada 2 s (mas preciso)
  local wx, wy, winst = ns.worldPos()
  local moved = wx and lastWX and math.sqrt((wx - lastWX) ^ 2 + (wy - lastWY) ^ 2) or 0
  local since = now() - lastPos
  if since < ns.cfg("posEvery") and not (moved >= 6 and since >= 2) then return end
  lastPos, lastWX, lastWY = now(), wx, wy
  local forced = ns.cfg("posForce") == 1
  local mode = forced and "exact" or (ns.db.settings.sharePos or "exact")
  if mode == "off" then return end
  local me = ns.me
  local map, x, y = R.mapPos()
  if mode ~= "exact" then x, y, wx, wy = nil, nil, nil, nil end
  -- Campos 13-15: posicion en el mundo (yardas), para el minimapa sin errores de escala
  local payload = table.concat({ "P", ns.clean(me.tag), ns.clean(me.char), ns.clean(me.class), S(me.lvl),
    S(map), fmt3(x), fmt3(y), ns.clean(me.zone), S(now()), ns.clean(me.fac), S(me.rt), S(R.myLayer()),
    wx and string.format("%.1f", wx) or "", wy and string.format("%.1f", wy) or "", S(wx and winst) }, "|")
  -- Con escudo, el enemigo no recibe mi posicion
  if ns.cfg("posAll") == 1 and not ns.Economy.shielded(me.tag) then ns.Comm.allCast(payload, "P")
  else ns.Comm.factionCast(payload, "P") end
end

ns.listen("RADAR_POS", function(f)
  local tag = f[1]
  if not tag or tag == ns.me.tag then return end
  if not ns.knownRT(f[11]) then return end -- otro tipo de reino (otra comunidad)
  local fac = (f[10] and f[10] ~= "") and f[10] or ns.me.fac -- versiones antiguas: solo a su faccion
  if fac ~= ns.me.fac and ns.Economy.shielded(tag) then return end -- enemigo con escudo
  local layer = (f[12] and f[12] ~= "") and f[12] or nil
  local prev = R.allies[tag]
  local mine = R.myLayer()
  local miss = 0
  if layer and mine and layer ~= mine and f[8] == ns.me.zone then miss = ((prev and prev.layerMiss) or 0) + 1 end
  R.allies[tag] = {
    char = f[2], class = f[3], lvl = tonumber(f[4]), map = tonumber(f[5]),
    x = tonumber(f[6]), y = tonumber(f[7]), zone = f[8], ts = now(), fac = fac,
    layer = layer, layerMiss = miss,
    wx = tonumber(f[13]), wy = tonumber(f[14]), inst = tonumber(f[15]),
  }
  checkLayers()
  ns.fire("RADAR_UPDATE")
end)

---------------------------------------------------------------------------
-- Avistamientos: lo que ve tu addon, lo ve tu faccion
---------------------------------------------------------------------------
ns.listen("P_SEEN", function(s)
  if not ns.ready or s.dead or s.fac == "" or s.fac == ns.me.fac or ns.inInstance() then return end
  if ns.db.settings.shareSightings == false then return end
  if ns.Economy.shielded(s.char) then return end -- escudo: invisible para KODE PvP
  local t = now()
  if lastSent[s.key] and t - lastSent[s.key] < SIGHT_RESEND then return end
  lastSent[s.key] = t
  local map, x, y = R.mapPos()
  -- Guardo el mio tambien, para verlo en mi mapa
  R.sightings[s.key] = { char = s.char, class = s.class, lvl = s.lvl, map = map, x = x, y = y, zone = ns.me.zone, ts = t, by = ns.me.name }
  local payload = table.concat({ "S", ns.clean(ns.me.tag), ns.clean(ns.me.name), ns.clean(s.char), ns.clean(s.class),
    S(s.lvl), S(map), fmt3(x), fmt3(y), ns.clean(ns.me.zone), S(t), ns.clean(ns.me.fac), S(ns.me.rt) }, "|")
  ns.Comm.factionCast(payload) -- los avistamientos son para tu faccion
  ns.fire("RADAR_UPDATE")
end)

local lastKosAlert = {}
ns.listen("RADAR_SEEN", function(f)
  local by, char = f[2], f[3]
  if not char or f[1] == ns.me.tag then return end
  if not ns.knownRT(f[12]) then return end -- otro tipo de reino (otra comunidad)
  local spotterFac = f[11]
  if spotterFac and spotterFac ~= "" and spotterFac ~= ns.me.fac then return end -- avistamiento de la otra faccion (sobre los suyos)
  local key = ns.charKey(char)
  if not key or ns.Economy.shielded(char) then return end
  R.sightings[key] = {
    char = char, class = f[4], lvl = tonumber(f[5]), map = tonumber(f[6]),
    x = tonumber(f[7]), y = tonumber(f[8]), zone = f[9], ts = now(), by = by,
  }
  -- Aviso si esta en mi lista de matar a la vista
  if ns.db.kos[key] and ns.db.settings.kosAlert ~= false then
    local t = now()
    if ns.msgOn("kos") and (not lastKosAlert[key] or t - lastKosAlert[key] > math.max(10, ns.msgEvery("kos"))) then
      lastKosAlert[key] = t
      ns.notify("kos", string.format(T("|cffff4040%s (de tu lista) visto por %s en %s.|r"), ns.fullName(char), ns.S(by), ns.zoneName(f[9])))
      if ns.db.settings.kosSound ~= false then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959) end
    end
  end
  ns.fire("RADAR_UPDATE")
end)

-- Actividad reciente por zona (para la pestana Territorio)
function R.activity(zone)
  local t, allies, enemies = now(), 0, 0
  for _, a in pairs(R.allies) do
    if a.zone == zone and t - a.ts <= ns.cfg("allyFresh") then
      if (a.fac or ns.me.fac) == ns.me.fac then allies = allies + 1 else enemies = enemies + 1 end
    end
  end
  if ns.me.zone == zone and not ns.inInstance() then allies = allies + 1 end
  for _, s in pairs(R.sightings) do if s.zone == zone and t - s.ts <= 600 then enemies = enemies + 1 end end
  return allies, enemies
end

---------------------------------------------------------------------------
-- Presencia: minutos en cada zona y punto de control (para el territorio)
---------------------------------------------------------------------------
local acc, lastFlush, lastZone = {}, 0, nil

local function flushPresence()
  for area, m in pairs(acc) do
    if m >= 1 then ns.Ledger.create("Z", { area = area, min = m, fac = ns.me.fac }) end
  end
  acc = {}
  lastFlush = now()
end
R.flushPresence = flushPresence

local function tickPresence()
  if not ns.ready or ns.inInstance() or not ns.me.zone or ns.me.zone == "" then return end
  if lastZone and lastZone ~= ns.me.zone then flushPresence() end
  lastZone = ns.me.zone
  local zkey = T("z:") .. ns.clean(ns.me.zone)
  acc[zkey] = (acc[zkey] or 0) + 1
  local x, y, inst = ns.worldPos()
  if x and ns.results then
    for id, cp in pairs(ns.results.cpoints or {}) do
      if cp.inst == inst and math.sqrt((cp.wx - x) ^ 2 + (cp.wy - y) ^ 2) <= cp.radius then
        acc["p:" .. id] = (acc["p:" .. id] or 0) + 1
      end
    end
  end
  -- dentro de un punto se publica cada 2 min, para que el territorio cambie en directo
  local inPoint = false
  for area, m in pairs(acc) do if area:sub(1, 2) == T("p:") and m >= 2 then inPoint = true end end
  if inPoint or now() - lastFlush >= PRESENCE_FLUSH then flushPresence() end
end

-- Jugadores con el addon dentro de un punto ahora mismo (yo incluido), por faccion
function R.insideCount(cp)
  local n = { Alliance = 0, Horde = 0 }
  if not cp or not cp.wx then return n end
  local t, fresh = now(), ns.cfg("allyFresh")
  local function check(x, y, inst, fac)
    if x and inst == cp.inst and math.sqrt((cp.wx - x) ^ 2 + (cp.wy - y) ^ 2) <= (cp.radius or 0) and n[fac] then n[fac] = n[fac] + 1 end
  end
  for _, a in pairs(R.allies) do
    if a.wx and t - a.ts <= fresh then check(a.wx, a.wy, a.inst, a.fac or ns.me.fac) end
  end
  if not ns.inInstance() then
    local x, y, inst = ns.worldPos()
    check(x, y, inst, ns.me.fac)
  end
  return n
end

-- Aviso periodico del estado de los puntos de control del mapa en el que estoy
local lastTerrMsg = 0
function R.territoryStatus(force)
  local every = ns.msgEvery("territory")
  if not force and (not ns.msgOn("territory") or every <= 0 or now() - lastTerrMsg < every) then return end
  local res = ns.results
  if not ns.ready or not res or ns.inInstance() then return end
  local map = R.mapPos()
  local x, y, inst = ns.worldPos()
  local found = 0
  for id, cp in pairs(res.cpoints or {}) do
    if map and cp.map == map then
      local t = res.territory and res.territory["p:" .. id]
      local a, h = t and t.inf.Alliance or 0, t and t.inf.Horde or 0
      local total = a + h
      local pa = total > 0 and math.floor(a / total * 100 + 0.5) or 50
      local dist = (x and cp.wx and cp.inst == inst) and math.floor(math.sqrt((cp.wx - x) ^ 2 + (cp.wy - y) ^ 2)) or nil
      local inside = R.insideCount(cp)
      local trend = ""
      if t and t.recent and (t.recent.Alliance > 0 or t.recent.Horde > 0) then
        trend = string.format(T(" · última hora |cff4a8cff+%s|r / |cffff4a4a+%s|r"), ns.Rules.num(ns.round(t.recent.Alliance, 1)), ns.Rules.num(ns.round(t.recent.Horde, 1)))
      end
      ns.out(string.format(T("%s|cffffd100%s|r: controla %s · |cff4a8cffAlianza %d%%|r - |cffff4a4aHorda %d%%|r%s%s%s"),
        ns.facIcon(t and t.owner or T("Neutral"), 14), cp.name, t and t.ownerText:gsub("%s*%(.*%)$", "") or T("Neutral"), pa, 100 - pa, trend,
        (inside.Alliance + inside.Horde > 0) and string.format(T(" · dentro: %d A / %d H"), inside.Alliance, inside.Horde) or "",
        dist and (dist <= (cp.radius or 0) and T(" · |cff40ff40estás dentro|r") or (T(" · a ") .. dist .. T(" m"))) or ""))
      found = found + 1
    end
  end
  if found > 0 or force then lastTerrMsg = now() end
  if force and found == 0 then ns.out(T("No hay puntos de control en este mapa.")) end
end

ns.on("PLAYER_LOGOUT", function() pcall(flushPresence) end)

-- Aviso al entrar o salir de un punto de control
local insidePts = {}
R.insidePts = insidePts
function R.checkPointArea()
  if not ns.ready or not ns.results then return end
  local x, y, inst = ns.worldPos()
  local now_in = {}
  if x and not ns.inInstance() then
    for id, cp in pairs(ns.results.cpoints or {}) do
      if cp.wx and cp.inst == inst and cp.radius and math.sqrt((cp.wx - x) ^ 2 + (cp.wy - y) ^ 2) <= cp.radius then now_in[id] = cp end
    end
  end
  local alert = ns.msgOn("points")
  for id, cp in pairs(now_in) do
    if not insidePts[id] then
      insidePts[id] = cp.name or id
      if alert then
        local terr = ns.results.territory and ns.results.territory["p:" .. id]
        local col = R.pointColor(id)
        local txt = T("Entras en el punto de control ") .. (cp.name or id) .. " · " .. (terr and terr.ownerText or T("Neutral"))
        ns.out(txt)
        if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, txt, col[1], col[2], col[3]) end
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.PVP_THROUGH_QUEUE) or 8458)
      end
    end
  end
  for id, name in pairs(insidePts) do
    if not now_in[id] then
      insidePts[id] = nil
      if alert then
        local txt = T("Sales del punto de control ") .. name
        ns.out(txt)
        if UIErrorsFrame and UIErrorsFrame.AddMessage then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, txt, 0.8, 0.8, 0.8) end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Rastreo: si alguien me rastrea (y no tengo escudo), publico mi posicion
---------------------------------------------------------------------------
local function trackTick()
  local res = ns.results
  if not ns.ready or not res or not res.eco or ns.inInstance() then return end
  for _, t in ipairs(res.eco.active.track) do
    if t.target == ns.me.tag and not t.blocked and ns.now() <= t.to and not ns.Economy.shielded(ns.me.tag) then
      local map, x, y = R.mapPos()
      if map and x then
        ns.Ledger.create("L", { char = ns.me.char, map = map, x = ns.round(x, 4), y = ns.round(y, 4), zone = ns.me.zone })
      end
      return
    end
  end
end

-- Ultima posicion conocida de los objetivos que yo rastreo
function R.trackedPositions()
  local out, res = {}, ns.results
  if not res or not res.eco then return out end
  for _, t in ipairs(res.eco.active.track) do
    if t.buyer == ns.me.tag then
      local best
      for id, r in pairs(ns.db.recs) do
        if r.t == "L" and ns.authorOf(id) == t.target and r.ts >= t.from and r.ts <= t.to + 30 then
          if not best or r.ts > best.ts then best = r end
        end
      end
      out[#out + 1] = { track = t, pos = best }
    end
  end
  return out
end

ns.listen("RECORDS_ADDED", function(recs)
  if not ns.ready then return end
  for _, r in ipairs(recs) do
    if r.t == "L" and r.map and ns.results and ns.results.eco then
      for _, t in ipairs(ns.results.eco.active.track) do
        if t.buyer == ns.me.tag and t.target == ns.authorOf(r.id) then
          ns.notify("trackPos", string.format(T("|cffb070ffRastreo:|r %s está en %s (%.1f, %.1f)"), ns.fullName(r.char), ns.zoneName(r.zone),
            (r.x or 0) * 100, (r.y or 0) * 100), t.target)
        end
      end
    end
  end
  ns.fire("RADAR_UPDATE")
end)

---------------------------------------------------------------------------
-- Pines: icono de clase con borde de color, nombre y desvanecido
---------------------------------------------------------------------------
local W = "Interface\\Buttons\\WHITE8X8"
local CLASS_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local COLORS = {
  ally = { 0.25, 0.6, 1 }, enemy = { 1, 0.15, 0.15 }, enemyAddon = { 1, 0.5, 0 }, track = { 0.7, 0.4, 1 },
  Alliance = { 0.25, 0.5, 1 }, Horde = { 1, 0.25, 0.25 }, Disputada = { 1, 0.82, 0 }, Neutral = { 0.7, 0.7, 0.7 },
}
local BANNER = { Alliance = "Interface\\Icons\\INV_BannerPVP_02", Horde = "Interface\\Icons\\INV_BannerPVP_01",
  Neutral = "Interface\\Icons\\Ability_DualWield" } -- espadas cruzadas: punto sin dueno o en disputa

local function newPin(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetFrameStrata("HIGH")
  p.border = p:CreateTexture(nil, "BORDER")
  p.border:SetAllPoints()
  p.border:SetTexture(W)
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetPoint("TOPLEFT", 2, -2)
  p.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  p.label = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.label:SetPoint("TOP", p, "BOTTOM", 0, -1)
  pcall(p.label.SetFont, p.label, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
  p:EnableMouse(true)
  p:SetScript("OnMouseUp", function(self) if self.invite then R.inviteToLayer(self.invite) end end)
  p:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for li, line in ipairs(self.tip) do
      if li == 1 then GameTooltip:SetText(line) else GameTooltip:AddLine(line, 1, 1, 1) end
    end
    GameTooltip:Show()
  end)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return p
end

-- o: { size, color, class, iconPath, label, alpha, tip }
local function setPin(p, o)
  p:SetSize(o.size, o.size)
  p.border:SetVertexColor(o.color[1], o.color[2], o.color[3], 1)
  p.icon:SetVertexColor(1, 1, 1, 1)
  local tc = o.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[o.class]
  if o.iconPath then
    p.icon:SetTexture(o.iconPath)
    p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  elseif tc then
    p.icon:SetTexture(CLASS_TEX)
    p.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
  else
    local cc = o.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[o.class]
    p.icon:SetTexture(W)
    p.icon:SetTexCoord(0, 1, 0, 1)
    if cc then p.icon:SetVertexColor(cc.r or 1, cc.g or 1, cc.b or 1, 1) else p.icon:SetVertexColor(0.15, 0.15, 0.15, 1) end
  end
  if o.label then
    p.label:SetText(o.label)
    p.label:SetTextColor(o.color[1], o.color[2], o.color[3])
    p.label:Show()
  else
    p.label:Hide()
  end
  p:SetAlpha(o.alpha or 1)
  p.tip = o.tip
  p.invite = o.invite
  p:Show()
end

local function fade(age, fresh)
  local a = 1 - 0.6 * (age / math.max(1, fresh))
  return math.max(0.35, math.min(1, a))
end

-- Mapas lejanos (continente o mundo): los puntos de control se ven tambien ahi
local farCache = {}
local function isFarMap(mapID)
  if farCache[mapID] == nil then
    local ok, info = ns.try(C_Map and C_Map.GetMapInfo, mapID)
    local mt = ok and info and tonumber(info.mapType)
    farCache[mapID] = mt ~= nil and mt <= 2 -- 0 cosmico, 1 mundo, 2 continente
  end
  return farCache[mapID]
end

-- Posicion de un punto (de su mapa de zona) en un mapa lejano
local function posOnFarMap(cp, mapID)
  local ok, minX, maxX, minY, maxY = ns.try(C_Map and C_Map.GetMapRectOnMap, cp.map, mapID)
  local x, y
  if ok and type(minX) == "number" and type(maxX) == "number" and type(minY) == "number" and type(maxY) == "number"
    and maxX > minX and maxY > minY then
    x, y = minX + cp.mx * (maxX - minX), minY + cp.my * (maxY - minY)
  elseif cp.wx and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
    local okP, _, pos = ns.try(C_Map.GetMapPosFromWorldPos, cp.inst, CreateVector2D(cp.wx, cp.wy), mapID)
    if okP and pos and pos.GetXY then
      local okXY, a, b = ns.try(pos.GetXY, pos)
      if okXY and type(a) == "number" and type(b) == "number" then x, y = a, b end
    end
  end
  if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

-- Posicion de algo (jugador, avistamiento) en el mapa que se esta viendo: en su
-- propio mapa de zona, o tambien en el continente o el mundo (far)
local function placeOn(map, x, y, wx, wy, inst, mapID, far)
  if not x then return nil end
  if map == mapID then return x, y end
  if far and map then return posOnFarMap({ map = map, mx = x, my = y, wx = wx, wy = wy, inst = inst }, mapID) end
end

-- ¿Puedo ver en el mapa la posicion exacta de este enemigo? Por defecto solo la de
-- los enemigos de rango inferior al mio (rango de mundo abierto de KODE PvP).
function R.canSeeEnemy(tag)
  if ns.cfg("posEnemyRank") == 0 then return true end
  local res = ns.results
  if not res or not res.standings then return false end
  local mine = res.standings[ns.me.tag]
  local theirs = res.standings[tag]
  local _, myIdx = ns.Rules.rankOf(mine and mine.world.points or 0)
  local _, theirIdx = ns.Rules.rankOf(theirs and theirs.world.points or 0)
  return theirIdx < myIdx
end

-- Lista de lo que hay que dibujar en un mapa concreto
local function collect(mapID, forMinimap)
  local items, t = {}, now()
  local names = ns.db.settings.mapNames ~= false and not forMinimap
  local far = not forMinimap and isFarMap(mapID)
  for id, cp in pairs(ns.results and ns.results.cpoints or {}) do
    local x, y
    if not forMinimap and cp.mx then
      if cp.map == mapID then x, y = cp.mx, cp.my
      elseif far then x, y = posOnFarMap(cp, mapID) end
    end
    if x then
      local terr = ns.results.territory and ns.results.territory["p:" .. id]
      local owner = terr and terr.owner or T("Neutral")
      items[#items + 1] = { x = x, y = y, cpId = cp.map == mapID and id or nil, o = { size = cp.map == mapID and 16 or 12, color = COLORS[owner] or COLORS.Neutral,
        iconPath = BANNER[owner] or BANNER.Neutral, label = names and cp.map == mapID and cp.name or nil,
        tip = { cp.name, T("Punto de control · ") .. (terr and terr.ownerText or T("Neutral")) } } }
    end
  end
  local fresh = ns.cfg("allyFresh")
  for tag, a in pairs(R.allies) do
    local age = t - a.ts
    local px, py = placeOn(a.map, a.x, a.y, a.wx, a.wy, a.inst, mapID, far)
    local onFar = px and a.map ~= mapID
    if px and age <= fresh then
      local enemy = (a.fac or ns.me.fac) ~= ns.me.fac
      if not (enemy and (ns.Economy.shielded(tag) or not R.canSeeEnemy(tag))) then
        local other = R.otherLayer(a)
        local tip = { ns.fullName(a.char), (enemy and T("Enemigo con KODE PvP") or T("Aliado")) .. T(" · nivel ") .. S(a.lvl) .. " " .. S(a.class),
          string.format(T("hace %d s"), age) }
        if enemy and ns.cfg("posEnemyRank") ~= 0 then
          local st = ns.results and ns.results.standings[tag]
          tip[#tip + 1] = T("Rango ") .. ns.Rules.rankOf(st and st.world.points or 0) .. T(" (inferior al tuyo: por eso le ves)")
        end
        if other then
          tip[#tip + 1] = T("|cffff9933En otra capa: no os podéis ver.|r")
          if not enemy then tip[#tip + 1] = T("Clic: invitarle a grupo para pasar a su capa.") end
        end
        items[#items + 1] = { x = px, y = py, wx = a.wx, wy = a.wy, inst = a.inst, o = { size = forMinimap and 14 or (onFar and 14 or 18),
          color = enemy and COLORS.enemyAddon or COLORS.ally, class = a.class,
          alpha = fade(age, fresh) * (other and 0.5 or 1),
          label = (names and not onFar) and (ns.fullName(a.char) .. (other and T(" (otra capa)") or "")) or nil,
          tip = tip, invite = (other and not enemy) and a or nil } }
      end
    end
  end
  local sfresh = ns.cfg("sightFresh")
  for key, s in pairs(R.sightings) do
    local age = t - s.ts
    local sx, sy = placeOn(s.map, s.x, s.y, nil, nil, nil, mapID, far)
    if sx and age <= sfresh and not ns.Economy.shielded(s.char) then
      local sFar = s.map ~= mapID
      -- (0.17.5) posicion aproximada: es donde estaba quien lo vio (el juego no da la del enemigo)
      items[#items + 1] = { x = sx, y = sy, approx = not sFar and s.map == mapID, o = { size = forMinimap and 14 or (sFar and 14 or 18), color = COLORS.enemy, class = s.class,
        alpha = fade(age, sfresh) * 0.75, label = names and not sFar and ("~" .. ns.fullName(s.char) .. (ns.db.kos[key] and " !" or "")) or nil,
        tip = { ns.fullName(s.char), T("Enemigo · nivel ") .. S(s.lvl) .. " " .. S(s.class),
          T("Visto por ") .. S(s.by) .. " " .. string.format(T("hace %d s"), age) .. (ns.db.kos[key] and T(" · EN TU LISTA") or ""),
          T("|cffaaaaaaPosición aproximada (hasta unos 40 m): es donde estaba quien lo vio.|r") } } }
    end
  end
  for _, tp in ipairs(R.trackedPositions()) do
    local p = tp.pos
    local tx, ty
    if p then tx, ty = placeOn(p.map, p.x, p.y, nil, nil, nil, mapID, far) end
    if tx then
      local tFar = p.map ~= mapID
      items[#items + 1] = { x = tx, y = ty, o = { size = forMinimap and 16 or (tFar and 16 or 20), color = COLORS.track,
        label = names and not tFar and ns.fullName(p.char) or nil,
        tip = { ns.fullName(p.char), T("Rastreado (") .. ns.short(tp.track.target) .. ")", string.format(T("hace %d s"), t - p.ts) } } }
    end
  end
  return items
end

---------------------------------------------------------------------------
-- Circulos de los puntos de control (area que cuenta)
---------------------------------------------------------------------------
local CIRCLE_TEX = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local DOTS = 40

local function newCircle(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:EnableMouse(false)
  f.fill = f:CreateTexture(nil, "BACKGROUND")
  f.fill:SetAllPoints()
  f.fill:SetTexture(CIRCLE_TEX)
  f.dots = {}
  for i = 1, DOTS do
    local d = f:CreateTexture(nil, "BORDER")
    d:SetTexture(W)
    f.dots[i] = d
  end
  return f
end

-- w, h: diametro en pixeles; color: {r,g,b}; inside(x, y): ¿se dibuja ese punto del borde?
local function setCircle(f, w, h, color, showFill, inside, dot)
  f:SetSize(w, h)
  f.fill:SetVertexColor(color[1], color[2], color[3], 0.18)
  f.fill:SetShown(showFill)
  dot = dot or 3
  for i, d in ipairs(f.dots) do
    local a = (i - 1) / DOTS * 2 * math.pi
    local x, y = math.cos(a) * w / 2, math.sin(a) * h / 2
    d:ClearAllPoints()
    d:SetPoint("CENTER", f, "CENTER", x, y)
    d:SetSize(dot, dot)
    d:SetVertexColor(color[1], color[2], color[3], 0.9)
    d:SetShown(not inside or inside(x, y))
  end
  f:Show()
end

local function pointColor(id)
  local terr = ns.results and ns.results.territory and ns.results.territory["p:" .. id]
  return COLORS[terr and terr.owner or T("Neutral")] or COLORS.Neutral
end
R.pointColor = pointColor

---------------------------------------------------------------------------
-- Mapa del mundo
---------------------------------------------------------------------------
local pins, label = {}, nil
R._pins = pins

-- (0.17.4) El dueno y los administradores pueden arrastrar un punto de control en el
-- mapa de su zona para moverlo (con confirmacion)
function R.cursorOnMap()
  local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
  if not sc or not sc.GetNormalizedCursorPosition then return nil end
  local ok, x, y = pcall(sc.GetNormalizedCursorPosition, sc)
  if ok and type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
  return nil
end

function R.setDraggable(p, cpId, canvasFrame)
  p.cpId = cpId
  if not cpId then
    if p.dragReady then p:RegisterForDrag(); p.dragReady = nil end
    return
  end
  if p.dragReady then return end
  p.dragReady = true
  p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", function(self)
    if not self.cpId then return end
    R.dragging = self
    self:SetScript("OnUpdate", function(s)
      local x, y = R.cursorOnMap()
      if not x then return end
      local okS, scale = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
      scale = (okS and type(scale) == "number" and scale > 0) and scale or 1
      s:ClearAllPoints()
      s:SetPoint("CENTER", canvasFrame, "TOPLEFT", x * canvasFrame:GetWidth() * scale, -y * canvasFrame:GetHeight() * scale)
      s.dragX, s.dragY = x, y
      if s.label then
        s.label:SetText(string.format("(%d, %d)", math.floor(x * 100 + 0.5), math.floor(y * 100 + 0.5)))
        s.label:Show()
      end
    end)
  end)
  p:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    R.dragging = nil
    local x, y = self.dragX, self.dragY
    self.dragX, self.dragY = nil, nil
    local cp = ns.results and ns.results.cpoints and ns.results.cpoints[self.cpId]
    if x and cp and StaticPopup_Show then
      StaticPopup_Show("KODEPVP_MOVEPOINT", cp.name or self.cpId, string.format("(%d, %d)", math.floor(x * 100 + 0.5), math.floor(y * 100 + 0.5)),
        { id = self.cpId, x = x, y = y })
    end
    R.refreshMap()
  end)
end

if StaticPopupDialogs then
  StaticPopupDialogs["KODEPVP_MOVEPOINT"] = {
    text = T("¿Mover el punto de control |cffffd100%s|r a %s?\n\nLo verán todos en cuanto se sincronice."),
    button1 = T("Mover"), button2 = T("Cancelar"),
    OnAccept = function(self, data)
      local d = data or (self and self.data)
      if d and ns.Admin and ns.Admin.movePoint then ns.Admin.movePoint(d.id, string.format("%.2f %.2f", d.x * 100, d.y * 100)) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
  }
end
local mapCircles = {}

local function canvas()
  if not WorldMapFrame or not WorldMapFrame.GetCanvas then return nil end
  local ok, c = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
  return ok and c or nil
end

function R.refreshMap()
  if not WorldMapFrame or not WorldMapFrame:IsShown() then return end
  local c = canvas()
  if not c then return end
  local okM, mapID = pcall(WorldMapFrame.GetMapID, WorldMapFrame)
  if not okM then return end
  local w, h = c:GetWidth(), c:GetHeight()
  local okS, scale = pcall(WorldMapFrame.GetCanvasScale, WorldMapFrame)
  scale = (okS and type(scale) == "number" and scale > 0) and scale or 1
  local n, nc = 0, 0
  if ns.db.settings.mapPins ~= false then
    -- area de cada punto de control de este mapa, a escala
    local okW, ww, wh = ns.try(C_Map and C_Map.GetMapWorldSize, mapID)
    if okW and type(ww) == "number" and ww > 0 and type(wh) == "number" and wh > 0 then
      for id, cp in pairs(ns.results and ns.results.cpoints or {}) do
        if cp.map == mapID and cp.mx and cp.radius then
          nc = nc + 1
          local f = mapCircles[nc] or newCircle(c)
          mapCircles[nc] = f
          f:SetFrameStrata("HIGH")
          f:SetFrameLevel((c:GetFrameLevel() or 1) + 2)
          f:ClearAllPoints()
          f:SetPoint("CENTER", c, "TOPLEFT", cp.mx * w, -cp.my * h)
          setCircle(f, 2 * cp.radius / ww * w, 2 * cp.radius / wh * h, pointColor(id), true, nil, 3 / scale)
          f:SetAlpha(1)
        end
      end
    end
    local canMove = ns.Community and ns.Community.can(ns.me.tag, "cpmove") and ns.Admin and ns.Admin.movePoint
    local items = collect(mapID, false)
    -- (0.17.5) circulo de incertidumbre (~40 m) en los enemigos vistos sin addon
    if okW and type(ww) == "number" and ww > 0 then
      for _, it in ipairs(items) do
        if it.approx then
          nc = nc + 1
          local f = mapCircles[nc] or newCircle(c)
          mapCircles[nc] = f
          f:SetFrameStrata("HIGH")
          f:SetFrameLevel((c:GetFrameLevel() or 1) + 2)
          f:ClearAllPoints()
          f:SetPoint("CENTER", c, "TOPLEFT", it.x * w, -it.y * h)
          setCircle(f, 2 * 40 / ww * w, 2 * 40 / wh * h, COLORS.enemy, false, nil, 2 / scale)
          f:SetAlpha(it.o.alpha or 1)
        end
      end
    end
    for _, it in ipairs(items) do
      n = n + 1
      local p = pins[n] or newPin(c)
      pins[n] = p
      if R.dragging ~= p then -- lo que se esta arrastrando no se recoloca
        R.setDraggable(p, canMove and it.cpId or nil, c)
        if canMove and it.cpId and it.o.tip then
          local tip = {}
          for _, l in ipairs(it.o.tip) do tip[#tip + 1] = l end
          tip[#tip + 1] = T("|cff999999Arrastra para moverlo (administración)|r")
          it.o.tip = tip
        end
        p:ClearAllPoints()
        -- (0.17.3) el icono va a escala 1/scale para no crecer con el zoom, y los
        -- desplazamientos de SetPoint se miden en la escala del propio icono: hay
        -- que multiplicarlos por scale. Antes se quedaban cortos y los iconos salian
        -- desplazados hacia arriba a la izquierda (mas cuanto mas lejos del borde).
        p:SetScale(1 / scale)
        p:SetPoint("CENTER", c, "TOPLEFT", it.x * w * scale, -it.y * h * scale)
        p:SetFrameLevel((c:GetFrameLevel() or 1) + 10)
        setPin(p, it.o)
      end
    end
  end
  for i = n + 1, #pins do pins[i]:Hide() end
  for i = nc + 1, #mapCircles do mapCircles[i]:Hide() end
  if not label then
    label = WorldMapFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    label:SetPoint("TOP", WorldMapFrame, "TOP", 0, -70)
  end
  local okI, info = ns.try(C_Map and C_Map.GetMapInfo, mapID)
  local terr = ns.db.settings.mapPins ~= false and okI and info and ns.results and ns.results.territory
    and ns.results.territory["z:m" .. mapID]
  label:SetText(terr and (T("KODE PvP · ") .. terr.ownerText) or "")
end

---------------------------------------------------------------------------
-- Minimapa: jugadores cercanos (respeta el zoom y la rotacion)
---------------------------------------------------------------------------
local mmPins = {}
local mmCircles = {}
local MM_RADIUS = { [0] = 233.33, [1] = 200, [2] = 166.67, [3] = 133.33, [4] = 100, [5] = 66.67 } -- yardas, exterior

function R.minimapRadius()
  local ok, z = pcall(Minimap.GetZoom, Minimap)
  return MM_RADIUS[ok and z or 0] or 233.33
end

-- Desplazamiento en el minimapa (en fracciones del radio) de un punto del mapa
function R.minimapOffset(x, y, mx, my, ww, wh, rotate, facing)
  local vx, vy = (x - mx) * ww, -(y - my) * wh -- este y norte, en yardas
  if rotate and facing then
    local c, s = math.cos(facing), math.sin(facing)
    vx, vy = vx * c + vy * s, -vx * s + vy * c
  end
  return vx, vy
end

-- Desplazamiento en el minimapa (yardas este/norte) a partir de posiciones del mundo
function R.minimapOffsetWorld(wx, wy, mwx, mwy, rotate, facing)
  local vx, vy = -(wy - mwy), (wx - mwx) -- este y norte
  if rotate and facing then
    local c, s = math.cos(facing), math.sin(facing)
    vx, vy = vx * c + vy * s, -vx * s + vy * c
  end
  return vx, vy
end

function R.refreshMinimap()
  local n, nc = 0, 0
  local show = Minimap and ns.ready and ns.db.settings.minimapPins ~= false and not ns.inInstance()
  if show then
    local map, mx, my = R.mapPos()
    local okW, ww, wh = ns.try(C_Map and C_Map.GetMapWorldSize, map)
    if not (okW and type(ww) == "number" and ww > 0 and type(wh) == "number" and wh > 0) then ww, wh = nil, nil end
    local hasWorld = ns.worldPos() ~= nil
    if map and mx and (ww or hasWorld) then
      local radius = R.minimapRadius()
      local half = Minimap:GetWidth() / 2
      local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
      local facing
      if rotate then
        local okF, f = ns.try(GetPlayerFacing)
        if okF and type(f) == "number" and not ns.isSecret(f) then facing = f end
      end
      local mwx, mwy, minst = ns.worldPos()
      -- area de los puntos de control cercanos
      if mwx then
        for id, cp in pairs(ns.results and ns.results.cpoints or {}) do
          if cp.wx and cp.inst == minst and cp.radius then
            local vx, vy = R.minimapOffsetWorld(cp.wx, cp.wy, mwx, mwy, rotate, facing)
            local cx, cy = vx / radius * half, vy / radius * half
            local r = cp.radius / radius * half
            local dist = math.sqrt(cx * cx + cy * cy)
            if dist - r < half then
              nc = nc + 1
              local f = mmCircles[nc] or newCircle(Minimap)
              mmCircles[nc] = f
              f:SetFrameStrata("MEDIUM")
              f:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 3)
              f:ClearAllPoints()
              f:SetPoint("CENTER", Minimap, "CENTER", cx, cy)
              local lim = half * 0.96
              setCircle(f, 2 * r, 2 * r, pointColor(id), dist + r <= lim,
                function(x, y) return (cx + x) ^ 2 + (cy + y) ^ 2 <= lim * lim end, 2)
            end
          end
        end
      end
      for _, it in ipairs(collect(map, true)) do
        local vx, vy
        if it.wx and mwx and it.inst == minst then
          -- yardas exactas: el eje X del mundo apunta al norte y el Y al oeste
          vx, vy = R.minimapOffsetWorld(it.wx, it.wy, mwx, mwy, rotate, facing)
        elseif ww then
          vx, vy = R.minimapOffset(it.x, it.y, mx, my, ww, wh, rotate, facing)
        end
        if vx and math.sqrt(vx * vx + vy * vy) <= radius * 0.95 then
          n = n + 1
          local p = mmPins[n] or newPin(Minimap)
          mmPins[n] = p
          p:SetFrameStrata("MEDIUM")
          p:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 5)
          p:ClearAllPoints()
          p:SetPoint("CENTER", Minimap, "CENTER", vx / radius * half, vy / radius * half)
          setPin(p, it.o)
        end
      end
    end
  end
  for i = n + 1, #mmPins do mmPins[i]:Hide() end
  for i = nc + 1, #mmCircles do mmCircles[i]:Hide() end
end

R.collect = collect -- (para las pruebas)
ns.listen("RADAR_UPDATE", R.refreshMap)
ns.listen("RESULTS", R.refreshMap)

---------------------------------------------------------------------------
-- Arranque
---------------------------------------------------------------------------
ns.listen("READY", function()
  lastFlush = now()
  C_Timer.NewTicker(1, sendPosition)
  C_Timer.NewTicker(60, tickPresence)
  C_Timer.NewTicker(1, function() pcall(R.checkPointArea) end)
  C_Timer.NewTicker(5, function() pcall(R.territoryStatus) end)
  -- tipo de reino por comportamiento (si el nombre del reino no lo dice)
  pcall(ns.detectRealmType)
  C_Timer.NewTicker(30, function() pcall(ns.detectRealmType) end)
  C_Timer.NewTicker(15, trackTick)
  C_Timer.NewTicker(0.5, function() pcall(R.refreshMinimap) end)
  C_Timer.NewTicker(2, function()
    -- limpieza y refresco del mapa abierto
    local t = now()
    for k, a in pairs(R.allies) do if t - a.ts > 600 then R.allies[k] = nil end end
    for k, s in pairs(R.sightings) do if t - s.ts > 900 then R.sightings[k] = nil end end
    R.refreshMap()
  end)
  if WorldMapFrame then
    pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnShow", function() C_Timer.After(0, R.refreshMap) end)
    if hooksecurefunc then pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", function() R.refreshMap() end) end
  end
end)
end) -- ns.defer
