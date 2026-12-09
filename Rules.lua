-- KODE PvP - Reglas: que victorias son validas y cuantos puntos dan
-- Todo se calcula desde el registro, asi que todos los addons llegan al mismo
-- resultado y las reglas se pueden ajustar en el futuro.
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local R = {}
ns.Rules = R

R.BASE = { duel = 10, world = 20 }
R.LEVEL_STEP = 0.1        -- +/-10 % por nivel de diferencia
R.LEVEL_MAX = 3           -- maximo x3
R.FLOOR = 0.1             -- minimo x0,1 (nunca 0)
R.REPEAT_STEP = 0.1       -- mundo abierto: -10 % por cada repeticion sobre el mismo jugador en 24 h
R.AUTO_ACCEPT = 24 * 3600 -- silencio = aceptacion tras 24 h desde que el vencido la vio
R.DUP_WINDOW = 1800       -- una reclamacion ya cubierta por una deteccion automatica

R.STATUS = { ok = T("Confirmada"), pending = T("Pendiente"), disputed = T("En disputa"), void = T("Anulada") }

-- Territorio
R.TERRITORY_DAYS = 7      -- se cuenta la ultima semana
R.PRESENCE_PER_MIN = 0.2  -- influencia por minuto de presencia
R.PRESENCE_CAP = 12       -- tope de influencia por presencia por jugador, zona y dia
R.CONTROL_MIN = 10        -- influencia minima para que una zona tenga dueno
R.CONTROL_SHARE = 0.55    -- porcentaje para controlar (si no, en disputa)

-- Puntos de control fijos: uno por mapa en disputa (ids de mapa de Classic).
-- Elegidos con los datos de PNJ de QuestieDB (22/11): a mas de 500 m de cualquier
-- pueblo de faccion, a mas de 200 m de puestos neutrales y lejos de monstruos.
-- La posicion en el mundo se calcula en el juego con C_Map.GetWorldPosFromMapPos.
R.FIXED_POINTS = {
  -- Kalimdor
  { map = 1440, inst = 1, x = 0.510, y = 0.330, name = T("Vallefresno (51, 33)") },
  { map = 1442, inst = 1, x = 0.580, y = 0.450, name = T("Sierra Espolón (58, 45)") },
  { map = 1443, inst = 1, x = 0.390, y = 0.540, name = T("Desolace (39, 54)") },
  { map = 1441, inst = 1, x = 0.660, y = 0.430, name = T("Las Mil Agujas (66, 43)") },
  { map = 1446, inst = 1, x = 0.620, y = 0.500, name = T("Tanaris (62, 50)") },
  { map = 1444, inst = 1, x = 0.500, y = 0.430, name = T("Feralas (50, 43)") },
  { map = 1445, inst = 1, x = 0.590, y = 0.720, name = T("Marjal Revolcafango (59, 72)") },
  { map = 1447, inst = 1, x = 0.590, y = 0.380, name = T("Azshara (59, 38)") },
  { map = 1448, inst = 1, x = 0.470, y = 0.660, name = T("Frondavil (47, 66)") },
  { map = 1449, inst = 1, x = 0.440, y = 0.430, name = T("Cráter de Un'Goro (44, 43)") },
  { map = 1452, inst = 1, x = 0.510, y = 0.520, name = T("Cuna del Invierno (51, 52)") },
  { map = 1451, inst = 1, x = 0.680, y = 0.530, name = T("Silithus (68, 53)") },
  -- Reinos del Este
  { map = 1434, inst = 0, x = 0.480, y = 0.480, name = T("Vega de Tuercespina (48, 48)") },
  { map = 1417, inst = 0, x = 0.410, y = 0.230, name = T("Tierras Altas de Arathi (41, 23)") },
  -- (1.0.0) antes en (19, 71), en el agua junto al islote: ahora en el camino del oeste
  { map = 1424, inst = 0, x = 0.320, y = 0.470, name = T("Campos de Trabalomas (32, 47)") },
  { map = 1416, inst = 0, x = 0.570, y = 0.170, name = T("Montañas de Alterac (57, 17)") },
  { map = 1418, inst = 0, x = 0.730, y = 0.270, name = T("Tierras Inhóspitas (73, 27)") },
  { map = 1427, inst = 0, x = 0.210, y = 0.590, name = T("La Garganta de Fuego (21, 59)") },
  { map = 1428, inst = 0, x = 0.460, y = 0.660, name = T("Las Estepas Ardientes (46, 66)") },
  { map = 1435, inst = 0, x = 0.290, y = 0.170, name = T("Pantano de las Penas (29, 17)") },
  { map = 1419, inst = 0, x = 0.420, y = 0.500, name = T("Las Tierras Devastadas (42, 50)") },
  { map = 1425, inst = 0, x = 0.560, y = 0.590, name = T("Tierras del Interior (56, 59)") },
  { map = 1422, inst = 0, x = 0.590, y = 0.320, name = T("Tierras de la Peste del Oeste (59, 32)") },
  { map = 1423, inst = 0, x = 0.400, y = 0.470, name = T("Tierras de la Peste del Este (40, 47)") },
}
R.FIXED_BY_MAP = {}
for _, p in ipairs(R.FIXED_POINTS) do R.FIXED_BY_MAP[p.map] = p end

local fixedCache
local function fixedPoints()
  if fixedCache then return fixedCache end
  local list, missing = {}, false
  for _, p in ipairs(R.FIXED_POINTS) do
    local wx, wy, inst
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
      local ok, cont, pos = ns.try(C_Map.GetWorldPosFromMapPos, p.map, CreateVector2D(p.x, p.y))
      if ok and pos and pos.GetXY then
        local okXY, a, b = ns.try(pos.GetXY, pos)
        if okXY and type(a) == "number" then wx, wy, inst = ns.round(a, 1), ns.round(b, 1), tonumber(cont) or p.inst end
      end
    end
    if not wx then missing = true end
    -- (0.17.3) el nombre sale del mapa del juego, en el idioma del jugador
    local name = p.name
    local okI, info = ns.try(C_Map and C_Map.GetMapInfo, p.map)
    if okI and info and type(info.name) == "string" and info.name ~= "" and not ns.isSecret(info.name) then
      name = info.name .. string.format(" (%d, %d)", math.floor(p.x * 100 + 0.5), math.floor(p.y * 100 + 0.5))
    end
    list["f" .. p.map] = { id = "f" .. p.map, name = name, map = p.map, mx = p.x, my = p.y, wx = wx, wy = wy,
      inst = inst or p.inst, fixed = true, ts = 0 }
  end
  if not missing then fixedCache = list end
  return list
end
R.fixedPoints = fixedPoints

-- Zona (nombre del mapa) de un punto, para el estandarte de zona
local zoneNames = {}
function R.zoneOf(cp)
  -- (1.0.0) la zona de un punto es la de su mapa ("m1429"), como la que guarda el jugador
  if cp.map then return "m" .. cp.map end
  if cp.zone then return cp.zone end
  if not cp.map then return nil end
  if zoneNames[cp.map] == nil then
    local ok, info = ns.try(C_Map and C_Map.GetMapInfo, cp.map)
    zoneNames[cp.map] = ok and info and info.name and ns.S(info.name) or false
  end
  return zoneNames[cp.map] or nil
end

-- Valores por defecto. El administrador puede cambiarlos con un registro de
-- reglas; asi todos los addons usan los mismos valores sin tener que actualizar.
R.DEFAULTS = { world = 20, duel = 10, step = 0.1, max = 3, floor = 0.1, rep = 0.1, auto = 24 }
R.CFG_ORDER = { "world", "duel", "step", "max", "floor", "rep", "auto" }

local function applyConfig(cfg)
  R.BASE = { duel = cfg.duel, world = cfg.world }
  R.LEVEL_STEP = cfg.step
  R.LEVEL_MAX = math.max(1, cfg.max)
  R.FLOOR = math.min(1, cfg.floor)
  R.REPEAT_STEP = cfg.rep
  R.AUTO_ACCEPT = cfg.auto * 3600
  R.TERRITORY_DAYS = cfg.terrDays
  R.PRESENCE_PER_MIN = cfg.presMin
  R.PRESENCE_CAP = cfg.presCap
  R.CONTROL_MIN = cfg.ctrlMin
  R.CONTROL_SHARE = cfg.ctrlShare
  for i = 2, #R.RANKS do
    local v = cfg["rank" .. i]
    if v then R.RANKS[i][1] = v end
  end
end

