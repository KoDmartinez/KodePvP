local texts = {}
local function obj()
  local o = {}
  return setmetatable(o, { __index = function(t, k)
    if not k:match("^%u") then return nil end
    return function(self, ...)
      if k == "SetText" then rawset(self, "_text", (...)) ; texts[#texts+1] = self end
      if k == "CreateTexture" or k == "CreateFontString" then return obj() end
    end
  end })
end
CreateFrame = function() return obj() end
date = os.date
local ns = { me = { tag = "Leivva#2507", zone = "Los Humedales", rt = "pvp" }, VERSION = "0.9.0", db = { settings = {} } }
ns.round = function(v, d) local m = 10 ^ (d or 0); return math.floor(v * m + 0.5) / m end
ns.short = function(t) return (t:gsub("#.*", "")) end
ns.charName = function(c) return (c:gsub("%-.*", "")) end
ns.now = function() return os.time() end
ns.cmpVersion = function() return 0 end
ns.coin = function() return "(K)" end
ns.fullName = function(c) return (c:gsub("%-", " ")) end
ns.facIcon = function() return "" end
ns.classIcon = function() return "" end
ns.texBar = function() return "" end
ns.Theme = { current = function() return { btn = { bg = {0,0,0,1}, border = {1,1,1,1} }, rows = { header = {1,1,0} }, title = {1,1,0}, tab = { text = {1,1,1} }, accent = {1,1,0} } end }
assert(loadfile("/home/claude/KodePvP/Rules.lua"))  -- solo para comprobar que existe
ns.Rules = { RANKS = { {0,"Recluta"},{20,"Explorador"},{60,"Rastreador"},{120,"Cazador I"} },
  rankOf = function(p) return "Rastreador", 3, 120, "Cazador I" end, num = function(v) return tostring(v) end }
ns.Personal = { summary = function() return { streak = 3, best = 5 } end }
ns.Economy = { balance = function() return 85 end, bountyOn = function() return 20 end }
ns.Comm = { activeCount = function() return 2 end }
ns.Radar = { myLayer = function() return "1234" end, sightings = { a = { zone = "Los Humedales", ts = os.time() } } }
ns.T = ns.T or function(s) return s end; ns.defer = ns.defer or function(fn) fn() end -- (1.0.2)
assert(loadfile("/home/claude/KodePvP/Dash.lua"))("KodePvP", ns)
local res = {
  standings = { ["Leivva#2507"] = { world = { points = 92, wins = 4, assists = 1, losses = 2 }, duel = { points = 35, wins = 3, losses = 1 } } },
  factions = { Alliance = { points = 207, wins = 9 }, Horde = { points = 104, wins = 5 } },
  territory = { a = { owner = "Alliance" }, b = { owner = "Neutral" } },
  eco = { daily = { { id = "d1", text = "Gana 3 combates", need = 3, metric = "win", reward = 20 } }, progress = { ["Leivva#2507"] = { win = 2 } }, today = 1, dailyDone = {}, active = { shield = {}, track = {} } },
  victories = { { status = "ok", ts = os.time() - 60, kind = "world", winners = { { tag = "Leivva#2507" } }, victim = { tag = "Marc#1111" } } },
  unvKills = { { tag = "Leiva#2925", vchar = "Pepe-Xii", ts = os.time() - 30, role = "kill" } },
  unvDeaths = { { tag = "Leivva#2507", ts = os.time() - 10, zone = "Los Humedales" } },
}
ns.Dash.build(obj())
ns.Dash.refresh(res)
for _, o in ipairs(texts) do if o._text and o._text ~= "" then print(o._text) end end
