-- KODE PvP - Resumen (pantalla principal estilo SCADA): indicadores, barras y
-- pilotos de estado. Los colores salen del tema elegido (Theme.lua).
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local D = {}
ns.Dash = D

local W = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local panel, tiles, boxes, bars, lamps, feed = nil, {}, {}, {}, {}, {}
local stats

local function tex(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
  t:SetTexture(W)
  return t
end

local function fs(parent, size, flags)
  local f = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if size then pcall(f.SetFont, f, FONT, size, flags or "") end
  f:SetJustifyH("LEFT")
  return f
end

-- Recuadro con fondo y borde de 1 px (colores del tema al refrescar)
local function box(parent, x, y, w, h, title)
  local b = CreateFrame("Frame", nil, parent)
  b:SetPoint("TOPLEFT", x, y)
  b:SetSize(w, h)
  b.bg = tex(b, "BACKGROUND", 1)
  b.bg:SetAllPoints()
  b.edges = {}
  for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 },
    { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
    local e = tex(b, "BORDER")
    e:SetPoint(pts[1]); e:SetPoint(pts[2])
    if pts[3] == 1 then e:SetWidth(1) else e:SetHeight(1) end
    b.edges[i] = e
  end
  if title then
    b.title = fs(b, 10, "")
    b.title:SetPoint("TOPLEFT", 8, -6)
    b.title:SetText(title)
  end
  boxes[#boxes + 1] = b
  return b
end

-- Indicador: etiqueta, valor grande y subtitulo
local function tile(x, label, parent, y, w, h)
  local t = box(parent or panel, x, y or 0, w or D.tileW or 128, h or 64, label)
  t.value = fs(t, 22, "")
  t.value:SetPoint("TOPLEFT", 8, -20)
  t.sub = fs(t, 9, "")
  t.sub:SetPoint("BOTTOMLEFT", 8, 5)
  tiles[#tiles + 1] = t
  return t
end

-- Barra de progreso con texto encima
local function bar(parent, x, y, w, h)
  local b = CreateFrame("Frame", nil, parent)
  b:SetPoint("TOPLEFT", x, y)
  b:SetSize(w, h)
  b.bg = tex(b, "ARTWORK", 0)
  b.bg:SetAllPoints()
  b.fill = tex(b, "ARTWORK", 1)
  b.fill:SetPoint("TOPLEFT"); b.fill:SetPoint("BOTTOMLEFT")
  b.fill2 = tex(b, "ARTWORK", 1) -- segunda parte (barra partida)
  b.fill2:SetPoint("TOPRIGHT"); b.fill2:SetPoint("BOTTOMRIGHT")
  b.fill2:Hide()
  b.text = fs(b, 11, "OUTLINE")
  b.text:SetPoint("LEFT", 6, 0)
  b.right = fs(b, 11, "OUTLINE")
  b.right:SetPoint("RIGHT", -6, 0)
  b.right:SetJustifyH("RIGHT")
  b.w = w
  bars[#bars + 1] = b
  return b
end

local function setBar(b, frac, left, right)
  frac = math.max(0, math.min(1, frac or 0))
  b.fill:SetWidth(math.max(0.01, b.w * frac))
  b.fill:SetShown(frac > 0)
  b.text:SetText(left or "")
  b.right:SetText(right or "")
end

-- Piloto de estado: cuadradito de color + texto
local function lamp(parent, x, y)
  local l = CreateFrame("Frame", nil, parent)
  l:SetPoint("TOPLEFT", x, y)
  l:SetSize(210, 16)
  l.dot = tex(l, "ARTWORK")
  l.dot:SetSize(9, 9)
  l.dot:SetPoint("LEFT", 0, 0)
  l.text = fs(l, 11, "")
  l.text:SetPoint("LEFT", 15, 0)
  l.text:SetWidth(200)
  lamps[#lamps + 1] = l
  return l
end

local LAMP = { ok = { 0.25, 0.9, 0.3 }, warn = { 1, 0.7, 0.1 }, bad = { 1, 0.25, 0.2 }, off = { 0.4, 0.4, 0.4 } }
local function setLamp(l, state, text)
  local c = LAMP[state] or LAMP.off
  l.dot:SetColorTexture(c[1], c[2], c[3], 1)
  l.text:SetText(text)
end

-- Navegar a una seccion del menu (o a una ficha)
local function go(id) if ns.UI and ns.UI.openMenu then ns.UI.openMenu(id) end end
D.go = go

-- (0.17.4) Recuadro interactivo: resalta al pasar el raton, tooltip y clic
local function clickable(b, fn, tip)
  if not b or not b.EnableMouse then return b end
  b:EnableMouse(true)
  b.hl = b.hl or tex(b, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(1, 0.82, 0, 0.08)
  b:SetScript("OnMouseUp", function(self, btn) if btn ~= "RightButton" and fn then fn() end end)
  b:SetScript("OnEnter", function(self)
    if self.hl then self.hl:Show() end
    if tip and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(tip, 1, 0.82, 0)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self) if GameTooltip then GameTooltip:Hide() end end)
  return b
end
D.clickable = clickable

-- Lineas de texto con boton propio: cada una puede abrir algo (una ficha, una seccion)
local function lineButton(parent, f, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2)
  b:SetSize(w, 18)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(1, 0.82, 0, 0.15)
  b:SetScript("OnClick", function(self) if self.fn then self.fn() end end)
  b:SetScript("OnEnter", function(self)
    if self.tip and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.tip, 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:Hide()
  f.btn = b
  return b
end
-- Pone el texto de una linea y lo que hace al hacer clic (fn nil = nada)
local function setLine(f, text, fn, tip)
  f:SetText(text or "")
  if f.btn then
    f.btn.fn, f.btn.tip = fn, tip or (fn and T("Clic: ver su ficha")) or nil
    if fn and text and text ~= "" then f.btn:Show() else f.btn:Hide() end
  end
end
D.setLine = setLine
local function playerLink(tag) return tag and function() D.openPlayer(tag) end or nil end
D.playerLink = playerLink

-- Lista con titulo y N lineas clicables
local function listBoxAt(parent, x, y, w, h, title, n)
  local b = box(parent, x, y, w, h, title)
  b.lines = {}
  for i = 1, n do
    local f = fs(b, 11, "")
    f:SetPoint("TOPLEFT", 8, -24 - (i - 1) * 19)
    f:SetWidth(w - 16)
    f:SetWordWrap(false)
    lineButton(b, f, w - 12)
    b.lines[i] = f
    feed[#feed + 1] = f
  end
  return b
end
D.listBoxAt = listBoxAt

-- (0.17.4) Resumen de la comunidad: tus indicadores arriba y, debajo, lo que pasa en
-- la comunidad. Cada recuadro lleva a su seccion al hacer clic.
function D.build(parent, W)
  W = W or 798
  local half = math.floor((W - 6) / 2)
  local tw = math.floor((W - 30) / 6)
  D.tileW = tw
  panel = CreateFrame("Frame", nil, parent)
  panel:SetSize(W, 476)
  D.panel = panel
  -- Fila 1: indicadores
  D.tWorld = clickable(tile(0, T("PUNTOS MUNDO")), function() go("world") end, T("Clic: ranking de mundo abierto"))
  D.tDuel = clickable(tile((tw + 6), T("PUNTOS DUELOS")), function() go("duel") end, T("Clic: ranking de duelos"))
  D.tCoins = clickable(tile((tw + 6) * 2, "MONEDAS"), function() go(T("shop:log")) end, T("Clic: tus movimientos de monedas"))
  D.tMAD = clickable(tile((tw + 6) * 3, T("MUNDO  M / A / D")), function() go("history") end, T("Clic: historial de combates"))
  D.tRatio = clickable(tile((tw + 6) * 4, T("RATIO MUNDO")), function() go("stats") end, T("Clic: estadísticas"))
  D.tStreak = clickable(tile((tw + 6) * 5, "RACHA"), function() go("ficha") end, T("Clic: tu ficha"))
  -- Fila 2: rango y facciones | misiones
  local left = clickable(box(panel, 0, -70, half, 130, T("RANGO Y FACCIONES")), function() go("stats") end, T("Clic: estadísticas por facción"))
  D.rankBar = bar(left, 8, -26, half - 16, 20)
  D.facBar = bar(left, 8, -60, half - 16, 20)
  D.facBar.fill2:Show()
  D.terr = fs(left, 11, "")
  D.terr:SetPoint("TOPLEFT", 8, -94)
  D.terr:SetWidth(half - 16)
  local right = clickable(box(panel, half + 6, -70, half, 130, T("MISIONES DE HOY")), function() go(T("shop:missions")) end, T("Clic: todas las misiones"))
  D.mis = {}
  for i = 1, 5 do D.mis[i] = bar(right, 8, -24 - (i - 1) * 20, half - 16, 17) end
  -- Fila 3: recompensas activas | enemigos mas buscados
  D.bounties = clickable(listBoxAt(panel, 0, -206, half, 130, T("RECOMPENSAS ACTIVAS"), 5), function() go(T("shop:bounties")) end, T("Clic: recompensas por cabeza"))
  D.wanted = clickable(listBoxAt(panel, half + 6, -206, half, 130, T("ENEMIGOS MÁS BUSCADOS"), 5), function() go("enemies") end, T("Clic: lista de enemigos"))
  -- Fila 4: conectados ahora | territorio y rastreos
  D.online = clickable(listBoxAt(panel, 0, -342, half, 130, T("CONECTADOS AHORA"), 5), function() go("community") end, T("Clic: miembros de la comunidad"))
  D.live = clickable(listBoxAt(panel, half + 6, -342, half, 130, T("TERRITORIO Y RASTREOS"), 5), function() go("territory") end, T("Clic: territorio"))
  return panel
end

-- Puntos de cada jugador esta semana (desde el lunes a las 00:00, hora del servidor)
function D.weekly(res)
  local now = res.time or ns.now()
  local day = math.floor(now / 86400)
  local start = (day - (day + 3) % 7) * 86400 -- 1/1/1970 fue jueves
  local out = { world = {}, duel = {} }
  for _, v in ipairs(res.victories or {}) do
    if v.status == "ok" and v.ts >= start and out[v.kind] then
      for tag, p in pairs(v.points or {}) do out[v.kind][tag] = (out[v.kind][tag] or 0) + p end
    end
  end
  local lists = {}
  for kind, t in pairs(out) do
    local l = {}
    for tag, p in pairs(t) do if p > 0 then l[#l + 1] = { tag = tag, pts = ns.round(p, 1) } end end
    table.sort(l, function(a, b) if a.pts ~= b.pts then return a.pts > b.pts end return a.tag < b.tag end)
    lists[kind] = l
  end
  return lists, start
end

-- Colores del tema
local function applyTheme()
  local th = ns.Theme.current()
  local bg, bd = th.btn.bg, th.btn.border
  for _, b in ipairs(boxes) do
    b.bg:SetColorTexture(bg[1], bg[2], bg[3], 0.55)
    for _, e in ipairs(b.edges) do e:SetColorTexture(bd[1], bd[2], bd[3], 0.8) end
    if b.title then b.title:SetTextColor(th.rows.header[1], th.rows.header[2], th.rows.header[3]) end
  end
  for _, t in ipairs(tiles) do
    t.value:SetTextColor(th.title[1], th.title[2], th.title[3])
    t.sub:SetTextColor(th.tab.text[1], th.tab.text[2], th.tab.text[3])
  end
  for _, b in ipairs(bars) do
    b.bg:SetColorTexture(0, 0, 0, 0.45)
    b.fill:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 0.75)
  end
  if D.facBar then
    D.facBar.fill:SetColorTexture(0.29, 0.55, 1, 0.85)   -- Alianza
    D.facBar.fill2:SetColorTexture(1, 0.29, 0.29, 0.85)  -- Horda
  end
  for _, l in ipairs(lamps) do l.text:SetTextColor(0.9, 0.9, 0.9) end
  for _, f in ipairs(feed) do f:SetTextColor(0.9, 0.9, 0.9) end
end

local function num(v) return ns.Rules.num(ns.round(v or 0, 1)) end

local function fmtTime(ts)
  local ok, s = pcall(date, "%d/%m %H:%M", ts)
  return ok and s or ""
end

local function agoShort(ts)
  local d = ns.now() - (ts or 0)
  if d < 60 then return T("ahora") elseif d < 3600 then return math.floor(d / 60) .. T(" min") elseif d < 86400 then return math.floor(d / 3600) .. T(" h") end
  return math.floor(d / 86400) .. T(" d")
end

function D.refresh(res)
  if not panel or not res then return end
  applyTheme()
  local me = ns.me.tag
  local s = res.standings[me] or {}
  local w = s.world or { points = 0, wins = 0, losses = 0 }
  local d = s.duel or { points = 0, wins = 0, losses = 0 }
  local rankName, idx, nextPts, nextName = ns.Rules.rankOf(w.points)
  local P = ns.Personal and ns.Personal.summary() or { streak = 0, best = 0, kills = 0, deaths = 0 }

  -- Indicadores
  D.tWorld.value:SetText(num(w.points)); D.tWorld.sub:SetText(rankName)
  D.tDuel.value:SetText(num(d.points)); D.tDuel.sub:SetText(d.wins .. T(" V / ") .. d.losses .. T(" D"))
  D.tCoins.value:SetText(ns.coin() .. " " .. tostring(ns.Economy and ns.Economy.balance() or 0)); D.tCoins.sub:SetText(T("Tienda y misiones"))
  D.tMAD.value:SetText(w.wins .. " / " .. (w.assists or 0) .. " / " .. w.losses); D.tMAD.sub:SetText(T("muertes / asist. / derrotas"))
  D.tRatio.value:SetText(w.losses > 0 and string.format("%.2f", w.wins / w.losses) or (w.wins > 0 and (w.wins .. "/0") or "-"))
  D.tRatio.sub:SetText(T("muertes por derrota"))
  D.tStreak.value:SetText(tostring(P.streak or 0)); D.tStreak.sub:SetText(T("mejor: ") .. (P.best or 0))

  -- Rango
  local from = ns.Rules.RANKS[idx] and ns.Rules.RANKS[idx][1] or 0
  if nextPts then
    setBar(D.rankBar, (w.points - from) / math.max(1, nextPts - from), rankName, num(w.points) .. " / " .. nextPts .. "  » " .. nextName)
  else
    setBar(D.rankBar, 1, rankName, T("rango máximo"))
  end
  -- Facciones (muertes y puntos de la temporada)
  local a, h = res.factions.Alliance or { points = 0, wins = 0 }, res.factions.Horde or { points = 0, wins = 0 }
  local tot = a.points + h.points
  local fa = tot > 0 and a.points / tot or 0.5
  D.facBar.fill:SetWidth(math.max(0.01, D.facBar.w * fa))
  D.facBar.fill2:SetWidth(math.max(0.01, D.facBar.w * (1 - fa)))
  D.facBar.text:SetText(string.format("Alianza %s  (%d)", num(a.points), a.wins or 0))
  D.facBar.right:SetText(string.format("(%d)  %s Horda", h.wins or 0, num(h.points)))
  local cnt = { Alliance = 0, Horde = 0, Disputada = 0, Neutral = 0 }
  for _, t in pairs(res.territory or {}) do cnt[t.owner] = (cnt[t.owner] or 0) + 1 end
  D.terr:SetText(string.format(T("Puntos de control:  |cff4a8cffAlianza %d|r   |cffff4a4aHorda %d|r   |cffffd100En disputa %d|r   |cff999999Neutrales %d|r"),
    cnt.Alliance, cnt.Horde, cnt.Disputada, cnt.Neutral))

  -- Misiones de hoy
  local eco = res.eco or {}
  local prog = eco.progress and eco.progress[me] or {}
  for i = 1, 5 do
    local m = eco.daily and eco.daily[i]
    local b = D.mis[i]
    if m then
      local done = eco.dailyDone and eco.dailyDone[me .. "|" .. tostring(eco.today) .. "|" .. m.id]
      local p = math.min(m.need, math.floor(prog[m.metric] or 0))
      setBar(b, done and 1 or p / math.max(1, m.need), m.text, done and T("|cff40ff40Hecha|r") or (p .. "/" .. m.need .. "  +" .. m.reward))
      b:Show()
    else
      b:Hide()
    end
  end

  -- Recompensas activas de toda la comunidad
  local bl = {}
  for _, b in ipairs(eco.bounties or {}) do if not b.claimed then bl[#bl + 1] = b end end
  table.sort(bl, function(x, y) if x.amount ~= y.amount then return x.amount > y.amount end return (x.ts or 0) > (y.ts or 0) end)
  for i, f in ipairs(D.bounties.lines) do
    local b = bl[i]
    if b then
      local tp = (ns.db.players or {})[b.target] or {}
      local who = tp.char and ns.fullName(tp.char) or ns.short(b.target)
      setLine(f, string.format(T("%s%s|r  |cffffd100%s %d|r  |cff999999puesta por %s · %s|r"), ns.classIcon and ns.classIcon(tp.class, 14) or "",
        who, ns.coin(), b.amount, ns.short(b.buyer), agoShort(b.ts)), playerLink(b.target))
    else
      setLine(f, i == 1 and T("|cff999999No hay recompensas activas. Pon una en la Tienda.|r") or "")
    end
  end

  -- Enemigos mas buscados: los que mas muertes han causado a la comunidad (y tu lista)
  local en = {}
  for _, e in ipairs(res.enemies or {}) do en[#en + 1] = e end
  for i, f in ipairs(D.wanted.lines) do
    local e = en[i]
    if e then
      local kos = ns.db.kos and e.char and ns.db.kos[ns.charKey(e.char) or ""]
      local seen = e.last and agoShort(e.last) or "-"
      setLine(f, string.format(T("%s%s%s|r  |cffff6060x%d|r  |cff999999visto %s%s|r"), ns.classIcon and ns.classIcon(e.class, 14) or "",
        kos and "|cffff4040" or "", ns.fullName(e.char or "?"), e.kills or 0, seen, e.zone and (" · " .. ns.zoneName(e.zone)) or ""),
        function() go("enemies") end, kos and T("En tu lista de matar a la vista. Clic: lista de enemigos") or T("Clic: lista de enemigos"))
    else
      setLine(f, i == 1 and T("|cff999999Nadie os ha matado todavía.|r") or "")
    end
  end

  -- Conectados ahora (miembros de la comunidad)
  local on = {}
  for tag, p in pairs(ns.db.players or {}) do
    if (tag == me or (ns.Comm and ns.Comm.isOnline and ns.Comm.isOnline(tag))) and (not ns.Community or ns.Community.isMember(tag))
      and (not ns.knownRT or ns.knownRT(p.rt) or tag == me) then
      on[#on + 1] = { tag = tag, p = p }
    end
  end
  table.sort(on, function(x, y) if (x.tag == me) ~= (y.tag == me) then return x.tag == me end return x.tag < y.tag end)
  for i, f in ipairs(D.online.lines) do
    local e = on[i]
    if i == 5 and #on > 5 then
      setLine(f, string.format(T("|cff999999... y %d más|r"), #on - 4), function() go("community") end, T("Clic: miembros"))
    elseif e then
      local p = e.p
      setLine(f, string.format("%s%s  |cff999999nv %s · %s|r", ns.classIcon and ns.classIcon(p.class, 14) or "", ns.fullName(p.char or ns.short(e.tag)),
        ns.S(p.lvl), (p.zone and p.zone ~= "") and ns.zoneName(p.zone) or "-"), playerLink(e.tag))
    else
      setLine(f, i == 1 and T("|cff999999Nadie conectado.|r") or "")
    end
  end

  -- Territorio y rastreos: puntos en disputa o cambiando, y rastreos activos
  local lines = {}
  for _, t in pairs(res.territory or {}) do
    if t.kind == "point" and (t.owner == "Disputada" or (t.recent and (t.recent.Alliance or 0) + (t.recent.Horde or 0) > 0)) then
      lines[#lines + 1] = { ts = t.lastTs or 0, text = string.format("%s%s  |cff999999%s|r", ns.facIcon and ns.facIcon(t.owner, 14) or "", t.name,
        (t.ownerText or ""):gsub("%s*%(.*%)$", "")), fn = function() go("territory") end }
    end
  end
  table.sort(lines, function(x, y) return x.ts > y.ts end)
  for _, tr in ipairs(eco.active and eco.active.track or {}) do
    if not tr.blocked then
      table.insert(lines, 1, { text = string.format(T("|cffb070ffRastreo:|r %s sigue a %s · %d min"), ns.short(tr.buyer), ns.short(tr.target),
        math.max(1, math.floor(((tr.to or 0) - ns.now()) / 60 + 0.5))), fn = playerLink(tr.target) })
    end
  end
  for i, f in ipairs(D.live.lines) do
    local e = lines[i]
    if e then setLine(f, e.text, e.fn, T("Clic: ver más"))
    else setLine(f, i == 1 and T("|cff999999Todo tranquilo: ni disputas ni rastreos.|r") or "") end
  end
end

-- (0.17.4) Lo que antes estaba abajo del Resumen ahora esta en Estadisticas:
-- estado, actividad reciente y marcador semanal
function D.refreshLive(res)
  if not stats or not stats.l or not res then return end
  local me = ns.me.tag
  local eco = res.eco or {}
  local n = ns.Comm and ns.Comm.activeCount() or 0
  setLamp(stats.l[1], n > 0 and "ok" or "warn", T("Sincronización: ") .. n .. T(" conectado(s)"))
  setLamp(stats.l[2], "ok", T("Comunidad: reino ") .. (ns.me.rt == "pve" and "PvE" or "PvP"))
  local layer = ns.Radar and ns.Radar.myLayer and ns.Radar.myLayer()
  setLamp(stats.l[3], layer and "ok" or "off", layer and T("Capa detectada") or T("Capa sin detectar"))
  local shield = eco.active and eco.active.shield and eco.active.shield[me]
  setLamp(stats.l[4], shield and "ok" or "off", shield and T("Escudo activo") or T("Sin escudo"))
  local bounty = ns.Economy and ns.Economy.bountyOn(me) or 0
  setLamp(stats.l[5], bounty > 0 and "bad" or "off", bounty > 0 and (T("Recompensa por ti: ") .. bounty) or T("Sin recompensa por ti"))
  local tracked = false
  for _, t in ipairs(eco.active and eco.active.track or {}) do if t.target == me and not t.blocked then tracked = true end end
  setLamp(stats.l[6], tracked and "bad" or "off", tracked and T("¡Te están rastreando!") or T("Nadie te rastrea"))
  local enemies = 0
  for _, sg in pairs(ns.Radar and ns.Radar.sightings or {}) do
    if sg.zone == ns.me.zone and ns.now() - sg.ts <= 120 then enemies = enemies + 1 end
  end
  setLamp(stats.l[7], enemies > 0 and "warn" or "off", T("Enemigos en tu zona: ") .. enemies)
  local newer = ns.newestVersion and ns.cmpVersion(ns.newestVersion, ns.VERSION) > 0
  setLamp(stats.l[8], newer and "warn" or "ok", newer and (T("Hay versión nueva: ") .. ns.newestVersion) or (T("Versión ") .. ns.VERSION .. T(" al día")))
  -- Actividad reciente (clic: ficha del jugador)
  local ev = {}
  for _, v in ipairs(res.victories or {}) do
    if v.status == "ok" then
      local names = {}
      for _, wn in ipairs(v.winners) do names[#names + 1] = ns.short(wn.tag) end
      ev[#ev + 1] = { ts = v.ts, tag = v.winners[1] and v.winners[1].tag, text = table.concat(names, ", ") .. " » " .. ns.short(v.victim.tag) ..
        (v.kind == "duel" and T(" (duelo)") or "") }
    end
  end
  for _, k in ipairs(res.unvKills or {}) do
    if k.role ~= "assist" then ev[#ev + 1] = { ts = k.ts, tag = k.tag, text = ns.short(k.tag) .. " » " .. ns.fullName(k.vchar) .. T(" |cff999999(sin addon)|r") } end
  end
  for _, dd in ipairs(res.unvDeaths or {}) do
    ev[#ev + 1] = { ts = dd.ts, tag = dd.tag, text = "|cffff6060" .. ns.short(dd.tag) .. T(" ha muerto|r") .. (dd.zone and (T(" en ") .. ns.zoneName(dd.zone)) or "") }
  end
  table.sort(ev, function(x, y) return x.ts > y.ts end)
  for i, f in ipairs(stats.act.lines) do
    local e = ev[i]
    if e then setLine(f, "|cff999999" .. fmtTime(e.ts) .. "|r  " .. e.text, playerLink(e.tag))
    else setLine(f, i == 1 and T("|cff999999Todavía no hay combates.|r") or "") end
  end
  -- Marcador semanal: los 3 primeros y tu puesto
  local lists = D.weekly(res)
  for kind, lb in pairs(stats.week) do
    local l = lists[kind] or {}
    local mine
    for i, e in ipairs(l) do if e.tag == me then mine = i end end
    for i = 1, 3 do
      local e = l[i]
      local medal = i == 1 and "|cffffd100" or (i == 2 and "|cffc0c0c0" or "|cffcd7f32")
      if e then setLine(lb.lines[i], string.format(T("%s%d.|r %s  |cffffffff%s|r puntos"), medal, i, ns.short(e.tag), num(e.pts)), playerLink(e.tag))
      else setLine(lb.lines[i], i == 1 and T("|cff999999Nadie ha puntuado todavía esta semana.|r") or "") end
    end
    setLine(lb.lines[4], mine and string.format(T("|cff999999Tú: puesto %d de %d|r"), mine, #l) or T("|cff999999Tú: sin puntos esta semana|r"))
  end
end

---------------------------------------------------------------------------
-- Panel de estadisticas generales (mismo estilo que el Resumen)
---------------------------------------------------------------------------
local function listBox(parent, x, y, w, h, title, n)
  local b = box(parent, x, y, w, h, title)
  b.lines = {}
  for i = 1, n do
    local f = fs(b, 11, "")
    f:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 19)
    f:SetWidth(w - 16)
    f:SetWordWrap(false)
    lineButton(b, f, w - 12) -- (0.17.4) clic: ficha
    b.lines[i] = f
    feed[#feed + 1] = f -- mismo color de texto que la actividad
  end
  return b
end

local FACS = { "Alliance", "Horde" }
local FAC_NAME = { Alliance = "ALIANZA", Horde = "HORDA" }
local FAC_RGB = { Alliance = { 0.29, 0.55, 1 }, Horde = { 1, 0.29, 0.29 } }

-- Dos columnas: Alianza a la izquierda, Horda a la derecha
function D.buildStats(parent, W)
  W = (W or 798) - 26 -- (0.17.4) con barra de desplazamiento
  local half = math.floor((W - 10) / 2)
  local sf = CreateFrame("ScrollFrame", nil, parent, T("UIPanelScrollFrameTemplate"))
  sf:SetSize(W, 470)
  stats = CreateFrame("Frame", nil, sf)
  stats:SetSize(W, 760)
  sf:SetScrollChild(stats)
  D.stats = stats
  stats.col = {}
  for i, fac in ipairs(FACS) do
    local x = (i - 1) * (half + 10)
    local c = {}
    c.head = box(stats, x, 0, half, 42)
    c.banner = c.head:CreateTexture(nil, "ARTWORK")
    c.banner:SetSize(34, 34)
    c.banner:SetPoint("LEFT", 5, 0)
    c.banner:SetTexture(ns.FAC_ICON[fac])
    c.banner:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = fs(c.head, 18, "OUTLINE")
    c.name:SetPoint("TOPLEFT", 46, -5)
    c.name:SetText(FAC_NAME[fac])
    c.name:SetTextColor(FAC_RGB[fac][1], FAC_RGB[fac][2], FAC_RGB[fac][3])
    c.sub = fs(c.head, 10, "")
    c.sub:SetPoint("TOPLEFT", 46, -27)
    c.big = fs(c.head, 22, "OUTLINE")
    c.big:SetPoint("RIGHT", -10, 2)
    c.big:SetJustifyH("RIGHT")
    c.big:SetTextColor(FAC_RGB[fac][1], FAC_RGB[fac][2], FAC_RGB[fac][3])
    local tw = math.floor((half - 18) / 4)
    local function t(j, label) return tile(x + (tw + 6) * (j - 1), label, stats, -48, tw, 56) end
    c.tKills = t(1, "MUERTES")
    c.tTerr = t(2, "TERRITORIO")
    c.tCtrl = t(3, T("POR CONTROL"))
    c.tPlayers = t(4, "JUGADORES")
    c.top = listBox(stats, x, -110, half, 122, T("MEJORES JUGADORES"), 5)
    c.kills = listBox(stats, x, -238, half, 134, T("ÚLTIMAS VÍCTIMAS"), 5)
    stats.col[fac] = c
  end
  -- separador central
  stats.sep = stats:CreateTexture(nil, "ARTWORK")
  stats.sep:SetColorTexture(1, 0.82, 0, 0.5)
  stats.sep:SetPoint("TOPLEFT", half + 4, 0)
  stats.sep:SetSize(2, 372)
  -- (0.17.4) Debajo: actividad reciente, estado y marcador semanal (antes en el Resumen)
  stats.act = listBoxAt(stats, 0, -384, half, 160, T("ACTIVIDAD RECIENTE"), 7)
  local st = box(stats, half + 10, -384, half, 160, "ESTADO")
  stats.l = {}
  for i = 1, 8 do
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    stats.l[i] = lamp(st, 8 + col * math.floor(half / 2), -28 - row * 30)
  end
  stats.week = {}
  for k, kind in ipairs({ "world", "duel" }) do
    stats.week[kind] = listBoxAt(stats, (k - 1) * (half + 10), -552, half, 104,
      kind == "world" and T("MARCADOR SEMANAL · MUNDO") or T("MARCADOR SEMANAL · DUELOS"), 4)
  end
  return sf
end

local function ago(ts)
  local d = ns.now() - (ts or 0)
  if d < 60 then return T("ahora") elseif d < 3600 then return math.floor(d / 60) .. T(" min") elseif d < 86400 then return math.floor(d / 3600) .. T(" h") end
  return math.floor(d / 86400) .. T(" d")
end

local function classOf(tag, char)
  local p = tag and ns.db.players[tag]
  if p and p.class then return p.class end
  local key = char and ns.charKey(char)
  local seen = key and ns.Detect and ns.Detect.recentPlayers[key]
  return seen and seen.class
end

local function nameWithIcon(char, tag, class, fac)
  local name = (char and char ~= "" and ns.fullName(char)) or (tag and ns.short(tag)) or "?"
  local rgb = FAC_RGB[fac]
  local col = rgb and string.format(T("|cff%02x%02x%02x"), rgb[1] * 255, rgb[2] * 255, rgb[3] * 255) or "|cffdddddd"
  return ns.classIcon(class, 14) .. col .. name .. "|r"
end

function D.refreshStats(res)
  if not stats or not res then return end
  applyTheme()
  local terrCount = { Alliance = 0, Horde = 0 }
  for _, t in pairs(res.territory or {}) do if terrCount[t.owner] then terrCount[t.owner] = terrCount[t.owner] + 1 end end
  local players, online = { Alliance = 0, Horde = 0 }, { Alliance = 0, Horde = 0 }
  for tag, p in pairs(ns.db.players) do
    if ns.knownRT(p.rt) and players[p.fac] and ns.Community.isMember(tag) then
      players[p.fac] = players[p.fac] + 1
      if tag == ns.me.tag or ns.Comm.isOnline(tag) then online[p.fac] = online[p.fac] + 1 end
    end
  end
  -- muertes de cada faccion (quien mata), con su zona
  local kills = { Alliance = {}, Horde = {} }
  for _, v in ipairs(res.victories or {}) do
    local w = v.winners and v.winners[1]
    if v.status == "ok" and v.kind == "world" and w and kills[w.fac] then
      local names = {}
      for _, x in ipairs(v.winners) do names[#names + 1] = nameWithIcon(x.char, x.tag, x.class or classOf(x.tag, x.char), x.fac) end
      table.insert(kills[w.fac], { ts = v.ts, zone = v.zone and ns.zoneName(v.zone), tag = w.tag, text = table.concat(names, " + ") .. "  »  " ..
        nameWithIcon(v.victim.char, v.victim.tag, v.victim.class or classOf(v.victim.tag, v.victim.char), v.victim.fac) })
    end
  end
  for _, k in ipairs(res.unvKills or {}) do
    if k.role ~= "assist" and kills[k.fac] then
      local other = k.fac == "Alliance" and "Horde" or "Alliance"
      table.insert(kills[k.fac], { ts = k.ts, tag = k.tag, text = nameWithIcon(k.char, k.tag, classOf(k.tag, k.char), k.fac) .. "  »  " ..
        nameWithIcon(k.vchar, nil, classOf(nil, k.vchar), other) .. T(" |cff999999(sin addon)|r") })
    end
  end
  for _, fac in ipairs(FACS) do
    local c = stats.col[fac]
    local f = res.factions[fac] or { points = 0, wins = 0 }
    -- cabecera con el color de la faccion
    local rgb = FAC_RGB[fac]
    c.head.bg:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.22)
    c.big:SetText(num(f.points) .. T(" pts"))
    local list = kills[fac]
    table.sort(list, function(a, b) return a.ts > b.ts end)
    local zones, best, bestN = {}, nil, 0
    for _, k in ipairs(list) do
      if k.zone and k.zone ~= "" then
        zones[k.zone] = (zones[k.zone] or 0) + 1
        if zones[k.zone] > bestN then best, bestN = k.zone, zones[k.zone] end
      end
    end
    c.sub:SetText(best and (T("Donde más mata: ") .. best .. " (" .. bestN .. ")") or T("Puntos de la facción esta temporada"))
    c.tKills.value:SetText(tostring(f.wins or 0)); c.tKills.sub:SetText(#list .. T(" registradas"))
    c.tTerr.value:SetText(tostring(terrCount[fac])); c.tTerr.sub:SetText(T("puntos controlados"))
    c.tCtrl.value:SetText(num(f.ctrlPts or 0))
    local disc = ns.Rules._preContrib and ns.Rules.discountAt(ns.Rules._preContrib, fac, ns.now()) or 0
    c.tCtrl.sub:SetText(math.floor((f.ctrlMin or 0) / 60) .. T(" h · tienda -") .. math.floor(disc * 100 + 0.5) .. " %")
    c.tPlayers.value:SetText(tostring(players[fac])); c.tPlayers.sub:SetText(online[fac] .. T(" conectado(s)"))
    -- mejores jugadores de la faccion
    local top = {}
    for tag, s in pairs(res.standings or {}) do
      local sf = s.fac or (ns.db.players[tag] and ns.db.players[tag].fac)
      if sf == fac and (s.world.points > 0 or s.world.wins > 0) then top[#top + 1] = { tag = tag, s = s } end
    end
    table.sort(top, function(a, b) if a.s.world.points ~= b.s.world.points then return a.s.world.points > b.s.world.points end return a.tag < b.tag end)
    for i = 1, 5 do
      local e = top[i]
      if e then
        local p = ns.db.players[e.tag] or {}
        local w = e.s.world
        setLine(c.top.lines[i], (i <= 3 and ns.Rules.medalIcon and ns.Rules.medalIcon(i, 14) or "") .. string.format(T("%d. %s  |cff999999%s|r   |cffffd100%s pts|r   %d M · %d A · %d D"), i,
          nameWithIcon(e.s.char or p.char, e.tag, p.class, fac), ns.Rules.rankOf(w.points), num(w.points), w.wins, w.assists or 0, w.losses), playerLink(e.tag))
      else
        setLine(c.top.lines[i], i == 1 and T("|cff999999Nadie ha puntuado todavía.|r") or "")
      end
    end
    for i = 1, 5 do
      local k = list[i]
      setLine(c.kills.lines[i], k and ("|cff999999" .. ago(k.ts) .. "|r  " .. k.text .. (k.zone and (T("  |cff999999") .. k.zone .. "|r") or ""))
        or (i == 1 and T("|cff999999Todavía no ha matado a nadie.|r") or ""), k and playerLink(k.tag) or nil)
    end
  end
  D.refreshLive(res)
end

---------------------------------------------------------------------------
-- Ficha de un jugador (como la pestana Personal, pero de cualquiera)
---------------------------------------------------------------------------
local card
function D.openPlayer(tag)
  local res = ns.results
  if not res or not tag then return end
  local UI = ns.UI
  if not card then
    card = UI.makeWindow("KodePvPPlayerFrame", 920, 830, T("Ficha"), "DIALOG")
    local CW = 712
    local function at(f, x, y) f:ClearAllPoints(); f:SetPoint("TOPLEFT", card, "TOPLEFT", x, y) end
    -- Cabecera grande: retrato de clase, nombre, faccion, rango y estado
    card.hb = box(card, 0, 0, CW, 92)
    at(card.hb, 24, -40)
    card.portraitBorder = card.hb:CreateTexture(nil, "ARTWORK", nil, 0)
    card.portraitBorder:SetSize(72, 72)
    card.portraitBorder:SetPoint("LEFT", 10, 0)
    card.portrait = card.hb:CreateTexture(nil, "ARTWORK", nil, 1)
    card.portrait:SetSize(68, 68)
    card.portrait:SetPoint("CENTER", card.portraitBorder, "CENTER")
    card.name = fs(card.hb, 24, "OUTLINE")
    card.name:SetPoint("TOPLEFT", 96, -10)
    card.name:SetWidth(440)
    card.name:SetWordWrap(false)
    card.line2 = fs(card.hb, 14, "")
    card.line2:SetPoint("TOPLEFT", 96, -42)
    card.line3 = fs(card.hb, 11, "")
    card.line3:SetPoint("TOPLEFT", 96, -66)
    card.line3:SetWidth(520)
    card.line3:SetWordWrap(false)
    card.banner = card.hb:CreateTexture(nil, "ARTWORK")
    card.banner:SetSize(60, 60)
    card.banner:SetPoint("RIGHT", -12, 0)
    card.banner:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.rankBig = fs(card.hb, 16, "OUTLINE")
    card.rankBig:SetPoint("RIGHT", card.banner, "LEFT", -12, 8)
    card.rankBig:SetJustifyH("RIGHT")
    card.rankSub = fs(card.hb, 10, "")
    card.rankSub:SetPoint("TOPRIGHT", card.rankBig, "BOTTOMRIGHT", 0, -4)
    card.rankSub:SetJustifyH("RIGHT")
    local tw = math.floor((CW - 5 * 6) / 6)
    card.t = {}
    -- Dos bloques separados: lo que cuenta en la comunidad y lo personal (todos sus combates)
    card.lblCom = fs(card, 11, "")
    card.lblCom:SetPoint("TOPLEFT", card, "TOPLEFT", 26, -140)
    card.lblPer = fs(card, 11, "")
    card.lblPer:SetPoint("TOPLEFT", card, "TOPLEFT", 24 + 5 * (tw + 6) + 2, -140)
    card.lblPer:SetText("|cffb070ffPERSONAL|r")
    for i, l in ipairs({ T("PUNTOS MUNDO"), T("PUNTOS DUELOS"), T("M / A / D"), "RATIO", "MONEDAS", T("M / D TOTAL") }) do
      card.t[i] = tile(0, l, card, 0, tw, 60)
      at(card.t[i], 24 + (i - 1) * (tw + 6), -156)
    end
    card.fights = listBox(card, 0, 0, 440, 218, T("COMBATES EN LA COMUNIDAD"), 10)
    at(card.fights, 24, -224)
    card.victims = listBox(card, 0, 0, 264, 105, T("SUS VÍCTIMAS"), 4)
    at(card.victims, 472, -224)
    card.killers = listBox(card, 0, 0, 264, 105, T("QUIÉN LE MATA"), 4)
    at(card.killers, 472, -337)
    -- Logros: 3 columnas x 4 filas
    card.achBox = box(card, 0, 0, CW, 172, T("LOGROS EN LA COMUNIDAD"))
    at(card.achBox, 24, -450)
    card.ach = {}
    for i = 1, 12 do
      local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
      local e = {}
      e.icon = card.achBox:CreateTexture(nil, "ARTWORK")
      e.icon:SetSize(28, 28)
      e.icon:SetPoint("TOPLEFT", 8 + col * 235, -24 - row * 36)
      e.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      e.name = fs(card.achBox, 11, "")
      e.name:SetPoint("TOPLEFT", 42 + col * 235, -24 - row * 36)
      e.name:SetWidth(190); e.name:SetWordWrap(false)
      e.prog = fs(card.achBox, 10, "")
      e.prog:SetPoint("TOPLEFT", 42 + col * 235, -39 - row * 36)
      e.prog:SetWidth(190); e.prog:SetWordWrap(false)
      card.ach[i] = e
    end
    -- (0.17.4) Minutos en cada punto de control y lista de jugadores para saltar de ficha en ficha
    card.pts = listBoxAt(card, 0, 0, CW, 150, T("MINUTOS EN PUNTOS DE CONTROL"), 6)
    at(card.pts, 24, -630)
    card.rivals = UI.makeButton and UI.makeButton(card, T("Mis rivales y lista de matar a la vista"), 280, 24)
    if card.rivals then
      at(card.rivals, 24, -790)
      card.rivals:SetScript("OnClick", function() if ns.UI.setTab then ns.UI.setTab("personal") end end)
    end
    card.plist = listBoxAt(card, 0, 0, 160, 774, T("JUGADORES CON EL ADDON"), 39)
    at(card.plist, 748, -40)
    ns.listen("RESULTS", function() if card:IsShown() and card.tag then D.openPlayer(card.tag) end end)
  end
  card.tag = tag
  applyTheme()
  local p = ns.db.players[tag] or {}
  local s = res.standings[tag] or {}
  local w = s.world or { points = 0, wins = 0, losses = 0 }
  local d = s.duel or { points = 0, wins = 0, losses = 0 }
  local rank = ns.Rules.rankOf(w.points)
  local fac = s.fac or p.fac
  local online = tag == ns.me.tag or ns.Comm.isOnline(tag)
  card.title:SetText(T("Ficha de ") .. ns.short(tag))
  -- cabecera
  local rgb = FAC_RGB[fac] or { 0.6, 0.6, 0.6 }
  card.hb.bg:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.25)
  card.portraitBorder:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
  local tc = p.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[p.class]
  if tc then
    card.portrait:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    card.portrait:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
  else
    card.portrait:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    card.portrait:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  end
  local cc = p.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.class]
  local ttl = ns.Economy and ns.Economy.titleOf(tag)
  card.name:SetText(ns.fullName(p.char or s.char or ns.short(tag)) .. (ttl and (T("  |cffffd100«") .. ttl .. T("»|r")) or ""))
  if cc then card.name:SetTextColor(cc.r or 1, cc.g or 1, cc.b or 1) else card.name:SetTextColor(1, 1, 1) end
  local className = p.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[p.class] or ns.S(p.class)
  card.line2:SetText(string.format(T("%s%s   ·   nivel %s   ·   %s"),
    ns.facIcon(fac or T("Neutral"), 16), fac == "Alliance" and T("|cff4a8cffAlianza|r") or (fac == "Horde" and T("|cffff4a4aHorda|r") or "?"),
    ns.S(p.lvl), className))
  card.line3:SetText(string.format("%s   ·   %s   ·   |cff999999%s%s|r",
    online and T("|cff40ff40Conectado|r") or (T("|cff999999Visto ") .. UI.ago(p.seen) .. "|r"),
    p.zone and p.zone ~= "" and ns.zoneName(p.zone) or "-", ns.short(tag), p.ver and (T("  ·  v") .. p.ver) or ""))
  card.banner:SetTexture(ns.FAC_ICON[fac or T("Neutral")] or ns.FAC_ICON.Neutral)
  card.rankBig:SetText("|cffffd100" .. rank .. "|r")
  local nextName, nextPts = nil, nil
  for _, rk in ipairs(ns.Rules.RANKS or {}) do if rk[1] > w.points then nextName, nextPts = rk[2], rk[1]; break end end
  card.rankSub:SetText(nextName and string.format("%s / %s » %s", num(w.points), num(nextPts), nextName) or (num(w.points) .. T(" puntos")))
  -- logros
  local defs, a = res.achDefs or {}, res.ach and res.ach[tag] or {}
  for i, e in ipairs(card.ach) do
    local d = defs[i]
    if d then
      local v = a[d.id] or 0
      local lvl, nextG, prev = ns.Rules.achLevel(d, v)
      local frac = nextG and (v - prev) / math.max(1, nextG - prev) or 1
      local icon = d.icon == "BANNER" and (ns.FAC_ICON[fac or "Alliance"] or ns.FAC_ICON.Alliance) or (d.icon == "COIN" and ns.COIN_TEX) or d.icon
      e.icon:SetTexture(icon); e.icon:SetDesaturated(lvl == 0); e.icon:Show()
      e.name:SetText(UI.achCell(lvl, #d.tiers, frac, v, nextG):gsub("^(.-|r).*$", "%1") .. T(" |cffffd100") .. d.name .. "|r")
      e.prog:SetText(ns.texBar({ { frac, 255, 200, 40 }, { 1 - frac, 70, 70, 70 } }, 80, 8) .. " " ..
        (nextG and ("|cffbbbbbb" .. v .. "/" .. nextG .. "|r") or T("|cff40ff40¡Completado!|r")))
    else
      e.name:SetText(""); e.prog:SetText(""); e.icon:Hide()
    end
  end
  card.t[1].value:SetText(num(w.points)); card.t[1].sub:SetText(rank)
  card.t[2].value:SetText(num(d.points)); card.t[2].sub:SetText(d.wins .. T(" V / ") .. d.losses .. T(" D"))
  card.t[3].value:SetText(w.wins .. "/" .. (w.assists or 0) .. "/" .. w.losses); card.t[3].sub:SetText(T("mundo abierto"))
  card.t[4].value:SetText(w.losses > 0 and string.format("%.2f", w.wins / w.losses) or (w.wins > 0 and (w.wins .. "/0") or "-"))
  card.t[4].sub:SetText(T("muertes por derrota"))
  card.t[5].value:SetText(ns.coin() .. " " .. tostring(res.eco and res.eco.balance[tag] or 0)); card.t[5].sub:SetText("monedas")
  card.t[6].value:SetText(p.k and (p.k .. "/" .. (p.d or 0)) or "-")
  card.t[6].sub:SetText(p.k and T("contra cualquiera") or T("no lo comparte"))
  card.t[6].value:SetTextColor(0.69, 0.44, 1)
  local cst = res.community
  card.lblCom:SetText(T("|cffffd100EN LA COMUNIDAD|r") .. (cst and cst.name and (T("  |cffaaaaaa") .. cst.name .. "|r") or (ns.Community.id() and "" or T("  |cffaaaaaa(modo personal)|r"))))
  -- Combates, victimas y asesinos
  local ev, victims, killers = {}, {}, {}
  local function inc(t, k) if k then t[k] = (t[k] or 0) + 1 end end
  for _, v in ipairs(res.victories or {}) do
    if v.status == "ok" then
      local won = false
      for _, wn in ipairs(v.winners) do if wn.tag == tag then won = true end end
      if won then
        ev[#ev + 1] = { ts = v.ts, text = T("|cff40ff40Venció|r a ") .. ns.fullName(v.victim.char or "?") .. (v.kind == "duel" and T(" (duelo)") or "") ..
          (v.zone and (T("  |cff999999") .. ns.zoneName(v.zone) .. "|r") or "") }
        if v.kind == "world" then inc(victims, ns.fullName(v.victim.char or "?")) end
      elseif v.victim.tag == tag then
        local names = {}
        for _, wn in ipairs(v.winners) do names[#names + 1] = ns.fullName(wn.char or ns.short(wn.tag)) end
        ev[#ev + 1] = { ts = v.ts, text = T("|cffff6060Perdió|r contra ") .. table.concat(names, ", ") .. (v.kind == "duel" and T(" (duelo)") or "") }
        if v.kind == "world" then for _, n in ipairs(names) do inc(killers, n) end end
      end
    end
  end
  for _, k in ipairs(res.unvKills or {}) do
    if k.tag == tag then
      ev[#ev + 1] = { ts = k.ts, text = (k.role == "assist" and T("|cff80c0ffAsistió|r contra ") or T("|cff40ff40Mató|r a ")) .. ns.fullName(k.vchar) ..
        T(" |cff999999(sin addon)|r") }
      if k.role ~= "assist" then inc(victims, ns.fullName(k.vchar)) end
    end
  end
  for _, dd in ipairs(res.unvDeaths or {}) do
    if dd.tag == tag then
      local first = dd.enemies and dd.enemies:match("^(%S+)")
      ev[#ev + 1] = { ts = dd.ts, text = T("|cffff6060Murió|r") .. (first and (T(" (cerca: ") .. dd.enemies:gsub(" ", ", ") .. ")") or "") ..
        (dd.zone and (T("  |cff999999") .. ns.zoneName(dd.zone) .. "|r") or "") }
      inc(killers, first)
    end
  end
  table.sort(ev, function(x, y) return x.ts > y.ts end)
  for i, f in ipairs(card.fights.lines) do
    local e = ev[i]
    f:SetText(e and ("|cff999999" .. fmtTime(e.ts) .. "|r  " .. e.text) or (i == 1 and T("|cff999999Sin combates registrados.|r") or ""))
  end
  local function top(t, box)
    local l = {}
    for k, n in pairs(t) do l[#l + 1] = { k = k, n = n } end
    table.sort(l, function(x, y) return x.n > y.n end)
    for i, f in ipairs(box.lines) do
      local e = l[i]
      f:SetText(e and (e.k .. T("  |cffffd100x") .. e.n .. "|r") or (i == 1 and T("|cff999999Nadie todavía.|r") or ""))
    end
  end
  top(victims, card.victims)
  top(killers, card.killers)
  -- Minutos en cada punto de control (todo el historial y los ultimos 7 dias)
  local mins, week = {}, {}
  local since = ns.now() - 7 * 86400
  for id, r in pairs(ns.db.recs) do
    if r.t == "Z" and r.area and r.min and r.area:sub(1, 2) == T("p:") and ns.authorOf(id) == tag and ns.sameRT(r.rt) then
      local pid = r.area:sub(3)
      mins[pid] = (mins[pid] or 0) + r.min
      if (r.ts or 0) >= since then week[pid] = (week[pid] or 0) + r.min end
    end
  end
  local pl = {}
  for pid, m in pairs(mins) do pl[#pl + 1] = { id = pid, m = m } end
  table.sort(pl, function(x, y) return x.m > y.m end)
  for i, f in ipairs(card.pts.lines) do
    local e = pl[i]
    if e then
      local cp = res.cpoints and res.cpoints[e.id]
      local t = res.territory and res.territory["p:" .. e.id]
      setLine(f, string.format(T("%s%s   |cffffd100%d min|r   |cff999999(%d en los últimos 7 días)|r"), ns.facIcon and ns.facIcon(t and t.owner or T("Neutral"), 14) or "",
        cp and cp.name or e.id, e.m, week[e.id] or 0), cp and function() ns.UI.openPointMap(cp) end or nil, T("Clic: ver el punto en el mapa"))
    else
      setLine(f, i == 1 and T("|cff999999Todavía no ha estado en ningún punto de control.|r") or "")
    end
  end
  if card.rivals then card.rivals:SetShown(tag == ns.me.tag) end
  -- Lista de jugadores con el addon (de la comunidad): conectados primero
  local people = {}
  for t2, p2 in pairs(ns.db.players) do
    if (t2 == ns.me.tag or ns.Community.isMember(t2)) and (t2 == ns.me.tag or ns.knownRT(p2.rt)) then
      people[#people + 1] = { tag = t2, p = p2, on = t2 == ns.me.tag or ns.Comm.isOnline(t2) }
    end
  end
  table.sort(people, function(x, y)
    if (x.tag == ns.me.tag) ~= (y.tag == ns.me.tag) then return x.tag == ns.me.tag end
    if x.on ~= y.on then return x.on end
    return x.tag < y.tag
  end)
  for i, f in ipairs(card.plist.lines) do
    local e = people[i]
    if e then
      local sel = e.tag == tag
      setLine(f, string.format("%s%s%s|r", ns.classIcon(e.p.class, 14), sel and "|cffffd100> " or (e.on and "|cff40ff40" or "|cffaaaaaa"),
        ns.fullName(e.p.char or ns.short(e.tag))), function() D.openPlayer(e.tag) end, ns.short(e.tag) .. (e.on and T(" · conectado") or "") .. T(" · clic: ver su ficha"))
    else
      setLine(f, "")
    end
  end
  card:Show()
  card:Raise()
end

---------------------------------------------------------------------------
-- (0.17.4) Territorio visual: marcador arriba y una tarjeta por punto de control
---------------------------------------------------------------------------
local terr
local OWN_RGB = { Alliance = { 0.29, 0.55, 1 }, Horde = { 1, 0.29, 0.29 }, Disputada = { 1, 0.82, 0 }, Neutral = { 0.55, 0.55, 0.55 } }
local OWN_NAME = { Alliance = T("Alianza"), Horde = T("Horda"), Disputada = T("En disputa"), Neutral = T("Neutral") }

function D.buildTerritory(parent, W)
  W = (W or 930) - 26
  local sf = CreateFrame("ScrollFrame", nil, parent, T("UIPanelScrollFrameTemplate"))
  sf:SetSize(W, 470)
  terr = CreateFrame("Frame", nil, sf)
  terr:SetSize(W, 900)
  sf:SetScrollChild(terr)
  D.terrPanel = terr
  terr.W = W
  -- Marcador
  local q = math.floor((W - 18) / 4)
  terr.score = {}
  for i, k in ipairs({ "Alliance", "Disputada", "Horde", T("Neutral") }) do
    local t = tile(0, OWN_NAME[k]:upper(), terr, 0, q, 58)
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", (i - 1) * (q + 6), 0)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(30, 30)
    t.icon:SetPoint("RIGHT", -8, 0)
    t.icon:SetTexture(ns.FAC_ICON and ns.FAC_ICON[k] or nil)
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    terr.score[k] = t
  end
  terr.rules = fs(terr, 11, "")
  terr.rules:SetPoint("TOPLEFT", 2, -66)
  terr.rules:SetWidth(W - 280)
  -- Filtros
  terr.filter = "all"
  terr.fbtn = {}
  local prev
  for _, f in ipairs({ { "all", T("Todos") }, { "map", T("Mi mapa") }, { "hot", T("Con actividad") }, { "mine", T("Mi facción") } }) do
    local b = ns.UI.makeButton(terr, f[2], 64, 20)
    if prev then b:SetPoint("RIGHT", prev, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", 0, -62) end
    b:SetScript("OnClick", function() terr.filter = f[1]; if ns.results then D.refreshTerritory(ns.results) end end)
    terr.fbtn[f[1]] = b
    prev = b
  end
  terr.cards = {}
  return sf
end

local function terrCard(i)
  local c = terr.cards[i]
  if c then return c end
  local cw = math.floor((terr.W - 16) / 3)
  c = CreateFrame("Frame", nil, terr)
  c:SetSize(cw, 96)
  c.bg = tex(c, "BACKGROUND", 1); c.bg:SetAllPoints()
  c.edges = {}
  for j, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", 0 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
    local e = tex(c, "BORDER"); e:SetPoint(pts[1]); e:SetPoint(pts[2])
    if pts[3] == 1 then e:SetWidth(2) else e:SetHeight(2) end
    c.edges[j] = e
  end
  c.banner = c:CreateTexture(nil, "ARTWORK")
  c.banner:SetSize(42, 42)
  c.banner:SetPoint("TOPLEFT", 8, -8)
  c.banner:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.name = fs(c, 13, "OUTLINE"); c.name:SetPoint("TOPLEFT", 58, -8); c.name:SetWidth(cw - 66); c.name:SetWordWrap(false)
  c.state = fs(c, 11, ""); c.state:SetPoint("TOPLEFT", 58, -27); c.state:SetWidth(cw - 66); c.state:SetWordWrap(false)
  c.bar = CreateFrame("Frame", nil, c)
  c.bar:SetPoint("TOPLEFT", 58, -46); c.bar:SetSize(cw - 66, 10)
  c.bar.bg = tex(c.bar, "ARTWORK", 0); c.bar.bg:SetAllPoints(); c.bar.bg:SetColorTexture(0, 0, 0, 0.5)
  c.bar.a = tex(c.bar, "ARTWORK", 1); c.bar.a:SetPoint("TOPLEFT"); c.bar.a:SetPoint("BOTTOMLEFT"); c.bar.a:SetColorTexture(0.29, 0.55, 1, 0.9)
  c.bar.h = tex(c.bar, "ARTWORK", 1); c.bar.h:SetPoint("TOPLEFT", c.bar.a, "TOPRIGHT"); c.bar.h:SetPoint("BOTTOMLEFT", c.bar.a, "BOTTOMRIGHT")
  c.bar.h:SetColorTexture(1, 0.29, 0.29, 0.9)
  c.bar.mark = tex(c.bar, "OVERLAY"); c.bar.mark:SetSize(2, 14); c.bar.mark:SetColorTexture(1, 1, 1, 0.8)
  c.line1 = fs(c, 10, ""); c.line1:SetPoint("TOPLEFT", 8, -62); c.line1:SetWidth(cw - 16); c.line1:SetWordWrap(false)
  c.line2 = fs(c, 10, ""); c.line2:SetPoint("TOPLEFT", 8, -77); c.line2:SetWidth(cw - 16); c.line2:SetWordWrap(false)
  c.w = cw - 66
  clickable(c, function() if c.cp and ns.UI.openPointMap then ns.UI.openPointMap(c.cp) end end, nil)
  c:SetScript("OnEnter", function(self)
    if self.hl then self.hl:Show() end
    if self.tip and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      for li, line in ipairs(self.tip) do if li == 1 then GameTooltip:SetText(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end end
      GameTooltip:Show()
    end
  end)
  terr.cards[i] = c
  return c
end

function D.refreshTerritory(res)
  if not terr or not res then return end
  applyTheme()
  local R = ns.Rules
  local need = R.CONTROL_MIN or 10
  local list = {}
  for _, t in pairs(res.territory or {}) do if t.kind == "point" then list[#list + 1] = t end end
  local cnt = { Alliance = 0, Horde = 0, Disputada = 0, Neutral = 0 }
  for _, t in ipairs(list) do cnt[t.owner] = (cnt[t.owner] or 0) + 1 end
  for k, sc in pairs(terr.score) do
    local rgb = OWN_RGB[k]
    sc.bg:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.22)
    sc.value:SetText(tostring(cnt[k] or 0))
    sc.value:SetTextColor(rgb[1], rgb[2], rgb[3])
    local f = res.factions and res.factions[k]
    if k == "Alliance" or k == "Horde" then
      local disc = R._preContrib and R.discountAt(R._preContrib, k, ns.now()) or 0
      sc.sub:SetText(string.format(T("puntos · +%s por control · tienda -%d %%"), num(f and f.ctrlPts or 0), math.floor(disc * 100 + 0.5)))
    else
      sc.sub:SetText(k == "Disputada" and T("ninguna facción llega al ") .. math.floor((R.CONTROL_SHARE or 0.55) * 100) .. " %" or T("sin influencia suficiente"))
    end
  end
  local hl = tonumber(ns.cfg("ctrlHalfLife")) or 0
  terr.rules:SetText(string.format(T("|cffaaaaaaPara controlar un punto: %d de influencia y el %d %%. Influencia de los últimos %d días%s. Clic en un punto: abrir el mapa.|r"),
    need, math.floor((R.CONTROL_SHARE or 0.55) * 100), R.TERRITORY_DAYS or 7,
    hl > 0 and string.format(T(", que pierde la mitad cada %d h"), hl) or ""))
  for id, b in pairs(terr.fbtn) do ns.Theme.select(b, terr.filter == id) end
  local myMap = ns.Radar and ns.Radar.mapPos and ns.Radar.mapPos()
  local inside = ns.Radar and ns.Radar.insidePts or {}
  local shown = {}
  for _, t in ipairs(list) do
    local cp = res.cpoints and res.cpoints[t.key:sub(3)]
    local active = (t.inf.Alliance + t.inf.Horde) > 0 or (t.recent and (t.recent.Alliance + t.recent.Horde) > 0)
    local ok = terr.filter == "all" or (terr.filter == "map" and cp and cp.map == myMap) or (terr.filter == "hot" and active)
      or (terr.filter == "mine" and t.owner == ns.me.fac)
    if ok then shown[#shown + 1] = { t = t, cp = cp, active = active, here = cp and cp.map == myMap, inside = inside[t.key:sub(3)] ~= nil } end
  end
  local ORDER = { Disputada = 1, Alliance = 2, Horde = 2, Neutral = 3 }
  table.sort(shown, function(a, b)
    if a.inside ~= b.inside then return a.inside end
    if a.here ~= b.here then return a.here end
    if a.active ~= b.active then return a.active end
    if ORDER[a.t.owner] ~= ORDER[b.t.owner] then return ORDER[a.t.owner] < ORDER[b.t.owner] end
    return a.t.name < b.t.name
  end)
  local cwH = 96
  for i, e in ipairs(shown) do
    local c = terrCard(i)
    local t, cp = e.t, e.cp
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", col * (math.floor((terr.W - 16) / 3) + 8), -92 - row * (cwH + 8))
    local rgb = OWN_RGB[t.owner] or OWN_RGB.Neutral
    c.bg:SetColorTexture(rgb[1], rgb[2], rgb[3], 0.16)
    local ec = e.inside and { 1, 0.82, 0 } or rgb
    for _, ed in ipairs(c.edges) do ed:SetColorTexture(ec[1], ec[2], ec[3], e.inside and 1 or 0.7) end
    c.banner:SetTexture(ns.FAC_ICON and ns.FAC_ICON[t.owner] or nil)
    c.name:SetText(t.name .. (e.inside and T("  |cffffd100(estás dentro)|r") or ""))
    local a, h = t.inf.Alliance, t.inf.Horde
    local total = a + h
    if total < need then
      c.state:SetText(string.format(T("|cff999999Sin control · influencia %s / %d|r"), num(total), need))
      c.bar.a:SetWidth(math.max(0.01, c.w * a / need)); c.bar.h:SetWidth(math.max(0.01, c.w * h / need))
      c.bar.a:SetShown(a > 0); c.bar.h:SetShown(h > 0)
      c.bar.mark:Hide()
    else
      local pa = a / total
      c.state:SetText(string.format(T("|cff%02x%02x%02x%s|r  ·  |cff4a8cffA %d %%|r  |cffff4a4aH %d %%|r"), rgb[1] * 255, rgb[2] * 255, rgb[3] * 255,
        OWN_NAME[t.owner], math.floor(pa * 100 + 0.5), 100 - math.floor(pa * 100 + 0.5)))
      c.bar.a:SetWidth(math.max(0.01, c.w * pa)); c.bar.h:SetWidth(math.max(0.01, c.w * (1 - pa)))
      c.bar.a:SetShown(pa > 0); c.bar.h:SetShown(pa < 1)
      c.bar.mark:ClearAllPoints(); c.bar.mark:SetPoint("CENTER", c.bar, "LEFT", c.w * (R.CONTROL_SHARE or 0.55), 0); c.bar.mark:Show()
    end
    local ins = cp and ns.Radar and ns.Radar.insideCount and ns.Radar.insideCount(cp) or { Alliance = 0, Horde = 0 }
    local rec = t.recent or { Alliance = 0, Horde = 0 }
    c.line1:SetText(string.format(T("Dentro ahora: |cff4a8cff%d|r / |cffff4a4a%d|r    Última hora: |cff4a8cff+%s|r / |cffff4a4a+%s|r"),
      ins.Alliance, ins.Horde, num(rec.Alliance), num(rec.Horde)))
    c.line2:SetText(string.format(T("|cff999999Victorias: %d A / %d H  ·  última actividad: %s|r"), t.wins.Alliance, t.wins.Horde,
      t.lastTs and agoShort(t.lastTs) or T("nunca")))
    c:SetAlpha((e.active or e.here) and 1 or 0.6)
    c.cp = cp
    c.tip = { t.name, string.format(T("Influencia: Alianza %s · Horda %s"), num(a), num(h)),
      string.format(T("Minutos de presencia (7 días): Alianza %d · Horda %d"), t.presence.Alliance, t.presence.Horde),
      T("Más rango = más influencia (+") .. math.floor((ns.cfg("rankCtrl") or 0) * 100 + 0.5) .. T(" % por rango)."),
      T("|cff999999Clic: abrir el mapa y marcar el punto|r") }
    c:Show()
  end
  for i = #shown + 1, #terr.cards do terr.cards[i]:Hide() end
  terr:SetHeight(92 + math.ceil(math.max(1, #shown) / 3) * (cwH + 8))
end
end) -- ns.defer
