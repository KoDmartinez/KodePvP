-- KODE PvP - Temas visuales: cada jugador elige el suyo en Opciones
-- (no se comparte). Basico, KODE, Clasico (estilo logros) y Retail, con la
-- transparencia del fondo de las ventanas configurable.
local ADDON, ns = ...
local TR = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local T = {}
ns.Theme = T

local W = "Interface\\Buttons\\WHITE8X8"
local TIP = "Interface\\Tooltips\\UI-Tooltip-Border"

T.LIST = {
  {
    id = "clasico", name = TR("Básico"),
    backdrop = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } },
    bg = { 1, 1, 1, 1 }, border = { 1, 1, 1, 1 },
    title = { 1, 0.82, 0 }, accent = { 1, 0.82, 0 },
    btn = { edge = TIP, edgeSize = 12, inset = 3, bg = { 0.42, 0.06, 0.03, 1 }, border = { 0.85, 0.68, 0.3, 1 }, text = { 1, 0.82, 0 } },
    tab = { bg = { 0.17, 0.11, 0.05, 1 }, sel = { 0.45, 0.3, 0.08, 1 }, text = { 0.8, 0.72, 0.55 }, textSel = { 1, 0.82, 0 } },
    rows = { alt = { 0.6, 0.45, 0.2, 0.08 }, sel = { 1, 0.82, 0, 0.22 }, section = { 0.6, 0.45, 0.15, 0.3 }, header = { 1, 0.82, 0 } },
  },
  {
    -- Negro #1A1A1A, amarillo #FFD700, gris #666666, blanco
    id = "moderno", name = "KODE",
    backdrop = { bgFile = W, edgeFile = W, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } },
    bg = { 0.102, 0.102, 0.102, 1 }, border = { 1, 0.843, 0, 0.85 },
    band = { 0, 0, 0, 0.55 },
    title = { 1, 0.843, 0 }, accent = { 1, 0.843, 0 },
    btn = { edge = W, edgeSize = 1, inset = 1, bg = { 0, 0, 0, 1 }, border = { 0.4, 0.4, 0.4, 1 }, text = { 1, 1, 1 } },
    tab = { bg = { 0, 0, 0, 0 }, sel = { 1, 0.843, 0, 0.08 }, text = { 0.6, 0.6, 0.6 }, textSel = { 1, 0.843, 0 }, underline = true, flat = true },
    rows = { alt = { 1, 1, 1, 0.035 }, sel = { 1, 0.843, 0, 0.2 }, section = { 1, 0.843, 0, 0.1 }, header = { 1, 0.843, 0 } },
  },
  {
    id = "logros", name = TR("Clásico"),
    backdrop = { bgFile = W, edgeFile = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder", edgeSize = 32,
      insets = { left = 8, right = 8, top = 8, bottom = 8 } },
    bg = { 0.11, 0.08, 0.05, 1 }, border = { 1, 1, 1, 1 },
    bgTex = "Interface\\AchievementFrame\\UI-Achievement-StatsBackground", bgTexColor = { 1, 1, 1, 0.55 },
    band = { 0.4, 0.22, 0.05, 0.55 },
    title = { 1, 0.78, 0.3 }, accent = { 1, 0.7, 0.2 },
    btn = { edge = TIP, edgeSize = 12, inset = 3, bg = { 0.3, 0.18, 0.06, 1 }, border = { 0.85, 0.6, 0.25, 1 }, text = { 1, 0.85, 0.5 } },
    tab = { bg = { 0.22, 0.14, 0.06, 1 }, sel = { 0.55, 0.35, 0.08, 1 }, text = { 0.85, 0.7, 0.45 }, textSel = { 1, 0.9, 0.6 } },
    rows = { alt = { 1, 0.8, 0.5, 0.05 }, sel = { 1, 0.7, 0.2, 0.25 }, section = { 0.6, 0.35, 0.1, 0.35 }, header = { 1, 0.78, 0.3 } },
  },
  {
    -- Aspecto del WoW actual (Dragonflight / The War Within / Midnight): marco metalico
    -- NineSlice si el cliente lo tiene, fondo de roca oscuro, botones rojos y acentos dorados.
    id = "retail", name = TR("Retail"),
    backdrop = { bgFile = W, edgeFile = W, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } },
    bg = { 0.055, 0.055, 0.06, 1 }, border = { 0.45, 0.4, 0.32, 1 },
    nineSlice = "ButtonFrameTemplateNoPortrait",
    bgTex = "Interface\\FrameGeneral\\UI-Background-Rock", bgTile = true, bgTexColor = { 0.75, 0.75, 0.78, 0.9 },
    band = { 0, 0, 0, 0.5 },
    title = { 1, 0.82, 0 }, accent = { 1, 0.82, 0 },
    btn = { edge = W, edgeSize = 1, inset = 1, bg = { 0.38, 0.05, 0.03, 1 }, border = { 0.72, 0.58, 0.32, 1 }, text = { 1, 0.82, 0 } },
    tab = { bg = { 0.09, 0.09, 0.1, 0.95 }, sel = { 0.22, 0.18, 0.12, 1 }, text = { 0.72, 0.7, 0.64 }, textSel = { 1, 0.82, 0 }, underline = true },
    rows = { alt = { 1, 1, 1, 0.03 }, sel = { 1, 0.82, 0, 0.18 }, section = { 0.55, 0.42, 0.2, 0.25 }, header = { 1, 0.82, 0 } },
  },
}
T.BY_ID = {}
for _, t in ipairs(T.LIST) do T.BY_ID[t.id] = t end

