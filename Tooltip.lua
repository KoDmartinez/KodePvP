-- KODE PvP - Lineas extra en el tooltip de los jugadores
-- Solo las ve quien tiene el addon (las anade el addon de quien mira).
local ADDON, ns = ...
local TR = ns.T
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local T = {}
ns.Tooltip = T

local GOLD, GREY, RED, GREEN = "|cffffd100", "|cffaaaaaa", "|cffff4040", "|cff40ff40"

local function unitChar(unit)
  local ok, name, realm = ns.try(UnitName, unit)
  name, realm = ns.S(name), ns.S(realm)
  if not ok or name == "" then return nil end
  return realm ~= "" and (name .. "-" .. realm) or name
end

-- Devuelve las lineas a anadir para un personaje (tambien se usa en pruebas)
function T.linesFor(char)
  local res = ns.results
  if not res then return {} end
  local key = ns.charKey(char)
  local lines = {}
  local tag = res.tagOf(char)
  if key == ns.me.key then tag = ns.me.tag end
  if tag then
    local s = res.standings[tag]
    local w = s and s.world or { points = 0, wins = 0, losses = 0 }
    local d = s and s.duel or { points = 0, wins = 0, losses = 0 }
    local rank = ns.Rules.rankOf(w.points)
    local titles = ns.Rules.titlesOf(tag, res)
    local bought = ns.Economy and ns.Economy.titleOf(tag)
    local title = bought or titles[1]
    lines[#lines + 1] = GOLD .. TR("KODE PvP · ") .. rank .. "|r" .. (title and (GREY .. "  (" .. title .. TR(")|r")) or "")
    lines[#lines + 1] = string.format("Mundo: %s pts (%dV/%dD)   Duelos: %s pts", ns.Rules.num(w.points), w.wins, w.losses, ns.Rules.num(d.points))
    local bounty = ns.Economy and ns.Economy.bountyOn(tag) or 0
    if bounty > 0 then lines[#lines + 1] = RED .. TR("Recompensa por su cabeza: ") .. bounty .. TR(" monedas|r") end
    local p = ns.db.players[tag]
    if p and p.k then
      lines[#lines + 1] = GREY .. string.format(TR("Estadísticas: %d asesinatos · %d muertes · mejor racha %d (declarado)"), p.k, p.d or 0, p.b or 0) .. "|r"
    end
  end
  local pd = ns.Personal and ns.Personal.data()
  local o = pd and key and pd.opp[key]
  if o and key ~= ns.me.key and (o.kills > 0 or o.deaths > 0) then
    lines[#lines + 1] = string.format(TR("Tu historial: le has matado %s%d|r · te ha matado %s%d|r"), GREEN, o.kills, RED, o.deaths)
  end
  if key and ns.db.kos and ns.db.kos[key] then
    lines[#lines + 1] = RED .. TR("En tu lista de matar a la vista|r")
  end
  return lines
end

local function onUnit(tt)
  if not ns.ready or ns.db.settings.tooltip == false then return end
  local ok, _, unit = pcall(tt.GetUnit, tt)
  if not ok or not unit or ns.isSecret(unit) then return end
  local okP, isP = ns.try(UnitIsPlayer, unit)
  if not okP or not ns.isTrue(isP) then return end
  local char = unitChar(unit)
  if not char then return end
  local lines = T.linesFor(char)
  if #lines == 0 then return end
  for _, l in ipairs(lines) do tt:AddLine(l, 1, 1, 1) end
  tt:Show()
end

ns.listen("READY", function()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
      if tt == GameTooltip then pcall(onUnit, tt) end
    end)
  elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tt) pcall(onUnit, tt) end)
  end
end)
end) -- ns.defer
