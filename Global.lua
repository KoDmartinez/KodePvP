-- KODE PvP - Ranking global (0.17.5)
-- Todos los jugadores con el addon, sean o no de tu comunidad. Cada addon publica un
-- resumen firmado de sus numeros (nunca el historial) por un canal oculto comun y a
-- sus amigos de Battle.net, y reenvia de vez en cuando los que conoce: asi llegan
-- tambien a quien no coincide contigo y cruzan de faccion y de reino a traves de los
-- amigos de Battle.net. PvP y PvE van siempre por separado.
--
-- El jugador se identifica por la huella de su llave publica (no por su BattleTag):
-- nadie puede publicar a nombre de otro y no se comparte el BattleTag.
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local G = {}
ns.Global = G

G.PREFIX = "KPVGLB"
G.VERSION = 1
local CHUNK = 230          -- bytes por mensaje en el canal
local MAX_AGE = 30 * 86400 -- resumenes de hace mas de 30 dias se olvidan
local PUBLISH_EVERY = 600  -- cada 10 minutos (o al cambiar, como mucho cada 2)
local RELAY_N = 3          -- resumenes ajenos que se reenvian al canal en cada ronda
local BN_RELAY_N = 12      -- y a cada amigo de Battle.net

local function chanName() return "KodePvPGlb" .. ((ns.me and ns.me.rt == "pve") and "PvE" or "PvP") end
G.chanName = chanName

function G.enabled() return ns.db and ns.db.settings.globalShare ~= false end

-- Identificador: huella de mi llave publica
function G.myId()
  local key = ns.Crypto and ns.Crypto.myKey()
  return key and ns.Crypto.sha256(key.n):sub(1, 16) or nil
end

---------------------------------------------------------------------------
-- Resumen: campos en orden (el ultimo es la firma)
---------------------------------------------------------------------------
G.FIELDS = { "v", "id", "char", "class", "lvl", "fac", "rt", "realm", "wp", "wk", "wa", "wd", "dp", "dw", "dl", "pk", "pd", "season", "ts", "n" }

local function encodeFields(e)
  local t = {}
  for i, f in ipairs(G.FIELDS) do t[i] = ns.clean(e[f] == nil and "" or e[f]) end
  return table.concat(t, "~")
end

function G.mySummary()
  local key = ns.Crypto and ns.Crypto.myKey()
  local res = ns.results
  if not key or not res or not ns.me.tag then return nil end
  local s = res.standings and res.standings[ns.me.tag] or {}
  local w = s.world or { points = 0, wins = 0, losses = 0 }
  local d = s.duel or { points = 0, wins = 0, losses = 0 }
  local pk, pd = 0, 0
  if ns.Personal and ns.Personal.declared then pk, pd = ns.Personal.declared() end
  local okR, realm = ns.try(GetRealmName)
  local e = { v = G.VERSION, id = G.myId(), char = ns.me.char, class = ns.me.class, lvl = ns.me.lvl, fac = ns.me.fac,
    rt = ns.me.rt or "pvp", realm = okR and ns.S(realm) or "", wp = ns.round(w.points, 1), wk = w.wins, wa = w.assists or 0, wd = w.losses,
    dp = ns.round(d.points, 1), dw = d.wins, dl = d.losses, pk = pk or 0, pd = pd or 0,
    season = res.season and res.season.name or "", ts = ns.now(), n = key.n }
  local text = encodeFields(e)
  e.sig = ns.Crypto.sign(text, key)
  return e, text .. "~" .. (e.sig or "")
end

local NUMF = { v = true, lvl = true, wp = true, wk = true, wa = true, wd = true, dp = true, dw = true, dl = true, pk = true, pd = true, ts = true }

