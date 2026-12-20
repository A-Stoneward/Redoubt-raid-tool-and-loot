-- Time the actual live commit and full history machinery with a simulated WoW transport.
-- Actual addon protocols and business code; only game APIs, clocks and chat transport are simulated.
-- Usage: texlua /path/to/tests/transfer500.lua from either release checkout.
local extra=arg[1]=='edge'
local lose=arg[1]=='batchloss';local lost,loseTag
local withheld=false
local pairOnly=false
-- Optional FIFO byte link per sender. This constrains delivery, never grants
-- the addon a faster scheduler; use RRT_BPS=1070 for the guild trace scenario.
local bps=tonumber(os.getenv('RRT_BPS'));local linkFree={}
local T,epoch=0,1700000000
math.randomseed(7391)
local names,ranks,main,chars,queue,chat={},{},{},{},{},{}
local N=20
-- Synthetic names only; same fixture and string lengths in both versions.
for i=1,N+1 do
 names[i]=i==1 and 'Stoneward Warr' or i==2 and 'Stoneward Test' or ('Raider'..string.char(64+i)..' Example')
 main[i]=i==1 and 'Stoneward' or i==2 and 'Test' or ('Raider'..string.char(64+i))
 ranks[i]=i==1 and 'Officer' or 'Member'
end
local stage='setup';local meter={}
local function record(pre,msg,ch,i)
 local kind=msg:match('^([%w?!]+)|') or 'other';local k=stage..' '..i..' '..ch..' '..kind
 local b=meter[k] or {0,0};meter[k]=b;b[1]=b[1]+#msg;b[2]=b[2]+1
