-- Prueba de regresion de Theme.lua con marcos mas realistas
local function tex()
  local t = { shown = true, points = {} }
  local mt = { __index = function(_, k) if not k:match("^%u") then return nil end return function(self, ...)
    if k == "SetShown" then self.shown = ... elseif k == "Hide" then self.shown = false elseif k == "Show" then self.shown = true
    elseif k == "ClearAllPoints" then self.points = {} elseif k == "SetPoint" then self.points[#self.points+1] = { ... }
    elseif k == "GetNumPoints" then return #self.points elseif k == "GetPoint" then return unpack(self.points[...])
    elseif k == "SetParent" then self.parent = ... elseif k == "GetFrameLevel" then return self.level or 1
    elseif k == "SetFrameLevel" then self.level = ... elseif k == "SetBackdropBorderColor" then self.border = { ... }
    elseif k == "CreateTexture" or k == "CreateFontString" then return _G.NEWTEX() end end end }
  return setmetatable(t, mt)
end
NEWTEX = tex
function CreateFrame() return tex() end
NineSliceUtil = { ApplyLayoutByName = function(f) for _, k in ipairs({ "TopEdge", "Center" }) do f[k] = tex() end end }
local ns = { db = { settings = {} } }
ns.T = ns.T or function(s) return s end; ns.defer = ns.defer or function(fn) fn() end -- (1.0.2)
assert(loadfile("/home/claude/KodePvP/Theme.lua"))("KodePvP", ns)
local T = ns.Theme
local f = tex()
-- piezas del backdrop de la propia ventana (como BackdropTemplate)
for _, k in ipairs({ "TopLeftCorner", "TopEdge", "LeftEdge", "Center" }) do f[k] = tex() end
f.title = tex(); f.title:SetPoint("TOP", 0, -16)
local errs = 0
local function check(cond, msg) if not cond then errs = errs + 1; print("FALLO: " .. msg) end end
local seq = { "clasico", "moderno", "logros", "retail", "clasico", "retail", "moderno", "logros", "clasico" }
for _, id in ipairs(seq) do
  ns.db.settings.theme = id
  T.skinWindow(f)
  for _, k in ipairs({ "TopLeftCorner", "TopEdge", "LeftEdge", "Center" }) do check(f[k].shown, id .. ": pieza " .. k .. " oculta") end
  if id ~= "retail" then
    check(f.title.points[1][1] == "TOP" and f.title.points[1][3] == -16 and #f.title.points == 1, id .. ": titulo movido")
    check(f.title.parent == nil or f.title.parent == f, id .. ": titulo fuera de la ventana")
    check(f.border[4] ~= 0, id .. ": borde invisible")
    check(not f.kodeNS or not f.kodeNS.shown, id .. ": marco retail visible")
  else
    check(f.kodeNS and f.kodeNS.shown, "retail: sin marco")
  end
end
print("theme_test ERRORES: " .. errs)
