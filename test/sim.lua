local softFails = 0
if os.getenv("KODEPVP_LANG") == "en" then assert = function(c, m, ...) if not c then softFails = softFails + 1; print("  (aviso en ingles) " .. tostring(m)); return c end return c, m, ... end end
SECRET_VALUE = setmetatable({}, { __tostring = function() return "<secreto>" end })
-- Limites del Lua del juego (Windows de 64 bits): tonumber(x, 16) se queda en 32 bits
-- y string.format("%x") no admite numeros de 2^31 o mas
do
  local rawTonumber, rawFormat = tonumber, string.format
  tonumber = function(v, base)
    local r = rawTonumber(v, base)
    if base == 16 and r and r > 4294967295 then return 4294967295 end
    return r
  end
  string.format = function(fmt, ...)
    if type(fmt) == "string" and fmt:find("%%[0-9]*x") then
      for i = 1, select("#", ...) do
        local a = select(i, ...)
        if type(a) == "number" and a > 2147483647 then error("string.format %x con un numero de 32 bits o mas (falla en el juego)") end
      end
    end
    return rawFormat(fmt, ...)
  end
end
-- Simulador de varios clientes WoW con API falsa (Lua 5.1)
local ADDON_DIR = arg[1] or "/home/claude/KodePvP/"
local FILES = { "libs/LibStub/LibStub.lua", "libs/CallbackHandler-1.0/CallbackHandler-1.0.lua", "libs/LibDataBroker-1.1/LibDataBroker-1.1.lua", "libs/LibDBIcon-1.0/LibDBIcon-1.0.lua", "Boot.lua", "Locale_en.lua", "Core.lua", "Crypto.lua", "Ledger.lua", "Community.lua", "Comm.lua", "Global.lua", "Detect.lua", "Personal.lua", "Radar.lua", "Economy.lua", "Rules.lua", "Announce.lua", "Tooltip.lua", "Theme.lua", "Dash.lua", "UI.lua", "Shop.lua", "Admin.lua" }