end
local link='|cffa335ee|Hitem:16868:0:0:0|h[Simulation Pauldrons]|h|r'
local corpse='Creature-0-1-2-3-10363-00000001'
local function clock()return epoch+math.floor(T)end
local seen,blocked={},{}
local function make(i)
 local A={msgs={}}
 local E=setmetatable({},{__index=_G});E._G=E;A.env=E
 local function unit(u) if u=='NPC' and A.partner then return A.partner elseif u=='player' then return i elseif i<=N and type(u)=='string' then return tonumber(u:match('^raid(%d+)$')) end end
 E.time=clock;E.GetTime=function()return T end;E.GetServerTime=clock;E.debugprofilestop=function()return os.clock()*1000 end
 E.GetBuildInfo=function()return '1.60.1','71309',nil,16001 end
 E.GetNormalizedRealmName=function()return 'Forever' end
 E.GetGuildInfo=function(u)local j=unit(u);if j then return 'Artificial Intelligence',ranks[j] end end
 E.IsInGuild=function()return true end
 E.GetNumGuildMembers=function()return #names end
 E.GetGuildRosterInfo=function(j)return names[j],ranks[j],ranks[j]=='Officer' and 1 or 5,60,'Warrior','', '', i==1 and main[j] or '',(not pairOnly or j==1 or j==N+1),0,'WARRIOR',nil,nil,nil,nil,nil,('Player-1-%08x'):format(j) end
 E.UnitFullName=function(u)return names[unit(u)] end;E.UnitName=function(u)if u=='target' then return 'General Drakkisath' end;return E.UnitFullName(u) end
 E.UnitGUID=function(u)local j=unit(u);return j and ('Player-1-%08x'):format(j) or u=='target' and corpse or nil end
 E.UnitClass=function()return 'Warrior','WARRIOR',1 end
 E.UnitIsConnected=function(u)return unit(u)~=nil end;E.UnitIsUnit=function(a,b)return unit(a) and unit(a)==unit(b) end
 E.UnitIsGroupLeader=function(u)return i<=N and unit(u)==1 end
 E.IsInRaid=function()return i<=N end;E.IsInGroup=E.IsInRaid
 E.GetNumGroupMembers=function()return i<=N and N or 0 end
 E.GetNumSubgroupMembers=function()return 0 end
 E.GetLootMethod=function()return 'master',nil,1 end
 E.GetInstanceInfo=function()return 'Upper Blackrock Spire','raid' end;E.UnitIsDeadOrGhost=function(u)return u=='target' end
 E.GetNumLootItems=function()return 1 end;E.GetLootSlotLink=function()return link end
 E.GetLootSlotInfo=function()return 1,'Simulation Pauldrons',1,4,4 end;E.GetLootSourceInfo=function()return corpse,1 end
 E.GetItemInfo=function()return 'Simulation Pauldrons',link,4,100,60,'Armor','Plate',1,'INVTYPE_SHOULDER',1,0,4,4 end
 E.C_Container={GetContainerNumSlots=function(b)return b==0 and 1 or 0 end,GetContainerItemInfo=function(b,s)if not A.bagEmpty and b==0 and s==1 then return {stackCount=1,hyperlink=link,isLocked=false} end end}
 E.ItemLocation={CreateFromBagAndSlot=function()return {} end};E.C_Item={GetItemGUID=function()return 'Item-1-ABCD' end}
 E.CreateFrame=function()return {RegisterEvent=function()end,UnregisterEvent=function()end,SetScript=function(s,k,f)s[k]=f end}end
 E.RegisterAddonMessagePrefix=function()return true end
 E.SendAddonMessage=function(pre,msg,ch,to)assert(#msg<=255);record(pre,msg,ch,i);if msg:sub(1,2)=='F3' then seen[msg:sub(1,3)]=(seen[msg:sub(1,3)] or 0)+1 end;local at=T;if bps then at=math.max(T,linkFree[i] or T)+#msg/bps;linkFree[i]=at end;queue[#queue+1]={i,pre,msg,ch,to,at};return true end
 E.SendChatMessage=function(m,ch)chat[#chat+1]={i,m,ch} end
 local dir='RedoubtRaidTool/'
 local toc=assert(io.open(dir..'RedoubtRaidTool.toc'));local src=toc:read('*a');toc:close()
 A.version=assert(src:match('## Version: ([%d.]+)'));A.Print=function(m)A.msgs[#A.msgs+1]=m end
 for f in src:gmatch('[^\r\n]+') do if f:match('%.lua$') then local loader=assert(loadfile(dir..f,'t',E))
 if not ({['UI.lua']=true,['Core.lua']=true,['Theme.lua']=true,['BuffAlert.lua']=true})[f] then loader('RRT',A) end end end
 A.Data=function()return A.db.profiles.Guild end;A.Roster=A.Compat.Roster;A.RaidRoster=A.Roster;A.GuildMembers=A.Compat.GuildMembers
 A.SyncRaid=function()A.Model.SyncRaid(A.Data(),A.Roster(),A.GuildMembers(),names[i],clock(),true) end
 A.db={profile='Guild',schema=2,profiles={Guild=A.Model.New()},ui={syncDebug=i==22}};A.Model.OpenSeason(A.db)
 A.Sync.Init();while not A.Sync.Bind() do end;A.Group.Init();A.Sync.nonce=clock()..'-'..i
 return A
end
local frame=1/(tonumber(os.getenv('RRT_FPS')) or 20)
local function step()
 T=T+frame
 for _,c in ipairs(chars) do
 c.Sync.frame.OnUpdate(c.Sync.frame,frame)
 c.Group.Tick(frame)
 end
 local q,waiting={},{};for _,p in ipairs(queue)do local dest=p[6]<=T and q or waiting;dest[#dest+1]=p end;queue=waiting
 for _,p in ipairs(q) do
 local from,pre,m,ch,to=table.unpack(p);local tag=m:match('^J2|([^|]+)|');local part=tonumber(m:match('^J2|[^|]+|(%d+)|'))
 for j,c in ipairs(chars) do if c.Compat.Actor()~=names[from] and (ch=='GUILD' or ch=='WHISPER' and c.Compat.RosterNameKey(to)==c.Compat.RosterNameKey(c.Compat.Actor()) or ch=='RAID' and c.env.IsInRaid() and from<=N) then
 local skip=false;local b=tag and blocked[tag]
 if b and j==b.who and (b.all or b.n==part) then skip=true;b.hit=true end
 if lose and not lost and from==1 and stage=='full' and ch=='WHISPER' then
    local serial,part,payload=m:match('^H9|[^|]+|[ir]|(%d+)|(%d+)|%d+|(.*)$')
    if part=='1' and payload:match('^~85|2|') then loseTag=serial end
    if serial and serial==loseTag and part=='2' then lost=true;skip=true end
 end
 if not skip then
 if pre==c.Sync.prefix then
 local hidden
 if extra and c.Compat.Actor()==names[N+1] and stage=='boss' and m:sub(1,3)=='K4|' and not withheld then
    -- Simulate receiving the kill before this checkpoint is available.
    local db=c.Data();for k,e in ipairs(db.ledger)do if e.kind=='checkpoint' then hidden={k,e};db.ledger[k]={id=-1};break end end
    withheld=true
 end
 c.Sync.Receive(pre,m,ch,names[from]);if hidden then c.Data().ledger[hidden[1]]=hidden[2] end;
 elseif pre==c.Group.prefix then assert(j<=N);c.Group.Receive(pre,m,ch,names[from]) end
 end
 end end end
end
local function wait(label,f,limit)
 local from=T
 while not f() and T-from<(limit or 120)do step() end
 assert(f(),label..' timed out');return T-from
end
local function ticks(n)for _=1,math.ceil(n/frame) do step() end end

for i=1,N+1 do chars[i]=make(i)end
local a,b=chars[1],chars[N+1];local d=a.Data()
for _,c in ipairs(chars)do c.SyncRaid=nil end
local function roster(c)c.Model.SyncRaid(c.Data(),c.Roster(),c.GuildMembers(),c.Compat.Actor(),clock(),true) end
a.SyncRaid=function()roster(a)end
local notes={};for i,name in ipairs(names) do notes[a.Compat.RosterNameKey(name)]={main=main[i]}end
a.Sync.PublishNotes(d,notes);roster(a);a.Sync.Commit(d)
local function every(f)for i,c in ipairs(chars)do if not f(c,i)then return false end end;return true end
wait('guild',function()return every(function(c,i)return c.Data().players[main[2]] and (i==1 or c.Versions.Allows(names[1]))end)end)
a.Model.StartRaid(d,'UBRS',names[1],clock());roster(a);local members={};for i=1,N do members[i]=names[i]end
a.Model.Checkpoint(d,'Start',members,names[1],clock());a.Sync.Commit(d)
local raid=d.activeRaid;wait('raid',function()return every(function(c)return c.Data().raids[raid]end)end);ticks(12)
a.Sync.Dirty(d);a.Sync.Commit(d);ticks(5)
local function report(label,elapsed)
 local bytes,packets=0,0
 for k,v in pairs(meter)do local phase,ix,channel,kind=k:match('^(%w+) (%d+) (%w+) ([%w?!]+)$')
   if phase==label and ((label=='full' and channel~='RAID' and channel~='PARTY') or (ix=='1' and channel=='GUILD' and (kind=='J2' or kind=='K4'))) then bytes=bytes+v[1];packets=packets+v[2] end
 end
 print(('%s %s %.2fs %d B %d packets'):format(a.version,label,elapsed,bytes,packets))
end
stage='manual';local start=T
local e=a.Model.MainPoints(d,main[2],'gp',10,'Manual +10 GP',names[1],clock());a.Sync.Commit(d)
wait('manual',function()return every(function(c)return c.Data().players[main[2]].gp==60 and c.Sync.store.entries[a.Sync.lastEntry.id]end)end);report(stage,T-start);stage='settle';ticks(4)
stage='boss';start=T;local checks={};for i=1,N do checks[i]={character=names[i],bossKill=true,topDamage=i==2,death=i==3}end
if extra then checks[4].majorFuckup=true;checks[5].bossKill=false end
a.BossChat.Confirm(d,'General Drakkisath',names[1],clock(),checks);a.Sync.Commit(d)
local bossTx=a.Sync.lastEntry
wait('boss',function()return every(function(c)
 if not c.Sync.store.entries[bossTx.id] then return false end
 for j=1,N do if c.Data().players[main[j]].ep~=(j==2 and 6 or j==3 and 4 or extra and (j==4 or j==5) and 0 or 5) then return false end end
 return c.Data().raids[raid].bosses['General Drakkisath']~=nil
end)end);report(stage,T-start);stage='settle';ticks(3)
if extra then
 assert(withheld,'test never withheld a roster')
 local found=false;for k,v in pairs(meter)do if k:match('^boss .* WHISPER K4%?$') and v[2]>0 then found=true end end;assert(found)
 local zero,noAward=false,true
 for _,v in ipairs(b.Data().ledger)do if v.boss==bossTx.body.op.events[1].id then
   if v.main==main[4] and v.delta==0 and v.reason:find('Major fuckup',1,true) and v.before==v.after then zero=true end
   if v.main==main[5] then noAward=false end
 end end;assert(zero and noAward)
 print('PASS: missing roster repaired by whisper; zero-net and excluded Main preserved')
end
a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d);wait('end',function()return every(function(c)return c.Data().raids[raid].finish end)end);ticks(5)
-- Only the officer and the returning member are online for Full History Sync.
-- Everyone shares the same prefix; discard exactly these 500 broadcasts to the offline member.
pairOnly=true;chars={a,b};local original={};local function count(c)local n=0;for _ in pairs(c.Sync.store.entries)do n=n+1 end;return n end
local prefixCount=count(b);local prefixRows=#b.Data().ledger
stage='seed'
for i=1,500 do
 local p=a.Model.MainPoints(d,main[(i-1)%N+1],'gp',10,'Manual +10 GP',names[1],clock()+i);a.Sync.Commit(d);local env=a.Sync.lastEntry
 assert(env.body.op.events[1].id==p.id);original[#original+1]=env
 for k,j in pairs(a.Sync.jobs)do if j.groupHistory then a.Sync.jobs[k]=nil end end
end
assert(count(a)==prefixCount+500 and count(b)==prefixCount)
-- Allow the source to finish its local fingerprint independently of the timed run.
wait('source fingerprint',function()return a.FullHistory.ReadyRoot()end,300);ticks(3)
stage='full';start=T;b.Sync.RefreshHistory();assert(b.HistorySync.run)
local first,finalWrite,restarted,during
local extraN=0
repeat step();if not first and count(b)>prefixCount then first=T-start end
 if arg[1]=='restart' and not restarted and count(b)>=prefixCount+85 then
    b.HistorySync.StopFull('client reloaded');local db=b.db;local num=count(b)
    local fresh=make(N+1);fresh.db=db;fresh.SyncRaid=nil;while not fresh.Sync.Bind() do end
    b=fresh;chars[2]=b;restarted=true;assert(count(b)==num)
    ticks(8);b.Sync.RefreshHistory();assert(b.HistorySync.run)
 end
 if arg[1]=='concurrent' and not during and count(b)>=prefixCount+85 then
    local e=a.Model.MainPoints(d,main[2],'gp',2,'Live during full sync',names[1],clock()+501)
    a.Sync.Commit(d);during=a.Sync.lastEntry;assert(during.body.op.events[1].id==e.id);extraN=1
 end
 if not finalWrite and count(b)==prefixCount+500+extraN then finalWrite=T-start end
until (not b.HistorySync.run) or T-start>2400
assert(not b.HistorySync.run and first and finalWrite,'incomplete: '..b.Sync.HistoryStatus())
assert(count(b)==prefixCount+500+extraN and #b.Data().ledger==prefixRows+500+extraN)
assert(arg[1]~='restart' or restarted);assert(arg[1]~='concurrent' or during and b.Journal.Equal(during,b.Sync.store.entries[during.id]))
assert(a.FullHistory.ReadyRoot() and a.FullHistory.ReadyRoot()==b.FullHistory.ReadyRoot())
for _,env in ipairs(original)do assert(b.Journal.Equal(env,b.Sync.store.entries[env.id]))end
for j=1,N do assert(d.players[main[j]].gp==b.Data().players[main[j]].gp)end
assert(not lose or lost,'fault injection did not drop a history fragment')
if a.version=='1.0.6' and arg[1]=='concurrent' then assert(b.Sync.replayCount==0,'suffix replayed entire journal') end
report(stage,T-start);print(('first/last commit %.2f/%.2fs, checked 500 original records'):format(first,finalWrite))
