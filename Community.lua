-- KODE PvP - Comunidades
-- Solo compartes datos con los jugadores de tu comunidad. Se entra con un codigo
-- (KODE-XXXX-XXXX) que es tambien la "llave" de las comunicaciones: el prefijo de
-- los mensajes y el canal oculto salen de el, asi que quien no lo tiene ni siquiera
-- recibe los mensajes. Sin comunidad, el addon funciona en modo personal.
--
-- Todo lo de la comunidad son acciones "A" del registro con cm = id:
--   cmcreate (value = nombre)   el autor es el dueno
--   cmjoin / cmleave            entrar / salir (el propio jugador)
--   cmapprove / cmkick target   aceptar / expulsar (dueno o administradores)
--   cmadmin target value 1/0    nombrar o quitar administrador (solo el dueno)
--   cmset target=clave value    ajustes (solo el dueno): share, approval, name
--
-- Seguridad (0.17): el codigo sale de la llave publica del dueno (kind) y de una
-- sal (note) del registro cmcreate, asi que nadie mas puede ser el dueno de ese
-- codigo. Cada jugador publica su llave en cmjoin (kind); al nombrar administrador,
-- el dueno copia la llave del elegido en cmadmin (kind). Las acciones del dueno y
-- de los administradores solo cuentan si van firmadas con su llave (Crypto.lua).
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local Cm = {}
ns.Community = Cm

Cm.MAX_ADMINS = 3
-- Lo que pueden hacer los administradores (el dueno puede todo)
Cm.ADMIN_ACTIONS = {
  cpoint = true, cpdel = true, cpmove = true, mission = true, mdel = true,
  verdict = true, void = true, unvoid = true, cmapprove = true, cmkick = true,
}
Cm.ROLE_NAME = { owner = T("Dueño"), admin = T("Administrador"), member = T("Miembro"), pending = T("Pendiente") }

local ALPH = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" -- sin 0/O ni 1/I para no confundir

-- (1.0.2) Comunidades publicas: una por tipo de reino, abiertas a todos, sin dueno
-- (reglas por defecto; nadie puede cambiar puntos, expulsar ni administrar).
-- Sus ids llevan "I", que no existe en ALPH: ningun codigo privado puede coincidir.
Cm.PUBLIC = { pvp = "PUBLICPV", pve = "PUBLICPE" }
function Cm.isPublic(id)
  id = id or Cm.id()
  return id == Cm.PUBLIC.pvp or id == Cm.PUBLIC.pve
end
function Cm.publicId(rt) return Cm.PUBLIC[(rt or (ns.me and ns.me.rt)) == "pve" and "pve" or "pvp"] end

function Cm.id()
  local c = ns.db and ns.db.community
  return c and c.id or nil
end

function Cm.format(id)
  if not id then return "" end
  if Cm.isPublic(id) then return id == Cm.PUBLIC.pve and T("KODE-PUBLICA-PVE") or T("KODE-PUBLICA-PVP") end
  return T("KODE-") .. id:sub(1, 4) .. "-" .. id:sub(5, 8)
end

function Cm.parse(code)
  local s = tostring(code or ""):upper():gsub(T("[^A-Z0-9]"), "")
  if s == "KODEPUBLICAPVP" or s == "PUBLICPV" then return Cm.PUBLIC.pvp end
  if s == "KODEPUBLICAPVE" or s == "PUBLICPE" then return Cm.PUBLIC.pve end
  if #s == 12 and s:sub(1, 4) == "KODE" then s = s:sub(5) end
  if #s ~= 8 then return nil end
  for i = 1, 8 do if not ALPH:find(s:sub(i, i), 1, true) then return nil end end
  return s
end