local windows, buttons = {}, {}

function T.current()
  local id = ns.db and ns.db.settings.theme or "clasico"
  return T.BY_ID[id] or T.LIST[1]
end

function T.alpha()
  local a = ns.db and ns.db.settings.uiAlpha or 0.95
  if a < 0.2 then a = 0.2 elseif a > 1 then a = 1 end
  return a
end

local function color(tex, c, mult)
  tex:SetColorTexture(c[1], c[2], c[3], (c[4] or 1) * (mult or 1))
end

---------------------------------------------------------------------------
-- Ventanas
---------------------------------------------------------------------------
-- Solo para temas con marco NineSlice (Retail). Todo va en marcos hijos propios
-- (kodeNS y kodeTitleHolder): nunca toca las piezas del backdrop de la ventana, y al
-- salir del tema devuelve el titulo exactamente a su sitio original.
local function retailFrame(f, th)
  local on = false
  if th.nineSlice and NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
    if not f.kodeNS then
      f.kodeNS = CreateFrame("Frame", nil, f)
      f.kodeNS:SetAllPoints(f)
    end
    if f.kodeNSlayout == th.nineSlice then
      on = true
    else
      on = pcall(NineSliceUtil.ApplyLayoutByName, f.kodeNS, th.nineSlice)
      if on then f.kodeNSlayout = th.nineSlice end
    end
    if on and f.kodeNS.Center then f.kodeNS.Center:Hide() end
  end
  if f.kodeNS then f.kodeNS:SetShown(on) end
  if on and f.SetBackdropBorderColor then f:SetBackdropBorderColor(0, 0, 0, 0) end
  -- Titulo por encima de la barra metalica
  local t = f.title
  if not t then return end
  if on and not f.kodeTitleMoved then
    f.kodeTitlePoints = {}
    for i = 1, (t:GetNumPoints() or 0) do f.kodeTitlePoints[i] = { t:GetPoint(i) } end
    if not f.kodeTitleHolder then
      f.kodeTitleHolder = CreateFrame("Frame", nil, f)
      f.kodeTitleHolder:SetAllPoints(f)
    end
    f.kodeTitleHolder:SetFrameLevel((f.kodeNS:GetFrameLevel() or 1) + 1)
    t:SetParent(f.kodeTitleHolder)
    t:ClearAllPoints()
    t:SetPoint("TOP", f, "TOP", 0, -5)
    f.kodeTitleMoved = true
  elseif not on and f.kodeTitleMoved then
    t:SetParent(f)
    t:ClearAllPoints()
    if #f.kodeTitlePoints == 0 then t:SetPoint("TOP", f, "TOP", 0, -16) end
    for _, pt in ipairs(f.kodeTitlePoints) do t:SetPoint(unpack(pt)) end
    f.kodeTitleMoved = nil
  end
end

function T.skinWindow(f)
  local th, a = T.current(), T.alpha()
  pcall(f.SetBackdrop, f, th.backdrop)
  if f.SetBackdropColor then f:SetBackdropColor(th.bg[1], th.bg[2], th.bg[3], th.bg[4] * a) end
  if f.SetBackdropBorderColor then f:SetBackdropBorderColor(th.border[1], th.border[2], th.border[3], th.border[4]) end
  if not f.kodeBgTex then
    f.kodeBgTex = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.kodeBgTex:SetPoint("TOPLEFT", 6, -6)
    f.kodeBgTex:SetPoint("BOTTOMRIGHT", -6, 6)
    f.kodeBand = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.kodeBand:SetPoint("TOPLEFT", 4, -4)
    f.kodeBand:SetPoint("TOPRIGHT", -4, -4)
    f.kodeBand:SetHeight(34)
  end
  if th.bgTex then
    if th.bgTile then
      pcall(f.kodeBgTex.SetTexture, f.kodeBgTex, th.bgTex, "REPEAT", "REPEAT")
      if f.kodeBgTex.SetHorizTile then f.kodeBgTex:SetHorizTile(true); f.kodeBgTex:SetVertTile(true) end
      f.kodeBgTiled = true
    else
      if f.kodeBgTiled and f.kodeBgTex.SetHorizTile then f.kodeBgTex:SetHorizTile(false); f.kodeBgTex:SetVertTile(false) end
      f.kodeBgTiled = nil
      f.kodeBgTex:SetTexture(th.bgTex)
    end
    local c = th.bgTexColor or { 1, 1, 1, 1 }
    f.kodeBgTex:SetVertexColor(c[1], c[2], c[3])
    f.kodeBgTex:SetAlpha(c[4] * a)
    f.kodeBgTex:Show()
  else
    f.kodeBgTex:Hide()
  end
  if th.band then color(f.kodeBand, th.band, a); f.kodeBand:Show() else f.kodeBand:Hide() end
  if th.nineSlice or f.kodeNS or f.kodeTitleMoved then retailFrame(f, th) end
  if f.title then f.title:SetTextColor(th.title[1], th.title[2], th.title[3]) end