function G.decode(s)
  if type(s) ~= "string" or #s > 1200 or s:find("|", 1, true) then return nil end
  local p = ns.split(s, "~")
  if #p ~= #G.FIELDS + 1 then return nil end
  local e = {}
  for i, f in ipairs(G.FIELDS) do
    local v = p[i]
    if NUMF[f] then e[f] = tonumber(v) else e[f] = v end
  end
  e.sig = p[#p]
  if e.v ~= G.VERSION or not e.id or not e.ts or not e.n or e.n == "" then return nil end
  -- la huella tiene que ser la de su llave y la firma, de esa llave
  if not ns.Crypto or ns.Crypto.sha256(e.n):sub(1, 16) ~= e.id then return nil end
  local text = table.concat(p, "~", 1, #G.FIELDS)
  if not ns.Crypto.verify(text, e.sig, e.n) then return nil end
  -- valores imposibles
  if e.ts > ns.now() + 3600 or (e.lvl and (e.lvl < 1 or e.lvl > 100)) or (e.wp or 0) < 0 or (e.wp or 0) > 1e7 then return nil end
  e.raw = s
  return e
end

-- Guarda un resumen si es nuevo; devuelve true si lo era
function G.store(e)
  if not e or e.rt ~= (ns.me.rt or "pvp") then return false end -- PvP y PvE nunca se mezclan
  local db = ns.db.global
  local cur = db[e.id]
  if cur and (cur.ts or 0) >= e.ts then return false end
  db[e.id] = e
  return true
end

---------------------------------------------------------------------------
-- Envio
---------------------------------------------------------------------------
local mid = 0
local queue, busy = {}, false
local function pump()
  local m = table.remove(queue, 1)
  if not m then busy = false; return end
  if m.bn then pcall(BNSendGameData, m.bn, G.PREFIX, m.text)
  else
    local ok, id = ns.try(GetChannelName, chanName())
    if ok and type(id) == "number" and id > 0 then pcall(C_ChatInfo.SendAddonMessage, G.PREFIX, m.text, "CHANNEL", id) end
  end
  C_Timer.After(m.bn and 0.2 or 1.1, pump)
end
local function enqueue(m)
  if #queue > 300 then return end
  queue[#queue + 1] = m
  if not busy then busy = true; C_Timer.After(0, pump) end
end

local function sendTo(bn, payload)
  mid = (mid % 9999) + 1
  local size = bn and 3000 or CHUNK
  local n = math.max(1, math.ceil(#payload / size))
  for i = 1, n do enqueue({ bn = bn, text = mid .. ":" .. i .. ":" .. n .. ":" .. payload:sub((i - 1) * size + 1, i * size) }) end
end

local function bnFriends()
  local out = {}
  for _, f in ipairs(ns.Comm and ns.Comm.friends and ns.Comm.friends() or {}) do out[#out + 1] = f.id end
  return out
end

-- Resumenes ajenos mas recientes (para reenviar)
local function recentOthers(n, except)
  local l = {}
  local my = G.myId()
  for id, e in pairs(ns.db.global) do
    if id ~= my and id ~= except and e.raw and ns.now() - (e.ts or 0) < MAX_AGE then l[#l + 1] = e end
  end
  table.sort(l, function(a, b) return a.ts > b.ts end)
  local out = {}
  for i = 1, math.min(n, #l) do out[i] = l[i] end
  return out
end

local lastPublish = 0
function G.publish(force)
  if not ns.ready or not ns.db then return end
  if not force and ns.now() - lastPublish < 120 then return end
  lastPublish = ns.now()
  local list = {}
  if G.enabled() then
    local e, raw = G.mySummary()
    if e then G.store(e); e.raw = raw; list[#list + 1] = raw end
  end
  -- canal: el mio y unos pocos de otros
  local ch = {}
  for _, r in ipairs(list) do ch[#ch + 1] = r end
  for _, e in ipairs(recentOthers(RELAY_N)) do ch[#ch + 1] = e.raw end
  for _, raw in ipairs(ch) do sendTo(nil, "S" .. raw) end
  -- amigos de Battle.net (puente entre facciones y reinos): varios por mensaje
  local friends = bnFriends()
  if #friends > 0 then
    local batch = {}
    for _, r in ipairs(list) do batch[#batch + 1] = r end
    for _, e in ipairs(recentOthers(BN_RELAY_N)) do batch[#batch + 1] = e.raw end
    if #batch > 0 then
      local payload = "B" .. table.concat(batch, "^")
      for _, id in ipairs(friends) do sendTo(id, payload) end
    end
  end
end

---------------------------------------------------------------------------
-- Recepcion
---------------------------------------------------------------------------
local buffers = {}
local function onMessage(key, text, fromBN)
  if type(text) ~= "string" or ns.isSecret(text) then return end
  local m, i, n, data = text:match("^(%d+):(%d+):(%d+):(.*)$")
  if not m then return end
  i, n = tonumber(i), tonumber(n)
  if not i or not n or n < 1 or n > 40 or i < 1 or i > n then return end
  local k = key .. ":" .. m
  local b = buffers[k]
  if not b then b = { parts = {}, got = 0, n = n, t = ns.now() }; buffers[k] = b end
  if b.n ~= n then return end
  if not b.parts[i] then b.parts[i] = data; b.got = b.got + 1 end
  if b.got < n then return end
  buffers[k] = nil
  for j = 1, n do if not b.parts[j] then return end end
  local body = table.concat(b.parts, "", 1, n)
  local kind = body:sub(1, 1)
  local items = kind == "B" and ns.split(body:sub(2), "^") or (kind == "S" and { body:sub(2) } or {})
  local fresh = {}
  for _, raw in ipairs(items) do
    local e = G.decode(raw)
    if e and G.store(e) then fresh[#fresh + 1] = e end
  end
  -- lo nuevo que llega de un amigo de Battle.net se pasa al canal de mi faccion
  if fromBN and #fresh > 0 then
    for _, e in ipairs(fresh) do sendTo(nil, "S" .. e.raw) end
  end
  if #fresh > 0 then ns.fire("GLOBAL") end
end

ns.on("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= G.PREFIX or channel ~= "CHANNEL" or ns.isSecret(sender) then return end
  if ns.charKey(sender) == ns.me.key then return end
  onMessage("ch" .. ns.S(sender), text, false)
end)
ns.on("BN_CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= G.PREFIX then return end
  onMessage("bn" .. tostring(sender), text, true)
end)

---------------------------------------------------------------------------
-- Lista para la pantalla: resumenes de los ultimos 30 dias de mi tipo de reino
---------------------------------------------------------------------------
function G.list()
  local out, now = {}, ns.now()
  local my = G.myId()
  for id, e in pairs(ns.db.global or {}) do
    if e.rt == (ns.me.rt or "pvp") and now - (e.ts or 0) < MAX_AGE then
      if id ~= my or G.enabled() then out[#out + 1] = e end
    end
  end
  return out
end

local function joinChannel()
  local name = chanName()
  local ok, id = ns.try(GetChannelName, name)
  if not (ok and type(id) == "number" and id > 0) then pcall(JoinTemporaryChannel or JoinChannelByName, name) end
  if ns.Comm and ns.Comm.hideChannel then ns.Comm.hideChannel(name) end
end
G.joinChannel = joinChannel

ns.listen("READY", function()
  ns.db.global = ns.db.global or {}
  -- limpieza de resumenes viejos
  for id, e in pairs(ns.db.global) do if ns.now() - (e.ts or 0) > MAX_AGE then ns.db.global[id] = nil end end
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, G.PREFIX) end
  C_Timer.After(12, function() joinChannel(); G.publish(true) end)
  C_Timer.NewTicker(PUBLISH_EVERY, function() G.publish(true) end)
  C_Timer.NewTicker(60, function()
    local now = ns.now()
    for k, b in pairs(buffers) do if now - b.t > 120 then buffers[k] = nil end end
  end)
end)
ns.listen("REALMTYPE", function() joinChannel() end)
ns.on("CHANNEL_UI_UPDATE", function() if ns.Comm and ns.Comm.hideChannel then ns.Comm.hideChannel(chanName()) end end)
-- al cambiar tus numeros se publica (como mucho cada 2 minutos)
ns.listen("V_CONFIRMED", function() G.publish(false) end)
end) -- ns.defer
