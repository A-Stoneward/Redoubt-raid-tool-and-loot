-- RRT_SEED=.../RedoubtRaidTool texlua tests/fullsync108.lua [previous addon directory] [current addon directory]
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
 E.GetGuildRosterInfo=function(j)return names[j],ranks[j],ranks[j]=='Officer' and 1 or 5,60,'Warrior','', '', (i==1 or i==21) and main[j] or '',i==1 or (j>=21 and j<=21+online),0,'WARRIOR',nil,nil,nil,nil,nil,('Player-1-%08x'):format(j) end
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

-- Use one serialized state for both runs; exclude unrelated scheduled repairs
-- on the already logged-in peers after the simulated jump to the next day.
local baseline=T
local function suite(path)
T=baseline;online=1;queue={};dirs[7]=path
prepare(7);T=T+86400
local function key(s) return a.Compat.RosterNameKey(s) end
local dests={}
for j=21,150 do dests[key(names[j])]=j end
local players={[21]=peers[7]}
local function ensure(n)
 online=n
 for j=23,21+n do
  if not players[j] then
   local p=make(j,dirs[7],M.Copy(samples[7]))
   p.SyncRaid=nil
   for k=1,160 do T=T+.1;p.Sync.frame:OnUpdate(.1);queue={} end
   assert(p.FullHistory.ReadyRoot()==root)
   players[j]=p
  end
 end
end
local function measure(n,silent,fps,mode)
 ensure(n)
 online=n+silent
 T=T+160
 local dT=1/fps;local between=math.floor(.05*fps+.5)
 local c=make(22,dirs[7],M.Copy(samples[7]),true)
 local s,h=c.Sync,c.HistorySync
 players[22]=c;queue={}
 for j=21,n+21 do if j~=22 then
   local b=players[j];b.Gossip.next=T+120;b.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE')
   b.Sync.frame:OnUpdate(dT)
   assert(b.FullHistory.ReadyRoot()==root)
 end end
 queue={}
 local start=T
 c.eventFrame:OnEvent('ADDON_LOADED','RRT');s.frame:OnEvent('PLAYER_LOGIN')
 c.eventFrame:OnEvent('PLAYER_ENTERING_WORLD',true,false)
 c.TradeWindow.frame:OnEvent('PLAYER_ENTERING_WORLD')
 local runref,count,scans,probes,requests,response,total= nil,0,0,0,0,0,0
 local lastMatched,lastReply,init=0,0
 local queued={}
 local function receive(j,from,pre,m,ch)
   local b=players[j]
   if b and j<=n+21 and j~=from and (pre==b.Sync.prefix or pre==b.Sync.prefix..'R')then
     if j==22 and m:sub(1,4)=='FV!|' and h.run then lastReply=T-h.run.start end
     b.Sync.frame:OnEvent('CHAT_MSG_ADDON',pre,m,ch,names[from])
   end
 end
 for f=1,60*fps do
  T=start+f*dT
  for _,pkt in ipairs(queued[f] or {}) do
   local from,pre,m,ch,to=table.unpack(pkt)
   if ch=='GUILD' then for j=21,21+n do receive(j,from,pre,m,ch) end
   elseif ch=='WHISPER' then local j=dests[key(to)];assert(j,to);receive(j,from,pre,m,ch) end
  end
  queued[f]=nil
  if c.eventFrame.OnUpdate then c.eventFrame:OnUpdate(dT)end
  if s.bound and not init then
   init=T-start
   assert(s.startupMode=='cached' and c.FullHistory.ReadyRoot()==root and not h.run)
   if mode=='full' then s.RefreshHistory() end
  end
  for j=21,21+n do players[j].Sync.frame:OnUpdate(dT) end
  c.TradeWindow.frame:OnUpdate(dT)
  if #queue>0 then
    for _,p in ipairs(queue)do
     local from,pre,m,ch,to=table.unpack(p)
     if from==22 then
      if m:sub(1,4)=='FV?|' then scans=scans+1 end
      if ch=='WHISPER' and m:sub(1,4)=='RV?|' and h.run and m:sub(-#h.run.id)==h.run.id then probes=probes+1 end
      if m:sub(1,4)=='HF2?' then requests=requests+1 end
     elseif m:sub(1,4)=='FV!|' then response=response+1 end
    end
    queued[f+between]=queue;queue={}
  end
  runref=h.run or runref
  if runref and mode=='full' then
    local x=0;for _,p in pairs(runref.selected)do if p.confirmedRoot then x=x+1 end end
    if x>count then lastMatched=T-runref.start;count=x end
  end
  if runref and not h.run then break end
 end
 local r=assert(runref,table.concat(c.msgs,' | '))
 print(('RESULT %s %s %d FPS %d app %d silent | bind %.3f | RTT %.3f | last reply %.3f | matched %.3f | discovery %.3f | sync %.3f | including startup %.3f | confirmed %d | probes %d | FV? %d FV! %d HF2? %d | RX/TX %d/%d | %s'):format(c.version,mode,fps,n,silent,init,(r.first or 0)-(r.broadcastAt or 0),lastReply,lastMatched,(r.discoveryDone or 0)-r.start,T-r.start,T-start,count,probes,scans,response,requests,c.SyncTrace.Received(r),r.tx,tostring(h.last)))
 io.stdout:flush()
 assert(r.tx==0 and c.SyncTrace.Received(r)==0 and c.FullHistory.ReadyRoot()==root and not h.run)
 if mode=='full' and c.version=='1.0.8' then assert(lastMatched==lastReply and requests==0) end
 if mode=='full' then assert(count==n and r.completed==n and #r.probes==silent and probes==silent and scans==1 and response==n and not h.last:find('partial'),table.concat(c.msgs,' | '))
 else assert(h.last=='login sync over, no updates') end
end
for _,pair in ipairs({{1,0},{5,0},{10,0},{10,10},{10,30},{20,0},{20,20},{30,0},{40,0}})do
 measure(pair[1],pair[2],120,'full')
end
measure(40,0,120,'login')
measure(10,30,120,'login')
measure(10,0,60,'full')
measure(40,0,60,'full')
end
suite(dirs[7])
if arg[2] then collectgarbage();suite(arg[2]..'/') end
