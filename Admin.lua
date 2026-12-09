-- KODE PvP - Administración (dueño y administradores de la comunidad)
-- Todas las acciones se guardan como registros "A" en el historial compartido,
-- asi que llegan a todos los jugadores igual que las victorias.
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local A = {}
ns.Admin = A

local win, tabButtons, panels, cur = nil, {}, {}, "victories"
local TABS = {
  { "victories", T("Victorias") },
  { "adjust", T("Ajustar puntos") },
  { "rules", T("Configuración") },
  { "season", T("Temporada") },
  { "points", T("Puntos de control") },
  { "missions", T("Misiones") },
  { "ach", T("Logros") },
}

function A.act(action, fields)
  if not ns.isAdmin() then return end
  fields = fields or {}
  fields.action = action
  ns.Ledger.create("A", fields)
end

local function input(parent, w)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  return e
end

local function label(parent, text, font)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
  fs:SetJustifyH("LEFT")
  fs:SetText(text)
  return fs
end

local function readNumber(e)
  local t = (e:GetText() or ""):gsub(",", "."):gsub("%s", "")
  return tonumber(t)
end

---------------------------------------------------------------------------
-- Ventanas emergentes
---------------------------------------------------------------------------
local function popupText(self)
  local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
  return eb and eb:GetText() or ""
end