end

function T.registerWindow(f)
  windows[#windows + 1] = f
  T.skinWindow(f)
end

---------------------------------------------------------------------------
-- Botones y pestanas
---------------------------------------------------------------------------
function T.skinButton(b)
  local th = T.current()
  local isTab = b.kodeTab
  local st = th.btn
  local bg, txt
  if isTab then
    bg = b.selected and th.tab.sel or th.tab.bg
    txt = b.selected and th.tab.textSel or th.tab.text
  elseif b.selected then
    -- opcion elegida: fondo del color de acento, texto blanco y marca verde
    local a = th.accent
    bg = { a[1] * 0.75, a[2] * 0.75, a[3] * 0.75, 0.95 }
    txt = { 1, 1, 1 }
  else
    bg = st.bg
    txt = st.text
  end
  local flat = isTab and th.tab.flat
  pcall(b.SetBackdrop, b, { bgFile = W, edgeFile = flat and nil or st.edge, edgeSize = st.edgeSize,
    insets = { left = st.inset, right = st.inset, top = st.inset, bottom = st.inset } })
  if b.SetBackdropColor then b:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
  if b.SetBackdropBorderColor then
    if b.selected and not isTab then b:SetBackdropBorderColor(1, 0.82, 0, 1)
    else b:SetBackdropBorderColor(st.border[1], st.border[2], st.border[3], st.border[4] or 1) end
  end
  if not isTab and (b.selected or b.kodeCheck) then
    if not b.kodeCheck then
      b.kodeCheck = b:CreateTexture(nil, "OVERLAY")
      b.kodeCheck:SetSize(12, 12)
      b.kodeCheck:SetPoint("LEFT", 5, 0)
      b.kodeCheck:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    end
    b.kodeCheck:SetShown(b.selected == true)
    if b.kodeText then
      b.kodeText:ClearAllPoints()
      b.kodeText:SetPoint("CENTER", b.selected and 6 or 0, 0)
    end
  end
  if b.kodeText then
    if b:IsEnabled() == false then b.kodeText:SetTextColor(0.5, 0.5, 0.5)
    else b.kodeText:SetTextColor(txt[1], txt[2], txt[3]) end
  end
  local hl = b.kodeHL
  if hl then hl:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 0.18) end
  if b.kodeLine then
    b.kodeLine:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 1)
    if isTab and b.selected and th.tab.underline then b.kodeLine:Show() else b.kodeLine:Hide() end
  end
end

function T.makeButton(parent, text, w, h)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w or 120, h or 22)
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER", 0, 0)
  b:SetFontString(fs)
  b.kodeText = fs
  b.kodeHL = b:CreateTexture(nil, "HIGHLIGHT")
  b.kodeHL:SetPoint("TOPLEFT", 2, -2)
  b.kodeHL:SetPoint("BOTTOMRIGHT", -2, 2)
  b.kodeLine = b:CreateTexture(nil, "OVERLAY")
  b.kodeLine:SetPoint("BOTTOMLEFT", 6, 1)
  b.kodeLine:SetPoint("BOTTOMRIGHT", -6, 1)
  b.kodeLine:SetHeight(2)
  b:SetText(text or "")
  b:SetScript("OnEnable", function(self) T.skinButton(self) end)
  b:SetScript("OnDisable", function(self) T.skinButton(self) end)
  b:SetScript("OnMouseDown", function(self) if self:IsEnabled() ~= false then self.kodeText:SetPoint("CENTER", 1, -1) end end)
  b:SetScript("OnMouseUp", function(self) self.kodeText:SetPoint("CENTER", 0, 0) end)
  buttons[#buttons + 1] = b
  T.skinButton(b)
  return b
end

-- Marca un boton (pestana u opcion) como seleccionado
function T.select(b, sel)
  if not b then return end
  b.selected = sel and true or false
  T.skinButton(b)
end

function T.rows() return T.current().rows end

---------------------------------------------------------------------------
-- Cambio de tema en caliente
---------------------------------------------------------------------------
function T.apply()
  for _, f in ipairs(windows) do T.skinWindow(f) end
  for _, b in ipairs(buttons) do T.skinButton(b) end
  ns.fire("THEME")
end

function T.set(id)
  if not T.BY_ID[id] then return end
  ns.db.settings.theme = id
  T.apply()
end

function T.setAlpha(a)
  ns.db.settings.uiAlpha = math.max(0.2, math.min(1, a))
  T.apply()
end
end) -- ns.defer