-- Codigo de la comunidad a partir de la llave publica del dueno y una sal:
-- 40 bits de la huella SHA-256 en 8 caracteres
function Cm.codeFrom(nHex, salt)
  if not ns.Crypto or not nHex or not salt then return nil end
  local h = ns.Crypto.fingerprint(nHex, salt)
  -- 5 caracteres hex = 20 bits = 4 letras (el juego no lee numeros de mas de 32 bits)
  local t = {}
  for part = 0, 1 do
    local v = tonumber(h:sub(part * 5 + 1, part * 5 + 5), 16)
    for i = 4, 1, -1 do local k = v % 32; t[part * 4 + i] = ALPH:sub(k + 1, k + 1); v = (v - k) / 32 end
  end
  return table.concat(t)
end

-- Prefijo de los mensajes y canal oculto de la comunidad actual
-- ("KP2"/"KodePvP2": protocolo 2, separado de las versiones 0.16 y anteriores)
function Cm.prefix()
  local id = Cm.id()
  return id and ("KP3" .. id) or "KODEPVP3"
end
function Cm.channel()
  local id = Cm.id()
  return id and (T("KodePvP3") .. id) or nil
end

-- Aplica la comunidad actual: prefijo, canal y recalculo
function Cm.apply()
  ns.PREFIX = Cm.prefix()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, ns.PREFIX) end
  if ns.Comm and ns.Comm.reset then ns.Comm.reset() end
  if ns.Rules and ns.Rules.schedule then ns.Rules.schedule() end
  ns.fire("COMMUNITY")
end

