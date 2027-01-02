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
-- An upgrade within a season must also clean inactive local profiles, without
-- touching existing awards, current balances or unrelated invite preferences.
local function legacyTools(keyword)
    return {deaths={old=true},standby={auto=true,pct=50,list={'P'},awarded={boss=true}},
        tradeIgnored={item=true},invites={enabled=true,keyword=keyword}}
end
local tools=legacyTools('legacy')
tools.profiles={A=legacyTools('inviteA'),B=legacyTools('inviteB')}
local db={season=A.season,profile='A',profiles={A=A.Model.New(),B=A.Model.New()},officerTools=tools}
for _,profile in pairs(db.profiles) do
    profile.players.P={name='P',ep=15,gp=80}
    profile.ledger[1]={kind='points',main='P',currency='ep',manual=1,delta=5,reason='Standby: Attendance'}
end
A.Model.OpenSeason(db);A.Model.OpenSeason(db)
local function cleaned(p,keyword)
    assert(not p.deaths and not p.standby and not p.tradeIgnored)
    assert(p.invites.enabled and p.invites.keyword==keyword)
end
cleaned(db.officerTools,'legacy')
for _,key in ipairs({'A','B'}) do
    cleaned(db.officerTools.profiles[key],'invite'..key)
    local profile=db.profiles[key]
    assert(profile.players.P.ep==15 and profile.players.P.gp==80)
    assert(#profile.ledger==1 and profile.ledger[1].reason=='Standby: Attendance' and profile.ledger[1].delta==5)
end
print('PASS: dungeon, raid, combat pause/resume, queued report cancellation, all-profile cleanup')