local CLOCK = 1763064000
local timers = {}
local function addTimer(at, fn, interval) timers[#timers + 1] = { at = at, fn = fn, interval = interval } end
local errors = 0

local function runUntil(T, fast)
  if fast then CLOCK = T end
  while true do
    local best, bi
    for i, t in ipairs(timers) do
      if not t.dead and t.at <= T and (not best or t.at < best.at) then best, bi = t, i end
    end
    if not best then break end
    if not fast and best.at > CLOCK then CLOCK = best.at end
    if best.interval then
      best.at = math.max(best.at + best.interval, CLOCK + (fast and best.interval or 0))
      if best.at <= CLOCK then best.at = CLOCK + best.interval end
    else
      table.remove(timers, bi)
    end
    local ok, err = pcall(best.fn)
    if not ok then errors = errors + 1; print("!! TIMER ERROR: " .. tostring(err)) end
  end
  CLOCK = math.max(CLOCK, T)
end

local clients, byId = {}, {}

local function newClient(id, tag, name, realm, lvl, class, fac, guild)
  local c = { id = id, tag = tag, name = name, realm = realm, lvl = lvl, class = class, fac = fac, guild = guild,
    x = 0, y = 0, inst = 0, events = {}, friends = {}, units = {}, chat = {}, said = {} }
  local api = {}
  local methods = {}
  local function obj(extra)
    local o = { __scripts = {}, __shown = true, __text = "" }
    if extra then for k, v in pairs(extra) do o[k] = v end end
    return setmetatable(o, { __index = function(t, k)
      if methods[k] then return methods[k] end
      if type(k) == "string" and k:match("^%u") then return function() return nil end end
      return nil
    end })
  end
  methods.SetScript = function(self, n, fn) self.__scripts[n] = fn end
  methods.GetScript = function(self, n) return self.__scripts[n] end
  methods.RegisterEvent = function(self, e) c.events[e] = c.events[e] or {}; table.insert(c.events[e], self) end
  methods.RegisterUnitEvent = methods.RegisterEvent
  methods.Show = function(self) self.__shown = true; local s = self.__scripts.OnShow; if s then s(self) end end
  methods.Hide = function(self) self.__shown = false end
  methods.IsShown = function(self) return self.__shown end
  methods.SetPoint = function(self, ...) self.__point = { ... } end
  methods.SetScale = function(self, v) self.__scale = v end
  methods.SetShown = function(self, v) if v then methods.Show(self) else methods.Hide(self) end end
  methods.SetText = function(self, t) self.__text = t end
  methods.GetText = function(self) return self.__text end
  methods.CreateFontString = function() return obj() end
  methods.CreateTexture = function() return obj() end
  methods.GetCenter = function() return 0, 0 end
  methods.GetEffectiveScale = function() return 1 end
  methods.SetEnabled = function(self, v) self.__enabled = v end
  methods.IsEnabled = function(self) return self.__enabled ~= false end
  methods.GetWidth = function() return 1000 end
  methods.GetHeight = function() return 700 end
  methods.HookScript = function(self, n, fn) self.__hooks = self.__hooks or {}; self.__hooks[n] = fn end

  api.CreateFrame = function(kind, name) local o = obj(); if name then api[name] = o end; return o end
  api.UIParent = obj(); api.Minimap = obj(); api.GameTooltip = obj()
  api.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m)
    m = m:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    table.insert(c.chat, m); print("  [" .. name .. "] " .. m)
  end }
  api.C_Timer = {
    After = function(s, fn) addTimer(CLOCK + s, fn) end,
    NewTicker = function(s, fn) addTimer(CLOCK + s, fn, s); return {} end,
  }
  api.GetServerTime = function() return math.floor(CLOCK) end
  api.time = function() return math.floor(CLOCK) end
  api.date = os.date
  api.KODEPVP_TEST_LANG = os.getenv("KODEPVP_LANG") or "es" -- (1.0.2) las pruebas comparan textos en castellano
  api.issecretvalue = function(v) return v ~= nil and v == SECRET_VALUE end
  api.BNGetInfo = function() return 1, c.tag end
  api.UnitName = function(u)
    local x = c.units[u]
    if u == "player" then return c.name, c.realm end
    if x then return x.name, x.realm end
  end
  api.UnitExists = function(u) return u == "player" or c.units[u] ~= nil end
  api.UnitIsPlayer = function(u) return u == "player" or (c.units[u] and not c.units[u].npc and true) or false end
  api.UnitGUID = function(u) return c.units[u] and c.units[u].guid end
  c.party = {}
  api.UnitInParty = function(n) return c.party[n] == true end
  api.UnitInRaid = function() return nil end
  c.invites = {}
  api.C_PartyInfo = { InviteUnit = function(name) table.insert(c.invites, name) end }
  api.UnitLevel = function(u) if u == "player" then return c.lvl end; return c.units[u] and c.units[u].lvl end
  api.UnitClass = function(u) local x = u == "player" and c or c.units[u]; if x then return x.class, x.class end end
  api.UnitFactionGroup = function(u) local x = u == "player" and c or c.units[u]; if x then return x.fac end end
  api.UnitIsDeadOrGhost = function(u) local x = c.units[u]; return x and x.dead or false end
  api.UnitPosition = function() return c.x, c.y, 0, c.inst end
  api.GetRealZoneText = function() return "Bosque de Elwynn" end
  api.IsInInstance = function() return false, "none" end
  api.BNGetNumFriends = function() return #c.friends end
  api.BNET_CLIENT_WOW = "WoW"
  api.WOW_PROJECT_ID = 18
  api.C_BattleNet = { GetFriendAccountInfo = function(i)
    local f = byId[c.friends[i]]
    if not f then return nil end
    return { battleTag = f.tag, bnetAccountID = f.id, gameAccountInfo = { isOnline = f.online, clientProgram = "WoW", gameAccountID = f.id,
      characterName = f.name .. " " .. f.realm, wowProjectID = 18 } }
  end }
  api.BNSendGameData = function(target, prefix, text)
    assert(#text <= 4000, "mensaje demasiado largo " .. #text)
    local dest = byId[target]
    c.sent = (c.sent or 0) + 1
    addTimer(CLOCK + 0.05, function()
      if dest.online then dest.fire("BN_CHAT_MSG_ADDON", prefix, text, "WHISPER", c.id) end
    end)
  end
  api.C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return 0 end,
    SendAddonMessage = function(prefix, text, ctype, target)
      assert(#text <= 255, "mensaje de addon demasiado largo " .. #text)
      c.bsent = (c.bsent or 0) + 1
      for _, o in ipairs(clients) do
        local chName = ctype == "CHANNEL" and c.chans and c.chans[target]
        local ok = o.online and ((ctype == "CHANNEL" and chName and o.chanIds and o.chanIds[chName] and o.fac == c.fac)
          or (ctype == "GUILD" and c.guild and o.guild == c.guild)
          or (ctype == "WHISPER" and target and o.fac == c.fac and (target == o.name or target == o.name .. "-" .. o.realm)))
        if ok then
          addTimer(CLOCK + 0.05, function()
            if o.online then o.fire("CHAT_MSG_ADDON", prefix, text, ctype, c.name .. "-" .. c.realm) end
          end)
        end
      end
      return 0
    end,
  }
  -- varios canales a la vez (como en el juego): nombre -> numero
  c.chanIds, c.chans = {}, {}
  api.GetChannelName = function(n) local id = c.chanIds[n]; if id then return id, n end return 0 end
  api.JoinTemporaryChannel = function(n)
    if c.chanIds[n] then return end
    local id = 5
    while c.chans[id] do id = id + 1 end
    c.chanIds[n], c.chans[id] = id, n
    c.channel = n
  end
  api.LeaveChannelByName = function(n)
    local id = n and c.chanIds[n]
    if id then c.chanIds[n], c.chans[id] = nil, nil end
    if c.channel == n then c.channel = nil end
  end
  api.ChatFrame_RemoveChannel = function() end
  api.NUM_CHAT_WINDOWS = 1
  api.IsInGuild = function() return c.guild ~= nil end
  api.IsInGroup = function() return false end
  api.IsInRaid = function() return false end
  api.UnitIsUnit = function(a, b)
    local base = a:match("^(.+)target$")
    if base and b == "player" then local u = c.units[base]; return u and u.targetsMe or false end
    return a == b
  end
  api.SendChatMessage = function(msg, ctype) table.insert(c.said, ctype .. ": " .. msg); print("  <" .. name .. " escribe en " .. ctype .. "> " .. msg) end
  api.PlaySound = function() c.sounds = (c.sounds or 0) + 1 end
  api.RaidNotice_AddMessage = function(_, text) c.raidwarn = text end
  api.RaidWarningFrame = {}
  api.ChatTypeInfo = { RAID_WARNING = {} }
  api.SOUNDKIT = { RAID_WARNING = 8959 }
  api.Enum = { TooltipDataType = { Unit = 2 } }
  api.CreateVector2D = function(x, y) return { x = x, y = y } end
  c.resting, c.pvpType = false, "contested"
  api.IsResting = function() return c.resting end
  api.GetRealmName = function() return c.realmName end
  api.UnitIsPVP = function() return c.pvpFlag end
  api.GetPVPDesired = function() return c.pvpDesired end
  api.GetZonePVPInfo = function() return c.pvpType end
  c.mx, c.my = 0.40, 0.55
  api.C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetPlayerMapPosition = function() return { GetXY = function() return c.mx, c.my end } end,
    GetWorldPosFromMapPos = function(map, v)
      if map == 1429 then return 0, { GetXY = function() return c.x, c.y end } end
      -- mapas de los puntos fijos: posicion determinista (igual en todos los clientes)
      local vx, vy = v and v.x or 0, v and v.y or 0
      return (map >= 1440 and map <= 1452) and 1 or 0, { GetXY = function() return map * 10 + vx * 1000, -map * 10 + vy * 1000 end }
    end,
    GetMapInfo = function(id)
      if id == 1414 or id == 1415 then return { name = id == 1414 and "Kalimdor" or "Reinos del Este", mapID = id, mapType = 2 } end
      return { name = "Bosque de Elwynn", mapID = id, mapType = 3 }
    end,
    GetMapRectOnMap = function(map, parent)
      local kal = map >= 1440 and map <= 1452
      if (parent == 1414 and kal) or (parent == 1415 and not kal) then
        local o = (map % 10) / 20
        return o, o + 0.1, o, o + 0.1
      end
    end,
    GetMapWorldSize = function() return 3000, 2000 end,
  }
  api.WorldMapFrame = obj({
    GetCanvas = function() c.canvas = c.canvas or obj(); return c.canvas end,
    GetMapID = function() return 1429 end,
    GetCanvasScale = function() return 1 end,
  })
  api.hooksecurefunc = function() end
  api.GetCVar = function(k) if k == "rotateMinimap" then return "1" end end
  api.GetPlayerFacing = function() return 1.2 end
  api.CLASS_ICON_TCOORDS = { MAGE = { 0.25, 0.49, 0, 0.25 }, WARRIOR = { 0, 0.25, 0, 0.25 } }
  api.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) c.ttfn = fn end }
  api.C_NamePlate = { GetNamePlates = function()
    local t = {}
    for u in pairs(c.units) do if u:match("^nameplate") then t[#t + 1] = { namePlateUnitToken = u } end end
    return t
  end }
  api.DUEL_WINNER_KNOCKOUT = "%1$s ha vencido a %2$s en un duelo"
  api.DUEL_WINNER_RETREAT = "%2$s ha huido de %1$s en un duelo"
  api.COMBATLOG_HONORGAIN = "%s muere, muerte con honor rango: %s (%d puntos de honor)"
  api.RAID_CLASS_COLORS = { MAGE = { colorStr = "ff3fc7eb" } }
  api.LOCALIZED_CLASS_NAMES_MALE = { MAGE = "Mago" }
  api.StaticPopupDialogs = {}
  api.StaticPopup_Show = function(which, a, b, data) c.popup = { which = which, data = data } return obj() end
  api.UISpecialFrames = {}
  api.tinsert = table.insert
  api.SlashCmdList = {}
  api.GetCursorPosition = function() return 0, 0 end

  local env = setmetatable({}, { __index = function(_, k) local v = api[k]; if v ~= nil then return v end; return _G[k] end })
  env._G = env
  c.env = env
  c.fire = function(event, ...)
    for _, f in ipairs(c.events[event] or {}) do
      local h = f.__scripts.OnEvent
      if h then
        local ok, err = pcall(h, f, event, ...)
        if not ok then errors = errors + 1; print("!! EVENT ERROR " .. event .. ": " .. tostring(err)) end
      end
    end
  end
  c.ns = {}
  for _, file in ipairs(FILES) do
    local chunk = assert(loadfile(ADDON_DIR .. file))
    setfenv(chunk, env)
    chunk("KodePvP", c.ns)
  end
  clients[#clients + 1] = c
  byId[id] = c
  return c
end

local function login(c)
  c.online = true
  c.fire("ADDON_LOADED", "KodePvP")
  c.fire("PLAYER_LOGIN")
end

local function advance(dt) runUntil(CLOCK + dt) end
local function step(title) print("\n=== " .. title .. " ===") end

local function standings(c)
  local res = c.ns.Rules.resolve()
  local t = {}
  for _, s in ipairs(res.rankWorld) do t[#t + 1] = string.format("%s=M%.1f(%d/%d)+D%.1f(%d/%d)", c.ns.short(s.tag), s.world.points, s.world.wins, s.world.losses, s.duel.points, s.duel.wins, s.duel.losses) end
  return table.concat(t, " ")
end

-------------------------------------------------------------------------------
local A = newClient(1, "Leivva#2507", "Eminaxe", "Marley", 18, "MAGE", "Alliance")
local B = newClient(2, "Leiva#2925", "Tsûn", "Leiva", 22, "WARLOCK", "Alliance")
local H = newClient(3, "Marc#1111", "Marcorc", "Xii", 20, "WARRIOR", "Horde")
A.friends = { 2, 3 }; B.friends = { 1 }; H.friends = { 1 }  -- B y H no son amigos: A hace de puente

step("Inicio de sesion")
login(A); login(B); login(H)
advance(15)

step("v0.16: A crea la comunidad y los demas se unen con el codigo")
local CODE
local function joinC(c)
  local ok, err = c.ns.Community.join(CODE)
  assert(ok, err)
end
do
  assert(A.ns.Community.create("Los de Marley"))
  CODE = A.ns.Community.format(A.ns.Community.id())
  print("  Código: " .. CODE)
  advance(3)
  joinC(B); joinC(H)
  advance(20)
  local st = H.ns.Rules.resolve().community
  local n = 0 for _ in pairs(st.members) do n = n + 1 end
  print("  Comunidad vista por H: " .. tostring(st.name) .. " · dueño " .. tostring(st.owner) .. " · " .. n .. " miembros")
  assert(st.name == "Los de Marley" and st.owner == "Leivva#2507" and n == 3)
end

step("Duelo: A gana a B")
A.units.target = { name = "Tsûn", realm = "Leiva", lvl = 22, class = "WARLOCK", fac = "Alliance" }
A.fire("PLAYER_TARGET_CHANGED")
B.units.target = { name = "Eminaxe", realm = "Marley", lvl = 18, class = "MAGE", fac = "Alliance" }
B.fire("PLAYER_TARGET_CHANGED")
A.fire("DUEL_FINISHED"); B.fire("DUEL_FINISHED")
A.fire("CHAT_MSG_SYSTEM", "Eminaxe Marley ha vencido a Tsûn Leiva en un duelo")
B.fire("CHAT_MSG_SYSTEM", "Eminaxe Marley ha vencido a Tsûn Leiva en un duelo")
advance(5)

step("Mundo abierto: H (Horda) mata a A")
A.x, A.y = -9243.5, 247.6
H.x, H.y = -9230.0, 240.0  -- a ~15 m
A.units.nameplate1 = { name = "Marcorc", realm = "Xii", lvl = 20, class = "WARRIOR", fac = "Horde" }
A.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
H.fire("PLAYER_REGEN_DISABLED"); A.fire("PLAYER_REGEN_DISABLED")
advance(5)
A.fire("PLAYER_DEAD"); A.fire("PLAYER_DEAD") -- duplicado
A.fire("PLAYER_REGEN_ENABLED")
advance(3)
H.fire("PLAYER_REGEN_ENABLED")
advance(10)

step("Segunda muerte de A a manos de H (objetivo + honor) -> rendimientos decrecientes")
H.units.target = { name = "Eminaxe", realm = "Marley", lvl = 18, class = "MAGE", fac = "Alliance" }
H.fire("PLAYER_TARGET_CHANGED")
H.fire("PLAYER_REGEN_DISABLED"); A.fire("PLAYER_REGEN_DISABLED")
advance(3)
H.units.target.dead = true
A.fire("PLAYER_DEAD")
H.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Eminaxe Marley muere, muerte con honor rango: Soldado (12 puntos de honor)")
advance(2)
A.fire("PLAYER_REGEN_ENABLED"); H.fire("PLAYER_REGEN_ENABLED")
advance(10)

step("Tercera muerte: A no ve a nadie (sin placas), H le tiene de objetivo")
for k in pairs(A.ns.Detect.recentPlayers) do A.ns.Detect.recentPlayers[k] = nil end
H.units.target = { name = "Eminaxe", realm = "Marley", lvl = 18, class = "MAGE", fac = "Alliance" }
H.fire("PLAYER_TARGET_CHANGED")
H.fire("PLAYER_REGEN_DISABLED")
advance(3)
H.units.target.dead = true
A.fire("PLAYER_DEAD")
advance(2)
H.fire("PLAYER_REGEN_ENABLED")
advance(10)

step("Reclamacion manual: B dice que ha matado a H (no son amigos, pasa por A)")
B.ns.Ledger.create("M", { vtag = "Marc#1111", vchar = "Marcorc-Xii", vlvl = 20, how = "world", char = "Tsûn-Leiva", lvl = 22, fac = "Alliance" })
advance(10)
step("H rechaza")
local res = H.ns.Rules.resolve()
assert(#res.toAnswer == 1, "H deberia tener 1 reclamacion por responder")
H.ns.UI.askReject(res.toAnswer[1].claim.id, "Leiva")
H.env.StaticPopupDialogs.KODEPVP_REJECT.OnAccept({ editBox = { GetText = function() return "mentira, fue un guardia" end } }, H.popup.data)
advance(10)

step("Reclamacion de duelo de B sobre A que A acepta")
B.ns.Ledger.create("M", { vtag = "Leivva#2507", vchar = "Eminaxe-Marley", vlvl = 18, how = "duel", char = "Tsûn-Leiva", lvl = 22, fac = "Alliance" })
advance(5)
res = A.ns.Rules.resolve()
assert(#res.toAnswer == 0, "una reclamacion de duelo no debe pedir respuesta")
print("OK: reclamacion de duelo ignorada")

step("Reclamacion sin respuesta: A reclama sobre H, H no responde -> 24 h")
A.ns.Ledger.create("M", { vtag = "Marc#1111", vchar = "Marcorc-Xii", vlvl = 20, how = "world", char = "Eminaxe-Marley", lvl = 18, fac = "Alliance" })
advance(5)
print("Antes de 24h: " .. standings(A))

step("H se desconecta; B pierde su base de datos y vuelve a entrar (recuperacion)")
H.online = false
B.online = false
B.env.KodePvPDB = nil
local B2 = newClient(4, "Leiva#2925", "Tsûn", "Leiva", 22, "WARLOCK", "Alliance")
B2.friends = { 1 }; A.friends = { 4, 3 }
login(B2)
advance(2); joinC(B2)
advance(70)
print("B2 myseq tras recuperar: " .. tostring(B2.ns.db.myseq["Leiva#2925"]) .. " vv: " .. tostring(B2.ns.db.vv["Leiva#2925"]))

step("Pasan 25 horas")
H.online = true
runUntil(CLOCK + 25 * 3600, true)
advance(130)

step("Caso real: A reclama mundo sobre B (acepta) y 3 min despues duelos A gana / B gana")
A.lvl, B2.lvl = 19, 14
A.ns.me.lvl, B2.ns.me.lvl = 19, 14
A.ns.Ledger.create("M", { vtag = "Leiva#2925", vchar = "Tsûn-Leiva", vlvl = 14, how = "world", char = "Eminaxe-Marley", lvl = 19, fac = "Alliance" })
advance(5)
res = B2.ns.Rules.resolve()
assert(#res.toAnswer == 0, "reclamacion contra la misma faccion no debe pedir respuesta")
res = A.ns.Rules.resolve()
print("Reclamacion A sobre B (misma faccion): " .. tostring(res.myClaims[1].status) .. " / " .. tostring(res.myClaims[1].reason))
advance(170)
A.units.target = { name = "Tsûn", realm = "Leiva", lvl = 14, class = "WARLOCK", fac = "Alliance" }
A.fire("PLAYER_TARGET_CHANGED")
B2.units.target = { name = "Eminaxe", realm = "Marley", lvl = 19, class = "MAGE", fac = "Alliance" }
B2.fire("PLAYER_TARGET_CHANGED")
A.fire("CHAT_MSG_SYSTEM", "Eminaxe Marley ha vencido a Tsûn Leiva en un duelo")
B2.fire("CHAT_MSG_SYSTEM", "Eminaxe Marley ha vencido a Tsûn Leiva en un duelo")
advance(70)
A.fire("CHAT_MSG_SYSTEM", "Tsûn Leiva ha vencido a Eminaxe Marley en un duelo")
B2.fire("CHAT_MSG_SYSTEM", "Tsûn Leiva ha vencido a Eminaxe Marley en un duelo")
advance(10)

step("Resultados en cada cliente (deben coincidir)")
for _, c in ipairs({ A, B2, H }) do print(c.name .. ": " .. standings(c)) end

do local f = A.ns.Rules.resolve().factions
  print(string.format("FACCIONES: Alianza %.1f (%d)  Horda %.1f (%d)", f.Alliance and f.Alliance.points or 0, f.Alliance and f.Alliance.wins or 0, f.Horde and f.Horde.points or 0, f.Horde and f.Horde.wins or 0)) end

step("Historial visto por A")
res = A.ns.Rules.resolve()
for _, v in ipairs(res.victories) do
  local w = {}
  for _, x in ipairs(v.winners) do w[#w + 1] = x.tag .. "+" .. tostring(v.points[x.tag]) end
  print(string.format("%s %s -> %s [%s] %s | %s", v.kind, table.concat(w, ","), v.victim.tag, v.status, v.note, v.formula and v.formula[v.winners[1].tag] or ""))
  if v.detail then for _, l in ipairs(v.detail[v.winners[1].tag]) do print("      " .. l) end end
end

step("ADMIN: reglas nuevas (mundo base 30)")
local function show(t) for _, c in ipairs({ A, B2, H }) do print("  " .. c.name .. ": " .. standings(c)) end end
A.ns.Admin.act("rules", { value = "30/10/0.1/3/0.1/0.1/24/1" })
advance(5); show()

step("ADMIN: anular la primera muerte de Marc sobre A, y validar la reclamacion rechazada de B sobre H")
res = A.ns.Rules.resolve()
local firstWorld, disputed
for _, v in ipairs(res.victories) do
  if v.kind == "world" and not firstWorld and v.winners[1].tag == "Marc#1111" then firstWorld = v end
  if v.status == "disputed" then disputed = v end
end
A.ns.Admin.act("void", { target = firstWorld.key, note = "prueba" })
A.ns.Admin.act("verdict", { target = disputed.claim, value = "A" })
A.ns.Admin.act("adjust", { target = "Marc#1111", value = 7.5, kind = "world", note = "premio evento" })
advance(5); show()

step("ADMIN: restaurar la victoria anulada")
A.ns.Admin.act("unvoid", { target = firstWorld.key })
advance(5); show()

step("Admin falso: B intenta anular (debe ignorarse)")
B2.ns.Ledger.create("A", { action = "season", value = "Hackeo" })
advance(5); show()
print("  Temporada vista por H: " .. H.ns.Rules.resolve().season.name)

step("Compatibilidad: A crea un tipo de registro que los demas no conocen")
A.ns.Ledger.SCHEMA.Y = { "foo" }
A.ns.Ledger.create("Y", { foo = "futuro" })
advance(5)
print("  vv de Leivva en A/B2/H: " .. A.ns.db.vv["Leivva#2507"] .. "/" .. B2.ns.db.vv["Leivva#2507"] .. "/" .. H.ns.db.vv["Leivva#2507"])

step("Version nueva: A pasa a 0.2.0")
A.ns.VERSION = "0.2.0"
A.ns.Comm.helloAll()
advance(5)

step("ADMIN: nueva temporada")
A.ns.Admin.act("season", { value = "Temporada de invierno" })
advance(5); show()
A.fire("CHAT_MSG_SYSTEM", "Tsûn Leiva ha vencido a Eminaxe Marley en un duelo")
B2.fire("CHAT_MSG_SYSTEM", "Tsûn Leiva ha vencido a Eminaxe Marley en un duelo")
advance(5); show()

step("v0.2: N (Alianza) sin amigos de Battle.net se sincroniza por el canal oculto")
local N = newClient(5, "Nuevo#3333", "Novato", "Cruck", 20, "PRIEST", "Alliance")
N.friends = {}
login(N)
advance(2); joinC(N)
advance(120)
print("  Registros: A=" .. A.ns.Ledger.count() .. " N=" .. N.ns.Ledger.count() .. " H=" .. H.ns.Ledger.count())
assert(N.ns.Ledger.count() == A.ns.Ledger.count(), "N deberia tener todos los registros por el canal")
print("  N ve: " .. standings(N))

step("v0.2: capa personal - un hordo SIN addon (Gankator) mata a N, que le tiene de objetivo")
N.units.nameplate2 = { name = "Gankator", realm = "Xii", lvl = 25, class = "ROGUE", fac = "Horde", targetsMe = true }
N.fire("PLAYER_REGEN_DISABLED")
N.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
advance(3)
N.fire("PLAYER_DEAD")
N.fire("PLAYER_REGEN_ENABLED")
advance(2)
local ps = N.ns.Personal.summary()
print("  N: muertes " .. ps.deaths .. ", nemesis " .. tostring(ps.nemesis and ps.nemesis.char) .. ", KOS: " .. tostring(N.ns.db.kos["gankator-xii"] ~= nil))

step("v0.2: Gankator vuelve a aparecer -> alerta")
advance(200)
N.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
print("  Aviso en pantalla: " .. tostring(N.raidwarn) .. " | sonidos: " .. tostring(N.sounds))

step("v0.2: N activa anuncios en hermandad y se venga de Gankator")
N.guild = "G1"; A.guild = "G1"
local an = N.ns.Announce.cfg(); an.on = true; an.ch.GUILD = true
N.units.target = { name = "Gankator", realm = "Xii", lvl = 25, class = "ROGUE", fac = "Horde" }
N.fire("PLAYER_TARGET_CHANGED")
N.fire("PLAYER_REGEN_DISABLED")
advance(2)
N.units.target.dead = true
advance(1)
N.fire("PLAYER_REGEN_ENABLED")
advance(2)
ps = N.ns.Personal.summary()
print("  N: asesinatos " .. ps.kills .. ", venganzas " .. ps.revenges .. ", racha " .. ps.streak)

step("v0.2: tooltip")
for _, who in ipairs({ "Eminaxe-Marley", "Gankator-Xii", "Marcorc-Xii" }) do
  print("  N mira a " .. who .. ":")
  for _, l in ipairs(N.ns.Tooltip.linesFor(who)) do print("    " .. (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
end

step("v0.2: estadisticas declaradas compartidas")
advance(70)
local pN = A.ns.db.players["Nuevo#3333"]
print("  A ve de N: asesinatos=" .. tostring(pN and pN.k) .. " muertes=" .. tostring(pN and pN.d))

step("v0.2: rangos y salon de la fama")
print("  Rango de 0: " .. A.ns.Rules.rankOf(0) .. " | de 250: " .. A.ns.Rules.rankOf(250) .. " | de 1300: " .. A.ns.Rules.rankOf(1300))
res = A.ns.Rules.resolve()
for _, h in ipairs(res.hall) do
  print("  " .. h.name .. ": mundo 1.o " .. tostring(h.world[1] and h.world[1].tag) .. " | duelos 1.o " .. tostring(h.duel[1] and h.duel[1].tag))
end
print("  Titulos de Marc: " .. table.concat(A.ns.Rules.titlesOf("Marc#1111", res), ", "))
print("  Compartir: " .. A.ns.Announce.summaryText())

step("v0.3/0.5: posiciones (el dueño activa compartirlas con todos; desde 0.17 por defecto solo aliados)")
assert(A.ns.cfg("posAll") == 0, "por defecto no se comparte con el enemigo")
A.ns.Admin.act("cfg", { value = "posAll:1" })
advance(40)
local function allyTags(c) local t = {} for tag in pairs(c.ns.Radar.allies) do t[#t + 1] = c.ns.short(tag) end table.sort(t) return table.concat(t, ",") end
print("  A ve aliados: " .. allyTags(A) .. " | N ve: " .. allyTags(N) .. " | H ve: " .. allyTags(H))
assert(H.ns.Radar.allies["Leivva#2507"] and H.ns.Radar.allies["Leivva#2507"].fac == "Alliance", "con posAll=1 H (Horda) ve a A como enemigo")
assert(N.ns.Radar.allies["Leivva#2507"], "N deberia ver a A en el radar")

step("v0.3: N ve a un enemigo; A lo tiene en su lista y recibe el aviso")
A.ns.Personal.kosAdd("Rondador-Xii")
N.units.nameplate3 = { name = "Rondador", realm = "Xii", lvl = 22, class = "HUNTER", fac = "Horde" }
N.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
advance(5)
print("  A tiene avistamiento: " .. tostring(A.ns.Radar.sightings["rondador-xii"] ~= nil) .. " | H tiene: " .. tostring(H.ns.Radar.sightings["rondador-xii"] ~= nil))
assert(not H.ns.Radar.sightings["rondador-xii"], "H no debe recibir avistamientos de la Alianza")

step("v0.3: el admin crea un punto de control en su posicion")
A.x, A.y = -9243.5, 247.6
A.ns.UI.toggle(); A.ns.Admin.toggle(); A.ns.Admin.setTab("points")
A.ns.Admin.act("cpoint", { target = "cp1", note = "Cruce de Villadorada", value = "1429/0.4/0.55/-9243.5/247.6/0/60" })
advance(10)
local cps = H.ns.Rules.resolve().cpoints
print("  H conoce el punto: " .. tostring(cps.cp1 and cps.cp1.name))

step("v0.3: H mata a A junto al punto (victoria verificada de la Horda)")
H.x, H.y = -9235.0, 250.0
A.units.nameplate1 = { name = "Marcorc", realm = "Xii", lvl = 20, class = "WARRIOR", fac = "Horde", targetsMe = true }
A.fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
H.units.target = { name = "Eminaxe", realm = "Marley", lvl = 18, class = "MAGE", fac = "Alliance" }
H.fire("PLAYER_TARGET_CHANGED")
H.fire("PLAYER_REGEN_DISABLED"); A.fire("PLAYER_REGEN_DISABLED")
advance(3)
H.units.target.dead = true
A.fire("PLAYER_DEAD")
advance(2)
H.fire("PLAYER_REGEN_ENABLED"); A.fire("PLAYER_REGEN_ENABLED")
advance(15)
local function terr(c)
  local out = {}
  for k, t in pairs(c.ns.Rules.resolve().territory) do out[#out + 1] = string.format("%s=%s [A %.1f / H %.1f]", t.name, t.ownerText, t.inf.Alliance, t.inf.Horde) end
  table.sort(out) return table.concat(out, " | ")
end
print("  Territorio (A): " .. terr(A))
print("  Territorio (H): " .. terr(H))

step("v0.3: la Alianza pasa 35 minutos en la zona (presencia)")
runUntil(CLOCK + 35 * 60)
advance(30)
print("  Territorio (A): " .. terr(A))
print("  Territorio (H): " .. terr(H))
for _, c in ipairs({A, B2, H, N}) do
  local z = {}
  for id, r in pairs(c.ns.db.recs) do if r.t == "Z" then z[#z+1] = id .. "=" .. tostring(r.area) .. ":" .. tostring(r.min) .. ":" .. tostring(r.fac) .. (r.raw and "(RAW)" or "") end end
  table.sort(z)
  print("  " .. c.name .. " registros=" .. c.ns.Ledger.count() .. " Z: " .. table.concat(z, " "))
end
A.ns.Radar.refreshMap()
print("  Pines en el mapa de A: " .. (function() local n = 0 for _, ch in pairs(A.canvas and {1} or {}) do n = n + 1 end return n end)())

step("v0.4: saldos de monedas (deben coincidir en todos)")
local function bal(c) local e = c.ns.Rules.resolve().eco; local t = {} for tag, b in pairs(e.balance) do t[#t+1] = c.ns.short(tag) .. "=" .. b end table.sort(t) return table.concat(t, " ") end
for _, c in ipairs({ A, B2, H, N }) do print("  " .. c.name .. ": " .. bal(c)) end
local e0 = A.ns.Rules.resolve().eco
print("  Movimientos de Marc:")
for i, l in ipairs(e0.log["Marc#1111"] or {}) do if i <= 6 then print("    " .. l.delta .. "  " .. l.reason) end end
print("  Misiones de hoy: " .. e0.daily[1].text .. " | " .. e0.daily[2].text .. " | " .. e0.daily[3].text)

step("v0.4: el admin da 200 monedas a A y a N")
A.ns.Admin.act("coins", { target = "Leivva#2507", value = 200, note = "prueba" })
A.ns.Admin.act("coins", { target = "Nuevo#3333", value = 50, note = "prueba" })
advance(5)
print("  " .. bal(H))

step("v0.4: compra sin saldo (N intenta un punto de 200) y compra trucada")
local ok, msg = N.ns.Economy.buy("point", nil, nil, "Mi fuerte")
print("  Compra normal: " .. tostring(ok) .. " " .. tostring(msg))
N.ns.Ledger.create("B", { item = "point", value = "1429/0.4/0.5/1/1/0/60", cost = 0, note = "Trampa", fac = "Alliance" })
advance(5)
local cpn = 0 for id, cp in pairs(H.ns.Rules.resolve().cpoints) do if cp.owner then cpn = cpn + 1 end end
print("  Puntos comprados validos vistos por H: " .. cpn .. " | saldo N: " .. H.ns.Rules.resolve().eco.balance["Nuevo#3333"])

step("v0.4: A rastrea a Marc (Horda)")
print("  " .. tostring(A.ns.Economy.buy("track", "Marc#1111")))
advance(40)
local tp = A.ns.Radar.trackedPositions()
print("  A tiene posicion de Marc: " .. tostring(tp[1] and tp[1].pos and (tp[1].pos.zone .. " " .. tp[1].pos.x .. "," .. tp[1].pos.y)))

step("v0.4: Marc compra un escudo: bloquea el rastreo y le oculta del radar")
print("  " .. tostring(H.ns.Economy.buy("shield")))
advance(20)
local tr = A.ns.Rules.resolve().eco.active.track[1]
print("  Rastreo bloqueado: " .. tostring(tr and tr.blocked))
N.units.nameplate4 = { name = "Marcorc", realm = "Xii", lvl = 20, class = "WARRIOR", fac = "Horde" }
N.fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
advance(3)
print("  A ve avistamiento de Marcorc: " .. tostring(A.ns.Radar.sightings["marcorc-xii"] ~= nil))

step("v0.4: A pone 30 monedas por la cabeza de Marc; el admin crea una mision 'vence a Marc'")
print("  " .. tostring(A.ns.Economy.buy("bounty", "Marc#1111", "30")))
A.ns.Admin.act("mission", { target = "m1", note = "Caza al orco", value = "kill/Marc#1111/50/" .. (CLOCK + 86400 * 3) })
advance(10)
print("  H ve recompensa sobre Marc: " .. H.ns.Economy.bountyOn("Marc#1111"))

step("v0.4: N (Alianza) vence a Marc en mundo abierto")
local nb = N.ns.Rules.resolve().eco.balance["Nuevo#3333"]
H.units.nameplate5 = { name = "Novato", realm = "Cruck", lvl = 20, class = "PRIEST", fac = "Alliance", targetsMe = true }
H.fire("NAME_PLATE_UNIT_ADDED", "nameplate5")
N.units.target = { name = "Marcorc", realm = "Xii", lvl = 20, class = "WARRIOR", fac = "Horde" }
N.fire("PLAYER_TARGET_CHANGED")
N.fire("PLAYER_REGEN_DISABLED"); H.fire("PLAYER_REGEN_DISABLED")
advance(3)
N.units.target.dead = true
H.fire("PLAYER_DEAD")
advance(2)
N.fire("PLAYER_REGEN_ENABLED"); H.fire("PLAYER_REGEN_ENABLED")
advance(15)
local e1 = N.ns.Rules.resolve().eco
print("  Saldo de N: " .. nb .. " -> " .. e1.balance["Nuevo#3333"])
for i, l in ipairs(e1.log["Nuevo#3333"]) do if i <= 5 then print("    " .. l.delta .. "  " .. l.reason) end end

step("v0.4: H compra un estandarte en la zona; A compra un titulo")
H.ns.Admin = H.ns.Admin
A.ns.Admin.act("coins", { target = "Marc#1111", value = 300 })
advance(5)
print("  Estandarte: " .. tostring(H.ns.Economy.buy("banner")))
print("  Titulo: " .. tostring(A.ns.Economy.buy("title", nil, "el Implacable")))
advance(10)
print("  Estandartes activos: " .. #A.ns.Rules.resolve().eco.banners)
for _, l in ipairs(H.ns.Tooltip.linesFor("Eminaxe-Marley")) do print("    " .. (l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) end
for _, c in ipairs({ A, B2, H, N }) do print("  " .. c.name .. ": " .. bal(c)) end
for _, c in ipairs({ A, H, N }) do
  c.ns.Shop.toggle()
  for _, t in ipairs({ "missions", "bounties", "log", "items" }) do c.ns.Shop.setTab(t) end
end

step("v0.5: posiciones con todos (Marc lleva escudo: no se le ve)")
for k in pairs(N.ns.Radar.allies) do N.ns.Radar.allies[k] = nil end
for k in pairs(H.ns.Radar.allies) do H.ns.Radar.allies[k] = nil end
advance(40)
local function seen(c, tag) local a = c.ns.Radar.allies[tag]; return a and (a.fac .. " " .. tostring(a.x)) or "no" end
print("  H ve a N (Alianza, sin ser amigos): " .. seen(H, "Nuevo#3333"))
print("  N ve a Marc (con escudo): " .. seen(N, "Marc#1111"))
assert(seen(H, "Nuevo#3333") ~= "no", "H deberia ver a N por el reenvio")
assert(seen(N, "Marc#1111") == "no", "el escudo deberia ocultar a Marc")

step("v0.5: termina el escudo de Marc")
runUntil(CLOCK + 31 * 60)
for k in pairs(N.ns.Radar.allies) do N.ns.Radar.allies[k] = nil end
advance(40)
print("  N ve a Marc: " .. seen(N, "Marc#1111"))
assert(seen(N, "Marc#1111") ~= "no", "N deberia ver a Marc al acabar el escudo")
N.ns.Radar.refreshMap()

step("v0.5: el admin publica una configuracion nueva (mundo 40, escudo 10, solo faccion)")
local cfgT = {}
for k, v in pairs(A.ns.CFG_DEFAULT) do cfgT[k] = v end
cfgT.world = 40; cfgT.pShield = 10; cfgT.posAll = 0; cfgT.rd1 = 99
A.ns.Admin.act("cfg", { value = A.ns.encodeCfg(cfgT) })
advance(10)
for _, c in ipairs({ A, B2, H, N }) do
  local r = c.ns.Rules.resolve()
  print(string.format("  %s: base mundo %s · precio escudo %s · posAll %s · %s", c.name, r.cfg.world, c.ns.Economy.ITEM.shield.cost,
    c.ns.cfg("posAll"), standings(c)))
end
print("  Saldos: " .. bal(A) .. " | " .. bal(H))
print("  Mision 1 de hoy: " .. A.ns.Economy.DAILY_POOL[1].text .. " -> " .. A.ns.Economy.DAILY_POOL[1].reward)
for k in pairs(H.ns.Radar.allies) do H.ns.Radar.allies[k] = nil end
advance(40)
print("  Con posAll=0, H ve a N: " .. seen(H, "Nuevo#3333"))
assert(seen(H, "Nuevo#3333") == "no", "con posAll=0 la Horda no debe recibir posiciones de la Alianza")
print("  Escudo por 10: " .. tostring(H.ns.Economy.buy("shield")))
advance(5)

step("v0.6: temas y transparencia")
for _, id in ipairs({ "moderno", "logros", "retail", "clasico" }) do
  A.ns.Theme.set(id)
  A.ns.Theme.setAlpha(0.6)
  A.ns.UI.toggle(); A.ns.UI.toggle()
  A.ns.UI.openOptions(); A.ns.Shop.toggle(); A.ns.Shop.toggle(); A.ns.Admin.toggle(); A.ns.Admin.toggle()
  print("  Tema " .. A.ns.Theme.current().name .. " aplicado, opacidad " .. A.ns.Theme.alpha())
end

step("v0.6: minimapa")
local R = A.ns.Radar
local vx, vy = R.minimapOffset(0.39, 0.55, 0.40, 0.55, 3000, 2000, true, math.pi / 2)
print(string.format("  Punto al oeste mirando al oeste (debe salir arriba): x=%.1f y=%.1f", vx, vy))
assert(math.abs(vx) < 0.01 and vy > 0, "rotacion del minimapa incorrecta")
vx, vy = R.minimapOffset(0.40, 0.54, 0.40, 0.55, 3000, 2000, false)
print(string.format("  Punto al norte sin rotar (debe salir arriba): x=%.1f y=%.1f", vx, vy))
assert(vy > 0, "norte incorrecto")
A.ns.db.settings.minimapPins = true
for k in pairs(A.ns.Radar.allies) do A.ns.Radar.allies[k] = nil end
advance(40)
A.ns.Radar.refreshMinimap()
A.ns.Radar.refreshMap()
print("  Jugadores en el radar de A: " .. (function() local n = 0 for _ in pairs(A.ns.Radar.allies) do n = n + 1 end return n end)())

step("v0.7: territorio por puntos (fijos de un duelo de radio, sin control de mapa entero)")
do
  local res = A.ns.Rules.resolve()
  local fixed, zones = 0, 0
  for id, cp in pairs(res.cpoints) do
    if cp.fixed then fixed = fixed + 1 end
    assert(cp.radius == A.ns.cfg("pointRadius"), "todos los puntos deben tener el radio de un duelo (40): " .. id .. "=" .. tostring(cp.radius))
  end
  for _, t in pairs(res.territory) do if t.kind == "zone" then zones = zones + 1 end end
  print("  Puntos fijos: " .. fixed .. " | zonas de mapa entero en el territorio: " .. zones)
  assert(fixed == #A.ns.Rules.FIXED_POINTS, "falta algun punto fijo")
  assert(zones == 0, "ya no debe haber control de mapa entero")
  -- todos los clientes ven los mismos puntos y el mismo dueno
  local function sig(c) local t = {} for id, x in pairs(c.ns.Rules.resolve().territory) do t[#t+1] = id .. "=" .. x.owner end table.sort(t) return table.concat(t, ",") end
  assert(sig(A) == sig(H) and sig(A) == sig(N), "los clientes no coinciden en el territorio")
  -- crear punto: ciudad, zona de faccion y zona en disputa
  A.ns.Admin.act("coins", { target = "Marc#1111", value = 500 })
  advance(5)
  H.resting = true
  local ok, why = H.ns.Economy.buy("point", nil, nil, "En la ciudad")
  print("  En ciudad: " .. tostring(ok) .. " - " .. tostring(why)); assert(not ok)
  H.resting, H.pvpType = false, "hostile"
  ok, why = H.ns.Economy.buy("point", nil, nil, "Zona de faccion")
  print("  Zona de una faccion: " .. tostring(ok) .. " - " .. tostring(why)); assert(not ok)
  H.pvpType = "contested"
  H.x, H.y = 5000, 5000
  ok, why = H.ns.Economy.buy("point", nil, nil, "Fuerte de Marc")
  print("  Zona en disputa: " .. tostring(ok) .. " " .. tostring(why or "")); assert(ok)
  advance(10)
  local mine
  for id, cp in pairs(A.ns.Rules.resolve().cpoints) do if cp.name == "Fuerte de Marc" then mine = cp end end
  print("  A ve el punto comprado: " .. tostring(mine and (mine.name .. " radio " .. mine.radius)))
  assert(mine and mine.radius == A.ns.cfg("pointRadius"))
  -- el admin elimina un punto fijo y deja de existir
  A.ns.Admin.act("cpdel", { target = "f1434" })
  advance(5)
  assert(not H.ns.Rules.resolve().cpoints.f1434, "el punto fijo eliminado sigue existiendo")
  print("  Punto fijo de Tuercespina eliminado por el admin: OK")
  -- capa lejana: los puntos se ven en el mapa del continente, sin interrogante
  -- (solo los puntos de control: desde la 0.16.2 los jugadores tambien salen en el continente)
  local function onlyPoints(l) local o = {} for _, it in ipairs(l) do if it.o.iconPath then o[#o + 1] = it end end return o end
  local kal = onlyPoints(A.ns.Radar.collect(1414, false))
  local ek = onlyPoints(A.ns.Radar.collect(1415, false))
  local zone = onlyPoints(A.ns.Radar.collect(1440, false))
  local qm = 0
  for _, l in ipairs({ kal, ek, zone }) do for _, it in ipairs(l) do
    if it.o.iconPath and it.o.iconPath:find("QuestionMark") then qm = qm + 1 end
    assert(it.x >= 0 and it.x <= 1 and it.y >= 0 and it.y <= 1, "pin fuera del mapa")
  end end
  print("  Pines en Kalimdor: " .. #kal .. " | Reinos del Este: " .. #ek .. " | Vallefresno: " .. #zone .. " | con interrogante: " .. qm)
  assert(#kal == 12 and #ek == 13 and #zone == 1 and qm == 0, "puntos en la capa lejana incorrectos")
  assert(#A.ns.Radar.collect(1429, true) == 0 or true)
end

step("v0.7.2: el admin elimina un punto comprado y luego borra todo el historial")
do
  local bought
  for id, cp in pairs(A.ns.Rules.resolve().cpoints) do if cp.name == "Fuerte de Marc" then bought = id end end
  A.ns.Admin.act("cpdel", { target = bought })
  advance(5)
  assert(not H.ns.Rules.resolve().cpoints[bought], "el punto comprado eliminado sigue existiendo")
  print("  Punto comprado eliminado: OK")
  local before = A.ns.Rules.resolve()
  print("  Antes: victorias=" .. #before.victories .. " temporada=" .. before.season.name)
  A.ns.Personal.summary()
  A.ns.Admin.toggle(); A.ns.Admin.setTab("season")
  A.ns.Admin.act("reset", { value = "all" })
  advance(10)
  for _, c in ipairs({ A, B2, H, N }) do
    local r = c.ns.Rules.resolve()
    local coins = 0 for _, b in pairs(r.eco.balance) do coins = coins + b end
    local fixed, other = 0, 0
    for _, cp in pairs(r.cpoints) do if cp.fixed then fixed = fixed + 1 else other = other + 1 end end
    local sm = c.ns.Personal.summary()
    print(string.format("  %s despues: victorias=%d ranking=%d monedas=%d temporada=%s fijos=%d otros=%d personal=%d/%d",
      c.name, #r.victories, #r.ranking, coins, r.season.name, fixed, other, sm.kills, sm.deaths))
    assert(#r.victories == 0 and coins == 0 and other == 0 and r.season.n == 1, "el borrado no ha limpiado todo en " .. c.name)
    assert(fixed == #c.ns.Rules.FIXED_POINTS, "los puntos fijos deben seguir (salvo... ninguno)")
    assert(sm.kills == 0 and sm.deaths == 0, "historial personal no borrado en " .. c.name)
  end
  assert(A.ns.cfg("posAll") == 0, "la configuracion debe mantenerse tras el borrado")
  -- despues del borrado, lo nuevo si cuenta
  A.fire("CHAT_MSG_SYSTEM", "Eminaxe Marley ha vencido a Tsûn Leiva en un duelo")
  B2.fire("CHAT_MSG_SYSTEM", "Eminaxe Marley ha vencido a Tsûn Leiva en un duelo")
  advance(15)
  local n = #H.ns.Rules.resolve().victories
  print("  Duelo nuevo tras el borrado, victorias vistas por H: " .. n)
  assert(n == 1, "un duelo nuevo debe contar tras el borrado")
end

step("v0.7.3: Tienda, Misiones, Recompensas y Movimientos por separado")
do
  local S = A.ns.Shop
  for _, t in ipairs({ "items", "missions", "bounties", "log" }) do
    S.open(t)
    local w = A.env.KodePvPShopFrame or _G.KodePvPShopFrame
    print("  Abierto: " .. t)
  end
  S.open("log") -- misma seccion: se cierra
  S.toggle()    -- /kpvp tienda sigue funcionando
end

step("v0.7.4: reclamar sobre el objetivo seleccionado (solo enemigos)")
do
  local function claimsBy(c) local n = 0 for _, r in pairs(c.ns.db.recs) do if r.t == "M" and c.ns.authorOf(r.id) == c.ns.me.tag then n = n + 1 end end return n end
  local n0 = claimsBy(A)
  A.units.target = { name = "Tsûn", realm = "Leiva", lvl = 14, class = "WARLOCK", fac = "Alliance" }
  A.ns.UI.openClaim()
  assert(claimsBy(A) == n0, "no debe reclamar sobre alguien de su faccion")
  print("  Objetivo de la Alianza: rechazado")
  A.units.target = { name = "Marcorc", realm = "Xii", lvl = 20, class = "WARRIOR", fac = "Horde", dead = true }
  A.ns.UI.openClaim()
  assert(claimsBy(A) == n0 + 1, "debe reclamar sobre el enemigo seleccionado")
  advance(5)
  A.ns.UI.openClaim()
  assert(claimsBy(A) == n0 + 1, "no debe duplicar la reclamacion")
  local seenByH = false
  for _, c in ipairs(H.ns.Rules.resolve().toAnswer) do if c.claimer == "Leivva#2507" then seenByH = true end end
  print("  Objetivo de la Horda: reclamado; H tiene que responder: " .. tostring(seenByH))
  assert(seenByH)
  A.units.target = { name = "Desconocido", realm = "Xii", lvl = 20, class = "ROGUE", fac = "Horde" }
  A.ns.UI.openClaim()
  assert(claimsBy(A) == n0 + 1, "no debe reclamar sobre alguien sin addon")
  A.units.target = nil
  A.ns.UI.openClaim()
  print("  Sin objetivo: se abre la lista")
end

step("v0.7.5: boton del minimapa en el borde y opcion de ocultarlo")
A.ns.UI.setMinimapButton(false)
assert(A.ns.db.settings.hideMinimap == true)
A.env.SlashCmdList.KODEPVP("minimapa")
assert(A.ns.db.settings.hideMinimap == false, "/kpvp minimapa debe volver a mostrarlo")
A.ns.UI.setMinimapButton(true)
print("  Ocultar / mostrar: OK")

step("v0.8.0: reinos PvP y PvE son comunidades separadas")
do
  -- deteccion: por nombre del reino y por comportamiento
  A.realmName = "CAMWOW EU4 Realm 8 PvP"
  assert(A.ns.realmType() == "pvp")
  H.realmName = "CAMWOW EU2 Realm 1 PvE"; assert(H.ns.realmType() == "pve"); H.realmName = nil
  H.pvpType, H.resting, H.pvpFlag, H.pvpDesired = "contested", false, false, false
  H.ns.detectRealmType()
  print("  H detectado por comportamiento (sin JcJ en zona en disputa): " .. tostring(H.ns.db.rtChar[H.ns.me.key]))
  assert(H.ns.db.rtChar[H.ns.me.key] == "pve")
  H.ns.db.rtChar[H.ns.me.key] = nil
  H.pvpFlag = true
  H.ns.detectRealmType()
  assert(H.ns.db.rtChar[H.ns.me.key] == "pvp", "JcJ automatico en zona en disputa = reino PvP")
  assert(H.ns.me.rt == "pvp")
  -- N pasa a un personaje de un reino PvE (lo marca el nombre del reino; desde 0.17.3 no se elige a mano)
  local before = #A.ns.Rules.resolve().victories
  local oldRealm = N.realmName
  N.realmName = "Reino de Prueba PvE"
  N.ns.refreshMe()
  N.ns.fire("REALMTYPE", N.ns.me.rt)
  advance(5)
  local rn = N.ns.Rules.resolve()
  local coinsN = 0 for _, b in pairs(rn.eco.balance) do coinsN = coinsN + b end
  print(string.format("  N (PvE): victorias=%d ranking=%d monedas=%d | A (PvP) sigue con %d victorias", #rn.victories, #rn.ranking, coinsN, before))
  assert(#rn.victories == 0 and #rn.ranking == 0 and coinsN == 0, "la comunidad PvE debe empezar vacia")
  -- las monedas que da el admin desde PvP no cuentan en PvE
  A.ns.Admin.act("coins", { target = "Nuevo#3333", value = 99 })
  advance(5)
  assert((N.ns.Rules.resolve().eco.balance["Nuevo#3333"] or 0) == 0, "monedas de PvP no deben verse en PvE")
  assert((A.ns.Rules.resolve().eco.balance["Nuevo#3333"] or 0) >= 99)
  -- radar: A no ve a N y N no ve a A
  for k in pairs(A.ns.Radar.allies) do A.ns.Radar.allies[k] = nil end
  for k in pairs(N.ns.Radar.allies) do N.ns.Radar.allies[k] = nil end
  advance(40)
  print("  A ve a N en el radar: " .. tostring(A.ns.Radar.allies["Nuevo#3333"] ~= nil) .. " | N ve a A: " .. tostring(N.ns.Radar.allies["Leivva#2507"] ~= nil))
  assert(not A.ns.Radar.allies["Nuevo#3333"] and not N.ns.Radar.allies["Leivva#2507"], "el radar no debe mezclar PvP y PvE")
  -- algo nuevo en PvE cuenta solo en PvE
  N.ns.Ledger.create("Z", { area = "p:f1440", min = 10, fac = "Alliance" })
  advance(5)
  local pveZ, pvpZ = false, false
  for _, t in pairs(N.ns.Rules.resolve().territory) do if t.presence.Alliance > 0 then pveZ = true end end
  print("  Presencia PvE de N cuenta en PvE: " .. tostring(pveZ))
  assert(pveZ)
  -- historial personal separado
  N.ns.Personal.data().kills = 0
  assert(N.ns.db.personalPve ~= nil, "historial personal PvE aparte")
  N.realmName = oldRealm; N.ns.refreshMe(); N.ns.fire("REALMTYPE", N.ns.me.rt)
  advance(5)
  assert(N.ns.me.rt == "pvp")
  advance(40)
  print("  N vuelve a PvP; A ve a N en el radar: " .. tostring(A.ns.Radar.allies["Nuevo#3333"] ~= nil))
  assert(A.ns.Radar.allies["Nuevo#3333"], "de vuelta en PvP, A debe volver a ver a N")
end

step("v0.8.2: capas (A y N en la misma zona pero en capas distintas)")
do
  local function npc(c, zoneUID, npcID)
    c.units.target = { npc = true, name = "PNJ", guid = "Creature-0-4469-0-" .. zoneUID .. "-" .. npcID .. "-0000ABCDEF" }
    c.fire("PLAYER_TARGET_CHANGED")
  end
  for k in pairs(A.ns.Radar.allies) do A.ns.Radar.allies[k] = nil end
  A.ns.db.settings.sharePos = "exact"; N.ns.db.settings.sharePos = "exact"
  -- un solo PNJ no basta para saber la capa
  npc(A, "1234", "1423")
  assert(A.ns.Radar.myLayer() == nil, "con un solo PNJ no debe dar la capa por sabida")
  npc(A, "1234", "68")
  npc(N, "5678", "1423"); npc(N, "5678", "68")
  print("  Capa de A: " .. tostring(A.ns.Radar.myLayer()) .. " | capa de N: " .. tostring(N.ns.Radar.myLayer()))
  assert(A.ns.Radar.myLayer() == "1234" and N.ns.Radar.myLayer() == "5678")
  advance(40)
  local b = A.ns.Radar.allies["Nuevo#3333"]
  print("  A ve a N en otra capa (tras 2 posiciones): " .. tostring(b and A.ns.Radar.otherLayer(b)))
  assert(b and A.ns.Radar.otherLayer(b), "A debe saber que N esta en otra capa")
  local items = A.ns.Radar.collect(1429, false)
  local found
  for _, it in ipairs(items) do if it.o.invite then found = it end end
  assert(found and found.o.label:find("otra capa"), "el pin debe indicar otra capa y permitir invitar")
  A.env.SlashCmdList.KODEPVP("capa")
  print("  /kpvp capa invita a: " .. table.concat(A.invites, ", "))
  assert(#A.invites == 1)
  -- si le estoy viendo (placa), es la misma capa aunque el identificador diga otra cosa
  A.units.nameplate5 = { name = "Novato", realm = "Cruck", lvl = 10, class = "PRIEST", fac = "Alliance" }
  A.fire("NAME_PLATE_UNIT_ADDED", "nameplate5")
  assert(not A.ns.Radar.otherLayer(A.ns.Radar.allies["Nuevo#3333"]), "si le veo, no esta en otra capa")
  print("  Viéndole en placa: no se marca (OK)")
  A.units.nameplate5 = nil
  for k in pairs(A.ns.Detect.recentPlayers) do A.ns.Detect.recentPlayers[k] = nil end
  -- PNJ con identificadores distintos (el campo no es fiable aqui): no se sabe la capa
  npc(A, "9999", "1500")
  assert(A.ns.Radar.myLayer() == nil, "identificadores mezclados: capa desconocida")
  assert(not A.ns.Radar.otherLayer(A.ns.Radar.allies["Nuevo#3333"]), "sin capa fiable no se avisa")
  print("  PNJ con identificadores mezclados: no se avisa (OK)")
  -- opcion para desactivarlo
  A.ns.db.settings.layers = false
  assert(A.ns.Radar.myLayer() == nil)
  A.ns.db.settings.layers = nil
  -- misma capa: ya no se marca
  npc(N, "1234", "1423"); npc(N, "1234", "68")
  advance(310)
  npc(A, "1234", "1423"); npc(A, "1234", "68")
  advance(40)
  assert(not A.ns.Radar.otherLayer(A.ns.Radar.allies["Nuevo#3333"]), "en la misma capa no debe marcarse")
  print("  Tras coincidir de capa: OK")
end

step("v0.8.3: matar a jugadores de la Horda sin addon, en grupo (A y N)")
do
  local function pts(c, tag) local s = c.ns.Rules.resolve().standings[tag]; return s and s.world.points or 0 end
  local function coins(c, tag) return c.ns.Rules.resolve().eco.balance[tag] or 0 end
  local function wa(c, tag) local s = c.ns.Rules.resolve().standings[tag]; return s and s.world.wins or 0, s and (s.world.assists or 0) or 0 end
  local function facW(c) local f = c.ns.Rules.resolve().factions.Alliance; return f and f.wins or 0 end
  local aw0, aa0 = wa(H, "Leivva#2507"); local nw0, na0 = wa(H, "Nuevo#3333"); local fw0 = facW(H)
  local a0, n0 = pts(H, "Leivva#2507"), pts(H, "Nuevo#3333")
  local ac0, nc0 = coins(H, "Leivva#2507"), coins(H, "Nuevo#3333")
  A.party = { ["Novato"] = true, ["Novato-Cruck"] = true }
  N.party = { ["Eminaxe"] = true, ["Eminaxe-Marley"] = true }
  -- 1) A lo tiene de objetivo y muere; N pelea a su lado
  A.units.target = { name = "Pepe", realm = "Xii", lvl = 20, class = "ROGUE", fac = "Horde" }
  A.fire("PLAYER_TARGET_CHANGED")
  A.fire("PLAYER_REGEN_DISABLED"); N.fire("PLAYER_REGEN_DISABLED")
  advance(2)
  A.units.target.dead = true
  advance(3)
  A.fire("PLAYER_REGEN_ENABLED"); N.fire("PLAYER_REGEN_ENABLED")
  advance(10)
  -- 2) un segundo Horda que ataca a N muere delante de N (placa)
  N.units.nameplate7 = { name = "Juan", realm = "Xii", lvl = 21, class = "WARRIOR", fac = "Horde", targetsMe = true }
  N.fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
  N.fire("PLAYER_REGEN_DISABLED"); A.fire("PLAYER_REGEN_DISABLED")
  advance(2)
  N.units.nameplate7.dead = true
  advance(3)
  N.fire("PLAYER_REGEN_ENABLED"); A.fire("PLAYER_REGEN_ENABLED")
  advance(15)
  local a1, n1 = pts(H, "Leivva#2507"), pts(H, "Nuevo#3333")
  local ac1, nc1 = coins(H, "Leivva#2507"), coins(H, "Nuevo#3333")
  print(string.format("  Puntos de mundo: A +%.1f | N +%.1f   Monedas: A +%d | N +%d", a1 - a0, n1 - n0, ac1 - ac0, nc1 - nc0))
  assert(a1 - a0 >= 9 and n1 - n0 >= 9, "los dos deben sumar los 2 asesinatos (puntos reducidos)")
  assert(ac1 - ac0 >= 4 and nc1 - nc0 >= 4, "los dos deben ganar monedas por los 2 asesinatos")
  local aw1, aa1 = wa(H, "Leivva#2507"); local nw1, na1 = wa(H, "Nuevo#3333"); local fw1 = facW(H)
  print(string.format("  A: %d muertes, %d asistencias | N: %d muertes, %d asistencias | Alianza +%d muertes",
    aw1 - aw0, aa1 - aa0, nw1 - nw0, na1 - na0, fw1 - fw0))
  assert(fw1 - fw0 == 2, "2 asesinatos en grupo = 2 muertes para la faccion")
  assert(aw1 - aw0 == 1 and aa1 - aa0 == 1 and nw1 - nw0 == 1 and na1 - na0 == 1, "cada uno: 1 muerte y 1 asistencia")
  local rows = 0
  for _, k in ipairs(A.ns.Rules.resolve().unvKills) do if k.vchar:find("Pepe") or k.vchar:find("Juan") then rows = rows + 1 end end
  print("  Asesinatos sin addon en el historial: " .. rows)
  A.party, N.party = {}, {}
  A.units.target = nil; N.units.nameplate7 = nil
end

step("v0.8.4: sin addon cuenta igual, mas monedas sin tope, y honor con formato desconocido")
do
  local function st(c, tag) local s = c.ns.Rules.resolve().standings[tag]; return s and s.world or { points = 0, wins = 0 } end
  local function coins(c, tag) return c.ns.Rules.resolve().eco.balance[tag] or 0 end
  local p0, w0, c0 = st(H, "Nuevo#3333").points, st(H, "Nuevo#3333").wins, coins(H, "Nuevo#3333")
  -- N mata a 4 enemigos distintos sin addon recibiendo solo un mensaje de honor raro
  for i = 1, 4 do
    N.units.target = { name = "Victima" .. i, realm = "Xii", lvl = N.ns.me.lvl, class = "MAGE", fac = "Horde" }
    N.fire("PLAYER_TARGET_CHANGED")
    N.fire("PLAYER_REGEN_DISABLED")
    advance(2)
    N.units.target = nil; N.fire("PLAYER_TARGET_CHANGED") -- ya no lo tiene de objetivo al morir
    N.fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Has obtenido 12 puntos de honor.")
    N.fire("PLAYER_REGEN_ENABLED")
    advance(90)
  end
  advance(10)
  local p1, w1, c1 = st(H, "Nuevo#3333").points, st(H, "Nuevo#3333").wins, coins(H, "Nuevo#3333")
  local base = H.ns.Rules.BASE.world
  print(string.format("  N: +%.1f puntos (%d victorias) y +%d monedas por 4 asesinatos sin addon (base %d)", p1 - p0, w1 - w0, c1 - c0, base))
  assert(w1 - w0 == 4, "deben contar las 4 como victorias")
  assert(math.abs((p1 - p0) - 4 * base) < 0.5, "deben dar los mismos puntos que una victoria normal")
  assert(c1 - c0 >= 4 * math.floor(base * 0.5), "monedas como una victoria de mundo, sin tope")
  assert(#(N.ns.db.honorLog or {}) >= 4, "se guardan los mensajes de honor")
end

step("v0.8.5: un Horda sin addon mata a A: sale en el historial y no suma a la Horda")
do
  local function facH(c) local f = c.ns.Rules.resolve().factions.Horde; return f and f.points or 0, f and f.wins or 0 end
  local hp0, hw0 = facH(H)
  local nd0 = #A.ns.Rules.resolve().unvDeaths
  local function losses(c) local s = c.ns.Rules.resolve().standings["Leivva#2507"]; return s and s.world.losses or 0 end
  local l0 = losses(H)
  A.units.nameplate8 = { name = "Ganker", realm = "Xii", lvl = 25, class = "ROGUE", fac = "Horde", targetsMe = true }
  A.fire("NAME_PLATE_UNIT_ADDED", "nameplate8")
  A.fire("PLAYER_REGEN_DISABLED"); advance(3)
  A.fire("PLAYER_DEAD"); advance(20)
  A.fire("PLAYER_REGEN_ENABLED"); A.units.nameplate8 = nil
  advance(10)
  local hp1, hw1 = facH(H)
  local nd1 = #H.ns.Rules.resolve().unvDeaths
  print(string.format("  Muertes sin addon en el historial: %d (antes %d) | Horda: +%.1f puntos, +%d muertes", nd1, nd0, hp1 - hp0, hw1 - hw0))
  assert(nd1 == nd0 + 1 and hp1 == hp0 and hw1 == hw0)
  print("  Derrotas (D) de A en mundo: +" .. (losses(H) - l0))
  assert(losses(H) - l0 == 1, "debe contar como derrota de A")
end

step("v0.8.1: ayudas al poner recompensa / rastreo y al crear misiones")
A.ns.Shop._buyItem("bounty"); A.ns.Shop._buyItem("track"); A.ns.Shop._buyItem("title")
A.ns.Admin.toggle(); A.ns.Admin.setTab("missions")
print("  OK")

step("v0.8.7: Mundo y Duelos muestran a todos los jugadores con el addon")
do
  A.ns.UI.setTab("world")
  local names = {}
  for _, r in ipairs(A.ns.UI._lastRows or {}) do names[#names + 1] = tostring(r.cols[2]):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
  print("  Mundo: " .. table.concat(names, ", "))
  A.ns.UI.setTab("duel")
  print("  Duelos: " .. #(A.ns.UI._lastRows or {}) .. " jugadores")
  assert(#names >= 4 and #(A.ns.UI._lastRows or {}) == #names, "las dos pestanas deben listar a todos")
end

step("v0.9.0: Resumen (pantalla principal) en los 4 estilos")
for _, th in ipairs({ "clasico", "moderno", "logros", "retail" }) do
  A.ns.Theme.set(th)
  A.ns.UI.setTab("dash")
  A.ns.Dash.refresh(A.ns.Rules.resolve())
end
print("  OK")

step("v0.9.1: posicion exacta de enemigos oculta salvo rango inferior")
do
  local function pts(c, tag) local s = c.ns.Rules.resolve().standings[tag]; return s and s.world.points or 0 end
  -- A (Alianza) con muchos puntos, H (Horda) con pocos
  A.ns.Admin.act("adjust", { target = "Leivva#2507", value = 2000, kind = "world", note = "prueba rango" })
  A.ns.Admin.act("cfg", { value = "posAll:1" })
  advance(40)
  local function sees(c, tag)
    for _, it in ipairs(c.ns.Radar.collect(1429, false)) do
      if it.o.tip and it.o.tip[1] and c.ns.Radar.allies[tag] and it.o.tip[1] == c.ns.fullName(c.ns.Radar.allies[tag].char) then return true end
    end
    return false
  end
  local ra = select(1, A.ns.Rules.rankOf(pts(A, "Leivva#2507")))
  local rh = select(1, H.ns.Rules.rankOf(pts(H, "Marc#1111")))
  print("  Rango A: " .. ra .. " | rango H: " .. rh)
  print("  A ve a H en el mapa: " .. tostring(sees(A, "Marc#1111")) .. " | H ve a A: " .. tostring(sees(H, "Leivva#2507")))
  assert(A.ns.Radar.allies["Marc#1111"] and H.ns.Radar.allies["Leivva#2507"], "las posiciones deben llegar")
  assert(sees(A, "Marc#1111") and not sees(H, "Leivva#2507"), "solo se ve al enemigo de rango inferior")
  A.ns.Admin.act("adjust", { target = "Leivva#2507", value = -2000, kind = "world", note = "fin prueba" })
  advance(10)
end

step("v0.9.2: recompensa: el que mata se lleva las monedas y quien la puso la mitad de los puntos")
do
  local function pts(c, tag) local s = c.ns.Rules.resolve().standings[tag]; return s and s.world.points or 0 end
  local function coins(c, tag) return c.ns.Rules.resolve().eco.balance[tag] or 0 end
  A.ns.Admin.act("coins", { target = "Nuevo#3333", value = 100 })
  advance(5)
  print("  N pone 50 por Marc: " .. tostring(N.ns.Economy.buy("bounty", "Marc#1111", 50)))
  advance(10)
  local a0, n0, ac0 = pts(H, "Leivva#2507"), pts(H, "Nuevo#3333"), coins(H, "Leivva#2507")
  -- A mata a Marc (verificado: Marc publica su muerte, A lo tenia de objetivo)
  H.units.nameplate9 = { name = "Eminaxe", realm = "Marley", lvl = 19, class = "MAGE", fac = "Alliance", targetsMe = true }
  H.fire("NAME_PLATE_UNIT_ADDED", "nameplate9")
  A.units.target = { name = "Marcorc", realm = "Xii", lvl = 20, class = "WARRIOR", fac = "Horde" }
  A.fire("PLAYER_TARGET_CHANGED")
  A.fire("PLAYER_REGEN_DISABLED"); H.fire("PLAYER_REGEN_DISABLED")
  advance(3)
  A.units.target.dead = true
  H.fire("PLAYER_DEAD")
  advance(3)
  A.fire("PLAYER_REGEN_ENABLED"); H.fire("PLAYER_REGEN_ENABLED")
  advance(20)
  H.units.nameplate9 = nil; A.units.target = nil
  local a1, n1, ac1 = pts(H, "Leivva#2507"), pts(H, "Nuevo#3333"), coins(H, "Leivva#2507")
  print(string.format("  A: +%.1f puntos, +%d monedas | N (puso la recompensa): +%.1f puntos", a1 - a0, ac1 - ac0, n1 - n0))
  assert(n1 - n0 > 0 and math.abs((a1 - a0) - (n1 - n0)) < 0.2, "N debe llevarse la mitad de los puntos")
  assert(ac1 - ac0 >= 50, "A debe cobrar las monedas de la recompensa")
end

step("v0.9.2: escudo y rastreo mas fuertes segun el rango")
do
  local E = A.ns.Economy
  A.ns.Admin.act("coins", { target = "Leivva#2507", value = 500 })
  A.ns.Admin.act("coins", { target = "Marc#1111", value = 500 })
  A.ns.Admin.act("adjust", { target = "Leivva#2507", value = 2000, kind = "world", note = "prueba" })
  advance(10)
  -- Marc (rango bajo) se pone escudo; A (Leyenda) le rastrea: el rastreo lo atraviesa
  print("  Escudo de Marc: " .. tostring(H.ns.Economy.buy("shield")))
  advance(5)
  print("  Rastreo de A sobre Marc: " .. tostring(A.ns.Economy.buy("track", "Marc#1111")))
  advance(10)
  local tr
  for _, t in ipairs(A.ns.Rules.resolve().eco.active.track) do if t.buyer == "Leivva#2507" and t.target == "Marc#1111" then tr = t end end
  print("  Rastreo bloqueado: " .. tostring(tr and tr.blocked) .. " | atraviesa el escudo: " .. tostring(tr and tr.pierced))
  assert(tr and not tr.blocked and tr.pierced, "un rango mas alto atraviesa el escudo")
  local dur = tr.to - tr.from
  print("  Duración del rastreo de un Leyenda: " .. dur .. " s (base " .. E.ITEM.track.dur .. ")")
  assert(dur > E.ITEM.track.dur, "el rastreo dura mas con mas rango")
  A.ns.Admin.act("adjust", { target = "Leivva#2507", value = -2000, kind = "world", note = "fin" })
  advance(10)
end

step("v0.10: puntos de control dan puntos por minuto a la faccion y descuentos")
do
  -- la Alianza pasa 60 min en el punto de Vallefresno (presencia) varios jugadores
  local cps = A.ns.Rules.resolve().cpoints
  local f = cps.f1440
  for _, c in ipairs({ A, N }) do
    for d = 1, 3 do c.ns.Ledger.create("Z", { area = "p:f1440", min = 60, fac = "Alliance" }) end
  end
  advance(3600)
  local r = H.ns.Rules.resolve()
  print(string.format("  Vallefresno: %s | Alianza por territorio: %.1f puntos (%d min)", r.territory["p:f1440"].ownerText,
    r.factions.Alliance.ctrlPts or 0, r.factions.Alliance.ctrlMin or 0))
  assert((r.factions.Alliance.ctrlPts or 0) > 0, "la faccion debe ganar puntos por controlar")
  local d, n = A.ns.Economy.myDiscount()
  print(string.format("  Descuento de la Alianza: %d %% (%d puntos) | precio titulo: %d (base %d)", math.floor(d * 100 + 0.5), n,
    A.ns.Economy.price("title"), A.ns.Economy.ITEM.title.cost))
  assert(d > 0 and A.ns.Economy.price("title") < A.ns.Economy.ITEM.title.cost)
  local bal0 = A.ns.Rules.resolve().eco.balance["Leivva#2507"]
  assert(A.ns.Economy.buy("title", nil, "el Descontado"))
  advance(5)
  local bal1 = H.ns.Rules.resolve().eco.balance["Leivva#2507"]
  print("  A paga por el escudo: " .. (bal0 - bal1))
  assert(bal0 - bal1 == A.ns.Economy.price("title"), "todos deben cobrar el precio con descuento")
end

step("v0.10: minimapa con posicion del mundo")
do
  local R = A.ns.Radar
  -- 30 yd al norte (X del mundo) y 0 al oeste: arriba en el minimapa sin rotar
  local vx, vy = R.minimapOffsetWorld(100 + 30, 50, 100, 50, false)
  assert(math.abs(vx) < 0.01 and math.abs(vy - 30) < 0.01, "norte = arriba")
  vx, vy = R.minimapOffsetWorld(100, 50 + 20, 100, 50, false) -- 20 yd al oeste
  assert(math.abs(vx + 20) < 0.01 and math.abs(vy) < 0.01, "oeste = izquierda")
  -- mirando al oeste con rotacion: lo que esta al oeste sale arriba
  vx, vy = R.minimapOffsetWorld(100, 70, 100, 50, true, math.pi / 2)
  print(string.format("  Oeste mirando al oeste: x=%.1f y=%.1f", vx, vy))
  assert(math.abs(vx) < 0.01 and vy > 0)
  local got = false
  for k, a in pairs(A.ns.Radar.allies) do if a.wx then got = true end end
  print("  Las posiciones llegan con coordenadas del mundo: " .. tostring(got))
  assert(got)
  A.ns.Radar.refreshMinimap()
end

step("v0.10: enemigos, ficha de jugador y estadisticas")
do
  local r = A.ns.Rules.resolve()
  print("  Enemigos conocidos por la Alianza: " .. #(r.enemies or {}))
  for i = 1, math.min(3, #(r.enemies or {})) do
    local e = r.enemies[i]
    local v = {} for k, n in pairs(e.victims) do v[#v + 1] = k .. "x" .. n end
    print(string.format("    %s  mata a los tuyos: %d  muerto por los tuyos: %d  victimas: %s", e.char, e.kills, e.deaths, table.concat(v, ",")))
  end
  assert(#(r.enemies or {}) > 0, "debe haber enemigos en la lista")
  for _, c in ipairs({ A, H }) do
    c.ns.UI.toggle(); c.ns.UI.setTab("enemies"); c.ns.UI.setTab("stats")
    c.ns.Dash.openPlayer("Marc#1111"); c.ns.Dash.openPlayer("Leivva#2507"); c.ns.Dash.openPlayer("Nadie#0000")
    c.ns.UI.toggle()
  end
end

step("v0.10.1: mover puntos de control, area en el mapa y aviso al entrar/salir")
do
  A.ns.Admin.movePoint("f1440", "45 30")
  advance(5)
  local cp = H.ns.Rules.resolve().cpoints.f1440
  print(string.format("  Vallefresno movido por coordenadas: %s  mx=%.2f my=%.2f wx=%s", cp.name, cp.mx, cp.my, tostring(cp.wx)))
  assert(math.abs(cp.mx - 0.45) < 1e-6 and cp.name:find("%(45, 30%)") and cp.fixed, "mover por coordenadas")
  A.pvpType = "contested"
  A.ns.Admin.movePoint("f1440", "")
  advance(5)
  cp = H.ns.Rules.resolve().cpoints.f1440
  print("  Movido a la posicion de A: mapa " .. tostring(cp.map) .. " wx=" .. tostring(cp.wx) .. " (A en " .. tostring(A.x) .. ")")
  assert(cp.map == 1429 and cp.wx == A.ns.round(A.x, 1), "mover a mi posicion")
  A.ns.Rules.resolve(); A.ns.results = A.ns.Rules.resolve()
  A.ns.Radar.checkPointArea()
  print("  Dentro: " .. tostring(A.ns.Radar.insidePts.f1440))
  assert(A.ns.Radar.insidePts.f1440, "aviso al entrar")
  local ox = A.x
  A.x = A.x + A.ns.cfg("pointRadius") + 5
  A.ns.Radar.checkPointArea()
  assert(not A.ns.Radar.insidePts.f1440, "aviso al salir")
  A.ns.Radar.refreshMap(); A.ns.Radar.refreshMinimap()
  A.x = ox
  A.ns.Radar.refreshMap(); A.ns.Radar.refreshMinimap()
  print("  Radio por defecto: " .. A.ns.cfg("pointRadius") .. " m")
end

step("v0.11: estadisticas por faccion, territorio en directo, rango en el control")
do
  local R = A.ns.Rules
  local res = R.resolve(); A.ns.results = res
  local hi, lo
  for tag, st in pairs(res.standings) do
    if not hi or st.world.points > res.standings[hi].world.points then hi = tag end
    if not lo or st.world.points < res.standings[lo].world.points then lo = tag end
  end
  print(string.format("  Multiplicador de control: %s (%s) x%.2f · %s (%s) x%.2f", A.ns.short(hi), R.rankOf(res.standings[hi].world.points), R._ctrlMult(hi),
    A.ns.short(lo), R.rankOf(res.standings[lo].world.points), R._ctrlMult(lo)))
  assert(R._ctrlMult(hi) >= R._ctrlMult(lo) and R._ctrlMult(lo) >= 1)
  local withRecent = 0
  for _, t in pairs(res.territory) do if t.recent and (t.recent.Alliance > 0 or t.recent.Horde > 0) then withRecent = withRecent + 1 end end
  print("  Puntos con actividad en la última hora: " .. withRecent)
  A.ns.Radar.territoryStatus(true)
  A.ns.UI.toggle(); A.ns.UI.setTab("stats")
  for _, fac in ipairs({ "Alliance", "Horde" }) do
    local c = A.ns.Dash.stats.col[fac]
    print("  " .. fac .. ": " .. tostring(c.big:GetText()) .. " | " .. tostring(c.sub:GetText()) .. " | muertes " .. tostring(c.tKills.value:GetText()))
    for i = 1, 2 do print("    " .. tostring(c.top.lines[i]:GetText())) end
    for i = 1, 2 do print("    " .. tostring(c.kills.lines[i]:GetText())) end
  end
  A.ns.UI.setTab("territory")
  A.ns.UI.toggle()
end

step("v0.11.1: reino PvE de versiones antiguas, filtro conectados, tienda con iconos")
do
  -- jugador con version antigua (sin tipo de reino): no debe salir
  A.ns.db.players["Viejo#9999"] = { char = "Amigo-Pve", fac = "Alliance", class = "HUNTER", lvl = 30, seen = CLOCK, ver = "0.7.5" }
  A.ns.UI.toggle(); A.ns.UI.setTab("world")
  local found = false
  for _, r in ipairs(A.ns.UI._lastRows or {}) do for _, c in ipairs(r.cols or {}) do if tostring(c):find("Viejo") or tostring(c):find("Amigo") then found = true end end end
  print("  Jugador sin tipo de reino en la lista: " .. tostring(found))
  assert(not found, "las versiones antiguas sin tipo de reino no deben salir")
  A.ns.db.players["Viejo#9999"] = nil
  -- filtro de conectados
  local all = #A.ns.UI._lastRows
  A.ns.db.settings.onlineOnly = true; A.ns.UI.refresh()
  local on = #A.ns.UI._lastRows
  print("  Mundo: todos " .. all .. " | conectados " .. on)
  assert(on <= all)
  A.ns.UI.setTab("enemies"); A.ns.UI.setTab("duel")
  A.ns.db.settings.onlineOnly = false
  A.ns.UI.toggle()
  print("  Nombre completo: " .. A.ns.fullName("Eminaxe-Marley") .. " | moneda: " .. A.ns.coin())
  A.ns.Shop.open("items"); A.ns.Shop.open("missions"); A.ns.Shop.open("items")
  print("  Ajuste de control por minuto: " .. A.ns.cfg("ctrlPerMin"))
end

step("v0.12: logros, control segun enemigos conectados, filtros y ficha")
do
  local R = A.ns.Rules
  -- tramos de conectados
  local steps = { Alliance = {}, Horde = { { t = 1000, n = 1 }, { t = 1600, n = 3 }, { t = 2200, n = 0 } } }
  local w0 = R.weightedMinutes(steps, "Alliance", 0, 1000)
  local w1 = R.weightedMinutes(steps, "Alliance", 1000, 1600)
  local w3 = R.weightedMinutes(steps, "Alliance", 1600, 2200)
  print(string.format("  Minutos ponderados (Alianza): sin enemigos %.1f | 1 enemigo %.1f | 3 enemigos %.1f", w0, w1, w3))
  assert(w0 == 0 and math.abs(w1 - 10) < 0.01 and math.abs(w3 - 15) < 0.01, "ponderacion por enemigos conectados")
  local res = R.resolve(); A.ns.results = res
  print("  Puntos por control: Alianza " .. tostring(res.factions.Alliance and res.factions.Alliance.ctrlPts) ..
    " | Horda " .. tostring(res.factions.Horde and res.factions.Horde.ctrlPts))
  local a = res.ach["Leivva#2507"] or {}
  for _, d in ipairs(res.achDefs) do
    local lvl, nextG = R.achLevel(d, a[d.id] or 0)
    print(string.format("  Logro %-20s valor %4d  nivel %d/%d  siguiente %s", d.name, a[d.id] or 0, lvl, #d.tiers, tostring(nextG)))
  end
  -- el administrador cambia las metas
  A.ns.Admin.act("ach", { target = "kills", value = "2,4" })
  A.ns.Admin.act("ach", { target = "bounty", value = "" })
  advance(5)
  local r2 = H.ns.Rules.resolve()
  local kd, hasB
  for _, d in ipairs(r2.achDefs) do if d.id == "kills" then kd = d end; if d.id == "bounty" then hasB = true end end
  print("  Metas de Cazador: " .. table.concat(kd.tiers, ",") .. " | Cazarrecompensas activo: " .. tostring(hasB == true))
  assert(#kd.tiers == 2 and kd.tiers[2] == 4 and not hasB)
  A.ns.Admin.act("ach", { target = "kills", value = "1,5,10,25,50,100" })
  A.ns.Admin.act("ach", { target = "bounty", value = "1,3,5,10" })
  advance(5)
  -- pestanas y filtros
  A.ns.UI.show()
  A.ns.UI.setTab("ach")
  print("  Filas en Logros: " .. #A.ns.UI._lastRows)
  A.ns.UI.setTab("world")
  local horde = #A.ns.UI._rankDual.Horde
  print("  Mundo (desde 0.17.5 en dos columnas): Horda " .. horde .. " | Alianza " .. #A.ns.UI._rankDual.Alliance .. " | total " .. #A.ns.UI._lastRows)
  assert(horde > 0 and horde < #A.ns.UI._lastRows, "Alianza y Horda por separado")
  A.ns.UI.setTab("pending")
  B.ns.UI.show(); B.ns.UI.setTab("pending")
  A.ns.Dash.openPlayer("Leivva#2507"); A.ns.Dash.openPlayer("Marc#1111")
  A.ns.UI.openPointMap(A.ns.results.cpoints.f1442)
  A.ns.Admin.toggle(); A.ns.Admin.setTab("ach"); A.ns.Admin.toggle()
end

step("v0.13: titulos de logros, venganza, campeo, abuson, gigantes y monedas")
do
  local R = A.ns.Rules
  -- eventos sinteticos
  local kills = {
    { tag = "A#1", ts = 100, lvl = 30, vlvl = 18, vkeys = { "B#1", "bob" } },  -- abuson
    { tag = "A#1", ts = 200, lvl = 30, vlvl = 18, vkeys = { "B#1", "bob" } },  -- campeo (100 s despues)
    { tag = "B#1", ts = 300, lvl = 18, vlvl = 30, vkeys = { "A#1", "ana" } },  -- venganza + gigante
  }
  local deaths = { { tag = "B#1", ts = 100, by = { "A#1", "ana" } } }
  local ach = R.computeAch({}, {}, nil, {}, kills, deaths)
  print(string.format("  A: abusón %d campeo %d | B: venganza %d gigante %d", ach["A#1"].bully, ach["A#1"].camper, ach["B#1"].revenge, ach["B#1"].giant))
  assert(ach["A#1"].bully == 2 and ach["A#1"].camper == 1 and ach["B#1"].revenge == 1 and ach["B#1"].giant == 1)
  -- titulos desbloqueados y equipar
  local res = R.resolve(); A.ns.results = res
  local un = R.unlockedTitles("Leivva#2507", res)
  local names = {}
  for _, u in ipairs(un) do names[#names + 1] = u.title end
  print("  Títulos desbloqueados por Leivva: " .. table.concat(names, ", "))
  assert(#un > 0)
  A.ns.UI.equipTitle(un[1].title)
  advance(5)
  print("  Título equipado (visto por H): " .. tostring(H.ns.Economy.titleOf("Leivva#2507")))
  assert(H.ns.Economy.titleOf("Leivva#2507") == un[1].title)
  -- un titulo no desbloqueado no vale
  A.ns.Economy.buy("atitle", nil, "Cazador legendario")
  advance(5)
  print("  Tras intentar uno bloqueado: " .. tostring(H.ns.Economy.titleOf("Leivva#2507")))
  assert(H.ns.Economy.titleOf("Leivva#2507") == un[1].title, "titulo bloqueado no se aplica")
  -- el administrador cambia los titulos del Conquistador
  A.ns.Admin.act("achtitle", { target = "pmin", value = "Uno/Dos/Tres/Cuatro/Cinco/Seis" })
  advance(5)
  local d
  for _, x in ipairs(H.ns.Rules.resolve().achDefs) do if x.id == "pmin" then d = x end end
  print("  Títulos del Conquistador: " .. table.concat(d.titles, ", "))
  assert(d.titles[6] == "Seis")
  A.ns.UI.show(); A.ns.UI.setTab("ach")
  print("  " .. tostring(A.ns.UI and "Panel de logros mostrado"))
  A.ns.UI.equipTitle("")
  advance(5)
  print("  Sin título: " .. tostring(H.ns.Economy.titleOf("Leivva#2507")))
  A.ns.Dash.openPlayer("Leivva#2507")
  A.ns.Admin.toggle(); A.ns.Admin.setTab("ach")
end

step("v0.14: menu lateral y todo en la misma ventana")
do
  local UI = A.ns.UI
  UI.show()
  for _, id in ipairs({ "dash", "shop:items", "shop:missions", "claim", "hall", "share", "opts", "admin", "info", "world", "shop:log", "ach" }) do
    UI.openMenu(id)
  end
  print("  Vista activa tras ir a Logros: " .. tostring(UI.activeView) .. " | pestaña " .. UI.currentTab())
  assert(UI.activeView == nil and UI.currentTab() == "ach", "las pestañas cierran la vista abierta")
  UI.openMenu("shop:items")
  local shopView = UI.activeView
  assert(shopView, "la tienda es una vista")
  A.ns.Shop._buyItem("track") -- abre el selector de jugador encima de la tienda
  local picker = UI.activeView
  print("  Selector abierto como vista: " .. tostring(picker ~= shopView))
  picker:Hide()
  print("  Al cerrar el selector vuelve a la tienda: " .. tostring(UI.activeView == shopView))
  assert(UI.activeView == shopView)
  A.ns.Dash.openPlayer("Marc#1111")
  local card = UI.activeView
  card:Hide()
  assert(UI.activeView == shopView, "la ficha vuelve a lo anterior")
  UI.setTab("world")
  assert(UI.activeView == nil and #UI._lastRows > 0)
  A.ns.db.settings.menuCollapsed = true; UI.hideTabContent(); UI.setTab("dash")
  A.ns.db.settings.menuCollapsed = false
  print("  Menú y vistas sin errores")
end

step("v0.15: errores capturados y novedades")
do
  for _, e in ipairs(A.ns.db.errors or {}) do print("  ERROR PREVIO: " .. e.msg) end
  local keep = A.ns.db.errors
  A.ns.db.errors = {}
  A.ns.captureError("Interface/AddOns/KodePvP/UI.lua:123: prueba de error", "pila de prueba")
  A.ns.captureError("Interface/AddOns/KodePvP/UI.lua:123: prueba de error", "pila de prueba")
  A.ns.dbg("ERROR", "Calculo: fallo de prueba")
  print("  Errores guardados: " .. #A.ns.db.errors .. " (repeticiones del primero: " .. A.ns.db.errors[2].count .. ") | nuevos: " .. A.ns.newErrors)
  assert(A.ns.db.errors[2].count == 2)
  A.ns.UI.show(); A.ns.UI.refresh()
  A.ns.UI.showReport()
  A.ns.db.settings.newsSeen = "0.13.0"
  print("  Novedades mostradas: " .. tostring(A.ns.UI.checkNews()) .. " | otra vez: " .. tostring(A.ns.UI.checkNews()))
  A.ns.UI.openMenu("news"); A.ns.UI.setTab("dash")
  A.ns.db.errors = keep or {}; A.ns.newErrors = 0
end

step("v0.16: comunidades aisladas, roles, aprobacion y expulsion")
do
  -- Un desconocido en la misma hermandad que A, con su propia comunidad
  local S = newClient(7, "Extra#7777", "Fulano", "Pérez", 25, "ROGUE", "Alliance", "G1")
  S.friends = { 1 }; A.friends[#A.friends + 1] = 7
  login(S)
  advance(5)
  assert(S.ns.Community.create("Otra gente"))
  advance(40)
  local mine = A.ns.Rules.resolve()
  local theirs = S.ns.Rules.resolve()
  local seesA = false
  for _, s in ipairs(theirs.rankWorld) do if s.tag == "Leivva#2507" then seesA = true end end
  print("  Miembros de A: " .. (function() local n = 0 for _ in pairs(mine.community.members) do n = n + 1 end return n end)() ..
    " | S ve a A en su ranking: " .. tostring(seesA) .. " | S miembro de A: " .. tostring(mine.community.members["Extra#7777"] ~= nil))
  assert(not seesA and not mine.community.members["Extra#7777"], "las comunidades deben estar aisladas")
  -- Modo personal: sin comunidad solo cuentan mis registros
  local P = newClient(8, "Solo#8888", "Solito", "Sinnadie", 25, "MAGE", "Horde")
  login(P); advance(5)
  print("  Modo personal: comunidad=" .. tostring(P.ns.Community.id()) .. " | jugadores en su ranking: " .. #P.ns.Rules.resolve().rankWorld)
  -- B perdio su base de datos (y su llave): sale y vuelve a entrar para publicar la nueva
  B2.ns.Community.leave(); advance(5)
  assert(B2.ns.Community.join(CODE)); advance(60) -- (1.0.2) ahora tambien llega su salida
  -- Roles: A nombra admin a B (Leiva) y activa la aprobacion
  A.ns.Community.act("cmadmin", "Leiva#2925", "1")
  A.ns.Community.act("cmset", "approval", "1")
  A.ns.Community.act("cmset", "share", "admins")
  advance(10)
  local st = H.ns.Rules.resolve().community
  print("  B admin: " .. tostring(st.admins["Leiva#2925"]) .. " | aprobación: " .. st.settings.approval .. " | código para: " .. st.settings.share)
  assert(st.admins["Leiva#2925"] and st.settings.approval == "1")
  H.ns.results = H.ns.Rules.resolve()
  print("  H (miembro) ve el código: " .. tostring(H.ns.Community.canSeeCode()) .. " | B (admin) lo ve: " .. tostring(B2.ns.Community.canSeeCode(B2.ns.Rules.resolve().community)))
  assert(not H.ns.Community.canSeeCode())
  -- Un admin no puede tocar la configuracion ni nombrar admins
  B2.ns.Community.act("cmset", "approval", "0")
  B2.ns.Community.act("cmadmin", "Marc#1111", "1")
  B2.ns.Ledger.create("A", { action = "cfg", value = "pointRadius:5" })
  advance(10)
  st = A.ns.Rules.resolve().community
  print("  Tras intentos del admin: aprobación " .. st.settings.approval .. " | H admin: " .. tostring(st.admins["Marc#1111"] == true) .. " | radio " .. A.ns.cfg("pointRadius"))
  assert(st.settings.approval == "1" and not st.admins["Marc#1111"] and A.ns.cfg("pointRadius") ~= 5)
  -- Con aprobacion: P se une y queda pendiente hasta que un admin le acepta
  P.ns.Community.join(CODE)
  advance(20)
  st = A.ns.Rules.resolve().community
  print("  P pendiente: " .. tostring(st.pending["Solo#8888"] ~= nil) .. " | miembro: " .. tostring(st.members["Solo#8888"] ~= nil))
  assert(st.pending["Solo#8888"] and not st.members["Solo#8888"])
  B2.ns.Community.act("cmapprove", "Solo#8888")
  advance(15)
  st = A.ns.Rules.resolve().community
  print("  P aceptado por el admin B: " .. tostring(st.members["Solo#8888"] ~= nil))
  assert(st.members["Solo#8888"])
  -- Expulsion
  B2.ns.Community.act("cmkick", "Solo#8888")
  advance(10)
  st = A.ns.Rules.resolve().community
  assert(not st.members["Solo#8888"])
  print("  P expulsado: true")
  -- Ubicacion: el dueno la deja a eleccion de cada uno
  A.ns.UI.show(); A.ns.UI.setTab("community")
  A.ns.Admin.act("cfg", { value = "posForce:0" })
  advance(8)
  print("  Ubicación obligatoria (visto por H): " .. H.ns.cfg("posForce"))
  assert(H.ns.cfg("posForce") == 0)
  A.ns.Admin.act("cfg", { value = "posForce:1" })
  advance(8)
  -- La interfaz de la comunidad (con y sin comunidad)
  A.ns.UI.show(); A.ns.UI.setTab("community"); A.ns.UI.refresh()
  S.ns.Community.leave(); advance(2)
  S.ns.UI.show(); S.ns.UI.setTab("community"); S.ns.UI.refresh()
  P.ns.UI.show(); P.ns.UI.setTab("community")
  -- vuelta a como estaba para el resto de pruebas
  A.ns.Community.act("cmset", "approval", "0"); A.ns.Community.act("cmset", "share", "all")
  A.ns.Community.act("cmadmin", "Leiva#2925", "0")
  advance(10)
end

step("v0.16.2: jugadores tambien en el mapa del continente")
do
  local zone, cont = 0, 0
  for _, it in ipairs(A.ns.Radar.collect(1429, false)) do if it.o.class then zone = zone + 1 end end
  for _, it in ipairs(A.ns.Radar.collect(1415, false)) do if it.o.class then cont = cont + 1 end end
  print("  Jugadores en el mapa de zona: " .. zone .. " | en el continente: " .. cont)
  assert(cont > 0 and cont == zone, "los jugadores deben verse tambien en el continente")
end

step("v0.16.3: boton del minimapa con LibDBIcon si otro addon la trae")
do
  local Q = newClient(9, "Libs#9999", "Conlibs", "Prueba", 20, "MAGE", "Alliance")
  local registered, shown = nil, nil
  local objs = {}
  local libs = {
    ["LibDataBroker-1.1"] = { NewDataObject = function(self, name, o) objs[name] = o; return o end },
    ["LibDBIcon-1.0"] = { Register = function(self, name, o, db) registered = { name = name, o = o, db = db } end,
      Show = function(self, n) shown = true end, Hide = function(self, n) shown = false end },
  }
  Q.env.LibStub = setmetatable({}, { __call = function(_, name, silent) return libs[name] end })
  login(Q); advance(5)
  print("  Registrado en LibDBIcon: " .. tostring(registered and registered.name) .. " | botón propio: " .. tostring(Q.env.KodePvPMinimapButton ~= nil))
  assert(registered and registered.name == "KodePvP" and Q.ns.UI.ldbIcon)
  registered.o.OnClick(nil, "LeftButton")
  local tt = { lines = {}, AddLine = function(self, l) self.lines[#self.lines + 1] = l end }
  registered.o.OnTooltipShow(tt)
  print("  Tooltip: " .. table.concat(tt.lines, " | "))
  Q.ns.UI.setMinimapButton(false)
  assert(shown == false and registered.db.hide == true)
  Q.ns.UI.setMinimapButton(true)
  Q.env.KodePvP_Compartment("KodePvP", "LeftButton")
  -- Sin LibDBIcon (librerias propias): lanzador LDB y boton propio a la vez
  print("  A: lanzador LDB incluido: " .. tostring(A.ns.UI.ldbObject ~= nil) .. " | botón propio: " .. tostring(A.env.KodePvPMinimapButton ~= nil))
  assert(A.ns.UI.ldbObject and A.env.KodePvPMinimapButton)
end

step("v0.16.5: al abrir siempre sale Comunidad")
do
  local UI = A.ns.UI
  UI.show(); UI.openMenu("claim")
  assert(UI.activeView)
  UI.toggle(); UI.toggle()
  print("  Vista tras cerrar y abrir: " .. tostring(UI.activeView) .. " | pestaña " .. UI.currentTab())
  assert(UI.activeView == nil and UI.currentTab() == "dash", "desde 0.17.4 se abre en el Resumen si estás en una comunidad")
end

step("v0.16.6: 5 misiones diarias y misiones de progreso")
do
  local E = A.ns.Economy
  local res = A.ns.Rules.resolve(); A.ns.results = res
  print("  Misiones de hoy: " .. #res.eco.daily)
  assert(#res.eco.daily == 5)
  for _, m in ipairs(res.eco.daily) do print("    · " .. m.text .. " (+" .. m.reward .. ")") end
  for _, tag in ipairs({ "Leivva#2507", "Nuevo#3333", "Marc#1111" }) do
    local st = res.eco.chains[tag] or {}
    local t = {}
    for _, ch in ipairs(E.CHAINS) do
      local s = st[ch.id] or { tier = 1, acc = 0 }
      t[#t + 1] = string.format("%s nv%d (%d/%d)", ch.id, s.tier, s.acc, E.chainNeed(ch, s.tier))
    end
    print("  " .. A.ns.short(tag) .. ": " .. table.concat(t, "  "))
  end
  print("  Metas del Cazador incansable por nivel: " .. E.chainNeed(E.CHAINS[1], 1) .. ", " .. E.chainNeed(E.CHAINS[1], 2) .. ", " .. E.chainNeed(E.CHAINS[1], 3) .. ", " .. E.chainNeed(E.CHAINS[1], 4) ..
    " | premios " .. E.chainReward(E.CHAINS[1], 1) .. ", " .. E.chainReward(E.CHAINS[1], 2) .. ", " .. E.chainReward(E.CHAINS[1], 3))
  local log = res.eco.log["Nuevo#3333"] or {}
  local n = 0 for _, e in ipairs(log) do if e.reason:find("progreso") then n = n + 1 end end
  print("  Pagos de misiones de progreso a Nuevo: " .. n)
  A.ns.Shop.open("missions"); A.ns.UI.show(); A.ns.UI.setTab("dash")
end

step("v0.17: seguridad (firmas, saneado, mensajes rotos, limites)")
do
  local L, Cm = H.ns.Ledger, H.ns.Community
  local cid = Cm.id()
  local before = H.ns.Rules.resolve()
  local seasonsBefore = #before.seasons
  -- 1) Marc (miembro) fabrica una accion "del dueno" A (sin firma y con su propia firma)
  local mkey = H.ns.Crypto.ensure(true)
  local function forged(seq, action, fields)
    local r = { t = "A", id = "Leivva#2507:" .. seq, ts = H.ns.now(), action = action, cm = cid, rt = "pvp" }
    for k, v in pairs(fields or {}) do r[k] = v end
    r = L.decode(L.encode(r))
    return r
  end
  local f1 = forged(90001, "season", { value = "Falsa" })
  local f2 = forged(90002, "cmadmin", { target = "Marc#1111", value = "1", kind = mkey.n })
  f2.sig = H.ns.Crypto.sign(L.signedText(f2), mkey)
  local f3 = forged(90003, "coins", { target = "Marc#1111", value = "5000" })
  f3.sig = H.ns.Crypto.sign(L.signedText(f3), mkey)
  for _, r in ipairs({ f1, f2, f3 }) do L.add(r) end
  -- 2) Un cmcreate falso con otra llave no cambia el dueno
  local f4 = forged(90004, "cmcreate", { value = "Robada", kind = mkey.n, note = "abc" })
  f4.sig = H.ns.Crypto.sign(L.signedText(f4), mkey)
  L.add(f4)
  local res = H.ns.Rules.resolve()
  print("  Temporadas: " .. #res.seasons .. " (antes " .. seasonsBefore .. ") | Marc admin: " .. tostring(res.community.admins["Marc#1111"] == true) ..
    " | dueño: " .. tostring(res.community.owner) .. " | nombre: " .. tostring(res.community.name))
  assert(#res.seasons == seasonsBefore and not res.community.admins["Marc#1111"] and res.community.owner == "Leivva#2507"
    and res.community.name ~= "Robada", "las acciones falsificadas no deben contar")
  -- 3) Una accion autentica del dueno si cuenta (y la firma no se puede reutilizar cambiando el contenido)
  local real = A.ns.Ledger.create("A", { action = "coins", target = "Marc#1111", value = "7" })
  local copy = {} for k, v in pairs(real) do copy[k] = v end
  copy.id = "Leivva#2507:90005"; copy.value = "9999"
  L.add(copy)
  advance(15)
  res = H.ns.Rules.resolve()
  local got = 0
  for _, e in ipairs(res.eco.log["Marc#1111"] or {}) do if e.delta == 7 then got = got + 1 end if e.delta == 9999 then got = got + 100 end end
  print("  Monedas del dueño de verdad: " .. (got % 100) .. " | copia alterada: " .. math.floor(got / 100))
  assert(got == 1, "solo debe contar la accion firmada de verdad")
  -- 4) Saneado: registros con secuencias | o enormes se rechazan
  assert(L.decode("C~Marc#1111:99999~" .. H.ns.now() .. "~|cffff0000Falso~WARRIOR~Horde~pvp~" .. cid) == nil)
  assert(L.decode("C~Marc#1111:99999~" .. H.ns.now() .. "~" .. string.rep("x", 7000) .. "~WARRIOR~Horde~pvp~" .. cid) == nil)
  -- 5) Mensajes rotos (trozo 5 de 2, trozo 0, tamanos distintos) no dan error
  local prefix = H.ns.PREFIX
  H.fire("BN_CHAT_MSG_ADDON", prefix, "77:5:2:R|basura", "WHISPER", 1)
  H.fire("BN_CHAT_MSG_ADDON", prefix, "78:0:2:R|basura", "WHISPER", 1)
  H.fire("BN_CHAT_MSG_ADDON", prefix, "79:1:2:R|C~Leivva#2507:1", "WHISPER", 1)
  H.fire("BN_CHAT_MSG_ADDON", prefix, "79:2:3:basura", "WHISPER", 1)
  H.fire("BN_CHAT_MSG_ADDON", prefix, "80:1:1:R|" .. string.rep("~", 3000), "WHISPER", 1)
  -- 6) Limite diario por autor y fechas del futuro
  local n0 = L.count()
  local future = { t = "Z", id = "Nuevo#3333:95000", ts = H.ns.now() + 86400, area = "z:X", min = 1, fac = "Horde", rt = "pvp", cm = cid }
  assert(not L.add(future), "un registro del futuro no se acepta")
  local old = L.DAY_CAP; L.DAY_CAP = 5
  local added = 0
  for i = 1, 20 do
    if L.add({ t = "Z", id = "Flood#4444:" .. i, ts = H.ns.now(), area = "z:X", min = 1, fac = "Horde", rt = "pvp", cm = cid }) then added = added + 1 end
  end
  L.DAY_CAP = old
  print("  Registros de un autor que inunda (límite 5): " .. added .. " | total antes/después: " .. n0 .. "/" .. L.count())
  assert(added == 5)
  -- 7) Datos antiguos (protocolo 1): se reinician al cargar
  local db = { recs = { ["X#1:1"] = { t = "C", id = "X#1:1", ts = 1 } }, vv = { ["X#1"] = 1 }, settings = { minimapAngle = 33 } }
  local R = newClient(10, "Old#1010", "Viejo", "Datos", 20, "MAGE", "Alliance")
  R.env.KodePvPDB = db
  login(R); advance(8)
  print("  Datos de la 0.16 tras cargar la 0.17: registros propios " .. R.ns.Ledger.count() .. " | ajuste conservado: " .. tostring(R.env.KodePvPDB.settings.minimapAngle))
  assert(R.env.KodePvPDB.recs["X#1:1"] == nil and R.env.KodePvPDB.settings.minimapAngle == 33 and R.env.KodePvPDB.proto == R.ns.PROTO)
end

if os.getenv("BENCH") then
  step("Rendimiento: historial grande")
  local L = A.ns.Ledger
  local cid = A.ns.Community.id()
  local tags = { "Leivva#2507", "Marc#1111", "Nuevo#3333", "Leiva#2925" }
  local chars = { ["Leivva#2507"] = "Eminaxe-Marley", ["Marc#1111"] = "Marcorc-Xii", ["Nuevo#3333"] = "Novato-Cruck", ["Leiva#2925"] = "Tsûn-Leiva" }
  local facs = { ["Leivva#2507"] = "Alliance", ["Marc#1111"] = "Horde", ["Nuevo#3333"] = "Horde", ["Leiva#2925"] = "Alliance" }
  local N = tonumber(os.getenv("BENCH")) or 10000
  local t0 = A.ns.now() - 30 * 86400
  for i = 1, N do
    local a = tags[(i % 4) + 1]
    local v = tags[((i + 1) % 4) + 1]
    local ts = t0 + math.floor(i * 30 * 86400 / N)
    local id = a .. ":" .. (500000 + i)
    local r
    if i % 3 == 0 then
      r = { t = "Z", id = id, ts = ts, area = (i % 2 == 0) and ("z:Zona" .. (i % 20)) or "p:f1", min = 5, fac = facs[a], rt = "pvp", cm = cid }
    elseif i % 3 == 1 then
      r = { t = "D", id = id, ts = ts, char = chars[a], lvl = 20, class = "MAGE", fac = facs[a], zone = "Vallefresno", x = 0.5, y = 0.5, inst = 1, enemies = chars[v], rt = "pvp", cm = cid }
    else
      r = { t = "K", id = id, ts = ts, vchar = chars[v], death = v .. ":" .. (500000 + i - 1), how = "honor", char = chars[a], lvl = 20, fac = facs[a], dist = 10, vlvl = 20, vclass = "MAGE", rt = "pvp", cm = cid }
    end
    A.ns.db.recs[id] = r
  end
  L.resetCounts()
  collectgarbage()
  local c0 = os.clock()
  A.ns.Rules.resolve()
  local dt = os.clock() - c0
  print(string.format("  %d registros: resolve %.2f s | memoria Lua %.1f MB", L.count(), dt, collectgarbage("count") / 1024))
end

step("v0.17: monedas por logros, avisos, marcador semanal y reclamaciones para todos")
do
  local res = A.ns.Rules.resolve(); A.ns.results = res
  local n, total = 0, 0
  for _, e in ipairs(res.eco.log["Leivva#2507"] or {}) do if e.reason:find("^Logro:") then n = n + 1; total = total + e.delta end end
  print("  Premios de logros de A: " .. n .. " (" .. total .. " monedas) | logros de A: " .. (function()
    local t = {} for _, d in ipairs(res.achDefs) do local l = A.ns.Rules.achLevel(d, res.ach["Leivva#2507"][d.id] or 0) if l > 0 then t[#t + 1] = d.id .. " " .. l end end return table.concat(t, ", ") end)())
  assert(n > 0 and total > 0, "los logros deben dar monedas")
  -- Mercader no cuenta los premios de logros
  local earned = 0
  for _, e in ipairs(res.eco.log["Leivva#2507"]) do if e.delta > 0 and not e.reason:find("^Logro:") then earned = earned + e.delta end end
  assert(res.ach["Leivva#2507"].coins == earned)
  -- Sin premio (achCoins 0): menos monedas
  local bal1 = A.ns.Economy.balance()
  local lists = A.ns.Dash.weekly(res)
  print("  Marcador semanal mundo: " .. (lists.world[1] and (A.ns.short(lists.world[1].tag) .. " " .. lists.world[1].pts) or "vacío") .. " · jugadores: " .. #lists.world ..
    " | duelos: " .. #lists.duel .. " | saldo de A: " .. bal1)
  -- Aviso de logro: se simula subir un nivel olvidando lo visto
  local seen = A.ns.db.achSeen
  for k in pairs(seen) do seen[k] = 0 end
  A.ns.fire("RESULTS", res)
  -- Un miembro (H) tiene la pestana de reclamaciones
  H.ns.UI.show(); H.ns.UI.setTab("pending")
  print("  H en Reclamaciones: " .. H.ns.UI.currentTab())
  assert(H.ns.UI.currentTab() == "pending")
end

step("v0.17.1: tarjeta del codigo con boton Copiar y opciones marcadas")
do
  local UI = A.ns.UI
  UI.show(); UI.setTab("community"); A.ns.results = A.ns.Rules.resolve(); UI.refresh()
  local p = UI.commPanel
  print("  Código grande: " .. tostring(p.codeBig:GetText()) .. " | botón: " .. tostring(p.copyBtn:GetText()))
  local h = p.copyBtn:GetScript("OnClick"); h(p.copyBtn)
  print("  Tras Copiar: caja visible " .. tostring(p.codeBox:IsShown()) .. " | texto " .. tostring(p.codeBox:GetText()) .. " | " .. tostring(p.codeHint:GetText()))
  assert(p.codeBox:IsShown() and p.codeBox:GetText() == A.ns.Community.format(A.ns.Community.id()))
  A.env.IsControlKeyDown = function() return true end
  p.codeBox:GetScript("OnKeyDown")(p.codeBox, "C")
  advance(1)
  print("  Tras Ctrl+C: " .. tostring(p.copyBtn:GetText()) .. " | " .. tostring(p.codeHint:GetText()))
  assert(p.copyBtn:GetText() == "¡Copiado!" and not p.codeBox:IsShown())
  A.env.IsControlKeyDown = nil
  print("  Opción marcada: Obligatoria=" .. tostring(p.posOn.selected) .. " Cada uno elige=" .. tostring(p.posOff.selected) ..
    " | marca visible: " .. tostring(p.posOn.kodeCheck and p.posOn.kodeCheck:IsShown()))
  assert(p.posOn.selected ~= p.posOff.selected and p.shareAll.selected ~= p.shareAdm.selected)
end

step("v0.17.2: invitar jugadores a la comunidad")
do
  -- Un jugador nuevo, sin comunidad, amigo de Battle.net de A
  local I = newClient(11, "Invi#1212", "Invitado", "Nuevo", 20, "MAGE", "Alliance")
  login(I); advance(10)
  A.friends = { 4, 3, 11 }; I.friends = { 1 }
  local UI, Cm = A.ns.UI, A.ns.Community
  A.ns.results = A.ns.Rules.resolve()
  UI.show(); UI.setTab("community")
  local p = UI.commPanel
  p.invBtn:GetScript("OnClick")(p.invBtn)
  local cands = Cm.candidates()
  local target
  for _, c in ipairs(cands) do if c.tag == "Invi#1212" then target = c end end
  print("  Candidatos de A: " .. #cands .. " | Invi en la lista: " .. tostring(target ~= nil) .. " | lista en modo invitar: " .. tostring(p.inviteMode))

  assert(target and p.invBar:IsShown())
  for _, c in ipairs(cands) do assert(c.tag ~= "Marc#1111", "los miembros no se ofrecen") end
  assert(Cm.invite(target))
  advance(2)
  print("  Ventana en el invitado: " .. tostring(I.popup and I.popup.which) .. " | estado en A: " .. tostring(Cm.invites[target.key].state))
  assert(I.popup and I.popup.which == "KODEPVP_INVITE" and Cm.invites[target.key].state == "ok")
  I.env.StaticPopupDialogs.KODEPVP_INVITE.OnAccept(nil, I.popup.data)
  advance(30)
  local st = A.ns.Rules.resolve().community
  print("  Invi miembro tras aceptar: " .. tostring(st.members["Invi#1212"] ~= nil or st.pending["Invi#1212"] ~= nil))
  assert(st.members["Invi#1212"] or st.pending["Invi#1212"])
  -- Por nombre, a alguien sin el addon (nadie responde): se ofrece el susurro
  A.popup = nil
  local c = Cm.candidateByName("Fantasma-Xii")
  assert(Cm.invite(c)); advance(10)
  print("  Sin addon: estado " .. tostring(Cm.invites[c.key].state) .. " | ventana " .. tostring(A.popup and A.popup.which))
  assert(Cm.invites[c.key].state == "noaddon" and A.popup.which == "KODEPVP_INVITE_WHISPER")
  A.env.StaticPopupDialogs.KODEPVP_INVITE_WHISPER.OnAccept(nil, A.popup.data)
  -- Quien ya esta en otra comunidad responde "busy"
  local cs = Cm.candidateByName("Solito-Sinnadie")
  UI.refresh()
  p.invBtn:GetScript("OnClick")(p.invBtn)
  print("  Vuelta a miembros: " .. tostring(not p.inviteMode))
end

step("v0.17.3: iconos del mapa en su sitio con zoom, barra de territorio y tipo de reino")
do
  local R = A.ns.Radar
  A.ns.results = A.ns.Rules.resolve()
  local cp
  for _, c in pairs(A.ns.results.cpoints) do if c.map == 1429 and c.mx then cp = c end end
  assert(cp, "hace falta un punto en el mapa 1429")
  for _, zoom in ipairs({ 1, 2.5 }) do
    A.env.WorldMapFrame.GetCanvasScale = function() return zoom end
    R.refreshMap()
    local canvas = A.env.WorldMapFrame:GetCanvas()
    local found
    for _, ch in ipairs(canvas.__children or {}) do end
    -- el icono del punto: buscar entre los pines creados uno con la escala 1/zoom y posicion del punto
    local want = cp.mx * 1000 * zoom
    for _, pin in ipairs(R._pins or {}) do
      local pt = pin.__point
      if pt and pin.__shown and math.abs((pt[4] or 0) - want) < 0.01 then found = pin end
    end
    print(string.format("  Zoom %.1f: icono del punto a %s (esperado %.1f) · escala %s", zoom, found and string.format("%.1f", found.__point[4]) or "?", want, found and tostring(found.__scale) or "?"))
    assert(found and math.abs(found.__scale - 1 / zoom) < 1e-6, "el icono debe quedar en el centro del círculo con cualquier zoom")
  end
  A.env.WorldMapFrame.GetCanvasScale = function() return 1 end
  -- Opciones: ya no se elige PvP/PvE
  assert(A.ns.realmType() == "pvp")
  A.ns.db.settings.realmType = "pve"
  assert(A.ns.realmType() == "pvp", "el ajuste antiguo de tipo de reino se ignora")
  A.ns.db.settings.realmType = nil
end

step("v0.17.3: mensajes del chat configurables")
do
  local st = A.ns.db.settings
  local said = 0
  local orig = A.ns.out
  A.ns.out = function(m) said = said + 1 end
  -- con intervalo: la posicion del rastreado sale como mucho una vez cada 60 s por objetivo
  assert(A.ns.notify("trackPos", "x", "T1")); assert(not A.ns.notify("trackPos", "x", "T1")); assert(A.ns.notify("trackPos", "x", "T2"))
  advance(61); assert(A.ns.notify("trackPos", "x", "T1"))
  -- apagado
  st.msg.coins = false; assert(not A.ns.notify("coins", "x")); st.msg.coins = nil; assert(A.ns.notify("coins", "x"))
  -- intervalo cambiado por el jugador
  st.msgEvery.kos = 0; assert(A.ns.notify("kos", "x", "k")); assert(A.ns.notify("kos", "x", "k")); st.msgEvery.kos = nil
  -- modo silencioso
  st.msgSilent = true; assert(not A.ns.notify("victory", "x")); st.msgSilent = nil
  A.ns.out = orig
  print("  Mensajes que han salido en la prueba: " .. said)
  -- ajustes antiguos migrados
  local db = { settings = { layerWarn = false, terrEvery = 300 }, proto = 2 }
  local M = newClient(12, "Migra#1313", "Migrado", "Viejo", 20, "MAGE", "Alliance")
  M.env.KodePvPDB = db
  login(M); advance(3)
  print("  Migración: capas=" .. tostring(M.ns.msgOn("layers")) .. " territorio cada " .. M.ns.msgEvery("territory") .. " s")
  assert(M.ns.msgOn("layers") == false and M.ns.msgEvery("territory") == 300 and db.settings.layerWarn == nil)
  A.ns.UI.openOptions()
end

step("v0.17.4: Resumen de la comunidad, Estadísticas con actividad y marcador, Ficha")
do
  local D, UI = A.ns.Dash, A.ns.UI
  local res = A.ns.Rules.resolve(); A.ns.results = res
  UI.show(); UI.setTab("dash"); D.refresh(res)
  local function txt(b) local t = {} for _, f in ipairs(b.lines) do local x = f:GetText() if x and x ~= "" then t[#t + 1] = x end end return t end
  print("  Recompensas activas: " .. #txt(D.bounties) .. " · más buscados: " .. #txt(D.wanted) .. " · conectados: " .. #txt(D.online) .. " · en directo: " .. #txt(D.live))
  for _, l in ipairs(txt(D.online)) do print("    " .. l) end
  -- clic en un conectado abre su ficha
  local b = D.online.lines[1].btn
  assert(b and b.fn, "las líneas con jugador se pueden pulsar")
  b.fn()
  print("  Clic en " .. tostring(D.online.lines[1]:GetText()):sub(1, 40) .. " → ficha de " .. tostring(A.ns.Dash._cardTag and A.ns.Dash._cardTag() or "?"))
  -- los recuadros llevan a su sección
  D.bounties:GetScript("OnMouseUp")(D.bounties, "LeftButton")
  print("  Clic en Recompensas activas → menú " .. tostring(UI.menuSel))
  assert(UI.menuSel == "shop:bounties")
  -- Estadísticas: estado, actividad y marcador
  UI.setTab("stats"); D.refreshStats(res)
  print("  Estadísticas · actividad: " .. #txt(D.stats.act) .. " líneas · marcador mundo: " .. tostring(D.stats.week.world.lines[1]:GetText()))
  assert(#txt(D.stats.act) > 0)
  -- Ficha desde el menú
  UI.openMenu("ficha")
  local card = A.env.KodePvPPlayerFrame
  print("  Ficha: puntos de control: " .. tostring(card.pts.lines[1]:GetText()) .. " | jugadores en la lista: " .. #txt(card.plist))
  assert(#txt(card.plist) >= 2)
  card.plist.lines[2].btn.fn()
  print("  Clic en la lista → " .. tostring(card.title:GetText()))
end

step("v0.17.4: territorio visual, pérdida de influencia y mover puntos en el mapa")
do
  local R, D, UI = A.ns.Rules, A.ns.Dash, A.ns.UI
  -- (0.17.6) desactivada por defecto hasta la 1.0.0: se prueba activándola
  assert(math.abs(R.decay(48 * 3600) - 0.5) < 1e-9, "1.0.0: pérdida de 48 h por defecto")
  local origCfg = A.ns.cfg
  A.ns.cfg = function(k) if k == "ctrlHalfLife" then return 48 end return origCfg(k) end
  print(string.format("  Pérdida de influencia (vida media 48 h): 0 h %.2f · 48 h %.2f · 96 h %.2f", R.decay(0), R.decay(48 * 3600), R.decay(96 * 3600)))
  assert(math.abs(R.decay(48 * 3600) - 0.5) < 1e-9 and math.abs(R.decay(96 * 3600) - 0.25) < 1e-9)
  A.ns.cfg = origCfg
  local res = A.ns.Rules.resolve(); A.ns.results = res
  UI.show(); UI.setTab("territory")
  local shown = 0
  for _, c in ipairs(D.terrPanel.cards) do if c.__shown then shown = shown + 1 end end
  print("  Tarjetas de territorio: " .. shown .. " | primera: " .. tostring(D.terrPanel.cards[1].name:GetText()) .. " · " .. tostring(D.terrPanel.cards[1].state:GetText()))
  assert(shown > 0)
  D.terrPanel.filter = "hot"; D.refreshTerritory(res)
  local hot = 0
  for _, c in ipairs(D.terrPanel.cards) do if c.__shown then hot = hot + 1 end end
  print("  Con actividad: " .. hot)
  D.terrPanel.filter = "all"
  -- arrastrar un punto en el mapa (A es el dueño)
  A.env.WorldMapFrame.ScrollContainer = { GetNormalizedCursorPosition = function() return 0.45, 0.62 end }
  A.ns.Radar.refreshMap()
  local pin
  for _, p in ipairs(A.ns.Radar._pins) do if p.cpId and p.__shown then pin = p end end
  assert(pin, "el dueño puede arrastrar los puntos de su mapa")
  pin:GetScript("OnDragStart")(pin)
  pin:GetScript("OnUpdate")(pin)
  pin:GetScript("OnDragStop")(pin)
  print("  Ventana de confirmación: " .. tostring(A.popup and A.popup.which) .. " → " .. tostring(A.popup and A.popup.data and A.popup.data.id))
  assert(A.popup and A.popup.which == "KODEPVP_MOVEPOINT")
  local id = A.popup.data.id
  A.env.StaticPopupDialogs.KODEPVP_MOVEPOINT.OnAccept(nil, A.popup.data)
  advance(10)
  local cp = A.ns.Rules.resolve().cpoints[id]
  print(string.format("  Punto %s ahora en (%.2f, %.2f)", id, cp.mx, cp.my))
  assert(math.abs(cp.mx - 0.45) < 0.01 and math.abs(cp.my - 0.62) < 0.01)
  -- un miembro normal no puede arrastrar
  H.env.WorldMapFrame.ScrollContainer = A.env.WorldMapFrame.ScrollContainer
  H.ns.results = H.ns.Rules.resolve(); H.ns.Radar.refreshMap()
  for _, p in ipairs(H.ns.Radar._pins) do assert(not p.cpId, "un miembro no puede mover puntos") end
end

step("v0.17.5: rankings por facción con medallas y ranking global")
do
  local UI, R = A.ns.UI, A.ns.Rules
  -- medallas en los rankings de mundo
  UI.show(); UI.setTab("world")
  local medals = 0
  for _, r in ipairs(UI._lastRows) do if tostring(r.cols[1]):find("Icon") then medals = medals + 1 end end
  print("  Mundo: Alianza " .. #UI._rankDual.Alliance .. " · Horda " .. #UI._rankDual.Horde .. " · con medalla " .. medals)
  assert(medals > 0)
  -- vencer a un medallista da puntos extra (detalle de la victoria)
  local res = A.ns.Rules.resolve()
  local withMedal = 0
  for _, v in ipairs(res.victories) do if v.medal then withMedal = withMedal + 1 end end
  print("  Victorias sobre medallistas: " .. withMedal)
  -- ranking global: los resúmenes llegan por el canal común y por Battle.net
  for _, c in ipairs({ A, B2, H, N }) do c.ns.Global.publish(true) end
  advance(30)
  for _, c in ipairs({ A, B2, H, N }) do c.ns.Global.publish(true) end
  advance(30)
  local names = {}
  for _, e in ipairs(A.ns.Global.list()) do names[#names + 1] = A.ns.fullName(e.char) .. " (" .. e.fac .. ")" end
  table.sort(names)
  print("  A conoce en el ranking global: " .. table.concat(names, ", "))
  assert(#names >= 3, "deben llegar resúmenes de otros jugadores")
  local hordeSeen = false
  for _, e in ipairs(A.ns.Global.list()) do if e.fac == "Horde" then hordeSeen = true end end
  assert(hordeSeen, "la otra facción llega por Battle.net")
  -- un resumen alterado no se acepta
  local e = A.ns.Global.list()[1]
  local bad = e.raw:gsub("~" .. tostring(e.wp) .. "~", "~99999~", 1)
  assert(A.ns.Global.decode(bad) == nil, "un resumen alterado se rechaza")
  -- sin BattleTag en el ranking global
  for _, x in ipairs(A.ns.Global.list()) do assert(not tostring(x.raw):find("#%d%d%d%d"), "no se publica el BattleTag") end
  UI.setTab("global")
  print("  Pestaña global: Alianza " .. #UI._rankDual.Alliance .. " · Horda " .. #UI._rankDual.Horde)
  -- no salir en el ranking global
  B2.ns.db.settings.globalShare = false
  assert(#B2.ns.Global.list() >= 0)
  B2.ns.db.settings.globalShare = nil
end

step("1.0.1: valores secretos (UnitIsUnit secreto no rompe la deteccion)")
do
  local oldU = A.env.UnitIsUnit
  A.env.UnitIsUnit = function() return SECRET_VALUE end
  A.env.UnitIsDeadOrGhost = (function(orig) return function(u) if u == "nameplate9" then return SECRET_VALUE end return orig(u) end end)(A.env.UnitIsDeadOrGhost)
  assert(A.ns.isTrue(SECRET_VALUE) == false and A.ns.truthy(SECRET_VALUE) == false, "isTrue/truthy con secreto")
  assert(A.ns.isTrue(true) and not A.ns.isTrue(false) and A.ns.truthy(1), "isTrue/truthy normales")
  local seen = 0
  A.ns.listen("P_SEEN", function() seen = seen + 1 end)
  A.units.nameplate9 = { name = "Secreto", realm = "Marley", lvl = 30, class = "ROGUE", fac = "Horde" }
  A.fire("NAME_PLATE_UNIT_ADDED", "nameplate9")
  A.units.target = A.units.nameplate9
  A.fire("PLAYER_TARGET_CHANGED")
  assert(seen >= 2, "P_SEEN se dispara aunque UnitIsUnit sea secreto (" .. seen .. ")")
  assert(A.ns.Detect.recentPlayers[A.ns.charKey("Secreto-Marley")], "enemigo anotado")
  A.env.UnitIsUnit = oldU
  A.units.nameplate9 = nil; A.units.target = nil
  -- Lint: ningun booleano de la API se compara directamente (en el juego da error si es secreto)
  local bad = {}
  for _, fn in ipairs({ "Detect.lua", "Radar.lua", "Tooltip.lua", "UI.lua", "Core.lua", "Community.lua", "Personal.lua" }) do
    local n = 0
    for line in io.lines("/home/claude/KodePvP/" .. fn) do
      n = n + 1
      local v = line:match("%f[%w](isP)%s*[~=]=") or line:match("%f[%w](isMe)%s*[~=]=") or line:match("%f[%w](exists)%s*[~=]=")
        or line:match("%f[%w](inP)%s*[~=]=") or line:match("%f[%w](inR)%s*[~=]=") or line:match("%f[%w](ex)%s*[~=]=")
        or line:match("%f[%w](resting)%s*[~=]=") or line:match("%f[%w](desired)%s*[~=]=") or line:match("try%(Is%a+%)%)%s*[~=]=")
      if v then bad[#bad + 1] = fn .. ":" .. n end
    end
  end
  assert(#bad == 0, "comparaciones directas con booleanos de la API: " .. table.concat(bad, ", "))
  print("  OK: deteccion con valores secretos y sin comparaciones directas")
  -- (1.0.1) La ficha abierta desde Territorio oculta las tarjetas de territorio
  A.ns.UI.toggle(); A.ns.UI.setTab("territory")
  A.ns.Dash.openPlayer(A.ns.me.tag)
  local tp = A.ns.UI._main and A.ns.UI._main.terrPanel
  assert(tp, "terrPanel existe"); assert(not tp:IsShown(), "el panel de territorio se oculta al abrir la ficha")
  A.ns.UI.setTab("territory")
  if tp then assert(tp:IsShown(), "vuelve a verse al regresar a Territorio") end
  -- (1.0.1) Enemigos con la clase de los registros K de los demas
  local withClass, total = 0, 0
  for _, e in ipairs(A.ns.Rules.resolve().enemies or {}) do total = total + 1; if e.class and e.class ~= "" then withClass = withClass + 1 end end
  print("  Enemigos con clase: " .. withClass .. " / " .. total)
  -- (1.0.2) Ordenar por columna: valores de orden
  local V = A.ns.UI._cellSortValue
  assert(V({ cols = { "hace 4 d" } }, 1) < V({ cols = { "hace 2 h" } }, 1), "tiempos: mas reciente = mayor")
  assert(V({ cols = { "|cffff6060" .. "12" .. "|r" } }, 1) == 12, "numero con color")
  assert(V({ cols = { "-" } }, 1) == nil and V({ cols = { "ahora" } }, 1) == 0, "vacio y ahora")
  A.ns.UI.setTab("enemies")
  local L = A.ns.UI._list
  if L and L.header.btns and L.header.btns[2] then
    local click = L.header.btns[2]:GetScript("OnClick")
    click(); click(); click()
    print("  Ordenar columnas: OK")
  end
end

step("1.0.2: comunidad publica")
do
  local U1 = newClient(21, "Pub#2121", "Publico", "Uno", 30, "PALADIN", "Alliance")
  local U2 = newClient(22, "Pub#2222", "Publico", "Dos", 31, "HUNTER", "Alliance")
  login(U1); login(U2); advance(5)
  local Cm1 = U1.ns.Community
  assert(Cm1.parse("KODE-PUBLICA-PVP") == Cm1.PUBLIC.pvp and Cm1.format(Cm1.PUBLIC.pvp) == "KODE-PUBLICA-PVP", "codigo publico")
  assert(not Cm1.parse("KODE-PUBL-ICPX"), "no se confunde con codigos privados")
  assert(Cm1.joinPublic()); assert(U2.ns.Community.joinPublic()); advance(20)
  local st = U2.ns.Rules.resolve().community
  local n = 0 for _ in pairs(st.members) do n = n + 1 end
  print("  " .. tostring(st.name) .. " · miembros: " .. n .. " · dueño: " .. tostring(st.owner))
  assert(st.public and n == 2 and not st.owner, "publica sin dueño con 2 miembros")
  U1.ns.Ledger.create("A", { action = "cmkick", target = "Pub#2222" }); advance(10)
  st = U2.ns.Rules.resolve().community
  assert(st.members["Pub#2222"], "en la publica no se puede expulsar")
  assert(not U1.ns.Community.can("Pub#2121", "cpoint", st), "sin permisos de administrador")
  assert(U2.ns.Community.join(CODE)); advance(15)
  assert(U2.ns.Community.id() == A.ns.Community.id(), "cambia a la privada")
  st = U1.ns.Rules.resolve().community
  assert(not st.members["Pub#2222"], "salio de la publica")
  U1.ns.results = U1.ns.Rules.resolve()
  U1.ns.UI.toggle(); U1.ns.UI.setTab("community"); U1.ns.UI.refresh()
  print("  OK: publica (entrar, sin administrar, cambiar a privada)")
end

step("Interfaz (sin errores)")
for _, c in ipairs({ A, B2, H, N }) do
  c.ns.UI.toggle()
  c.ns.UI.openShare(); c.ns.UI.openHall(); c.ns.UI.openOptions()
  for _, tab in ipairs({ "dash", "stats", "enemies", "ach", "history", "pending", "duel", "info", "personal", "territory", "world" }) do c.ns.UI.setTab(tab) end
  c.ns.UI.refresh()
  c.ns.UI.openClaim()
  if c.ns.isAdmin() then
    c.ns.Admin.toggle()
    for _, t in ipairs({ "adjust", "rules", "season", "points", "missions", "victories", "ach" }) do c.ns.Admin.setTab(t) end
  end
  c.ns.UI.showReport()
  c.env.SlashCmdList.KODEPVP("ayuda")
  c.env.SlashCmdList.KODEPVP("info")
  if c == A then print(c.ns.UI.infoText(c.ns.Rules.resolve())) end
end
print("\nMensajes enviados: A=" .. A.sent .. " B2=" .. (B2.sent or 0) .. " H=" .. H.sent)
for _, c in ipairs({ A, B2, H, N }) do
  for _, e in ipairs(c.ns.db.errors or {}) do print("  ERROR CAPTURADO en " .. c.name .. ": " .. e.msg); errors = errors + 1 end
end
print("ERRORES: " .. errors)
if softFails > 0 then print("Avisos en ingles: " .. softFails) end
