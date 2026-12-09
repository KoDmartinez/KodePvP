-- KODE PvP - Anuncios en el chat (configurables y desactivados por defecto)
-- Automaticos solo en hermandad, oficiales, grupo y banda. En decir, gritar o
-- canales solo se escribe al pulsar "Compartir" (el juego lo exige).
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local A = {}
ns.Announce = A

local PREFIX = T("[KODE PvP] ")

A.CHANNELS = { { "GUILD", T("Hermandad") }, { "OFFICER", T("Oficiales") }, { "PARTY", T("Grupo") }, { "RAID", T("Banda") } }
A.EVENTS = {
  { "world", T("Victoria en mundo abierto") },
  { "duel", T("Duelo ganado") },
  { "streak", T("Racha de asesinatos") },
  { "revenge", T("Venganza") },
  { "rank", T("Subida de rango") },
  { "kos", T("Matar a alguien de tu lista") },
  { "season", T("Ganar la temporada") },
}

local function cfg()
  local s = ns.db.settings
  s.announce = s.announce or {}
  local a = s.announce
  if a.on == nil then a.on = false end
  a.ch = a.ch or { GUILD = true }
  a.ev = a.ev or { world = true, streak = true, revenge = true, rank = true, kos = true, season = true }
  a.streakN = a.streakN or 5
  return a
end
A.cfg = cfg

local function available(chatType)
  if chatType == "GUILD" or chatType == "OFFICER" then
    local ok, g = ns.try(IsInGuild); return ok and g == true
  elseif chatType == "RAID" then
    local ok, r = ns.try(IsInRaid); return ok and r == true
  elseif chatType == "PARTY" then
    local ok1, g = ns.try(IsInGroup); local ok2, r = ns.try(IsInRaid)
    return ok1 and g == true and not (ok2 and r == true)
  end
  return false
end

