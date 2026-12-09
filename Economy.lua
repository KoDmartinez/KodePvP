-- KODE PvP - Economia: monedas, misiones y tienda
-- Igual que los puntos, el saldo se calcula siempre desde el historial
-- compartido: todos los addons llegan al mismo saldo. Una compra solo es
-- valida si el comprador tenia saldo suficiente en ese momento.
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local E = {}
ns.Economy = E

local DAY = 86400

-- Ganancias
E.WORLD_RATE = 0.5        -- monedas por punto de victoria en mundo abierto
E.DUEL_RATE = 0.3         -- monedas por punto de duelo
E.POINT_BONUS = 1.5       -- victoria dentro de un punto de control
E.KILL_COINS = 2          -- asesinato no verificado (enemigo sin addon), por el factor de nivel
E.KILL_DAY_CAP = 20       -- maximo de asesinatos no verificados que pagan al dia
E.KILL_VICTIM_CAP = 3     -- maximo por la misma victima al dia
E.POINT_MIN_PER_COIN = 5  -- 1 moneda cada 5 min en un punto de control
E.POINT_DAY_CAP = 12      -- maximo de monedas al dia por presencia

-- Tienda
E.ITEMS = {
  { id = "shield", name = T("Escudo"), cost = 40, dur = 1800,
    desc = T("30 min sin aparecer en el radar, avistamientos ni alertas de los enemigos. Bloquea rastreos.") },
  { id = "track", name = T("Rastreo"), cost = 60, dur = 180, target = true,
    desc = T("3 min viendo en tu mapa la posición exacta de un enemigo con el addon. Él recibe un aviso.") },
  { id = "bounty", name = T("Recompensa por cabeza"), cost = 0, target = true, amount = true,
    desc = T("Pones monedas sobre un jugador con el addon. Quien lo venza en mundo abierto se las lleva.") },
  { id = "boost", name = T("Potenciador x2"), cost = 80, dur = 3600,
    desc = T("Durante 1 h ganas el doble de monedas.") },
  { id = "banner", name = T("Estandarte de zona"), cost = 120, dur = 7200,
    desc = T("2 h: la influencia de tu facción en la zona donde estás cuenta un 50 % más.") },
  { id = "point", name = T("Punto de control propio"), cost = 200, dur = 7 * DAY, named = true,
    desc = T("Crea un punto de control en tu posición durante 7 días.") },
  { id = "title", name = T("Título"), cost = 100, title = true,
    desc = T("Un título para tu tooltip. Se equipa el último que compres.") },
}
E.ITEM = {}
for _, it in ipairs(E.ITEMS) do E.ITEM[it.id] = it end
-- Ponerse un titulo de logro (gratis; solo vale si esta desbloqueado). No sale en la tienda.
E.ITEM.atitle = { id = "atitle", name = T("Título de logro"), cost = 0 }

E.TITLES = { T("el Implacable"), T("Cazarrecompensas"), T("Sombra del bosque"), T("Señor del territorio"), T("el Vengador"), T("Azote de la facción") }

-- Misiones diarias (iguales para todos; cambian cada dia)
E.DAILY_POOL = {
  { id = "d1", text = T("Consigue 2 victorias en mundo abierto"), metric = "wworld", need = 2, reward = 25 },
  { id = "d2", text = T("Mata a 5 enemigos"), metric = "kill", need = 5, reward = 20 },
  { id = "d3", text = T("Gana 3 duelos"), metric = "wduel", need = 3, reward = 15 },
  { id = "d4", text = T("Pasa 20 minutos en puntos de control"), metric = "pmin", need = 20, reward = 20 },
  { id = "d5", text = T("Vence a un enemigo de tu nivel o superior"), metric = "hard", need = 1, reward = 25 },
  { id = "d6", text = T("Pasa 60 minutos en mundo abierto"), metric = "zmin", need = 60, reward = 10, off = true }, -- quitada (0.16.7)
  { id = "d7", text = T("Véngate de quien te ha vencido"), metric = "revenge", need = 1, reward = 30 },
}

