-- KODE PvP - Nucleo: utilidades, base de datos, identidad y eventos
local ADDON, ns = ...
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
_G.KodePvP = ns -- acceso para depuracion (/dump KodePvP)

ns.VERSION = "1.0.2"
ns.PROTO = 3          -- version del protocolo de sincronizacion (3: 1.0.0 CurseForge, datos reiniciados)
ns.RULES = 1          -- version de las reglas de puntuacion
ns.PREFIX = "KODEPVP"

local T = ns.T -- (1.0.2) traduccion: Boot.lua y Locale_en.lua
-- El administrador es el dueño de la comunidad (Community.lua)

-- Compara versiones "a.b.c": devuelve -1, 0 o 1
function ns.cmpVersion(a, b)
  local pa, pb = {}, {}
  for n in tostring(a or "0"):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
  for n in tostring(b or "0"):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x < y and -1 or 1 end
  end
  return 0
end

-- Administrador = dueno o administrador de mi comunidad (ver Community.lua)
function ns.isAdmin()
  local Cm = ns.Community
  local role = Cm and Cm.id() and Cm.roleOf(ns.me.tag)
  return role == "owner" or role == "admin"
end
function ns.isOwner()
  local Cm = ns.Community
  return Cm and Cm.id() and Cm.roleOf(ns.me.tag) == "owner" or false
end

---------------------------------------------------------------------------
-- Utilidades seguras frente a "valores secretos"
---------------------------------------------------------------------------
function ns.isSecret(v)
  if issecretvalue then
    local ok, r = pcall(issecretvalue, v)
    return ok and r and true or false
  end
  return false
end

-- (1.0.1) Booleanos de la API que pueden ser secretos: compararlos directamente
-- da error ("attempt to compare ... a secret boolean value"). Si es secreto, no se sabe.
function ns.isTrue(v)
  if ns.isSecret(v) then return false end
  return v == true
end
function ns.truthy(v)
  if ns.isSecret(v) then return false end
  return v ~= nil and v ~= false
end

function ns.S(v)
  if v == nil then return "" end
  if ns.isSecret(v) then return "" end
  local ok, r = pcall(tostring, v)
  return ok and r or ""
end

function ns.try(fn, ...)
  if type(fn) ~= "function" then return false end
  return pcall(fn, ...)
end

function ns.now()
  local ok, t = ns.try(GetServerTime)
  if ok and type(t) == "number" then return t end
  return time()
end

-- Quita los caracteres que usamos como separadores en los mensajes
function ns.clean(v)
  return (ns.S(v):gsub(T("[|~%^;,=\n\r]"), " "))
end

