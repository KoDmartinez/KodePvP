-- KODE PvP - Sincronizacion
-- Mensajes ocultos (nada aparece en el chat) por tres vias:
--  * Battle.net (BNSendGameData): directo a cada amigo; cruza facciones y reinos.
--  * Canal oculto (KodePvPSync): difusion a todos los de tu faccion con el addon.
--  * Hermandad: difusion a tu hermandad.
-- Mensajes:
--  H|...  saludo: quien soy, que registros tengo (vector) y quien esta conectado
--  Q|...  peticion: "enviame los registros de X a partir de la secuencia N"
--  R|...  registros
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local C = {}
ns.Comm = C

-- El canal oculto es el de la comunidad (sin comunidad no se sincroniza nada)
local OLD_CHANNEL = "KodePvPSync" -- el de versiones anteriores (se abandona)
local function chanName() return ns.Community and ns.Community.channel() or nil end
local BN_CHUNK, BC_CHUNK = 3000, 230   -- bytes por mensaje (Battle.net / canal y hermandad)
local BN_GAP, BC_GAP = 0.15, 1.0       -- segundos entre mensajes (el juego limita la difusion)
local HELLO_EVERY = 60
local ONLINE_WINDOW = 180
local BATCH = 40

C.peers = {}   -- Battle.net: gameAccountID -> { tag, last, ver }
C.bpeers = {}  -- difusion: tag -> { last, via = "CH"/"GU", ver }

---------------------------------------------------------------------------
-- Colas de envio
---------------------------------------------------------------------------
local msgId = 0
local queues = {
  bn = { items = {}, busy = false, gap = BN_GAP },
  bc = { items = {}, busy = false, gap = BC_GAP },
}

local function channelId()
  local name = chanName()
  if not name then return nil end
  local ok, id = ns.try(GetChannelName, name)
  if ok and type(id) == "number" and id > 0 then return id end
  return nil
end
C.channelId = channelId

-- (1.0.2) prefix/chan: los de cuando se puso en la cola (al cambiar de comunidad, lo
-- pendiente, como el aviso de salida, sale todavia por la comunidad anterior)
local function rawSend(target, text, prefix, chan)
  prefix = prefix or ns.PREFIX
  if type(target) == "number" then
    return pcall(BNSendGameData, target, prefix, text)
  elseif target == "CH" then
    local id = chan or channelId()
    if not id then return false, T("sin canal") end
    return pcall(C_ChatInfo.SendAddonMessage, prefix, text, "CHANNEL", id)
  elseif target == "GU" then
    return pcall(C_ChatInfo.SendAddonMessage, prefix, text, "GUILD")
  end
end

local function pump(q)
  local m = table.remove(q.items, 1)
  if not m then q.busy = false; return end
  local ok, err = rawSend(m[1], m[2], m[4], m[5])
  if not ok then ns.dbg("ENVIO", "Error (" .. tostring(m[1]) .. "): " .. ns.S(err)) end
  C_Timer.After(q.gap, function() pump(q) end)
end

