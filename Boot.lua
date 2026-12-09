-- KODE PvP - Arranque e idioma (1.0.2)
-- El addon esta en ingles por defecto y en castellano como 2.a opcion (Opciones >
-- Idioma, se aplica al recargar). El codigo esta escrito en castellano: T("...")
-- devuelve la traduccion de Locale_en.lua (ns.L_EN).
-- El idioma elegido se guarda en KodePvPDB, que el juego carga DESPUES de ejecutar los
-- archivos del addon. Por eso los modulos (Core.lua ... Admin.lua) no se ejecutan al
-- cargarse: se apuntan con ns.defer y se ejecutan aqui, en ADDON_LOADED, ya con el
-- idioma conocido (asi tambien se traducen las tablas que se crean al cargar).
local ADDON, ns = ...

ns.L_EN = ns.L_EN or {}
ns.lang = "en"
ns.loadedLang = false

function ns.T(s)
  if ns.lang == "en" and type(s) == "string" then return ns.L_EN[s] or s end
  return s
end

local deferred = {}
function ns.defer(fn) deferred[#deferred + 1] = fn end

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(self, event, name)
  if name ~= ADDON then return end
  self:UnregisterEvent("ADDON_LOADED")
  local db = _G.KodePvPDB
  local forced = _G.KODEPVP_TEST_LANG -- solo para el simulador (en el juego es nil)
  local lang = forced or (type(db) == "table" and type(db.settings) == "table" and db.settings.lang) or "en"
  ns.lang = (lang == "es") and "es" or "en"
  ns.loadedLang = true
  for i, fn in ipairs(deferred) do
    local ok, err = pcall(fn)
    if not ok then
      ns.bootErrors = ns.bootErrors or {}
      table.insert(ns.bootErrors, tostring(err))
      local h = geterrorhandler and geterrorhandler()
      if h then pcall(h, "KodePvP: " .. tostring(err)) end
    end
  end
  deferred = {}
  if ns.dispatchGame then ns.dispatchGame("ADDON_LOADED", name) end
end)