-- Misiones de progreso: duran hasta que se completan y entonces las sustituye la
-- siguiente, un poco mas dificil (y con mas premio). Cada jugador lleva su nivel.
E.CHAINS = {
  { id = "c1", name = T("Cazador incansable"), metric = "kill", unit = T("enemigos"), need = 5, reward = 30, verb = T("Mata a %d enemigos") },
  { id = "c2", name = T("Guardián del territorio"), metric = "pmin", unit = T("minutos"), need = 30, reward = 30, verb = T("Pasa %d minutos en puntos de control") },
  { id = "c3", name = T("Azote del enemigo"), metric = "wworld", unit = T("victorias"), need = 3, reward = 30, verb = T("Consigue %d victorias en mundo abierto") },
}
function E.chainNeed(ch, tier)
  return math.max(1, math.floor(ch.need * (ns.cfg("chainGrow") or 1.5) ^ (tier - 1) + 0.5))
end
function E.chainReward(ch, tier)
  return math.max(1, math.floor(ch.reward * (ns.cfg("chainRewardGrow") or 1.3) ^ (tier - 1) + 0.5))
end

function E.dailyFor(day)
  local out, used = {}, {}
  local pool = {}
  for _, m in ipairs(E.DAILY_POOL) do if not m.off then pool[#pool + 1] = m end end
  local n = #pool
  local want = math.max(1, math.min(n, math.floor(ns.cfg("dailyCount") or 5)))
  local function gcd(a, b) while b ~= 0 do a, b = b, a % b end return a end
  local step = 1 -- paso que recorre todo el bote sin repetir (primo con su tamano)
  for _, s in ipairs({ 3, 5, 7, 1 }) do if gcd(s, n) == 1 then step = s; break end end
  local i = 0
  while #out < want and i < 40 do
    local idx = ((day * 7 + i * step) % n) + 1
    if not used[idx] then used[idx] = true; out[#out + 1] = pool[idx] end
    i = i + 1
  end
  return out
end

local function round(v) return math.floor(v + 0.5) end

-- Aplica la configuracion vigente (la publica el administrador)
function E.applyConfig()
  local c = ns.cfg
  E.WORLD_RATE, E.DUEL_RATE, E.POINT_BONUS = c("worldRate"), c("duelRate"), c("pointBonus")
  E.KILL_COINS, E.KILL_DAY_CAP, E.KILL_VICTIM_CAP = c("killCoins"), c("killDayCap"), c("killVictimCap")
  E.POINT_MIN_PER_COIN, E.POINT_DAY_CAP = math.max(1, c("pointMinPerCoin")), c("pointDayCap")
  E.MIN_BOUNTY = c("minBounty")
  local price = { shield = "pShield", track = "pTrack", boost = "pBoost", banner = "pBanner", point = "pPoint", title = "pTitle" }
  local dur = { shield = "dShield", track = "dTrack", boost = "dBoost", banner = "dBanner" }
  for id, key in pairs(price) do E.ITEM[id].cost = math.floor(c(key)) end
  for id, key in pairs(dur) do E.ITEM[id].dur = math.floor(c(key) * 60) end
  E.ITEM.point.dur = math.floor(c("dPoint") * DAY)
  for i, m in ipairs(E.DAILY_POOL) do
    m.reward = math.floor(c("rd" .. i) or m.reward)
    m.need = math.max(1, math.floor(c("nd" .. i) or m.need))
  end
  for i, ch in ipairs(E.CHAINS) do
    ch.need = math.max(1, math.floor(c("cn" .. i)))
    ch.reward = math.max(1, math.floor(c("cr" .. i)))
  end
  -- Textos con las cantidades vigentes
  E.DAILY_POOL[1].text = T("Consigue ") .. E.DAILY_POOL[1].need .. T(" victoria(s) en mundo abierto")
  E.DAILY_POOL[2].text = T("Mata a ") .. E.DAILY_POOL[2].need .. T(" enemigo(s)")
  E.DAILY_POOL[3].text = T("Gana ") .. E.DAILY_POOL[3].need .. T(" duelo(s)")
  E.DAILY_POOL[4].text = T("Pasa ") .. E.DAILY_POOL[4].need .. T(" minutos en puntos de control")
  E.DAILY_POOL[5].text = T("Vence a ") .. E.DAILY_POOL[5].need .. T(" enemigo(s) de tu nivel o superior")
  E.DAILY_POOL[6].text = T("Pasa ") .. E.DAILY_POOL[6].need .. T(" minutos en mundo abierto")
  E.DAILY_POOL[7].text = T("Véngate ") .. E.DAILY_POOL[7].need .. T(" vez/veces de quien te ha vencido")
  local fmtm = function(sec) return sec >= 3600 and (math.floor(sec / 360) / 10 .. T(" h")) or (math.floor(sec / 60) .. T(" min")) end
  local rp = math.floor((c("rankPower") or 0.1) * 100 + 0.5)
  E.ITEM.shield.desc = fmtm(E.ITEM.shield.dur) .. " (+" .. rp .. T(" % por cada rango) sin aparecer en el radar, avistamientos ni alertas de los enemigos. Bloquea rastreos de tu rango o inferior.")
  E.ITEM.track.desc = fmtm(E.ITEM.track.dur) .. " (+" .. rp .. T(" % por cada rango) viendo en tu mapa la posición exacta de un enemigo con el addon. Atraviesa escudos de rango inferior al tuyo. Él recibe un aviso.")
  E.ITEM.bounty.desc = T("Pones monedas (mínimo ") .. E.MIN_BOUNTY .. T(") sobre un jugador con el addon. Quien lo venza en mundo abierto se lleva las monedas y tú, ") ..
    (math.floor((c("bountyShare") or 0.5) * 100 + 0.5) == 50 and T("la mitad") or (math.floor((c("bountyShare") or 0.5) * 100 + 0.5) .. " %")) .. T(" de sus puntos por ese asesinato.")
  E.ITEM.boost.desc = T("Durante ") .. fmtm(E.ITEM.boost.dur) .. T(" ganas el doble de monedas.")
  E.ITEM.banner.desc = fmtm(E.ITEM.banner.dur) .. T(": la influencia de tu facción en la zona donde estás cuenta x") .. ns.cfg("bannerMult") .. "."
  E.ITEM.point.desc = T("Crea un punto de control (") .. c("pointRadius") .. T(" m) en tu posición durante ") .. math.floor(c("dPoint")) .. T(" días. No en ciudades; solo en territorio en disputa.")
end
E.MIN_BOUNTY = 10

---------------------------------------------------------------------------
-- Calculo (lo llama Rules.resolve)
---------------------------------------------------------------------------
-- ctx: recs, victories, cpoints, adminRecs, tagOf, now, levelMult
function E.compute(ctx)
  E.applyConfig()
  local recs, now = ctx.recs, ctx.now
  local events = {}  -- { ts, tag, delta, reason, earn = true/false, v = victoria }
  local function earn(ts, tag, delta, reason, extra)
    if not tag or delta == 0 then return end
    local e = { ts = ts, tag = tag, delta = delta, reason = reason, earn = true }
    if extra then for k, v in pairs(extra) do e[k] = v end end
    events[#events + 1] = e
  end

  -- Indices utiles
  local verifiedKill = {}   -- "tag|victimkey|minuto" de victorias verificadas
  local metrics = {}        -- tag -> lista de { ts, metric, amount }
  local function metric(tag, ts, m, amount)
    if not tag then return end
    metrics[tag] = metrics[tag] or {}
    table.insert(metrics[tag], { ts = ts, m = m, a = amount or 1 })
  end
  local lastWorldWin = {}   -- "ganador>vencido" -> ts (para la venganza)

  -- 1) Victorias verificadas
  local sorted = {}
  for _, v in ipairs(ctx.victories) do if v.status == "ok" then sorted[#sorted + 1] = v end end
  table.sort(sorted, function(a, b) return a.ts < b.ts end)
  for _, v in ipairs(sorted) do
    local inPoint = false
    if v.kind == "world" then
      local d = recs[v.key]
      if d and d.t == "D" and d.x then
        for _, cp in pairs(ctx.cpoints) do
          if cp.inst == d.inst and math.sqrt((cp.wx - d.x) ^ 2 + (cp.wy - d.y) ^ 2) <= cp.radius then inPoint = true end
        end
      end
    end
    for i, w in ipairs(v.winners) do
      local pts = v.points[w.tag] or 0
      local coins = round(pts * (v.kind == "world" and E.WORLD_RATE or E.DUEL_RATE) * (inPoint and E.POINT_BONUS or 1))
      if coins < 1 then coins = 1 end
      earn(v.ts, w.tag, coins, (v.kind == "world" and T("Victoria sobre ") or T("Duelo ganado a ")) .. ns.short(v.victim.tag) ..
        (inPoint and T(" (punto de control)") or ""), { v = v, first = (i == 1) })
      verifiedKill[w.tag .. "|" .. (ns.charKey(v.victim.char or "") or "") .. "|" .. math.floor(v.ts / 60)] = true
      if v.kind == "world" then
        metric(w.tag, v.ts, "wworld")
        if v.victim.lvl and w.lvl and v.victim.lvl >= w.lvl then metric(w.tag, v.ts, "hard") end
        local prev = lastWorldWin[v.victim.tag .. ">" .. w.tag]
        if prev and v.ts - prev <= ns.cfg("revengeHours") * 3600 then metric(w.tag, v.ts, "revenge") end
        lastWorldWin[w.tag .. ">" .. v.victim.tag] = v.ts
      else
        metric(w.tag, v.ts, "wduel")
      end
    end
  end

  -- 2) Asesinatos sin verificar. Enemigos sin addon: como una victoria de mundo
  -- (puntos calculados en Rules). Con addon pero sin confirmar: pocas monedas, con topes
  local kills = {}
  for id, r in pairs(recs) do if r.t == "K" then kills[#kills + 1] = r end end
  table.sort(kills, function(a, b) return a.ts < b.ts end)
  local perDay, perVictim, seenKill = {}, {}, {}
  for _, k in ipairs(kills) do
    local tag = ns.authorOf(k.id)
    local vkey = ns.charKey(k.vchar or "") or "?"
    local dkey = tag .. "|" .. vkey .. "|" .. math.floor(k.ts / 30)
    local unvFirst = ctx.unvPts and ctx.unvPts[k.id]
    if unvFirst and seenKill[dkey] then
      -- la prueba elegida para un asesinato sin addon paga aunque haya otra antes
      earn(k.ts, tag, math.max(1, round(unvFirst * E.WORLD_RATE)), T("Asesinato: ") .. ns.fullName(k.vchar))
    end
    if not seenKill[dkey] then -- un mismo asesinato puede tener varias pruebas
      seenKill[dkey] = true
      metric(tag, k.ts, "kill")
      local m = math.floor(k.ts / 60)
      local verified = verifiedKill[tag .. "|" .. vkey .. "|" .. m] or verifiedKill[tag .. "|" .. vkey .. "|" .. (m - 1)]
        or verifiedKill[tag .. "|" .. vkey .. "|" .. (m + 1)]
      local unv = ctx.unvPts and ctx.unvPts[k.id]
      if unv then
        -- enemigo sin el addon: monedas como una victoria de mundo (puntos x tasa), sin tope
        earn(k.ts, tag, math.max(1, round(unv * E.WORLD_RATE)), T("Asesinato: ") .. ns.fullName(k.vchar))
      elseif not verified and ctx.tagOf and ctx.tagOf(k.vchar) == nil then
        -- otra prueba del mismo asesinato sin addon (ya pagado) o fuera de tope
      elseif not verified then
        local day = math.floor(k.ts / DAY)
        local dk, vk = tag .. "|" .. day, tag .. "|" .. day .. "|" .. vkey
        perDay[dk] = (perDay[dk] or 0) + 1
        perVictim[vk] = (perVictim[vk] or 0) + 1
        if perDay[dk] <= E.KILL_DAY_CAP and perVictim[vk] <= E.KILL_VICTIM_CAP then
          local coins = math.max(1, round(E.KILL_COINS * ctx.levelMult(k.vlvl, k.lvl)))
          earn(k.ts, tag, coins, T("Asesinato: ") .. ns.fullName(k.vchar))
        end
      end
    end
  end

  -- 3) Presencia (puntos de control y mundo abierto)
  local pointDay = {}
  local zs = {}
  for id, r in pairs(recs) do if r.t == "Z" and r.area and r.min then zs[#zs + 1] = r end end
  table.sort(zs, function(a, b) return a.ts < b.ts end)
  for _, r in ipairs(zs) do
    local tag = ns.authorOf(r.id)
    if r.area:sub(1, 2) == T("p:") then
      metric(tag, r.ts, "pmin", r.min)
      local dk = tag .. "|" .. math.floor(r.ts / DAY)
      local before = pointDay[dk] or 0
      local after = math.min(E.POINT_DAY_CAP, before + r.min / E.POINT_MIN_PER_COIN)
      pointDay[dk] = after
      local coins = math.floor(after) - math.floor(before)
      if coins > 0 then earn(r.ts, tag, coins, T("Presencia en punto de control")) end
    else
      metric(tag, r.ts, "zmin", r.min)
    end
  end

  -- 4) Misiones diarias
  local daily = {}
  for tag, list in pairs(metrics) do
    table.sort(list, function(a, b) return a.ts < b.ts end)
    local acc = {}
    for _, e in ipairs(list) do
      local day = math.floor(e.ts / DAY)
      acc[day] = acc[day] or {}
      local a = acc[day]
      a[e.m] = (a[e.m] or 0) + e.a
      for _, ms in ipairs(E.dailyFor(day)) do
        local key = tag .. "|" .. day .. "|" .. ms.id
        if ms.metric == e.m and not daily[key] and a[e.m] >= ms.need then
          daily[key] = e.ts
          earn(e.ts, tag, ms.reward, T("Misión diaria: ") .. ms.text)
        end
      end
    end
  end

  -- 4b) Misiones de progreso: al completar una, la siguiente pide mas (y paga mas)
  local chains = {}
  for tag, list in pairs(metrics) do
    local st = {}
    for _, ch in ipairs(E.CHAINS) do st[ch.id] = { tier = 1, acc = 0 } end
    for _, e in ipairs(list) do -- (ya ordenada por tiempo)
      for _, ch in ipairs(E.CHAINS) do
        if ch.metric == e.m then
          local s = st[ch.id]
          s.acc = s.acc + e.a
          local guard = 0
          while s.acc >= E.chainNeed(ch, s.tier) and guard < 50 do
            s.acc = s.acc - E.chainNeed(ch, s.tier)
            earn(e.ts, tag, E.chainReward(ch, s.tier), T("Misión de progreso: ") .. ch.name .. T(" (nivel ") .. s.tier .. ")")
            s.tier = s.tier + 1
            guard = guard + 1
          end
        end
      end
    end
    chains[tag] = st
  end

  -- 5) Misiones del administrador y ajustes de monedas
  local missions = {}
  for _, a in ipairs(ctx.adminRecs) do
    if a.action == "mission" and a.target and a.value then
      local f = ns.split(a.value, "/")
      local m = { id = a.target, title = a.note or T("Misión"), type = f[1], ts = a.ts }
      if m.type == "kill" then
        m.victim, m.reward, m.expires = f[2], tonumber(f[3]) or 0, tonumber(f[4]) or (a.ts + 7 * DAY)
      elseif m.type == "zone" then
        m.zone, m.need, m.reward, m.expires = f[2], tonumber(f[3]) or 1, tonumber(f[4]) or 0, tonumber(f[5]) or (a.ts + 7 * DAY)
      end
      missions[a.target] = m
    elseif a.action == "mdel" and a.target then
      missions[a.target] = nil
    elseif a.action == "coins" and a.target and tonumber(a.value) then
      events[#events + 1] = { ts = a.ts, tag = a.target, delta = tonumber(a.value), reason = T("Ajuste del administrador") ..
        (a.note and (": " .. a.note) or ""), earn = false }
    end
  end
  -- Premios de los logros (los calcula Rules en una segunda pasada)
  for _, e in ipairs(ctx.extra or {}) do events[#events + 1] = e end
  local missionDone = {} -- id -> { tag -> ts }
  for id, m in pairs(missions) do
    missionDone[id] = {}
    local count = {}
    for _, v in ipairs(sorted) do
      if v.kind == "world" and v.ts >= m.ts and v.ts <= m.expires then
        for _, w in ipairs(v.winners) do
          if not missionDone[id][w.tag] then
            local ok = false
            if m.type == "kill" and v.victim.tag == m.victim then ok = true end
            if m.type == "zone" and v.zone == m.zone then
              count[w.tag] = (count[w.tag] or 0) + 1
              ok = count[w.tag] >= m.need
            end
            if ok then
              missionDone[id][w.tag] = v.ts
              earn(v.ts, w.tag, m.reward, T("Misión: ") .. m.title)
            end
          end
        end
      end
    end
  end

  -- 6) Compras
  for id, r in pairs(recs) do
    if r.t == "B" then
      events[#events + 1] = { ts = r.ts, tag = ns.authorOf(id), buy = r }
    end
  end

  -- 7) Proceso cronologico: saldo, potenciadores, compras y recompensas
  table.sort(events, function(a, b)
    if a.ts ~= b.ts then return a.ts < b.ts end
    if (a.buy ~= nil) ~= (b.buy ~= nil) then return a.buy == nil end -- ganancias antes que compras
    return (a.reason or (a.buy and a.buy.id) or "") < (b.reason or (b.buy and b.buy.id) or "")
  end)
  local balance, log = {}, {}
  local boosts, shields, tracks, banners, titles, bounties, points = {}, {}, {}, {}, {}, {}, {}
  local titleHist = {} -- todos los titulos que se ha puesto cada uno (los de logro se validan despues)
  local function addLog(tag, ts, delta, reason)
    log[tag] = log[tag] or {}
    table.insert(log[tag], { ts = ts, delta = delta, reason = reason })
  end
  local function boosted(tag, ts)
    for _, b in ipairs(boosts[tag] or {}) do if ts >= b.from and ts <= b.to then return true end end
    return false
  end
  local function shieldUntil(tag, ts)
    for _, s in ipairs(shields[tag] or {}) do if ts >= s.from and ts <= s.to then return s.to, s end end
    return nil
  end
  for _, e in ipairs(events) do
    local tag = e.tag
    balance[tag] = balance[tag] or 0
    if e.buy then
      local r = e.buy
      local it = E.ITEM[r.item]
      local cost = it and (it.amount and math.floor(tonumber(r.value) or 0) or it.cost) or nil
      -- Descuento por los puntos de control de la faccion del comprador (no en recompensas)
      if cost and it and not it.amount and ctx.discount then
        cost = math.floor(cost * (1 - (ctx.discount(r.fac, r.ts) or 0)) + 0.5)
      end
      local valid = it and cost and cost >= 0 and balance[tag] >= cost
      if it and it.amount and (cost or 0) < E.MIN_BOUNTY then valid = false end
      if it and it.target and (not r.target or r.target == tag) then valid = false end
      r.valid = valid and true or false
      if valid then
        balance[tag] = balance[tag] - cost
        if cost > 0 then addLog(tag, r.ts, -cost, T("Compra: ") .. it.name .. (r.target and (" (" .. ns.short(r.target) .. ")") or "")) end
        local dur = it.dur or 0
        -- Escudo y rastreo duran mas cuanto mas alto es el rango de quien los compra
        local rk = ctx.rankIdx and ctx.rankIdx(tag) or 1
        if r.item == "shield" or r.item == "track" then dur = math.floor(dur * (1 + (ns.cfg("rankPower") or 0.1) * (rk - 1))) end
        local to = r.ts + dur
        if r.item == "boost" then
          boosts[tag] = boosts[tag] or {}; table.insert(boosts[tag], { from = r.ts, to = to })
        elseif r.item == "shield" then
          shields[tag] = shields[tag] or {}; table.insert(shields[tag], { from = r.ts, to = to, rank = rk })
        elseif r.item == "track" then
          tracks[#tracks + 1] = { buyer = tag, target = r.target, from = r.ts, to = to, id = r.id, rank = rk }
        elseif r.item == "banner" then
          banners[#banners + 1] = { zone = r.value, fac = r.fac, from = r.ts, to = to, buyer = tag }
        elseif r.item == "title" then
          titles[tag] = r.value
          titleHist[tag] = titleHist[tag] or {}
          table.insert(titleHist[tag], { value = r.value or "", ach = false })
        elseif r.item == "atitle" then
          titles[tag] = (r.value and r.value ~= "") and r.value or nil
          titleHist[tag] = titleHist[tag] or {}
          table.insert(titleHist[tag], { value = r.value or "", ach = true })
        elseif r.item == "bounty" then
          bounties[#bounties + 1] = { buyer = tag, target = r.target, amount = cost, ts = r.ts, id = r.id }
        elseif r.item == "point" and r.value then
          local v = ns.split(r.value, "/")
          local cp = { id = "b" .. r.id, name = r.note or T("Punto"), map = tonumber(v[1]), mx = tonumber(v[2]), my = tonumber(v[3]),
            wx = tonumber(v[4]), wy = tonumber(v[5]), inst = tonumber(v[6]), radius = ns.cfg("pointRadius"), ts = r.ts,
            zone = v[8] ~= "" and v[8] or nil,
            expires = to, owner = tag }
          if cp.wx and cp.wy then points[cp.id] = cp end
        end
      end
    else
      local delta = e.delta
      if e.earn and boosted(tag, e.ts) then delta = delta * 2 end
      balance[tag] = balance[tag] + delta
      addLog(tag, e.ts, delta, e.reason .. ((e.earn and delta ~= e.delta) and T(" (x2)") or ""))
      -- Recompensas por cabeza: la primera victoria de mundo sobre el objetivo las cobra
      if e.v and e.first and e.v.kind == "world" then
        for _, b in ipairs(bounties) do
          if not b.claimed and b.target == e.v.victim.tag and e.v.ts > b.ts then
            b.claimed = e.v.ts
            b.vkey = e.v.key
            local n = #e.v.winners
            local share = math.floor(b.amount / n)
            b.winners = {}
            for _, w in ipairs(e.v.winners) do
              balance[w.tag] = (balance[w.tag] or 0) + share
              addLog(w.tag, e.v.ts, share, T("Recompensa por ") .. ns.short(b.target))
              b.winners[#b.winners + 1] = w.tag
            end
          end
        end
      end
    end
  end

  -- Efectos activos ahora
  local active = { shield = {}, track = {}, boost = {} }
  for tag, list in pairs(shields) do
    for _, s in ipairs(list) do if now >= s.from and now <= s.to then active.shield[tag] = s.to end end
  end
  for tag, list in pairs(boosts) do
    for _, b in ipairs(list) do if now >= b.from and now <= b.to then active.boost[tag] = b.to end end
  end
  for _, t in ipairs(tracks) do
    if now >= t.from and now <= t.to then
      -- El escudo bloquea el rastreo si su rango es igual o mayor que el de quien rastrea
      local until_ = shieldUntil(t.target, now)
      local trk = ctx.rankIdx and ctx.rankIdx(t.buyer) or 1
      local shr = ctx.rankIdx and ctx.rankIdx(t.target) or 1
      t.blocked = until_ ~= nil and shr >= trk
      t.pierced = until_ ~= nil and not t.blocked
      active.track[#active.track + 1] = t
    end
  end
  for id, cp in pairs(points) do if cp.expires < now then points[id] = nil end end

  -- Progreso de las misiones diarias de hoy
  local today = math.floor(now / DAY)
  local progress = {}
  for tag, list in pairs(metrics) do
    local a = {}
    for _, e in ipairs(list) do if math.floor(e.ts / DAY) == today then a[e.m] = (a[e.m] or 0) + e.a end end
    progress[tag] = a
  end

  for tag, b in pairs(balance) do balance[tag] = round(b) end
  for tag, l in pairs(log) do table.sort(l, function(a, b) return a.ts > b.ts end) end

  return {
    balance = balance, log = log, active = active, banners = banners, titles = titles, titleHist = titleHist,
    bounties = bounties, points = points, tracks = tracks, missions = missions, missionDone = missionDone,
    daily = E.dailyFor(today), dailyDone = daily, today = today, progress = progress, chains = chains,
    shieldUntil = shieldUntil,
  }
end

---------------------------------------------------------------------------
-- Comprar
---------------------------------------------------------------------------
-- Descuento actual de mi faccion por los puntos de control que tiene
function E.myDiscount()
  local pre = ns.Rules._preContrib
  if not pre then return 0, 0 end
  return ns.Rules.discountAt(pre, ns.me.fac, ns.now())
end

-- Precio actual de un articulo para mi (con el descuento de mi faccion)
function E.price(item)
  local it = E.ITEM[item]
  if not it or it.amount then return it and it.cost or 0 end
  return math.floor(it.cost * (1 - E.myDiscount()) + 0.5)
end

function E.buy(item, target, value, note)
  local it = E.ITEM[item]
  if not it or not ns.ready then return false, T("Artículo desconocido") end
  local res = ns.results
  local bal = res and res.eco and res.eco.balance[ns.me.tag] or 0
  local cost = it.amount and math.floor(tonumber(value) or 0) or E.price(item)
  if it.amount and cost < E.MIN_BOUNTY then return false, T("La recompensa mínima es de ") .. E.MIN_BOUNTY .. T(" monedas.") end
  if bal < cost then return false, T("No tienes monedas suficientes (") .. bal .. "/" .. cost .. ")." end
  if it.target and (not target or target == ns.me.tag) then return false, T("Elige un jugador.") end
  if item == "banner" then
    if ns.inInstance() or not ns.me.zone or ns.me.zone == "" then return false, T("Tienes que estar en mundo abierto.") end
    value = ns.me.zone
  elseif item == "point" then
    local okP, why = ns.pointPlaceOK()
    if not okP then return false, why end
    local wx, wy, inst = ns.worldPos()
    if not wx then return false, T("No se puede leer tu posición aquí.") end
    local map, mx, my = ns.Radar.mapPos()
    local f4 = function(v) return v and string.format("%.4f", v) or "" end
    value = table.concat({ ns.S(map), f4(mx), f4(my), ns.S(wx), ns.S(wy), ns.S(inst or 0), ns.S(ns.cfg("pointRadius")),
      ns.clean(ns.me.zone or "") }, "/")
  end
  ns.Ledger.create("B", { item = item, target = target, value = value, cost = cost, note = note, fac = ns.me.fac })
  return true
end

---------------------------------------------------------------------------
-- Consultas y avisos
---------------------------------------------------------------------------
function E.balance(tag)
  local res = ns.results
  return res and res.eco and res.eco.balance[tag or ns.me.tag] or 0
end

-- ¿Tiene escudo activo este personaje o BattleTag?
function E.shielded(charOrTag)
  local res = ns.results
  if not res or not res.eco or not charOrTag then return false end
  local tag = charOrTag:find("#") and charOrTag or res.tagOf(charOrTag)
  local to = tag and res.eco.active.shield[tag]
  return to ~= nil and ns.now() <= to
end

function E.titleOf(tag)
  local res = ns.results
  return res and res.eco and res.eco.titles[tag]
end

function E.bountyOn(tag)
  local res = ns.results
  local total = 0
  for _, b in ipairs(res and res.eco and res.eco.bounties or {}) do
    if b.target == tag and not b.claimed then total = total + b.amount end
  end
  return total
end

ns.listen("RESULTS", function(res)
  if not ns.ready or not res.eco then return end
  local db, me = ns.db, ns.me.tag
  db.ecoSeen = db.ecoSeen or 0
  local newest = db.ecoSeen
  -- Ganancias destacadas nuevas (misiones y recompensas)
  for _, l in ipairs(res.eco.log[me] or {}) do
    if l.ts > db.ecoSeen then
      if l.ts > newest then newest = l.ts end
      if l.delta > 0 and (l.reason:find("^Misión") or l.reason:find("^Recompensa") or l.reason:find("^Daily mission") or l.reason:find("^Progression mission") or l.reason:find("^Mission") or l.reason:find("^Bounty")) and res.time - l.ts < DAY then
        ns.notify("coins", string.format(T("|cffffd100+%d monedas|r · %s"), l.delta, l.reason))
      end
    end
  end
  db.ecoSeen = newest
  -- Rastreos y recompensas sobre mi
  db.trackSeen = db.trackSeen or {}
  for _, t in ipairs(res.eco.active.track) do
    if t.target == me and not db.trackSeen[t.id] then
      db.trackSeen[t.id] = true
      ns.notify("threats", T("|cffff4040¡") .. ns.short(t.buyer) .. T(" te está rastreando durante ") .. math.max(1, math.floor((t.to - t.from) / 60 + 0.5)) .. T(" minutos!|r") ..
        (t.blocked and T(" Tu escudo lo bloquea.") or (t.pierced and T(" Su rango es mayor que el tuyo: atraviesa tu escudo.")
          or T(" Un escudo de tu rango o superior lo bloquearía."))))
    end
  end
  db.bountySeen = db.bountySeen or {}
  for _, b in ipairs(res.eco.bounties) do
    if b.target == me and not b.claimed and not db.bountySeen[b.id] then
      db.bountySeen[b.id] = true
      ns.notify("threats", "|cffff4040" .. ns.short(b.buyer) .. T(" ha puesto ") .. b.amount .. T(" monedas por tu cabeza.|r"))
    end
  end
end)
end) -- ns.defer