local function enqueue(q, target, text, key)
  if #q.items > 2000 then return end
  -- Mensajes que se sustituyen (mi posicion): si hay uno sin enviar, se cambia por el nuevo
  if key then
    for _, m in ipairs(q.items) do
      if m[3] == key and m[1] == target then m[2] = text; return end
    end
  end
  -- (0.17.5) las posiciones (con clave) pasan delante de la sincronizacion
  local item = { target, text, key, ns.PREFIX, target == "CH" and channelId() or nil }
  if key then table.insert(q.items, 1, item) else q.items[#q.items + 1] = item end
  if not q.busy then q.busy = true; C_Timer.After(0, function() pump(q) end) end
end

function C.send(target, payload, key)
  if not (ns.Community and ns.Community.id()) then return end -- modo personal: no se envia nada
  local bn = type(target) == "number"
  local q = bn and queues.bn or queues.bc
  local size = bn and BN_CHUNK or BC_CHUNK
  msgId = (msgId % 9999) + 1
  local n = math.max(1, math.ceil(#payload / size))
  for i = 1, n do
    enqueue(q, target, msgId .. ":" .. i .. ":" .. n .. ":" .. payload:sub((i - 1) * size + 1, i * size), n == 1 and key or nil)
  end
end

---------------------------------------------------------------------------
-- Vias disponibles
---------------------------------------------------------------------------
function C.friends()
  local list = {}
  local okN, n = ns.try(BNGetNumFriends)
  if not okN or type(n) ~= "number" then return list end
  for i = 1, n do
    local ok, acc = ns.try(C_BattleNet and C_BattleNet.GetFriendAccountInfo, i)
    if ok and acc and acc.gameAccountInfo then
      local g = acc.gameAccountInfo
      local sameGame = (WOW_PROJECT_ID == nil) or (g.wowProjectID == nil) or (g.wowProjectID == WOW_PROJECT_ID)
      if g.isOnline and g.clientProgram == BNET_CLIENT_WOW and g.gameAccountID and sameGame then
        list[#list + 1] = { id = g.gameAccountID, char = ns.S(g.characterName) }
      end
    end
  end
  return list
end

local function inGuild()
  local ok, g = ns.try(IsInGuild)
  return ok and g == true
end

-- Vias de difusion activas (canal unido, hermandad)
local function broadcastTargets()
  local t = {}
  if ns.db.settings.syncChannel ~= false and channelId() then t[#t + 1] = "CH" end
  if ns.db.settings.syncGuild ~= false and inGuild() then t[#t + 1] = "GU" end
  return t
end

function C.activePeers()
  local out, now = {}, ns.now()
  for id, p in pairs(C.peers) do
    if now - p.last <= ONLINE_WINDOW then out[#out + 1] = id end
  end
  return out
end

-- Numero de jugadores con el addon con los que hay contacto ahora
function C.activeCount()
  local seen, now = {}, ns.now()
  for _, p in pairs(C.peers) do if now - p.last <= ONLINE_WINDOW then seen[p.tag] = true end end
  for tag, p in pairs(C.bpeers) do if now - p.last <= ONLINE_WINDOW then seen[tag] = true end end
  local n = 0
  for tag in pairs(seen) do
    local pl = ns.db.players[tag]
    if pl and ns.knownRT(pl.rt) then n = n + 1 end -- solo los de mi tipo de reino
  end
  return n
end

local function viaHasPeers(via)
  local now = ns.now()
  for _, p in pairs(C.bpeers) do
    if p.via == via and now - p.last <= ONLINE_WINDOW then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- Canal oculto
---------------------------------------------------------------------------
local function hideChannel(name)
  name = name or chanName()
  if not name then return end
  for i = 1, (NUM_CHAT_WINDOWS or 10) do
    local f = _G["ChatFrame" .. i]
    if f then
      if ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, f, name)
      elseif f.RemoveChannel then pcall(f.RemoveChannel, f, name) end
    end
  end
end

C.hideChannel = hideChannel

function C.joinChannel()
  local name = chanName()
  if not name or ns.db.settings.syncChannel == false then return false end
  if channelId() then hideChannel(); return true end
  local fn = JoinTemporaryChannel or JoinChannelByName
  pcall(fn, name)
  local id = channelId()
  ns.dbg("CANAL", id and ("Unido al canal oculto (" .. id .. ")") or "No se pudo unir al canal oculto")
  if id then hideChannel() end
  return id ~= nil
end

function C.leaveChannel(name)
  name = name or chanName()
  if not name then return end
  local ok, id = ns.try(GetChannelName, name)
  if ok and type(id) == "number" and id > 0 then pcall(LeaveChannelByName, name) end
end

-- Cambio de comunidad: se olvidan los contactos, se cambia de canal y se saluda
local lastChannel
function C.reset()
  C.peers, C.bpeers = {}, {}
  C.leaveChannel(OLD_CHANNEL)
  -- (1.0.2) el canal anterior se deja unos segundos despues, para que salga lo pendiente
  local old = lastChannel
  if old and old ~= chanName() then
    if C_Timer and C_Timer.After then
      C_Timer.After(8, function() if old ~= chanName() then C.leaveChannel(old) end end)
    else
      C.leaveChannel(old)
    end
  end
  lastChannel = chanName()
  if not ns.ready then return end
  if chanName() then
    C.joinChannel()
    C.helloAll()
  end
  ns.fire("PRESENCE")
end

ns.on("CHANNEL_UI_UPDATE", function() if channelId() then hideChannel() end end)

---------------------------------------------------------------------------
-- Presencia (incluye estadisticas declaradas)
---------------------------------------------------------------------------
local function updateSelfPresence()
  local me = ns.me
  if not me.tag then return end
  local k, d, b
  if ns.Personal then k, d, b = ns.Personal.declared() end
  ns.db.players[me.tag] = {
    char = me.char, class = me.class, lvl = me.lvl, fac = me.fac,
    zone = ns.inInstance() and T("(instancia)") or me.zone, seen = ns.now(), ver = ns.VERSION,
    k = k, d = d, b = b, rt = me.rt,
  }
end

function C.isOnline(tag)
  local p = ns.db.players[tag]
  return p and (ns.now() - (p.seen or 0) <= ONLINE_WINDOW) or false
end

local function presenceString()
  local t, now = {}, ns.now()
  for tag, p in pairs(ns.db.players) do
    if now - (p.seen or 0) <= 600 then
      t[#t + 1] = table.concat({ ns.clean(tag), ns.clean(p.char), ns.clean(p.class), ns.S(p.lvl),
        ns.clean(p.fac), ns.clean(p.zone), ns.S(p.seen), ns.S(p.k), ns.S(p.d), ns.S(p.b), ns.S(p.rt) }, ";")
    end
  end
  return table.concat(t, ",")
end

local function mergePresence(s)
  if not s or s == "" then return end
  for _, entry in ipairs(ns.split(s, ",")) do
    local f = ns.split(entry, ";")
    local tag, seen = f[1], tonumber(f[7])
    if tag and tag:find("#") and seen and seen <= ns.now() + 60 and tag ~= ns.me.tag then
      local cur = ns.db.players[tag]
      if not cur or (cur.seen or 0) < seen then
        ns.db.players[tag] = { char = f[2], class = f[3], lvl = tonumber(f[4]), fac = f[5], zone = f[6], seen = seen,
          k = tonumber(f[8]), d = tonumber(f[9]), b = tonumber(f[10]), ver = cur and cur.ver,
          rt = (f[11] == "pve" or f[11] == "pvp") and f[11] or nil }
      end
    end
  end
end

---------------------------------------------------------------------------
-- Saludo
---------------------------------------------------------------------------
local function helloPayload(reply)
  updateSelfPresence()
  return table.concat({ "H", reply and "1" or "0", ns.PROTO, ns.clean(ns.me.tag), ns.VERSION,
    ns.Ledger.vvString(), presenceString() }, "|")
end

function C.hello(target, reply)
  C.send(target, helloPayload(reply))
end

function C.helloAll()
  if not ns.ready or not (ns.Community and ns.Community.id()) then return end
  for _, f in ipairs(C.friends()) do C.hello(f.id, false) end
  for _, via in ipairs(broadcastTargets()) do C.hello(via, true) end
end

---------------------------------------------------------------------------
-- Envio de registros
---------------------------------------------------------------------------
local function sendRecords(target, recs)
  local i = 1
  while i <= #recs do
    local batch = {}
    for j = i, math.min(i + BATCH - 1, #recs) do batch[#batch + 1] = ns.Ledger.encode(recs[j]) end
    C.send(target, T("R|") .. table.concat(batch, "^"))
    i = i + BATCH
  end
end

-- Envia registros nuevos por todas las vias, salvo por donde llegaron
function C.push(recs, except)
  if not ns.ready or #recs == 0 or not (ns.Community and ns.Community.id()) then return end
  for _, id in ipairs(C.activePeers()) do
    if id ~= except then sendRecords(id, recs) end
  end
  for _, via in ipairs(broadcastTargets()) do
    if via ~= except and viaHasPeers(via) then sendRecords(via, recs) end
  end
end

-- Mensajes efimeros (posicion, avistamientos) SOLO para tu faccion:
-- canal oculto (o hermandad si no hay canal) y amigos de Battle.net de tu faccion.
function C.factionCast(payload, key)
  if not ns.ready then return end
  local targets = broadcastTargets()
  if #targets > 0 then C.send(targets[1], payload, key) end
  for _, id in ipairs(C.activePeers()) do
    local p = C.peers[id]
    local pl = p and ns.db.players[p.tag]
    if pl and pl.fac == ns.me.fac then C.send(id, payload, key) end
  end
end

-- Mensajes efimeros para TODOS: tu faccion (canal/hermandad) y todos tus amigos
-- de Battle.net, de cualquier faccion
function C.allCast(payload, key)
  if not ns.ready then return end
  local targets = broadcastTargets()
  if #targets > 0 then C.send(targets[1], payload, key) end
  for _, id in ipairs(C.activePeers()) do C.send(id, payload, key) end
end

---------------------------------------------------------------------------
-- Recepcion
---------------------------------------------------------------------------
local handlers = {}

-- Efimeros (posicion y avistamientos): no se guardan en el historial.
-- Si se comparten con todos, cada addon reenvia una vez lo que le llega de la
-- otra faccion a la suya (y al reves), para que llegue aunque no seais amigos.
local seenEph = {}
local function ephemeral(kind, via, f, key, senderFac, toAll)
  if seenEph[key] then return false end
  seenEph[key] = ns.now()
  if toAll and senderFac and senderFac ~= "" then
    local payload = kind .. "|" .. table.concat(f, "|")
    if type(via) == "number" and senderFac ~= ns.me.fac then
      local targets = broadcastTargets()
      if #targets > 0 then C.send(targets[1], payload) end      -- de un amigo enemigo a mi faccion
    elseif type(via) ~= "number" and senderFac == ns.me.fac then
      for _, id in ipairs(C.activePeers()) do                    -- de mi faccion a mis amigos enemigos
        local p = C.peers[id]
        local pl = p and ns.db.players[p.tag]
        if pl and pl.fac and pl.fac ~= ns.me.fac then C.send(id, payload) end
      end
    end
  end
  return true
end

handlers.P = function(via, f)
  -- P|tag|char|class|lvl|map|x|y|zone|ts|fac|rt
  if ephemeral("P", via, f, "P" .. ns.S(f[1]) .. ns.S(f[9]), f[10], ns.cfg("posAll") == 1) then
    ns.fire("RADAR_POS", f, via)
  end
end
handlers.S = function(via, f)
  -- S|tag|nombre|enemigo|clase|nivel|map|x|y|zona|ts|fac|rt
  if ephemeral("S", via, f, "S" .. ns.S(f[1]) .. ns.S(f[3]) .. ns.S(f[10]), f[11], ns.cfg("sightAll") == 1) then
    ns.fire("RADAR_SEEN", f, via)
  end
end

local function noteVersion(tag, ver)
  if ver and ns.cmpVersion(ver, ns.VERSION) > 0 then
    if not ns.newestVersion or ns.cmpVersion(ver, ns.newestVersion) > 0 then
      ns.newestVersion = ver
      ns.notify("version", T("|cffff4040Hay una versión más nueva de KODE PvP (") .. ver .. T(", la tiene ") .. ns.short(tag) .. T("). Actualiza para que tus puntos coincidan con los de los demás.|r"))
      ns.fire("PRESENCE")
    end
  end
end

-- via: id de Battle.net (numero) o "CH"/"GU"
handlers.H = function(via, f)
  local reply, proto, tag, ver = f[1], tonumber(f[2]), f[3], f[4]
  if not tag or not tag:find("#") or tag == ns.me.tag then return end
  noteVersion(tag, ver)
  if proto ~= ns.PROTO then return end -- otra version del protocolo (datos reiniciados): no se mezcla
  local isNew
  if type(via) == "number" then
    isNew = not C.peers[via]
    C.peers[via] = { tag = tag, last = ns.now(), ver = ver }
  else
    isNew = not C.bpeers[tag]
    C.bpeers[tag] = { last = ns.now(), via = via, ver = ver }
  end
  mergePresence(f[6])
  if ns.db.players[tag] then ns.db.players[tag].seen = ns.now(); ns.db.players[tag].ver = ver end
  if isNew then ns.dbg("SYNC", "Conectado con " .. tag .. " (v" .. ns.S(ver) .. ") por " .. tostring(via)) end

  local theirs = ns.Ledger.parseVV(f[5])
  local me = ns.me.tag
  if theirs[me] and theirs[me] > (ns.db.myseq[me] or 0) then ns.db.myseq[me] = theirs[me] end
  local want = {}
  for a, v in pairs(theirs) do
    local mine = ns.db.vv[a] or 0
    if v > mine then want[#want + 1] = ns.clean(a) .. "=" .. mine end
  end
  if #want > 0 then
    if type(via) == "number" then
      C.send(via, T("Q|") .. table.concat(want, ","))
    else
      C.send(via, T("Q|") .. table.concat(want, ",") .. "|" .. ns.clean(tag)) -- peticion dirigida
    end
  end
  if type(via) == "number" and reply ~= "1" then C.hello(via, true) end
  ns.fire("PRESENCE")
end

handlers.Q = function(via, f)
  -- Por difusion, la peticion lleva el destinatario: solo responde el
  if type(via) ~= "number" and f[2] ~= ns.me.tag then return end
  local recs = {}
  for _, pair in ipairs(ns.split(f[1] or "", ",")) do
    local a, from = pair:match("^(.+)=(%d+)$")
    if a then
      for _, r in ipairs(ns.Ledger.range(a, tonumber(from))) do recs[#recs + 1] = r end
    end
  end
  if #recs > 0 then
    -- lo mas reciente primero: lo que mas interesa llega antes
    table.sort(recs, function(a, b) if a.ts ~= b.ts then return a.ts > b.ts end return a.id < b.id end)
    ns.dbg("SYNC", "Envio " .. #recs .. " registros por " .. tostring(via))
    sendRecords(via, recs)
  end
end

handlers.R = function(via, f)
  local body = table.concat(f, "|")
  local new = {}
  for _, s in ipairs(ns.split(body, "^")) do
    local r = ns.Ledger.decode(s)
    if r and ns.Ledger.add(r) then new[#new + 1] = r end
  end
  if #new > 0 then
    ns.dbg("SYNC", "Recibidos " .. #new .. " registros nuevos por " .. tostring(via))
    if type(via) == "number" and C.peers[via] then C.peers[via].last = ns.now() end
    ns.fire("RECORDS_ADDED", new, via)
    C.push(new, via) -- reenvio por las demas vias
  end
end

local buffers = {}

local MAX_PARTS = 400       -- trozos maximos de un mensaje (~90 KB por canal)
local MAX_OPEN = 30         -- mensajes a medias por remitente
local openBy = {}
local function receive(via, senderKey, text)
  if not ns.ready or ns.isSecret(text) or type(text) ~= "string" then return end
  if not (ns.Community and ns.Community.id()) then return end -- modo personal: no se sincroniza
  local mid, i, n, data = text:match("^(%d+):(%d+):(%d+):(.*)$")
  if not mid then return end
  i, n = tonumber(i), tonumber(n)
  -- trozos imposibles: se descartan (si no, el mensaje quedaria con huecos)
  if not i or not n or n < 1 or n > MAX_PARTS or i < 1 or i > n then return end
  local sk = tostring(senderKey)
  local key = sk .. ":" .. mid
  local b = buffers[key]
  if not b then
    if (openBy[sk] or 0) >= MAX_OPEN then return end
    openBy[sk] = (openBy[sk] or 0) + 1
    b = { parts = {}, got = 0, t = ns.now(), n = n, sk = sk }; buffers[key] = b
  end
  if b.n ~= n then return end -- un mismo mensaje no puede cambiar de tamano
  if not b.parts[i] then b.parts[i] = data; b.got = b.got + 1 end
  if b.got < n then return end
  buffers[key] = nil
  openBy[sk] = math.max(0, (openBy[sk] or 1) - 1)
  for k = 1, n do if not b.parts[k] then return end end
  local f = ns.split(table.concat(b.parts, "", 1, n), "|")
  local kind = table.remove(f, 1)
  local h = handlers[kind]
  if h then
    local ok, err = pcall(h, via, f)
    if not ok then ns.dbg("ERROR", "Mensaje " .. ns.S(kind) .. ": " .. ns.S(err)) end
  end
end

ns.on("BN_CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= ns.PREFIX then return end
  receive(sender, "bn" .. tostring(sender), text)
end)

ns.on("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= ns.PREFIX or ns.isSecret(sender) then return end
  if ns.charKey(sender) == ns.me.key then return end -- mi propio mensaje
  local via = channel == "GUILD" and "GU" or (channel == "CHANNEL" and "CH") or nil
  if not via then return end
  receive(via, via .. ns.S(sender), text)
end)

C_Timer.NewTicker(60, function()
  local now = ns.now()
  for k, b in pairs(buffers) do
    if now - b.t > 120 then buffers[k] = nil; openBy[b.sk] = math.max(0, (openBy[b.sk] or 1) - 1) end
  end
  for k, t in pairs(seenEph) do if now - t > 300 then seenEph[k] = nil end end
end)

---------------------------------------------------------------------------
-- Arranque
---------------------------------------------------------------------------
ns.listen("READY", function()
  ns.try(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix, ns.PREFIX)
  updateSelfPresence()
  C_Timer.After(8, function()
    C.leaveChannel(OLD_CHANNEL)
    lastChannel = chanName()
    C.joinChannel()
    C.helloAll()
  end)
  C_Timer.NewTicker(HELLO_EVERY, C.helloAll)
  C_Timer.NewTicker(30, function() updateSelfPresence(); ns.fire("PRESENCE") end)
end)
end) -- ns.defer
