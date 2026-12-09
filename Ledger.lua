-- KODE PvP - Registro compartido ("la libreta")
-- Cada registro tiene id "BattleTag:secuencia". Los registros no se modifican
-- nunca: los saldos y estados se calculan siempre a partir de ellos (Rules.lua).
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local L = {}
ns.Ledger = L

-- Tipos de registro y sus campos (el orden importa para la serializacion).
-- "rt" (ultimo campo, desde 0.8.0): tipo de reino, "pvp" o "pve". Sin rt = pvp.
--  C: personaje de un jugador
--  D: muerte de un personaje del autor (mundo abierto)
--  K: prueba de victoria del autor sobre un personaje (honor / objetivo / proximidad)
--  U: duelo observado por un participante
--  M: reclamacion manual de victoria
--  V: voto sobre una reclamacion (A acepta, R rechaza, S visto)
L.SCHEMA = {
  C = { "char", "class", "fac", "rt", "cm" },
  D = { "char", "lvl", "class", "fac", "zone", "x", "y", "inst", "enemies", "rt", "cm" },
  K = { "vchar", "death", "how", "char", "lvl", "fac", "dist", "vlvl", "vclass", "rt", "cm" },
  U = { "wchar", "wlvl", "wclass", "lchar", "llvl", "lclass", "zone", "rt", "cm" },
  M = { "vtag", "vchar", "vlvl", "how", "char", "lvl", "fac", "rt", "cm" },
  V = { "claim", "verdict", "char", "lvl", "note", "rt", "cm" },
  -- A: accion de administrador o de la comunidad. "sig": firma digital del autor
  -- (Crypto.lua); las acciones del dueno y los administradores solo cuentan con ella
  A = { "action", "target", "value", "kind", "note", "rt", "cm", "sig" },
  -- Z: minutos de presencia del autor en una zona ("z:Nombre") o punto de control ("p:id")
  Z = { "area", "min", "fac", "rt", "cm" },
  -- B: compra en la tienda (se valida con el saldo al recalcular)
  B = { "item", "target", "value", "cost", "note", "fac", "rt", "cm" },
  -- L: posicion del autor mientras le rastrean (solo durante un rastreo activo)
  L = { "char", "map", "x", "y", "zone", "rt", "cm" },
}

local NUM = { lvl = true, x = true, y = true, inst = true, dist = true, wlvl = true, llvl = true, vlvl = true, min = true,
  cost = true, map = true }