function Cm.create(name)
  name = ns.clean(name or ""):gsub("/", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return false, T("Ponle un nombre a la comunidad.") end
  if Cm.isPublic() then Cm.leave() end -- (1.0.2) de la publica se sale sola
  if Cm.id() then return false, T("Ya estás en una comunidad. Sal de ella primero.") end
  local key = ns.Crypto and ns.Crypto.ensure(true)
  if not key then return false, T("No se pudo generar tu llave de seguridad. Inténtalo de nuevo.") end
  local salt = ns.Crypto.randomHex(12)
  ns.db.community = { id = Cm.codeFrom(key.n, salt), joined = ns.now() }
  Cm.apply()
  ns.Ledger.create("A", { action = "cmcreate", value = name:sub(1, 30), kind = key.n, note = salt })
  ns.Ledger.create("A", { action = "cmjoin", kind = key.n })
  return true
end

function Cm.join(code)
  local id = Cm.parse(code)
  if not id then return false, T("Ese código no es válido. Tiene que ser como KODE-7F3K-92QD.") end
  if id == Cm.id() then return false, T("Ya estás en esa comunidad.") end
  if Cm.isPublic() then Cm.leave() end -- (1.0.2) de la publica se sale sola
  if Cm.id() then return false, T("Ya estás en una comunidad. Sal de ella primero.") end
  local key = ns.Crypto and ns.Crypto.ensure(true)
  if not key then return false, T("No se pudo generar tu llave de seguridad. Inténtalo de nuevo.") end
  ns.db.community = { id = id, joined = ns.now() }
  Cm.apply()
  ns.Ledger.create("A", { action = "cmjoin", kind = key.n })
  return true
end

-- (1.0.2) Unirse a la comunidad publica de tu tipo de reino
function Cm.joinPublic()
  return Cm.join(Cm.publicId())
end

function Cm.leave()
  if not Cm.id() then return false end
  ns.Ledger.create("A", { action = "cmleave" })
  if ns.Comm and ns.Comm.push then ns.Comm.helloAll() end
  ns.db.community = nil
  Cm.apply()
  return true
end

function Cm.act(action, target, value)
  if not Cm.id() then return end
  local kind
  if action == "cmadmin" and value == "1" then
    -- se copia la llave del elegido (la de su cmjoin); si hay dos distintas, no se arriesga
    local st = ns.results and ns.results.community
    kind = st and st.joinKeys and st.joinKeys[target]
    if not kind then
      ns.out(T("|cffff4040No se puede nombrar administrador a ") .. ns.short(target) .. T(": aún no ha llegado su llave de seguridad. Prueba cuando esté conectado.|r"))
      return
    end
    if st.keyChanged and st.keyChanged[target] then
      ns.out(T("|cffffd700Aviso: la llave de seguridad de ") .. ns.short(target) .. T(" ha cambiado alguna vez (reinstalación u otro PC). Si no te lo esperabas, confírmalo con él.|r"))
    end
  end
  ns.Ledger.create("A", { action = action, target = target, value = value, kind = kind })
end

---------------------------------------------------------------------------
-- Firmas: ¿esta accion la ha firmado de verdad su autor, con la llave de su rol?
---------------------------------------------------------------------------
function Cm.keyOf(tag, st)
  if not st or not tag then return nil end
  if tag == st.owner then return st.ownerKey end
  return st.adminKeys and st.adminKeys[tag] or nil
end

-- (las firmas ya comprobadas se recuerdan entre sesiones: los registros no cambian nunca)
function Cm.signed(r, key)
  if not ns.Crypto or not key or not r.sig or not r.id then return false end
  local mark = r.sig:sub(1, 24) .. key:sub(1, 24)
  local done = ns.db.sigok
  if done and done[r.id] == mark then return true end
  local text = ns.Ledger.signedText(r)
  local ok = text ~= nil and ns.Crypto.verify(text, r.sig, key)
  if ok then ns.db.sigok = done or {}; ns.db.sigok[r.id] = mark end
  return ok
end

-- Accion de administrador (no "cm") valida: permitida para su rol y firmada
function Cm.verified(r, by, st)
  return Cm.signed(r, Cm.keyOf(by, st))
end

---------------------------------------------------------------------------
-- Estado de la comunidad (lo calcula Rules a partir del registro)
---------------------------------------------------------------------------
local function isCm(a) return type(a) == "string" and a:sub(1, 2) == "cm" end

function Cm.compute(recs, cid)
  local st = { id = cid, members = {}, pending = {}, admins = {}, kicked = {},
    settings = { share = "all", approval = "0" }, adminKeys = {}, joinKeys = {} }
  if not cid then return st end
  if Cm.isPublic(cid) then
    st.public = true
    st.name = cid == Cm.PUBLIC.pve and T("Comunidad pública PvE") or T("Comunidad pública PvP")
  end
  local list = {}
  for id, r in pairs(recs) do
    if r.t == "A" and r.cm == cid and isCm(r.action) then list[#list + 1] = { r = r, by = ns.authorOf(id) } end
  end
  table.sort(list, function(a, b) if a.r.ts ~= b.r.ts then return a.r.ts < b.r.ts end return a.r.id < b.r.id end)
  local function nAdmins() local n = 0 for _ in pairs(st.admins) do n = n + 1 end return n end
  local function can(by, action, r)
    local ok = by == st.owner or (st.admins[by] and Cm.ADMIN_ACTIONS[action]) or false
    return ok and Cm.signed(r, Cm.keyOf(by, st))
  end
  local function isKey(k) return type(k) == "string" and #k >= 120 and #k <= 140 and k:match("^[0-9a-f]+$") ~= nil end
  for _, e in ipairs(list) do
    local r, by, a = e.r, e.by, e.r.action
    if st.public then
      -- publica: solo entrar y salir; sin dueno, administradores ni ajustes
      if a == "cmjoin" then
        if isKey(r.kind) then st.joinKeys[by] = r.kind end
        st.members[by] = st.members[by] or r.ts
      elseif a == "cmleave" then
        st.members[by] = nil
      end
    elseif a == "cmcreate" then
      -- solo vale el del dueno de verdad: el codigo sale de su llave y la firma cuadra
      if not st.owner and isKey(r.kind) and Cm.codeFrom(r.kind, r.note) == cid and Cm.signed(r, r.kind) then
        st.owner, st.name, st.created, st.ownerKey = by, r.value or T("Comunidad"), r.ts, r.kind
        st.members[by] = r.ts
      end
    elseif a == "cmjoin" then
      if isKey(r.kind) then -- la ultima llave publicada (si cambia, se avisa al nombrarle admin)
        local prev = st.joinKeys[by]
        if prev and prev ~= r.kind then st.keyChanged = st.keyChanged or {}; st.keyChanged[by] = true end
        st.joinKeys[by] = r.kind
      end
      if not st.members[by] then
        if st.kicked[by] or st.settings.approval == "1" then st.pending[by] = r.ts
        else st.members[by] = r.ts end
      end
    elseif a == "cmleave" and (not (by == st.owner or st.admins[by]) or Cm.signed(r, Cm.keyOf(by, st))) then
      -- (el dueno y los administradores solo salen con su firma: nadie puede echarles)
      local wasOwner = by == st.owner
      st.members[by], st.pending[by], st.admins[by], st.adminKeys[by] = nil, nil, nil, nil
      if wasOwner then -- la comunidad pasa al primer administrador o al miembro mas antiguo
        local best
        for t in pairs(st.admins) do if not best or t < best then best = t end end
        if not best then
          local bt
          for t, ts in pairs(st.members) do if not bt or ts < bt or (ts == bt and t < best) then best, bt = t, ts end end
        end
        st.owner = best
        st.ownerKey = best and (st.adminKeys[best] or st.joinKeys[best]) or nil
        if best then st.admins[best], st.adminKeys[best] = nil, nil end
      end
    elseif a == "cmapprove" and r.target then
      if can(by, a, r) and st.pending[r.target] then
        st.members[r.target], st.pending[r.target], st.kicked[r.target] = r.ts, nil, nil
      end
    elseif a == "cmkick" and r.target then
      local t = r.target
      if can(by, a, r) and t ~= st.owner and (not st.admins[t] or by == st.owner) then
        st.members[t], st.pending[t], st.admins[t], st.adminKeys[t] = nil, nil, nil, nil
        st.kicked[t] = true
      end
    elseif a == "cmadmin" and r.target then
      if by == st.owner and r.target ~= st.owner and Cm.signed(r, st.ownerKey) then
        if r.value == "1" then
          if st.members[r.target] and isKey(r.kind) and (st.admins[r.target] or nAdmins() < Cm.MAX_ADMINS) then
            st.admins[r.target], st.adminKeys[r.target] = true, r.kind
          end
        else
          st.admins[r.target], st.adminKeys[r.target] = nil, nil
        end
      end
    elseif a == "cmset" and r.target then
      if by == st.owner and Cm.signed(r, st.ownerKey) then
        if r.target == "name" and r.value and r.value ~= "" then st.name = r.value
        elseif r.target == "share" and (r.value == "all" or r.value == "admins") then st.settings.share = r.value
        elseif r.target == "approval" and (r.value == "0" or r.value == "1") then st.settings.approval = r.value end
      end
    end
  end
  return st
end

-- Rol de un jugador en la comunidad actual
function Cm.roleOf(tag, st)
  st = st or (ns.results and ns.results.community)
  if not st or not tag then return nil end
  if tag == st.owner then return "owner" end
  if st.admins[tag] then return "admin" end
  if st.members[tag] then return "member" end
  if st.pending[tag] then return "pending" end
  return nil
end

function Cm.isMember(tag)
  if tag == ns.me.tag then return true end
  if not Cm.id() then return false end
  local st = ns.results and ns.results.community
  return st and st.members[tag] ~= nil or false
end

-- ¿Puede este jugador hacer esta accion de administrador?
function Cm.can(tag, action, st)
  st = st or (ns.results and ns.results.community)
  if not st or not tag then return false end
  if tag == st.owner then return true end
  return st.admins[tag] and Cm.ADMIN_ACTIONS[action] or false
end

function Cm.canSeeCode(st)
  st = st or (ns.results and ns.results.community)
  if Cm.isPublic() then return true end
  local role = Cm.roleOf(ns.me.tag, st)
  if role == "owner" or role == "admin" then return true end
  return role == "member" and st.settings.share == "all"
end

---------------------------------------------------------------------------
-- Invitaciones (0.17.2): a amigos de Battle.net, al grupo, a la hermandad o por
-- nombre. Si el otro tiene KODE PvP le sale una ventana "¿Unirte?"; si no
-- contesta, se ofrece mandarle el codigo por susurro.
--   INV|codigo|nombre de la comunidad|quien invita   ACK|ok/busy/same
---------------------------------------------------------------------------
Cm.INV_PREFIX = "KPVINV"
Cm.invites = {} -- clave -> { c = candidato, t = cuando, state = "sent"/"ok"/"busy"/"same"/"noaddon" }
local lastInviteFrom = {}

local function sendInv(c, text)
  if c.gid then return pcall(BNSendGameData, c.gid, Cm.INV_PREFIX, text) end
  if c.char and C_ChatInfo and C_ChatInfo.SendAddonMessage then
    return pcall(C_ChatInfo.SendAddonMessage, Cm.INV_PREFIX, text, "WHISPER", c.char)
  end
  return false
end

-- Jugadores a los que se puede invitar (sin los que ya son de la comunidad)
function Cm.candidates()
  local out, seen = {}, {}
  local st = ns.results and ns.results.community or {}
  local function isMember(tag, char)
    if tag and (st.members and st.members[tag]) then return true end
    if char then
      local k = ns.charKey(char)
      for t in pairs(st.members or {}) do
        local p = ns.db.players[t]
        if p and p.char and ns.charKey(p.char) == k then return true end
      end
      if k == ns.me.key then return true end
    end
    return false
  end
  -- Amigos de Battle.net conectados al juego
  local okN, n = ns.try(BNGetNumFriends)
  if okN and type(n) == "number" then
    for i = 1, n do
      local ok, acc = ns.try(C_BattleNet and C_BattleNet.GetFriendAccountInfo, i)
      local g = ok and acc and acc.gameAccountInfo
      if g and g.isOnline and g.clientProgram == BNET_CLIENT_WOW and g.gameAccountID
        and (WOW_PROJECT_ID == nil or g.wowProjectID == nil or g.wowProjectID == WOW_PROJECT_ID) then
        local tag = ns.S(acc.battleTag)
        local char = ns.S(g.characterName)
        if tag ~= "" and not isMember(tag) then
          local key = T("bn:") .. tag
          seen[key] = true
          if char ~= "" then seen["ch:" .. (ns.charKey(char) or "")] = true end
          out[#out + 1] = { key = key, kind = "bn", gid = g.gameAccountID, bnet = acc.bnetAccountID, tag = tag,
            label = (char ~= "" and ns.fullName(char) or ns.short(tag)), sub = ns.short(tag), origin = T("Amigo de Battle.net") }
        end
      end
    end
  end
  local function addChar(full, origin)
    full = ns.S(full)
    if full == "" then return end
    local key = T("ch:") .. (ns.charKey(full) or full)
    if seen[key] or isMember(nil, full) then return end
    seen[key] = true
    out[#out + 1] = { key = key, kind = "char", char = full, label = ns.fullName(full), origin = origin }
  end
  -- Grupo o banda
  local okG, ng = ns.try(GetNumGroupMembers)
  if okG and type(ng) == "number" and ng > 0 then
    local raid = ns.isTrue((select(2, ns.try(IsInRaid))))
    for i = 1, ng do
      local unit = raid and ("raid" .. i) or ("party" .. i)
      local okU, name, realm = ns.try(UnitName, unit)
      if okU and name and not ns.isSecret(name) then
        realm = ns.S(realm)
        addChar(realm ~= "" and (name .. "-" .. realm) or name, T("Grupo"))
      end
    end
  end
  -- Hermandad (conectados, hasta 40)
  if ns.isTrue((select(2, ns.try(IsInGuild)))) then
    local okM, nm = ns.try(GetNumGuildMembers)
    local count = 0
    for i = 1, (okM and type(nm) == "number" and nm or 0) do
      local okR, name, _, _, _, _, _, _, _, online = ns.try(GetGuildRosterInfo, i)
      if okR and name and online and count < 40 then count = count + 1; addChar(name, T("Hermandad")) end
    end
  end
  for _, c in ipairs(out) do c.inv = Cm.invites[c.key] end
  return out
end

-- Candidato a partir de un nombre escrito (o de tu objetivo)
function Cm.candidateByName(name)
  name = ns.S(name):gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return nil end
  for _, c in ipairs(Cm.candidates()) do
    if c.kind == "char" and (ns.charKey(c.char) == ns.charKey(name) or c.label:lower() == name:lower()) then return c end
    if c.kind == "bn" and (c.label:lower() == name:lower() or c.sub:lower() == name:lower()) then return c end
  end
  return { key = T("ch:") .. (ns.charKey(name) or name), kind = "char", char = name, label = ns.fullName(name), origin = T("Por nombre") }
end

function Cm.invite(c)
  local cid = Cm.id()
  if not cid or not c then return false, T("No estás en una comunidad.") end
  if not Cm.canSeeCode() then return false, T("Solo los administradores pueden invitar en esta comunidad.") end
  local st = ns.results and ns.results.community or {}
  local text = table.concat({ "INV", Cm.format(cid), ns.clean(st.name or T("Comunidad")):sub(1, 30),
    ns.clean(c.gid and ns.me.tag or ns.charName(ns.me.char)) }, "|")
  if not sendInv(c, text) then return false, T("No se pudo enviar la invitación.") end
  local inv = { c = c, t = ns.now(), state = "sent" }
  -- para reconocer su respuesta: por Battle.net (su cuenta) o por susurro (su personaje)
  local gid, ck = c.gid, c.char and ns.charKey(c.char)
  inv.match = function(from)
    if gid then return from == "bn" .. tostring(gid) end
    if not ck or not from then return false end
    return from == ck or from:match("^([^%-]+)") == ck:match("^([^%-]+)")
  end
  Cm.invites[c.key] = inv
  ns.fire("INVITES")
  C_Timer.After(8, function()
    if inv.state == "sent" then
      inv.state = "noaddon"
      ns.fire("INVITES")
      if StaticPopup_Show then StaticPopup_Show("KODEPVP_INVITE_WHISPER", c.label, nil, c) end
    end
  end)
  return true
end

-- Texto para quien no tiene el addon
function Cm.whisperText()
  local st = ns.results and ns.results.community or {}
  return string.format(T("Te invito a mi comunidad de KODE PvP «%s». Instala el addon KodePvP y en Comunidad > Unirme pon el código %s"),
    ns.clean(st.name or T("Comunidad")), Cm.format(Cm.id()))
end

function Cm.whisper(c)
  local text = Cm.whisperText()
  local ok
  if c.bnet and BNSendWhisper then ok = pcall(BNSendWhisper, c.bnet, text)
  elseif c.char then
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    ok = send and pcall(send, text, "WHISPER", nil, c.char)
  end
  if ok then ns.out(T("Código enviado por susurro a ") .. c.label .. ".") end
  return ok
end

local function onInvite(text, reply, fromLabel)
  local f = ns.split(text, "|")
  if f[1] == "INV" then
    local code, name, from = Cm.parse(f[2]), ns.S(f[3]), ns.S(f[4])
    if not code then return end
    from = (from ~= "" and ns.short(from)) or fromLabel or "?"
    local cur = Cm.id()
    if cur == code then reply(T("ACK|same")); return end
    if cur then
      reply(T("ACK|busy"))
      ns.notify("community", from .. T(" te ha invitado a la comunidad «") .. name .. T("», pero ya estás en otra. Sal de la tuya si quieres unirte."))
      return
    end
    reply(T("ACK|ok"))
    local key = fromLabel or from
    if lastInviteFrom[key] and ns.now() - lastInviteFrom[key] < 60 then return end -- sin avalanchas de ventanas
    lastInviteFrom[key] = ns.now()
    if StaticPopup_Show then StaticPopup_Show("KODEPVP_INVITE", from, name, { code = f[2], name = name }) end
    if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK) end
  elseif f[1] == "ACK" then
    for _, inv in pairs(Cm.invites) do
      if inv.match and inv.match(fromLabel) and (inv.state == "sent" or inv.state == "noaddon") then
        inv.state = (f[2] == "busy" or f[2] == "same") and f[2] or "ok"
        local msg = inv.state == "ok" and (T("Invitación entregada a ") .. inv.c.label .. T(". Le ha salido la ventana para unirse."))
          or (inv.state == "busy" and (inv.c.label .. T(" ya está en otra comunidad.")) or (inv.c.label .. T(" ya es de tu comunidad.")))
        ns.notify("community", msg)
        ns.fire("INVITES")
      end
    end
  end
end

ns.on("BN_CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= Cm.INV_PREFIX or type(text) ~= "string" or ns.isSecret(text) then return end
  onInvite(text, function(r) pcall(BNSendGameData, sender, Cm.INV_PREFIX, r) end, "bn" .. tostring(sender))
end)

ns.on("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
  if prefix ~= Cm.INV_PREFIX or channel ~= "WHISPER" or type(text) ~= "string" or ns.isSecret(text) or ns.isSecret(sender) then return end
  local k = ns.charKey(sender)
  onInvite(text, function(r)
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then pcall(C_ChatInfo.SendAddonMessage, Cm.INV_PREFIX, r, "WHISPER", sender) end
  end, k)
end)

if StaticPopupDialogs then
  StaticPopupDialogs["KODEPVP_INVITE"] = {
    text = T("%s te invita a su comunidad de KODE PvP:\n\n|cffffd100%s|r\n\n¿Quieres unirte?"),
    button1 = T("Unirme"), button2 = T("Ahora no"),
    OnAccept = function(self, data)
      local d = data or (self and self.data)
      if not d then return end
      local ok, err = Cm.join(d.code)
      ns.out(ok and (T("Te has unido a «") .. d.name .. T("». Sincronizando...")) or ("|cffff4040" .. tostring(err) .. "|r"))
    end,
    timeout = 120, whileDead = true, hideOnEscape = true,
  }
  StaticPopupDialogs["KODEPVP_INVITE_WHISPER"] = {
    text = T("%s no ha respondido: puede que no tenga KODE PvP o que no esté conectado con ese personaje.\n\n¿Le mando el código por susurro?"),
    button1 = T("Enviar susurro"), button2 = T("No"),
    OnAccept = function(self, data) local c = data or (self and self.data); if c then Cm.whisper(c) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
  }
end

ns.listen("READY", function()
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, Cm.INV_PREFIX) end
  -- 0.17.0 generaba siempre el codigo AD99-9999 (fallo con numeros grandes en el juego):
  -- esa comunidad no vale; se sale de ella para crearla de nuevo
  if ns.db.community and ns.db.community.id == "AD999999" then
    ns.db.community = nil
    C_Timer.After(7, function()
      ns.out(T("|cffffd100La comunidad creada con la 0.17.0 tenía un código defectuoso (KODE-AD99-9999). Créala de nuevo: tendrá un código único.|r"))
    end)
  end
  Cm.apply()
  -- (1.0.2) Sin comunidad: recordar (pocas veces) que existe la publica
  if not Cm.id() then
    ns.db.pubHint = (ns.db.pubHint or 0) + 1
    if ns.db.pubHint <= 3 then
      C_Timer.After(12, function()
        if not Cm.id() then
          ns.out(T("|cffffd100¿Sin comunidad?|r Únete a la comunidad pública de KODE PvP con un clic: /kpvp → Comunidad → «Unirme a la pública»."))
        end
      end)
    end
  end
end)
end) -- ns.defer
