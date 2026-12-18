date = os.date; time = os.time
-- Minimal WoW API mocks
local handlers, frames = {}, {}
local T = 1700000000
function GetServerTime() return T end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) print((m:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""))) end }
C_Timer = { After = function(s, f) table.insert(handlers, f) end, NewTicker = function(s, f) table.insert(handlers, f) end }
local evframe
function CreateFrame(kind) local f = {regs={}}
  function f:SetScript(n, fn) self[n]=fn end
  function f:RegisterEvent(e) if e=="NONEXISTENT" then error("bad") end self.regs[e]=true end
  function f:RegisterUnitEvent(e) self.regs[e]=true end
  evframe = evframe or f; return f end
function issecretvalue(v) return v == "SECRET" end
function BNGetInfo() return 1, "Dani#2345" end
function UnitFactionGroup(u) return u=="player" and "Alliance" or "Horde" end
function GetBuildInfo() return "1.60.1", "70205", "Oct", 16001 end
function UnitExists() return true end
function UnitIsPlayer() return true end
function UnitName(u) return u=="player" and "Danito" or "Carlitos", nil end
function UnitLevel() return 30 end
function UnitClass() return "Pícaro","ROGUE" end
function UnitIsEnemy() return true end
function UnitGUID() return "Player-1-ABC" end
function GetRealmName() return "Forever" end
function GetPVPLifetimeStats() return 12 end
C_ChatInfo = { RegisterAddonMessagePrefix=function() return true end, SendAddonMessage=function() return 0 end }
local mapPos = { GetXY=function() return 0.45, 0.62 end }
C_Map = { GetBestMapForUnit=function() return 1429 end, GetPlayerMapPosition=function() return mapPos end,
  GetWorldPosFromMapPos=function() return 0, {GetXY=function() return -9000.5, 120.25 end} end }
function UnitPosition() return -9000.5, 120.25, 0, 0 end
function GetRealZoneText() return "Bosque de Elwynn" end
function GetSubZoneText() return "Villadorada" end
function IsInInstance() return false, "none" end
function IsInGuild() return false end
function UnitAffectingCombat() return false end
local dead = false
function UnitIsDeadOrGhost() return dead end
function BNGetNumFriends() return 1 end
BNET_CLIENT_WOW = "WoW"
C_BattleNet = { GetFriendAccountInfo=function() return {battleTag="Marc#1111", gameAccountInfo={isOnline=true, clientProgram="WoW", gameAccountID=7, characterName="Marcorc", realmName="Forever", factionName="Horde", wowProjectID=99}} end }
local sent = {}
function BNSendGameData(id, p, t) table.insert(sent, t) end
function strsplit(sep, s) local r = {} for x in (s..sep):gmatch("(.-)"..sep:gsub("%p","%%%0")) do r[#r+1]=x end return unpack(r) end
DUEL_WINNER_KNOCKOUT = "%1$s has defeated %2$s in a duel"
DUEL_WINNER_RETREAT = "%2$s has fled from %1$s in a duel"
COMBATLOG_HONORGAIN = "%s dies, honorable kill Rank: %s (%d Honor Points)"
UISpecialFrames = {}; tinsert = table.insert
SlashCmdList = {}

local chunk = assert(loadfile("/home/claude/KodePvP_Diag/KodePvP_Diag.lua"))
chunk("KodePvP_Diag", {})
local function fire(e, ...) evframe.OnEvent(evframe, e, ...) end
fire("ADDON_LOADED", "KodePvP_Diag")
fire("PLAYER_LOGIN")
for _, f in ipairs(handlers) do f() end
fire("DUEL_FINISHED")
fire("CHAT_MSG_SYSTEM", "Danito has defeated Carlitos in a duel")
fire("CHAT_MSG_SYSTEM", "Carlitos has fled from Danito in a duel")
fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Marcorc dies, honorable kill Rank: Scout (12 Honor Points)")
fire("PLAYER_TARGET_CHANGED")
dead = true
fire("UNIT_HEALTH", "target")
fire("PLAYER_DEAD")
fire("BN_CHAT_MSG_ADDON", "KODEDIAG", "PING|Marc#1111|Horde|1700000000|mundo", "WHISPER", 7)
fire("CHAT_MSG_COMBAT_HONOR_GAIN", "SECRET")
fire("PLAYER_PVP_KILLS_CHANGED")
print("---- sent:"); for _, s in ipairs(sent) do print(s) end
SlashCmdList.KODEDIAG("estado")
SlashCmdList.KODEDIAG("ayuda")
print("---- log:"); for _, l in ipairs(KodePvPDiagDB.log) do print(l) end