function L.encode(r)
  if r.raw then return r.raw end -- registro de una version mas nueva: se reenvia tal cual
  local parts = { r.t, r.id, tostring(r.ts) }
  for _, f in ipairs(L.SCHEMA[r.t]) do
    local v = r[f]
    parts[#parts + 1] = v == nil and "" or ns.clean(v)
  end
  return table.concat(parts, "~")
end

L.MAX_LEN = 6000    -- tamano maximo de un registro (la configuracion del dueno es la mas larga)
L.MAX_FIELD = 5000  -- tamano maximo de un campo
function L.decode(s)
  -- Nada de secuencias "|" (colores, iconos, enlaces) ni registros enormes: los
  -- registros buenos nunca las llevan (ns.clean las quita al crearlos)
  if type(s) ~= "string" or #s > L.MAX_LEN or s:find("|", 1, true) or s:find(T("[%c]")) then return nil end
  local p = ns.split(s, "~")
  for i = 1, #p do if #p[i] > L.MAX_FIELD then return nil end end
  local r = { t = p[1], id = p[2], ts = tonumber(p[3]) }
  if not r.t or r.t == "" or not r.ts or not r.id or not r.id:match("^.+#%d+:%d+$") then return nil end
  local schema = L.SCHEMA[p[1]]
  if not schema then
    -- Tipo creado por una version mas nueva del addon: se guarda y se reenvia
    -- sin interpretarlo, para no romper la sincronizacion
    r.raw = s
    return r
  end
  -- Campos extra anadidos por versiones mas nuevas: se conservan para reenviarlos
  if #p > 3 + #schema then r.raw = s end
  for i, f in ipairs(schema) do
    local v = p[3 + i]
    if v and v ~= "" then
      if NUM[f] then r[f] = tonumber(v) else r[f] = v end
    end
  end
  return r
end

-- Texto que se firma: el registro entero salvo la propia firma
function L.signedText(r)
  local schema = L.SCHEMA[r.t]
  if not schema then return nil end
  local parts = { r.t, r.id, tostring(r.ts) }
  for _, f in ipairs(schema) do
    if f ~= "sig" then
      local v = r[f]
      parts[#parts + 1] = v == nil and "" or ns.clean(v)
    end
  end
  return table.concat(parts, "~")
end

-- Avanza el vector de versiones mientras haya registros contiguos
local function advance(author)
  local db = ns.db
  local v = db.vv[author] or 0
  while db.recs[author .. ":" .. (v + 1)] do v = v + 1 end
  db.vv[author] = v
end

-- Limites contra la "inundacion" (alguien con el addon modificado creando miles
-- de registros): registros por autor y dia, y fechas imposibles
L.DAY_CAP = 3000
local dayCount -- autor:dia -> registros (se calcula una vez al cargar)
local function dayKey(author, ts) return author .. ":" .. math.floor((ts or 0) / 86400) end
local function countDay(author, ts)
  if not dayCount then
    dayCount = {}
    for id, r in pairs(ns.db.recs) do
      local a = ns.authorOf(id)
      if a then local k = dayKey(a, r.ts); dayCount[k] = (dayCount[k] or 0) + 1 end
    end
  end
  local k = dayKey(author, ts)
  return dayCount[k] or 0, k
end
function L.resetCounts() dayCount = nil end

-- Anade un registro (propio o recibido). Devuelve true si era nuevo.
function L.add(r)
  local db = ns.db
  if not r or not r.id or db.recs[r.id] then return false end
  local author = ns.authorOf(r.id)
  if not author then return false end
  if author ~= ns.me.tag then
    if (r.ts or 0) > ns.now() + 3600 then return false end -- del futuro
    if countDay(author, r.ts) >= L.DAY_CAP then return false end
  end
  local _, k = countDay(author, r.ts)
  dayCount[k] = (dayCount[k] or 0) + 1
  db.recs[r.id] = r
  advance(author)
  return true
end

-- Crea un registro propio, lo guarda y lo envia a los amigos conectados
function L.create(t, fields, ts)
  local db, me = ns.db, ns.me
  if not me.tag then return nil end
  local seq = math.max(db.myseq[me.tag] or 0, db.vv[me.tag] or 0) + 1
  db.myseq[me.tag] = seq
  local r = { t = t, id = me.tag .. ":" .. seq, ts = ts or ns.now() }
  for _, f in ipairs(L.SCHEMA[t]) do r[f] = fields[f] end
  r.rt = fields.rt or me.rt -- tipo de reino (comunidad PvP o PvE) del personaje que lo crea
  -- comunidad en la que se crea ("-" = modo personal, sin comunidad)
  r.cm = fields.cm or (ns.Community and ns.Community.id()) or "-"
  -- normaliza a lo que se obtendria al decodificar
  r = L.decode(L.encode(r))
  if not r then ns.dbg("ERROR", "Registro " .. t .. " demasiado grande") return nil end
  -- Acciones de la comunidad y de administrador: firmadas con mi llave
  if t == "A" and ns.Crypto then
    local key = ns.Crypto.ensure(true)
    if key then r.sig = ns.Crypto.sign(L.signedText(r), key) end
  end
  L.add(r)
  ns.dbg("NUEVO", L.encode(r))
  ns.fire("RECORDS_ADDED", { r }, nil)
  if ns.Comm then ns.Comm.push({ r }) end
  return r
end

function L.vvString()
  local t = {}
  for a, v in pairs(ns.db.vv) do
    if v > 0 then t[#t + 1] = ns.clean(a) .. "=" .. v end
  end
  return table.concat(t, ",")
end

function L.parseVV(s)
  local vv = {}
  if not s or s == "" then return vv end
  for _, pair in ipairs(ns.split(s, ",")) do
    local a, v = pair:match("^(.+)=(%d+)$")
    if a then vv[a] = tonumber(v) end
  end
  return vv
end

-- Registros de un autor con secuencia > from (contiguos)
function L.range(author, from)
  local out, db = {}, ns.db
  local v = db.vv[author] or 0
  for i = from + 1, v do
    local r = db.recs[author .. ":" .. i]
    if r then out[#out + 1] = r end
  end
  return out
end

function L.count()
  local n = 0
  for _ in pairs(ns.db.recs) do n = n + 1 end
  return n
end

-- Posiciones de rastreo (L) de hace mas de 14 dias: solo sirven mientras dura el
-- rastreo, asi que se vacian (se queda el id para que la sincronizacion no se rompa)
L.TRIM_L_DAYS = 14
function L.trimOld()
  local limit, n = ns.now() - L.TRIM_L_DAYS * 86400, 0
  for _, r in pairs(ns.db.recs) do
    if r.t == "L" and r.map and (r.ts or 0) < limit then
      r.char, r.map, r.x, r.y, r.zone, r.raw = nil, nil, nil, nil, nil, nil
      n = n + 1
    end
  end
  return n
end

-- Registro de personaje propio (una vez por personaje o si cambia algo)
ns.listen("READY", function()
  L.trimOld()
  local me, db = ns.me, ns.db
  for _, r in pairs(db.recs) do
    if r.t == "C" and ns.authorOf(r.id) == me.tag and ns.charKey(r.char) == me.key
      and r.class == me.class and r.fac == me.fac then
      return
    end
  end
  L.create("C", { char = me.char, class = me.class, fac = me.fac })
end)
end) -- ns.defer
