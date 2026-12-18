-- KODE PvP - Interfaz
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local UI = {}
ns.UI = UI

local ROW_H = 18
local FACTION = { Alliance = T("|cff4a8cffAlianza|r"), Horde = T("|cffff4a4aHorda|r") }
local KIND = { duel = T("Duelo"), world = T("Mundo") }
local STATUS_COLOR = { ok = "|cff40ff40", pending = "|cffffd100", disputed = "|cffff6060", void = "|cff888888" }
UI.KIND, UI.STATUS_COLOR = KIND, STATUS_COLOR

---------------------------------------------------------------------------
-- Ayudas de formato
---------------------------------------------------------------------------
local function classColored(text, class, noIcon)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  local icon = (text ~= "" and not noIcon and ns.classIcon) and ns.classIcon(class, 16) or ""
  if c and c.colorStr then return icon .. "|c" .. c.colorStr .. text .. "|r" end
  return icon .. text
end

-- Hace cuanto, en corto (para columnas estrechas): "3 min", "2 h", "5 d"
local function agoShort(ts)
  if not ts then return "-" end
  local d = ns.now() - ts
  if d < 120 then return T("ahora") end
  if d < 3600 then return math.floor(d / 60) .. T(" min") end
  if d < 86400 then return math.floor(d / 3600) .. T(" h") end
  return math.floor(d / 86400) .. T(" d")
end
local ONLINE_DOT = "|TInterface\\COMMON\\Indicator-Green:12:12|t"

local function className(class)
  return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class or ""
end

local function ago(ts)
  if not ts then return T("nunca") end
  local d = ns.now() - ts
  if d < 120 then return T("ahora") end
  if d < 3600 then return string.format(T("hace %d min"), math.floor(d / 60)) end
  if d < 86400 then return string.format(T("hace %d h"), math.floor(d / 3600)) end
  return string.format(T("hace %d d"), math.floor(d / 86400))
end

local function fmtDate(ts) return date("%d/%m %H:%M", ts) end

local function playerLabel(tag)
  if tag == ns.me.tag then return ns.short(tag) .. T(" (tú)") end
  return ns.short(tag)
end

local function makeWindow(name, w, h, title, strata)
  -- Todo dentro de la ventana principal: el resto de "ventanas" son vistas suyas
  if name ~= "KodePvPFrame" and UI.embedWindow then return UI.embedWindow(name, w, h, title) end
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata(strata or "HIGH")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.title:SetPoint("TOP", 0, -16)
  f.title:SetText(title)
  ns.Theme.registerWindow(f)
  local close = CreateFrame("Button", nil, f, T("UIPanelCloseButton"))
  close:SetPoint("TOPRIGHT", -6, -6)
  f:Hide()
  tinsert(UISpecialFrames, name)
  return f
end

local function makeButton(parent, text, w, h)
  return ns.Theme.makeButton(parent, text, w, h)
end

local function makeTab(parent, text, w)
  local b = ns.Theme.makeButton(parent, text, w, 22)
  b.kodeTab = true
  ns.Theme.skinButton(b)
  return b
end

---------------------------------------------------------------------------
-- Lista con columnas y desplazamiento
---------------------------------------------------------------------------
-- (1.0.2) Ordenar listas por columna: valor de orden de una celda.
-- Numeros (y tiempos: mas reciente = mayor) o texto sin codigos de color. nil = vacio (siempre al final).
local TIME_UNIT = { min = 60, h = 3600, d = 86400, s = 1 }
local function cellSortValue(d, c)
  if d.sort and d.sort[c] ~= nil then return d.sort[c] end
  local s = tostring(d.cols and d.cols[c] or "")
  s = s:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or s == "-" or s == "nunca" or s == "never" then return nil end
  if s == "ahora" or s == "now" then return 0 end
  local n, u = s:match("^hace (%d+) (%a+)$")
  if not n then n, u = s:match("^(%d+) (%a+) ago$") end
  if not n then n, u = s:match("^(%d+) (%a+)$") end
  if n and TIME_UNIT[u] then return -(tonumber(n) * TIME_UNIT[u]) end
  local dd, mm, hh, mi = s:match("^(%d+)/(%d+) (%d+):(%d+)")
  if dd then return ((tonumber(mm) * 31 + tonumber(dd)) * 24 + tonumber(hh)) * 60 + tonumber(mi) end
  local num = s:gsub("^#", ""):match("^%-?%d+[%.,]?%d*")
  if num then return tonumber((num:gsub(",", "."))) end
  return s:lower()
end
local function sortLess(a, b, desc)
  -- vacios al final; numeros antes que textos
  if a.v == nil or b.v == nil then
    if a.v == nil and b.v == nil then return a.i < b.i end
    return b.v == nil
  end
  local ta, tb = type(a.v), type(b.v)
  if ta ~= tb then return ta == "number" end
  if a.v == b.v then return a.i < b.i end
  if desc then return a.v > b.v end
  return a.v < b.v
end
UI._cellSortValue = cellSortValue

