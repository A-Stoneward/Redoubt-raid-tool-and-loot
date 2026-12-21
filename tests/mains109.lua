-- RRT_SEED=.../RedoubtRaidTool texlua tests/mains109.lua [addon directory]
-- Actual addon protocols and business code; only game APIs, clocks and chat transport are simulated.
local multi=arg[1]=='multi' or arg[1]=='parallel' or arg[1]=='release100'
local leaders={1,11};local masters={1,11}
local switched={}
local function team(i) return switched[i] or (i<=10 and 1 or i<=20 and 2 or 0) end
local function units(i) local a={};for j=1,20 do if not multi or team(j)==team(i) then a[#a+1]=j end end;return a end
local faults=arg[1]=='faults'
local previous=os.getenv('RRT_PREVIOUS')
local mixed=arg[1]=='mixed' and assert(previous,'set RRT_PREVIOUS to an extracted 0.8.2 addon folder')
local wipe=arg[1]=='wipe'
local online=1
local T,epoch=0,1700000000
math.randomseed(7391)
local names,ranks,main,chars,queue,chat={},{},{},{},{},{}
for i=1,23 do names[i]=i==1 and 'Stoneward Warr' or ('Player '..string.char(64+i))
 ranks[i]=(i==1 or i==21 or multi and (i==11 or i==12)) and 'Officer' or 'Member';main[i]='Account'..string.char(64+i) end
-- -- two raiders, one EP account
local link='|cffa335ee|Hitem:16868:0:0:0|h[Simulation Pauldrons]|h|r'
local corpse='Creature-0-1-2-3-10363-00000001'
local function clock()return epoch+math.floor(T)end
local seen,blocked={},{}
local archiveStream,archiveLost
local function make(i,source,saved,forlogin)
 local A={msgs={}}
 local E=setmetatable({},{__index=_G});E._G=E;A.env=E
 local function unit(u) if u=='NPC' and A.partner then return A.partner elseif u=='player' then return i elseif i<=20 and type(u)=='string' then local n=tonumber(u:match('^raid(%d+)$'));return n and (units(i)[n]) end end
 E.time=clock;E.GetTime=function()return T end;E.GetServerTime=clock;E.debugprofilestop=function()return os.clock()*1000 end
 E.GetBuildInfo=function()return '1.60.1','71309',nil,16001 end
 E.GetNormalizedRealmName=function()return 'Forever' end
 E.GetGuildInfo=function(u)local j=unit(u);if j then return 'Simulation',ranks[j] end end
 E.IsInGuild=function()return true end
 E.GetNumGuildMembers=function()return #names end
 E.GetGuildRosterInfo=function(j)return names[j],ranks[j],ranks[j]=='Officer' and 1 or 5,60,'Warrior','', '', (i==1 or i==21 or i==22 and ranks[22]=='Officer') and main[j] or '',j==22 or (j==21 and online>0) or (j>22 and j<=21+online),0,'WARRIOR',nil,nil,nil,nil,nil,('Player-1-%08x'):format(j) end
 E.UnitFullName=function(u)return names[unit(u)] end;E.UnitName=function(u)if u=='target' then return 'General Drakkisath' end;return E.UnitFullName(u) end
 E.UnitGUID=function(u)local j=unit(u);return j and ('Player-1-%08x'):format(j) or u=='target' and corpse or nil end
 E.UnitClass=function()return 'Warrior','WARRIOR',1 end
 E.UnitIsConnected=function(u)return unit(u)~=nil end;E.UnitIsUnit=function(a,b)return unit(a) and unit(a)==unit(b) end
 E.UnitIsGroupLeader=function(u)return i<=20 and unit(u)==(multi and leaders[team(i)] or 1) end
 E.IsInRaid=function()return i<=20 end;E.IsInGroup=E.IsInRaid
 E.GetNumGroupMembers=function()return i<=20 and #units(i) or 0 end
 E.GetNumSubgroupMembers=function()return 0 end
 E.GetLootMethod=function()local target=multi and masters[team(i)] or 1;for n,j in ipairs(units(i))do if j==target then return 'master',nil,n end end end
 E.GetInstanceInfo=function()return 'Upper Blackrock Spire','raid' end;E.UnitIsDeadOrGhost=function(u)return u=='target' end
 E.GetNumLootItems=function()return 1 end;E.GetLootSlotLink=function()return link end
 E.GetLootSlotInfo=function()return 1,'Simulation Pauldrons',1,4,4 end;E.GetLootSourceInfo=function()return corpse,1 end
 E.GetItemInfo=function()return 'Simulation Pauldrons',link,4,100,60,'Armor','Plate',1,'INVTYPE_SHOULDER',1,0,4,4 end
 E.C_Container={GetContainerNumSlots=function(b)return b==0 and 1 or 0 end,GetContainerItemInfo=function(b,s)if not A.bagEmpty and b==0 and s==1 then return {stackCount=1,hyperlink=link,isLocked=false} end end}
 E.ItemLocation={CreateFromBagAndSlot=function()return {} end};E.C_Item={GetItemGUID=function()return 'Item-1-ABCD'..(multi and team(i) or '') end}
 if i>20 then
    E.GetInstanceInfo=function()return 'Mulgore','none' end;E.IsInInstance=function()return false,'none' end
    E.C_TooltipInfo={GetBagItem=function()return {lines={}}end}
    E.C_Container.GetContainerNumSlots=function(b)return 16 end
    E.C_Container.GetContainerItemInfo=function(b,k)if k<=12 then return {stackCount=1,hyperlink=link,isLocked=false}end end
 end
 E.CreateFrame=function()return {RegisterEvent=function()end,UnregisterEvent=function()end,SetScript=function(s,k,f)s[k]=f end}end
 E.RegisterAddonMessagePrefix=function()return true end
 E.SendAddonMessage=function(pre,msg,ch,to)assert(#msg<=255);if msg:sub(1,2)=='F3' then seen[msg:sub(1,3)]=(seen[msg:sub(1,3)] or 0)+1 end;queue[#queue+1]={i,pre,msg,ch,to};return true end
 E.SendChatMessage=function(m,ch)chat[#chat+1]={i,m,ch} end
 local oldClient=mixed and i==23 or arg[1]=='checkpoint-mixed' and i==4
    or (arg[1]=='release101' or arg[1]=='release102') and previous and i==22
 local dir=source or oldClient and (assert(previous,'set RRT_PREVIOUS to an extracted older addon')..'/') or 'RedoubtRaidTool/'
 local toc=assert(io.open(dir..'RedoubtRaidTool.toc'));local src=toc:read('*a');toc:close()
 A.version=assert(src:match('## Version: ([%d.]+)'));A.Print=function(m)A.msgs[#A.msgs+1]=m end
 for f in src:gmatch('[^\r\n]+') do if f:match('%.lua$') then local loader=assert(loadfile(dir..f,'t',E))
 if not ({['UI.lua']=true,['Core.lua']=true,['Theme.lua']=true,['BuffAlert.lua']=true})[f] then loader('RRT',A) end end end
 if forlogin then
  local output=A.Print;E.SlashCmdList={}; E.RedoubtRaidDB=saved
  assert(loadfile(dir..'Core.lua','t',E))('RRT',A); A.Print=output; return A
 end
 A.Data=function()return A.db.profiles.Guild end;A.Roster=A.Compat.Roster;A.RaidRoster=A.Roster;A.GuildMembers=A.Compat.GuildMembers
 A.SyncRaid=function()A.Model.SyncRaid(A.Data(),A.Roster(),A.GuildMembers(),names[i],clock(),true) end
 A.db=saved or {profile='Guild',schema=2,profiles={Guild=A.Model.New()},ui={syncDebug=i==22}};A.Model.OpenSeason(A.db)


 A.Sync.Init();while not A.Sync.Bind()do end;A.Group.Init();A.Sync.nonce=clock()..'-'..i; return A
end
local dirs={[6]=assert(os.getenv('RRT_SEED'),'RRT_SEED = extracted 1.0.6 addon directory')..'/',[7]=arg[1] and arg[1]..'/' or 'RedoubtRaidTool/'}
local function extra()
for i=24,150 do names[i]='PlayerX'..string.char(65+i%26)..' Surname'..string.char(65+math.floor(i/26)); main[i]=i<=87 and 'Example'..string.char(65+i%26)..string.char(65+math.floor(i/26)) or '';ranks[i]='Member' end
end
local a=make(1,dirs[6]);local d=a.Data()
local function roster(c)c.Model.SyncRaid(c.Data(),c.Roster(),c.GuildMembers(),c.Compat.Actor(),clock(),true) end
a.SyncRaid=function()roster(a) end
local function updatenotes()
 local _,complete,observed=a.Compat.GuildMembers(true); assert(complete);a.Sync.PublishNotes(d,observed);roster(a);a.Sync.Commit(d)
end
updatenotes()
local groupNames={};for i=1,20 do groupNames[i]=names[i] end; local rr=9; local rid;
local M,S,L=a.Model,a.Sync,a.Loot
local function reset() S.jobs={};S.queue={};a.Group.results=nil;a.Group.queue={};queue={} end
local att,asm={},{}
for i=1,20 do
 att[i]={character=names[i],present=true}
 asm[i]={character=names[i],bossKill=true,topDamage=i==3}
end
for n=1,rr do
 T=T+86400; local nb=n%3==0 and 6 or 7;local loot=n%3==0 and 14 or 13;do
   rid=M.StartRaid(d,'UBRS',names[1],clock());roster(a)
   M.Checkpoint(d,'Start',groupNames,names[1],clock());S.Commit(d)
 end
 M.Attendance(d,att,names[1],clock());S.Commit(d)
 for i=1,nb do
   T=T+60
   M.Boss(d,'Boss '..i,names[1],clock(),asm,true)
 end
 for i=1,loot do
   a.env.C_Item.GetItemGUID=function()return 'Item-1-'..string.format('%08x',1000*n+i) end
   T=T+20
   local s=assert(L.Start(link,0,1))
   for j=2,5 do L.Bid('+',names[j]) end
   T=T+17
   L.Finish(s);assert(L.Confirm(s))
   while a.Group.WaitResult() do a.Group.PumpResult() end
   S.Flush()
   reset()
 end
 M.EndRaid(d,names[1],clock());S.Commit(d)
 if n<=6 then for j=1,(n<=4 and 7 or 6) do T=T+60;M.MainPoints(d,main[j],j%2==0 and 'ep' or 'gp',5,'bench',names[1],clock());S.Commit(d);reset() end end
 if n==5 then T=T+120;M.Decay(d,names[1],clock());S.Commit(d);reset() end
 print('raid',n,os.clock());io.stdout:flush()
 reset()
end

extra();updatenotes();reset()
local r,rs,o,osz,dec=0,0,0,0,0
for _,f in ipairs(M.HistoryFolders(d))do
 if not f.outside then r=r+1;rs=rs+#f.rows elseif f.rows[1].event.kind=='decay' then dec=dec+1 else o=o+1;osz=osz+#f.rows end
end
print('FOLDERS',r,rs,o,osz,dec,#M.ActivityHistory(d),#d.ledger)
assert(r==9 and rs==1500 and o==6 and osz==40 and dec==1 and #M.ActivityHistory(d)==1541)
local P=a.HistoryFingerprint
while not P.View() do P.Work() end
S.frame:OnEvent('PLAYER_LOGOUT')
assert(S.store.startup,table.concat(a.msgs,' | '):sub(-300))
local masterDB=M.Copy(a.db);local root=P.View().root
print('DB',#d.ledger,P.View().n,root,a.Sync.MainStatus());io.stdout:flush()
local samples,peers={},{}
local function prepare(v)
 local c=make(22,dirs[v],M.Copy(masterDB))
 c.SyncRaid=nil
 c.Sync.Flush()
 local p=make(21,dirs[v],M.Copy(masterDB));p.SyncRaid=nil
 for _,b in ipairs({c,p})do
   b.Sync.Flush()
   for k=1,240 do T=T+.05;b.Sync.frame:OnUpdate(.05);queue={} end
   while b.HistorySections.Pending() or next(b.MainDirectory.work or {})~=nil do b.Sync.frame:OnUpdate(.01) end
   assert(b.HistoryFingerprint.View().root==root)
 end
 c.Sync.frame:OnEvent('PLAYER_LOGOUT')
 assert(c.Sync.store.startup,table.concat(c.msgs,' | '):sub(-300))
 samples[v]=M.Copy(c.db);peers[v]=p
 local output=p.Print;assert(loadfile(dirs[v]..'Core.lua','t',p.env))('RRT',p);p.Print=output
 p.SyncRaid(false,true);p.Sync.Flush();assert(p.HistoryFingerprint.View().root==root)
 print('PREP',v,c.Sync.store.startup.format,c.Sync.startupMode,c.Sync.MainStatus(),c.Sync.store.sectionCache~=nil,c.Sync.store.mainDigests~=nil,table.concat(c.msgs,' | '):sub(-160));io.stdout:flush()
end


prepare(7)
local function key(s) return a.Compat.RosterNameKey(s) end
local function run(tag,role,fresh,changed,n)
 online=n;T=T+800;queue={}
 ranks[21]=role
 main[89]=changed and 'NewIdentity' or ''
 local fps=120;local dt=1/fps
 local players={}
 for j=21,21+n do if j~=22 and n>0 then
    local b=make(j,dirs[7],M.Copy(samples[7]))
    local output=b.Print;assert(loadfile(dirs[7]..'Core.lua','t',b.env))('RRT',b);b.Print=output
    b.SyncRaid(false,true);b.Sync.Flush()
    for k=1,175 do T=T+.1;b.Sync.frame:OnUpdate(.1);queue={} end
    b.Gossip.next=T+500
    players[j]=b
 end end
 for j,b in pairs(players)do b.Gossip.next=T+500 end
 local c=make(22,dirs[7],not fresh and M.Copy(samples[7]) or nil,true)
 local s,h,md=c.Sync,c.HistorySync,c.MainDirectory
 players[22]=c;queue={}
 local start=T
 c.eventFrame:OnEvent('ADDON_LOADED','RRT');s.frame:OnEvent('PLAYER_LOGIN')
 c.eventFrame:OnEvent('PLAYER_ENTERING_WORLD',true,false)
 c.TradeWindow.frame:OnEvent('PLAYER_ENTERING_WORLD')
 local first,bind,ready,asked,firstAns,chosent,history,foundOld,firstVisible,changedVis
 local got=0
 local pending={}
 local function recv(j,from,pre,m,ch)
  if j==22 and m:sub(1,4)=='M9!|' then firstAns=firstAns or T-start;got=got+1 end
  players[j].Sync.frame:OnEvent('CHAT_MSG_ADDON',pre,m,ch,names[from])
 end
 local function shown()
   local rows=c.Model.AccountRows(c.Data(),c.GuildMembers(),nil,'',false)
   local k=0
   for _,r in ipairs(rows) do if not r.pending then k=k+#r.characters end end
   return k
 end
 local cached=shown()
 for step=1,120*fps do
  T=start+step*dt
  for _,pkt in ipairs(pending[step] or {}) do
   local from,pre,m,ch,to=table.unpack(pkt)
   for j in pairs(players) do
    if j~=from and (ch=='GUILD' or ch=='WHISPER' and key(names[j])==key(to)) then recv(j,from,pre,m,ch) end
   end
  end
  pending[step]=nil
  if c.eventFrame.OnUpdate then c.eventFrame:OnUpdate(dt)end
  for j,b in pairs(players)do b.Sync.frame:OnUpdate(dt) end
  c.TradeWindow.frame:OnUpdate(dt)
  if not foundOld and (cached>0 or s.bound or c.currentGuildMembers) and (cached>0 or shown()>0) then foundOld=cached>0 and 0 or T-start end
  if s.bound and not bind and tag=='newerClear' then
   local k=key(names[3])
   local prev=s.notes[k]
   assert(md.io.apply(k,{value={main=false,guid=prev.value.guid},entry={id=string.rep('f',64),body={clock=prev.entry.body.clock+100,by=prev.entry.body.by}}}))
  end
  if s.bound then bind=bind or T-start end
  if md.rx and md.rx.peer then chosent=chosent or T-start end
  if md.asked then ready=ready or T-start end
  if h.last then history=history or T-start end
  if #queue>0 then
    for _,pkt in ipairs(queue)do if pkt[1]==22 and pkt[3]:sub(1,4)=='M9?|' then asked=asked or T-start end end
    pending[step+6]=queue;queue={}
  end
  if md.metrics and md.metrics.finish then
   local m=md.metrics
   print(('CASE %s | cached %d visible %.3f bound %.3f queryStart %.3f sent %.3f firstReply %.3f chosen %.3f complete %.3f duration %.3f history %.3f responses %d final %d refresh %.3f'):format(tag,cached,foundOld or -1,bind or -1,ready or -1,asked or -1,firstAns or -1,chosent or -1,m.finish-start,m.finish-m.start,history or -1,got,shown(),s.noteRefresh and s.noteRefresh-start or -1))
   print(md.Debug());io.stdout:flush()
   if ranks[22]=='Officer' then
    assert(not asked and m.wait=='complete' and m.source=='local Officer Notes' and shown()==87)
    return
   end
   assert(m.wait==(n==0 and 'no compatible directory partner' or (fresh or changed or tag=='newerClear') and 'complete' or 'same directory'))
   assert(shown()==(tag=='newerClear' and 86 or changed and 88 or 87))
   if tag=='newerClear' then assert(s.notes[key(names[3])].value.main==false and m.applied==0) end
   return
  end
 end
 error(md.Debug()..table.concat(c.msgs,' | '))
end
run('same1','Officer',false,false,1)
run('same5','Officer',false,false,5)
run('same10','Officer',false,false,10)
run('sameRegular','Member',false,false,1)
run('none','Member',false,false,0)
run('change1','Officer',false,true,1)
run('new','Officer',true,false,1)
run('newMember','Member',true,false,1)
if peers[7].version=='1.0.8' then return end
run('newerClear','Officer',false,false,1)
ranks[22]='Officer'
run('officerRegular','Member',false,false,1)
run('officerNew','Member',true,false,0)