function ns.split(s, sep)
  local t, start = {}, 1
  while true do
    local i = s:find(sep, start, true)
    if not i then t[#t + 1] = s:sub(start); break end
    t[#t + 1] = s:sub(start, i - 1)
    start = i + 1
  end
  return t
end

function ns.round(v, d)
  local m = 10 ^ (d or 1)
  return math.floor(v * m + 0.5) / m
end

-- Autor de un registro a partir de su id "Tag#1234:15"
function ns.authorOf(id)
  return id and id:match("^(.+):%d+$")
end

-- Nombre corto de un BattleTag ("Jugador#1234" -> "Jugador")
function ns.short(tag)
  return tag and (tag:match("^([^#]+)") or tag) or "?"
end

-- Nombres de personaje: el juego usa "Nombre-Reino" o "Nombre Reino".
-- Los nombres de personaje no llevan espacios ni guiones.
function ns.charDisplay(full)
  full = ns.S(full)
  if full == "" then return nil end
  local name, realm = full:match("^([^%s%-]+)[%s%-](.+)$")
  if not name then return full end
  return name .. "-" .. realm
end

function ns.charKey(full)
  full = ns.S(full)
  if full == "" then return nil end
  local name, realm = full:match("^([^%s%-]+)[%s%-](.+)$")
  if not name then name, realm = full, "" end
  realm = realm:gsub(T("[%s%-']"), "")
  return (name .. "-" .. realm):lower()
end

function ns.charName(full)
  local d = ns.charDisplay(full)
  return d and (d:match("^([^%-]+)") or d) or "?"
end

-- Nombre completo para mostrar: en Forever los personajes tienen nombre y apellido
-- (el juego los da como "Nombre-Apellido")
function ns.fullName(full)
  local d = ns.charDisplay(full)
  if not d then return "?" end
  return (d:gsub("%-", " ", 1))
end

-- Mapa de zona (tipo 3) en el que esta el jugador
function ns.zoneMapID()
  local ok, id = ns.try(C_Map and C_Map.GetBestMapForUnit, "player")
  if not ok or type(id) ~= "number" or ns.isSecret(id) then return nil end
  for _ = 1, 6 do
    local okI, info = ns.try(C_Map.GetMapInfo, id)
    if not okI or not info then return id end
    if tonumber(info.mapType) == 3 or not info.parentMapID or info.parentMapID == 0 then return id end
    if tonumber(info.mapType) and tonumber(info.mapType) < 3 then return id end
    id = info.parentMapID
  end
  return id
end

-- Nombre de una zona guardada ("m1429" -> nombre en tu idioma; los textos antiguos, tal cual)
local zoneCache = {}
function ns.zoneName(z)
  z = ns.S(z)
  local id = tonumber(z:match("^m(%d+)$") or "")
  if not id then return z end
  if zoneCache[id] == nil then
    local ok, info = ns.try(C_Map and C_Map.GetMapInfo, id)
    zoneCache[id] = (ok and info and type(info.name) == "string" and info.name ~= "") and info.name or false
  end
  return zoneCache[id] or z
end

function ns.out(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd700[KODE PvP]|r " .. msg)
end

-- (0.17.3) Mensajes automaticos en el chat: cada tipo se puede apagar y los que se
-- repiten tienen un intervalo minimo (Opciones > Mensajes en el chat). Lo que sale
-- como respuesta a algo que haces tu (comprar, unirte...) usa ns.out y sale siempre.
-- { id, texto, segundos entre avisos (nil = sin limite) }
ns.MSG = {
  { "kills", T("Tus asesinatos y muertes") },
  { "victory", T("Victorias y derrotas confirmadas") },
  { "coins", T("Monedas ganadas (misiones y recompensas)") },
  { "achievements", T("Logros, rangos y temporadas") },
  { "threats", T("Te rastrean o ponen precio a tu cabeza") },
  { "trackPos", T("Posición del enemigo que rastreas"), 60 },
  { "kos", T("Enemigos de tu lista cerca o vistos"), 120 },
  { "claims", T("Reclamaciones de victoria contra ti") },
  { "points", T("Entrar y salir de puntos de control") },
  { "territory", T("Estado de los puntos de tu mapa"), 120 },
  { "layers", T("Aliados en otra capa"), 1800 },
  { "community", T("Comunidad e invitaciones") },
  { "version", T("Hay una versión nueva"), 3600 },
  { "errors", T("Errores del addon (para reportarlos)"), 300 },
}
ns.MSG_BY = {}
for _, m in ipairs(ns.MSG) do ns.MSG_BY[m[1]] = m end

function ns.msgOn(kind)
  local st = ns.db and ns.db.settings
  if not st then return true end
  if st.msgSilent then return false end
  return not (st.msg and st.msg[kind] == false)
end
function ns.msgEvery(kind)
  local st = ns.db and ns.db.settings
  local v = st and st.msgEvery and tonumber(st.msgEvery[kind])
  if v then return v end
  local m = ns.MSG_BY[kind]
  return m and m[3] or 0
end
local msgLast = {}
-- Escribe un mensaje automatico si ese tipo esta activado y ha pasado su intervalo
-- (key: para contar el intervalo por separado, p. ej. por jugador). Devuelve si salio.
function ns.notify(kind, msg, key)
  if not ns.msgOn(kind) then return false end
  local every = ns.msgEvery(kind)
  if every > 0 then
    local k = kind .. "|" .. tostring(key or "")
    local t = ns.now()
    if msgLast[k] and t - msgLast[k] < every then return false end
    msgLast[k] = t
  end
  ns.out(msg)
  return true
end

-- Errores del addon (como BugSack, pero solo los nuestros): se guardan para el
-- diagnostico y se avisa en la barra de abajo
ns.ERRORS_MAX = 30
function ns.captureError(msg, stack)
  if not ns.db then return end
  local list = ns.db.errors or {}
  ns.db.errors = list
  msg = tostring(msg or "?")
  for _, e in ipairs(list) do
    if e.msg == msg then e.count = (e.count or 1) + 1; e.ts = ns.now(); ns.fire("ERRORS"); return end
  end
  table.insert(list, 1, { msg = msg, stack = stack and tostring(stack):sub(1, 1500) or nil, ts = ns.now(), ver = ns.VERSION, count = 1 })
  while #list > ns.ERRORS_MAX do table.remove(list) end
  ns.newErrors = (ns.newErrors or 0) + 1
  ns.fire("ERRORS")
  -- Aviso para que lo reporten (como mucho uno cada 5 minutos)
  if not ns.lastErrorNotice or ns.now() - ns.lastErrorNotice >= math.max(30, ns.msgEvery("errors")) then
    ns.lastErrorNotice = ns.now()
    if C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(ns.errorNotice) end) else pcall(ns.errorNotice) end
  end
end

-- A quien hay que enviar los errores: el dueno de la comunidad
function ns.errorReportTo()
  local st = ns.results and ns.results.community
  local owner = st and st.owner
  if owner and owner ~= ns.me.tag then return ns.short(owner), owner end
  return nil
end

function ns.errorNotice()
  if not ns.msgOn("errors") then return end
  local to = ns.errorReportTo()
  ns.out(T("|cffff4040Ha habido un error en KODE PvP que conviene reportar.|r Pulsa el botón rojo «Errores» de abajo (o escribe /kpvp diag), ") ..
    T("copia todo con Ctrl+A y Ctrl+C y ") .. (to and (T("envíaselo a |cffffd100") .. to .. T("|r (el administrador de tu comunidad).")) or T("guárdalo para revisarlo.")))
  if RaidNotice_AddMessage and RaidWarningFrame then
    pcall(RaidNotice_AddMessage, RaidWarningFrame, T("KODE PvP: ha habido un error. Pulsa «Errores» abajo para reportarlo."), { r = 1, g = 0.3, b = 0.3 })
  end
end

do -- engancharse al gestor de errores del juego sin quitar el que hubiera
  local ok, prev = pcall(function() return geterrorhandler and geterrorhandler() end)
  if ok and seterrorhandler then
    pcall(seterrorhandler, function(msg, ...)
      if type(msg) == "string" and msg:find("KodePvP", 1, true) then
        pcall(ns.captureError, msg, debugstack and debugstack(2) or nil)
      end
      if prev then return prev(msg, ...) end
    end)
  end
end

function ns.dbg(kind, text)
  if not ns.db then return end
  if kind == "ERROR" then pcall(ns.captureError, text, nil) end
  local d = ns.db.debug
  d[#d + 1] = date("%d/%m %H:%M:%S", ns.now()) .. " | " .. kind .. " | " .. (text or "")
  while #d > 800 do table.remove(d, 1) end
  if ns.db.settings.debug then
    DEFAULT_CHAT_FRAME:AddMessage("|cff888888[KPvP " .. kind .. T("]|r ") .. (text or ""))
  end
end

---------------------------------------------------------------------------
-- Eventos del juego y eventos internos
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
local gameHandlers, internal = {}, {}

frame:SetScript("OnEvent", function(_, event, ...)
  local list = gameHandlers[event]
  if not list then return end
  for _, fn in ipairs(list) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.dbg("ERROR", event .. ": " .. ns.S(err)) end
  end
end)

function ns.on(event, fn)
  if not gameHandlers[event] then
    gameHandlers[event] = {}
    local ok = pcall(frame.RegisterEvent, frame, event)
    if not ok then
      ns.missingEvents = ns.missingEvents or {}
      table.insert(ns.missingEvents, event)
    end
  end
  table.insert(gameHandlers[event], fn)
end

-- (1.0.2) Lanza a mano un evento del juego (Boot.lua: ADDON_LOADED llega antes de que
-- se ejecuten los modulos)
function ns.dispatchGame(event, ...)
  local list = gameHandlers[event]
  if not list then return end
  for _, fn in ipairs(list) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.dbg("ERROR", event .. ": " .. ns.S(err)) end
  end
end

function ns.listen(name, fn)
  internal[name] = internal[name] or {}
  table.insert(internal[name], fn)
end

function ns.fire(name, ...)
  for _, fn in ipairs(internal[name] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok then ns.dbg("ERROR", name .. ": " .. ns.S(err)) end
  end
end

---------------------------------------------------------------------------
-- Base de datos (SavedVariables de cuenta)
---------------------------------------------------------------------------
local function initDB()
  KodePvPDB = KodePvPDB or {}
  local db = KodePvPDB
  -- Reinicio de datos al cambiar de protocolo (0.17: comunidades firmadas). Se
  -- conservan los ajustes de la ventana, el tipo de reino y la llave.
  if (db.proto or 1) < ns.PROTO then
    local had = db.recs ~= nil and next(db.recs) ~= nil
    local keep = { settings = db.settings, rtChar = db.rtChar, key = db.key }
    for k in pairs(db) do db[k] = nil end
    for k, v in pairs(keep) do db[k] = v end
    if had then db.wiped = ns.VERSION end
  end
  db.proto = ns.PROTO
  db.recs = db.recs or {}            -- registros compartidos: id -> registro
  db.vv = db.vv or {}                -- vector de versiones: autor -> ultima secuencia contigua
  db.myseq = db.myseq or {}          -- tag propio -> ultima secuencia usada
  db.players = db.players or {}      -- presencia: tag -> {char, class, lvl, fac, zone, seen}
  db.localDeaths = db.localDeaths or {} -- muertes propias (no publicadas aun)
  db.pos = db.pos or {}              -- historial de posicion en combate
  db.evalDeaths = db.evalDeaths or {} -- muertes ajenas ya comparadas con mi posicion
  db.debug = db.debug or {}
  db.settings = db.settings or {}
  if db.settings.minimapAngle == nil then db.settings.minimapAngle = 200 end
  -- (0.17.3) los avisos sueltos de antes pasan a Mensajes en el chat
  local s = db.settings
  s.msg = s.msg or {}
  s.msgEvery = s.msgEvery or {}
  if s.layerWarn == false and s.msg.layers == nil then s.msg.layers = false end
  if s.pointAlert == false and s.msg.points == nil then s.msg.points = false end
  if s.terrAlert == false and s.msg.territory == nil then s.msg.territory = false end
  if tonumber(s.terrEvery) and s.msgEvery.territory == nil then s.msgEvery.territory = tonumber(s.terrEvery) end
  s.layerWarn, s.pointAlert, s.terrAlert, s.terrEvery = nil, nil, nil, nil
  db.notified = db.notified or {}
  db.kos = db.kos or {}                -- lista "matar a la vista": clave -> {char, added, auto}
  db.rtChar = db.rtChar or {}          -- tipo de reino detectado por personaje: clave -> "pvp"/"pve"
  ns.db = db
end

---------------------------------------------------------------------------
-- Identidad: el jugador es su BattleTag; los personajes cuelgan de el
---------------------------------------------------------------------------
ns.me = {}

function ns.refreshMe()
  local me = ns.me
  local okT, _, tag = ns.try(BNGetInfo)
  if okT and type(tag) == "string" and tag ~= "" and not ns.isSecret(tag) then me.tag = tag end
  local okN, name, realm = ns.try(UnitName, "player")
  if okN and name then
    me.name = ns.S(name)
    me.realm = ns.S(realm)
    if me.realm == "" then
      local okR, r = ns.try(GetNormalizedRealmName)
      me.realm = okR and ns.S(r) or ""
    end
    me.char = me.realm ~= "" and (me.name .. "-" .. me.realm) or me.name
    me.key = ns.charKey(me.char)
  end
  local okL, lvl = ns.try(UnitLevel, "player"); me.lvl = okL and tonumber(ns.S(lvl)) or me.lvl
  local okC, _, cls = ns.try(UnitClass, "player"); me.class = okC and ns.S(cls) or me.class
  local okF, fac = ns.try(UnitFactionGroup, "player"); me.fac = okF and ns.S(fac) or me.fac
  local okZ, zone = ns.try(GetRealZoneText)
  me.zoneText = okZ and ns.S(zone) or ""
  -- (0.17.5) La zona se guarda y se comparte por su numero de mapa ("m1429"), igual
  -- en todos los idiomas; cada uno la ve con el nombre de su juego (ns.zoneName)
  local zid = ns.zoneMapID()
  me.zoneKey = zid and ("m" .. zid) or nil
  -- (1.0.0) la zona se guarda por su numero de mapa: igual en todos los idiomas
  me.zone = me.zoneKey or me.zoneText
  me.rt = ns.realmType()
  return me.tag ~= nil
end

---------------------------------------------------------------------------
-- Tipo de reino (PvP / PvE): cada tipo es una comunidad independiente
-- (rankings, territorio, monedas, radar...). Orden: lo que elija el jugador en
-- Opciones > nombre del reino ("... PvP" / "... PvE") > comportamiento en zonas
-- en disputa > PvP por defecto.
---------------------------------------------------------------------------
function ns.realmTypeFromName()
  local ok, rn = ns.try(GetRealmName)
  rn = ok and ns.S(rn):lower() or ""
  if rn:find("pvp", 1, true) then return "pvp" end
  if rn:find("pve", 1, true) or rn:find("normal", 1, true) then return "pve" end
  return nil
end

-- (0.17.3) Ya no se puede elegir a mano: lo marca el reino en el que juegas
function ns.realmType()
  local byName = ns.realmTypeFromName()
  if byName then return byName end
  local key = ns.me and ns.me.key
  local det = key and ns.db and ns.db.rtChar and ns.db.rtChar[key]
  if det then return det end
  return "pvp"
end

-- ¿Es de mi comunidad un registro / jugador con este tipo de reino?
-- (los registros antiguos, sin tipo, son de PvP)
function ns.rtOf(rt) return (rt == "pve") and "pve" or "pvp" end
function ns.sameRT(rt) return ns.rtOf(rt) == (ns.me.rt or "pvp") end
-- Igual, pero sin dato no vale: las versiones antiguas (antes de 0.8) no dicen
-- su tipo de reino y podrian ser de un reino PvE
function ns.knownRT(rt) return rt ~= nil and rt ~= "" and ns.sameRT(rt) end
function ns.playerRT(tag)
  if tag == ns.me.tag then return true end
  local p = tag and ns.db and ns.db.players[tag]
  return p ~= nil and ns.knownRT(p.rt)
end

-- Deteccion por comportamiento: en un reino PvP, en zona en disputa, el juego te
-- activa el JcJ solo (sin que lo pidas); en uno PvE no.
function ns.detectRealmType()
  if not ns.db or not ns.me.key or ns.inInstance() then return end
  if ns.realmTypeFromName() then return end
  local f = (C_PvP and C_PvP.GetZonePVPInfo) or GetZonePVPInfo
  if not f then return end
  local ok, pvpType = ns.try(f)
  if not ok or pvpType ~= "contested" then return end
  local okR, resting = ns.try(IsResting)
  if okR and ns.isTrue(resting) then return end
  local okP, flagged = ns.try(UnitIsPVP, "player")
  if not okP or ns.isSecret(flagged) or type(flagged) ~= "boolean" then return end
  local okD, desired = ns.try(GetPVPDesired)
  local det
  if flagged and not (okD and ns.isTrue(desired)) then det = "pvp" elseif not flagged then det = "pve" end
  if det and ns.db.rtChar[ns.me.key] ~= det then
    ns.db.rtChar[ns.me.key] = det
    local before = ns.me.rt
    ns.me.rt = ns.realmType()
    if before ~= ns.me.rt then ns.fire("REALMTYPE", ns.me.rt) end
  end
end

function ns.inInstance()
  local ok, inInst = ns.try(IsInInstance)
  return ok and inInst == true
end

-- ¿Se puede crear aqui un punto de control? Fuera de instancias y ciudades
-- (descanso) y solo en territorio en disputa entre Alianza y Horda.
function ns.pointPlaceOK()
  if ns.inInstance() then return false, T("No se puede crear dentro de una instancia.") end
  local okR, resting = ns.try(IsResting)
  if okR and ns.isTrue(resting) then return false, T("No se puede crear en una ciudad o posada.") end
  local pvp
  local f = (C_PvP and C_PvP.GetZonePVPInfo) or GetZonePVPInfo
  if f then local ok, t = ns.try(f); if ok and type(t) == "string" and not ns.isSecret(t) then pvp = t end end
  if pvp == "contested" then return true end
  if pvp == nil or pvp == "" then
    -- sin dato del juego: vale si es uno de los mapas en disputa conocidos
    local map = ns.Radar and ns.Radar.mapPos and ns.Radar.mapPos()
    if map and ns.Rules and ns.Rules.FIXED_BY_MAP and ns.Rules.FIXED_BY_MAP[map] then return true end
  end
  return false, T("Solo en territorio en disputa entre Alianza y Horda (no en ciudades ni zonas de una facción).")
end

-- Iconos para meter en textos: clase, faccion y barras de color
function ns.classIcon(class, size)
  local tc = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
  if not tc then return "" end
  size = size or 14
  return string.format("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes:%d:%d:0:0:256:256:%d:%d:%d:%d|t ",
    size, size, math.floor(tc[1] * 256), math.floor(tc[2] * 256), math.floor(tc[3] * 256), math.floor(tc[4] * 256))
end

ns.FAC_ICON = { Alliance = "Interface\\Icons\\INV_BannerPVP_02", Horde = "Interface\\Icons\\INV_BannerPVP_01",
  Neutral = "Interface\\Icons\\Ability_DualWield", Disputada = "Interface\\Icons\\Ability_DualWield" }
function ns.facIcon(fac, size)
  local p = ns.FAC_ICON[fac or T("Neutral")] or ns.FAC_ICON.Neutral
  size = size or 14
  return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t ", p, size, size)
end

-- Moneda de KODE PvP (textura propia con la K)
ns.COIN_TEX = "Interface\\AddOns\\KodePvP\\media\\coin"
function ns.coin()
  -- tamano 0 = la altura de la letra del texto (asi no se sale ni tapa nada)
  return "|T" .. ns.COIN_TEX .. T(":0|t")
end

-- Barra de color en texto: tramos { {frac, r, g, b}, ... } (0-255), ancho total w
function ns.texBar(parts, w, h)
  local out = {}
  for _, p in ipairs(parts) do
    local pw = math.floor((p[1] or 0) * w + 0.5)
    if pw >= 1 then
      out[#out + 1] = string.format("|TInterface\\Buttons\\WHITE8X8:%d:%d:0:0:8:8:0:8:0:8:%d:%d:%d|t", h or 10, pw, p[2], p[3], p[4])
    end
  end
  return table.concat(out)
end

-- Posicion en el mundo (yardas) y continente
function ns.worldPos()
  local ok, a, b, _, inst = ns.try(UnitPosition, "player")
  if ok and type(a) == "number" and not ns.isSecret(a) then
    return ns.round(a, 1), ns.round(b, 1), inst
  end
  return nil
end

ns.on("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  initDB()
end)

ns.on("PLAYER_LOGIN", function()
  if not ns.db then initDB() end
  local function start(attempt)
    if ns.refreshMe() then
      ns.dbg("INICIO", string.format("%s | %s nivel %s %s %s | v%s", ns.me.tag, ns.me.char, ns.S(ns.me.lvl), ns.me.class, ns.me.fac, ns.VERSION))
      ns.ready = true
      ns.fire("READY")
      if ns.db.wiped then
        ns.db.wiped = nil
        C_Timer.After(6, function()
          ns.out(T("|cffffd700Versión ") .. ns.VERSION .. T(": los datos se han reiniciado. Crea o únete de nuevo a la comunidad con el código nuevo.|r"))
        end)
      end
    elseif attempt < 10 then
      C_Timer.After(3, function() start(attempt + 1) end)
    else
      ns.out(T("No se ha podido leer tu BattleTag. KODE PvP necesita Battle.net para funcionar."))
    end
  end
  start(1)
end)

ns.on("PLAYER_LEVEL_UP", function(lvl) ns.me.lvl = tonumber(ns.S(lvl)) or ns.me.lvl end)
ns.on("ZONE_CHANGED_NEW_AREA", function() ns.refreshMe() end)

---------------------------------------------------------------------------
-- Configuracion: todo lo ajustable por el administrador
-- Los valores viajan en el historial (accion "cfg"), asi que todos los
-- addons usan los mismos. ns.cfg(clave) devuelve el valor vigente.
---------------------------------------------------------------------------
ns.CFG = {
  { s = T("Puntos") },
  { "world", T("Puntos base en mundo abierto"), 20 },
  { "duel", T("Puntos base en duelo"), 10 },
  { "step", T("Factor por nivel de diferencia (0,1 = 10 %)"), 0.1 },
  { "max", T("Multiplicador máximo por nivel"), 3 },
  { "floor", T("Multiplicador mínimo (y mínimo garantizado)"), 0.1 },
  { "rep", T("Mundo: penalización por repetir víctima en 24 h (0,1 = 10 %)"), 0.1 },
  { "unvPct", T("Mundo: puntos al matar a alguien sin el addon (1 = igual que con addon)"), 1 },
  { "medalPct", T("Extra por vencer a un medallista de su facción: % para el oro (plata 2/3, bronce 1/3)"), 50 },
  { "unvDay", T("Mundo: asesinatos sin addon que puntúan al día (0 = sin tope)"), 0 },
  { "unvVictim", T("Mundo: de ellos, máximo por la misma víctima al día (0 = sin tope)"), 0 },
  { "auto", T("Horas para aceptar sola una reclamación"), 24 },
  { s = T("Territorio") },
  { "terrDays", T("Días que cuentan para el territorio"), 7 },
  { "presMin", T("Influencia por minuto de presencia"), 0.2 },
  { "presCap", T("Tope de influencia por presencia (jugador, zona y día)"), 12 },
  { "ctrlShare", T("Porcentaje para controlar una zona (0,55 = 55 %)"), 0.55 },
  { "ctrlMin", T("Influencia mínima para que un punto tenga dueño"), 10 },
  { "ctrlHalfLife", T("Pérdida de influencia: horas hasta que vale la mitad (0 = no se pierde)"), 48 },
  { "ctrlPerMin", T("Puntos para la facción por cada minuto que controla un punto (0,01 = 0,6 por hora)"), 0.01 },
  { "rankCtrl", T("Territorio: influencia extra por cada rango por encima de Recluta (0,1 = +10 %)"), 0.1 },
  { "ctrlNeedEnemy", T("Puntos por control solo con enemigos conectados (1 = sí, 0 = no)"), 1 },
  { "ctrlPerEnemy", T("Puntos por control: extra por cada enemigo conectado más (0,25 = +25 %)"), 0.25 },
  { "ctrlEnemyMax", T("Puntos por control: máximo de enemigos conectados que cuentan"), 5 },
  { "ctrlDiscount", T("Descuento en la tienda por cada punto que controla tu facción (0,02 = 2 %)"), 0.02 },
  { "ctrlDiscMax", T("Descuento máximo en la tienda (0,3 = 30 %)"), 0.3 },
  { "pointRadius", T("Radio de los puntos de control (metros)"), 80 },
  { "bannerMult", T("Multiplicador del estandarte de zona"), 1.5 },
  { s = T("Monedas") },
  { "worldRate", T("Monedas por punto de victoria en mundo abierto"), 0.5 },
  { "duelRate", T("Monedas por punto de duelo"), 0.3 },
  { "pointBonus", T("Multiplicador de monedas por vencer en un punto de control"), 1.5 },
  { "killCoins", T("Monedas por asesinato sin confirmar de alguien CON addon (antes del nivel)"), 2 },
  { "killDayCap", T("Máximo de esos asesinatos sin confirmar que pagan al día"), 20 },
  { "killVictimCap", T("Máximo por la misma víctima al día"), 3 },
  { "pointMinPerCoin", T("Minutos en un punto de control por moneda"), 5 },
  { "pointDayCap", T("Máximo de monedas al día por puntos de control"), 12 },
  { s = T("Tienda: precios") },
  { "pShield", T("Escudo"), 40 },
  { "pTrack", T("Rastreo"), 60 },
  { "pBoost", T("Potenciador x2"), 80 },
  { "pBanner", T("Estandarte de zona"), 120 },
  { "pPoint", T("Punto de control propio"), 200 },
  { "pTitle", T("Título"), 100 },
  { "minBounty", T("Recompensa por cabeza mínima"), 10 },
  { s = T("Tienda: duración (minutos)") },
  { "dShield", T("Escudo"), 30 },
  { "dTrack", T("Rastreo"), 3 },
  { "dBoost", T("Potenciador x2"), 60 },
  { "dBanner", T("Estandarte de zona"), 120 },
  { "dPoint", T("Punto de control propio (días)"), 7 },
  { s = T("Misiones diarias: premio y objetivo") },
  { "dailyCount", T("Misiones diarias cada día (de 1 a 6)"), 5 },
  { "rd1", T("Victorias en mundo abierto: premio"), 15 }, { "nd1", T("Victorias en mundo abierto: cuántas"), 1 },
  { "rd2", T("Matar enemigos: premio"), 15 }, { "nd2", T("Matar enemigos: cuántos"), 3 },
  { "rd3", T("Ganar duelos: premio"), 10 }, { "nd3", T("Ganar duelos: cuántos"), 1 },
  { "rd4", T("Minutos en puntos de control: premio"), 15 }, { "nd4", T("Minutos en puntos de control: cuántos"), 10 },
  { "rd5", T("Vencer a alguien de tu nivel o más: premio"), 20 }, { "nd5", T("Vencer a alguien de tu nivel o más: cuántos"), 1 },
  { "rd7", T("Venganzas: premio"), 20 }, { "nd7", T("Venganzas: cuántas"), 1 },
  { s = T("Misiones de progreso (al completarlas, la siguiente pide más y paga más)") },
  { "cn1", T("Cazador incansable: enemigos a matar en el nivel 1"), 5 }, { "cr1", T("Cazador incansable: premio del nivel 1"), 30 },
  { "cn2", T("Guardián del territorio: minutos en puntos en el nivel 1"), 30 }, { "cr2", T("Guardián del territorio: premio del nivel 1"), 30 },
  { "cn3", T("Azote del enemigo: victorias en mundo abierto en el nivel 1"), 3 }, { "cr3", T("Azote del enemigo: premio del nivel 1"), 30 },
  { "chainGrow", T("Misiones de progreso: lo que pide cada nivel más que el anterior (1,5 = +50 %)"), 1.5 },
  { "chainRewardGrow", T("Misiones de progreso: premio de cada nivel más que el anterior (1,3 = +30 %)"), 1.3 },
  { s = T("Logros") },
  { "achCoins", T("Monedas por logro: el nivel N paga N veces esto (0 = sin premio)"), 10 },
  { s = T("Mapa y radar") },
  { "posAll", T("Compartir posiciones también con el enemigo (1 = sí, 0 = no)"), 0 },
  { "posForce", T("Obligar a compartir la posición exacta (1 = sí, 0 = cada uno elige)"), 1 },
  { "posEnemyRank", T("Enemigos en el mapa: 1 = solo los de rango inferior al tuyo, 0 = todos"), 1 },
  { "rankPower", T("Escudo y rastreo: duración extra por cada rango por encima de Recluta (0,1 = +10 %)"), 0.1 },
  { "bountyShare", T("Recompensa por cabeza: parte de los puntos del asesinato para quien la puso (0,5 = mitad)"), 0.5 },
  { "posEvery", T("Segundos entre envíos de posición"), 15 },
  { "allyFresh", T("Segundos que se muestra la posición de un jugador"), 60 },
  { "sightFresh", T("Segundos que se muestra un avistamiento"), 120 },
  { s = T("Rangos (puntos de mundo abierto)") },
  { "rank2", T("Explorador"), 20 }, { "rank3", T("Rastreador"), 60 }, { "rank4", T("Cazador I"), 120 },
  { "rank5", T("Cazador II"), 200 }, { "rank6", T("Cazador III"), 300 }, { "rank7", T("Depredador"), 450 },
  { "rank8", T("Verdugo"), 650 }, { "rank9", T("Señor de la guerra"), 900 }, { "rank10", T("Leyenda"), 1200 },
  { s = T("Otros") },
  { "revengeHours", T("Horas para que cuente una venganza"), 24 },
  { "kosAlertEvery", T("Segundos entre avisos del mismo jugador de tu lista"), 120 },
  { "announceMax", T("Máximo de anuncios en el chat por minuto"), 3 },
}
ns.CFG_DEFAULT = {}
for _, d in ipairs(ns.CFG) do if d[1] then ns.CFG_DEFAULT[d[1]] = d[3] end end
ns.cfgv = {}

function ns.cfg(key)
  local v = ns.cfgv[key]
  if v == nil then v = ns.CFG_DEFAULT[key] end
  return v
end

-- "clave:valor/clave:valor" <-> tabla
function ns.encodeCfg(t)
  local parts = {}
  for _, d in ipairs(ns.CFG) do
    if d[1] and t[d[1]] ~= nil then parts[#parts + 1] = d[1] .. ":" .. tostring(t[d[1]]) end
  end
  return table.concat(parts, "/")
end

function ns.decodeCfg(s, into)
  into = into or {}
  for _, pair in ipairs(ns.split(s or "", "/")) do
    local k, v = pair:match("^(%w+):(.+)$")
    v = tonumber(v)
    if k and v and ns.CFG_DEFAULT[k] ~= nil and v >= 0 then into[k] = v end
  end
  return into
end
end) -- ns.defer