-- "20/10/0.1/3/0.1/0.1/24/1" <-> tabla (el ultimo numero es la version de reglas)
function R.encodeConfig(cfg)
  local t = {}
  for _, k in ipairs(R.CFG_ORDER) do t[#t + 1] = tostring(cfg[k]) end
  t[#t + 1] = tostring(ns.RULES)
  return table.concat(t, "/")
end

function R.decodeConfig(s, base)
  local cfg = {}
  for k, v in pairs(base or R.DEFAULTS) do cfg[k] = v end
  local parts = ns.split(s or "", "/")
  for i, k in ipairs(R.CFG_ORDER) do
    local v = tonumber(parts[i])
    if v and v >= 0 then cfg[k] = v end
  end
  cfg.rv = tonumber(parts[#R.CFG_ORDER + 1])
  return cfg
end

-- Numeros con coma decimal para mostrar
local function num(v)
  local t = (math.abs(v - math.floor(v + 0.5)) < 0.001) and string.format("%d", math.floor(v + 0.5)) or string.format("%.1f", v)
  return (t:gsub("%.", ","))
end
R.num = num

-- Rangos por puntos de mundo abierto de la temporada actual
R.RANKS = {
  { 0, T("Recluta") }, { 20, T("Explorador") }, { 60, T("Rastreador") }, { 120, T("Cazador I") },
  { 200, T("Cazador II") }, { 300, T("Cazador III") }, { 450, T("Depredador") }, { 650, T("Verdugo") },
  { 900, T("Señor de la guerra") }, { 1200, T("Leyenda") },
}

function R.rankOf(points)
  points = points or 0
  local idx = 1
  for i, r in ipairs(R.RANKS) do if points >= r[1] then idx = i end end
  local nextR = R.RANKS[idx + 1]
  return R.RANKS[idx][2], idx, nextR and nextR[1] or nil, nextR and nextR[2] or nil
end

-- Titulos ganados en temporadas anteriores (1.er puesto)
function R.titlesOf(tag, res)
  local t = {}
  for _, h in ipairs((res or ns.results or {}).hall or {}) do
    if h.world[1] and h.world[1].tag == tag then t[#t + 1] = T("Campeón de ") .. h.name end
    if h.duel[1] and h.duel[1].tag == tag then t[#t + 1] = T("Maestro duelista de ") .. h.name end
  end
  return t
end

function R.levelMult(vlvl, wlvl)
  if not vlvl or not wlvl then return 1 end
  local d = vlvl - wlvl
  local m = 1 + R.LEVEL_STEP * d
  if m > R.LEVEL_MAX then m = R.LEVEL_MAX end
  if m < R.FLOOR then m = R.FLOOR end
  return m
end

-- Muerte o asistencia: sin registro de combate no se sabe quien da el golpe
-- final, asi que la muerte es para quien tiene la mejor prueba (objetivo > honor >
-- placa/proximidad > grupo) y, si empatan, para el primero. El resto, asistencia.
R.HOW_RANK = { target = 1, honor = 2, near = 3, prox = 4, proximity = 4, claim = 5, group = 6 }
function R.pickKiller(winners)
  local best, br
  for _, w in ipairs(winners) do
    local r = R.HOW_RANK[w.how or ""] or 5
    if not best or r < br then best, br = w, r end
  end
  return best and best.tag
end

-- Territorio en el tiempo: aportaciones de influencia de cada punto de control
-- (victorias de mundo dentro del circulo y presencia), para saber quien lo
-- controlaba en cada momento (puntos por minuto a la faccion y descuentos).
function R.contribs(cps, victories, recs, bm, rm)
  local list = {}
  for id in pairs(cps) do list[id] = {} end
  for _, v in ipairs(victories) do
    if v.status == "ok" and v.kind == "world" then
      local pts, fac = 0, nil
      for _, w in ipairs(v.winners) do pts = pts + (v.points[w.tag] or 0) * (rm and rm(w.tag) or 1); fac = fac or w.fac end
      local d = recs[v.key]
      if (fac == "Alliance" or fac == "Horde") and d and d.t == "D" and d.x and d.y then
        for id, cp in pairs(cps) do
          if cp.wx and cp.inst == d.inst and math.sqrt((cp.wx - d.x) ^ 2 + (cp.wy - d.y) ^ 2) <= cp.radius then
            table.insert(list[id], { ts = v.ts, fac = fac, val = pts * (bm and bm(R.zoneOf(cp), fac, v.ts) or 1) })
          end
        end
      end
    end
  end
  local pres = {}
  for id, r in pairs(recs) do
    if r.t == "Z" and r.area and r.min and (r.fac == "Alliance" or r.fac == "Horde") and r.area:sub(1, 2) == T("p:") then
      local cid = r.area:sub(3)
      if cps[cid] then
        local k = ns.authorOf(id) .. "|" .. r.area .. "|" .. math.floor(r.ts / 86400)
        local p = pres[k] or { id = cid, fac = r.fac, min = 0, ts = r.ts, tag = ns.authorOf(id) }
        p.min = p.min + r.min
        if r.ts < p.ts then p.ts = r.ts end
        pres[k] = p
      end
    end
  end
  for _, p in pairs(pres) do
    local val = math.min(p.min * R.PRESENCE_PER_MIN, R.PRESENCE_CAP) * (rm and rm(p.tag) or 1)
    table.insert(list[p.id], { ts = p.ts, fac = p.fac, val = val * (bm and bm(R.zoneOf(cps[p.id]), p.fac, p.ts) or 1) })
  end
  return list
end

-- Dueno de un punto en el instante t (con las aportaciones de los dias anteriores)
-- (0.17.4) La influencia se va perdiendo: a las ctrlHalfLife horas vale la mitad.
-- Asi un punto no se queda controlado solo porque nadie va a disputarlo.
-- Medallas: oro, plata y bronce para los 3 primeros de cada faccion
R.MEDAL_NAME = { T("oro"), T("plata"), T("bronce") }
R.MEDAL_TEX = { "Interface\\MoneyFrame\\UI-GoldIcon", "Interface\\MoneyFrame\\UI-SilverIcon", "Interface\\MoneyFrame\\UI-CopperIcon" }
function R.medalIcon(n, size)
  local t = n and R.MEDAL_TEX[n]
  if not t then return "" end
  size = size or 14
  return string.format("|T%s:%d:%d:0:0|t ", t, size, size)
end
-- Podio actual por faccion: tag -> 1/2/3 (kind = "world" o "duel")
function R.podium(res, kind)
  local byFac = { Alliance = {}, Horde = {} }
  for tag, s in pairs(res.standings or {}) do
    local fac = s.fac or (ns.db.players[tag] and ns.db.players[tag].fac)
    if fac and byFac[fac] and s[kind] and s[kind].points > 0 then table.insert(byFac[fac], { tag = tag, p = s[kind].points }) end
  end
  local out = {}
  for _, l in pairs(byFac) do
    table.sort(l, function(a, b) if a.p ~= b.p then return a.p > b.p end return a.tag < b.tag end)
    for i = 1, math.min(3, #l) do out[l[i].tag] = i end
  end
  return out
end

function R.decay(age)
  local hl = tonumber(ns.cfg("ctrlHalfLife")) or 0
  if hl <= 0 or not age or age <= 0 then return 1 end
  return 0.5 ^ (age / (hl * 3600))
end

function R.ownerAt(clist, t)
  local a, h, from = 0, 0, t - R.TERRITORY_DAYS * 86400
  for _, c in ipairs(clist) do
    if c.ts <= t and c.ts > from then
      local v = c.val * R.decay(t - c.ts)
      if c.fac == "Alliance" then a = a + v else h = h + v end
    end
  end
  local total = a + h
  if total < R.CONTROL_MIN then return T("Neutral") end
  local pa = a / total
  if pa >= R.CONTROL_SHARE then return "Alliance" elseif pa <= 1 - R.CONTROL_SHARE then return "Horde" end
  return "Disputada"
end

-- Jugadores conectados de cada faccion a lo largo del tiempo, sacado de los
-- registros de presencia (Z: minutos en mundo abierto). Devuelve, por faccion, una
-- lista de tramos { t, n } (desde t hay n jugadores distintos conectados).
function R.onlineSteps(recs)
  local per = {} -- fac -> tag -> intervalos
  for id, r in pairs(recs) do
    if r.t == "Z" and r.min and r.ts and (r.fac == "Alliance" or r.fac == "Horde") then
      local tag = ns.authorOf(id)
      per[r.fac] = per[r.fac] or {}
      per[r.fac][tag] = per[r.fac][tag] or {}
      table.insert(per[r.fac][tag], { r.ts - r.min * 60, r.ts })
    end
  end
  local steps = {}
  for _, fac in ipairs({ "Alliance", "Horde" }) do
    local ev = {}
    for _, list in pairs(per[fac] or {}) do
      table.sort(list, function(a, b) return a[1] < b[1] end)
      local cs, ce
      for _, iv in ipairs(list) do -- unir los tramos del mismo jugador
        if cs and iv[1] <= ce then
          if iv[2] > ce then ce = iv[2] end
        else
          if cs then ev[#ev + 1] = { cs, 1 }; ev[#ev + 1] = { ce, -1 } end
          cs, ce = iv[1], iv[2]
        end
      end
      if cs then ev[#ev + 1] = { cs, 1 }; ev[#ev + 1] = { ce, -1 } end
    end
    table.sort(ev, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    local st, n = {}, 0
    for _, e in ipairs(ev) do
      n = n + e[2]
      if st[#st] and st[#st].t == e[1] then st[#st].n = n else st[#st + 1] = { t = e[1], n = n } end
    end
    steps[fac] = st
  end
  return steps
end

-- Multiplicador de los puntos por control segun los enemigos conectados
function R.enemyRate(n)
  if n < 1 then return (ns.cfg("ctrlNeedEnemy") or 1) >= 1 and 0 or 1 end
  local m = math.max(1, ns.cfg("ctrlEnemyMax") or 5)
  return 1 + (ns.cfg("ctrlPerEnemy") or 0) * (math.min(n, m) - 1)
end

-- Minutos "ponderados" entre a y b para la faccion fac: cada minuto vale segun
-- cuantos enemigos (la otra faccion) habia conectados
function R.weightedMinutes(steps, fac, a, b)
  local enemy = fac == "Alliance" and "Horde" or "Alliance"
  local st = steps and steps[enemy] or {}
  local total, n, t = 0, 0, a
  for _, s in ipairs(st) do
    if s.t > a then
      if s.t >= b then break end
      total = total + (s.t - t) / 60 * R.enemyRate(n)
      t = s.t
    end
    n = s.n
  end
  return total + (b - t) / 60 * R.enemyRate(n)
end

-- Minutos que cada faccion ha controlado cada punto entre t0 y t1
-- (con steps: tambien los minutos ponderados por enemigos conectados)
function R.controlMinutes(contrib, t0, t1, steps)
  local mins = { Alliance = 0, Horde = 0 }
  local wmins = { Alliance = 0, Horde = 0 }
  if t1 <= t0 then return mins, wmins end
  local span = R.TERRITORY_DAYS * 86400
  for _, clist in pairs(contrib) do
    if #clist > 0 then
      local times, seen = { t0, t1 }, {}
      for _, c in ipairs(clist) do
        for _, t in ipairs({ c.ts, c.ts + span }) do
          if t > t0 and t < t1 and not seen[t] then seen[t] = true; times[#times + 1] = t end
        end
      end
      -- (0.17.4) con perdida de influencia el dueno puede cambiar sin que pase nada:
      -- se mira tambien cada cuarto de la vida media (minimo cada hora)
      local hl = tonumber(ns.cfg("ctrlHalfLife")) or 0
      if hl > 0 then
        local step = math.max(3600, hl * 3600 / 4)
        local first = clist[1].ts
        for _, c in ipairs(clist) do if c.ts < first then first = c.ts end end
        local t = math.max(t0, first) + step
        while t < t1 do
          if not seen[t] then seen[t] = true; times[#times + 1] = t end
          t = t + step
        end
      end
      table.sort(times)
      for i = 1, #times - 1 do
        local o = R.ownerAt(clist, times[i])
        if o == "Alliance" or o == "Horde" then
          mins[o] = mins[o] + (times[i + 1] - times[i]) / 60
          if steps then wmins[o] = wmins[o] + R.weightedMinutes(steps, o, times[i], times[i + 1]) end
        end
      end
    end
  end
  return mins, wmins
end

---------------------------------------------------------------------------
-- Logros progresivos (configurables por el administrador)
---------------------------------------------------------------------------
R.ACH = {
  { id = "kills", name = T("Cazador"), text = T("Mata a %d enemigos"), tiers = { 1, 5, 10, 25, 50, 100 },
    icon = "Interface\\Icons\\Ability_BackStab",
    titles = { T("Aprendiz de cazador"), T("Cazador"), T("Cazador veterano"), T("Cazador implacable"), T("Gran cazador"), T("Cazador legendario") } },
  { id = "assists", name = T("Compañero de armas"), text = T("Ayuda en %d muertes"), tiers = { 1, 5, 10, 25, 50 },
    icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",
    titles = { T("Escudero"), T("Compañero de armas"), T("Camarada leal"), T("Hermano de batalla"), T("Pilar del ejército") } },
  { id = "duels", name = T("Duelista"), text = T("Gana %d duelos"), tiers = { 1, 5, 10, 25, 50 },
    icon = "Interface\\Icons\\Ability_Parry",
    titles = { T("Duelista novato"), T("Duelista"), T("Espadachín"), T("Maestro de duelos"), T("Campeón de la arena") } },
  { id = "giant", name = T("Matagigantes"), text = T("Vence a %d enemigos de más nivel que tú"), tiers = { 1, 5, 10, 25, 50 },
    icon = "Interface\\Icons\\Ability_Warrior_Sunder",
    titles = { T("Valiente"), T("Osado"), T("Matagigantes"), T("Derribador de titanes"), T("Leyenda contra todo pronóstico") } },
  { id = "revenge", name = T("Vengador"), text = T("Véngate %d veces de quien te mató"), tiers = { 1, 3, 5, 10, 25 },
    icon = "Interface\\Icons\\Ability_Warrior_Revenge",
    titles = { T("Rencoroso"), T("Vengativo"), T("Vengador"), T("Ajusticiador"), T("Némesis") } },
  { id = "camper", name = T("Campeador"), text = T("Mata %d veces a alguien que mataste hace menos de 10 min"), tiers = { 1, 5, 10, 25 },
    icon = "Interface\\Icons\\Ability_Rogue_Ambush",
    titles = { T("Pesado"), T("Campeador"), T("Plaga del cementerio"), T("Pesadilla eterna") } },
  { id = "bully", name = T("Abusón"), text = T("Mata a %d enemigos con 10 niveles o más por debajo de ti"), tiers = { 1, 5, 10, 25, 50 },
    icon = "Interface\\Icons\\Ability_Warrior_Charge",
    titles = { T("Abusón"), T("Matón"), T("Tirano"), T("Azote de novatos"), T("Pesadilla de los débiles") } },
  { id = "pmin", name = T("Conquistador"), text = T("Pasa %d minutos en puntos de control"), tiers = { 1, 5, 10, 30, 60, 120 },
    icon = "BANNER",
    titles = { T("Centinela"), T("Vigía"), T("Guardián del punto"), T("Conquistador"), T("Señor de la frontera"), T("Dueño del territorio") } },
  { id = "zones", name = T("Trotamundos"), text = T("Pasa al menos 5 minutos en %d zonas distintas"), tiers = { 3, 5, 10, 15, 25 },
    icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
    titles = { T("Viajero"), T("Explorador"), T("Trotamundos"), T("Errante incansable"), T("Leyenda del camino") } },
  { id = "bounty", name = T("Cazarrecompensas"), text = T("Cobra %d recompensas por cabeza"), tiers = { 1, 3, 5, 10 },
    icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    titles = { T("Rastreador de cabezas"), T("Cazarrecompensas"), T("Mercenario"), T("Azote de los buscados") } },
  { id = "coins", name = T("Mercader"), text = T("Gana %d monedas en total"), tiers = { 50, 100, 250, 500, 1000 },
    icon = "COIN",
    titles = { T("Ahorrador"), T("Mercader"), T("Acaudalado"), T("Magnate"), T("Tesoro de KODE") } },
}

function R.parseTitles(s)
  local t = {}
  -- separados por ; o / (en el registro se guardan con /, porque ; no se puede enviar)
  for v in (tostring(s or ""):gsub(";", "/") .. "/"):gmatch("([^/]*)/") do
    v = v:gsub("^%s+", ""):gsub("%s+$", "")
    t[#t + 1] = v
  end
  while #t > 0 and t[#t] == "" do t[#t] = nil end
  return t
end

function R.parseTiers(s)
  local t = {}
  for v in tostring(s or ""):gmatch(T("[%d%.]+")) do
    local n = tonumber(v)
    if n and n > 0 then t[#t + 1] = math.floor(n) end
  end
  table.sort(t)
  return t
end

-- Nivel conseguido, siguiente meta y meta anterior
function R.achLevel(def, value)
  local lvl, prev = 0, 0
  for i, g in ipairs(def.tiers) do
    if value >= g then lvl, prev = i, g else return lvl, g, prev end
  end
  return lvl, nil, prev
end

function R.computeAch(buckets, recs, eco, cfgTiers, kills, deaths)
  cfgTiers = cfgTiers or {}
  local cfgTitles = R._achTitles or {}
  local defs = {}
  for _, d in ipairs(R.ACH) do
    local tiers = d.tiers
    if cfgTiers[d.id] ~= nil then tiers = R.parseTiers(cfgTiers[d.id]) end
    local titles = d.titles
    if cfgTitles[d.id] ~= nil then titles = R.parseTitles(cfgTitles[d.id]) end
    if #tiers > 0 then defs[#defs + 1] = { id = d.id, name = d.name, text = d.text, tiers = tiers, titles = titles, icon = d.icon } end
  end
  local ach = {}
  local function A(tag)
    if not tag then return nil end
    ach[tag] = ach[tag] or { kills = 0, assists = 0, duels = 0, pmin = 0, zones = 0, bounty = 0, revenge = 0, coins = 0, camper = 0, bully = 0, giant = 0 }
    return ach[tag]
  end
  for _, b in pairs(buckets) do
    for tag, s in pairs(b.standings) do
      local a = A(tag)
      a.kills = a.kills + (s.world.wins or 0)
      a.assists = a.assists + (s.world.assists or 0)
      a.duels = a.duels + (s.duel.wins or 0)
    end
  end
  for id, r in pairs(recs) do
    if r.t == "Z" and r.area and r.min then
      local a = A(ns.authorOf(id))
      if r.area:sub(1, 2) == T("p:") then a.pmin = a.pmin + r.min
      elseif r.area:sub(1, 2) == T("z:") then -- Trotamundos: zonas distintas con al menos 5 minutos
        a.zoneMin = a.zoneMin or {}
        local before = a.zoneMin[r.area] or 0
        a.zoneMin[r.area] = before + r.min
        if before < 5 and a.zoneMin[r.area] >= 5 then a.zones = a.zones + 1 end
      end
    end
  end
  for _, b in ipairs(eco and eco.bounties or {}) do
    if b.claimed then for _, w in ipairs(b.winners or {}) do local a = A(w); a.bounty = a.bounty + 1 end end
  end
  for tag, l in pairs(eco and eco.log or {}) do
    local a = A(tag)
    for _, e in ipairs(l) do -- (los premios de logros no cuentan: si no, se alimentaria a si mismo)
      if (e.delta or 0) > 0 and not (type(e.reason) == "string" and (e.reason:sub(1, 6) == "Logro:" or e.reason:sub(1, #T("Logro:")) == T("Logro:"))) then a.coins = a.coins + e.delta end
    end
  end
  -- Venganza, campeo, abusos y gigantes: asesinatos y muertes en orden
  local ev = {}
  for _, k in ipairs(kills or {}) do ev[#ev + 1] = { ts = k.ts, kill = k } end
  for _, d in ipairs(deaths or {}) do ev[#ev + 1] = { ts = d.ts, death = d } end
  table.sort(ev, function(x, y) if x.ts ~= y.ts then return x.ts < y.ts end return (x.death and 0 or 1) < (y.death and 0 or 1) end)
  local killedBy, lastKill = {}, {} -- tag -> { clave del asesino = true } ; tag|victima -> ts
  for _, e in ipairs(ev) do
    if e.death then
      local d = e.death
      killedBy[d.tag] = killedBy[d.tag] or {}
      for _, k in ipairs(d.by) do killedBy[d.tag][k] = true end
    else
      local k = e.kill
      local a = A(k.tag)
      local kb = killedBy[k.tag]
      if kb then
        for _, key in ipairs(k.vkeys) do
          if kb[key] then
            a.revenge = a.revenge + 1
            for _, key2 in ipairs(k.vkeys) do kb[key2] = nil end
            break
          end
        end
      end
      local lk = k.tag .. "|" .. k.vkeys[1]
      if lastKill[lk] and k.ts - lastKill[lk] <= 600 then a.camper = a.camper + 1 end
      lastKill[lk] = k.ts
      if k.lvl and k.vlvl then
        if k.vlvl > k.lvl then a.giant = a.giant + 1 end
        if k.lvl - k.vlvl >= 10 then a.bully = a.bully + 1 end
      end
    end
  end
  return ach, defs
end

-- Asesinatos y muertes para los logros de venganza, campeo, abuson y gigantes
function R.achEvents(victories, unvKills, unvDeaths)
  local kills, deaths = {}, {}
  local function low(c) local n = c and ns.charName(c); return n and n:lower() or "?" end
  for _, v in ipairs(victories or {}) do
    if v.status == "ok" and v.kind == "world" and v.victim then
      local by = {}
      for _, w in ipairs(v.winners) do
        kills[#kills + 1] = { tag = w.tag, ts = v.ts, lvl = w.lvl, vlvl = v.victim.lvl, vkeys = { v.victim.tag or low(v.victim.char), low(v.victim.char) } }
        by[#by + 1] = w.tag
        if w.char then by[#by + 1] = low(w.char) end
      end
      if v.victim.tag then deaths[#deaths + 1] = { tag = v.victim.tag, ts = v.ts, by = by } end
    end
  end
  for _, k in ipairs(unvKills or {}) do
    if k.role ~= "assist" then
      kills[#kills + 1] = { tag = k.tag, ts = k.ts, lvl = k.lvl, vlvl = k.vlvl, vkeys = { low(k.vchar) } }
    end
  end
  for _, d in ipairs(unvDeaths or {}) do
    local first = d.enemies and d.enemies ~= "" and d.enemies:match("^(%S+)")
    if first and d.tag then deaths[#deaths + 1] = { tag = d.tag, ts = d.ts, by = { first:lower() } } end
  end
  return kills, deaths
end

-- Titulos que ha desbloqueado un jugador con sus logros: { {title, ach, tier}, ... }
function R.unlockedTitles(tag, res)
  res = res or ns.results
  local out = {}
  local a = res and res.ach and res.ach[tag] or {}
  for _, d in ipairs(res and res.achDefs or {}) do
    local lvl = R.achLevel(d, a[d.id] or 0)
    for i = 1, lvl do
      local t = d.titles and d.titles[i]
      if t and t ~= "" then out[#out + 1] = { title = t, ach = d.name, tier = i, id = d.id } end
    end
  end
  return out
end

-- El titulo de logro equipado solo vale si esta desbloqueado (si no, el anterior valido)
function R.validateTitles(res)
  local eco = res.eco
  if not eco or not eco.titleHist then return end
  for tag, hist in pairs(eco.titleHist) do
    local ok = {}
    for _, u in ipairs(R.unlockedTitles(tag, res)) do ok[u.title] = true end
    local cur
    for i = #hist, 1, -1 do
      local h = hist[i]
      if not h.ach or h.value == "" or ok[h.value] then cur = h; break end
    end
    eco.titles[tag] = (cur and cur.value ~= "") and cur.value or nil
  end
end

-- Descuento en la tienda para una faccion en el instante t: % por punto controlado
function R.discountAt(contrib, fac, t)
  if fac ~= "Alliance" and fac ~= "Horde" then return 0 end
  local n = 0
  for _, clist in pairs(contrib) do if R.ownerAt(clist, t) == fac then n = n + 1 end end
  return math.min(n * (ns.cfg("ctrlDiscount") or 0.02), ns.cfg("ctrlDiscMax") or 0.3), n
end

function R.resolve()
  local db, now = ns.db, ns.now()
  local recs = db.recs

  -- Comunidad: solo cuentan los registros de mi comunidad (o, sin comunidad, los
  -- mios en modo personal). Los anteriores a las comunidades (sin cm) cuentan si su
  -- autor es miembro.
  local Cm = ns.Community
  local cid = Cm and Cm.id()
  local cstate = Cm and Cm.compute(recs, cid) or { members = {}, pending = {}, admins = {}, settings = {} }
  R._community = cstate
  do
    local me, keep = ns.me.tag, {}
    for id, r in pairs(recs) do
      local by = ns.authorOf(id)
      local ok
      if r.t == "C" then ok = true
      elseif not cid then ok = by == me and (r.cm == nil or r.cm == "-")
      elseif r.cm == cid then ok = cstate.members[by] ~= nil or (r.t == "A" and type(r.action) == "string" and r.action:sub(1, 2) == "cm")
      elseif r.cm == nil then ok = cstate.members[by] ~= nil
      end
      if ok then keep[id] = r end
    end
    recs = keep
  end

  -- 0) Acciones del administrador (en orden cronologico): dueno de la comunidad,
  -- o administradores para lo que tienen permitido
  local adminRecs = {}
  -- permitida para su rol y firmada con su llave (nadie puede hacerse pasar por un admin)
  local function authorized(id, r)
    local by = ns.authorOf(id)
    return Cm and Cm.can(by, r.action, cstate) and Cm.verified(r, by, cstate) or false
  end
  for id, r in pairs(recs) do
    if r.t == "A" and type(r.action) == "string" and r.action:sub(1, 2) ~= "cm" and authorized(id, r) then
      adminRecs[#adminRecs + 1] = r
    end
  end
  table.sort(adminRecs, function(a, b)
    if a.ts ~= b.ts then return a.ts < b.ts end
    return a.id < b.id
  end)
  -- Borrado del historial (accion "reset" del admin): se ignora todo lo anterior
  -- salvo los personajes (C) y la configuracion. Los registros no se eliminan del
  -- almacen (la sincronizacion los volveria a traer), simplemente no cuentan.
  local resetTs = 0
  for _, a in ipairs(adminRecs) do if a.action == "reset" and a.ts > resetTs then resetTs = a.ts end end
  if resetTs > 0 then
    local keep = {}
    for id, r in pairs(recs) do
      if (r.ts or 0) >= resetTs or r.t == "C"
        or (r.t == "A" and type(r.action) == "string" and r.action:sub(1, 2) == "cm")
        or (r.t == "A" and authorized(id, r) and (r.action == "cfg" or r.action == "rules")) then
        keep[id] = r
      end
    end
    recs = keep
    local ar = {}
    for _, a in ipairs(adminRecs) do if recs[a.id] then ar[#ar + 1] = a end end
    adminRecs = ar
  end
  -- Comunidad (tipo de reino): solo cuentan los registros de mi tipo de reino.
  -- Personajes (C) y acciones del admin son comunes, salvo los ajustes de puntos y
  -- monedas, que van a la comunidad desde la que los hizo el admin.
  do
    local keep = {}
    for id, r in pairs(recs) do
      -- sin tipo de reino (versiones antiguas): solo si su autor ya es de mi comunidad
      if r.t == "C" or r.t == "A" or (r.rt and r.rt ~= "" and ns.sameRT(r.rt))
        or ((r.rt == nil or r.rt == "") and ns.playerRT(ns.authorOf(id))) then keep[id] = r end
    end
    recs = keep
    local ar = {}
    for _, a in ipairs(adminRecs) do
      if not ((a.action == "adjust" or a.action == "coins") and not ns.sameRT(a.rt)) then ar[#ar + 1] = a end
    end
    adminRecs = ar
  end
  local cfgv, cfgTs = {}, nil
  local season = { n = 1, start = 0, name = T("Temporada 1") }
  local seasons = { season }
  local voids, verdicts, adjustments = {}, {}, {}
  local cpoints = {} -- puntos de control creados por el administrador
  local cpDeleted = {} -- puntos (tambien fijos) eliminados por el administrador
  local cpMoves = {} -- puntos movidos por el administrador
  R._achCfg = {} -- metas de los logros (las cambia el administrador)
  R._achTitles = {} -- titulos de cada nivel de los logros
  local function applyMoves()
    for id, mv in pairs(cpMoves) do
      local cp = cpoints[id]
      if cp and not cp.movedTs then
        cp.map, cp.mx, cp.my, cp.wx, cp.wy, cp.inst = mv.map or cp.map, mv.mx, mv.my, mv.wx, mv.wy, mv.inst or cp.inst
        if mv.zone then cp.zone = mv.zone end
        cp.movedTs = mv.ts
        if cp.mx and cp.my and cp.name then
          cp.name = cp.name:gsub("%s*%(%d+, %d+%)$", "") .. string.format(" (%d, %d)", math.floor(cp.mx * 100 + 0.5), math.floor(cp.my * 100 + 0.5))
        end
      end
    end
  end
  for _, a in ipairs(adminRecs) do
    if a.action == "rules" then
      -- formato antiguo (0.1.5-0.4.0): solo los valores de puntos
      local old = R.decodeConfig(a.value)
      for _, k in ipairs(R.CFG_ORDER) do cfgv[k] = old[k] end
      cfgv.rv = old.rv
      cfgTs = a.ts
    elseif a.action == "cfg" and a.value then
      ns.decodeCfg(a.value, cfgv)
      cfgTs = a.ts
    elseif a.action == "season" then
      season = { n = season.n + 1, start = a.ts, name = a.value or (T("Temporada ") .. (season.n + 1)) }
      seasons[#seasons + 1] = season
    elseif a.action == "void" and a.target then voids[a.target] = a
    elseif a.action == "unvoid" and a.target then voids[a.target] = nil
    elseif a.action == "verdict" and a.target then verdicts[a.target] = a
    elseif a.action == "cpoint" and a.target and a.value then
      local v = ns.split(a.value, "/")
      local cp = { id = a.target, name = a.note or a.target, map = tonumber(v[1]), mx = tonumber(v[2]), my = tonumber(v[3]),
        wx = tonumber(v[4]), wy = tonumber(v[5]), inst = tonumber(v[6]), radius = tonumber(v[7]) or 60, ts = a.ts,
        zone = v[8] ~= nil and v[8] ~= "" and v[8] or nil }
      if cp.wx and cp.wy then cpoints[a.target] = cp; cpDeleted[a.target] = nil end
    elseif a.action == "ach" and a.target then
      R._achCfg[a.target] = a.value or ""
    elseif a.action == "achtitle" and a.target then
      R._achTitles[a.target] = a.value or ""
    elseif a.action == "cpmove" and a.target and a.value then
      -- el administrador mueve un punto (fijo, creado o comprado) a otra posicion
      local v = ns.split(a.value, "/")
      local mv = { map = tonumber(v[1]), mx = tonumber(v[2]), my = tonumber(v[3]), wx = tonumber(v[4]), wy = tonumber(v[5]),
        inst = tonumber(v[6]), zone = v[7] ~= nil and v[7] ~= "" and v[7] or nil, ts = a.ts }
      if mv.wx and mv.wy then cpMoves[a.target] = mv end
    elseif a.action == "cpdel" and a.target then
      cpoints[a.target] = nil
      cpDeleted[a.target] = true
    elseif a.action == "adjust" and a.target and tonumber(a.value) then
      adjustments[#adjustments + 1] = { tag = a.target, pts = tonumber(a.value), kind = a.kind == "duel" and "duel" or "world",
        note = a.note, ts = a.ts, id = a.id }
    end
  end
  ns.cfgv = cfgv
  local cfg = {}
  for k in pairs(ns.CFG_DEFAULT) do cfg[k] = ns.cfg(k) end
  cfg.ts, cfg.rv = cfgTs, cfgv.rv
  applyConfig(cfg)
  ns.fire("CONFIG", cfg)
  -- Puntos fijos (uno por mapa en disputa) y radio unico para todos
  for id, cp in pairs(fixedPoints()) do
    if cp.wx and not cpoints[id] and not cpDeleted[id] then local c = {} for k, v in pairs(cp) do c[k] = v end cpoints[id] = c end
  end
  for _, cp in pairs(cpoints) do cp.radius = ns.cfg("pointRadius") end
  applyMoves()

  -- 1) Personajes -> jugador (BattleTag)
  local byKey, byName, chars = {}, {}, {}
  local function noteChar(char, tag, class, fac)
    local k = ns.charKey(char)
    if not k or not tag then return end
    byKey[k] = tag
    local n = ns.charName(char):lower()
    if byName[n] and byName[n] ~= tag then byName[n] = false else byName[n] = tag end
    chars[k] = chars[k] or { char = ns.charDisplay(char), tag = tag }
    if class and class ~= "" then chars[k].class = class end
    if fac and fac ~= "" then chars[k].fac = fac end
  end
  for id, r in pairs(recs) do
    if r.char then noteChar(r.char, ns.authorOf(id), r.class, r.fac) end
  end
  local function tagOf(char)
    local k = ns.charKey(char)
    if not k then return nil end
    if byKey[k] then return byKey[k] end
    local n = ns.charName(char):lower()
    return byName[n] or nil
  end

  -- 2) Indices
  local deaths, kills, duels, claims, votes = {}, {}, {}, {}, {}
  for id, r in pairs(recs) do
    if r.t == "D" then deaths[#deaths + 1] = r
    elseif r.t == "K" then kills[#kills + 1] = r
    elseif r.t == "U" then duels[#duels + 1] = r
    elseif r.t == "M" then claims[#claims + 1] = r
    elseif r.t == "V" then
      votes[r.claim] = votes[r.claim] or {}
      table.insert(votes[r.claim], r)
    end
  end

  local victories = {}
  -- Victorias automaticas por "ganador>vencido>tipo" (para no duplicar reclamaciones)
  local covered = {}
  local function cover(w, v, ts, kind)
    local k = w .. ">" .. v .. ">" .. kind
    covered[k] = covered[k] or {}
    table.insert(covered[k], ts)
  end
  -- Una reclamacion repite una deteccion automatica si es del mismo tipo y la
  -- deteccion ocurrio poco antes de reclamar (o justo despues, por retrasos)
  local function isCovered(w, v, ts, kind)
    for _, t in ipairs(covered[w .. ">" .. v .. ">" .. kind] or {}) do
      if t >= ts - R.DUP_WINDOW and t <= ts + 120 then return true end
    end
    return false
  end

  -- 3) Duelos: valen cuando el perdedor (su addon) tambien lo registra
  table.sort(duels, function(a, b) return a.ts < b.ts end)
  local groups = {}
  for _, u in ipairs(duels) do
    local key = (ns.charKey(u.wchar) or "?") .. "/" .. (ns.charKey(u.lchar) or "?")
    -- Cada participante escribe un registro por duelo: si el autor ya esta en
    -- el grupo, es otro duelo (aunque sea seguido)
    local author = ns.authorOf(u.id)
    local g
    for _, x in ipairs(groups) do
      if x.key == key and math.abs(x.ts - u.ts) <= 60 and not x.authors[author] then g = x; break end
    end
    if not g then g = { key = key, ts = u.ts, recs = {}, authors = {} }; groups[#groups + 1] = g end
    g.authors[author] = true
    table.insert(g.recs, u)
  end
  for _, g in ipairs(groups) do
    local u = g.recs[1]
    local wtag, ltag = tagOf(u.wchar), tagOf(u.lchar)
    if wtag and ltag and wtag ~= ltag then
      local wl, ll, wc, lc, zone = u.wlvl, u.llvl, u.wclass, u.lclass, u.zone
      local loserSaw = false
      for _, x in ipairs(g.recs) do
        local a = ns.authorOf(x.id)
        if a == ltag then loserSaw = true; ll = x.llvl or ll; lc = x.lclass or lc end
        if a == wtag then wl = x.wlvl or wl; wc = x.wclass or wc end
      end
      local wfac = chars[ns.charKey(u.wchar)] and chars[ns.charKey(u.wchar)].fac
      local lfac = chars[ns.charKey(u.lchar)] and chars[ns.charKey(u.lchar)].fac
      victories[#victories + 1] = {
        key = u.id, kind = "duel", ts = g.ts, zone = zone, status = loserSaw and "ok" or "pending",
        note = loserSaw and T("Automática") or T("Falta el registro del perdedor"),
        winners = { { tag = wtag, char = ns.charDisplay(u.wchar), lvl = wl, class = wc, fac = wfac } },
        victim = { tag = ltag, char = ns.charDisplay(u.lchar), lvl = ll, class = lc, fac = lfac },
      }
      cover(wtag, ltag, g.ts, "duel")
    end
  end

  -- 4) Mundo abierto: muerte publicada por el vencido + pruebas de los vencedores
  local unvDeaths = {}
  for _, d in ipairs(deaths) do
    local vtag = ns.authorOf(d.id)
    local vkey = ns.charKey(d.char)
    local winners, seen = {}, {}
    for _, k in ipairs(kills) do
      local ktag = ns.authorOf(k.id)
      local linked = (k.death == d.id) or
        (k.death == nil and ns.charKey(k.vchar) == vkey and math.abs(k.ts - d.ts) <= 30)
      if linked and ktag ~= vtag and not seen[ktag] and (k.fac or "") ~= (d.fac or "") then
        seen[ktag] = true
        winners[#winners + 1] = { tag = ktag, char = ns.charDisplay(k.char), lvl = k.lvl, fac = k.fac, how = k.how }
      end
    end
    if #winners > 0 then
      local hows = {}
      for _, w in ipairs(winners) do hows[#hows + 1] = w.how end
      victories[#victories + 1] = {
        key = d.id, kind = "world", ts = d.ts, zone = d.zone, status = "ok", note = T("Automática (") .. table.concat(hows, ", ") .. ")",
        winners = winners,
        victim = { tag = vtag, char = ns.charDisplay(d.char), lvl = d.lvl, class = d.class, fac = d.fac },
      }
      for _, w in ipairs(winners) do cover(w.tag, vtag, d.ts, "world") end
    else
      -- Nadie con el addon registro esta muerte (enemigo sin addon): se muestra en el
      -- historial, pero no da puntos a nadie ni suma a la otra faccion
      unvDeaths[#unvDeaths + 1] = { id = d.id, tag = vtag, char = ns.charDisplay(d.char), lvl = d.lvl, ts = d.ts, zone = d.zone, fac = d.fac,
        enemies = d.enemies }
    end
  end

  -- Faccion de un jugador (todos sus personajes son de la misma faccion)
  local function factionOf(tag, char)
    local c = char and chars[ns.charKey(char) or ""]
    if c and c.fac then return c.fac end
    for _, x in pairs(chars) do if x.tag == tag and x.fac then return x.fac end end
    local p = db.players[tag]
    return p and p.fac or nil
  end

  -- 5) Reclamaciones manuales (solo mundo abierto y contra la otra faccion)
  local claimInfo = {}
  for _, m in ipairs(claims) do
    local ctag, vtag = ns.authorOf(m.id), m.vtag
    local info = { claim = m, claimer = ctag, victim = vtag }
    claimInfo[#claimInfo + 1] = info
    local vfac = vtag and factionOf(vtag, m.vchar)
    if ctag == vtag or not vtag then
      info.status, info.reason = "invalid", T("No válida")
    elseif m.how == "duel" then
      info.status, info.reason = "invalid", T("No válida (los duelos se detectan solos)")
    elseif m.fac and vfac and m.fac == vfac then
      info.status, info.reason = "invalid", T("No válida (misma facción)")
    elseif isCovered(ctag, vtag, m.ts, "world") then
      info.status = "covered"
    else
      local accept, reject, seenAt, note, vchar, vlvl
      for _, v in ipairs(votes[m.id] or {}) do
        if ns.authorOf(v.id) == vtag then
          if v.verdict == "A" and (not accept or v.ts > accept.ts) then accept = v end
          if v.verdict == "R" and (not reject or v.ts > reject.ts) then reject = v end
          if v.verdict == "S" and (not seenAt or v.ts < seenAt) then seenAt = v.ts; vchar = v.char; vlvl = v.lvl end
        end
      end
      local last = accept
      if reject and (not accept or reject.ts > accept.ts) then last = reject end
      local adminV = verdicts[m.id]
      if adminV and adminV.value == "A" then
        info.status, note = "ok", T("Validada por el administrador")
      elseif adminV and adminV.value == "R" then
        info.status, note = "disputed", T("Rechazada por el administrador")
      elseif last and last.verdict == "A" then
        info.status, note = "ok", T("Aceptada por el vencido")
      elseif last and last.verdict == "R" then
        info.status, note = "disputed", T("Rechazada: ") .. (last.note or T("sin motivo"))
      elseif seenAt and now >= seenAt + R.AUTO_ACCEPT then
        info.status, note = "ok", T("Aceptada sin respuesta (24 h)")
      else
        info.status = "pending"
        note = seenAt and (T("Vista; se acepta sola en ") .. math.ceil((seenAt + R.AUTO_ACCEPT - now) / 3600) .. T(" h"))
          or T("Esperando a que el vencido se conecte")
      end
      info.seenAt = seenAt
      local how = "world"
      local vinfo = chars[ns.charKey(m.vchar or "") or ""] or {}
      victories[#victories + 1] = {
        key = m.id, kind = how, ts = m.ts, status = info.status, note = T("Manual. ") .. note, claim = m.id,
        winners = { { tag = ctag, char = ns.charDisplay(m.char), lvl = m.lvl, fac = m.fac } },
        victim = { tag = vtag, char = ns.charDisplay(m.vchar) or ns.short(vtag), lvl = m.vlvl or vlvl,
          fac = vinfo.fac or vfac, class = vinfo.class },
      }
      info.victory = victories[#victories]
    end
  end

  -- Anulaciones del administrador y temporada
  for _, v in ipairs(victories) do
    if voids[v.key] then
      v.status = "void"
      v.note = T("Anulada por el administrador") .. (voids[v.key].note and (": " .. voids[v.key].note) or "")
    end
    v.oldSeason = v.ts < season.start
  end

  -- 6) Puntos (separados: mundo abierto y duelos), por temporada
  table.sort(victories, function(a, b) return a.ts < b.ts end)
  local function seasonOf(ts)
    local idx = 1
    for i, se in ipairs(seasons) do if ts >= se.start then idx = i end end
    return idx
  end
  local buckets = {}
  local function bucket(i)
    if not buckets[i] then buckets[i] = { standings = {}, history = {} } end
    return buckets[i]
  end
  local cur = #seasons
  local standings, history, factions = {}, {}, {}
  local function st(tag)
    if not standings[tag] then
      standings[tag] = { tag = tag,
        world = { points = 0, wins = 0, losses = 0 },
        duel = { points = 0, wins = 0, losses = 0 } }
    end
    return standings[tag]
  end
  for _, v in ipairs(victories) do
    v.points = {}
    v.season = seasonOf(v.ts)
    local b = bucket(v.season)
    standings, history = b.standings, b.history -- st() usa estas variables
    st(v.victim.tag)
    for _, w in ipairs(v.winners) do st(w.tag) end
    if v.status == "ok" then
      -- (0.17.5) Medalla del vencido en ese momento: puesto en el ranking de su
      -- faccion (mundo para mundo, duelos para duelos) de esta temporada
      do
        local vfac = v.victim.fac or factionOf(v.victim.tag, v.victim.char)
        local vs = st(v.victim.tag)[v.kind]
        local above = 0
        if vfac and vs.points > 0 then
          for t2, s2 in pairs(standings) do
            if t2 ~= v.victim.tag and s2[v.kind].points > vs.points and factionOf(t2) == vfac then above = above + 1 end
          end
          if above < 3 then v.medal = above + 1 end
        end
      end
      local base = R.BASE[v.kind]
      local maxW
      for _, w in ipairs(v.winners) do
        if w.lvl and (not maxW or w.lvl > maxW) then maxW = w.lvl end
      end
      v.mult = R.levelMult(v.victim.lvl, maxW)
      local n = #v.winners
      local share = base * v.mult / n
      v.detail, v.formula = {}, {}
      v.killer = (v.kind == "world" and n > 1) and R.pickKiller(v.winners) or v.winners[1].tag
      for _, w in ipairs(v.winners) do
        local lines = {}
        local f = num(base)
        lines[#lines + 1] = T("Base: ") .. num(base) .. (v.kind == "duel" and T(" (duelo)") or T(" (mundo abierto)"))
        if v.victim.lvl and maxW then
          local d = v.victim.lvl - maxW
          local who = n > 1 and T("vencedor de más nivel ") or T("vencedor ")
          local txt = string.format(T("Nivel: vencido %d, %s%d (%s%d) » ×%s"), v.victim.lvl, who, maxW, d >= 0 and "+" or "", d, num(v.mult))
          if v.mult == R.LEVEL_MAX then txt = txt .. T(" (máximo)") elseif v.mult == R.FLOOR then txt = txt .. T(" (mínimo)") end
          lines[#lines + 1] = txt
        else
          lines[#lines + 1] = T("Nivel: desconocido » ×1")
        end
        if v.mult ~= 1 then f = f .. T(" ×") .. num(v.mult) end
        if n > 1 then
          lines[#lines + 1] = T("Reparto entre ") .. n .. T(" vencedores » ÷") .. n
          f = f .. T(" ÷") .. n
        end
        -- Repeticiones: solo mundo abierto, -10 % por cada victoria previa sobre el mismo jugador en 24 h
        local dm = 1
        if v.kind == "world" then
          local hk = w.tag .. ">" .. v.victim.tag
          history[hk] = history[hk] or {}
          local prev = 0
          for _, t in ipairs(history[hk]) do if v.ts - t < 24 * 3600 then prev = prev + 1 end end
          table.insert(history[hk], v.ts)
          dm = math.max(1 - R.REPEAT_STEP * prev, R.FLOOR)
          if prev > 0 then
            lines[#lines + 1] = string.format(T("Repetición: %dª victoria sobre %s en 24 h » %d %%"), prev + 1, ns.short(v.victim.tag), math.floor(dm * 100 + 0.5))
            f = f .. T(" ×") .. math.floor(dm * 100 + 0.5) .. "%"
          end
        end
        local raw = share * dm
        local minimum = base * R.FLOOR / n
        local pts = math.max(raw, minimum)
        if raw < minimum then
          lines[#lines + 1] = T("Mínimo garantizado: ") .. num(ns.round(minimum, 1))
          f = f .. T(" (mín.)")
        end
        if v.medal then
          local pct = (ns.cfg("medalPct") or 0) / 100 * (4 - v.medal) / 3
          if pct > 0 then
            pts = pts * (1 + pct)
            lines[#lines + 1] = string.format(T("Medallista (%s de su facción) » +%d %%"), R.MEDAL_NAME[v.medal], math.floor(pct * 100 + 0.5))
            f = f .. " +" .. math.floor(pct * 100 + 0.5) .. "%"
          end
        end
        pts = ns.round(pts, 1)
        lines[#lines + 1] = "= " .. num(pts) .. T(" puntos")
        v.points[w.tag] = pts
        v.detail[w.tag] = lines
        v.formula[w.tag] = f
        local s = st(w.tag)[v.kind]
        s.points = s.points + pts
        if w.tag == v.killer then s.wins = s.wins + 1 else s.assists = (s.assists or 0) + 1 end
        -- Marcador de facciones: solo mundo abierto contra la otra faccion (una muerte
        -- por victoria, aunque haya varios vencedores)
        if v.season == cur and v.kind == "world" and w.fac and v.victim.fac and w.fac ~= v.victim.fac then
          factions[w.fac] = factions[w.fac] or { points = 0, wins = 0 }
          factions[w.fac].points = factions[w.fac].points + pts
          if w.tag == v.killer then factions[w.fac].wins = factions[w.fac].wins + 1 end
        end
      end
      local l = st(v.victim.tag)[v.kind]
      l.losses = l.losses + 1
    end
  end

  -- Asesinatos de enemigos sin el addon: no se pueden verificar con el otro lado,
  -- asi que puntuan reducido (unvPct de la base de mundo, con el factor de nivel)
  -- y con topes por dia y por victima. Si la victima tiene el addon, no cuentan
  -- aqui (para eso esta la verificacion normal con su muerte o la reclamacion).
  local unvKills = {}
  local unvPts = {} -- id del registro K -> puntos (para las monedas)
  do
    local verified = {}
    for _, v in ipairs(victories) do
      if v.kind == "world" and v.status == "ok" then
        local vk = ns.charKey(v.victim.char or "") or ""
        for _, w in ipairs(v.winners) do
          for dm = -1, 1 do verified[w.tag .. "|" .. vk .. "|" .. (math.floor(v.ts / 60) + dm)] = true end
        end
      end
    end
    local ks = {}
    for id, r in pairs(recs) do if r.t == "K" and not r.death and r.vchar then ks[#ks + 1] = r end end
    table.sort(ks, function(a, b) if a.ts ~= b.ts then return a.ts < b.ts end return a.id < b.id end)
    local pct = ns.cfg("unvPct") or 1
    local capDay, capVictim = ns.cfg("unvDay") or 0, ns.cfg("unvVictim") or 0 -- 0 = sin tope
    -- 1) Agrupar: todas las pruebas de la misma victima en 60 s son UN asesinato
    --    (aunque lo registren varios jugadores del grupo)
    local events, open = {}, {}
    for _, k in ipairs(ks) do
      local tag = ns.authorOf(k.id)
      local vkey = ns.charKey(k.vchar) or "?"
      local m = math.floor(k.ts / 60)
      if tagOf(k.vchar) == nil and not verified[tag .. "|" .. vkey .. "|" .. m] then
        local e = open[vkey]
        if not e or k.ts - e.ts > 60 then
          e = { vkey = vkey, vchar = k.vchar, vlvl = k.vlvl, vclass = k.vclass, ts = k.ts, by = {}, list = {} }
          open[vkey] = e
          events[#events + 1] = e
        end
        e.vlvl = e.vlvl or k.vlvl
        if not e.vclass or e.vclass == "" then e.vclass = k.vclass end -- (1.0.1) solo para mostrar
        local w = e.by[tag]
        if not w then
          w = { tag = tag, char = ns.charDisplay(k.char), lvl = k.lvl, fac = k.fac, how = k.how, id = k.id, ts = k.ts }
          e.by[tag] = w
          e.list[#e.list + 1] = w
        elseif (R.HOW_RANK[k.how or ""] or 5) < (R.HOW_RANK[w.how or ""] or 5) then
          w.how = k.how -- mejor prueba del mismo jugador
        end
      end
    end
    -- 2) Puntuar cada asesinato como una victoria de mundo: base x nivel (del
    --    vencedor de mas nivel), repartido entre los que participan, -10 % por repetir
    local perDay, perVictim, rep = {}, {}, {}
    for _, e in ipairs(events) do
      local n = #e.list
      local maxW
      for _, w in ipairs(e.list) do if w.lvl and (not maxW or w.lvl > maxW) then maxW = w.lvl end end
      local killer = R.pickKiller(e.list)
      local mult = R.levelMult(e.vlvl, maxW)
      local counted = false
      for _, w in ipairs(e.list) do
        local pair = w.tag .. "|" .. e.vkey
        local day = math.floor(e.ts / 86400)
        local dk, vk = w.tag .. "|" .. day, w.tag .. "|" .. day .. "|" .. e.vkey
        perDay[dk] = (perDay[dk] or 0) + 1
        perVictim[vk] = (perVictim[vk] or 0) + 1
        local pts = 0
        local role = (w.tag == killer) and "kill" or "assist"
        if pct > 0 and (capDay <= 0 or perDay[dk] <= capDay) and (capVictim <= 0 or perVictim[vk] <= capVictim) then
          rep[pair] = rep[pair] or {}
          local prev = 0
          for _, t in ipairs(rep[pair]) do if e.ts - t < 24 * 3600 then prev = prev + 1 end end
          table.insert(rep[pair], e.ts)
          local dm = math.max(1 - R.REPEAT_STEP * prev, R.FLOOR)
          pts = ns.round(math.max(R.BASE.world * mult / n * dm, R.BASE.world * R.FLOOR / n) * pct, 1)
          local b = bucket(seasonOf(e.ts))
          standings, history = b.standings, b.history
          local s = st(w.tag).world
          s.points = s.points + pts
          s.kills = (s.kills or 0) + 1
          if role == "kill" then s.wins = s.wins + 1 else s.assists = (s.assists or 0) + 1 end
          if seasonOf(e.ts) == cur and w.fac and w.fac ~= "" then
            factions[w.fac] = factions[w.fac] or { points = 0, wins = 0 }
            factions[w.fac].points = factions[w.fac].points + pts
            if not counted then factions[w.fac].wins = factions[w.fac].wins + 1; counted = true end
          end
          unvPts[w.id] = pts
        end
        unvKills[#unvKills + 1] = { tag = w.tag, char = w.char, fac = w.fac, vchar = e.vchar, vlvl = e.vlvl, vclass = e.vclass, lvl = w.lvl, ts = e.ts, how = w.how, pts = pts,
          rep = rep[pair] and #rep[pair] or 1, role = role, n = n }
      end
    end
  end

  -- Muertes a manos de enemigos sin el addon: cuentan como derrota (D) del que
  -- muere en el ranking de mundo, pero no dan puntos a nadie ni suman a la otra faccion
  for _, d in ipairs(unvDeaths) do
    local b = bucket(seasonOf(d.ts))
    standings, history = b.standings, b.history
    local s = st(d.tag).world
    s.losses = s.losses + 1
  end

  -- Ajustes manuales del administrador (solo los de la temporada actual)
  for _, a in ipairs(adjustments) do
    a.oldSeason = a.ts < season.start
    a.void = voids[a.id] ~= nil
    if not a.void then
      local b = bucket(seasonOf(a.ts))
      standings, history = b.standings, b.history
      local s = st(a.tag)[a.kind]
      s.points = s.points + a.pts
    end
  end

  -- Salon de la fama: los 3 primeros de cada temporada terminada
  local hall = {}
  for i = cur - 1, 1, -1 do
    local b = buckets[i]
    local entry = { name = seasons[i].name, start = seasons[i].start, finish = seasons[i + 1].start, world = {}, duel = {} }
    if b then
      for _, kind in ipairs({ "world", "duel" }) do
        local list = {}
        for tag, s in pairs(b.standings) do
          if s[kind].wins > 0 or s[kind].points > 0 then
            list[#list + 1] = { tag = tag, points = ns.round(s[kind].points, 1), wins = s[kind].wins }
          end
        end
        table.sort(list, function(x, y)
          if x.points ~= y.points then return x.points > y.points end
          return x.tag < y.tag
        end)
        for k = 1, math.min(3, #list) do entry[kind][k] = list[k] end
      end
    end
    hall[#hall + 1] = entry
  end
  standings = bucket(cur).standings

  local all = {}
  for _, s in pairs(standings) do
    s.world.points = ns.round(s.world.points, 1)
    s.duel.points = ns.round(s.duel.points, 1)
    local p = db.players[s.tag]
    s.char = p and p.char
    s.fac = p and p.fac
    if not s.fac then
      for _, c in pairs(chars) do if c.tag == s.tag and c.fac then s.fac = c.fac; s.char = s.char or c.char end end
    end
    all[#all + 1] = s
  end
  local function sorted(kind)
    local t = {}
    for _, s in ipairs(all) do t[#t + 1] = s end
    table.sort(t, function(a, b)
      local x, y = a[kind], b[kind]
      if x.points ~= y.points then return x.points > y.points end
      if x.wins ~= y.wins then return x.wins > y.wins end
      return a.tag < b.tag
    end)
    return t
  end

  -- Mas rango = mas influencia en el territorio (rankCtrl por rango sobre Recluta)
  R._ctrlMult = function(tag)
    local s = standings[tag]
    local _, i = R.rankOf(s and s.world.points or 0)
    return 1 + (ns.cfg("rankCtrl") or 0) * math.max(0, (i or 1) - 1)
  end

  -- 7) Economia (monedas, compras, efectos)
  local eco = { balance = {}, log = {}, active = { shield = {}, track = {}, boost = {} }, banners = {}, titles = {},
    bounties = {}, points = {}, tracks = {}, missions = {}, missionDone = {}, daily = {}, dailyDone = {}, progress = {} }
  if ns.Economy then
    local function rankIdx(tag)
      local s = standings[tag]
      local _, i = R.rankOf(s and s.world.points or 0)
      return i or 1
    end
    -- Descuentos de la tienda segun los puntos que controla la faccion del comprador
    -- (calculado con los puntos fijos y del admin, sin estandartes, para no depender
    -- de la propia economia)
    local preContrib = R.contribs(cpoints, victories, recs, nil, R._ctrlMult)
    R._preContrib = preContrib
    local function discount(fac, ts) return (R.discountAt(preContrib, fac, ts)) end
    local ctx = { discount = discount,
      rankIdx = rankIdx, recs = recs, victories = victories, cpoints = cpoints, adminRecs = adminRecs,
      tagOf = tagOf, now = now, levelMult = R.levelMult, unvPts = unvPts }
    local ok, r = pcall(ns.Economy.compute, ctx)
    if ok then eco = r else ns.dbg("ERROR", "Economia: " .. ns.S(r)) end
    -- Monedas por logros (0.17): segunda pasada con los premios de cada nivel. Cuentan
    -- desde el primer registro del jugador (asi todos calculan lo mismo) y no suman
    -- al logro Mercader.
    local per = ns.cfg("achCoins") or 0
    if ok and per > 0 then
      local first = {}
      for id, rr in pairs(recs) do
        local a = ns.authorOf(id)
        if a and (not first[a] or rr.ts < first[a]) then first[a] = rr.ts end
      end
      local okA, ach1, defs = pcall(R.computeAch, buckets, recs, eco, R._achCfg, R.achEvents(victories, unvKills, unvDeaths))
      local extra = {}
      if okA then
        local tags = {}
        for tag in pairs(ach1) do tags[#tags + 1] = tag end
        table.sort(tags)
        for _, tag in ipairs(tags) do
          for _, d in ipairs(defs) do
            local lvl = R.achLevel(d, ach1[tag][d.id] or 0)
            for i = 1, lvl do
              extra[#extra + 1] = { ts = first[tag] or 0, tag = tag, delta = per * i, earn = false, ach = true,
                reason = T("Logro: ") .. d.name .. T(" (nivel ") .. i .. ")" }
            end
          end
        end
      end
      if #extra > 0 then
        ctx.extra = extra
        local ok2, r2 = pcall(ns.Economy.compute, ctx)
        if ok2 then eco = r2 else ns.dbg("ERROR", "Economia (logros): " .. ns.S(r2)) end
      end
    end
  end
  -- Recompensas por cabeza cobradas: quien la puso se lleva una parte de los puntos
  -- de ese asesinato (bountyShare, la mitad por defecto); el que mata, las monedas
  do
    local share = ns.cfg("bountyShare") or 0.5
    local byKey = {}
    for _, v in ipairs(victories) do byKey[v.key] = v end
    for _, b in ipairs(eco.bounties or {}) do
      local v = b.claimed and b.vkey and byKey[b.vkey]
      if v and share > 0 and v.status == "ok" and seasonOf(v.ts) == cur then
        local isWinner = false
        for _, w in ipairs(v.winners) do if w.tag == b.buyer then isWinner = true end end
        if not isWinner then
          v.bounty = v.bounty or {}
          for _, w in ipairs(v.winners) do
            local p = v.points[w.tag] or 0
            local give = ns.round(p * share, 1)
            if give > 0 then
              local ws, bs = st(w.tag).world, st(b.buyer).world
              ws.points = ns.round(ws.points - give, 1)
              bs.points = ns.round(bs.points + give, 1)
              bs.bountyPts = (bs.bountyPts or 0) + give
              v.points[w.tag] = ns.round(p - give, 1)
              v.bounty[#v.bounty + 1] = { buyer = b.buyer, from = w.tag, pts = give }
              if v.detail and v.detail[w.tag] then
                table.insert(v.detail[w.tag], T("Recompensa de ") .. ns.short(b.buyer) .. T(": se lleva ") .. num(give) .. T(" puntos"))
                table.insert(v.detail[w.tag], "= " .. num(v.points[w.tag]) .. T(" puntos"))
              end
            end
          end
        end
      end
    end
  end
  do -- jugadores que solo tienen puntos por recompensas: al ranking
    local inAll = {}
    for _, s in ipairs(all) do inAll[s.tag] = true end
    for tag, s in pairs(standings) do
      if not inAll[tag] then
        local p = db.players[tag]
        s.char, s.fac = p and p.char, p and p.fac
        all[#all + 1] = s
      end
    end
  end
  for id, cp in pairs(eco.points) do -- puntos de control comprados (salvo los que borre el admin)
    if not cpDeleted[id] then cp.radius = ns.cfg("pointRadius"); cpoints[id] = cp end
  end
  applyMoves()
  local function bannerMult(zone, fac, ts)
    if not zone then return 1 end
    for _, b in ipairs(eco.banners) do
      if b.zone == zone and b.fac == fac and ts >= b.from and ts <= b.to then return ns.cfg("bannerMult") end
    end
    return 1
  end

  -- 8) Territorio: influencia de cada faccion en zonas y puntos (ultimos 7 dias)
  local territory = {}
  local since = now - R.TERRITORY_DAYS * 86400
  local function area(key, name, kind)
    local t = territory[key]
    if not t then
      t = { key = key, name = name, kind = kind, inf = { Alliance = 0, Horde = 0 }, wins = { Alliance = 0, Horde = 0 },
        presence = { Alliance = 0, Horde = 0 } }
      territory[key] = t
    end
    return t
  end
  for id, cp in pairs(cpoints) do area(T("p:") .. id, cp.name, "point").zone = R.zoneOf(cp) end
  -- Victorias de mundo abierto (verificadas) en la ventana
  for _, v in ipairs(victories) do
    if v.status == "ok" and v.kind == "world" and v.ts >= since and v.zone then
      local pts, fac = 0, nil
      for _, w in ipairs(v.winners) do pts = pts + (v.points[w.tag] or 0) * R._ctrlMult(w.tag); fac = fac or w.fac end
      if fac == "Alliance" or fac == "Horde" then
        local targets = {}
        local d = recs[v.key]
        if d and d.t == "D" and d.x and d.y then
          for id, cp in pairs(cpoints) do
            if cp.inst == d.inst and math.sqrt((cp.wx - d.x) ^ 2 + (cp.wy - d.y) ^ 2) <= cp.radius then
              targets[#targets + 1] = territory["p:" .. id]
            end
          end
        end
        for _, t in ipairs(targets) do
          t.inf[fac] = t.inf[fac] + pts * bannerMult(t.zone, fac, v.ts) * R.decay(now - v.ts)
          t.wins[fac] = t.wins[fac] + 1
        end
      end
    end
  end
  -- Presencia (minutos), con tope por jugador, zona y dia
  local pres = {}
  for id, r in pairs(recs) do
    if r.t == "Z" and r.ts >= since and r.area and r.min and (r.fac == "Alliance" or r.fac == "Horde") then
      local k = ns.authorOf(id) .. "|" .. r.area .. "|" .. math.floor(r.ts / 86400)
      local p = pres[k] or { area = r.area, fac = r.fac, min = 0, ts = r.ts, tag = ns.authorOf(id) }
      p.min = p.min + r.min
      pres[k] = p
    end
  end
  for _, p in pairs(pres) do
    -- solo cuentan los puntos de control (el mapa entero ya no se controla)
    if p.area:sub(1, 2) == T("p:") and cpoints[p.area:sub(3)] then
      local t = territory[p.area]
      local val = math.min(p.min * R.PRESENCE_PER_MIN, R.PRESENCE_CAP) * R._ctrlMult(p.tag)
      val = val * bannerMult(t.zone, p.fac, p.ts) * R.decay(now - p.ts)
      t.inf[p.fac] = t.inf[p.fac] + val
      t.presence[p.fac] = t.presence[p.fac] + p.min
    end
  end
  for _, t in pairs(territory) do
    local a, h = t.inf.Alliance, t.inf.Horde
    local total = a + h
    t.pctA = total > 0 and a / total or 0.5
    if total < R.CONTROL_MIN then t.owner = T("Neutral")
    elseif t.pctA >= R.CONTROL_SHARE then t.owner = "Alliance"
    elseif t.pctA <= 1 - R.CONTROL_SHARE then t.owner = "Horde"
    else t.owner = "Disputada" end
    local names = { Alliance = T("Alianza"), Horde = T("Horda"), Disputada = T("En disputa"), Neutral = T("Neutral") }
    t.ownerText = names[t.owner] .. (total >= R.CONTROL_MIN and string.format(" (%d%% - %d%%)", math.floor(t.pctA * 100 + 0.5), 100 - math.floor(t.pctA * 100 + 0.5)) or "")
  end

  -- Puntos de la faccion por minuto de control de cada punto (temporada actual)
  do
    local full = R.contribs(cpoints, victories, recs, bannerMult, R._ctrlMult)
    -- tendencia de la ultima hora y ultimo cambio de cada punto (para verlo en directo)
    for id, clist in pairs(full) do
      local t = territory["p:" .. id]
      if t then
        t.recent = { Alliance = 0, Horde = 0 }
        for _, c in ipairs(clist) do
          if c.ts > now - 3600 then t.recent[c.fac] = (t.recent[c.fac] or 0) + c.val end
          if not t.lastTs or c.ts > t.lastTs then t.lastTs, t.lastFac = c.ts, c.fac end
        end
      end
    end
    R._online = R.onlineSteps(recs)
    local mins, wmins = R.controlMinutes(full, season.start > 0 and season.start or (now - 30 * 86400), now, R._online)
    local per = ns.cfg("ctrlPerMin") or 0
    for _, fac in ipairs({ "Alliance", "Horde" }) do
      local add = ns.round(wmins[fac] * per, 1)
      factions[fac] = factions[fac] or { points = 0, wins = 0 }
      factions[fac].ctrlPts = add
      factions[fac].ctrlMin = math.floor(mins[fac])
      factions[fac].points = factions[fac].points + add
    end
  end

  -- Enemigos (desde el punto de vista de mi faccion): a quien han matado de los
  -- mios y cuantas veces los hemos matado nosotros. Clave: nombre del personaje.
  local enemies = {}
  do
    local myFac = ns.me.fac
    local function E(char, ts, zone)
      if not char or char == "" then return nil end
      local name = ns.charName(char)
      local k = name and name:lower()
      if not k then return nil end
      local e = enemies[k]
      if not e then
        e = { key = k, char = ns.charDisplay(char), kills = 0, deaths = 0, last = 0, victims = {}, killers = {} }
        enemies[k] = e
      end
      if char:find("-") then e.char = ns.charDisplay(char) end
      if ts and ts > e.last then e.last = ts; e.zone = zone or e.zone elseif not e.zone then e.zone = zone end
      return e
    end
    local function inc(t, k) t[k] = (t[k] or 0) + 1 end
    for _, v in ipairs(victories) do
      if v.status == "ok" and v.kind == "world" then
        local wfac = v.winners[1] and v.winners[1].fac
        if v.victim.fac and v.victim.fac ~= myFac and wfac == myFac then
          local e = E(v.victim.char, v.ts, v.zone)
          if e then
            e.deaths = e.deaths + 1; e.tag = v.victim.tag; e.lvl = v.victim.lvl or e.lvl; e.class = v.victim.class or e.class
            for _, w in ipairs(v.winners) do inc(e.killers, ns.short(w.tag)) end
          end
        elseif v.victim.fac == myFac and wfac and wfac ~= myFac then
          for _, w in ipairs(v.winners) do
            local e = E(w.char, v.ts, v.zone)
            if e then e.kills = e.kills + 1; e.tag = w.tag; e.lvl = w.lvl or e.lvl; inc(e.victims, ns.short(v.victim.tag)) end
          end
        end
      end
    end
    -- (1.0.2) Zona de un asesinato sin verificar (el registro K no la guarda): la del
    -- registro de presencia Z del autor que cubre ese momento. Solo para mostrar.
    local zIdx
    local function zoneAt(tag, ts)
      if not zIdx then
        zIdx = {}
        for _, r in pairs(recs) do
          if r.t == "Z" and type(r.area) == "string" and r.area:sub(1, 2) == T("z:") then
            local a = ns.authorOf(r.id)
            if a then zIdx[a] = zIdx[a] or {}; table.insert(zIdx[a], r) end
          end
        end
      end
      local best
      for _, r in ipairs(zIdx[tag] or {}) do
        local from = r.ts - ((tonumber(r.min) or 0) + 1) * 60
        if r.ts >= ts and from <= ts and (not best or r.ts < best.ts) then best = r end
      end
      return best and best.area:sub(3) or nil
    end
    for _, k in ipairs(unvKills) do
      if k.role ~= "assist" and k.fac == myFac then
        local e = E(k.vchar, k.ts, zoneAt(k.tag, k.ts))
        if e then
          e.deaths = e.deaths + 1; e.lvl = k.vlvl or e.lvl; inc(e.killers, ns.short(k.tag))
          if (not e.class or e.class == "") and k.vclass and k.vclass ~= "" then e.class = k.vclass end -- (1.0.1)
        end
      end
    end
    for _, d in ipairs(unvDeaths) do
      if d.fac == myFac and d.enemies and d.enemies ~= "" then
        -- el primero de los enemigos que tenia cerca es el asesino probable
        local first = d.enemies:match("^(%S+)")
        local e = E(first, d.ts, d.zone)
        if e then e.kills = e.kills + 1; e.probable = true; inc(e.victims, ns.short(d.tag)) end
      end
    end
  end
  local enemyList = {}
  for _, e in pairs(enemies) do enemyList[#enemyList + 1] = e end
  table.sort(enemyList, function(a, b)
    if a.kills ~= b.kills then return a.kills > b.kills end
    if a.last ~= b.last then return a.last > b.last end
    return a.key < b.key
  end)

  -- Pendientes del jugador local
  local me = ns.me.tag
  local toAnswer, myClaims = {}, {}
  for _, c in ipairs(claimInfo) do
    if c.victim == me and (c.status == "pending" or c.status == "disputed") then toAnswer[#toAnswer + 1] = c end
    if c.claimer == me then myClaims[#myClaims + 1] = c end
  end
  table.sort(toAnswer, function(a, b) return a.claim.ts > b.claim.ts end)
  table.sort(myClaims, function(a, b) return a.claim.ts > b.claim.ts end)

  local res = {
    victories = victories, ranking = all, rankWorld = sorted("world"), rankDuel = sorted("duel"),
    standings = standings, factions = factions,
    cfg = cfg, season = season, seasons = seasons, hall = hall, adjustments = adjustments, adminRecs = adminRecs,
    cpoints = cpoints, territory = territory, eco = eco, resetTs = resetTs, rt = ns.me.rt, unvKills = unvKills, unvDeaths = unvDeaths, enemies = enemyList,
    rulesOutdated = cfg.rv and cfg.rv > ns.RULES or false,
    toAnswer = toAnswer, myClaims = myClaims, chars = chars, tagOf = tagOf, time = now,
    ach = R.computeAch(buckets, recs, eco, R._achCfg, R.achEvents(victories, unvKills, unvDeaths)),
    achDefs = select(2, R.computeAch({}, {}, nil, R._achCfg)),
    community = cstate,
  }
  R.validateTitles(res)
  ns.results = res
  -- Tras un borrado del historial, cada addon borra tambien su historial personal
  if resetTs > (db.resetSeen or 0) then
    db.resetSeen = resetTs
    db.personal = nil
    db.personalPve = nil
    db.localDeaths = {}
    if ns.Personal then ns.Personal.checked = nil end
  end
  return res
end

---------------------------------------------------------------------------
-- Recalculo (con retardo para agrupar cambios) y avisos
---------------------------------------------------------------------------
local scheduled = false
function R.schedule()
  if scheduled then return end
  scheduled = true
  C_Timer.After(0.5, function()
    scheduled = false
    local ok, res = pcall(R.resolve)
    if not ok then ns.dbg("ERROR", "Calculo: " .. ns.S(res)); return end
    R.notify(res)
    ns.fire("RESULTS", res)
  end)
end

function R.notify(res)
  local me, notified = ns.me.tag, ns.db.notified
  for _, v in ipairs(res.victories) do
    if v.status == "ok" then
      local key = (v.claim or "") .. v.kind .. v.ts .. v.victim.tag
      if not notified[key] then
        notified[key] = res.time
        if ns.ready and res.time - v.ts < 3 * 24 * 3600 then
          if v.points[me] then
            ns.fire("V_CONFIRMED", v, v.points[me])
            ns.notify("victory", string.format(T("Victoria confirmada (%s) sobre |cffffff00%s|r: |cff00ff00+%s puntos|r"),
              v.kind == "duel" and T("duelo") or T("mundo abierto"), v.victim.char or ns.short(v.victim.tag), v.points[me]))
          elseif v.victim.tag == me then
            local names = {}
            for _, w in ipairs(v.winners) do names[#names + 1] = ns.short(w.tag) end
            ns.notify("victory", T("Derrota registrada (") .. (v.kind == "duel" and T("duelo") or T("mundo abierto")) .. T(") contra ") .. table.concat(names, ", ") .. ".")
          end
        end
      end
    end
  end
  -- limpieza de avisos antiguos
  for k, t in pairs(notified) do if res.time - t > 30 * 24 * 3600 then notified[k] = nil end end
end

-- Aviso al subir de nivel un logro (0.17). La primera vez solo se apunta lo que hay.
ns.listen("RESULTS", function(res)
  if not ns.ready or not res.ach then return end
  local db, me = ns.db, ns.me.tag
  local a = res.ach[me] or {}
  local first = db.achSeen == nil
  db.achSeen = db.achSeen or {}
  local per = ns.cfg("achCoins") or 0
  for _, d in ipairs(res.achDefs or {}) do
    local lvl = R.achLevel(d, a[d.id] or 0)
    local seen = db.achSeen[d.id] or 0
    if lvl > seen and not first then
      for i = seen + 1, lvl do
        local title = d.titles and d.titles[i]
        ns.notify("achievements", string.format(T("|cffffd100¡Logro!|r %s · nivel %d%s%s"), d.name, i,
          (title and title ~= "") and (T(" · título «") .. title .. "»") or "",
          per > 0 and string.format(T(" · |cffffd100+%d monedas|r"), per * i) or ""))
      end
      if PlaySound and SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 then pcall(PlaySound, SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01) end
    end
    if lvl ~= seen then db.achSeen[d.id] = lvl end
  end
end)

ns.listen("RECORDS_ADDED", R.schedule)
ns.listen("REALMTYPE", R.schedule)
ns.listen("READY", function()
  -- Al entrar no avisamos de lo antiguo: marcamos todo como visto
  local ok, res = pcall(R.resolve)
  if ok then
    for _, v in ipairs(res.victories) do
      if v.status == "ok" then
        local key = (v.claim or "") .. v.kind .. v.ts .. v.victim.tag
        if not ns.db.notified[key] then ns.db.notified[key] = res.time end
      end
    end
    ns.fire("RESULTS", res)
  end
  C_Timer.NewTicker(60, R.schedule) -- caducidades (aceptaciones automaticas, escudos, rastreos...)
end)
end) -- ns.defer