local function CreateList(parent, w, h, opts)
  opts = opts or {}
  local RH = opts.rowH or ROW_H
  local FONT_ROW, FONT_HEAD = opts.font or "GameFontHighlightSmall", opts.headFont or "GameFontNormalSmall"
  local list = { rows = {}, w = w }
  list.header = CreateFrame("Frame", nil, parent)
  list.header:SetSize(w, RH)
  list.header.cols = {}
  list.sf = CreateFrame("ScrollFrame", nil, parent, T("UIPanelScrollFrameTemplate"))
  list.sf:SetSize(w, h)
  list.sf:SetPoint("TOPLEFT", list.header, "BOTTOMLEFT", 0, -2)
  list.content = CreateFrame("Frame", nil, list.sf)
  list.content:SetSize(w, 1)
  list.sf:SetScrollChild(list.content)

  local function layoutCols(holder, cols, layout, font)
    local x = 4
    -- si las columnas no llenan la lista, se ensanchan en proporcion
    local sum = 0
    for _, col in ipairs(layout) do sum = sum + col[2] end
    local k = (opts.stretch and sum > 0 and sum < w - 12) and ((w - 12) / sum) or 1
    for c, col in ipairs(layout) do
      local fs = cols[c]
      if not fs then
        fs = holder:CreateFontString(nil, "OVERLAY", font)
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        cols[c] = fs
      end
      fs:ClearAllPoints()
      fs:SetPoint("LEFT", holder, "LEFT", x, 0)
      fs:SetWidth(math.floor(col[2] * k) - 6)
      fs:Show()
      x = x + math.floor(col[2] * k)
    end
    for c = #layout + 1, #cols do cols[c]:Hide() end
  end

  local function getRow(i)
    local row = list.rows[i]
    if row then return row end
    row = CreateFrame("Frame", nil, list.content)
    row:SetHeight(RH)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * RH)
    row:SetPoint("RIGHT", list.content, "RIGHT")
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.cols = {}
    row.btns = {}
    for b = 1, 2 do
      local btn = makeButton(row, "", opts.rowH and 96 or 74, RH - 2)
      btn:Hide()
      row.btns[b] = btn
    end
    row.btns[2]:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.btns[1]:SetPoint("RIGHT", row.btns[2], "LEFT", -4, 0)
    list.rows[i] = row
    return row
  end

  list.sortState = {} -- (1.0.2) por juego de columnas: { col, desc }
  function list:SetData(layout, data)
    self._layout, self._data = layout, data
    layoutCols(self.header, self.header.cols, layout, FONT_HEAD)
    local hc = ns.Theme.rows().header
    local names = {}
    for c, col in ipairs(layout) do names[c] = col[1] end
    local skey = table.concat(names, "|")
    local st = (not opts.noSort) and self.sortState[skey] or nil
    self.header.btns = self.header.btns or {}
    for c, col in ipairs(layout) do
      local label = col[1]
      if st and st.col == c then
        label = label .. " |TInterface\\Buttons\\" .. (st.desc and T("Arrow-Down-Up") or T("Arrow-Up-Up")) .. T(":12:12:0:-2|t")
      end
      self.header.cols[c]:SetText(label)
      self.header.cols[c]:SetTextColor(hc[1], hc[2], hc[3])
      -- titulo clicable: 1.er clic ordena (numeros de mayor a menor, textos A-Z), 2.o al reves, 3.o orden original
      local b = self.header.btns[c]
      if not opts.noSort and col[1] ~= "" then
        if not b then
          b = CreateFrame("Button", nil, self.header)
          self.header.btns[c] = b
        end
        local fs = self.header.cols[c]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", fs, "LEFT", -2, RH / 2)
        b:SetSize(math.max(20, (fs.GetWidth and fs:GetWidth() or 40) + 4), RH)
        b:SetScript("OnClick", function()
          local cur = self.sortState[skey]
          if not cur or cur.col ~= c then
            local firstNum = false
            for _, d in ipairs(self._data or {}) do
              if not d.wide then
                local v = cellSortValue(d, c)
                if v ~= nil then firstNum = type(v) == "number"; break end
              end
            end
            self.sortState[skey] = { col = c, desc = firstNum, first = firstNum }
          elseif cur.desc == cur.first then
            cur.desc = not cur.desc
          else
            self.sortState[skey] = nil
          end
          self:SetData(self._layout, self._data)
        end)
        b:SetScript("OnEnter", function(btn)
          GameTooltip:SetOwner(btn, "ANCHOR_TOP")
          GameTooltip:SetText(col[1])
          GameTooltip:AddLine(ns.T and ns.T("Clic: ordenar por esta columna (otro clic, al revés)") or T("Clic: ordenar por esta columna (otro clic, al revés)"), 1, 1, 1, true)
          GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Show()
      elseif b then
        b:Hide()
      end
    end
    for c = #layout + 1, #(self.header.btns) do self.header.btns[c]:Hide() end
    -- ordenar por bloques (las filas de seccion quedan donde estan)
    if st and st.col <= #layout then
      local out, block = {}, {}
      local function flush()
        local tmp = {}
        for i, d in ipairs(block) do tmp[i] = { d = d, i = i, v = cellSortValue(d, st.col) } end
        table.sort(tmp, function(a, b) return sortLess(a, b, st.desc) end)
        for _, t in ipairs(tmp) do out[#out + 1] = t.d end
        block = {}
      end
      for _, d in ipairs(data) do
        if d.wide or d.section or d.noSort then flush(); out[#out + 1] = d else block[#block + 1] = d end
      end
      flush()
      data = out
    end
    for i, d in ipairs(data) do
      local row = getRow(i)
      layoutCols(row, row.cols, layout, FONT_ROW)
      for c = 1, #layout do row.cols[c]:SetText(d.cols[c] or "") end
      if d.wide then
        row.cols[1]:SetWidth(self.w - 10)
        for c = 2, #layout do row.cols[c]:SetText("") end
      end
      local rc = ns.Theme.rows()
      local c = d.selected and rc.sel or (d.section and rc.section) or ((i % 2 == 0) and rc.alt or nil)
      if c then row.bg:SetColorTexture(c[1], c[2], c[3], c[4]) else row.bg:SetColorTexture(0, 0, 0, 0) end
      for b = 1, 2 do
        local spec = d.buttons and d.buttons[b]
        local btn = row.btns[b]
        if spec then
          btn:SetText(spec[1])
          btn:SetScript("OnClick", spec[2])
          btn:Show()
        else
          btn:Hide()
        end
      end
      local interactive = d.onClick or d.tooltip
      row:EnableMouse(interactive and true or false)
      row:SetScript("OnMouseDown", d.onClick)
      if d.tooltip then
        row:SetScript("OnEnter", function(r)
          GameTooltip:SetOwner(r, "ANCHOR_CURSOR")
          for li, line in ipairs(d.tooltip) do
            if li == 1 then GameTooltip:SetText(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end
          end
          GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
      else
        row:SetScript("OnEnter", nil)
        row:SetScript("OnLeave", nil)
      end
      row:Show()
    end
    for i = #data + 1, #self.rows do self.rows[i]:Hide() end
    self.content:SetHeight(math.max(1, #data * RH))
  end

  return list
end

UI.makeWindow, UI.makeButton, UI.CreateList, UI.makeTab = makeWindow, makeButton, CreateList, makeTab
UI.fmtDate, UI.classColored, UI.ago = fmtDate, classColored, ago

-- Texto de estado de una victoria (incluye temporada anterior)
function UI.statusText(v)
  if v.oldSeason and v.status == "ok" then return T("|cff888888T. anterior|r") end
  return (STATUS_COLOR[v.status] or "") .. (ns.Rules.STATUS[v.status] or v.status) .. "|r"
end

---------------------------------------------------------------------------
-- Texto de la pestana Info (usa los valores de reglas vigentes)
---------------------------------------------------------------------------
function UI.infoText(res)
  local R, num = ns.Rules, ns.Rules.num
  local c = res.cfg or R.DEFAULTS
  local pct = function(v) return num(v * 100) .. " %" end
  local H = function(t) return "|cffffd100" .. t .. "|r" end
  local ex1 = num(c.world * math.min(c.max, 1 + c.step * 5))
  local ex2 = num(c.world * math.max(c.floor, 1 - c.step * 5))
  local ex3 = num(c.world * math.max(c.floor, 1 - c.rep))
  local L = {
    H(T("KODE PvP ") .. ns.VERSION) .. "  ·  " .. (res.season and res.season.name or ""),
    T("Registra tus combates PvP: tus estadísticas contra cualquier jugador, tu lista de matar a la vista y un ranking de duelos y mundo abierto con los demás jugadores que tienen el addon."),
    "",
    H(T("Requisitos")),
    T("· Solo instalarlo. Te sincronizas solo con los jugadores de tu facción que lo tengan (canal oculto y hermandad) y con tus amigos de Battle.net, también de la otra facción."),
    T("· Los reinos PvP y PvE son comunidades separadas: rankings, territorio, monedas, radar e historial personal van aparte. Solo ves y compites con los de tu tipo de reino. Se detecta solo (nombre del reino o al entrar en una zona en disputa) y se puede elegir en Opciones."),
    T("· Los datos viajan de jugador en jugador: no hace falta que todos estéis conectados a la vez ni ser amigos de todos."),
    T("· Tener el juego abierto: la información se sincroniza cuando coincidís conectados."),
    T("· Tener todos la misma versión. Si alguien tiene una más nueva, te saldrá un aviso para actualizar."),
    T("· Esta comunicación es invisible: no aparece nada en el chat."),
    "",
    H(T("Duelos")),
    T("· Se registran solos al terminar el duelo. Cuentan cuando el addon del perdedor también lo registra."),
    T("· No se pueden reclamar a mano ni tienen penalización por repetir rival."),
    "",
    H(T("Mundo abierto")),
    T("· Solo cuenta contra jugadores de la otra facción."),
    T("· Se confirma solo cuando el vencido registra su muerte y el vencedor demuestra que estaba allí: lo tenía de objetivo, recibió honor por él, o estaba en combate a menos de 50 m."),
    T("· Si participan varios, la victoria es compartida y los puntos se reparten a partes iguales. Para la facción cuenta como UNA muerte. En el ranking, la muerte (M) es para quien tenía la mejor prueba (objetivo, luego honor, luego cercanía) y los demás suman una asistencia (A)."),
    T("· Contra jugadores SIN el addon también cuenta") .. ((ns.cfg("unvPct") or 1) >= 1 and T(" igual (mismos puntos, victoria y monedas)") or (T(" el ") .. math.floor((ns.cfg("unvPct") or 1) * 100 + 0.5) .. T(" % de los puntos"))) ..
      ((ns.cfg("unvDay") or 0) > 0 and (T(", como mucho ") .. ns.cfg("unvDay") .. T(" al día")) or T(", sin máximo")) ..
      T(". Se detecta si lo tenías de objetivo, si te dio honor, si te estaba atacando y muere delante de ti, o si lo mata un compañero de tu grupo con el addon mientras tú también peleas (entonces cuenta para los dos)."),
    T("· Si te mata alguien SIN el addon, cuenta como derrota (D) tuya y sale en el Historial, pero no suma puntos a nadie ni a su facción."),
    T("· No cuenta en mazmorras, bandas ni campos de batalla."),
    "",
    H(T("Reclamaciones (solo mundo abierto)")),
    T("· Si el juego no lo detecta, usa \"Reclamar victoria\" en el menú."),
    T("· El vencido puede aceptarla o rechazarla con un motivo desde Reclamaciones (menú de la izquierda)."),
    T("· Si no responde en ") .. num(c.auto) .. T(" h desde que le llega, se acepta sola. Si la rechaza, queda en disputa hasta que la acepte o la resuelva el administrador."),
    "",
    H(T("Puntos")),
    T("· Base: ") .. num(c.world) .. T(" en mundo abierto y ") .. num(c.duel) .. T(" en duelo."),
    T("· Nivel: ") .. pct(c.step) .. T(" más por cada nivel que te saque el vencido y ") .. pct(c.step) .. T(" menos por cada nivel que tenga de menos. Multiplicador entre ×") .. num(c.floor) .. T(" y ×") .. num(c.max) .. T(". En grupo se usa el nivel del vencedor más alto."),
    T("· Repetir víctima en mundo abierto: ") .. pct(c.rep) .. T(" menos por cada vez que ya la hayas vencido en las últimas 24 h."),
    T("· Mínimo garantizado: base × ") .. num(c.floor) .. T(" (repartido si hay varios vencedores)."),
    T("· Ejemplos en mundo abierto: vencer a alguien 5 niveles por encima = ") .. ex1 .. T(" · 5 niveles por debajo = ") .. ex2 .. T(" · repetir víctima = ") .. ex3 .. ".",
    T("· En el Historial, la columna Cálculo resume cada puntuación; pasa el ratón por encima para ver el desglose."),
    "",
    H(T("Personal: tus combates contra cualquiera")),
    T("· El addon apunta tus asesinatos y muertes contra cualquier jugador enemigo, tenga o no el addon: rachas, venganzas, némesis y víctima favorita (pestaña Personal)."),
    T("· El juego no dice quién te mató: se deduce de los enemigos que te tenían de objetivo o que tenías cerca. En peleas de grupo se guardan todos."),
    T("· Estas estadísticas no cuentan en el ranking. Si lo permites (Opciones), los demás las ven como \"declaradas\"."),
    "",
    H(T("Lista de matar a la vista")),
    T("· Quien te mata entra en la lista (se puede desactivar). También puedes añadir a quien quieras con /kpvp kos o desde la pestaña Personal."),
    T("· Cuando aparece cerca (placas de nombre, objetivo o ratón) te avisa. Activa las placas enemigas (tecla V) para detectarlos a distancia."),
    "",
    H(T("Rangos, títulos y salón de la fama")),
    T("· Tu rango depende de tus puntos de mundo abierto de la temporada: Recluta, Explorador, Rastreador, Cazador I-III, Depredador, Verdugo, Señor de la guerra y Leyenda."),
    T("· Al terminar una temporada, los tres primeros de mundo abierto y de duelos entran en el salón de la fama, y el primero gana un título."),
    T("· Al pasar el ratón por un jugador con el addon verás su rango, sus puntos y sus estadísticas."),
    "",
    H(T("Mapa, radar y territorio")),
    (ns.cfg("posForce") == 1 and T("· Tu posición exacta se comparte siempre") or T("· Si lo permites, tu posición se comparte")) ..
      (ns.cfg("posAll") == 1 and T(" con todos los jugadores con el addon, también con el enemigo (salvo si llevas un escudo).") or T(" con los jugadores de tu facción que tienen el addon.")),
    (ns.cfg("posEnemyRank") ~= 0 and T("· La posición exacta de los enemigos está oculta: en el mapa solo ves a los enemigos con el addon de rango inferior al tuyo (sube de rango para ver a más). Su zona sí se ve. El Rastreo de la tienda muestra a cualquiera.") or T("· En el mapa ves la posición exacta de todos los enemigos con el addon.")),
    T("· Los enemigos que ve tu addon se avisan a tu facción. En el mapa: aliados en azul, enemigos con el addon en naranja y enemigos vistos por tu facción en rojo. Si es de tu lista, te avisa aunque lo haya visto otro."),
    T("· Territorio: se controlan puntos concretos del mapa (un círculo de ") .. ns.cfg("pointRadius") .. T(" m que se ve en el mapa y el minimapa; avisa al entrar y salir). Hay uno fijo en cada mapa en disputa y se pueden crear más (no en ciudades, solo en territorio en disputa). Cada punto pertenece a la facción con más influencia en los últimos ") .. ns.Rules.TERRITORY_DAYS .. T(" días: las victorias en mundo abierto dentro del círculo dan la mayor parte y estar dentro suma un poco. Con menos del ") .. math.floor(ns.Rules.CONTROL_SHARE * 100) .. T(" % está en disputa. Con más rango tu presencia y tus victorias pesan más (+") .. math.floor((ns.cfg("rankCtrl") or 0) * 100 + 0.5) .. T(" % por rango). La pestaña Territorio se actualiza en directo (clic en un punto para verlo en el mapa) y /kpvp punto te dice el estado de los puntos de tu mapa. Cada punto controlado da puntos a su facción por minuto, pero solo mientras haya enemigos conectados, y más cuantos más haya."),
    "",
    H(T("Monedas y tienda")),
    T("· Ganas monedas venciendo enemigos (más cuanto más nivel te saquen; los que no tienen el addon dan pocas), con las misiones diarias (5 al día), las de progreso (no caducan: al completar una llega la siguiente, más difícil y con más premio) y las especiales, pasando tiempo en puntos de control y cobrando recompensas por cabezas."),
    T("· En la tienda: Escudo (no apareces en el radar ni en las alertas de los enemigos), Rastreo (ves dónde está un enemigo con el addon; él recibe aviso), Recompensas por cabeza, Potenciador x2, Estandarte de zona, Punto de control propio y Títulos."),
    T("· Cuanto más alto es tu rango, más duran tu escudo y tu rastreo (+") .. math.floor((ns.cfg("rankPower") or 0.1) * 100 + 0.5) .. T(" % por rango). Tu escudo bloquea rastreos de tu rango o inferior; tu rastreo atraviesa escudos de rango inferior al tuyo."),
    T("· Recompensa por cabeza: quien vence al objetivo en mundo abierto cobra las monedas y quien la puso se lleva ") .. math.floor((ns.cfg("bountyShare") or 0.5) * 100 + 0.5) .. T(" % de los puntos de ese asesinato."),
    T("· Todo funciona solo dentro de KODE PvP: en el juego los demás te siguen viendo normal. Las monedas se conservan entre temporadas y nunca se compran con dinero ni con oro."),
    "",
    H(T("Anuncios en el chat")),
    T("· Desactivados por defecto. En Opciones eliges dónde (hermandad, oficiales, grupo, banda) y qué (victorias, rachas, venganzas, rangos...). Máximo 3 por minuto."),
    T("· Con el botón Compartir publicas tu resumen donde quieras o lo copias para Discord."),
    "",
    H(T("Facciones y temporadas")),
    T("· El marcador Alianza contra Horda suma solo los puntos de mundo abierto."),
    T("· El administrador puede empezar una temporada nueva: el ranking vuelve a cero y lo anterior queda en el Historial como \"T. anterior\"."),
    T("· El administrador también puede anular victorias, resolver disputas, ajustar puntos y cambiar estos valores. Todo queda reflejado en el Historial."),
    "",
    H(T("Comandos")),
    T("/kpvp - abrir o cerrar la ventana"),
    T("/kpvp info - esta información"),
    T("/kpvp personal - tus estadísticas y rivales"),
    T("/kpvp territorio - quién controla cada punto"),
    T("/kpvp tienda - abre la tienda (Misiones, Recompensas y Movimientos tienen su propio botón)"),
    T("/kpvp kos [nombre] - añadir a tu lista de matar a la vista (sin nombre: tu objetivo)"),
    T("/kpvp compartir - publicar o copiar tu resumen"),
    T("/kpvp fama - salón de la fama"),
    T("/kpvp opciones - sincronización, privacidad, alertas y anuncios"),
    T("/kpvp reclamar - reclamar una victoria en mundo abierto (si tienes a un enemigo de objetivo, se reclama sobre él directamente)"),
    T("/kpvp sync - forzar la sincronización con tus amigos"),
    T("/kpvp diag - informe técnico para copiar (Ctrl+A, Ctrl+C)"),
    T("/kpvp debug - mensajes técnicos en el chat"),
    T("/kpvp capa - invitar a grupo a los aliados que están en tu zona pero en otra capa, para coincidir con ellos"),
    T("/kpvp minimapa - mostrar u ocultar el botón del minimapa"),
    T("Botón del minimapa: clic para abrir o cerrar, arrastrar para moverlo."),
  }
  if ns.isAdmin() then L[#L + 1] = T("/kpvp admin - administración (dueño y administradores)") end
  return table.concat(L, T("\n"))
end

---------------------------------------------------------------------------
-- Ventana principal
---------------------------------------------------------------------------
local main, list, currentTab = nil, nil, "community"

local LAYOUTS = {
  global = {}, -- (0.17.5) ranking global (dos columnas)
  community = {},
  dash = {},
  ach = {}, -- columnas segun los logros configurados
  stats = {},
  enemies = { { T("Enemigo"), 160 }, { T("Nv"), 34 }, { T("Clase"), 90 }, { T("Ha matado a los tuyos"), 150 }, { T("Muerto por los tuyos"), 140 },
    { T("Última vez"), 90 }, { T("Zona"), 140 }, { "", 106 } },
  world = { { "#", 30 }, { T("Jugador"), 118 }, { T("Personaje"), 140 }, { T("Nv"), 34 }, { T("Rango"), 110 }, { T("Facción"), 70 }, { T("Puntos"), 66 },
    { "M", 38 }, { "A", 38 }, { "D", 38 }, { T("Ratio"), 50 }, { T("Zona"), 104 }, { T("Estado"), 94 } },
  duel = { { "#", 30 }, { T("Jugador"), 130 }, { T("Personaje"), 160 }, { T("Nv"), 34 }, { T("Facción"), 76 }, { T("Puntos"), 70 }, { "V", 46 }, { "D", 46 },
    { T("Ratio"), 56 }, { T("Zona"), 140 }, { T("Estado"), 140 } },
  history = { { T("Fecha"), 80 }, { T("Tipo"), 50 }, { T("Vencedor(es)"), 140 }, { T("Vencido"), 105 }, { T("Puntos"), 55 }, { T("Cálculo"), 175 }, { T("Estado"), 95 } },
  pending = { { T("Fecha"), 85 }, { T("Jugador"), 150 }, { T("Tipo"), 60 }, { T("Estado"), 180 }, { "", 175 } },
  info = {},
  players = { { T("Jugador"), 105 }, { T("Personaje"), 140 }, { T("Nv"), 30 }, { T("Rango"), 110 }, { T("Asesinatos/Muertes"), 125 }, { T("Zona"), 110 }, { T("Estado"), 80 } },
  territory = { { T("Punto de control"), 220 }, { T("Controla"), 110 }, { T("Alianza  ·  Horda"), 210 }, { T("Última hora"), 110 },
    { T("Dentro ahora"), 95 }, { T("Últ. actividad"), 100 }, { T("Victorias A / H"), 85 } },
  personal = { { T("Rival"), 150 }, { T("Nv"), 30 }, { T("Clase"), 85 }, { T("Le has matado"), 95 }, { T("Te ha matado"), 95 }, { T("Último"), 80 }, { "", 155 } },
}

local function refreshMain()
  if not main or not main:IsShown() then return end
  local res = ns.results
  if not res then return end
  local me = ns.me.tag
  local data = {}

  if currentTab == "world" or currentTab == "duel" then
    -- Todos los jugadores con el addon (de mi tipo de reino), tengan o no puntos
    local kind = currentTab
    local rows, seen = {}, {}
    local function add(tag)
      if seen[tag] then return end
      seen[tag] = true
      local s = res.standings[tag]
      local k = s and s[kind] or { points = 0, wins = 0, losses = 0 }
      rows[#rows + 1] = { tag = tag, s = s, k = k, p = ns.db.players[tag] or {} }
    end
    for _, s in ipairs(kind == "world" and res.rankWorld or res.rankDuel) do add(s.tag) end
    for tag, p in pairs(ns.db.players) do if ns.knownRT(p.rt) and ns.Community.isMember(tag) then add(tag) end end
    if me then add(me) end
    table.sort(rows, function(x, y)
      if x.k.points ~= y.k.points then return x.k.points > y.k.points end
      if x.k.wins ~= y.k.wins then return x.k.wins > y.k.wins end
      return x.tag < y.tag
    end)
    for i, r in ipairs(rows) do r.pos = i end
    -- (0.17.5) Alianza y Horda por separado, con medallas para los 3 primeros de cada una
    if main.rankPanel then
      local dual = { Alliance = {}, Horde = {} }
      local posF = { Alliance = 0, Horde = 0 }
      for _, r in ipairs(rows) do
        local fac = (r.s and r.s.fac) or r.p.fac
        if dual[fac] then
          posF[fac] = posF[fac] + 1
          local pos = posF[fac]
          local show = ns.db.settings.onlineOnly ~= true or r.tag == me or ns.Comm.isOnline(r.tag)
          if show then
            local k, p, s = r.k, r.p, r.s or {}
            local online = r.tag == me or ns.Comm.isOnline(r.tag)
            local char = s.char or p.char or ""
            local medal = (pos <= 3 and k.points > 0) and ns.Rules.medalIcon(pos, 14) or ""
            local name = classColored(char ~= "" and ns.fullName(char) or ns.short(r.tag), p.class)
            local st = online and ONLINE_DOT or ("|cff999999" .. agoShort(p.seen) .. "|r")
            local cols
            if kind == "world" then
              cols = { medal .. pos, name, ns.S(p.lvl), ns.Rules.rankOf(k.points), string.format("%.1f", k.points),
                k.wins .. "/" .. (k.assists or 0) .. "/" .. k.losses, st }
            else
              local ratio = k.losses > 0 and string.format("%.1f", k.wins / k.losses) or (k.wins > 0 and (k.wins .. "/0") or "-")
              cols = { medal .. pos, name, ns.S(p.lvl), string.format("%.1f", k.points), k.wins .. "/" .. k.losses, ratio, st }
            end
            local tag = r.tag
            table.insert(dual[fac], { cols = cols, selected = tag == me, onClick = function() ns.Dash.openPlayer(tag) end,
              tooltip = { ns.short(tag) .. (p.char and ("  ·  " .. ns.fullName(p.char)) or ""),
                (pos <= 3 and k.points > 0) and (T("Medalla de ") .. ns.Rules.MEDAL_NAME[pos] .. T(" de su facción") ..
                  ((ns.cfg("medalPct") or 0) > 0 and (T(": vencerle da un ") .. math.floor((ns.cfg("medalPct") or 0) * (4 - pos) / 3 + 0.5) .. T(" % más")) or "")) or nil,
                T("|cff999999Clic: ver su ficha completa|r") } })
          end
        end
      end
      main.rankDual = dual
    end
    if ns.db.settings.onlineOnly == true then -- filtro: solo conectados
      local f = {}
      for _, r in ipairs(rows) do if r.tag == me or ns.Comm.isOnline(r.tag) then f[#f + 1] = r end end
      rows = f
    end
    local ff = ns.db.settings.facFilter
    if ff == "Alliance" or ff == "Horde" then -- filtro: una faccion
      local f = {}
      for _, r in ipairs(rows) do if ((r.s and r.s.fac) or r.p.fac) == ff then f[#f + 1] = r end end
      rows = f
    end
    for i, r in ipairs(rows) do
      i = r.pos or i
      local k, p, s = r.k, r.p, r.s or {}
      local ratio = k.losses > 0 and string.format("%.1f", k.wins / k.losses) or (k.wins > 0 and (k.wins .. "/0") or "-")
      local online = r.tag == me or ns.Comm.isOnline(r.tag)
      local status = online and T("|cff40ff40Conectado|r") or (p.seen and ("|cff999999" .. ago(p.seen) .. "|r") or "|cff999999-|r")
      local ally = ns.Radar.allies[r.tag]
      if ally and ns.Radar.otherLayer(ally) then status = status .. T(" |cffff9933(otra capa)|r") end
      local char = s.char or p.char or ""
      local fac = s.fac or p.fac
      local cols
      local zone = (p.zone and p.zone ~= "") and ("|cffbbbbbb" .. ns.zoneName(p.zone) .. "|r") or ""
      if kind == "world" then
        cols = { i, playerLabel(r.tag), classColored(char ~= "" and ns.fullName(char) or "", p.class), ns.S(p.lvl), ns.Rules.rankOf(k.points), FACTION[fac] or "", string.format("%.1f", k.points),
          k.wins, k.assists or 0, k.losses, ratio, zone, status }
      else
        cols = { i, playerLabel(r.tag), classColored(char ~= "" and ns.fullName(char) or "", p.class), ns.S(p.lvl), FACTION[fac] or "", string.format("%.1f", k.points), k.wins, k.losses, ratio, zone, status }
      end
      -- Lo que antes estaba en la pestana Jugadores, en el tooltip
      local tip = { ns.short(r.tag) .. (p.char and ("  ·  " .. p.char) or "") }
      if p.lvl or p.zone then tip[#tip + 1] = T("Nivel ") .. ns.S(p.lvl) .. (p.zone and p.zone ~= "" and ("  ·  " .. ns.zoneName(p.zone)) or "") end
      if p.k then tip[#tip + 1] = T("Asesinatos/muertes declarados: ") .. p.k .. " / " .. (p.d or 0) .. T(" (mejor racha ") .. (p.b or 0) .. ")" end
      if p.ver then tip[#tip + 1] = T("Versión del addon: ") .. p.ver end
      for _, t in ipairs(ns.Rules.titlesOf(r.tag, res)) do tip[#tip + 1] = t end
      tip[#tip + 1] = T("|cff999999Clic: ver su ficha completa|r")
      local tag = r.tag
      data[#data + 1] = { cols = cols, selected = r.tag == me, tooltip = tip, onClick = function() ns.Dash.openPlayer(tag) end }
    end
  elseif currentTab == "enemies" then
    -- Enemigos: a quien han matado de los tuyos y cuantas veces los habeis matado
    local list2 = res.enemies or {}
    if ns.db.settings.onlineOnly == true then -- filtro: con addon y conectados, o vistos hace menos de 10 min
      local f = {}
      for _, e in ipairs(list2) do
        local key = ns.charKey(e.char)
        local sn = key and ns.Detect.recentPlayers[key]
        if (e.tag and ns.Comm.isOnline(e.tag)) or (sn and ns.now() - (sn.ts or 0) <= 600) then f[#f + 1] = e end
      end
      list2 = f
    end
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Enemigos que han matado a jugadores de tu facción o a los que habéis matado. ") ..
      T("Pasa el ratón para ver a quién; \"Matar a la vista\" te avisa cuando esté cerca.|r") } }
    if #list2 == 0 then data[#data + 1] = { wide = true, cols = { ns.db.settings.onlineOnly == true and T("Ningún enemigo conectado o visto en los últimos 10 minutos.") or T("Todavía no hay combates contra la otra facción.") } } end
    for _, e in ipairs(list2) do
      local key = ns.charKey(e.char)
      local seen = key and ns.Detect.recentPlayers[key]
      local opp = key and ns.Personal.data().opp[key]
      local pl = e.tag and ns.db.players[e.tag]
      local lvl = e.lvl or (seen and seen.lvl) or (opp and opp.lvl) or (pl and pl.lvl)
      local class = e.class or (seen and seen.class) or (opp and opp.class) or (pl and pl.class)
      local kos = key and ns.db.kos[key] ~= nil
      local victims, killers = {}, {}
      for v, n in pairs(e.victims) do victims[#victims + 1] = v .. (n > 1 and (T(" x") .. n) or "") end
      for v, n in pairs(e.killers) do killers[#killers + 1] = v .. (n > 1 and (T(" x") .. n) or "") end
      local name = kos and (ns.classIcon(class, 16) .. "|cffff4040" .. ns.fullName(e.char) .. "|r") or classColored(ns.fullName(e.char), class)
      local tip = { e.char .. (e.tag and ("  (" .. ns.short(e.tag) .. T(", con KODE PvP)")) or "") }
      if #victims > 0 then tip[#tip + 1] = T("|cffff6060Ha matado a:|r ") .. table.concat(victims, ", ") .. (e.probable and T(" (alguna, probable: estaba cerca)") or "") end
      if #killers > 0 then tip[#tip + 1] = T("|cff40ff40Le han matado:|r ") .. table.concat(killers, ", ") end
      if e.tag then tip[#tip + 1] = T("|cff999999Clic: ver su ficha completa|r") end
      local etag, echar = e.tag, e.char
      data[#data + 1] = {
        cols = { name, ns.S(lvl), classColored(className(class), class, true), e.kills > 0 and ("|cffff6060" .. e.kills .. "|r") or "0",
          e.deaths > 0 and ("|cff40ff40" .. e.deaths .. "|r") or "0", e.last > 0 and ago(e.last) or "-", e.zone and ns.zoneName(e.zone) or "" },
        tooltip = tip,
        onClick = etag and function() ns.Dash.openPlayer(etag) end or nil,
        buttons = { false, key and (kos and { T("Quitar"), function() ns.Personal.kosRemove(key) end }
          or { T("Matar a la vista"), function() ns.Personal.kosAdd(echar) end }) or false },
      }
    end
  elseif currentTab == "history" then
    for i = #res.victories, math.max(1, #res.victories - 299), -1 do
      local v = res.victories[i]
      local names = {}
      for _, w in ipairs(v.winners) do names[#names + 1] = ns.short(w.tag) end
      -- Puntos y calculo: los mios si soy vencedor; si no, los del primero
      local focus = v.winners[1].tag
      for _, w in ipairs(v.winners) do if w.tag == me then focus = me end end
      local ptsText, formula = "", ""
      if v.points[focus] then
        ptsText = ns.Rules.num(v.points[focus]) .. (#v.winners > 1 and T(" c/u") or "")
        formula = v.formula and v.formula[focus] or ""
      end
      local tip = {
        (KIND[v.kind] or v.kind) .. " - " .. fmtDate(v.ts) .. "  " .. (STATUS_COLOR[v.status] or "") .. (ns.Rules.STATUS[v.status] or v.status) .. "|r",
        T("Zona: ") .. (v.zone and ns.zoneName(v.zone) or "?"),
        T("Vencido: ") .. (v.victim.char or "?") .. T(" (nivel ") .. ns.S(v.victim.lvl) .. ")",
      }
      for _, w in ipairs(v.winners) do
        local role = (#v.winners > 1 and v.killer) and (w.tag == v.killer and T(" · muerte") or T(" · asistencia")) or ""
        tip[#tip + 1] = T("Vencedor: ") .. (w.char or ns.short(w.tag)) .. T(" (nivel ") .. ns.S(w.lvl) .. ")" .. role
      end
      tip[#tip + 1] = v.note or ""
      if v.detail then
        for _, w in ipairs(v.winners) do
          local lines = v.detail[w.tag]
          if lines then
            tip[#tip + 1] = " "
            tip[#tip + 1] = T("|cffffd100Puntos de ") .. ns.short(w.tag) .. T(":|r")
            for _, l in ipairs(lines) do tip[#tip + 1] = "  " .. l end
          end
        end
      elseif v.status ~= "ok" then
        tip[#tip + 1] = " "
        tip[#tip + 1] = T("Sin puntos hasta que se confirme.")
      end
      if v.oldSeason then tip[#tip + 1] = T("|cff888888De una temporada anterior: no cuenta en el ranking actual.|r") end
      data[#data + 1] = {
        ts = v.ts,
        cols = { fmtDate(v.ts), KIND[v.kind] or v.kind, table.concat(names, ", "), ns.short(v.victim.tag),
          ptsText, "|cffaaaaaa" .. formula .. "|r", UI.statusText(v) },
        tooltip = tip,
      }
    end
    -- Asesinatos de enemigos sin el addon (puntos reducidos)
    local HOW = { target = T("objetivo"), honor = T("honor"), group = T("en grupo"), near = T("en combate cerca") }
    for _, k in ipairs(res.unvKills or {}) do
      data[#data + 1] = {
        ts = k.ts,
        cols = { fmtDate(k.ts), T("Sin addon"), ns.short(k.tag), ns.fullName(k.vchar), k.pts > 0 and ns.Rules.num(k.pts) or "0",
          "|cffaaaaaa" .. ((ns.cfg("unvPct") or 1) >= 1 and T("como con addon") or (math.floor((ns.cfg("unvPct") or 1) * 100 + 0.5) .. T(" % de la base"))) ..
            ((k.rep or 1) > 1 and (" · " .. k.rep .. T("ª en 24 h")) or "") .. "|r",
          k.pts > 0 and (k.role == "assist" and T("|cff80c0ffAsistencia|r") or T("|cff40ff40Muerte|r")) or T("|cff888888Tope del día|r") },
        tooltip = { T("Asesinato de un jugador sin KODE PvP"), T("Vencido: ") .. ns.S(k.vchar) .. T(" (nivel ") .. ns.S(k.vlvl) .. ")",
          T("Detectado: ") .. (HOW[k.how] or ns.S(k.how)),
          (k.n or 1) > 1 and (T("En grupo (") .. k.n .. T("): puntos repartidos. La muerte es para quien tenía la mejor prueba; el resto, asistencia.")) or "",
          T("Cuenta como una victoria de mundo abierto: base x nivel, -10 % por repetir víctima en 24 h.") },
      }
    end
    -- Muertes a manos de enemigos sin el addon: se ven, pero no suman a nadie
    for _, d in ipairs(res.unvDeaths or {}) do
      local killers = (d.enemies and d.enemies ~= "") and d.enemies:gsub(" ", ", ") or "?"
      data[#data + 1] = {
        ts = d.ts,
        cols = { fmtDate(d.ts), T("Muerte"), "|cffaaaaaa" .. killers .. "|r", ns.short(d.tag), "-", T("|cffaaaaaano suma|r"), T("|cff888888Sin addon|r") },
        tooltip = { T("Muerte en mundo abierto"), T("Murió: ") .. ns.S(d.char) .. T(" (nivel ") .. ns.S(d.lvl) .. ")",
          T("Zona: ") .. ns.zoneName(d.zone), T("Enemigos cerca: ") .. killers,
          T("Ningún jugador con KODE PvP la registró (enemigo sin el addon): cuenta como derrota tuya, pero no da puntos a nadie ni suma a su facción.") },
      }
    end
    -- Ajustes del administrador
    for _, a in ipairs(res.adjustments or {}) do
      local st = a.void and T("|cff888888Anulado|r") or (a.oldSeason and T("|cff888888T. anterior|r") or T("|cff40ff40Aplicado|r"))
      data[#data + 1] = {
        ts = a.ts,
        cols = { fmtDate(a.ts), T("Ajuste"), ns.short(a.tag), "", (a.pts > 0 and "+" or "") .. ns.Rules.num(a.pts),
          "|cffaaaaaa" .. (a.kind == "duel" and T("duelos") or T("mundo")) .. "|r", st },
        tooltip = { T("Ajuste del administrador"), (a.kind == "duel" and T("Ranking de duelos") or T("Ranking de mundo abierto")),
          T("Motivo: ") .. (a.note or "-") },
      }
    end
    table.sort(data, function(x, y) return x.ts > y.ts end)
  elseif currentTab == "pending" then
    data[#data + 1] = { cols = { T("|cffffd100Dicen que te han vencido|r") }, section = true }
    if #res.toAnswer == 0 then data[#data + 1] = { cols = { "", T("Nada pendiente") } } end
    for _, c in ipairs(res.toAnswer) do
      local m = c.claim
      local status = c.status == "disputed" and T("|cffff6060Rechazada por ti|r") or (c.victory and c.victory.note or "")
      data[#data + 1] = {
        cols = { fmtDate(m.ts), ns.short(c.claimer) .. " (" .. ns.fullName(m.char) .. ")", KIND[m.how] or "", status },
        buttons = {
          { T("Aceptar"), function() UI.vote(m.id, "A") end },
          { T("Rechazar"), function() UI.askReject(m.id, ns.short(c.claimer)) end },
        },
      }
    end
    data[#data + 1] = { cols = { T("|cffffd100Tus reclamaciones|r") }, section = true }
    if #res.myClaims == 0 then data[#data + 1] = { cols = { "", T("Ninguna") } } end
    for _, c in ipairs(res.myClaims) do
      local m = c.claim
      local st
      if c.status == "covered" then st = T("|cff40ff40Detectada automáticamente|r")
      elseif c.status == "invalid" then st = "|cff999999" .. (c.reason or T("No válida")) .. "|r"
      else st = (STATUS_COLOR[c.status] or "") .. (c.victory and c.victory.note or "") .. "|r" end
      data[#data + 1] = { cols = { fmtDate(m.ts), T("Contra ") .. ns.short(c.victim), KIND[m.how] or "", st } }
    end
  elseif currentTab == "players" then
    local seen = {}
    local rows = {}
    for tag, p in pairs(ns.db.players) do
      if ns.knownRT(p.rt) and ns.Community.isMember(tag) then -- solo jugadores de mi tipo de reino y comunidad
        seen[tag] = true
        rows[#rows + 1] = { tag = tag, p = p }
      end
    end
    for _, s in ipairs(res.ranking) do
      if not seen[s.tag] then rows[#rows + 1] = { tag = s.tag, p = { char = s.char, fac = s.fac } } end
    end
    table.sort(rows, function(a, b) return (a.p.seen or 0) > (b.p.seen or 0) end)
    for _, r in ipairs(rows) do
      local p = r.p
      local online = r.tag == me or ns.Comm.isOnline(r.tag)
      local st = res.standings[r.tag]
      local rank = ns.Rules.rankOf(st and st.world.points or 0)
      local kd = p.k and (p.k .. " / " .. (p.d or 0)) or "|cff999999-|r"
      local tip = { ns.short(r.tag) }
      if p.k then tip[#tip + 1] = T("Estadísticas declaradas por el jugador (no verificadas). Mejor racha: ") .. (p.b or 0) end
      if p.ver then tip[#tip + 1] = T("Versión del addon: ") .. p.ver end
      for _, t in ipairs(ns.Rules.titlesOf(r.tag, res)) do tip[#tip + 1] = t end
      data[#data + 1] = {
        cols = { playerLabel(r.tag), classColored(p.char and ns.fullName(p.char) or "?", p.class), ns.S(p.lvl), rank, kd,
          ns.zoneName(p.zone or "") .. ((ns.Radar.allies[r.tag] and ns.Radar.otherLayer(ns.Radar.allies[r.tag])) and T(" |cffff9933(otra capa)|r") or ""), online and T("|cff40ff40Conectado|r") or ("|cff999999" .. ago(p.seen) .. "|r") },
        selected = r.tag == me,
        tooltip = tip,
      }
    end
  elseif currentTab == "ach" then
    local defs = res.achDefs or {}
    local lay = { { T("Jugador"), 190 } }
    for _, d in ipairs(defs) do lay[#lay + 1] = { d.name, 118 } end
    lay[#lay + 1] = { T("Total"), 60 }
    LAYOUTS.ach = lay
    local rows2, seen2 = {}, {}
    local function addP(tag)
      if seen2[tag] then return end
      local p = ns.db.players[tag]
      if tag ~= me and not (p and ns.knownRT(p.rt)) then return end
      seen2[tag] = true
      if ns.db.settings.onlineOnly == true and tag ~= me and not ns.Comm.isOnline(tag) then return end
      local ff = ns.db.settings.facFilter
      if (ff == "Alliance" or ff == "Horde") and (p and p.fac) ~= ff then return end
      local a = res.ach and res.ach[tag] or {}
      local total, cells, tip = 0, {}, { ns.short(tag) }
      for _, d in ipairs(defs) do
        local v = a[d.id] or 0
        local lvl, nextG, prev = ns.Rules.achLevel(d, v)
        total = total + lvl
        local frac = nextG and (v - prev) / math.max(1, nextG - prev) or 1
        cells[#cells + 1] = UI.achCell(lvl, #d.tiers, frac, v, nextG)
        tip[#tip + 1] = string.format(T("%s: nivel %d/%d · %s%s"), d.name, lvl, #d.tiers, string.format(d.text, nextG or d.tiers[#d.tiers]),
          nextG and (" (" .. v .. "/" .. nextG .. ")") or T(" · ¡completado!"))
      end
      tip[#tip + 1] = T("|cff999999Clic: ver su ficha|r")
      local cols = { classColored(p and p.char and ns.fullName(p.char) or ns.short(tag), p and p.class) .. T(" |cff999999") .. ns.short(tag) .. "|r" }
      for _, c in ipairs(cells) do cols[#cols + 1] = c end
      cols[#cols + 1] = "|cffffd100" .. total .. "|r"
      rows2[#rows2 + 1] = { total = total, tag = tag, data = { cols = cols, tooltip = tip, selected = tag == me,
        onClick = function() ns.Dash.openPlayer(tag) end } }
    end
    addP(me)
    for tag in pairs(res.ach or {}) do addP(tag) end
    for tag in pairs(ns.db.players) do addP(tag) end
    table.sort(rows2, function(x, y) if x.total ~= y.total then return x.total > y.total end return x.tag < y.tag end)
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Logros de cada jugador.|r  |cffaaaaaaPasa el ratón para ver el detalle; clic para abrir su ficha. El administrador puede cambiar las metas.|r") } }
    for _, r in ipairs(rows2) do data[#data + 1] = r.data end
    if #rows2 == 0 then data[#data + 1] = { wide = true, cols = { T("Nadie con estos filtros.") } } end
  elseif currentTab == "territory" then
    local list2 = {}
    for _, t in pairs(res.territory or {}) do if t.kind == "point" then list2[#list2 + 1] = t end end
    local myMap = ns.Radar.mapPos()
    table.sort(list2, function(a, b)
      local ca, cb = res.cpoints[a.key:sub(3)], res.cpoints[b.key:sub(3)]
      local ma, mb = ca and ca.map == myMap, cb and cb.map == myMap
      if ma ~= mb then return ma end
      local la, lb = a.lastTs or 0, b.lastTs or 0
      if la ~= lb then return la > lb end
      return a.name < b.name
    end)
    local cnt = { Alliance = 0, Horde = 0, Disputada = 0, Neutral = 0 }
    for _, t in ipairs(list2) do cnt[t.owner] = (cnt[t.owner] or 0) + 1 end
    data[#data + 1] = { wide = true, section = true, cols = { string.format(T("%s|cff4a8cffAlianza %d|r     %s|cffff4a4aHorda %d|r     %s|cffffd100En disputa %d|r     |cff999999Neutrales %d|r") ..
      T("     |cffaaaaaa(en directo · últimos %d días · arriba los de tu mapa)|r"),
      ns.facIcon("Alliance", 16), cnt.Alliance, ns.facIcon("Horde", 16), cnt.Horde, ns.facIcon("Disputada", 16), cnt.Disputada, cnt.Neutral,
      ns.Rules.TERRITORY_DAYS) } }
    if #list2 == 0 then data[#data + 1] = { wide = true, cols = { T("Todavía no hay puntos de control.") } } end
    local COL = { Alliance = "|cff4a8cff", Horde = "|cffff4a4a", Disputada = "|cffffd100", Neutral = "|cff999999" }
    for _, t in ipairs(list2) do
      local cp = res.cpoints[t.key:sub(3)]
      local a, h = t.inf.Alliance, t.inf.Horde
      local total = a + h
      local barTxt
      local need = ns.Rules.CONTROL_MIN or 10
      if total <= 0 then
        barTxt = ns.texBar({ { 1, 90, 90, 90 } }, 140, 12) .. T("  |cff999999-|r")
      elseif total < need then
        -- (0.17.3) sin el minimo de influencia nadie lo controla: la barra muestra
        -- lo que falta para el minimo, no el reparto (antes salia 100 % con 1 punto)
        barTxt = ns.texBar({ { a / need, 74, 140, 255 }, { h / need, 255, 74, 74 }, { 1 - total / need, 90, 90, 90 } }, 140, 12) ..
          string.format(T("  |cff999999%s / %d|r"), ns.Rules.num(ns.round(total, 1)), need)
      else
        barTxt = ns.texBar({ { a / total, 74, 140, 255 }, { h / total, 255, 74, 74 } }, 140, 12) ..
          string.format(T("  %d%%"), math.floor(a / total * 100 + 0.5))
      end
      local rec = t.recent or { Alliance = 0, Horde = 0 }
      local trend = (rec.Alliance > 0 or rec.Horde > 0) and string.format("|cff4a8cff+%s|r / |cffff4a4a+%s|r",
        ns.Rules.num(ns.round(rec.Alliance, 1)), ns.Rules.num(ns.round(rec.Horde, 1))) or "|cff999999-|r"
      local inside = ns.Radar.insideCount(cp)
      local inTxt = (inside.Alliance + inside.Horde > 0) and string.format("|cff4a8cff%d|r / |cffff4a4a%d|r", inside.Alliance, inside.Horde) or "|cff999999-|r"
      local last = t.lastTs and ((COL[t.lastFac] or "") .. ago(t.lastTs) .. "|r") or "|cff999999-|r"
      local here = cp and cp.map == myMap
      data[#data + 1] = {
        onClick = cp and function() UI.openPointMap(cp) end or nil,
        selected = here and ns.Radar.insidePts[t.key:sub(3)] ~= nil,
        cols = { ns.facIcon(t.owner, 18) .. (here and "|cffffffff" or "") .. t.name .. (here and "|r" or ""),
          (COL[t.owner] or "") .. t.ownerText:gsub("%s*%(.*%)$", "") .. "|r", barTxt, trend, inTxt, last, t.wins.Alliance .. " / " .. t.wins.Horde },
        tooltip = { t.name, (t.zone and (T("Zona: ") .. ns.zoneName(t.zone) .. " · ") or "") .. T("Influencia por victorias y presencia de los últimos ") .. ns.Rules.TERRITORY_DAYS .. T(" días."),
          string.format(T("Influencia: Alianza %s · Horda %s"), ns.Rules.num(ns.round(a, 1)), ns.Rules.num(ns.round(h, 1))),
          total < need and string.format(T("|cffffd100Sin control: hacen falta %d de influencia entre las dos facciones (hay %s).|r"), need, ns.Rules.num(ns.round(total, 1)))
            or (T("Controla: ") .. t.ownerText),
          string.format(T("Minutos de presencia: Alianza %d · Horda %d"), t.presence.Alliance, t.presence.Horde),
          T("Hace falta un ") .. math.floor(ns.Rules.CONTROL_SHARE * 100) .. T(" % de la influencia para controlarlo."),
          T("Con más rango tu presencia y tus victorias pesan más (+") .. math.floor((ns.cfg("rankCtrl") or 0) * 100 + 0.5) .. T(" % por rango)."),
          T("|cff999999Clic: abrir el mapa y marcar el punto|r") },
      }
    end
  elseif currentTab == "personal" then
    local P = ns.Personal
    local sm = P.summary()
    local ratio = sm.deaths > 0 and string.format("%.1f", sm.kills / sm.deaths) or (sm.kills > 0 and (sm.kills .. "/0") or "-")
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Tus combates contra cualquier jugador (tenga o no el addon)|r") } }
    data[#data + 1] = { wide = true, cols = { string.format(T("Asesinatos: |cff40ff40%d|r   Muertes: |cffff6060%d|r   Ratio: %s   Racha: %d (mejor %d)   Venganzas: %d"),
      sm.kills, sm.deaths, ratio, sm.streak, sm.best, sm.revenges) } }
    data[#data + 1] = { wide = true, cols = { string.format(T("Némesis: %s   ·   Víctima favorita: %s"),
      sm.nemesis and (sm.nemesis.char .. T(" (te ha matado ") .. sm.nemesis.deaths .. ")") or "-",
      sm.favorite and (sm.favorite.char .. " (" .. sm.favorite.kills .. ")") or "-") } }
    data[#data + 1] = { wide = true, cols = { P.sessionText() } }
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Rivales|r  |cffaaaaaa(rojo = en tu lista de matar a la vista)|r") } }
    local opps = {}
    local pdata = ns.Personal.data()
    for key, o in pairs(pdata.opp) do opps[#opps + 1] = { key = key, o = o } end
    for key, k in pairs(ns.db.kos) do
      if not pdata.opp[key] then opps[#opps + 1] = { key = key, o = { char = k.char, kills = 0, deaths = 0, last = k.added } } end
    end
    table.sort(opps, function(a, b) return (a.o.last or 0) > (b.o.last or 0) end)
    if #opps == 0 then data[#data + 1] = { wide = true, cols = { T("Todavía no hay combates registrados.") } } end
    for i = 1, math.min(#opps, 300) do
      local key, o = opps[i].key, opps[i].o
      local kos = ns.db.kos[key] ~= nil
      local name = kos and (ns.classIcon(o.class, 16) .. "|cffff4040" .. ns.fullName(o.char) .. "|r") or classColored(ns.fullName(o.char), o.class)
      data[#data + 1] = {
        cols = { name, ns.S(o.lvl), classColored(className(o.class), o.class, true), o.kills, o.deaths, ago(o.last) },
        buttons = { false, kos and { T("Quitar"), function() P.kosRemove(key) end }
          or { T("Matar a la vista"), function() P.kosAdd(o.char) end } },
      }
    end
  end

  if main.dash then main.dash:SetShown(currentTab == "dash") end
  if main.stats then main.stats:SetShown(currentTab == "stats") end
  if main.terrPanel then main.terrPanel:SetShown(currentTab == "territory") end
  local dualTab = main.rankPanel and (currentTab == "world" or currentTab == "duel" or currentTab == "global")
  if main.rankPanel then main.rankPanel:SetShown(dualTab and true or false) end
  if main.achPanel then main.achPanel:SetShown(currentTab == "ach") end
  if main.commPanel then main.commPanel:SetShown(currentTab == "community") end
  if dualTab then
    list.header:Hide()
    list.sf:Hide()
    main.info:Hide()
    if currentTab == "global" then UI.buildGlobalRows(res) end
    local L = currentTab == "global"
      and { { "#", 40 }, { T("Jugador"), 140 }, { T("Nv"), 26 }, { T("Servidor"), 86 }, { T("Puntos"), 48 }, { T("M/A/D"), 54 }, { "", 46 } }
      or currentTab == "world"
      and { { "#", 40 }, { T("Jugador"), 150 }, { T("Nv"), 26 }, { T("Rango"), 82 }, { T("Puntos"), 48 }, { T("M/A/D"), 54 }, { "", 46 } }
      or { { "#", 40 }, { T("Jugador"), 160 }, { T("Nv"), 26 }, { T("Puntos"), 50 }, { T("V/D"), 48 }, { T("Ratio"), 42 }, { "", 56 } }
    for _, fac in ipairs({ "Alliance", "Horde" }) do
      local rowsF = main.rankDual and main.rankDual[fac] or {}
      if #rowsF == 0 then rowsF = { { cols = { "", currentTab == "global" and T("|cff999999Aún no ha llegado nadie|r") or T("|cff999999Nadie todavía|r") } } } end
      main.rankPanel[fac]:SetData(L, rowsF)
    end
    -- (pruebas) las dos columnas juntas
    local all = {}
    for _, fac in ipairs({ "Alliance", "Horde" }) do for _, r in ipairs(main.rankDual and main.rankDual[fac] or {}) do all[#all + 1] = r end end
    UI._lastRows, UI._rankDual = all, main.rankDual
  elseif currentTab == "dash" or currentTab == "stats" or currentTab == "ach" or currentTab == "community" or (currentTab == "territory" and main.terrPanel) then
    list.header:Hide()
    list.sf:Hide()
    main.info:Hide()
    if currentTab == "dash" then ns.Dash.refresh(res) elseif currentTab == "stats" then ns.Dash.refreshStats(res)
    elseif currentTab == "territory" then ns.Dash.refreshTerritory(res)
    elseif currentTab == "community" then UI.refreshCommunity(res) else UI.refreshAch(res) end
  elseif currentTab == "info" then
    list.header:Hide()
    list.sf:Hide()
    main.info:Show()
    main.infoText:SetText(UI.infoText(res))
    local h = main.infoText.GetStringHeight and main.infoText:GetStringHeight() or 0
    main.infoChild:SetHeight(math.max(10, (tonumber(h) or 0) + 10))
  else
    main.info:Hide()
    list.header:Show()
    list.sf:Show()
    list:SetData(LAYOUTS[currentTab], data)
    UI._lastRows = data -- (pruebas)
  end

  -- Filtro Todos / Conectados (solo en las listas de jugadores)
  if main.fAll then
    local showF = currentTab == "world" or currentTab == "duel" or currentTab == "enemies"
    main.fAll:SetShown(showF); main.fOn:SetShown(showF)
    ns.Theme.select(main.fAll, ns.db.settings.onlineOnly ~= true)
    ns.Theme.select(main.fOn, ns.db.settings.onlineOnly == true)
    local showFac = (currentTab == "world" or currentTab == "duel") and not main.rankPanel -- (0.17.5) ya van separadas
    local ff = ns.db.settings.facFilter
    for _, k in ipairs({ "both", "Alliance", "Horde" }) do
      main.fFac[k]:SetShown(showFac)
      ns.Theme.select(main.fFac[k], (k == "both" and ff ~= "Alliance" and ff ~= "Horde") or ff == k)
    end
  end
  -- Menu lateral, titulo de la seccion y vistas
  UI.updateMenu(res)
  if UI.activeView then UI.hideTabContent() else main.toolbar:Show() end
  local a, h = res.factions.Alliance or { points = 0 }, res.factions.Horde or { points = 0 }
  if currentTab == "world" then
    main.factions:SetText(string.format(T("Facciones:  %s %.0f  -  %.0f %s"), FACTION.Alliance, a.points, h.points, FACTION.Horde))
  else
    main.factions:SetText("")
  end
  local mine = res.standings[me]
  main.title:SetText(T("KODE PvP  ·  ") .. (res.season and res.season.name or ""))
  if ns.newestVersion or res.rulesOutdated then
    main.warn:SetText(T("|cffff4040Hay una versión más nueva de KODE PvP") .. (ns.newestVersion and (" (" .. ns.newestVersion .. ")") or "") .. T(". Actualiza para ver los puntos correctos.|r"))
  else
    main.warn:SetText("")
  end
  main.status:SetText(string.format(T("Tus puntos: mundo |cffffd100%.1f|r · duelos |cffffd100%.1f|r   ·   ") .. ns.coin() .. T(" |cffffd100%d|r   ·   Conectados con el addon: %d   ·   Registros: %d"),
    mine and mine.world.points or 0, mine and mine.duel.points or 0, ns.Economy and ns.Economy.balance() or 0,
    ns.Comm.activeCount(), ns.Ledger.count()))
end
UI.refresh = refreshMain

-- Celda de un logro: nivel con color de medalla, barra y progreso
local MEDAL = { "|cffcd7f32", "|cffc0c0c0", "|cffffd700", "|cffa335ee", "|cffff8000", "|cffe6cc80" }
function UI.achCell(lvl, max, frac, v, nextG)
  local col = lvl > 0 and (MEDAL[math.min(lvl, #MEDAL)]) or "|cff777777"
  local bar = ns.texBar({ { frac, 255, 200, 40 }, { 1 - frac, 70, 70, 70 } }, 36, 8)
  return col .. T("Nv ") .. lvl .. "|r " .. bar .. T(" |cffbbbbbb") .. (nextG and (v .. "/" .. nextG) or T("máx")) .. "|r"
end

---------------------------------------------------------------------------
-- Pestana Logros: los tuyos, un logro por recuadro, con icono grande y titulo
---------------------------------------------------------------------------
local W8 = "Interface\\Buttons\\WHITE8X8"
local MEDAL_RGB = { { 0.80, 0.50, 0.20 }, { 0.75, 0.75, 0.75 }, { 1, 0.84, 0 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 }, { 0.9, 0.8, 0.5 } }
local achPanel
local function achIcon(d)
  if d.icon == "BANNER" then return ns.FAC_ICON[ns.me.fac] or ns.FAC_ICON.Alliance end
  if d.icon == "COIN" then return ns.COIN_TEX end
  return d.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function UI.equipTitle(title)
  local ok, msg = ns.Economy.buy("atitle", nil, title or "")
  if ok then ns.out(title and title ~= "" and (T("Te pones el título |cffffd100") .. title .. "|r.") or T("Te quitas el título."))
  else ns.out("|cffff4040" .. (msg or T("No se ha podido.")) .. "|r") end
end

function UI.buildAch(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(930, 392)
  achPanel = p
  p.cur = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.cur:SetPoint("TOPLEFT", 4, -4)
  p.clear = makeButton(p, T("Quitar título"), 110)
  p.clear:SetPoint("LEFT", p.cur, "RIGHT", 12, 0)
  p.clear:SetScript("OnClick", function() UI.equipTitle("") end)
  p.hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.hint:SetPoint("TOPRIGHT", -4, -6)
  p.hint:SetText(T("Pasa el ratón por un logro para ver todos sus niveles y títulos. Los de los demás, en su ficha."))
  p.cells = {}
  return p
end

local function achCellFrame(i)
  local p = achPanel
  local c = p.cells[i]
  if c then return c end
  local CW, CH = 460, 58
  c = CreateFrame("Frame", nil, p)
  c:SetSize(CW, CH)
  local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
  c:SetPoint("TOPLEFT", col * (CW + 10), -30 - row * (CH + 2))
  c.bg = c:CreateTexture(nil, "BACKGROUND"); c.bg:SetAllPoints()
  c.ring = c:CreateTexture(nil, "ARTWORK", nil, 0); c.ring:SetSize(48, 48); c.ring:SetPoint("LEFT", 5, 0)
  c.icon = c:CreateTexture(nil, "ARTWORK", nil, 1); c.icon:SetSize(44, 44); c.icon:SetPoint("CENTER", c.ring, "CENTER")
  c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal"); c.name:SetPoint("TOPLEFT", 60, -5)
  c.lvl = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.lvl:SetPoint("LEFT", c.name, "RIGHT", 8, 0)
  c.title = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.title:SetPoint("TOPLEFT", 60, -22)
  c.title:SetWidth(280); c.title:SetJustifyH("LEFT"); if c.title.SetWordWrap then c.title:SetWordWrap(false) end
  c.barBg = c:CreateTexture(nil, "ARTWORK"); c.barBg:SetTexture(W8); c.barBg:SetSize(150, 8); c.barBg:SetPoint("TOPLEFT", 60, -42)
  c.bar = c:CreateTexture(nil, "ARTWORK", nil, 1); c.bar:SetTexture(W8); c.bar:SetHeight(8); c.bar:SetPoint("LEFT", c.barBg, "LEFT")
  c.prog = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); c.prog:SetPoint("LEFT", c.barBg, "RIGHT", 8, 0)
  c.prog:SetWidth(220); c.prog:SetJustifyH("LEFT"); if c.prog.SetWordWrap then c.prog:SetWordWrap(false) end
  c.use = makeButton(c, T("Usar título"), 100, 22)
  c.use:SetPoint("TOPRIGHT", -6, -6)
  c:EnableMouse(true)
  c:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for li, line in ipairs(self.tip) do if li == 1 then GameTooltip:SetText(line) else GameTooltip:AddLine(line, 1, 1, 1, true) end end
    GameTooltip:Show()
  end)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p.cells[i] = c
  return c
end

function UI.refreshAch(res)
  if not achPanel then return end
  local me = ns.me.tag
  local th = ns.Theme.current()
  local bg = th.btn.bg
  local curTitle = ns.Economy.titleOf(me)
  achPanel.cur:SetText(T("Tu título: ") .. (curTitle and ("|cffffd100" .. curTitle .. "|r") or T("|cff999999ninguno|r")))
  achPanel.clear:SetEnabled(curTitle ~= nil)
  local a = res.ach and res.ach[me] or {}
  local defs = res.achDefs or {}
  for i, d in ipairs(defs) do
    local c = achCellFrame(i)
    local v = a[d.id] or 0
    local lvl, nextG, prev = ns.Rules.achLevel(d, v)
    local frac = nextG and (v - prev) / math.max(1, nextG - prev) or 1
    local mc = lvl > 0 and MEDAL_RGB[math.min(lvl, #MEDAL_RGB)] or { 0.35, 0.35, 0.35 }
    c.bg:SetColorTexture(bg[1], bg[2], bg[3], 0.5)
    c.ring:SetColorTexture(mc[1], mc[2], mc[3], 1)
    c.icon:SetTexture(achIcon(d))
    c.icon:SetDesaturated(lvl == 0)
    c.name:SetText(d.name)
    c.lvl:SetText(string.format(T("|cff%02x%02x%02xNivel %d|r / %d"), mc[1] * 255, mc[2] * 255, mc[3] * 255, lvl, #d.tiers))
    local best
    for t = lvl, 1, -1 do if d.titles and d.titles[t] and d.titles[t] ~= "" then best = d.titles[t]; break end end
    c.title:SetText(best and (T("Título: |cffffd100") .. best .. "|r") or T("|cff999999Sin título todavía|r"))
    c.barBg:SetVertexColor(0.15, 0.15, 0.15, 1)
    c.bar:SetVertexColor(1, 0.78, 0.15, 1)
    c.bar:SetWidth(math.max(1, 150 * math.max(0, math.min(1, frac))))
    c.prog:SetText(nextG and string.format("%d / %d  ·  %s", v, nextG, string.format(d.text, nextG)) or (T("|cff40ff40¡Completado!|r  ") .. v))
    c.use:SetText(best and best == curTitle and T("En uso") or T("Usar título"))
    c.use:SetEnabled(best ~= nil and best ~= curTitle)
    c.use:SetScript("OnClick", function() if best then UI.equipTitle(best) end end)
    local tip = { d.name }
    for t, g in ipairs(d.tiers) do
      local tt = d.titles and d.titles[t]
      tip[#tip + 1] = string.format(T("%sNivel %d: %s%s|r"), t <= lvl and "|cff40ff40" or "|cff999999", t, string.format(d.text, g),
        (tt and tt ~= "") and ("  →  «" .. tt .. "»") or "")
    end
    c.tip = tip
    c:Show()
  end
  for i = #defs + 1, #achPanel.cells do achPanel.cells[i]:Hide() end
end

---------------------------------------------------------------------------
-- Novedades: se muestran solas la primera vez que se abre una version nueva
---------------------------------------------------------------------------
ns.CHANGELOG = {
  { "1.0.3", {
    T("Arreglado: el paquete de CurseForge 1.0.1 y 1.0.2 no incluía las librerías del botón del minimapa ni el icono de la moneda K."),
  } },
  { "1.0.2", {
    T("Inglés por defecto y castellano como segunda opción: Opciones › Language / Idioma (se aplica al recargar). Los comandos también funcionan en inglés (/kpvp shop, territory, claim, layer...)."),
    T("Comunidad pública: una para los reinos PvP y otra para los PvE, abierta a todos los que tienen KODE PvP, de cualquier servidor. Entra con un clic desde Comunidad. Sin dueño y con las reglas por defecto. Si te unes a una privada, sales de la pública."),
    T("Listas: clic en el título de una columna para ordenar (otro clic, al revés; el tercero vuelve al orden original)."),
    T("Enemigos: la zona de los enemigos matados sin addon sale donde estaba quien lo mató."),
    T("Arreglado: al salir de una comunidad, a los demás no les llegaba el aviso de salida."),
  } },
  { "1.0.1", {
    T("|cffff4040Arreglado:|r con los cambios del juego, al ver, señalar o tener de objetivo a un enemigo salía un error («secret boolean value») y el addon dejaba de detectar los asesinatos. Compatible con la 1.0.0."),
    T("La ficha abierta desde Territorio ya no se mezcla con las tarjetas de los puntos de control."),
    T("Enemigos: ahora sale la clase (icono y color) de los enemigos que han matado tus amigos, no solo de los tuyos."),
  } },
  { "1.0.0", {
    T("|cffff4040Primera versión pública (CurseForge). Los datos se reinician:|r el dueño crea de nuevo la comunidad y los demás se unen con el código nuevo. Todos tenéis que tener la 1.0.0."),
    T("Vencer a un medallista de su facción da más puntos (y monedas): +50 % el oro, +33 % la plata, +17 % el bronce."),
    T("La influencia de los puntos de control se pierde poco a poco: vale la mitad cada 48 h (configurable)."),
    T("El punto de Trabalomas pasa a tierra (32, 47)."),
    T("Las zonas se guardan por su número de mapa: cada uno las ve en el idioma de su juego."),
  } },
  { "0.17.7", {
    T("Mundo abierto, Duelos y Ranking global: sin el icono de clase repetido, punto verde para los conectados y «hace» en corto para el resto."),
    T("Opciones › Mensajes en el chat: las casillas de segundos ya no tapan el texto."),
    T("Logro Abusón con icono (antes salía un cuadro gris)."),
  } },
  { "0.17.6", {
    T("Los cambios que alteran el recuento quedan para la versión de CurseForge (1.0.0), para que todas las 0.17 calculen lo mismo aunque alguien no actualice: sin extra por vencer a medallistas (las medallas se siguen viendo), sin pérdida de influencia en los puntos (el dueño puede activarla en Configuración), el punto de Trabalomas vuelve a su sitio de antes (el dueño puede moverlo arrastrándolo en el mapa) y las zonas se siguen guardando por su nombre."),
  } },
  { "0.17.5", {
    T("Mundo abierto y Duelos en dos columnas fijas: Alianza a la izquierda y Horda a la derecha, con medallas de oro, plata y bronce para los 3 primeros de cada facción (también en Estadísticas)."),
    T("Vencer a un medallista de su facción da más puntos (y por tanto más monedas): +50 % el oro, +33 % la plata, +17 % el bronce. El dueño lo cambia en Administrar › Configuración."),
    T("Nuevo «Ranking global»: todos los que tienen KODE PvP, sean o no de tu comunidad (PvP y PvE por separado, todos los servidores juntos). Cada uno publica un resumen firmado de sus números, sin BattleTag. Llega por un canal oculto común y cruza a la otra facción y a otros servidores a través de los amigos de Battle.net. Se puede dejar de salir en Opciones."),
    T("Zonas en tu idioma: las zonas se guardan por su número de mapa y cada uno las ve con el nombre de su juego (las antiguas se ven como estaban)."),
    T("Enemigos vistos sin addon: en el mapa salen como posición aproximada (un círculo de unos 40 m, porque es donde estaba quien lo vio) y se actualizan cada 10 s mientras se les siga viendo. Las posiciones pasan delante de la sincronización."),
  } },
  { "0.17.4", {
    T("KODE PvP se abre en el Resumen (si aún no estás en una comunidad, en Comunidad)."),
    T("Resumen de toda la comunidad: recompensas activas, enemigos más buscados, quién está conectado y dónde, y puntos en disputa y rastreos. Cada recuadro lleva a su sección al hacer clic y los nombres abren la ficha."),
    T("Estadísticas: ahora también la actividad reciente, el estado y el marcador semanal (antes en el Resumen). Los nombres abren la ficha."),
    T("«Personal» pasa a ser «Ficha»: tu ficha, con los minutos en cada punto de control y, a la derecha, la lista de jugadores para ir de ficha en ficha. Tus rivales y la lista de matar a la vista, con el botón de abajo."),
    T("Territorio visual: marcador de puntos por facción, una tarjeta por punto con su barra hacia el control, filtros (mi mapa, con actividad, mi facción) y clic para verlo en el mapa."),
    T("La influencia de los puntos se va perdiendo: vale la mitad cada 48 h (el dueño lo cambia en Administrar › Configuración; 0 = sin pérdida)."),
    T("El dueño y los administradores pueden arrastrar un punto de control en el mapa de su zona para moverlo (con confirmación)."),
  } },
  { "0.17.3", {
    T("Mapa: los iconos de los puntos de control y de los jugadores salen en su sitio con cualquier zoom (antes se desplazaban hacia arriba a la izquierda). Iconos de los puntos más pequeños."),
    T("Al abrir el mapa del mundo, queda por encima de la ventana de KODE PvP."),
    T("Territorio: si un punto no llega al mínimo de influencia, la barra muestra cuánto falta (p. ej. 3 / 10) en vez de un 100 % engañoso. La columna «Últ. actividad» es la última vez que alguien sumó influencia."),
    T("El punto de Trabalomas estaba en el agua: ahora está en el camino del oeste (32, 47). Los nombres de los puntos salen del mapa del juego."),
    T("El tipo de reino (PvP/PvE) ya no se elige: lo marca el reino en el que juegas."),
    T("Opciones › Mensajes en el chat: activa o quita cada tipo de mensaje automático y elige cada cuántos segundos como mínimo. Modo silencioso para quitarlos todos."),
  } },
  { "0.17.2", {
    T("Invitar a la comunidad: botón «Invitar» junto al código. Lista de amigos de Battle.net conectados, tu grupo y tu hermandad, o invita por nombre o a tu objetivo."),
    T("Si el invitado tiene KODE PvP le sale una ventana «¿Unirte?» y entra con un clic. Si no responde, te ofrece mandarle el código por susurro."),
  } },
  { "0.17.1", {
    T("Código de la comunidad en una tarjeta grande con botón Copiar (luego Ctrl+C)."),
    T("Las opciones elegidas se ven marcadas (fondo de color, borde dorado y una marca verde)."),
    T("Corregido: la 0.17.0 daba a todas las comunidades el mismo código (KODE-AD99-9999). Si creaste una, vuelve a crearla."),
  } },
  { "0.17.0", {
    T("|cffff4040Datos reiniciados:|r esta versión empieza de cero. El dueño crea la comunidad de nuevo y los demás se unen con el código nuevo. Todos tenéis que tener la 0.17."),
    T("Seguridad: las acciones del dueño y de los administradores van firmadas con una llave digital que solo está en su PC. Nadie puede hacerse pasar por ellos, y el código de la comunidad sale de la llave del dueño."),
    T("Guarda una copia de la carpeta WTF: si el dueño pierde su llave (reinstalación u otro PC sin copiarla), no podrá administrar la comunidad."),
    T("Logros con premio: cada nivel da monedas (el nivel N paga N × 10, configurable) y aviso en el chat al subir de nivel."),
    T("Marcador semanal en el Resumen: los 3 mejores de la semana en mundo y duelos, y tu puesto."),
    T("Reclamaciones para todos: cada uno acepta o rechaza en el menú lo que dicen que le han vencido."),
    T("Ubicación: por defecto ya no se comparte con el enemigo (el dueño puede activarlo)."),
    T("Más protección: se descartan mensajes rotos, textos con códigos de color o iconos y avalanchas de registros; la sincronización envía primero lo más reciente."),
    T("Incluye LibDataBroker: el lanzador de KODE PvP también sale en barras como Titan Panel o ChocolateBar."),
  } },
  { "0.16.8", { T("Logro Trotamundos: ahora cuenta las zonas distintas en las que pasas al menos 5 minutos (3, 5, 10, 15 y 25 zonas).") } },
  { "0.16.7", { T("Quitada la misión diaria de pasar tiempo en mundo abierto: ahora todas son de PvP.") } },
  { "0.16.6", {
    T("5 misiones diarias al día, más fáciles (cuántas y qué piden lo configura el dueño)."),
    T("3 misiones de progreso que no caducan: Cazador incansable, Guardián del territorio y Azote del enemigo. Al completar una llega la siguiente, más difícil y con más premio."),
  } },
  { "0.16.5", { T("Al abrir KODE PvP (botón del minimapa o /kpvp) siempre se abre en Comunidad. El clic derecho ya no abre Reclamar victoria (está en el menú).") } },
  { "0.16.4", { T("El botón del minimapa usa el icono de KODE (la K de las monedas).") } },
  { "0.16.3", {
    T("Botón del minimapa estándar (LibDBIcon) cuando otro addon trae la biblioteca, así lo reconocen los addons que ordenan los botones del minimapa."),
    T("KODE PvP también aparece en el compartimento de addons del minimapa, si tu juego lo tiene."),
  } },
  { "0.16.2", {
    T("Los jugadores (aliados, enemigos que puedes ver y rastreados) también salen en el mapa del continente y del mundo, como los puntos de control."),
  } },
  { "0.16.1", {
    T("Si hay un error, el addon te avisa y te dice a quién enviarlo: copia el diagnóstico (Ctrl+A, Ctrl+C) y pásaselo al administrador de tu comunidad."),
    T("El dueño decide en Comunidad si compartir la ubicación es obligatorio o si cada uno elige (Opciones › Mapa y radar)."),
    T("La ficha separa lo que cuenta en la comunidad de lo personal."),
  } },
  { "0.16.0", {
    T("Comunidades: solo compartes datos con los jugadores de tu comunidad. Créala o únete con un código desde Comunidad (la primera pantalla)."),
    T("El dueño elige quién ve el código, si los nuevos entran solos o con aprobación, y puede nombrar hasta 3 administradores."),
    T("Sin comunidad, KODE PvP funciona en modo personal y ese progreso se conserva."),
    T("Importante: todos tenéis que tener esta versión para veros; las anteriores ya no se sincronizan."),
  } },
  { "0.15.0", {
    T("Novedades: esta pantalla. Sale sola la primera vez que abres una versión nueva."),
    T("Errores: si algo del addon falla, se guarda y aparece un botón rojo «Errores» abajo; abre el diagnóstico (Ctrl+A, Ctrl+C) para pasármelo."),
  } },
  { "0.14.1", { T("Barra fija abajo con tus datos, la versión instalada y Sincronizar.") } },
  { "0.14.0", { T("Todo en una sola ventana con menú plegable a la izquierda.") } },
  { "0.13.0", { T("Logros con título por nivel: ponte el que quieras desde Logros."),
    T("Logros nuevos: Matagigantes, Vengador, Campeador, Abusón y Mercader.") } },
  { "0.12.0", { T("Ficha de jugador más visual, filtro por facción y clic en un punto de control para verlo en el mapa."),
    T("Los puntos de control solo dan puntos con enemigos conectados.") } },
  { "0.11.0", { T("Iconos de clase y estandartes, estadísticas por facción, tienda con iconos y moneda KODE.") } },
  { "0.10.0", { T("Enemigos, ficha de cada jugador, avisos de muertes, puntos de control visibles en el mapa.") } },
}

local news
function UI.openNews()
  if not ns.ready then return end
  if not news then
    news = makeWindow("KodePvPNewsFrame", 900, 520, T("Novedades de KODE PvP"))
    news.text = news:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    news.text:SetPoint("TOPLEFT", 24, -50)
    news.text:SetWidth(840)
    news.text:SetJustifyH("LEFT")
    if news.text.SetSpacing then news.text:SetSpacing(3) end
  end
  local seen = ns.db.settings.newsSeenPrev
  local L = {}
  for _, v in ipairs(ns.CHANGELOG) do
    local isNew = not seen or ns.cmpVersion(v[1], seen) > 0
    L[#L + 1] = (isNew and "|cffffd100" or "|cffaaaaaa") .. T("Versión ") .. v[1] .. (isNew and T("  |cff40ff40(nuevo para ti)|r") or "") .. "|r"
    for _, line in ipairs(v[2]) do L[#L + 1] = "   · " .. line end
    L[#L + 1] = " "
  end
  news.text:SetText(table.concat(L, T("\n")))
  news:Show()
end

-- La primera vez que se abre la ventana con una version nueva
function UI.checkNews()
  local st = ns.db.settings
  if st.newsSeen == ns.VERSION then return false end
  st.newsSeenPrev = st.newsSeen
  st.newsSeen = ns.VERSION
  UI.openNews()
  return true
end

---------------------------------------------------------------------------
-- Comunidad (pantalla principal): crear / unirse, o la comunidad a la que perteneces
---------------------------------------------------------------------------
StaticPopupDialogs["KODEPVP_RELOAD_LANG"] = { -- (1.0.2)
  text = "KODE PvP: reload the interface now to change the language?\n\n¿Recargar la interfaz ahora para cambiar el idioma?",
  button1 = "Reload / Recargar", button2 = "Later / Luego",
  OnAccept = function() if ReloadUI then ReloadUI() end end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["KODEPVP_LEAVE"] = {
  text = T("¿Salir de la comunidad %s?\n\nDejarás de compartir datos con ella. Tu progreso personal se conserva."),
  button1 = T("Salir"), button2 = T("Cancelar"),
  OnAccept = function() ns.Community.leave(); ns.out(T("Has salido de la comunidad.")) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["KODEPVP_KICK"] = {
  text = T("¿Expulsar a %s de la comunidad?"),
  button1 = T("Expulsar"), button2 = T("Cancelar"),
  OnAccept = function(self, data) ns.Community.act("cmkick", data) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

local comm
local function card(parent, x, y, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetPoint("TOPLEFT", x, y)
  f:SetSize(w, h)
  f.bg = f:CreateTexture(nil, "BACKGROUND"); f.bg:SetAllPoints()
  return f
end
local function fsx(parent, font, x, y, w)
  local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  t:SetPoint("TOPLEFT", x, y)
  if w then t:SetWidth(w) end
  t:SetJustifyH("LEFT")
  return t
end
local function editBox(parent, w)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 22)
  e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return e
end

function UI.buildCommunity(parent)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(930, 500)
  comm = p
  UI.commPanel = p
  -- Sin comunidad: crear o unirse
  p.none = CreateFrame("Frame", nil, p); p.none:SetAllPoints()
  local intro = fsx(p.none, "GameFontHighlight", 4, -4, 900)
  intro:SetText(T("Con una comunidad compartes ranking, territorio, monedas, mapa y avisos solo con tus amigos. Quien no tenga el código no os ve, ni vosotros a él."))
  p.c1 = card(p.none, 0, -40, 455, 180)
  local t1 = fsx(p.c1, "GameFontNormalLarge", 16, -14); t1:SetText(T("Crear una comunidad"))
  local d1 = fsx(p.c1, "GameFontHighlightSmall", 16, -40, 420); d1:SetText(T("Serás su dueño: podrás nombrar administradores, aceptar o expulsar miembros y elegir quién ve el código."))
  local l1 = fsx(p.c1, "GameFontNormal", 16, -86); l1:SetText(T("Nombre:"))
  p.name = editBox(p.c1, 260); p.name:SetPoint("TOPLEFT", 80, -82)
  p.create = makeButton(p.c1, T("Crear comunidad"), 160, 24); p.create:SetPoint("TOPLEFT", 16, -128)
  p.create:SetScript("OnClick", function()
    local ok, err = ns.Community.create(p.name:GetText())
    if ok then ns.out(T("Comunidad creada. Pasa el código a tus amigos desde Comunidad.")) else ns.out("|cffff4040" .. err .. "|r") end
    p.name:ClearFocus()
  end)
  p.c2 = card(p.none, 475, -40, 455, 180)
  local t2 = fsx(p.c2, "GameFontNormalLarge", 16, -14); t2:SetText(T("Unirme con un código"))
  local d2 = fsx(p.c2, "GameFontHighlightSmall", 16, -40, 420); d2:SetText(T("Pide el código a alguien de la comunidad. Si ahora no hay nadie conectado, se completará en cuanto coincidáis."))
  local l2 = fsx(p.c2, "GameFontNormal", 16, -86); l2:SetText(T("Código:"))
  p.code = editBox(p.c2, 200); p.code:SetPoint("TOPLEFT", 80, -82)
  p.join = makeButton(p.c2, T("Unirme"), 160, 24); p.join:SetPoint("TOPLEFT", 16, -128)
  p.join:SetScript("OnClick", function()
    local ok, err = ns.Community.join(p.code:GetText())
    if ok then ns.out(T("Te has unido. Sincronizando con la comunidad...")) else ns.out("|cffff4040" .. err .. "|r") end
    p.code:ClearFocus()
  end)
  -- (1.0.2) Comunidad publica: con todos los que tienen el addon en tu tipo de reino
  p.c3 = card(p.none, 0, -232, 930, 92)
  local t3 = fsx(p.c3, "GameFontNormalLarge", 16, -14); t3:SetText(T("Comunidad pública"))
  p.pubDesc = fsx(p.c3, "GameFontHighlightSmall", 16, -40, 640)
  p.pubDesc:SetText(T("¿No tienes con quién jugar? Únete a la comunidad abierta de tu tipo de reino: rankings, territorio, enemigos y radar con todos los que tienen KODE PvP, de cualquier servidor. Sin dueño y con las reglas por defecto. Puedes cambiar a una comunidad con tus amigos cuando quieras."))
  p.pubJoin = makeButton(p.c3, T("Unirme a la pública"), 200, 26); p.pubJoin:SetPoint("RIGHT", p.c3, "RIGHT", -16, 0)
  p.pubJoin:SetScript("OnClick", function()
    local ok, err = ns.Community.joinPublic()
    if ok then ns.out(T("Te has unido a la comunidad pública. Sincronizando...")) else ns.out("|cffff4040" .. err .. "|r") end
  end)
  local solo = fsx(p.none, "GameFontHighlight", 4, -338, 900)
  solo:SetText(T("|cffffd100Modo personal|r: mientras no estés en una comunidad, KODE PvP funciona solo para ti (tus asesinatos y muertes, lista de matar a la vista, puntos, logros y título). Ese progreso personal se conserva aunque luego entres en una comunidad."))

  -- Con comunidad
  p.inside = CreateFrame("Frame", nil, p); p.inside:SetAllPoints()
  p.head = card(p.inside, 0, 0, 930, 62)
  p.cname = fsx(p.head, "GameFontNormalHuge", 14, -8)
  p.cinfo = fsx(p.head, "GameFontHighlight", 14, -38, 600)
  p.role = fsx(p.head, "GameFontNormalLarge", 0, -20); p.role:ClearAllPoints(); p.role:SetPoint("RIGHT", p.head, "RIGHT", -14, 0)
  -- Tarjeta del codigo de invitacion (0.17.1): grande y con boton Copiar. El juego no
  -- deja a los addons escribir en el portapapeles: Copiar lo deja seleccionado y
  -- basta con Ctrl+C (se detecta y se confirma).
  p.codeCard = card(p.inside, 0, -68, 540, 70)
  p.codeLbl = fsx(p.codeCard, "GameFontNormalSmall", 14, -9); p.codeLbl:SetText(T("CÓDIGO DE INVITACIÓN"))
  p.codeBig = fsx(p.codeCard, "GameFontNormalHuge", 14, -28)
  p.codeBox = editBox(p.codeCard, 230); p.codeBox:SetPoint("TOPLEFT", 18, -30); p.codeBox:Hide()
  p.codeBox:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  p.codeBox:SetScript("OnTextChanged", function(self, user) if user and p.codeText then self:SetText(p.codeText); self:HighlightText() end end)
  local function endCopy(done)
    p.codeBox:Hide(); p.codeBig:Show()
    if p.codeBox:HasFocus() then p.codeBox:ClearFocus() end
    p.copyBtn:SetText(done and T("¡Copiado!") or T("Copiar"))
    p.codeHint:SetText(done and T("|cff40ff40Ya puedes pegarlo con Ctrl+V donde quieras.|r") or p.codeHintText or "")
    if done then C_Timer.After(3, function() if p.copyBtn then p.copyBtn:SetText(T("Copiar")) end end) end
  end
  p.codeBox:SetScript("OnKeyDown", function(self, key)
    if (key == "C" or key == "X") and IsControlKeyDown and IsControlKeyDown() then C_Timer.After(0.05, function() endCopy(true) end) end
  end)
  p.codeBox:SetScript("OnEscapePressed", function() endCopy(false) end)
  p.codeBox:SetScript("OnEditFocusLost", function() if p.codeBox:IsShown() then endCopy(false) end end)
  p.copyBtn = makeButton(p.codeCard, T("Copiar"), 110, 26); p.copyBtn:SetPoint("TOPRIGHT", -14, -14)
  p.copyBtn:SetScript("OnClick", function()
    if not p.codeText then return end
    p.codeBig:Hide()
    p.codeBox:SetText(p.codeText); p.codeBox:Show(); p.codeBox:SetFocus(); p.codeBox:HighlightText()
    p.codeHint:SetText(T("|cffffd100Pulsa Ctrl+C para copiarlo.|r"))
  end)
  -- Invitar (0.17.2): cambia la lista de miembros por la de jugadores a invitar
  p.invBtn = makeButton(p.codeCard, T("Invitar"), 110, 26); p.invBtn:SetPoint("RIGHT", p.copyBtn, "LEFT", -8, 0)
  p.invBtn:SetScript("OnClick", function()
    p.inviteMode = not p.inviteMode
    if ns.results then UI.refreshCommunity(ns.results) end
  end)
  p.invBar = CreateFrame("Frame", nil, p.inside)
  p.invBar:SetPoint("TOPLEFT", 0, -144); p.invBar:SetSize(930, 26); p.invBar:Hide()
  local il = fsx(p.invBar, "GameFontNormal", 4, -5); il:SetText(T("Invitar por nombre:"))
  p.invName = editBox(p.invBar, 220); p.invName:SetPoint("TOPLEFT", 150, -2)
  local function inviteTyped()
    local c = ns.Community.candidateByName(p.invName:GetText())
    if not c then ns.out(T("Escribe el nombre del personaje (y el apellido o reino si hace falta).")) return end
    local ok, err = ns.Community.invite(c)
    ns.out(ok and (T("Invitación enviada a ") .. c.label .. "...") or ("|cffff4040" .. tostring(err) .. "|r"))
    if ok then p.invName:SetText(""); p.invName:ClearFocus() end
  end
  p.invName:SetScript("OnEnterPressed", inviteTyped)
  p.invGo = makeButton(p.invBar, T("Invitar"), 80, 22); p.invGo:SetPoint("LEFT", p.invName, "RIGHT", 8, 0)
  p.invGo:SetScript("OnClick", inviteTyped)
  p.invTarget = makeButton(p.invBar, T("Invitar a mi objetivo"), 150, 22); p.invTarget:SetPoint("LEFT", p.invGo, "RIGHT", 8, 0)
  p.invTarget:SetScript("OnClick", function()
    local okP, isP = ns.try(UnitIsPlayer, "target")
    local okN, name, realm = ns.try(UnitName, "target")
    if not (okP and ns.isTrue(isP) and okN and name) or ns.isSecret(name) then ns.out(T("Selecciona primero a un jugador.")) return end
    realm = ns.S(realm)
    local ok, err = ns.Community.invite(ns.Community.candidateByName(realm ~= "" and (name .. "-" .. realm) or name))
    ns.out(ok and (T("Invitación enviada a ") .. ns.S(name) .. "...") or ("|cffff4040" .. tostring(err) .. "|r"))
  end)
  p.invHelp = fsx(p.invBar, "GameFontDisableSmall", 0, 0, 300)
  p.invHelp:ClearAllPoints(); p.invHelp:SetPoint("LEFT", p.invTarget, "RIGHT", 12, 0)
  p.invHelp:SetText(T("Si tiene KODE PvP le sale una ventana para unirse; si no, te ofrezco mandarle el código."))
  p.codeHint = fsx(p.codeCard, "GameFontHighlightSmall", 0, 0, 250)
  p.codeHint:ClearAllPoints(); p.codeHint:SetPoint("TOPRIGHT", -14, -46); p.codeHint:SetJustifyH("RIGHT")
  -- Ajustes (solo el dueno), en su propia tarjeta
  p.setCard = card(p.inside, 552, -68, 378, 70)
  p.setLbl1 = fsx(p.inside, "GameFontNormalSmall", 562, -78); p.setLbl1:SetText(T("Ven y comparten el código:"))
  p.shareAll = makeButton(p.inside, T("Todos"), 70, 20); p.shareAll:SetPoint("TOPLEFT", 740, -74)
  p.shareAdm = makeButton(p.inside, T("Administradores"), 110, 20); p.shareAdm:SetPoint("LEFT", p.shareAll, "RIGHT", 4, 0)
  p.setLbl2 = fsx(p.inside, "GameFontNormalSmall", 562, -100); p.setLbl2:SetText(T("Nuevos miembros:"))
  p.apprOff = makeButton(p.inside, T("Entran solos"), 86, 20); p.apprOff:SetPoint("TOPLEFT", 740, -96)
  p.apprOn = makeButton(p.inside, T("Con aprobación"), 94, 20); p.apprOn:SetPoint("LEFT", p.apprOff, "RIGHT", 4, 0)
  p.shareAll:SetScript("OnClick", function() ns.Community.act("cmset", "share", "all") end)
  p.shareAdm:SetScript("OnClick", function() ns.Community.act("cmset", "share", "admins") end)
  p.apprOff:SetScript("OnClick", function() ns.Community.act("cmset", "approval", "0") end)
  p.apprOn:SetScript("OnClick", function() ns.Community.act("cmset", "approval", "1") end)
  p.setLbl3 = fsx(p.inside, "GameFontNormalSmall", 562, -122); p.setLbl3:SetText(T("Ubicación de los miembros:"))
  p.posOn = makeButton(p.inside, T("Obligatoria"), 86, 20); p.posOn:SetPoint("TOPLEFT", 740, -118)
  p.posOff = makeButton(p.inside, T("Cada uno elige"), 94, 20); p.posOff:SetPoint("LEFT", p.posOn, "RIGHT", 4, 0)
  p.posOn:SetScript("OnClick", function() if ns.Admin then ns.Admin.act("cfg", { value = T("posForce:1") }) end end)
  p.posOff:SetScript("OnClick", function() if ns.Admin then ns.Admin.act("cfg", { value = T("posForce:0") }) end end)
  p.status = fsx(p.inside, "GameFontNormalSmall", 4, -142, 900)
  p.list = CreateList(p.inside, 930, 270, { rowH = 22, font = "GameFontHighlight", headFont = "GameFontNormal", stretch = true })
  p.list.header:SetPoint("TOPLEFT", 0, -156)
  p.leave = makeButton(p.inside, T("Salir de la comunidad"), 170, 22)
  p.leave:SetPoint("BOTTOMLEFT", 0, 0)
  p.leave:SetScript("OnClick", function()
    local st = ns.results and ns.results.community
    StaticPopup_Show("KODEPVP_LEAVE", st and st.name or "")
  end)
  p.leaveHint = fsx(p.inside, "GameFontDisableSmall", 0, 0, 700)
  p.leaveHint:ClearAllPoints(); p.leaveHint:SetPoint("LEFT", p.leave, "RIGHT", 12, 0)
  return p
end

function UI.refreshCommunity(res)
  if not comm then return end
  local Cm = ns.Community
  local th = ns.Theme.current()
  local bg = th.btn.bg
  for _, c in ipairs({ comm.c1, comm.c2, comm.c3, comm.head, comm.codeCard, comm.setCard }) do c.bg:SetColorTexture(bg[1], bg[2], bg[3], 0.55) end
  comm.pubJoin:SetText(ns.me.rt == "pve" and T("Unirme a la pública PvE") or T("Unirme a la pública PvP"))
  local cid = Cm.id()
  comm.none:SetShown(not cid)
  comm.inside:SetShown(cid ~= nil)
  if not cid then return end
  local st = res.community or {}
  local me = ns.me.tag
  local myRole = Cm.roleOf(me, st)
  local n = 0
  for _ in pairs(st.members or {}) do n = n + 1 end
  comm.cname:SetText(st.name or T("|cff999999Conectando con la comunidad...|r"))
  comm.cinfo:SetText(string.format(T("%sReino %s  ·  %d miembro(s)%s"), st.public and T("Abierta a todos  ·  ") or "", ns.me.rt == "pve" and "PvE" or "PvP", n,
    st.created and (T("  ·  creada el ") .. UI.fmtDate(st.created)) or ""))
  comm.role:SetText(myRole and (T("Tu rol: |cffffd100") .. Cm.ROLE_NAME[myRole] .. "|r") or "")
  -- Codigo
  local code = Cm.format(cid)
  comm.codeText = code
  local see = Cm.canSeeCode(st) or not st.owner -- sin datos aun: es tu propio codigo
  local copying = comm.codeBox:IsShown()
  comm.copyBtn:SetShown(see)
  comm.invBtn:SetShown(see)
  if not see then comm.inviteMode = false end
  comm.invBtn:SetText(comm.inviteMode and T("Ver miembros") or T("Invitar"))
  ns.Theme.select(comm.invBtn, comm.inviteMode == true)
  comm.invBar:SetShown(comm.inviteMode == true)
  comm.list.header:ClearAllPoints()
  comm.list.header:SetPoint("TOPLEFT", 0, comm.inviteMode and -178 or -156)
  if st.public then
    comm.codeBig:SetText("|cffffd100" .. code .. "|r")
    comm.codeHintText = T("Comunidad abierta: cualquiera con KODE PvP puede unirse desde Comunidad. Invita a tus amigos con el botón.")
    if not copying and comm.copyBtn:GetText() ~= T("¡Copiado!") then comm.codeHint:SetText(comm.codeHintText) end
  elseif see then
    comm.codeBig:SetText("|cffffd100" .. code .. "|r")
    comm.codeHintText = T("Pásaselo a tus amigos para que se unan.")
    if not copying and comm.copyBtn:GetText() ~= T("¡Copiado!") then comm.codeHint:SetText(comm.codeHintText) end
  else
    comm.codeBox:Hide(); comm.codeBig:Show()
    comm.codeBig:SetText("|cff777777KODE-····-····|r")
    comm.codeHint:SetText(T("|cff999999El código solo lo ven los administradores.|r"))
  end
  -- Ajustes del dueno
  local owner = myRole == "owner"
  for _, w in ipairs({ comm.setCard, comm.setLbl1, comm.shareAll, comm.shareAdm, comm.setLbl2, comm.apprOff, comm.apprOn, comm.setLbl3, comm.posOn, comm.posOff }) do w:SetShown(owner) end
  if owner then
    ns.Theme.select(comm.posOn, ns.cfg("posForce") == 1); ns.Theme.select(comm.posOff, ns.cfg("posForce") ~= 1)
    ns.Theme.select(comm.shareAll, st.settings.share ~= "admins"); ns.Theme.select(comm.shareAdm, st.settings.share == "admins")
    ns.Theme.select(comm.apprOff, st.settings.approval ~= "1"); ns.Theme.select(comm.apprOn, st.settings.approval == "1")
  end
  if myRole == "pending" then
    comm.status:SetText(T("|cffffd100Esperando a que un administrador te acepte.|r"))
  elseif st.public then
    comm.status:SetText(T("|cff999999Comunidad pública: sin dueño ni administradores, con las reglas por defecto. Para jugar con tus propias reglas, crea una comunidad con tus amigos.|r"))
  elseif not st.owner then
    comm.status:SetText(T("|cff999999Todavía no hay datos de esta comunidad: se completarán al coincidir con alguien de ella.|r"))
  else
    comm.status:SetText("")
  end
  -- Modo invitar: amigos de Battle.net, grupo y hermandad
  if comm.inviteMode then
    comm.status:SetText("")
    local STATE = {
      sent = T("|cffffd100Enviada...|r"), ok = T("|cff40ff40Le ha llegado|r"), busy = T("|cffff6060En otra comunidad|r"),
      same = T("|cff40ff40Ya es miembro|r"), noaddon = T("|cff999999Sin respuesta|r"),
    }
    local data, groups = {}, {}
    for _, c in ipairs(Cm.candidates()) do
      groups[c.origin] = groups[c.origin] or {}
      table.insert(groups[c.origin], c)
    end
    for _, origin in ipairs({ T("Amigo de Battle.net"), T("Grupo"), T("Hermandad") }) do
      local list = groups[origin]
      data[#data + 1] = { wide = true, section = true, cols = { "|cffffd100" .. (origin == T("Amigo de Battle.net") and T("Amigos de Battle.net conectados") or origin) .. "|r" } }
      if not list then
        data[#data + 1] = { cols = { T("|cff999999Nadie a quien invitar|r") } }
      else
        table.sort(list, function(a, b) return a.label < b.label end)
        for _, c in ipairs(list) do
          local cand = c
          local st = c.inv and STATE[c.inv.state] or ""
          local btns = { { c.inv and T("Reenviar") or T("Invitar"), function()
            local ok, err = Cm.invite(cand)
            ns.out(ok and (T("Invitación enviada a ") .. cand.label .. "...") or ("|cffff4040" .. tostring(err) .. "|r"))
          end } }
          if c.inv and c.inv.state == "noaddon" then btns[2] = { T("Susurrar código"), function() Cm.whisper(cand) end } end
          data[#data + 1] = { cols = { c.label .. (c.sub and (T("  |cff999999") .. c.sub .. "|r") or ""), "", st, "" }, buttons = btns }
        end
      end
    end
    comm.list:SetData({ { T("Jugador"), 330 }, { "", 110 }, { T("Invitación"), 130 }, { "", 130 }, { "", 210 } }, data)
    comm.leaveHint:SetText(T("Los jugadores que ya son de la comunidad no salen en la lista."))
    return
  end
  -- Miembros y solicitudes
  local canMod = myRole == "owner" or myRole == "admin"
  local function person(tag)
    local p = ns.db.players[tag] or {}
    local char = p.char or (res.chars and nil)
    return classColored(char and ns.fullName(char) or ns.short(tag), p.class) .. T("  |cff999999") .. ns.short(tag) .. "|r", p
  end
  local data = {}
  local pend = {}
  for tag, ts in pairs(st.pending or {}) do pend[#pend + 1] = { tag = tag, ts = ts } end
  table.sort(pend, function(a, b) return a.ts < b.ts end)
  if #pend > 0 and canMod then
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Solicitudes para entrar|r") } }
    for _, e in ipairs(pend) do
      local name, p = person(e.tag)
      local tag = e.tag
      data[#data + 1] = { cols = { name, FACTION[p.fac] or "", T("|cffffd100Pendiente|r"), ago(e.ts) },
        buttons = { { T("Aceptar"), function() Cm.act("cmapprove", tag) end }, { T("Rechazar"), function() Cm.act("cmkick", tag) end } } }
    end
  end
  data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Miembros|r") } }
  local mem = {}
  for tag, ts in pairs(st.members or {}) do mem[#mem + 1] = { tag = tag, ts = ts, role = Cm.roleOf(tag, st) } end
  local ORDER = { owner = 1, admin = 2, member = 3 }
  table.sort(mem, function(a, b)
    if ORDER[a.role] ~= ORDER[b.role] then return ORDER[a.role] < ORDER[b.role] end
    return a.ts < b.ts
  end)
  for _, e in ipairs(mem) do
    local name, p = person(e.tag)
    local tag = e.tag
    local online = tag == me or ns.Comm.isOnline(tag)
    local btn1, btn2 = false, false
    if tag ~= me and owner and e.role ~= "owner" then
      btn1 = e.role == "admin" and { T("Quitar admin"), function() Cm.act("cmadmin", tag, "0") end }
        or { T("Hacer admin"), function() Cm.act("cmadmin", tag, "1") end }
    end
    if tag ~= me and canMod and e.role ~= "owner" and (e.role ~= "admin" or owner) then
      btn2 = { T("Expulsar"), function() StaticPopup_Show("KODEPVP_KICK", ns.short(tag), nil, tag) end }
    end
    data[#data + 1] = {
      selected = tag == me,
      cols = { name, FACTION[p.fac] or "", (e.role == "owner" and "|cffffd100" or (e.role == "admin" and "|cff40c0ff" or "")) .. Cm.ROLE_NAME[e.role] .. "|r",
        online and T("|cff40ff40Conectado|r") or ("|cff999999" .. ago(p.seen) .. "|r") },
      tooltip = { ns.short(tag), T("Miembro desde el ") .. UI.fmtDate(e.ts), T("|cff999999Clic: ver su ficha|r") },
      onClick = function() ns.Dash.openPlayer(tag) end,
      buttons = { btn1, btn2 },
    }
  end
  comm.list:SetData({ { T("Miembro"), 330 }, { T("Facción"), 110 }, { T("Rol"), 130 }, { T("Estado"), 130 }, { "", 210 } }, data)
  local admins = 0
  for _ in pairs(st.admins or {}) do admins = admins + 1 end
  comm.leaveHint:SetText(owner and string.format(T("Administradores: %d de %d. Pueden aceptar y expulsar miembros, gestionar puntos de control, misiones y reclamaciones."), admins, Cm.MAX_ADMINS)
    or T("Tu progreso personal se conserva si sales."))
end

-- Abre el mapa en un punto de control y lo marca (si el juego lo permite)
function UI.openPointMap(cp)
  if not cp or not cp.map then return end
  if WorldMapFrame then
    if not WorldMapFrame:IsShown() then
      if ToggleWorldMap then pcall(ToggleWorldMap) else pcall(WorldMapFrame.Show, WorldMapFrame) end
    end
    pcall(WorldMapFrame.SetMapID, WorldMapFrame, cp.map)
  end
  local marked = false
  if cp.mx and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local ok, pt = pcall(UiMapPoint.CreateFromCoordinates, cp.map, cp.mx, cp.my)
    if ok and pt then
      marked = pcall(C_Map.SetUserWaypoint, pt)
      if marked and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
    end
  end
  ns.out(string.format(T("Punto de control |cffffd100%s|r%s"), cp.name or "?", marked and T(" marcado en el mapa.") or "."))
end

-- (0.17.5) Filas del ranking global: los resumenes firmados que han llegado (Global.lua)
function UI.buildGlobalRows(res)
  local G = ns.Global
  local dual = { Alliance = {}, Horde = {} }
  if not G then main.rankDual = dual; return end
  local my = G.myId()
  local byFac = { Alliance = {}, Horde = {} }
  for _, e in ipairs(G.list()) do if byFac[e.fac] then table.insert(byFac[e.fac], e) end end
  for fac, l in pairs(byFac) do
    table.sort(l, function(a, b) if (a.wp or 0) ~= (b.wp or 0) then return (a.wp or 0) > (b.wp or 0) end return a.id < b.id end)
    for pos, e in ipairs(l) do
      local mine = e.id == my
      local medal = (pos <= 3 and (e.wp or 0) > 0) and ns.Rules.medalIcon(pos, 14) or ""
      local fresh = ns.now() - (e.ts or 0)
      local age = fresh < 1800 and ONLINE_DOT or ("|cff999999" .. agoShort(e.ts) .. "|r")
      table.insert(dual[fac], {
        selected = mine,
        cols = { medal .. pos, classColored(ns.fullName(e.char), e.class), ns.S(e.lvl),
          "|cffbbbbbb" .. ns.S(e.realm):gsub("^CAMWOW ", "") .. "|r", string.format("%.1f", e.wp or 0),
          (e.wk or 0) .. "/" .. (e.wa or 0) .. "/" .. (e.wd or 0), age },
        tooltip = { ns.fullName(e.char) .. (mine and T("  |cffffd100(tú)|r") or ""), T("Servidor: ") .. ns.S(e.realm),
          string.format(T("Mundo abierto: %s puntos · %d muertes · %d asistencias · %d derrotas"), ns.Rules.num(e.wp or 0), e.wk or 0, e.wa or 0, e.wd or 0),
          string.format(T("Duelos: %s puntos · %d ganados · %d perdidos"), ns.Rules.num(e.dp or 0), e.dw or 0, e.dl or 0),
          (e.pk or 0) > 0 and string.format(T("Contra cualquiera (declarado): %d asesinatos / %d muertes"), e.pk or 0, e.pd or 0) or nil,
          T("Actualizado ") .. ago(e.ts) .. (e.season ~= "" and (" · " .. e.season .. T(" de su comunidad")) or ""),
          T("|cff999999Datos publicados y firmados por el propio jugador.|r") },
      })
    end
  end
  main.rankDual = dual
end

function UI.setTab(t)
  if not LAYOUTS[t] then return end
  currentTab = t
  UI.menuSel = t
  if UI.activeView then UI.closeActiveView() end
  refreshMain()
end
function UI.currentTab() return currentTab end

---------------------------------------------------------------------------
-- Ventana principal: menu lateral plegable (como las opciones del juego) y
-- todas las secciones dentro de la misma ventana
---------------------------------------------------------------------------
local SIDE_W, CONTENT_W, MAIN_H, FOOT_H = 172, 958, 624, 26
local buildMain
local MENU = {
  { head = "PvP" },
  { "community", T("Comunidad"), "Interface\\Icons\\INV_Misc_Head_Human_01" },
  { "dash", T("Resumen"), "Interface\\Icons\\INV_Misc_Note_01" },
  { "stats", T("Estadísticas"), "Interface\\Icons\\INV_Misc_Book_09" },
  { "world", T("Mundo abierto"), "Interface\\Icons\\Ability_DualWield" },
  { "duel", T("Duelos"), "Interface\\Icons\\Ability_Parry" },
  { "global", T("Ranking global"), "Interface\\Icons\\INV_Misc_Spyglass_02" },
  { "enemies", T("Enemigos"), "Interface\\Icons\\Ability_BackStab" },
  { "ach", T("Logros"), "Interface\\Icons\\INV_Scroll_03" },
  { "history", T("Historial"), "Interface\\Icons\\INV_Misc_Spyglass_03" },
  { "territory", T("Territorio"), "Interface\\Icons\\INV_Misc_Map_01" },
  { "ficha", T("Ficha"), "CLASS" }, -- (0.17.4) tu ficha de jugador (antes "Personal")
  { "pending", T("Reclamaciones"), "Interface\\Icons\\INV_Misc_PocketWatch_01" }, -- cada uno responde las suyas
  { head = T("Economía") },
  { T("shop:items"), T("Tienda"), "Interface\\Icons\\INV_Misc_Bag_10" },
  { T("shop:missions"), T("Misiones"), "Interface\\Icons\\INV_Scroll_01" },
  { T("shop:bounties"), T("Recompensas"), "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" },
  { T("shop:log"), T("Movimientos"), "COIN" },
  { head = T("KODE PvP") },
  { "claim", T("Reclamar victoria"), "Interface\\Icons\\Ability_Warrior_BattleShout" },
  { "hall", T("Salón de la fama"), "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
  { "share", T("Compartir"), "Interface\\Icons\\INV_Misc_Horn_01" },
  { "opts", T("Opciones"), "Interface\\Icons\\INV_Misc_Gear_01" },
  { "news", T("Novedades"), "Interface\\Icons\\INV_Scroll_02" },
  { "info", T("Info"), "Interface\\Icons\\INV_Misc_QuestionMark" },
  { "admin", T("Administrar"), "Interface\\Icons\\INV_Misc_Key_03", admin = true },
}
local TITLE_OF = {}
for _, m in ipairs(MENU) do if m[1] then TITLE_OF[m[1]] = m[2] end end

-- Abre una entrada del menu (sin cerrar lo que ya estaba abierto)
local function openMenu(id)
  UI.menuSel = id
  if LAYOUTS[id] then UI.setTab(id); return end
  local shop = id:match("^shop:(.+)$")
  if shop then if ns.Shop then ns.Shop.show(shop) end
  elseif id == "claim" then UI.openClaim()
  elseif id == "hall" then UI.openHall()
  elseif id == "share" then UI.openShare()
  elseif id == "opts" then UI.openOptions()
  elseif id == "news" then UI.openNews()
  elseif id == "admin" then if ns.Admin then ns.Admin.show() end
  elseif id == "ficha" then if ns.Dash then ns.Dash.openPlayer(ns.me.tag) end end
  UI.updateMenu()
end
UI.openMenu = openMenu

local function rawShow(f) (f._show or f.Show)(f) end
local function rawHide(f) (f._hide or f.Hide)(f) end
local prevView

-- Oculta el contenido de las pestanas (listas, resumen, etc.)
function UI.hideTabContent()
  if not main then return end
  list.header:Hide(); list.sf:Hide()
  for _, k in ipairs({ "dash", "stats", "achPanel", "commPanel", "info", "terrPanel", "rankPanel" }) do if main[k] then main[k]:Hide() end end -- (1.0.1) + territorio y rankings
  main.toolbar:Hide()
end

function UI.activateView(f)
  if not main then buildMain() end
  if UI.activeView and UI.activeView ~= f then
    prevView = UI.activeView
    rawHide(UI.activeView); UI.activeView.container:Hide()
  end
  UI.activeView = f
  UI.hideTabContent()
  f.container:Show()
  rawShow(f)
  if f.container.SetVerticalScroll then pcall(f.container.SetVerticalScroll, f.container, 0) end
  if not main:IsShown() then main:Show() end
  UI.updateMenu()
end

-- Cierra la vista abierta y vuelve a las pestanas (desde el menu)
function UI.closeActiveView()
  local f = UI.activeView
  prevView = nil
  if f then UI.activeView = nil; rawHide(f); f.container:Hide() end
end

-- La vista se cierra sola (Aceptar, Volver...): vuelve a la anterior o a la pestana
local function viewHide(f)
  rawHide(f); f.container:Hide()
  if UI.activeView == f then
    UI.activeView = nil
    local p = prevView
    prevView = nil
    if p and p ~= f then UI.activateView(p) else refreshMain() end
  end
end

function UI.embedWindow(name, w, h, title)
  if not main then buildMain() end
  local sf = CreateFrame("ScrollFrame", nil, main.content, T("UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 0, 0)
  sf:SetPoint("BOTTOMRIGHT", -26, 0)
  local f = CreateFrame("Frame", name, sf)
  f:SetSize(w, h)
  sf:SetScrollChild(f)
  f.container = sf
  f.embedded = true
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.title:SetPoint("TOP", 0, -14)
  f.title:SetText(title)
  f._show, f._hide = f.Show, f.Hide -- metodos originales del juego
  f.Show = function(self) UI.activateView(self) end
  f.Hide = function(self) viewHide(self) end
  f.Raise = function() end
  rawHide(f); sf:Hide()
  return f
end

function UI.updateMenu(res)
  if not main or not main.menu then return end
  UI.layoutMenu()
  res = res or ns.results
  local th = ns.Theme.current()
  local acc = th.accent or { 1, 0.82, 0 }
  for _, it in ipairs(main.menu) do
    local sel = it.id == UI.menuSel
    if UI.activeView then
      sel = sel and not LAYOUTS[it.id]
    else
      sel = it.id == currentTab
    end
    it.sel:SetColorTexture(acc[1], acc[2], acc[3], sel and 0.35 or 0)
    it.mark:SetColorTexture(acc[1], acc[2], acc[3], sel and 1 or 0)
    local label = it.label
    if it.id == "pending" and res and #res.toAnswer > 0 then label = label .. T(" |cffff4040(") .. #res.toAnswer .. T(")|r") end
    it.text:SetText(label)
    it.text:SetTextColor(sel and 1 or 0.9, sel and 0.95 or 0.85, sel and 0.7 or 0.75)
  end
  if main.viewTitle then main.viewTitle:SetText(TITLE_OF[currentTab] or "") end
  local th2 = th.btn.bg
  main.sideBg:SetColorTexture(th2[1] * 0.6, th2[2] * 0.6, th2[3] * 0.6, 0.6)
  main.footBg:SetColorTexture(th2[1] * 0.6, th2[2] * 0.6, th2[3] * 0.6, 0.6)
  main.version:SetText(T("KODE PvP v") .. ns.S(ns.VERSION))
  local ne = ns.newErrors or 0
  main.errBtn:SetText(T("|cffff4040Errores: ") .. ne .. "|r")
  main.errBtn:SetShown(ne > 0)
end

-- Coloca las entradas del menu (las de administrador solo si lo eres)
function UI.layoutMenu()
  if not main or not main.menuAll then return end
  local adm = ns.isAdmin()
  if main.menuAdmin == adm then return end
  main.menuAdmin = adm
  local y = 0
  for _, e in ipairs(main.menuAll) do
    e.w:ClearAllPoints()
    if e.admin and not adm then
      e.w:Hide()
    elseif e.head then
      e.w:SetPoint("TOPLEFT", 8, y - 4); e.w:Show(); y = y - 17
    else
      e.w:SetPoint("TOPLEFT", 0, y); e.w:SetPoint("RIGHT", 0, 0); e.w:Show(); y = y - 20
    end
  end
end

local function layoutMain()
  local collapsed = ns.db.settings.menuCollapsed == true
  local sw = collapsed and 26 or SIDE_W
  main:SetWidth(14 + sw + 10 + CONTENT_W + 14)
  main.side:SetWidth(sw)
  main.menuFrame:SetShown(not collapsed)
  main.collapse:SetText(collapsed and "»" or "«")
  main.menuTitle:SetShown(not collapsed)
end

function buildMain()
  main = makeWindow("KodePvPFrame", 14 + SIDE_W + 10 + CONTENT_W + 14, MAIN_H, T("KODE PvP"))
  UI._main = main -- (1.0.1) para las pruebas
  -- (0.17.3) Con el mapa del mundo abierto, la ventana baja de capa para que el
  -- mapa quede por encima; al cerrarlo vuelve a su sitio
  if WorldMapFrame and WorldMapFrame.HookScript then
    pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnShow", function()
      if main and main:GetFrameStrata() ~= "MEDIUM" then main.kodeStrata = main:GetFrameStrata(); main:SetFrameStrata("MEDIUM") end
    end)
    pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnHide", function()
      if main and main.kodeStrata then main:SetFrameStrata(main.kodeStrata); main.kodeStrata = nil end
    end)
    if WorldMapFrame:IsShown() then main.kodeStrata = main:GetFrameStrata(); main:SetFrameStrata("MEDIUM") end
  end
  -- Menu lateral
  main.side = CreateFrame("Frame", nil, main)
  main.side:SetPoint("TOPLEFT", 14, -40)
  main.side:SetPoint("BOTTOMLEFT", 14, 14 + FOOT_H + 6)
  main.side:SetWidth(SIDE_W)
  main.sideBg = main.side:CreateTexture(nil, "BACKGROUND")
  main.sideBg:SetAllPoints()
  main.collapse = makeButton(main.side, "«", 22, 20)
  main.collapse:SetPoint("TOPRIGHT", -2, -2)
  main.collapse:SetScript("OnClick", function()
    ns.db.settings.menuCollapsed = not (ns.db.settings.menuCollapsed == true)
    layoutMain()
  end)
  main.menuTitle = main.side:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  main.menuTitle:SetPoint("TOPLEFT", 8, -6)
  main.menuTitle:SetText(T("MENÚ"))
  main.menuFrame = CreateFrame("Frame", nil, main.side)
  main.menuFrame:SetPoint("TOPLEFT", 0, -26)
  main.menuFrame:SetPoint("RIGHT", 0, 0)
  main.menuFrame:SetHeight(470)
  main.menu = {}
  main.menuAll = {} -- cabeceras y entradas, para recolocarlas si cambia el rol
  for _, m in ipairs(MENU) do
    do
      if m.head then
        local hfs = main.menuFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hfs:SetText(m.head:upper())
        main.menuAll[#main.menuAll + 1] = { head = true, w = hfs }
      else
        local b = CreateFrame("Button", nil, main.menuFrame)
        b:SetHeight(20)
        local it = { id = m[1], label = m[2], admin = m.admin, b = b }
        main.menuAll[#main.menuAll + 1] = { it = it, w = b, admin = m.admin }
        it.sel = b:CreateTexture(nil, "BACKGROUND"); it.sel:SetAllPoints(); it.sel:SetTexture("Interface\\Buttons\\WHITE8X8")
        it.mark = b:CreateTexture(nil, "BORDER"); it.mark:SetTexture("Interface\\Buttons\\WHITE8X8")
        it.mark:SetPoint("TOPLEFT"); it.mark:SetPoint("BOTTOMLEFT"); it.mark:SetWidth(3)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 1, 1, 0.08)
        it.icon = b:CreateTexture(nil, "ARTWORK"); it.icon:SetSize(16, 16); it.icon:SetPoint("LEFT", 8, 0)
        if m[3] == "CLASS" then
          local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[ns.me.class or ""]
          it.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
          if tc then it.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
        elseif m[3] == "COIN" then
          it.icon:SetTexture(ns.COIN_TEX)
        else
          it.icon:SetTexture(m[3]); it.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        it.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        it.text:SetPoint("LEFT", it.icon, "RIGHT", 7, 0)
        it.text:SetJustifyH("LEFT")
        b:SetScript("OnClick", function() openMenu(m[1]) end)
        main.menu[#main.menu + 1] = it
      end
    end
  end
  UI.layoutMenu()
  -- Barra fija abajo: tus datos, version instalada y sincronizar
  main.footer = CreateFrame("Frame", nil, main)
  main.footer:SetPoint("BOTTOMLEFT", 14, 12)
  main.footer:SetPoint("BOTTOMRIGHT", -14, 12)
  main.footer:SetHeight(FOOT_H)
  main.footBg = main.footer:CreateTexture(nil, "BACKGROUND")
  main.footBg:SetAllPoints()
  local sync = makeButton(main.footer, T("Sincronizar"), 110, 20)
  sync:SetPoint("RIGHT", -4, 0)
  sync:SetScript("OnClick", function() ns.Comm.helloAll(); ns.out(T("Sincronizando...")) end)
  main.errBtn = makeButton(main.footer, T("Errores"), 96, 20)
  main.errBtn:SetPoint("RIGHT", sync, "LEFT", -6, 0)
  main.errBtn:SetScript("OnClick", function() UI.showReport() end)
  main.errBtn:Hide()
  main.version = main.footer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  main.version:SetPoint("RIGHT", main.errBtn, "LEFT", -12, 0)
  main.status = main.footer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  main.status:SetPoint("LEFT", 10, 0)
  main.status:SetJustifyH("LEFT")
  if main.status.SetWordWrap then main.status:SetWordWrap(false) end
  main.warn = main.footer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  main.warn:SetPoint("LEFT", main.status, "RIGHT", 16, 0)
  main.warn:SetPoint("RIGHT", main.version, "LEFT", -12, 0)
  main.warn:SetJustifyH("LEFT")
  if main.warn.SetWordWrap then main.warn:SetWordWrap(false) end

  -- Zona de contenido
  main.content = CreateFrame("Frame", nil, main)
  main.content:SetPoint("TOPLEFT", main.side, "TOPRIGHT", 10, 0)
  main.content:SetPoint("BOTTOMRIGHT", -14, 14 + FOOT_H + 6)

  -- Barra de la seccion: titulo, facciones y filtros
  main.toolbar = CreateFrame("Frame", nil, main.content)
  main.toolbar:SetPoint("TOPLEFT", 0, 0)
  main.toolbar:SetPoint("TOPRIGHT", 0, 0)
  main.toolbar:SetHeight(26)
  main.viewTitle = main.toolbar:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  main.viewTitle:SetPoint("LEFT", 4, 0)
  main.factions = main.toolbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  main.factions:SetPoint("LEFT", main.viewTitle, "RIGHT", 16, 0)
  main.fOn = makeButton(main.toolbar, T("Conectados"), 92, 20)
  main.fOn:SetPoint("RIGHT", -4, 0)
  main.fOn:SetScript("OnClick", function() ns.db.settings.onlineOnly = true; refreshMain() end)
  main.fAll = makeButton(main.toolbar, T("Todos"), 70, 20)
  main.fAll:SetPoint("RIGHT", main.fOn, "LEFT", -4, 0)
  main.fAll:SetScript("OnClick", function() ns.db.settings.onlineOnly = false; refreshMain() end)
  main.fLabel = main.toolbar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  main.fLabel:SetPoint("RIGHT", main.fAll, "LEFT", -6, 0)
  main.fLabel:SetText(T("Mostrar:"))
  main.fAll:HookScript("OnShow", function() main.fLabel:Show() end)
  main.fAll:HookScript("OnHide", function() main.fLabel:Hide() end)
  main.fFac = {}
  local prevF
  for _, k in ipairs({ { "Horde", T("Horda") }, { "Alliance", T("Alianza") }, { "both", T("Ambas") } }) do
    local b = makeButton(main.toolbar, (k[1] == "both" and "" or ns.facIcon(k[1], 12)) .. k[2], 72, 20)
    if not prevF then b:SetPoint("RIGHT", main.fLabel, "LEFT", -12, 0) else b:SetPoint("RIGHT", prevF, "LEFT", -4, 0) end
    b:SetScript("OnClick", function() ns.db.settings.facFilter = k[1] ~= "both" and k[1] or nil; refreshMain() end)
    main.fFac[k[1]] = b
    prevF = b
  end

  list = CreateList(main.content, 930, 470, { rowH = 22, font = "GameFontHighlight", headFont = "GameFontNormal", stretch = true })
  UI._list = list -- (1.0.2) para las pruebas
  list.header:SetPoint("TOPLEFT", 0, -32)

  -- Resumen, estadisticas y logros
  if ns.Dash then
    main.dash = ns.Dash.build(main.content, 930)
    main.dash:SetPoint("TOPLEFT", 0, -32)
    main.stats = ns.Dash.buildStats(main.content, 930)
    main.stats:SetPoint("TOPLEFT", 0, -32)
    main.terrPanel = ns.Dash.buildTerritory(main.content, 930) -- (0.17.4) territorio visual
    main.terrPanel:SetPoint("TOPLEFT", 0, -32)
    -- (0.17.5) Rankings de mundo abierto y duelos: Alianza | Horda
    local rp = CreateFrame("Frame", nil, main.content)
    rp:SetPoint("TOPLEFT", 0, -32); rp:SetSize(930, 470)
    for i, fac in ipairs({ "Alliance", "Horde" }) do
      local x = (i - 1) * 470
      local head = rp:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
      head:SetPoint("TOPLEFT", x + 4, -2)
      head:SetText(ns.facIcon(fac, 20) .. (fac == "Alliance" and "|cff4a8cffALIANZA|r" or "|cffff4a4aHORDA|r"))
      local l = CreateList(rp, 460, 410, { rowH = 22, font = "GameFontHighlight", headFont = "GameFontNormal", stretch = true })
      l.header:SetPoint("TOPLEFT", x, -28)
      rp[fac] = l
    end
    rp:Hide()
    main.rankPanel = rp
  end
  main.achPanel = UI.buildAch(main.content)
  main.achPanel:SetPoint("TOPLEFT", 0, -32)
  main.commPanel = UI.buildCommunity(main.content)
  main.commPanel:SetPoint("TOPLEFT", 0, -32)

  -- Informacion: texto con desplazamiento
  main.info = CreateFrame("ScrollFrame", nil, main.content, T("UIPanelScrollFrameTemplate"))
  main.info:SetPoint("TOPLEFT", 0, -34)
  main.info:SetPoint("BOTTOMRIGHT", -26, 0)
  main.infoChild = CreateFrame("Frame", nil, main.info)
  main.infoChild:SetSize(900, 10)
  main.info:SetScrollChild(main.infoChild)
  main.infoText = main.infoChild:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  main.infoText:SetPoint("TOPLEFT", 4, -4)
  main.infoText:SetWidth(900)
  main.infoText:SetJustifyH("LEFT")
  if main.infoText.SetSpacing then main.infoText:SetSpacing(2) end
  main.info:Hide()

  layoutMain()
  main:SetScript("OnShow", function()
    refreshMain()
    if not UI.activeView and UI.checkNews then UI.checkNews() end
  end)
  ns.listen("ERRORS", function() if main:IsShown() then UI.updateMenu() end end)
end

function UI.toggle()
  if not ns.ready then ns.out(T("Todavía cargando...")); return end
  if not main then buildMain() end
  if main:IsShown() then
    main:Hide()
  else
    -- (0.17.4) siempre se abre en el Resumen (o en Comunidad si aun no estas en ninguna)
    if UI.activeView then UI.closeActiveView() end
    local start = (ns.Community and ns.Community.id()) and "dash" or "community"
    currentTab = start
    UI.menuSel = start
    main:Show()
  end
end

function UI.show()
  if not ns.ready then return end
  if not main then buildMain() end
  if not main:IsShown() then main:Show() end
end

---------------------------------------------------------------------------
-- Votos
---------------------------------------------------------------------------
function UI.vote(claimId, verdict, note)
  ns.Ledger.create("V", { claim = claimId, verdict = verdict, char = ns.me.char, lvl = ns.me.lvl, note = note })
  ns.out(verdict == "A" and T("Victoria aceptada.") or T("Victoria rechazada. Queda en disputa."))
end

StaticPopupDialogs["KODEPVP_REJECT"] = {
  text = T("¿Por qué rechazas la victoria de %s?"),
  button1 = T("Rechazar"),
  button2 = T("Cancelar"),
  hasEditBox = true,
  maxLetters = 80,
  OnAccept = function(self, data)
    local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
    local note = eb and eb:GetText() or ""
    if note == "" then note = T("sin motivo") end
    UI.vote(data, "R", note)
  end,
  EditBoxOnEnterPressed = function(self)
    local parent = self:GetParent()
    local which = parent.which
    if StaticPopupDialogs[which] and StaticPopupDialogs[which].OnAccept then
      StaticPopupDialogs[which].OnAccept(parent, parent.data)
    end
    parent:Hide()
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

function UI.askReject(claimId, who)
  StaticPopup_Show("KODEPVP_REJECT", who, nil, claimId)
end

---------------------------------------------------------------------------
-- Reclamar victoria
---------------------------------------------------------------------------
local claimFrame, claimList, claimSel = nil, nil, nil

local function claimCandidates()
  local res = ns.results
  local byTag = {}
  for tag, p in pairs(ns.db.players) do
    if tag ~= ns.me.tag and ns.knownRT(p.rt) and ns.Community.isMember(tag) then
      byTag[tag] = { tag = tag, char = p.char, lvl = p.lvl, class = p.class, seen = p.seen }
    end
  end
  -- Los jugadores vistos hace poco (objetivo, placas) tienen el nivel exacto
  if res then
    for _, s in pairs(ns.Detect.recentPlayers) do
      local tag = res.tagOf(s.char)
      if tag and tag ~= ns.me.tag then
        local c = byTag[tag] or { tag = tag }
        if not c.recent or s.ts > c.recent then
          c.char, c.lvl, c.class, c.recent = s.char, s.lvl or c.lvl, s.class, s.ts
          if s.fac and s.fac ~= "" then c.fac = s.fac end
          c.seen = math.max(c.seen or 0, s.ts)
        end
        byTag[tag] = c
      end
    end
    for _, s in ipairs(res.ranking) do
      if s.tag ~= ns.me.tag and not byTag[s.tag] then byTag[s.tag] = { tag = s.tag, char = s.char } end
    end
  end
  local out = {}
  for _, c in pairs(byTag) do
    -- Solo jugadores de la otra faccion (si la conocemos)
    local fac = c.fac or (ns.db.players[c.tag] and ns.db.players[c.tag].fac)
    if not fac and res then
      for _, x in pairs(res.chars) do if x.tag == c.tag and x.fac then fac = x.fac end end
    end
    -- (si no sabemos su faccion, no se puede reclamar)
    if fac and fac ~= "" and fac ~= ns.me.fac then out[#out + 1] = c end
  end
  table.sort(out, function(a, b) return (a.seen or 0) > (b.seen or 0) end)
  return out
end

local function refreshClaim()
  if not claimFrame or not claimFrame:IsShown() then return end
  local data = {}
  for _, c in ipairs(claimCandidates()) do
    data[#data + 1] = {
      cols = { ns.short(c.tag), classColored(c.char and ns.fullName(c.char) or "?", c.class), ns.S(c.lvl), c.recent and (T("|cff40ff40visto ") .. ago(c.recent) .. "|r") or ago(c.seen) },
      selected = claimSel and claimSel.tag == c.tag,
      onClick = function() claimSel = c; refreshClaim() end,
    }
  end
  claimList:SetData({ { T("Jugador"), 110 }, { T("Personaje"), 150 }, { T("Nv"), 35 }, { T("Visto"), 105 } }, data)
  claimFrame.ok:SetEnabled(claimSel ~= nil)
end

-- Reclamar sobre el objetivo seleccionado (por si lo acabas de matar y no ha contado).
-- Devuelve true si habia un jugador de objetivo (se haya podido reclamar o no).
function UI.claimTarget()
  local s = ns.Detect and ns.Detect.snapshot and ns.Detect.snapshot("target")
  if not s then return false end
  local name = ns.fullName(s.char)
  if s.fac == "" or s.fac == ns.me.fac then
    ns.out(T("|cffff6060No puedes reclamar sobre ") .. name .. T(": solo jugadores de la otra facción.|r"))
    return true
  end
  local res = ns.results
  local tag = res and res.tagOf(s.char)
  if not tag or tag == ns.me.tag then
    ns.out("|cffff6060" .. name .. T(" no tiene KODE PvP: no se puede reclamar.|r"))
    return true
  end
  for _, c in ipairs(res.myClaims or {}) do
    if c.victim == tag and ns.now() - c.claim.ts < 600 and c.status ~= "void" then
      ns.out(T("Ya has reclamado una victoria sobre ") .. name .. T(" hace menos de 10 minutos."))
      return true
    end
  end
  ns.Ledger.create("M", {
    vtag = tag, vchar = s.char, vlvl = s.lvl, how = "world",
    char = ns.me.char, lvl = ns.me.lvl, fac = ns.me.fac,
  })
  ns.out(T("Reclamación enviada contra |cffffff00") .. name .. "|r (" .. ns.short(tag) .. T("). Le llegará en cuanto coincidáis conectados."))
  return true
end

function UI.openClaim()
  if not ns.ready then return end
  -- Con un jugador de objetivo se reclama directamente sobre el
  if UI.claimTarget() then return end
  if not claimFrame then
    claimFrame = makeWindow("KodePvPClaimFrame", 460, 410, T("Reclamar victoria en mundo abierto"), "DIALOG")
    local info = claimFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOP", 0, -42)
    info:SetWidth(400)
    info:SetText(T("Solo jugadores de la otra facción, y solo si el juego no lo ha detectado.\nConsejo: con el enemigo de objetivo se reclama directamente.\nEl vencido podrá aceptarlo o rechazarlo; si no responde en 24 h, cuenta."))
    claimList = CreateList(claimFrame, 400, 230)
    claimList.header:SetPoint("TOPLEFT", 22, -86)
    claimFrame.ok = makeButton(claimFrame, T("Reclamar"), 120)
    claimFrame.ok:SetPoint("BOTTOMRIGHT", claimFrame, "BOTTOM", -4, 18)
    claimFrame.ok:SetScript("OnClick", function()
      if not claimSel then return end
      ns.Ledger.create("M", {
        vtag = claimSel.tag, vchar = claimSel.char, vlvl = claimSel.lvl, how = "world",
        char = ns.me.char, lvl = ns.me.lvl, fac = ns.me.fac,
      })
      ns.out(T("Reclamación enviada contra |cffffff00") .. ns.short(claimSel.tag) .. T("|r. Le llegará en cuanto coincidáis conectados."))
      claimFrame:Hide()
    end)
    local cancel = makeButton(claimFrame, T("Cancelar"), 120)
    cancel:SetPoint("BOTTOMLEFT", claimFrame, "BOTTOM", 4, 18)
    cancel:SetScript("OnClick", function() claimFrame:Hide() end)
    claimFrame:SetScript("OnShow", refreshClaim)
  end
  claimSel = nil
  claimFrame:Show()
  claimFrame:Raise()
  refreshClaim()
end

---------------------------------------------------------------------------
-- Boton del minimapa
---------------------------------------------------------------------------
local mm
-- Colocacion en el borde, igual que el resto de addons (LibDBIcon): segun el
-- tamano real del minimapa y su forma (redondo, cuadrado...).
local MM_SHAPES = {
  ["ROUND"] = { true, true, true, true }, ["SQUARE"] = { false, false, false, false },
  ["CORNER-TOPLEFT"] = { false, false, false, true }, ["CORNER-TOPRIGHT"] = { false, false, true, false },
  ["CORNER-BOTTOMLEFT"] = { false, true, false, false }, ["CORNER-BOTTOMRIGHT"] = { true, false, false, false },
  ["SIDE-LEFT"] = { false, true, false, true }, ["SIDE-RIGHT"] = { true, false, true, false },
  ["SIDE-TOP"] = { false, false, true, true }, ["SIDE-BOTTOM"] = { true, true, false, false },
  ["TRICORNER-TOPLEFT"] = { false, true, true, true }, ["TRICORNER-TOPRIGHT"] = { true, false, true, true },
  ["TRICORNER-BOTTOMLEFT"] = { true, true, false, true }, ["TRICORNER-BOTTOMRIGHT"] = { true, true, true, false },
}
local MM_EDGE = 5 -- separacion respecto al borde (como LibDBIcon)
local function placeMinimap()
  local a = math.rad(ns.db.settings.minimapAngle or 200)
  local x, y = math.cos(a), math.sin(a)
  local q = 1
  if x < 0 then q = q + 1 end
  if y > 0 then q = q + 2 end
  local okS, shape = ns.try(GetMinimapShape)
  local quad = MM_SHAPES[okS and shape or "ROUND"] or MM_SHAPES.ROUND
  local mw, mh = Minimap:GetWidth() or 140, Minimap:GetHeight() or 140
  if mw <= 0 then mw = 140 end
  if mh <= 0 then mh = 140 end
  local w, h = mw / 2 + MM_EDGE, mh / 2 + MM_EDGE
  if quad[q] then
    x, y = x * w, y * h
  else
    local dw, dh = math.sqrt(2 * w * w) - 10, math.sqrt(2 * h * h) - 10
    x = math.max(-w, math.min(x * dw, w))
    y = math.max(-h, math.min(y * dh, h))
  end
  mm:ClearAllPoints()
  mm:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function UI.setMinimapButton(show)
  ns.db.settings.hideMinimap = not show
  if UI.ldbIcon then
    ns.db.settings.ldbIcon.hide = not show
    pcall(show and UI.ldbIcon.Show or UI.ldbIcon.Hide, UI.ldbIcon, "KodePvP")
    return
  end
  if mm then if show then mm:Show(); placeMinimap() else mm:Hide() end end
end

-- Contenido del tooltip del boton (propio o de LibDBIcon)
local function minimapTooltip(tt)
  tt:AddLine(T("KODE PvP"))
  local res = ns.results
  if res then
    local mine = res.standings[ns.me.tag]
    tt:AddLine(ns.Rules.rankOf(mine and mine.world.points or 0), 1, 0.82, 0)
    tt:AddLine(string.format(T("Mundo abierto: %.1f puntos"), mine and mine.world.points or 0), 1, 1, 1)
    tt:AddLine(string.format(T("Duelos: %.1f puntos"), mine and mine.duel.points or 0), 1, 1, 1)
    tt:AddLine(string.format(T("Monedas: %d"), ns.Economy and ns.Economy.balance() or 0), 1, 0.82, 0)
    if #res.toAnswer > 0 then tt:AddLine(#res.toAnswer .. T(" reclamación(es) por responder"), 1, 0.82, 0) end
  end
  tt:AddLine(T("Clic: abrir o cerrar KODE PvP"), 0.7, 0.7, 0.7)
end

-- Clic en el boton del minimapa: abre (o cierra) KODE PvP en la pantalla Comunidad
local function minimapClick(btn)
  UI.toggle()
end

-- Si hay LibDBIcon cargada (la traen muchos addons, p. ej. Questie), el boton es el
-- estandar: asi lo reconocen los addons que ordenan los botones del minimapa
-- LibDataBroker va incluida en el addon (barras como Titan o ChocolateBar ven el
-- lanzador); LibDBIcon se incluye en el paquete de CurseForge o la trae otro addon
local function tryLibDBIcon()
  local LS = _G.LibStub
  if type(LS) ~= "table" and type(LS) ~= "function" then return false end
  local okA, ldb = pcall(LS, T("LibDataBroker-1.1"), true)
  if not (okA and ldb) then return false end
  local obj = UI.ldbObject
  if not obj then
    local okO, o = pcall(ldb.NewDataObject, ldb, "KodePvP", {
      type = "launcher", text = T("KODE PvP"), icon = ns.COIN_TEX,
      OnClick = function(_, btn) minimapClick(btn) end,
      OnTooltipShow = function(tt) minimapTooltip(tt) end,
    })
    if not okO or not o then return false end
    UI.ldbObject = o
    obj = o
  end
  local okB, icon = pcall(LS, T("LibDBIcon-1.0"), true)
  if not (okB and icon) then return false end
  local st = ns.db.settings
  st.ldbIcon = st.ldbIcon or { hide = st.hideMinimap == true }
  local okR = pcall(icon.Register, icon, "KodePvP", obj, st.ldbIcon)
  if not okR then return false end
  UI.ldbIcon = icon
  return true
end

-- Compartimento de addons del juego (si existe): mismo clic que el boton
function KodePvP_Compartment(addonName, btn)
  minimapClick(btn)
end

local function buildMinimap()
  if not Minimap then return end
  if tryLibDBIcon() then return end
  mm = CreateFrame("Button", "KodePvPMinimapButton", Minimap)
  mm:SetSize(31, 31)
  mm:SetFrameStrata("MEDIUM")
  mm:SetFrameLevel(8)
  mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local icon = mm:CreateTexture(nil, "BACKGROUND")
  icon:SetSize(20, 20)
  icon:SetTexture(ns.COIN_TEX)
  icon:SetPoint("TOPLEFT", 6, -5)
  local border = mm:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetPoint("TOPLEFT")
  mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  mm:RegisterForDrag("LeftButton")
  mm:SetScript("OnClick", function(_, btn) minimapClick(btn) end)
  mm:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
      ns.db.settings.minimapAngle = math.deg(atan2(py / s - my, px / s - mx))
      placeMinimap()
    end)
  end)
  mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  mm:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    minimapTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  mm:SetScript("OnLeave", function() GameTooltip:Hide() end)
  placeMinimap()
  -- si el minimapa cambia de tamano (otros addons, escala), se recoloca
  pcall(Minimap.HookScript, Minimap, "OnSizeChanged", function() if mm then placeMinimap() end end)
  if ns.db.settings.hideMinimap then mm:Hide() end
end

---------------------------------------------------------------------------
-- Informe de diagnostico (copiable)
---------------------------------------------------------------------------
local report
local function buildReport()
  local L = {}
  local function add(s) L[#L + 1] = s end
  local me = ns.me
  local to = ns.errorReportTo and ns.errorReportTo()
  add(T(">> Copia todo este texto (Ctrl+A y Ctrl+C) y ") .. (to and (T("envíaselo a ") .. to .. T(", el administrador de tu comunidad, por Battle.net o Discord.")) or T("guárdalo para revisarlo.")))
  add("")
  add(T("KODE PvP ") .. ns.VERSION .. T(" (protocolo ") .. ns.PROTO .. T(", reglas ") .. ns.RULES .. ")")
  add(T("Yo: ") .. ns.S(me.tag) .. " | " .. ns.S(me.char) .. T(" nivel ") .. ns.S(me.lvl) .. " " .. ns.S(me.class) .. " " .. ns.S(me.fac))
  local friends = ns.Comm.friends()
  local names = {}
  for _, f in ipairs(friends) do names[#names + 1] = f.char end
  add(T("Amigos de Battle.net en Forever: ") .. #friends .. " (" .. table.concat(names, ", ") .. ")")
  local peers = {}
  for id, p in pairs(ns.Comm.peers) do peers[#peers + 1] = p.tag .. T(" (bnet, ") .. ago(p.last) .. ")" end
  for tag, p in pairs(ns.Comm.bpeers) do peers[#peers + 1] = tag .. " (" .. (p.via == "CH" and "canal" or "hermandad") .. ", " .. ago(p.last) .. ")" end
  add(T("Canal oculto: ") .. (ns.Comm.channelId() and (T("unido (") .. ns.Comm.channelId() .. ")") or "no"))
  add(T("Con el addon: ") .. table.concat(peers, ", "))
  add(T("Registros: ") .. ns.Ledger.count() .. T(" | Vector: ") .. ns.Ledger.vvString())
  add(T("Historial de posicion: ") .. #ns.db.pos .. T(" muestras | Muertes locales: ") .. #ns.db.localDeaths)
  if ns.missingEvents then add(T("Eventos inexistentes: ") .. table.concat(ns.missingEvents, ", ")) end
  local res = ns.results
  if res then
    add(T("Victorias: ") .. #res.victories .. T(" | Por responder: ") .. #res.toAnswer)
    for _, s in ipairs(res.rankWorld) do
      add(string.format(T("  %s mundo %.1f pts %dV %dD | duelos %.1f pts %dV %dD"), s.tag,
        s.world.points, s.world.wins, s.world.losses, s.duel.points, s.duel.wins, s.duel.losses))
    end
  end
  add("")
  add(T("== ERRORES (") .. #(ns.db.errors or {}) .. ") ==")
  for _, e in ipairs(ns.db.errors or {}) do
    add(string.format(T("[%s] v%s x%d  %s"), date("%d/%m %H:%M", e.ts or 0), ns.S(e.ver), e.count or 1, ns.S(e.msg)))
    if e.stack then add("    " .. e.stack:gsub(T("\n"), T("\n    "))) end
  end
  if #(ns.db.errors or {}) == 0 then add(T("Ninguno.")) end
  add("")
  add(T("== REGISTRO =="))
  for _, line in ipairs(ns.db.debug) do add(line) end
  return table.concat(L, T("\n"))
end

function UI.showReport()
  if not report then
    report = makeWindow("KodePvPReportFrame", 700, 460, T("KODE PvP - Diagnóstico (Ctrl+A, Ctrl+C)"), "DIALOG")
    local sf = CreateFrame("ScrollFrame", nil, report, T("UIPanelScrollFrameTemplate"))
    sf:SetPoint("TOPLEFT", 18, -44)
    sf:SetPoint("BOTTOMRIGHT", -36, 20)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetMaxLetters(0)
    eb:SetFontObject(ChatFontNormal)
    eb:SetWidth(630)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function() report:Hide() end)
    sf:SetScrollChild(eb)
    report.eb = eb
  end
  report.eb:SetText(buildReport())
  ns.newErrors = 0
  report:Show()
  report:Raise()
  report.eb:SetFocus()
  report.eb:HighlightText()
end


---------------------------------------------------------------------------
-- Compartir
---------------------------------------------------------------------------
local shareFrame
function UI.openShare()
  if not ns.ready then return end
  if not shareFrame then
    shareFrame = makeWindow("KodePvPShareFrame", 560, 230, T("Compartir mis estadísticas"), "DIALOG")
    local info = shareFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("TOP", 0, -42)
    info:SetText(T("Pulsa dónde quieres publicarlo, o copia el texto (Ctrl+A, Ctrl+C) para Discord o WhatsApp."))
    local eb = CreateFrame("EditBox", nil, shareFrame, "InputBoxTemplate")
    eb:SetSize(500, 22)
    eb:SetPoint("TOP", 0, -70)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEscapePressed", function() shareFrame:Hide() end)
    shareFrame.eb = eb
    local targets = {
      { T("Hermandad"), "GUILD" }, { T("Grupo"), "PARTY" }, { T("Banda"), "RAID" },
      { T("Decir"), "SAY" }, { T("Gritar"), "YELL" }, { T("General"), "CHANNEL", 1 },
    }
    for i, t in ipairs(targets) do
      local b = makeButton(shareFrame, t[1], 160)
      local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
      b:SetPoint("TOPLEFT", 30 + col * 168, -108 - row * 30)
      b:SetScript("OnClick", function() ns.Announce.shareTo(t[2], t[3]); shareFrame:Hide() end)
    end
  end
  shareFrame.eb:SetText(ns.Announce.summaryText())
  shareFrame:Show()
  shareFrame:Raise()
end

---------------------------------------------------------------------------
-- Salon de la fama
---------------------------------------------------------------------------
local hallFrame, hallList
local function refreshHall()
  if not hallFrame or not hallFrame:IsShown() or not ns.results then return end
  local data = {}
  local hall = ns.results.hall or {}
  if #hall == 0 then
    data[#data + 1] = { wide = true, cols = { T("Todavía no ha terminado ninguna temporada. Aquí aparecerán los tres primeros de cada una.") } }
  end
  local medals = { "|cffffd1001.º|r", "|cffc0c0c02.º|r", "|cffcd7f323.º|r" }
  for _, h in ipairs(hall) do
    data[#data + 1] = { wide = true, section = true,
      cols = { "|cffffd100" .. h.name .. "|r  |cffaaaaaa(" .. (h.start > 0 and fmtDate(h.start) or T("inicio")) .. " - " .. fmtDate(h.finish) .. T(")|r") } }
    for _, kind in ipairs({ "world", "duel" }) do
      local parts = {}
      for i, e in ipairs(h[kind]) do parts[#parts + 1] = medals[i] .. " " .. ns.short(e.tag) .. " (" .. ns.Rules.num(e.points) .. ")" end
      data[#data + 1] = { wide = true, cols = { (kind == "world" and T("Mundo abierto: ") or T("Duelos: ")) .. (#parts > 0 and table.concat(parts, "   ") or "-") } }
    end
  end
  hallList:SetData({ { "", 520 } }, data)
end

function UI.openHall()
  if not ns.ready then return end
  if not hallFrame then
    hallFrame = makeWindow("KodePvPHallFrame", 580, 400, T("Salón de la fama"), "DIALOG")
    hallList = CreateList(hallFrame, 530, 300)
    hallList.header:SetPoint("TOPLEFT", 22, -44)
    hallFrame:SetScript("OnShow", refreshHall)
  end
  hallFrame:Show()
  hallFrame:Raise()
  refreshHall()
end

---------------------------------------------------------------------------
-- Opciones
---------------------------------------------------------------------------
local optFrame
local function settingsCheck(parent, x, y, label, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, T("UICheckButtonTemplate"))
  cb:SetSize(24, 24)
  cb:SetPoint("TOPLEFT", x, y)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  fs:SetText(label)
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  parent.checks[#parent.checks + 1] = { cb = cb, get = get }
  return cb
end

function UI.openOptions()
  if not ns.ready then return end
  if not optFrame then
    local st = ns.db.settings
    local an = ns.Announce.cfg()
    optFrame = makeWindow("KodePvPOptionsFrame", 560, 1230, T("KODE PvP · Opciones"), "DIALOG")
    optFrame.checks = {}
    local y = -44
    local function header(text)
      local fs = optFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
      fs:SetPoint("TOPLEFT", 24, y)
      fs:SetText(text)
      y = y - 22
    end
    local function on(key) return function() return st[key] ~= false end end
    local function seton(key, after) return function(v) st[key] = v; if after then after(v) end end end

    -- (1.0.2) Idioma: ingles por defecto, castellano como 2.a opcion (al recargar)
    header("Language / Idioma")
    optFrame.langBtns = {}
    for i, l in ipairs({ { "en", "English" }, { "es", "Español" } }) do
      local b = makeButton(optFrame, l[2], 120)
      b:SetPoint("TOPLEFT", 26 + (i - 1) * 126, y)
      b:SetScript("OnClick", function()
        st.lang = l[1]
        for id, bb in pairs(optFrame.langBtns) do ns.Theme.select(bb, id == l[1]) end
        if l[1] ~= ns.lang then StaticPopup_Show("KODEPVP_RELOAD_LANG") end
      end)
      optFrame.langBtns[l[1]] = b
    end
    local lh = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lh:SetPoint("TOPLEFT", 26 + 2 * 126 + 8, y - 5)
    lh:SetText("|cff999999" .. T("Se aplica al recargar la interfaz (/reload).") .. "|r")
    y = y - 34

    header(T("Apariencia (solo para ti)"))
    optFrame.themeBtns = {}
    for i, th in ipairs(ns.Theme.LIST) do
      local b = makeButton(optFrame, th.name, 120)
      b:SetPoint("TOPLEFT", 26 + (i - 1) * 126, y)
      b:SetScript("OnClick", function()
        ns.Theme.set(th.id)
        for id, bb in pairs(optFrame.themeBtns) do ns.Theme.select(bb, id == th.id) end
      end)
      optFrame.themeBtns[th.id] = b
    end
    y = y - 30
    local la = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    la:SetPoint("TOPLEFT", 30, y - 4)
    la:SetText(T("Opacidad del fondo de las ventanas:"))
    local minus = makeButton(optFrame, "-", 26)
    minus:SetPoint("LEFT", la, "RIGHT", 12, 0)
    optFrame.alphaText = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    optFrame.alphaText:SetPoint("LEFT", minus, "RIGHT", 10, 0)
    optFrame.alphaText:SetWidth(44)
    local plus = makeButton(optFrame, "+", 26)
    plus:SetPoint("LEFT", optFrame.alphaText, "RIGHT", 6, 0)
    local function showAlpha() optFrame.alphaText:SetText(math.floor(ns.Theme.alpha() * 100 + 0.5) .. " %") end
    minus:SetScript("OnClick", function() ns.Theme.setAlpha(ns.Theme.alpha() - 0.05); showAlpha() end)
    plus:SetScript("OnClick", function() ns.Theme.setAlpha(ns.Theme.alpha() + 0.05); showAlpha() end)
    optFrame.showAlpha = showAlpha
    y = y - 34

    header(T("Tipo de reino (PvP y PvE son comunidades separadas)"))
    -- (0.17.3) solo informativo: lo marca el reino, no se elige
    local rtLabel = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    local function showRT()
      local how
      if ns.realmTypeFromName() then how = T("por el nombre del reino")
      elseif ns.me.key and ns.db.rtChar[ns.me.key] then how = T("detectado en zona en disputa")
      else how = T("sin detectar aún: se confirmará al entrar en una zona en disputa") end
      rtLabel:SetText(T("Juegas en un reino |cffffd100") .. (ns.me.rt == "pve" and "PvE" or "PvP") .. "|r (" .. how .. T("). No se puede cambiar: lo marca el reino."))
    end
    rtLabel:SetPoint("TOPLEFT", 30, y - 5)
    optFrame.showRT = showRT
    y = y - 34

    -- (0.17.3) Mensajes automaticos en el chat: cada tipo con su interruptor y, los que
    -- se repiten, cada cuantos segundos como minimo
    header(T("Mensajes en el chat"))
    st.msg = st.msg or {}
    st.msgEvery = st.msgEvery or {}
    settingsCheck(optFrame, 30, y, T("|cffffd100Modo silencioso: ningún mensaje automático|r"), function() return st.msgSilent == true end,
      function(v) st.msgSilent = v or nil end); y = y - 26
    for i, m in ipairs(ns.MSG) do
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      local x, yy = 30 + col * 370, y - row * 24
      local id = m[1]
      settingsCheck(optFrame, x, yy, m[2], function() return st.msg[id] ~= false end, function(v) st.msg[id] = v and nil or false end)
      if m[3] then
        local e = CreateFrame("EditBox", nil, optFrame, "InputBoxTemplate")
        e:SetSize(44, 18)
        e:SetPoint("TOPLEFT", x + 290, yy - 2)
        e:SetAutoFocus(false)
        e:SetText(tostring(ns.msgEvery(id)))
        e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        e:SetScript("OnEditFocusLost", function(self)
          local n = tonumber(self:GetText())
          if n and n >= 0 then st.msgEvery[id] = math.floor(n) end
          self:SetText(tostring(ns.msgEvery(id)))
        end)
        local sl = optFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sl:SetPoint("LEFT", e, "RIGHT", 3, 0)
        sl:SetText("s")
        optFrame.msgEvery = optFrame.msgEvery or {}
        optFrame.msgEvery[id] = e
      end
    end
    y = y - math.ceil(#ns.MSG / 2) * 24 - 4
    local mh = optFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    mh:SetPoint("TOPLEFT", 34, y)
    mh:SetWidth(720); mh:SetJustifyH("LEFT")
    mh:SetText(T("Los segundos son el tiempo mínimo entre dos avisos del mismo tipo (0 = siempre). Lo que sale al hacer tú algo (comprar, unirte...) se muestra siempre. Los avisos de muertes de otros se configuran más abajo."))
    y = y - 34

    header(T("Sincronización"))
    settingsCheck(optFrame, 30, y, T("Canal oculto de la comunidad (sin tener que ser amigos)"), on("syncChannel"), seton("syncChannel", function(v)
      if v then ns.Comm.joinChannel() else ns.Comm.leaveChannel() end end)); y = y - 24
    settingsCheck(optFrame, 30, y, T("Hermandad"), on("syncGuild"), seton("syncGuild")); y = y - 30

    header(T("Mapa y radar"))
    optFrame.posNote = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    optFrame.posNote:SetPoint("TOPLEFT", 160, y + 20)
    settingsCheck(optFrame, 30, y, T("Compartir mi posición"), function() return (st.sharePos or "exact") ~= "off" end,
      function(v) if v then st.sharePos = (st.sharePosZone and "zone" or "exact") else st.sharePos = "off" end end)
    settingsCheck(optFrame, 290, y, T("Solo la zona, no el punto exacto"), function() return st.sharePos == "zone" end,
      function(v) st.sharePosZone = v; if st.sharePos ~= "off" then st.sharePos = v and "zone" or "exact" end end); y = y - 24
    settingsCheck(optFrame, 30, y, T("Compartir los enemigos que veo"), on("shareSightings"), seton("shareSightings"))
    settingsCheck(optFrame, 290, y, T("Mostrar aliados y enemigos en el mapa"), on("mapPins"), seton("mapPins")); y = y - 24
    settingsCheck(optFrame, 30, y, T("Nombres junto a los puntos del mapa"), on("mapNames"), seton("mapNames"))
    settingsCheck(optFrame, 290, y, T("Jugadores cercanos en el minimapa"), on("minimapPins"), seton("minimapPins")); y = y - 24
    settingsCheck(optFrame, 30, y, T("Detectar capas (marcar \"otra capa\")"), on("layers"), seton("layers", function() ns.fire("RADAR_UPDATE") end))
    y = y - 30

    header(T("Avisos de muertes (de todos los jugadores con KODE PvP)"))
    local kf = ns.Announce.feedCfg()
    for i, e in ipairs(ns.Announce.FEED) do
      settingsCheck(optFrame, 30 + (i - 1) * 170, y, e[2], function() return kf[e[1]] == true end, function(v) kf[e[1]] = v end)
    end
    y = y - 24
    for i, e in ipairs(ns.Announce.FEED_HOW) do
      settingsCheck(optFrame, 30 + (i - 1) * 170, y, e[2], function() return kf[e[1]] == true end, function(v) kf[e[1]] = v end)
    end
    y = y - 30

    header(T("Ranking global"))
    settingsCheck(optFrame, 30, y, T("Salir en el ranking global (todos los que tienen el addon, sin tu BattleTag)"), function() return st.globalShare ~= false end,
      function(v) st.globalShare = v and nil or false; if v and ns.Global then ns.Global.publish(true) end end); y = y - 30

    header(T("Privacidad y tooltip"))
    settingsCheck(optFrame, 30, y, T("Compartir mis estadísticas personales"), on("shareStats"), seton("shareStats"))
    settingsCheck(optFrame, 290, y, T("Mostrar el botón del minimapa"), function() return not st.hideMinimap end,
      function(v) UI.setMinimapButton(v) end); y = y - 24
    settingsCheck(optFrame, 30, y, T("Mostrar KODE PvP en el tooltip de los jugadores"), on("tooltip"), seton("tooltip")); y = y - 30

    header(T("Lista de matar a la vista"))
    settingsCheck(optFrame, 30, y, T("Añadir automáticamente a quien me mata"), on("kosAuto"), seton("kosAuto")); y = y - 24
    settingsCheck(optFrame, 30, y, T("Avisar cuando esté cerca"), on("kosAlert"), seton("kosAlert"))
    settingsCheck(optFrame, 290, y, T("Con sonido"), on("kosSound"), seton("kosSound")); y = y - 30

    header(T("Anuncios en el chat (los verá quien no tenga el addon)"))
    settingsCheck(optFrame, 30, y, T("Activar anuncios"), function() return an.on end, function(v) an.on = v end); y = y - 26
    local cy = y
    for i, c in ipairs(ns.Announce.CHANNELS) do
      settingsCheck(optFrame, 30 + (i - 1) * 120, cy, c[2], function() return an.ch[c[1]] == true end, function(v) an.ch[c[1]] = v end)
    end
    y = y - 30
    local fs = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", 30, y)
    fs:SetText(T("Qué anunciar:"))
    y = y - 20
    for i, e in ipairs(ns.Announce.EVENTS) do
      local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
      settingsCheck(optFrame, 30 + col * 250, y - row * 24, e[2], function() return an.ev[e[1]] == true end, function(v) an.ev[e[1]] = v end)
    end
    y = y - math.ceil(#ns.Announce.EVENTS / 2) * 24 - 6
    local l = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", 34, y - 4)
    l:SetText(T("Anunciar la racha cada"))
    local eb = CreateFrame("EditBox", nil, optFrame, "InputBoxTemplate")
    eb:SetSize(40, 20)
    eb:SetPoint("LEFT", l, "RIGHT", 10, 0)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", function(self)
      local n = tonumber(self:GetText())
      if n and n >= 2 then an.streakN = math.floor(n) end
      self:SetText(tostring(an.streakN))
    end)
    optFrame.streak = eb
    local l2 = optFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    l2:SetPoint("LEFT", eb, "RIGHT", 6, 0)
    l2:SetText("asesinatos")
    local note = optFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOM", 0, 20)
    note:SetWidth(480)
    note:SetText(T("Máximo 3 anuncios por minuto. Para decir, gritar o canales públicos usa el botón Compartir."))
    optFrame:SetScript("OnShow", function()
      for _, c in ipairs(optFrame.checks) do c.cb:SetChecked(c.get() and true or false) end
      for id, bb in pairs(optFrame.themeBtns) do ns.Theme.select(bb, id == ns.Theme.current().id) end
      if optFrame.langBtns then for id, bb in pairs(optFrame.langBtns) do ns.Theme.select(bb, id == (ns.db.settings.lang == "es" and "es" or "en")) end end
      optFrame.showAlpha()
      optFrame.showRT()
      local forced, all = ns.cfg("posForce") == 1, ns.cfg("posAll") == 1
      optFrame.posNote:SetText("|cffffd100" .. (forced and T("El administrador obliga a compartir la posición exacta") or "") ..
        (forced and all and " " or "") .. (all and T("(también con el enemigo)") or "") .. "|r")
      optFrame.streak:SetText(tostring(an.streakN))
      for id, e in pairs(optFrame.msgEvery or {}) do e:SetText(tostring(ns.msgEvery(id))) end
    end)
  end
  optFrame:Show()
  optFrame:Raise()
end

---------------------------------------------------------------------------
-- Comandos y arranque
---------------------------------------------------------------------------
SLASH_KODEPVP1 = T("/kpvp")
SlashCmdList["KODEPVP"] = function(arg)
  local raw = ((arg or ""):gsub("^%s+", ""):gsub("%s+$", ""))
  arg = raw:lower()
  -- (1.0.2) comandos en ingles
  local ALIAS = { claim = "reclamar", options = "opciones", share = "compartir", fame = "fama", hall = "fama",
    shop = "tienda", point = "punto", points = "puntos", territory = "territorio", layer = "capa", minimap = "minimapa" }
  arg = ALIAS[arg] or arg
  if arg == "" then UI.toggle()
  elseif arg == "reclamar" then UI.openClaim()
  elseif arg == "info" then
    if not main then UI.toggle() elseif not main:IsShown() then main:Show() end
    UI.setTab("info")
  elseif arg == "sync" then ns.Comm.helloAll(); ns.out(T("Sincronizando..."))
  elseif arg == "diag" then UI.showReport()
  elseif arg == "debug" then
    ns.db.settings.debug = not ns.db.settings.debug
    ns.out(T("Mensajes de depuración ") .. (ns.db.settings.debug and T("activados") or T("desactivados")))
  elseif arg == "opciones" then UI.openOptions()
  elseif arg == "compartir" then UI.openShare()
  elseif arg == "fama" then UI.openHall()
  elseif arg == "tienda" then if ns.Shop then ns.Shop.toggle() end
  elseif arg == "punto" or arg == "puntos" then
    ns.Radar.territoryStatus(true)
  elseif arg == "territorio" then
    if not main then UI.toggle() elseif not main:IsShown() then main:Show() end
    UI.setTab("territory")
  elseif arg == "personal" then
    if not main then UI.toggle() elseif not main:IsShown() then main:Show() end
    UI.setTab("personal")
  elseif arg:match("^kos") then
    local name = raw:match("^%S+%s+(.+)$")
    if name then
      ns.Personal.kosAdd(name)
      ns.out(T("Añadido a tu lista de matar a la vista: ") .. name)
    else
      local okE, ex = ns.try(UnitExists, "target")
      local okP, isP = ns.try(UnitIsPlayer, "target")
      if okE and ns.isTrue(ex) and okP and ns.isTrue(isP) then
        local _, n, r = ns.try(UnitName, "target")
        n, r = ns.S(n), ns.S(r)
        if n == "" then ns.out(T("Selecciona primero a un jugador enemigo.")) return end
        local char = (r ~= "") and (n .. "-" .. r) or n
        local _, _, cls = ns.try(UnitClass, "target")
        local _, lv = ns.try(UnitLevel, "target")
        local _, fc = ns.try(UnitFactionGroup, "target")
        ns.Personal.kosAdd(char, { class = ns.S(cls), lvl = tonumber(ns.S(lv)), fac = ns.S(fc) })
        ns.out(T("Añadido a tu lista de matar a la vista: ") .. char)
      else
        ns.out(T("Selecciona a un jugador o escribe /kpvp kos Nombre"))
      end
    end
  elseif arg == "admin" then
    if ns.isAdmin() and ns.Admin then ns.Admin.show() else ns.out(T("Solo el administrador puede abrir esta ventana.")) end
  elseif arg == "capa" then
    ns.Radar.joinLayers()
  elseif arg == "minimapa" then
    UI.setMinimapButton(ns.db.settings.hideMinimap == true)
  else
    ns.out(T("/kpvp · info · personal · territorio · punto · tienda · kos [nombre] · reclamar · compartir · fama · opciones · sync · capa · diag · debug · minimapa") .. (ns.isAdmin() and T(" · admin") or ""))
  end
end

ns.listen("READY", function()
  buildMinimap()
  ns.out(T("Cargado. Escribe |cffffff00/kpvp|r o usa el botón del minimapa."))
end)
ns.listen("RESULTS", function()
  refreshMain()
  refreshClaim()
end)
ns.listen("PRESENCE", refreshMain)
ns.listen("INVITES", function() if currentTab == "community" then refreshMain() end end)
ns.listen("P_UPDATE", refreshMain)
ns.listen("THEME", function() refreshMain(); refreshClaim(); refreshHall() end)
ns.listen("REALMTYPE", function() refreshMain(); refreshClaim(); if optFrame and optFrame.showRT then optFrame.showRT() end end)
ns.listen("RADAR_UPDATE", function() if currentTab == "territory" or currentTab == "dash" or currentTab == "stats" or currentTab == "enemies" then refreshMain() end end)
ns.listen("RESULTS", function() refreshHall() end)
end) -- ns.defer