local sentTimes = {}
local function allowed()
  local now, keep = ns.now(), {}
  for _, t in ipairs(sentTimes) do if now - t < 60 then keep[#keep + 1] = t end end
  sentTimes = keep
  return #sentTimes < ns.cfg("announceMax")
end

function A.announce(ev, text)
  local a = cfg()
  if not a.on or not a.ev[ev] or not allowed() then return end
  local sent = false
  for _, c in ipairs(A.CHANNELS) do
    if a.ch[c[1]] and available(c[1]) then
      local ok = pcall(SendChatMessage, PREFIX .. text, c[1])
      sent = sent or ok
    end
  end
  if sent then sentTimes[#sentTimes + 1] = ns.now() end
end

---------------------------------------------------------------------------
-- Eventos
---------------------------------------------------------------------------
ns.listen("V_CONFIRMED", function(v, pts)
  local who = ns.me.name or ns.short(ns.me.tag)
  local victim = ns.fullName(v.victim.char or ns.short(v.victim.tag))
  if v.kind == "world" then
    A.announce("world", string.format(T("%s ha vencido a %s en mundo abierto (+%s pts)"), who, victim, ns.Rules.num(pts)))
  else
    A.announce("duel", string.format(T("%s ha ganado un duelo a %s (+%s pts)"), who, victim, ns.Rules.num(pts)))
  end
end)

ns.listen("P_KILL_DONE", function(k)
  local a = cfg()
  local who = ns.me.name or "?"
  local victim = ns.fullName(k.char)
  if k.revenge then A.announce("revenge", string.format(T("%s se ha vengado de %s"), who, victim)) end
  if k.kos then A.announce("kos", string.format(T("%s ha acabado con %s, de su lista de matar a la vista"), who, victim)) end
  if a.streakN > 0 and k.streak > 0 and k.streak % a.streakN == 0 then
    A.announce("streak", string.format(T("%s lleva una racha de %d asesinatos sin morir"), who, k.streak))
  end
end)

ns.listen("RESULTS", function(res)
  if not ns.ready then return end
  local db, me = ns.db, ns.me.tag
  local mine = res.standings[me]
  local name, idx = ns.Rules.rankOf(mine and mine.world.points or 0)
  local key = res.season and res.season.name or "?"
  db.rankSeen = db.rankSeen or {}
  local prev = db.rankSeen[key]
  db.rankSeen[key] = math.max(prev or 0, idx)
  if prev and idx > prev then
    ns.notify("achievements", T("|cffffd100¡Nuevo rango: ") .. name .. T("!|r"))
    A.announce("rank", string.format(T("%s ha subido a %s"), ns.me.name or "?", name))
  end
  -- Ganador de la ultima temporada terminada
  local last = res.hall and res.hall[1]
  db.seasonAnnounced = db.seasonAnnounced or {}
  if last and not db.seasonAnnounced[last.name] then
    db.seasonAnnounced[last.name] = true
    if last.world[1] and last.world[1].tag == me then
      ns.notify("achievements", T("|cffffd100¡Has ganado ") .. last.name .. T("!|r"))
      A.announce("season", string.format(T("%s ha ganado %s de KODE PvP"), ns.me.name or "?", last.name))
    end
  end
end)

---------------------------------------------------------------------------
-- Avisos de muertes para los jugadores con el addon (solo en tu pantalla).
-- Cada uno elige en Opciones que avisos quiere y como.
---------------------------------------------------------------------------
A.FEED = {
  { "allyDied", T("Muertes de tu facción") },
  { "allyKill", T("Asesinatos de tu facción") },
  { "duel", T("Duelos") },
}
A.FEED_HOW = { { "chat", T("En el chat") }, { "screen", T("En pantalla") }, { "sound", T("Con sonido") } }
local FEED_RECENT = 600 -- solo lo de los ultimos 10 min (al sincronizar llega lo antiguo)
local FEED_MAX = 4      -- avisos por tanda; el resto se resume
local FEED_WAIT = 30    -- sin addon: esperar por si llega el registro del otro jugador

function A.feedCfg()
  local s = ns.db.settings
  s.killFeed = s.killFeed or {}
  local f = s.killFeed
  for k, v in pairs({ allyDied = true, allyKill = true, duel = false, chat = true, screen = true, sound = false }) do
    if f[k] == nil then f[k] = v end
  end
  return f
end

local FCOL = { Alliance = "|cff4a8cff", Horde = "|cffff4a4a" }
local function who(char, tag, fac, noAddon)
  local name = char and char ~= "" and ns.fullName(char) or nil
  local only = not name or name == "" or name == "?"
  if only then name = tag and ns.short(tag) or "?" end
  local s = (FCOL[fac] or "|cffdddddd") .. name .. "|r"
  if tag and not only and ns.short(tag) ~= name then s = s .. T(" |cff999999(") .. ns.short(tag) .. T(")|r") end
  if noAddon then s = s .. T(" |cff999999(sin addon)|r") end
  return s
end

-- Lista de sucesos de muertes a partir de los resultados: { key, ts, cat, text, me }
function A.feedEvents(res)
  local ev, myFac, me = {}, ns.me.fac, ns.me.tag
  local function add(key, ts, cat, text, mine, wait) ev[#ev + 1] = { key = key, ts = ts, cat = cat, text = text, mine = mine, wait = wait } end
  for _, v in ipairs(res.victories or {}) do
    if v.status == "ok" and v.victim then
      local names, mine = {}, v.victim.tag == me
      for _, w in ipairs(v.winners) do names[#names + 1] = who(w.char, w.tag, w.fac); mine = mine or w.tag == me end
      local zone = v.zone and v.zone ~= "" and (T(" en ") .. ns.zoneName(v.zone)) or ""
      if v.kind == "duel" then
        add("v" .. v.key, v.ts, "duel", table.concat(names, ", ") .. T(" ha ganado un duelo a ") .. who(v.victim.char, v.victim.tag, v.victim.fac) .. zone, mine)
      else
        local cat = v.victim.fac == myFac and "allyDied" or "allyKill"
        local verb = #names > 1 and T(" han matado a ") or T(" ha matado a ")
        add("x" .. v.key, v.ts, cat, table.concat(names, T(" y ")) .. verb .. who(v.victim.char, v.victim.tag, v.victim.fac) .. zone, mine)
      end
    end
  end
  for _, k in ipairs(res.unvKills or {}) do
    if k.role ~= "assist" then
      local victimFac = k.fac == "Alliance" and "Horde" or (k.fac == "Horde" and "Alliance" or nil)
      add("u" .. k.tag .. k.ts .. (k.vchar or ""), k.ts, k.fac == myFac and "allyKill" or "allyDied",
        who(k.char, k.tag, k.fac) .. T(" ha matado a ") .. who(k.vchar, nil, victimFac, true), k.tag == me, true)
    end
  end
  for _, d in ipairs(res.unvDeaths or {}) do
    local killer = d.enemies and d.enemies ~= "" and d.enemies:match("^(%S+)")
    local enemyFac = d.fac == "Alliance" and "Horde" or (d.fac == "Horde" and "Alliance" or nil)
    add("x" .. (d.id or (d.tag .. d.ts)), d.ts, d.fac == myFac and "allyDied" or "allyKill",
      who(d.char, d.tag, d.fac) .. T(" ha muerto") .. (killer and (T(" a manos de ") .. who(killer, nil, enemyFac, true)) or "") ..
      (d.zone and d.zone ~= "" and (T(" en ") .. ns.zoneName(d.zone)) or ""), d.tag == me, true)
  end
  table.sort(ev, function(a, b) return a.ts < b.ts end)
  return ev
end

local feedSeen, feedPrimed = {}, false
A.feedSeen = feedSeen
function A.killFeed(res)
  local f = A.feedCfg()
  local list = A.feedEvents(res)
  if not feedPrimed then -- al entrar: lo que ya habia no se avisa
    for _, e in ipairs(list) do feedSeen[e.key] = true end
    feedPrimed = true
    return
  end
  local now, shown, extra, sound, waiting = ns.now(), 0, 0, false, false
  for _, e in ipairs(list) do
    if e.wait and not feedSeen[e.key] and now - e.ts < FEED_WAIT then
      waiting = true -- todavia puede convertirse en una victoria con nombres de los dos
    elseif not feedSeen[e.key] then
      feedSeen[e.key] = true
      -- lo tuyo ya tiene su propio aviso (victoria confirmada / derrota)
      if not e.mine and f[e.cat] and now - e.ts <= FEED_RECENT then
        if shown < FEED_MAX then
          shown = shown + 1
          local tag = e.cat == "allyDied" and T("|cffff6060[Muerte]|r ") or (e.cat == "duel" and T("|cffffd100[Duelo]|r ") or T("|cff40ff40[Asesinato]|r "))
          if f.chat and not ns.db.settings.msgSilent then ns.out(tag .. e.text) end
          if f.screen and RaidNotice_AddMessage and RaidWarningFrame then
            pcall(RaidNotice_AddMessage, RaidWarningFrame, e.text, { r = 1, g = 0.82, b = 0 })
          end
          if e.cat == "allyDied" then sound = true end
        else
          extra = extra + 1
        end
      end
    end
  end
  if waiting and C_Timer and not A.feedTimer then
    A.feedTimer = true
    C_Timer.After(FEED_WAIT + 1, function() A.feedTimer = nil; if ns.Rules.schedule then ns.Rules.schedule() end end)
  end
  if extra > 0 and f.chat and not ns.db.settings.msgSilent then ns.out(string.format(T("|cff999999... y %d aviso(s) más (mira la pestaña Enemigos o el Historial)|r"), extra)) end
  if shown > 0 and f.sound then pcall(PlaySound, (SOUNDKIT and (sound and SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_QUEST_LOG_OPEN)) or 8959) end
end

ns.listen("RESULTS", function(res)
  if not ns.ready or not res then return end
  local ok, err = pcall(A.killFeed, res)
  if not ok then ns.dbg("ERROR", "Avisos: " .. ns.S(err)) end
end)

---------------------------------------------------------------------------
-- Compartir (manual: el jugador pulsa un boton)
---------------------------------------------------------------------------
function A.summaryText()
  local res = ns.results
  local me = ns.me.tag
  local s = res and res.standings[me]
  local w = s and s.world or { points = 0, wins = 0, losses = 0 }
  local d = s and s.duel or { points = 0 }
  local rank = ns.Rules.rankOf(w.points)
  local p = ns.Personal and ns.Personal.summary() or { kills = 0, deaths = 0, best = 0 }
  return string.format(T("%s%s: %s (%s pts mundo, %s duelos) · %d asesinatos / %d muertes · mejor racha %d"),
    PREFIX, ns.me.name or "?", rank, ns.Rules.num(w.points), ns.Rules.num(d.points), p.kills, p.deaths, p.best)
end

function A.shareTo(chatType, channelNum)
  local text = A.summaryText()
  local ok = pcall(SendChatMessage, text, chatType, nil, channelNum)
  if not ok then ns.out(T("No se ha podido escribir en ese canal.")) end
end
end) -- ns.defer