StaticPopupDialogs["KODEPVP_ADMIN_VOID"] = {
  text = T("Anular: %s\nMotivo (opcional):"),
  button1 = T("Anular"),
  button2 = T("Cancelar"),
  hasEditBox = true,
  maxLetters = 80,
  OnAccept = function(self, data)
    local note = popupText(self)
    A.act("void", { target = data, note = note ~= "" and note or nil })
  end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

StaticPopupDialogs["KODEPVP_ADMIN_SEASON"] = {
  text = T("¿Empezar \"%s\"?\n\nEl ranking de todos vuelve a cero. El historial se conserva y las victorias anteriores aparecerán como \"T. anterior\"."),
  button1 = T("Empezar"),
  button2 = T("Cancelar"),
  OnAccept = function(self, data) A.act("season", { value = data }) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

StaticPopupDialogs["KODEPVP_ADMIN_WIPE"] = {
  text = T("¿Borrar TODO el historial de KODE PvP para todos los jugadores? No se puede deshacer."),
  button1 = T("Borrar"), button2 = T("Cancelar"),
  OnAccept = function() A.act("reset", { value = "all" }); ns.out(T("Historial borrado para todos.")) end,
  timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
}
StaticPopupDialogs["KODEPVP_ADMIN_RULES"] = {
  text = T("¿Publicar las nuevas reglas?\n\nSe recalculan los puntos de toda la temporada con los nuevos valores."),
  button1 = T("Publicar"),
  button2 = T("Cancelar"),
  OnAccept = function(self, data) A.act("rules", { value = data }) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

---------------------------------------------------------------------------
-- Pestana: victorias (anular, restaurar, validar reclamaciones)
---------------------------------------------------------------------------
local function buildVictories(p)
  local info = label(p, T("Anula victorias o ajustes que no deban contar, o valida reclamaciones pendientes o en disputa."), "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 4, 0)
  p.list = ns.UI.CreateList(p, 630, 300)
  p.list.header:SetPoint("TOPLEFT", 0, -20)
end

local function refreshVictories(p, res)
  local UI = ns.UI
  local rows = {}
  for _, v in ipairs(res.victories) do
    local names = {}
    for _, w in ipairs(v.winners) do names[#names + 1] = ns.short(w.tag) end
    local pts = {}
    for _, w in ipairs(v.winners) do if v.points[w.tag] then pts[#pts + 1] = ns.Rules.num(v.points[w.tag]) end end
    local buttons
    if v.status == "void" then
      buttons = { nil, { T("Restaurar"), function() A.act("unvoid", { target = v.key }) end } }
    else
      local desc = (UI.KIND[v.kind] or v.kind) .. " " .. table.concat(names, ", ") .. " > " .. ns.short(v.victim.tag)
      local voidBtn = { T("Anular"), function() StaticPopup_Show("KODEPVP_ADMIN_VOID", desc, nil, v.key) end }
      if v.claim and (v.status == "pending" or v.status == "disputed") then
        buttons = { { T("Validar"), function() A.act("verdict", { target = v.claim, value = "A" }) end }, voidBtn }
      else
        buttons = { nil, voidBtn }
      end
    end
    rows[#rows + 1] = {
      ts = v.ts,
      cols = { UI.fmtDate(v.ts), UI.KIND[v.kind] or v.kind, table.concat(names, ", "), ns.short(v.victim.tag),
        table.concat(pts, "/"), UI.statusText(v) },
      tooltip = { v.note or "" },
      buttons = buttons,
    }
  end
  for _, a in ipairs(res.adjustments) do
    local st = a.void and T("|cff888888Anulado|r") or (a.oldSeason and T("|cff888888T. anterior|r") or T("|cff40ff40Aplicado|r"))
    local buttons = a.void
      and { nil, { T("Restaurar"), function() A.act("unvoid", { target = a.id }) end } }
      or { nil, { T("Anular"), function() StaticPopup_Show("KODEPVP_ADMIN_VOID", T("ajuste a ") .. ns.short(a.tag), nil, a.id) end } }
    rows[#rows + 1] = {
      ts = a.ts,
      cols = { UI.fmtDate(a.ts), T("Ajuste"), ns.short(a.tag), a.kind == "duel" and T("(duelos)") or T("(mundo)"),
        (a.pts > 0 and "+" or "") .. ns.Rules.num(a.pts), st },
      tooltip = { T("Motivo: ") .. (a.note or "-") },
      buttons = buttons,
    }
  end
  table.sort(rows, function(x, y) return x.ts > y.ts end)
  while #rows > 300 do table.remove(rows) end
  -- CreateList espera buttons[1] y buttons[2]; un hueco se representa con false
  for _, r in ipairs(rows) do
    if r.buttons then r.buttons = { r.buttons[1] or false, r.buttons[2] or false } end
  end
  p.list:SetData({ { T("Fecha"), 80 }, { T("Tipo"), 50 }, { T("Vencedor(es)"), 120 }, { T("Vencido"), 90 }, { T("Puntos"), 50 }, { T("Estado"), 85 }, { "", 155 } }, rows)
end

---------------------------------------------------------------------------
-- Pestana: ajustar puntos
---------------------------------------------------------------------------
local adjSel, adjKind = nil, "world"

local function buildAdjust(p)
  local info = label(p, T("Suma o resta puntos a un jugador. Aparece en el historial con el motivo."), "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 4, 0)
  p.list = ns.UI.CreateList(p, 300, 280)
  p.list.header:SetPoint("TOPLEFT", 0, -20)

  local x = 340
  local l1 = label(p, T("Cantidad (negativo para restar):"))
  l1:SetPoint("TOPLEFT", x, -30)
  p.points = input(p, 80)
  p.points:SetPoint("TOPLEFT", x + 6, -50)

  local l2 = label(p, T("Ranking:"))
  l2:SetPoint("TOPLEFT", x, -84)
  p.world = ns.UI.makeButton(p, T("Mundo abierto"), 130)
  p.world:SetPoint("TOPLEFT", x, -102)
  p.world:SetScript("OnClick", function() adjKind = "world"; A.refresh() end)
  p.duel = ns.UI.makeButton(p, T("Duelos"), 130)
  p.duel:SetPoint("LEFT", p.world, "RIGHT", 6, 0)
  p.duel:SetScript("OnClick", function() adjKind = "duel"; A.refresh() end)
  p.coins = ns.UI.makeButton(p, T("Monedas"), 130)
  p.coins:SetPoint("LEFT", p.duel, "RIGHT", 6, 0)
  p.coins:SetScript("OnClick", function() adjKind = "coins"; A.refresh() end)

  local l3 = label(p, T("Motivo:"))
  l3:SetPoint("TOPLEFT", x, -136)
  p.note = input(p, 260)
  p.note:SetPoint("TOPLEFT", x + 6, -156)

  p.sel = label(p, "", "GameFontHighlight")
  p.sel:SetPoint("TOPLEFT", x, -192)

  p.apply = ns.UI.makeButton(p, T("Aplicar ajuste"), 160)
  p.apply:SetPoint("TOPLEFT", x, -220)
  p.apply:SetScript("OnClick", function()
    local n = readNumber(p.points)
    if not adjSel then ns.out(T("Elige un jugador de la lista.")); return end
    if not n or n == 0 then ns.out(T("Escribe una cantidad de puntos válida (p. ej. 10 o -5).")); return end
    local note = p.note:GetText() or ""
    if adjKind == "coins" then
      A.act("coins", { target = adjSel, value = math.floor(n), note = note ~= "" and note or nil })
      ns.out(string.format(T("Ajuste aplicado: %s %s%d monedas."), ns.short(adjSel), n > 0 and "+" or "", math.floor(n)))
    else
      A.act("adjust", { target = adjSel, value = ns.round(n, 1), kind = adjKind, note = note ~= "" and note or nil })
      ns.out(string.format(T("Ajuste aplicado: %s %s%s puntos (%s)."), ns.short(adjSel), n > 0 and "+" or "", ns.Rules.num(n),
        adjKind == "duel" and T("duelos") or T("mundo abierto")))
    end
    p.points:SetText("")
    p.note:SetText("")
  end)
end

local function refreshAdjust(p, res)
  local tags, seen = {}, {}
  for _, s in ipairs(res.ranking) do if not seen[s.tag] then seen[s.tag] = true; tags[#tags + 1] = s.tag end end
  for tag in pairs(ns.db.players) do if not seen[tag] then seen[tag] = true; tags[#tags + 1] = tag end end
  table.sort(tags)
  local rows = {}
  for _, tag in ipairs(tags) do
    local s = res.standings[tag]
    rows[#rows + 1] = {
      cols = { ns.short(tag), s and ns.Rules.num(s.world.points) or "0", s and ns.Rules.num(s.duel.points) or "0",
        tostring(res.eco and res.eco.balance[tag] or 0) },
      selected = adjSel == tag,
      onClick = function() adjSel = tag; A.refresh() end,
    }
  end
  p.list:SetData({ { T("Jugador"), 120 }, { T("Mundo"), 60 }, { T("Duelos"), 60 }, { T("Monedas"), 60 } }, rows)
  ns.Theme.select(p.world, false); ns.Theme.select(p.duel, false); ns.Theme.select(p.coins, false)
  if adjKind == "world" then ns.Theme.select(p.world, true) elseif adjKind == "duel" then ns.Theme.select(p.duel, true) else ns.Theme.select(p.coins, true) end
  p.sel:SetText(adjSel and (T("Jugador: |cffffd100") .. ns.short(adjSel) .. "|r") or T("Ningún jugador elegido"))
end

---------------------------------------------------------------------------
-- Pestana: reglas
---------------------------------------------------------------------------
StaticPopupDialogs["KODEPVP_ADMIN_CFG"] = {
  text = T("¿Publicar la configuración?\n\nLlega a todos los jugadores y los puntos, monedas y territorio se recalculan con los nuevos valores."),
  button1 = T("Publicar"), button2 = T("Cancelar"),
  OnAccept = function(self, data) A.act("cfg", { value = data }) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

local function buildRules(p)
  local info = label(p, T("Todo lo ajustable del addon. Llega a todos sin actualizar. Usa coma o punto para los decimales."), "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 4, 0)
  local sf = CreateFrame("ScrollFrame", nil, p, T("UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 0, -20)
  sf:SetSize(760, 285)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(740, 10)
  sf:SetScrollChild(child)
  p.inputs = {}
  local y = -4
  for _, d in ipairs(ns.CFG) do
    if d.s then
      y = y - 6
      local h = label(child, d.s, "GameFontNormal")
      h:SetPoint("TOPLEFT", 4, y)
      y = y - 22
    else
      local l = label(child, d[2], "GameFontHighlightSmall")
      l:SetPoint("TOPLEFT", 16, y - 4)
      l:SetWidth(470)
      local e = input(child, 70)
      e:SetPoint("TOPLEFT", 500, y)
      local def = label(child, T("|cff888888por defecto ") .. ns.Rules.num(d[3]) .. "|r", "GameFontHighlightSmall")
      def:SetPoint("LEFT", e, "RIGHT", 10, 0)
      p.inputs[d[1]] = e
      y = y - 24
    end
  end
  child:SetHeight(-y + 10)
  p.publish = ns.UI.makeButton(p, T("Publicar configuración"), 180)
  p.publish:SetPoint("TOPLEFT", 4, -312)
  p.publish:SetScript("OnClick", function()
    local t = {}
    for _, d in ipairs(ns.CFG) do
      if d[1] then
        local n = readNumber(p.inputs[d[1]])
        if not n or n < 0 then ns.out(T("Valor no válido en: ") .. d[2]); return end
        t[d[1]] = n
      end
    end
    StaticPopup_Show("KODEPVP_ADMIN_CFG", nil, nil, ns.encodeCfg(t))
  end)
  p.defaults = ns.UI.makeButton(p, T("Valores por defecto"), 160)
  p.defaults:SetPoint("LEFT", p.publish, "RIGHT", 8, 0)
  p.defaults:SetScript("OnClick", function()
    for _, d in ipairs(ns.CFG) do if d[1] then p.inputs[d[1]]:SetText(ns.Rules.num(d[3])) end end
    ns.out(T("Valores por defecto cargados. Pulsa Publicar para aplicarlos."))
  end)
  p.current = label(p, "", "GameFontHighlightSmall")
  p.current:SetPoint("LEFT", p.defaults, "RIGHT", 12, 0)
end

local function refreshRules(p, res, force)
  if force then
    for _, d in ipairs(ns.CFG) do if d[1] then p.inputs[d[1]]:SetText(ns.Rules.num(ns.cfg(d[1]))) end end
  end
  p.current:SetText(res.cfg.ts and (T("Publicada el ") .. ns.UI.fmtDate(res.cfg.ts)) or T("Se usan los valores por defecto."))
end

---------------------------------------------------------------------------
-- Pestana: temporada
---------------------------------------------------------------------------
local function buildSeason(p)
  p.text = label(p, "", "GameFontHighlight")
  p.text:SetPoint("TOPLEFT", 10, -10)
  p.text:SetWidth(600)
  local l = label(p, T("Nombre de la nueva temporada:"))
  l:SetPoint("TOPLEFT", 10, -110)
  p.name = input(p, 220)
  p.name:SetPoint("TOPLEFT", 16, -130)
  p.start = ns.UI.makeButton(p, T("Empezar nueva temporada"), 200)
  p.start:SetPoint("TOPLEFT", 10, -164)
  p.start:SetScript("OnClick", function()
    local name = p.name:GetText() or ""
    if name == "" then ns.out(T("Escribe un nombre para la temporada.")); return end
    StaticPopup_Show("KODEPVP_ADMIN_SEASON", name, nil, name)
  end)
  local warn = label(p, T("Pone el ranking de todos a cero. No borra nada: el historial se conserva."), "GameFontHighlightSmall")
  warn:SetPoint("TOPLEFT", 10, -196)
  p.wipe = ns.UI.makeButton(p, T("Borrar todo el historial"), 200)
  p.wipe:SetPoint("TOPLEFT", 10, -236)
  p.wipe:SetScript("OnClick", function() StaticPopup_Show("KODEPVP_ADMIN_WIPE") end)
  local warn2 = label(p, T("Borra para todos: duelos, victorias, reclamaciones, puntos, temporadas, monedas, compras, misiones, puntos de control creados y el historial personal. Se mantiene la configuración y los puntos fijos."), "GameFontHighlightSmall")
  warn2:SetPoint("TOPLEFT", 10, -266)
  warn2:SetWidth(600)
  warn2:SetJustifyH("LEFT")
end

local function refreshSeason(p, res, force)
  local s = res.season
  local count = 0
  for _, v in ipairs(res.victories) do if not v.oldSeason and v.status == "ok" then count = count + 1 end end
  p.text:SetText(string.format(T("Temporada actual: |cffffd100%s|r\nEmpezó: %s\nVictorias confirmadas en esta temporada: %d"),
    s.name, s.start > 0 and ns.UI.fmtDate(s.start) or T("desde el principio"), count))
  if force then p.name:SetText(T("Temporada ") .. (s.n + 1)) end
end

---------------------------------------------------------------------------
-- Ventana
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Pestana: puntos de control
---------------------------------------------------------------------------
local function buildPoints(p)
  local info = label(p, T("Hay un punto fijo en cada mapa en disputa. Puedes crear otro, moverlo o eliminarlo (no en ciudades, solo territorio en disputa). Todos tienen el radio de Configuración."), "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 4, 0)
  info:SetWidth(640)
  local l1 = label(p, T("Nombre:"))
  l1:SetPoint("TOPLEFT", 4, -26)
  p.name = input(p, 200)
  p.name:SetPoint("LEFT", l1, "RIGHT", 10, 0)
  p.create = ns.UI.makeButton(p, T("Crear aquí"), 120)
  p.create:SetPoint("LEFT", p.name, "RIGHT", 12, 0)
  p.create:SetScript("OnClick", function()
    local name = (p.name:GetText() or ""):gsub("/", " ")
    if name == "" then ns.out(T("Escribe un nombre para el punto.")); return end
    local okP, why = ns.pointPlaceOK()
    if not okP then ns.out(why); return end
    local radius = ns.cfg("pointRadius")
    local wx, wy, inst = ns.worldPos()
    if not wx then ns.out(T("No se puede leer tu posición aquí.")); return end
    local map, mx, my = ns.Radar.mapPos()
    local f4 = function(v) return v and string.format("%.4f", v) or "" end
    A.act("cpoint", { target = "cp" .. ns.now(), note = name,
      value = table.concat({ ns.S(map), f4(mx), f4(my), ns.S(wx), ns.S(wy), ns.S(inst or 0), ns.S(radius), ns.clean(ns.me.zone or "") }, "/") })
    ns.out(T("Punto de control creado: ") .. name)
    p.name:SetText("")
  end)
  local l2 = label(p, T("Mover a (x y):"))
  l2:SetPoint("TOPLEFT", 4, -56)
  p.coords = input(p, 90)
  p.coords:SetPoint("LEFT", l2, "RIGHT", 10, 0)
  local h2 = label(p, T("Vacío = a tu posición. Con coordenadas (p. ej. 45 30) se mueve dentro de su mapa."), "GameFontHighlightSmall")
  h2:SetPoint("LEFT", p.coords, "RIGHT", 10, 0)
  p.list = ns.UI.CreateList(p, 630, 230)
  p.list.header:SetPoint("TOPLEFT", 0, -84)
end

-- Mover un punto: a mi posicion, o a unas coordenadas de su mapa
local function movePoint(p, id, cp)
  local f4 = function(v) return v and string.format("%.4f", v) or "" end
  local txt = (p.coords:GetText() or ""):gsub(",", " ")
  local cx, cy = txt:match("^%s*([%d%.]+)%s+([%d%.]+)%s*$")
  local map, mx, my, wx, wy, inst, zone
  if cx then
    cx, cy = tonumber(cx), tonumber(cy)
    if cx > 1 or cy > 1 then cx, cy = cx / 100, cy / 100 end
    if not (cp.map and cx >= 0 and cx <= 1 and cy >= 0 and cy <= 1) then ns.out(T("Coordenadas no válidas (de 0 a 100).")); return end
    local ok, cont, pos = ns.try(C_Map and C_Map.GetWorldPosFromMapPos, cp.map, CreateVector2D and CreateVector2D(cx, cy))
    if ok and pos and pos.GetXY then
      local okXY, a, b = ns.try(pos.GetXY, pos)
      if okXY and type(a) == "number" then wx, wy, inst = ns.round(a, 1), ns.round(b, 1), tonumber(cont) or cp.inst end
    end
    if not wx then ns.out(T("No se pudo calcular la posición en ese mapa.")); return end
    map, mx, my, zone = cp.map, cx, cy, cp.zone
  else
    local okP, why = ns.pointPlaceOK()
    if not okP then ns.out(why); return end
    wx, wy, inst = ns.worldPos()
    if not wx then ns.out(T("No se puede leer tu posición aquí.")); return end
    map, mx, my = ns.Radar.mapPos()
    zone = ns.me.zone
  end
  A.act("cpmove", { target = id,
    value = table.concat({ ns.S(map), f4(mx), f4(my), ns.S(wx), ns.S(wy), ns.S(inst or 0), ns.clean(zone or "") }, "/") })
  ns.out(string.format("Punto movido: %s → (%d, %d)", cp.name or id, math.floor((mx or 0) * 100 + 0.5), math.floor((my or 0) * 100 + 0.5)))
  p.coords:SetText("")
end

-- Mover un punto sin la ventana (/kpvp y pruebas): txt = "x y" o vacio (mi posicion)
function A.movePoint(id, txt)
  local cp = ns.results and ns.results.cpoints and ns.results.cpoints[id]
  if not cp then ns.out(T("No existe ese punto de control.")); return end
  local box = { t = txt or "" }
  function box:GetText() return self.t end
  function box:SetText(v) self.t = v end
  movePoint({ coords = box }, id, cp)
end

local function refreshPoints(p, res, force)
  local rows = {}
  for id, cp in pairs(res.cpoints or {}) do
    local t = res.territory and res.territory["p:" .. id]
    rows[#rows + 1] = {
      ts = cp.ts,
      cols = { cp.name, cp.fixed and T("Fijo") or (cp.owner and T("Comprado") or ns.UI.fmtDate(cp.ts)), ns.S(cp.radius) .. T(" m"), t and t.ownerText or T("Neutral") },
      buttons = { { T("Mover"), function() movePoint(p, id, cp) end }, { T("Eliminar"), function() A.act("cpdel", { target = id }) end } },
    }
  end
  table.sort(rows, function(a, b) if a.ts ~= b.ts then return a.ts > b.ts end return a.cols[1] < b.cols[1] end)
  if #rows == 0 then rows[1] = { wide = true, cols = { T("No hay puntos de control. Ve al lugar, ponle nombre y pulsa \"Crear aquí\".") } } end
  p.list:SetData({ { T("Nombre"), 200 }, { T("Creado"), 70 }, { T("Radio"), 50 }, { T("Controla"), 140 }, { "", 170 } }, rows)
end

---------------------------------------------------------------------------
-- Pestana: misiones especiales
---------------------------------------------------------------------------
local misType = "kill"
local function buildMissions(p)
  local info = label(p, T("Misiones con premio en monedas. Cada jugador puede completarlas una vez."), "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 4, 0)
  local l1 = label(p, T("Título:"))
  l1:SetPoint("TOPLEFT", 4, -26)
  p.title = input(p, 220)
  p.title:SetPoint("LEFT", l1, "RIGHT", 10, 0)
  p.tkill = ns.UI.makeButton(p, T("Vencer a un jugador"), 150)
  p.tkill:SetPoint("LEFT", p.title, "RIGHT", 14, 0)
  p.tkill:SetScript("OnClick", function() misType = "kill"; A.refresh() end)
  p.tzone = ns.UI.makeButton(p, T("Victorias en zona"), 150)
  p.tzone:SetPoint("LEFT", p.tkill, "RIGHT", 6, 0)
  p.tzone:SetScript("OnClick", function() misType = "zone"; A.refresh() end)
  p.lparam = label(p, "")
  p.lparam:SetPoint("TOPLEFT", 4, -56)
  p.param = input(p, 200)
  p.param:SetPoint("LEFT", p.lparam, "RIGHT", 10, 0)
  local l3 = label(p, T("Nº:"))
  l3:SetPoint("LEFT", p.param, "RIGHT", 14, 0)
  p.count = input(p, 36)
  p.count:SetPoint("LEFT", l3, "RIGHT", 8, 0)
  local l4 = label(p, T("Premio:"))
  l4:SetPoint("LEFT", p.count, "RIGHT", 14, 0)
  p.reward = input(p, 50)
  p.reward:SetPoint("LEFT", l4, "RIGHT", 8, 0)
  local l5 = label(p, T("Días:"))
  l5:SetPoint("LEFT", p.reward, "RIGHT", 14, 0)
  p.days = input(p, 36)
  p.days:SetPoint("LEFT", l5, "RIGHT", 8, 0)
  -- Rellenar con mi zona actual o con el jugador que tengo de objetivo
  p.fill = ns.UI.makeButton(p, T("Mi zona"), 100)
  p.fill:SetPoint("LEFT", p.days, "RIGHT", 14, 0)
  p.fill:SetScript("OnClick", function()
    if misType == "kill" then
      local s = ns.Detect.snapshot and ns.Detect.snapshot("target")
      local tag = s and ns.results and ns.results.tagOf(s.char)
      if tag then p.param:SetText(ns.short(tag))
      else ns.out(T("Selecciona de objetivo a un jugador que tenga KODE PvP.")) end
    else
      if ns.me.zone and ns.me.zone ~= "" then p.param:SetText(ns.zoneName(ns.me.zone)) end
    end
  end)
  p.create = ns.UI.makeButton(p, T("Crear misión"), 120)
  p.create:SetPoint("TOPLEFT", 4, -86)
  p.help = label(p, "", "GameFontHighlightSmall")
  p.help:SetPoint("LEFT", p.create, "RIGHT", 12, 0)
  p.help:SetWidth(620)
  p.help:SetJustifyH("LEFT")
  p.create:SetScript("OnClick", function()
    local title = (p.title:GetText() or ""):gsub("/", " ")
    local param = (p.param:GetText() or ""):gsub("/", " ")
    local reward = readNumber(p.reward)
    local days = readNumber(p.days) or 7
    local count = readNumber(p.count) or 1
    if title == "" or param == "" or not reward or reward <= 0 then
      ns.out(T("Rellena el título, el objetivo y el premio.")); return
    end
    local expires = ns.now() + math.floor(days * 86400)
    local value
    if misType == "kill" then
      local res, tag = ns.results, nil
      local q = param:lower()
      for t in pairs(ns.db.players) do if t:lower() == q or ns.short(t):lower() == q then tag = t end end
      for _, s in ipairs(res and res.ranking or {}) do if s.tag:lower() == q or ns.short(s.tag):lower() == q then tag = s.tag end end
      if not tag then ns.out(T("No conozco a ese jugador. Escribe su BattleTag o su nombre (p. ej. Marc).")); return end
      value = table.concat({ "kill", tag, math.floor(reward), expires }, "/")
    else
      -- (0.17.5) la zona se guarda por su mapa si coincide con la tuya (igual en todos los idiomas)
      local zkey = param
      if ns.me.zone and param:lower() == ns.zoneName(ns.me.zone):lower() then zkey = ns.me.zone end
      value = table.concat({ "zone", zkey, math.floor(count), math.floor(reward), expires }, "/")
    end
    A.act("mission", { target = "m" .. ns.now(), note = title, value = value })
    ns.out(T("Misión creada: ") .. title)
    p.title:SetText(""); p.param:SetText("")
  end)
  p.list = ns.UI.CreateList(p, 760, 220)
  p.list.header:SetPoint("TOPLEFT", 0, -120)
end

local function refreshMissions(p, res, force)
  if force then
    if (p.reward:GetText() or "") == "" then p.reward:SetText("50") end
    if (p.days:GetText() or "") == "" then p.days:SetText("7") end
    if (p.count:GetText() or "") == "" then p.count:SetText("3") end
  end
  ns.Theme.select(p.tkill, false); ns.Theme.select(p.tzone, false)
  if misType == "kill" then
    ns.Theme.select(p.tkill, true); p.lparam:SetText(T("Jugador a vencer:"))
    p.fill:SetText(T("Mi objetivo"))
    p.help:SetText(T("Escribe su BattleTag (Marc#1111) o su nombre corto (Marc), o pulsa \"Mi objetivo\" con él seleccionado. ") ..
      T("Vale cualquiera de sus personajes. Cuenta una victoria confirmada en mundo abierto. \"Nº\" no se usa."))
  else
    ns.Theme.select(p.tzone, true); p.lparam:SetText(T("Zona (nombre exacto):"))
    p.fill:SetText(T("Mi zona"))
    p.help:SetText(T("Nombre de la zona tal como sale en el juego (p. ej. Vega de Tuercespina), o pulsa \"Mi zona\" estando en ella. ") ..
      T("\"Nº\" = victorias en mundo abierto que hay que conseguir en esa zona."))
  end
  local rows = {}
  for id, m in pairs(res.eco and res.eco.missions or {}) do
    local done = 0
    for _ in pairs(res.eco.missionDone[id] or {}) do done = done + 1 end
    local desc = m.type == "kill" and (T("Vencer a ") .. ns.short(m.victim)) or (m.need .. T(" victorias en ") .. ns.zoneName(m.zone))
    rows[#rows + 1] = {
      ts = m.ts,
      cols = { m.title, desc, m.reward .. T(" mon."), T("Hasta ") .. ns.UI.fmtDate(m.expires), done .. T(" completada(s)") },
      buttons = { false, { T("Eliminar"), function() A.act("mdel", { target = id }) end } },
    }
  end
  table.sort(rows, function(a, b) return a.ts > b.ts end)
  if #rows == 0 then rows[1] = { wide = true, cols = { T("No hay misiones especiales.") } } end
  p.list:SetData({ { T("Título"), 160 }, { T("Objetivo"), 170 }, { T("Premio"), 70 }, { T("Fin"), 120 }, { "", 110 }, { "", 120 } }, rows)
end

---------------------------------------------------------------------------
-- Pestana: logros (metas de cada nivel)
---------------------------------------------------------------------------
local function buildAch(p)
  local info = label(p, T("Metas de cada nivel separadas por comas (vacío = logro desactivado) y el título que da cada nivel separado por punto y coma."), "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", 4, 0)
  info:SetWidth(790)
  local h1 = label(p, T("Metas"), "GameFontNormalSmall"); h1:SetPoint("TOPLEFT", 134, -16)
  local h2 = label(p, T("Títulos (nivel 1; nivel 2; ...)"), "GameFontNormalSmall"); h2:SetPoint("TOPLEFT", 284, -16)
  p.rows = {}
  for i, d in ipairs(ns.Rules.ACH) do
    local y = -30 - (i - 1) * 29
    local n = label(p, d.name, "GameFontNormalSmall")
    n:SetPoint("TOPLEFT", 4, y - 4)
    n:SetWidth(126)
    local e = input(p, 140)
    e:SetPoint("TOPLEFT", 134, y)
    local et = input(p, 330)
    et:SetPoint("LEFT", e, "RIGHT", 10, 0)
    local save = ns.UI.makeButton(p, T("Guardar"), 70, 20)
    save:SetPoint("LEFT", et, "RIGHT", 8, 0)
    save:SetScript("OnClick", function()
      local tiers = ns.Rules.parseTiers(e:GetText())
      local titles = ns.Rules.parseTitles((et:GetText() or ""):gsub("[~|%^,=]", ""))
      A.act("ach", { target = d.id, value = table.concat(tiers, ",") })
      A.act("achtitle", { target = d.id, value = table.concat(titles, "/") })
      ns.out(T("Logro ") .. d.name .. ": " .. (#tiers > 0 and table.concat(tiers, ", ") or T("desactivado")))
      e:ClearFocus(); et:ClearFocus()
    end)
    local reset = ns.UI.makeButton(p, T("Por defecto"), 86, 20)
    reset:SetPoint("LEFT", save, "RIGHT", 4, 0)
    reset:SetScript("OnClick", function()
      A.act("ach", { target = d.id, value = table.concat(d.tiers, ",") })
      A.act("achtitle", { target = d.id, value = table.concat(d.titles or {}, "/") })
      e:ClearFocus(); et:ClearFocus()
    end)
    p.rows[i] = { def = d, edit = e, titles = et }
  end
end

local function refreshAch(p, res, force)
  local cur = {}
  for _, d in ipairs(res.achDefs or {}) do cur[d.id] = d end
  local function focused(eb) return eb.HasFocus and eb:HasFocus() end
  for _, r in ipairs(p.rows) do
    local d = cur[r.def.id]
    if force or not focused(r.edit) then r.edit:SetText(d and table.concat(d.tiers, ", ") or "") end
    if force or not focused(r.titles) then
      local t = d and d.titles or (ns.Rules._achTitles and ns.Rules._achTitles[r.def.id] and ns.Rules.parseTitles(ns.Rules._achTitles[r.def.id])) or r.def.titles or {}
      r.titles:SetText(table.concat(t, "; "))
    end
  end
end

local REFRESH = { ach = refreshAch, missions = refreshMissions, victories = refreshVictories, adjust = refreshAdjust, rules = refreshRules, season = refreshSeason, points = refreshPoints }

-- Pestanas que puede usar un administrador que no es el dueno
local ADMIN_TABS = { victories = true, points = true, missions = true }
local function allowed(t) return ns.isOwner() or ADMIN_TABS[t] end

function A.refresh(force)
  if not win or not win:IsShown() then return end
  local res = ns.results
  if not res then return end
  if not allowed(cur) then cur = "victories" end
  for _, t in ipairs(TABS) do tabButtons[t[1]]:SetShown(allowed(t[1]) and true or false) end
  for k, p in pairs(panels) do if k == cur then p:Show() else p:Hide() end end
  for _, t in ipairs(TABS) do
    ns.Theme.select(tabButtons[t[1]], t[1] == cur)
  end
  REFRESH[cur](panels[cur], res, force)
end

function A.setTab(t)
  if not REFRESH[t] or not allowed(t) then return end
  cur = t
  A.refresh(true)
end

local function build()
  win = ns.UI.makeWindow("KodePvPAdminFrame", 840, 470, T("KODE PvP · Administración"), "DIALOG")
  local x = 20
  local tw = math.floor((800 - (#TABS - 1) * 4) / #TABS)
  for _, t in ipairs(TABS) do
    local b = ns.UI.makeTab(win, t[2], tw)
    b:SetPoint("TOPLEFT", x, -44)
    b:SetScript("OnClick", function() A.setTab(t[1]) end)
    tabButtons[t[1]] = b
    x = x + tw + 4
  end
  local builders = { ach = buildAch, missions = buildMissions, victories = buildVictories, adjust = buildAdjust, rules = buildRules, season = buildSeason, points = buildPoints }
  for _, t in ipairs(TABS) do
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", 22, -76)
    p:SetPoint("BOTTOMRIGHT", -22, 16)
    builders[t[1]](p)
    panels[t[1]] = p
  end
  win:SetScript("OnShow", function() A.refresh(true) end)
end

function A.show()
  if not ns.isAdmin() then return end
  if not win then build() end
  win:Show()
end

function A.toggle()
  if not ns.isAdmin() then return end
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show(); win:Raise() end
end

ns.listen("RESULTS", function() A.refresh(false) end)
ns.listen("THEME", function() A.refresh(false) end)
end) -- ns.defer
