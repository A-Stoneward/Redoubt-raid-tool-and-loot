-- Run with texlua from the repository root.
local kind,combat='party',false
local frame={RegisterEvent=function()end,SetScript=function(self,k,v)self[k]=v end}
local E=setmetatable({CreateFrame=function()return frame end,IsInInstance=function()return true,kind end,
    InCombatLockdown=function()return combat end},{__index=_G})
local A={db={},Rules={},Compat={Text=function(v)return v end},Monitor={Channel=function()error('unexpected roster read')end}}
assert(loadfile('RedoubtRaidTool/Buffs.lua','t',E))('RR',A)
local B=A.Buffs
B.Init()
local function inactive()
    -- In a raid the local consumable alert still ticks during combat. Group
    -- snapshots, reports and roster reads must remain suspended.
    assert((frame.OnUpdate~=nil)==(kind=='raid'))
    assert(not B.InInstance() and #B.Snapshot()==0)
    B.Share();B.Receive(B.prefix,'Q','RAID','Peer');B.Announce('raid')
end
inactive()
kind='raid';frame:OnEvent('PLAYER_ENTERING_WORLD');assert(frame.OnUpdate and B.InInstance())
B.sending={'pending'};B.awake=true
combat=true;frame:OnEvent('PLAYER_REGEN_DISABLED');inactive();assert(not B.sending and not B.awake)
local alerts=0
E.UnitClass=function(unit) assert(unit=='player');return 'Warrior','WARRIOR' end
A.Compat.ClassToken=function(token) return token end
local profile,auras=B.Profile,B.Auras
B.Profile=function(unit) assert(unit=='player');return {} end
B.Auras=function(unit) assert(unit=='player');return {seen={}} end
A.Consumables={Check=function(class,_,_,_,_,_,_,missing)
    assert(class=='WARRIOR');missing.food=true
end}
A.BuffAlert={IsEnabled=function()return true end,ShowMissing=function(missing)
    assert(missing.food);alerts=alerts+1
end}
frame:OnUpdate(1)
assert(alerts==1 and not B.awake and not B.sending)
B.Profile,B.Auras=profile,auras
A.BuffAlert=nil
combat=false;frame:OnEvent('PLAYER_REGEN_ENABLED');assert(frame.OnUpdate and B.InInstance())
kind='party';frame:OnEvent('ZONE_CHANGED_NEW_AREA');inactive()
assert(loadfile('RedoubtRaidTool/Model.lua','t',E))('RR',A)
local tools={deaths={old=true},profiles={A={deaths={},standby={pct=50}},B={deaths={}}}}
local db={season=A.season,profiles={},officerTools=tools}
A.Model.OpenSeason(db);A.Model.OpenSeason(db)
assert(not tools.deaths and not tools.profiles.A.deaths and not tools.profiles.B.deaths and tools.profiles.A.standby.pct==50)
print('PASS: dungeon, raid, combat pause/resume, queued report cancellation, all-profile cleanup')
