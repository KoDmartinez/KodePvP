-- KODE PvP - Ventana de la tienda: articulos, misiones, recompensas y movimientos
local ADDON, ns = ...
local T = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local S = {}
ns.Shop = S

local win, list, cur = nil, nil, "items"
local TABS = { { "items", T("Tienda") }, { "missions", T("Misiones") }, { "bounties", T("Recompensas") }, { "log", T("Movimientos") } }
local TITLE = {}
for _, t in ipairs(TABS) do TITLE[t[1]] = t[2] end

local function E() return ns.Economy end

local function popupText(self)
  local eb = self.editBox or self.EditBox or (self.GetEditBox and self:GetEditBox())
  return eb and eb:GetText() or ""
end

local function done(ok, msg)
  if ok then ns.out(T("Compra realizada. Se aplicará en cuanto se registre (unos segundos)."))
  else ns.out("|cffff4040" .. (msg or T("No se ha podido comprar.")) .. "|r") end
end

StaticPopupDialogs["KODEPVP_BUY"] = {
  text = T("¿Comprar %s por %s monedas?"),
  button1 = T("Comprar"), button2 = T("Cancelar"),
  OnAccept = function(self, data) done(E().buy(data.item, data.target, data.value, data.note)) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["KODEPVP_BUY_NAME"] = {
  text = T("Nombre del punto de control (200 monedas):"),
  button1 = T("Crear"), button2 = T("Cancelar"), hasEditBox = true, maxLetters = 30,
  OnAccept = function(self)
    local name = popupText(self):gsub("/", " ")
    if name == "" then name = (ns.me.name or "?") .. T("'s punto") end
    done(E().buy("point", nil, nil, name))
  end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}
StaticPopupDialogs["KODEPVP_BUY_AMOUNT"] = {
  text = T("¿Cuántas monedas pones por la cabeza de %s? (mínimo 10)\n\nLas cobra quien lo venza primero en mundo abierto, con cualquiera de sus personajes."),
  button1 = T("Poner"), button2 = T("Cancelar"), hasEditBox = true, maxLetters = 6,
  OnAccept = function(self, data) done(E().buy("bounty", data, popupText(self))) end,
  timeout = 0, whileDead = true, hideOnEscape = true,
}

---------------------------------------------------------------------------
-- Selector de jugador / opcion
---------------------------------------------------------------------------
local picker, pickerList, pickerSel, pickerCb
local function openPicker(title, rows, cb, help)
  local UI = ns.UI
  if not picker then
    picker = UI.makeWindow("KodePvPPickerFrame", 460, 450, "", "FULLSCREEN_DIALOG")
    picker.help = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    picker.help:SetPoint("TOPLEFT", 24, -42)
    picker.help:SetWidth(412)
    picker.help:SetJustifyH("LEFT")
    pickerList = UI.CreateList(picker, 400, 240)
    pickerList.header:SetPoint("TOPLEFT", 22, -112)
    picker.ok = UI.makeButton(picker, T("Aceptar"), 120)
    picker.ok:SetPoint("BOTTOMRIGHT", picker, "BOTTOM", -4, 18)
    picker.ok:SetScript("OnClick", function()
      if pickerSel then picker:Hide(); pickerCb(pickerSel) end
    end)
    local cancel = UI.makeButton(picker, T("Cancelar"), 120)
    cancel:SetPoint("BOTTOMLEFT", picker, "BOTTOM", 4, 18)
    cancel:SetScript("OnClick", function() picker:Hide() end)
  end
  picker.title:SetText(title)
  picker.help:SetText(help or "")
  pickerSel, pickerCb = nil, cb
  local function refresh()
    local data = {}
    if #rows == 0 then data[1] = { wide = true, cols = { T("No hay nadie disponible todavía.") } } end
    for _, r in ipairs(rows) do
      data[#data + 1] = { cols = r.cols, selected = pickerSel == r.value, onClick = function() pickerSel = r.value; refresh() end }
    end
    pickerList:SetData({ { "", 200 }, { "", 120 }, { "", 70 } }, data)
    picker.ok:SetEnabled(pickerSel ~= nil)
  end
  picker:Show()
  picker:Raise()
  refresh()
end

-- Jugadores de la otra faccion con el addon
local function enemyRows()
  local res, rows, seen = ns.results, {}, {}
  local function add(tag, char, fac, lvl)
    if seen[tag] or tag == ns.me.tag or not fac or fac == ns.me.fac then return end
    seen[tag] = true
    rows[#rows + 1] = { value = tag, cols = { ns.short(tag) .. T("  |cffaaaaaa") .. (char or "") .. "|r", fac == "Horde" and T("Horda") or T("Alianza"), ns.S(lvl) } }
  end
  for tag, p in pairs(ns.db.players) do add(tag, p.char, p.fac, p.lvl) end
  for _, s in ipairs(res and res.ranking or {}) do add(s.tag, s.char, s.fac) end
  table.sort(rows, function(a, b) return a.value < b.value end)
  return rows
end

---------------------------------------------------------------------------
-- Comprar un articulo
---------------------------------------------------------------------------
local function buyItem(it)
  if it.id == "point" then
    StaticPopup_Show("KODEPVP_BUY_NAME")
  elseif it.id == "title" then
    local rows = {}
    for _, t in ipairs(E().TITLES) do rows[#rows + 1] = { value = t, cols = { t, "", "" } } end
    openPicker(T("Elige un título (100 monedas)"), rows, function(t)
      StaticPopup_Show("KODEPVP_BUY", T("el título \"") .. t .. "\"", tostring(E().price("title")), { item = "title", value = t })
    end)
  elseif it.id == "track" then
    openPicker(T("¿A quién quieres rastrear? (60 monedas)"), enemyRows(), function(tag)
      StaticPopup_Show("KODEPVP_BUY", T("un rastreo sobre ") .. ns.short(tag), tostring(E().price("track")), { item = "track", target = tag })
    end, T("Elige a un jugador de la otra facción que tenga KODE PvP. ") .. (E().ITEM.track.desc or "") ..
      T("\nEl rastreo es sobre el jugador: sigue al personaje con el que esté jugando."))
  elseif it.id == "bounty" then
    openPicker(T("¿Por la cabeza de quién?"), enemyRows(), function(tag)
      StaticPopup_Show("KODEPVP_BUY_AMOUNT", ns.short(tag), nil, tag)
    end, T("1. Elige al jugador (solo salen los de la otra facción con KODE PvP).\n") ..
      T("2. Después escribe cuántas monedas pones (mínimo ") .. E().MIN_BOUNTY .. T(").\n") ..
      T("La recompensa es por el jugador, no por un personaje: vale cualquiera de sus personajes. ") ..
      T("La cobra el primero que lo venza en mundo abierto (victoria confirmada); si lo vencéis en grupo, se reparte. ") ..
      T("Tú te llevas ") .. math.floor((ns.cfg("bountyShare") or 0.5) * 100 + 0.5) .. T(" % de los puntos de ese asesinato. ") ..
      T("Las monedas se descuentan al ponerla."))
  else
    StaticPopup_Show("KODEPVP_BUY", it.name, tostring(E().price(it.id)), { item = it.id })
  end
end

---------------------------------------------------------------------------
-- Contenido
---------------------------------------------------------------------------
local LAYOUTS = {
  items = { { T("Artículo"), 170 }, { T("Descripción"), 400 }, { T("Precio"), 70 }, { "", 90 } },
  missions = { { T("Misión"), 390 }, { T("Progreso"), 130 }, { T("Premio"), 80 }, { T("Estado"), 140 } },
  bounties = { { T("Objetivo"), 170 }, { T("Monedas"), 90 }, { T("Puesta por"), 150 }, { T("Estado"), 320 } },
  log = { { T("Fecha"), 100 }, { T("Monedas"), 90 }, { T("Motivo"), 540 } },
}

---------------------------------------------------------------------------
-- Tienda con iconos grandes (una tarjeta por articulo)
---------------------------------------------------------------------------
local ICON = {
  shield = "Interface\\Icons\\Spell_Holy_PowerWordShield",
  track = "Interface\\Icons\\Ability_Tracking",
  bounty = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
  boost = "Interface\\Icons\\Spell_Nature_BloodLust",
  banner = "BANNER",
  point = "Interface\\Icons\\INV_Misc_Map_01",
  title = "Interface\\Icons\\INV_Scroll_03",
}
local CARD_W, CARD_H, GAP = 181, 196, 10

local function makeCard(parent, i)
  local c = CreateFrame("Frame", nil, parent)
  c:SetSize(CARD_W, CARD_H)
  local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
  c:SetPoint("TOPLEFT", col * (CARD_W + GAP), -row * (CARD_H + GAP))
  c.bg = c:CreateTexture(nil, "BACKGROUND")
  c.bg:SetAllPoints()
  c.edges = {}
  for k, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", 0 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0 }, { "TOPLEFT", "BOTTOMLEFT", 1 }, { "TOPRIGHT", "BOTTOMRIGHT", 1 } }) do
    local e = c:CreateTexture(nil, "BORDER")
    e:SetPoint(pts[1]); e:SetPoint(pts[2])
    if pts[3] == 1 then e:SetWidth(1) else e:SetHeight(1) end
    c.edges[k] = e
  end
  c.iconBorder = c:CreateTexture(nil, "ARTWORK", nil, 0)
  c.iconBorder:SetSize(58, 58)
  c.iconBorder:SetPoint("TOP", 0, -10)
  c.icon = c:CreateTexture(nil, "ARTWORK", nil, 1)
  c.icon:SetSize(54, 54)
  c.icon:SetPoint("CENTER", c.iconBorder, "CENTER")
  c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  c.name:SetPoint("TOP", 0, -74)
  c.name:SetWidth(CARD_W - 12)
  c.price = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.price:SetPoint("TOP", 0, -92)
  c.desc = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  c.desc:SetPoint("TOP", 0, -112)
  c.desc:SetWidth(CARD_W - 16)
  c.desc:SetHeight(48)
  c.desc:SetJustifyV("TOP")
  c.desc:SetTextColor(0.8, 0.8, 0.8)
  c.buy = ns.UI.makeButton(c, T("Comprar"), 120, 22)
  c.buy:SetPoint("BOTTOM", 0, 8)
  c:EnableMouse(true)
  c:SetScript("OnEnter", function(self)
    if not self.item then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.item.name)
    GameTooltip:AddLine(self.item.desc, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return c
end

local function refreshGrid(bal)
  local th = ns.Theme.current()
  local bg, bd = th.btn.bg, th.btn.border
  for i, it in ipairs(E().ITEMS) do
    local c = win.cards[i] or makeCard(win.grid, i)
    win.cards[i] = c
    c.item = it
    c.bg:SetColorTexture(bg[1], bg[2], bg[3], 0.55)
    for _, e in ipairs(c.edges) do e:SetColorTexture(bd[1], bd[2], bd[3], 0.9) end
    c.iconBorder:SetColorTexture(bd[1], bd[2], bd[3], 1)
    local icon = ICON[it.id] or "Interface\\Icons\\INV_Misc_QuestionMark"
    if icon == "BANNER" then icon = ns.FAC_ICON[ns.me.fac] or ns.FAC_ICON.Alliance end
    c.icon:SetTexture(icon)
    c.name:SetText(it.name)
    local pr = E().price(it.id)
    local can = it.amount or bal >= pr
    if it.amount then
      c.price:SetText(ns.coin() .. T(" a elegir"))
    elseif pr < it.cost then
      c.price:SetText(ns.coin() .. T(" |cff40ff40") .. pr .. "|r  |cff888888(" .. it.cost .. T(")|r"))
    else
      c.price:SetText(ns.coin() .. " " .. (can and "|cffffd100" or "|cffff6060") .. pr .. "|r")
    end
    c.desc:SetText(it.desc)
    c.buy:SetScript("OnClick", function() buyItem(it) end)
    c.buy:SetEnabled(can and true or false)
    c:Show()
  end
end

local function fmtLeft(to)
  local m = math.max(0, math.ceil((to - ns.now()) / 60))
  return m .. T(" min")
end

function S.refresh()
  if not win or not win:IsShown() then return end
  local res = ns.results
  if not res or not res.eco then return end
  local eco, me, UI = res.eco, ns.me.tag, ns.UI
  local bal = eco.balance[me] or 0
  local act = {}
  if eco.active.shield[me] then act[#act + 1] = T("|cff40c0ffEscudo: ") .. fmtLeft(eco.active.shield[me]) .. "|r" end
  if eco.active.boost[me] then act[#act + 1] = T("|cff40ff40Potenciador x2: ") .. fmtLeft(eco.active.boost[me]) .. "|r" end
  for _, t in ipairs(eco.active.track) do
    if t.buyer == me then act[#act + 1] = T("|cffb070ffRastreando a ") .. ns.short(t.target) .. ": " .. fmtLeft(t.to) .. (t.blocked and T(" (bloqueado por escudo)") or "") .. "|r" end
    if t.target == me then act[#act + 1] = T("|cffff4040Te rastrea ") .. ns.short(t.buyer) .. "|r" end
  end
  local disc, nctrl = E().myDiscount()
  if disc > 0 then act[#act + 1] = T("|cff40ff40Descuento ") .. math.floor(disc * 100 + 0.5) .. " % (" .. nctrl .. T(" puntos de control)|r") end
  win.balance:SetText(ns.coin() .. T(" Tus monedas: |cffffd100") .. bal .. "|r" .. (#act > 0 and ("     " .. table.concat(act, "   ")) or ""))

  local data = {}
  local grid = cur == "items"
  win.grid:SetShown(grid)
  list.header:SetShown(not grid)
  list.sf:SetShown(not grid)
  if grid then
    refreshGrid(bal)
    return
  elseif cur == "missions" then
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Misiones de hoy|r  |cffaaaaaa(cambian cada día)|r") } }
    local prog = eco.progress[me] or {}
    for _, m in ipairs(eco.daily) do
      local doneTs = eco.dailyDone[me .. "|" .. eco.today .. "|" .. m.id]
      local p = math.min(m.need, math.floor(prog[m.metric] or 0))
      data[#data + 1] = { cols = { m.text, ns.texBar({ { p / m.need, 255, 200, 40 }, { 1 - p / m.need, 70, 70, 70 } }, 50, 8) .. " " .. p .. " / " .. m.need, ns.coin() .. " " .. m.reward,
        doneTs and T("|cff40ff40Completada|r") or T("En curso") } }
    end
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Misiones de progreso|r  |cffaaaaaa(no caducan: al completar una, llega la siguiente, más difícil y con más premio)|r") } }
    local chs = eco.chains and eco.chains[me] or {}
    for _, ch in ipairs(E().CHAINS) do
      local s = chs[ch.id] or { tier = 1, acc = 0 }
      local need = E().chainNeed(ch, s.tier)
      local p = math.min(need, math.floor(s.acc))
      data[#data + 1] = {
        cols = { ch.name .. T(" |cffffd100(nivel ") .. s.tier .. T(")|r: |cffcccccc") .. string.format(ch.verb, need) .. "|r",
          ns.texBar({ { p / need, 255, 200, 40 }, { 1 - p / need, 70, 70, 70 } }, 50, 8) .. " " .. p .. " / " .. need,
          ns.coin() .. " " .. E().chainReward(ch, s.tier), s.tier > 1 and ("|cff40ff40" .. (s.tier - 1) .. T(" completada(s)|r")) or T("En curso") },
        tooltip = { ch.name, T("Nivel ") .. s.tier .. ": " .. string.format(ch.verb, need) .. T(" (llevas ") .. p .. ").",
          T("Siguiente nivel: ") .. string.format(ch.verb, E().chainNeed(ch, s.tier + 1)) .. " · " .. E().chainReward(ch, s.tier + 1) .. T(" monedas.") },
      }
    end
    data[#data + 1] = { wide = true, section = true, cols = { T("|cffffd100Misiones especiales|r") } }
    local any = false
    for id, m in pairs(eco.missions) do
      any = true
      local desc = m.type == "kill" and (T("Vence en mundo abierto a ") .. ns.short(m.victim))
        or (T("Consigue ") .. (m.need or 1) .. T(" victorias en ") .. ns.zoneName(m.zone))
      local doneTs = eco.missionDone[id] and eco.missionDone[id][me]
      local expired = ns.now() > m.expires
      data[#data + 1] = {
        cols = { m.title .. T(": |cffcccccc") .. desc .. "|r", "", ns.coin() .. " " .. m.reward,
          doneTs and T("|cff40ff40Completada|r") or (expired and T("|cff999999Terminada|r") or (T("Hasta el ") .. UI.fmtDate(m.expires))) },
        tooltip = { m.title, desc, T("Cada jugador puede completarla una vez.") },
      }
    end
    if not any then data[#data + 1] = { wide = true, cols = { T("No hay misiones especiales ahora mismo.") } } end
  elseif cur == "bounties" then
    local any = false
    for i = #eco.bounties, 1, -1 do
      local b = eco.bounties[i]
      any = true
      local st
      if b.claimed then
        local names = {}
        for _, w in ipairs(b.winners or {}) do names[#names + 1] = ns.short(w) end
        st = T("|cff999999Cobrada por ") .. table.concat(names, ", ") .. T(" el ") .. UI.fmtDate(b.claimed) .. "|r"
      else
        st = T("|cff40ff40Activa|r: vence a ") .. ns.short(b.target) .. T(" en mundo abierto para cobrarla")
      end
      data[#data + 1] = { cols = { ns.short(b.target), ns.coin() .. " " .. b.amount, ns.short(b.buyer), st } }
    end
    if not any then data[#data + 1] = { wide = true, cols = { T("No hay recompensas. Pon una desde la Tienda.") } } end
  elseif cur == "log" then
    local l = eco.log[me] or {}
    if #l == 0 then data[#data + 1] = { wide = true, cols = { T("Todavía no has ganado monedas. Vence enemigos, completa misiones o pasa tiempo en puntos de control.") } } end
    for i = 1, math.min(#l, 300) do
      local e = l[i]
      data[#data + 1] = { cols = { UI.fmtDate(e.ts), ns.coin() .. " " .. (e.delta > 0 and ("|cff40ff40+" .. e.delta .. "|r") or ("|cffff6060" .. e.delta .. "|r")), e.reason } }
    end
  end
  list:SetData(LAYOUTS[cur], data)
end

function S.setTab(t)
  if not LAYOUTS[t] then return end
  cur = t
  if win and win.title then win.title:SetText(T("KODE PvP · ") .. TITLE[t]) end
  S.refresh()
end

-- Abre una seccion (Tienda, Misiones, Recompensas o Movimientos) en su ventana.
-- Si ya estaba abierta esa misma seccion, la cierra.
function S.open(t)
  if not ns.ready or not LAYOUTS[t] then return end
  local UI = ns.UI
  if not win then
    win = UI.makeWindow("KodePvPShopFrame", 800, 520, T("KODE PvP · Tienda"), "DIALOG")
    win.balance = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.balance:SetPoint("TOPLEFT", 24, -46)
    list = UI.CreateList(win, 750, 378)
    list.header:SetPoint("TOPLEFT", 22, -72)
    win.grid = CreateFrame("Frame", nil, win)
    win.grid:SetPoint("TOPLEFT", 22, -74)
    win.grid:SetSize(4 * CARD_W + 3 * GAP, 2 * CARD_H + GAP)
    win.cards = {}
    local note = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("BOTTOM", 0, 18)
    note:SetText(T("Las monedas solo sirven dentro de KODE PvP. Nunca se compran ni se venden con dinero real ni con oro."))
    win:SetScript("OnShow", S.refresh)
  end
  if win:IsShown() and cur == t then win:Hide(); return end
  S.setTab(t)
  win:Show(); win:Raise()
end

function S.toggle() S.open("items") end
-- Abre una seccion sin cerrarla si ya estaba abierta (menu lateral)
function S.show(t)
  if not ns.ready or not LAYOUTS[t] then return end
  if not win then S.open(t); return end
  S.setTab(t)
  win:Show()
end
S._buyItem = function(id) for _, it in ipairs(E().ITEMS) do if it.id == id then buyItem(it) end end end -- (pruebas)

ns.listen("RESULTS", S.refresh)
ns.listen("THEME", S.refresh)
end) -- ns.defer
