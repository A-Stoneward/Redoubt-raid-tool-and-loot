-- Run from repo root: texlua tests/raid20.lua [faults]. No WoW installation needed.
-- Actual addon protocols and business code; only game APIs, clocks and chat transport are simulated.
local multi=arg[1]=='raidclose116' or arg[1]=='multi' or arg[1]=='parallel' or arg[1]=='release100'
local leaders={1,11};local masters={1,11}
local switched={}
local function team(i) return switched[i] or (i<=10 and 1 or i<=20 and 2 or 0) end
local function units(i) local a={};for j=1,20 do if not multi or team(j)==team(i) then a[#a+1]=j end end;return a end
local faults=arg[1]=='faults'
local previous=os.getenv('RRT_PREVIOUS')
local mixed=arg[1]=='mixed' and assert(previous,'set RRT_PREVIOUS to an extracted 0.8.2 addon folder')
local wipe=arg[1]=='wipe'
local T,epoch=0,1700000000
math.randomseed(7391)
local names,ranks,main,chars,queue,chat={},{},{},{},{},{}
for i=1,23 do names[i]=i==1 and 'Stoneward Warr' or ('Player '..string.char(64+i))
 ranks[i]=(i==1 or i==21 or multi and (i==11 or i==12)) and 'Officer' or 'Member';main[i]='Account'..string.char(64+i) end
main[19]=main[18] -- two raiders, one EP account
local link='|cffa335ee|Hitem:16868:0:0:0|h[Simulation Pauldrons]|h|r'
local corpse='Creature-0-1-2-3-10363-00000001'
local function clock()return epoch+math.floor(T)end
local seen,blocked={},{}
local archiveStream,archiveLost
local function make(i,source,saved,setup)
 local A={msgs={}}
 local E=setmetatable({},{__index=_G});E._G=E;A.env=E
 local function unit(u) if u=='NPC' and A.partner then return A.partner elseif u=='player' then return i elseif i<=20 and type(u)=='string' then local n=tonumber(u:match('^raid(%d+)$'));return n and (units(i)[n]) end end
 E.time=clock;E.GetTime=function()return T end;E.GetServerTime=clock;E.debugprofilestop=function()return os.clock()*1000 end
 E.GetBuildInfo=function()return '1.60.1','71309',nil,16001 end
 E.GetNormalizedRealmName=function()return 'Forever' end
 E.GetGuildInfo=function(u)local j=unit(u);if j then return 'Simulation',ranks[j] end end
 E.IsInGuild=function()return true end
 E.GetNumGuildMembers=function()return #names end
 E.GetGuildRosterInfo=function(j)return names[j],ranks[j],ranks[j]=='Officer' and 1 or 5,60,'Warrior','', '', i==1 and main[j] or '',true,0,'WARRIOR',nil,nil,nil,nil,nil,('Player-1-%08x'):format(j) end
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
 E.CreateFrame=function()return {RegisterEvent=function()end,UnregisterEvent=function()end,SetScript=function(s,k,f)s[k]=f end}end
 E.RegisterAddonMessagePrefix=function()return true end
 E.SendAddonMessage=function(pre,msg,ch,to)assert(#msg<=255);if msg:sub(1,2)=='F3' then seen[msg:sub(1,3)]=(seen[msg:sub(1,3)] or 0)+1 end;queue[#queue+1]={i,pre,msg,ch,to};return true end
 E.SendChatMessage=function(m,ch)chat[#chat+1]={i,m,ch} end
 local oldClient=(arg[1]=='lootqueue' or arg[1]=='raidawards' or arg[1]=='decayreminder' or arg[1]=='guildranks') and previous and i==20 or mixed and i==23 or arg[1]=='checkpoint-mixed' and i==4
    or (arg[1]=='release101' or arg[1]=='release102') and previous and i==22
 local dir=source or oldClient and (assert(previous,'set RRT_PREVIOUS to an extracted older addon')..'/') or 'RedoubtRaidTool/'
 local toc=assert(io.open(dir..'RedoubtRaidTool.toc'));local src=toc:read('*a');toc:close()
 A.version=assert(src:match('## Version: ([%d.]+)'));A.Print=function(m)A.msgs[#A.msgs+1]=m end
 for f in src:gmatch('[^\r\n]+') do if f:match('%.lua$') then local loader=assert(loadfile(dir..f,'t',E))
 if not ({['UI.lua']=true,['Core.lua']=true,['Theme.lua']=true,['BuffAlert.lua']=true})[f] then loader('RRT',A) end end end
 A.Data=function()return A.Sync.guest or A.db.profiles[A.db.profile] end;A.Roster=A.Compat.Roster;A.RaidRoster=A.Roster;A.GuildMembers=A.Compat.GuildMembers
 A.SyncRaid=function()A.Model.SyncRaid(A.Data(),A.Roster(),A.GuildMembers(),names[i],clock(),true) end
 A.db=saved or {profile='Guild',schema=2,profiles={Guild=A.Model.New()},ui={syncDebug=i==22}};A.Model.OpenSeason(A.db)
 if setup then setup(E,i,unit,A) end
 A.Sync.Init()
 -- Guild-switch tests advance the game clock themselves, including time
 -- spent waiting for a missing realm, roster or guild.
 if arg[1]~='release113' then
    local attempts=0
    while not A.Sync.Bind() do attempts=attempts+1;assert(attempts<100000,'guild bind stalled') end
 end
 A.Group.Init();A.Sync.nonce=clock()..'-'..i
 return A
end
local frame=1/20
local deliveryFault
local function step()
 T=T+frame
 for _,c in ipairs(chars) do
 c.Sync.frame.OnUpdate(c.Sync.frame,frame)
 c.Group.Tick(frame)
 end
 local q=queue;queue={}
 for _,p in ipairs(q) do
 local from,pre,m,ch,to=table.unpack(p);local tag=m:match('^J2|([^|]+)|');local part=tonumber(m:match('^J2|[^|]+|(%d+)|'));if m:sub(1,3)=='K4|' then tag=m;part=1 end
 for j,c in ipairs(chars) do if j~=from and (ch=='GUILD' or ch=='WHISPER' and c.Compat.RosterNameKey(to)==c.Compat.RosterNameKey(names[j]) or ch=='RAID' and j<=20 and from<=20 and (not multi or team(j)==team(from))) then
 local skip=deliveryFault and deliveryFault(from,j,pre,m,ch);
 if archiveStream and not archiveLost and from==1 and j==23 and ch=='WHISPER' then
    local serial,part,payload=m:match('^H9|[^|]+|[ir]|(%d+)|(%d+)|%d+|(.*)$')
    if part=='1' and payload:match('^~85|') then archiveStream=serial end
    if serial==archiveStream and part=='2' then archiveLost=true;skip=true end
 end;local b=tag and blocked[tag]
 if b and (j==b.who or j==b.also) and (b.all or b.n==part) then skip=true;b.hit=true end
 if not skip then
 if pre==c.Sync.prefix or pre==c.Sync.prefix..'R' then c.Sync.Receive(pre,m,ch,names[from]);if faults and tag and j==22 then c.Sync.Receive(pre,m,ch,names[from]) end
 elseif pre==c.Group.prefix then assert(j<=20);c.Group.Receive(pre,m,ch,names[from]) end
 end
 end end end
end
local function wait(label,f,limit)
 local from=T
 repeat if f() then print(('%-27s %.2fs'):format(label,T-from));return end;step() until T-from>(limit or 65)
 for k,v in pairs(seen) do print(k,v) end;for _,i in ipairs({1,2,22,23}) do local c=chars[i];print('DIAG',i,c.Sync.HistoryStatus(),table.concat(c.msgs,' | '));for _,t in pairs(c.Sync.rx) do print('assembly',t.id,t.c,t.n,t.live,t.tries,c.Versions.Compact(t.peer)) end end
 error(label..' timed out: '..tostring(T)..' '..table.concat(chars[22].msgs,' | '))
end
local function all(f) for i,c in ipairs(chars) do if not f(c,i) then return false end end;return true end
local function some(s,pat) for _,v in ipairs(s) do if v:find(pat,1,true) then return true end end end
local function ticks(n)for _=1,math.ceil(n/frame) do step() end end
local function history(c,id) local n=0;for _,g in ipairs(c.Model.HistoryFolders(c.Data())) do for _,row in ipairs(g.rows) do if row.event.id==id then n=n+1 end end end;return n end
local function job(c,id) for eid,x in pairs(c.Sync.store.entries) do for _,y in ipairs(x.body.op and x.body.op.events or {}) do if y.id==id then local j=assert(c.Sync.jobs['E:*:'..eid]);return j.direct or j.id,eid end end end end
if arg[1]=='release113' then
 assert(loadfile('tests/release113.lua'))()(make,names,ranks,clock,function(dt)T=T+dt end,previous)
 return
end
if arg[1]=='startup114' then
 assert(loadfile('tests/startup114.lua'))()(make,names,main,clock,function(dt)T=T+dt end,link,previous)
 return
end
if arg[1]=='directory114' or arg[1]=='writer114' or arg[1]=='fresh114' or arg[1]=='roster114' or arg[1]=='select114' or arg[1]=='pipeline114' or arg[1]=='speed114' or arg[1]=='frame114' then
 assert(loadfile('tests/'..arg[1]..'.lua'))()(make,names,main,ranks,clock,function(dt)T=T+dt end,link,previous)
 return
end
if arg[1]=='tailRetry' then
 local a=make(1)
 local h,f=a.HistorySync,a.FullHistory
 local peer=a.Compat.RosterNameKey(names[2])
 local pk=string.rep('1',64)
 local root,goal=string.rep('a',64),string.rep('b',64)
 local view={root=root,n=1,bad={}}
 a.Sync.head={[pk]={n=1,id=root}};a.Sync.streams={[pk]={[1]=root}}
 a.Sync.dirty=false;a.HistoryFingerprint.View=function() return view end
 a.Versions.Allows=function() return true end
 h.io.raw=function(_,_,sent) if sent then sent(true) end end
 local requests,checks=0,0
 h.io.packet=function(o,to,priority,tag)
    if o.k=='askTail' then
       requests=requests+1
       local j={tag=tag,i=1};a.Sync.jobs[tag]=j;return j
    elseif o.k=='check' then checks=checks+1 end
 end
 h.Start('full');local r=h.run;r.discoveryDone=true;f.Enqueue(r,peer)
 local function tick(dt) T=T+dt;f.Run(r,function() end) end
 tick(0);local c=r.selected[peer]
 local function reply(k,extra)
    extra=extra or {};extra.k=k;extra.run=c.run;extra.side='r';f.Handle(extra,peer)
 end
 reply('heads',{h={[pk]={n=2,id=goal}},root=goal,n=2,fmt=2})
 assert(requests==1)
 tick(25);assert(requests==1)
 assert(a.SyncDebug.Live(r):find('askTail in local send queue',1,true))
 local function flushed()
    a.Sync.jobs[c.tailRequest.tag]=nil;tick(0)
 end
 flushed()
 for i=1,5 do T=T+8;f.Part(peer,c.run,'r');tick(0) end
 assert(requests==1 and a.SyncDebug.Live(r):find('askTail if idle in 12.0 s',1,true))
 f.Part(peer,c.run,'i',true);f.Part(peer,'unrelated','r')
 tick(12);assert(requests==2);flushed()
 tick(23);assert(requests==2);tick(1);assert(requests==3);flushed()
 tick(47);assert(requests==3);tick(1);assert(requests==4);flushed()
 f.Part(peer,c.run,'r');tick(12);assert(requests==5)
 local queued=c.tailRequest
 f.Part(peer,c.run,'r')
 assert(not a.Sync.jobs[queued.tag] and not c.tailRequest)
 tick(12);assert(requests==6);flushed()
 view.root=goal;view.n=2
 assert(not c.same and checks==0)
 reply('streamEnd');tick(0);assert(checks==1 and not c.same)
 reply('done',{root=root,a=0,b=0});assert(not c.same)
 reply('done',{root=goal,a=0,b=0});tick(0)
 assert(c.confirmedRoot==goal and requests==6)
 print('PASS: queued, progressing and stalled askTail; backoff, streamEnd recovery, queue report and final root')
 return
end
if arg[1]=='busyFull' then
 local a=make(1)
 local h,f=a.HistorySync,a.FullHistory
 h.io.raw=function(_,_,sent) if sent then sent(true) end end
 local fedor,other=a.Compat.RosterNameKey(names[2]),a.Compat.RosterNameKey(names[3])
 local root=string.rep('a',64)
 a.HistoryFingerprint.View=function() return {root=root,bad={}} end
 a.Versions.Allows=function() return true end
 a.Sync.dirty=false
 local function start()
    h.run=nil;h.Start('full')
    local r=h.run;r.discoveryDone=true
    f.Enqueue(r,fedor);return r
 end
 local result
 local function tick(r) f.Run(r,function(_,v) result=v end) end
 local function reply(c,k,id)
    f.Handle({side='r',run=c.run,k=k,fmt=2,a=0,b=0,root=id},c.peer)
 end
 local function busy(c)
    reply(c,'busy');T=T+8;reply(c,'busy')
 end
 local r=start();f.Enqueue(r,other);tick(r)
 local first=r.selected[fedor]
 reply(first,'busy');reply(first,'busy');tick(r)
 assert(r.active==fedor,'duplicate busy deferred the peer')
 T=T+8;first.progress=T;reply(first,'busy');tick(r)
 assert(r.active==fedor,'progress did not restart busy observation')
 T=T+8;reply(first,'busy');tick(r)
 assert(not r.active and first.retired and not r.selected[fedor].confirmedRoot)
 tick(r);assert(r.active==other)
 reply(r.selected[other],'equal',root);tick(r)
 assert(r.selected[other].confirmedRoot==root)
 tick(r);assert(not r.active and not result)
 T=T+16;tick(r);local retry=r.selected[fedor]
 assert(r.active==fedor and retry.run~=first.run)
 reply(first,'equal',root);assert(not retry.same,'late confirmation accepted')
 local stale=root;root=string.rep('b',64);f.epoch=f.epoch+1
 reply(retry,'equal',stale);assert(not retry.same,'stale fingerprint accepted')
 tick(r);reply(retry,'equal',root);tick(r)
 assert(retry.confirmedRoot==root)
 tick(r);assert(r.active==other,'earlier peer requires updated root')
 reply(r.selected[other],'equal',root);tick(r);tick(r)
 assert(result=='complete' and r.completed==2)
 result=nil;r=start();tick(r)
 for i=1,3 do
    busy(r.selected[fedor]);tick(r)
    T=T+31;tick(r)
 end
 assert(result=='partial' and r.completed==0)
 print('PASS: busy peer rotated, retried with fresh fingerprint, stale replies rejected; permanent busy remains partial')
 return
end
if arg[1]=='auto114' or arg[1]=='linkedNote' then
 assert(loadfile('tests/auto114.lua'))()(make,names,main,ranks,clock,function(dt)T=T+dt end,link)
 return
end
if arg[1]=='trace104' then
 assert(loadfile('tests/trace104.lua'))()(chars,make,names,main,ticks,clock)
 return
end
-- RRT_PREVIOUS points at the released 0.9.8 addon for the Season 1 simulation.
local migrating=arg[1]=='season2' or arg[1]=='mixed98' or arg[1]=='upgrade100'
for i=1,#names do chars[i]=make(i,migrating and (assert(previous)..'/') or nil) end
local a=chars[1];local d=a.Data();local rd=a.Roster();assert(#rd==(multi and 10 or 20) and #chars==23)
-- Drive normal directory discovery; roster sync is explicitly invoked by the simulated roster event.
for _,c in ipairs(chars) do c.SyncRaid=nil end
local function roster(c)c.Model.SyncRaid(c.Data(),c.Roster(),c.GuildMembers(),c.Compat.Actor(),clock(),true) end
a.SyncRaid=function()roster(a) end
local notes={};for i,name in ipairs(names) do notes[a.Compat.RosterNameKey(name)]={main=main[i]} end
a.Sync.PublishNotes(d,notes);roster(a);a.Sync.Commit(d)
-- The directory and account ledger travel independently. Raid actions require both.
wait('guild setup',function()return all(function(c)
    if c~=a and not c.Versions.Allows(names[1]) then return false end
    for i=1,20 do
        local note=c.Sync.notes[c.Compat.RosterNameKey(names[i])]
        if not note or note.value.main~=main[i] then return false end
        -- The other raid's leader registers team 2 when that raid starts below.
        if (not multi or team(i)==1) and not c.Data().players[main[i]] then return false end
    end
    return true
end) end)
if arg[1]=='artwork' then
 assert(loadfile('tests/artwork.lua'))()(a)
 return
end
if arg[1]=='tools119' then
 assert(loadfile('tests/tools119.lua'))()(a,names)
 return
end
if arg[1]=='raidpicker' then
 assert(loadfile('tests/raidPicker.lua'))()(a,chars[2],names[1],clock,wait)
 return
end
if arg[1]=='bossprogress' then
 assert(loadfile('tests/bossProgress.lua'))()(a,chars[2],names[1],clock,wait)
 return
end
if arg[1]=='decayreminder' then
 assert(loadfile('tests/decayReminder.lua'))()(a,chars,names,main,ranks,clock,ticks,wait,all,make,function(stamp) epoch=stamp-math.floor(T) end)
 return
end
if arg[1]=='offlineWhisper' or arg[1]=='staleWhisper' then
 assert(loadfile('tests/offlineWhisper.lua'))()(a,chars,names,wait,ticks,arg[1]=='staleWhisper')
 return
end
if arg[1]=='directory118' then
 local n=a.MainDirectory
 local raw=n.io.raw
 local broadcasts=0
 n.io.raw=function(msg,...)
    if msg:sub(1,4)=='M9~|' then broadcasts=broadcasts+1 end
    return raw(msg,...)
 end
 n.rosterStamp=T;n.beacon=0;n.Tick(true)
 while n.work[1] do n.Work() end
 local root=assert(n.cached).hash
 local msg='M9~|'..a.season..'|'..root
 n.beacon=T+1;n.Raw(msg,names[21],true,'GUILD')
 assert(n.beacon>=T+90 and n.beacon<=T+108)
 local due=n.beacon
 n.Raw(msg,names[23],false,'GUILD')
 n.Raw('M9~|'..a.season..'|'..string.rep('0',32),names[21],true,'GUILD')
 assert(n.beacon==due)
 n.announce=true;n.beacon=T
 n.Raw(msg,names[21],true,'GUILD');assert(n.beacon==T)
 local prior=broadcasts;n.Tick(true)
 while n.work[1] do n.Work() end
 assert(broadcasts==prior+1)
 -- Exercise the real event handler with both events in one coalescing window.
 local env=a.env;local timer
 env.C_Timer={After=function(_,fn)assert(not timer);timer=fn end}
 assert(loadfile('RedoubtRaidTool/Core.lua','t',env))('RRT',a)
 local scans,localReads=0,0
 a.RefreshClasses=function()scans=scans+1 end
 a.Model.SyncRaid=function()localReads=localReads+1;return {} end
 a.eventFrame:OnEvent('GROUP_ROSTER_UPDATE');timer();timer=nil
 assert(scans==0 and localReads==1)
 a.eventFrame:OnEvent('GUILD_ROSTER_UPDATE');a.eventFrame:OnEvent('GROUP_ROSTER_UPDATE')
 timer();assert(scans==1 and localReads==1)
 print('PASS: M9 matching officer, changed directory, coalesced guild and group events')
 return
end
if arg[1]=='discovery117' then
 local id=a.Model.StartRaid(d,'UBRS',names[1],clock());a.Sync.Commit(d)
 wait('initial announcement',function()return chars[2].Data().activeRaid==id end)
 ticks(3)
 local member=chars[2]
 local original=a.Group.Accept
 local requests,replies=0,0
 a.Group.Accept=function(msg,sender)
    if sender==names[2] and msg.t=='Q' and not msg.offersOnly then
        requests=requests+1
        if requests==1 then return end
    end
    return original(msg,sender)
 end
 chars[2]=make(2,nil,member.db)
 ticks(14)
 assert(chars[2].Data().activeRaid==id and requests==0,'known raid triggered discovery')
 member=chars[2];member.db.groupRuns={};member.Group.Reset();member.Data().activeRaid=nil
 local receive=member.Group.Accept
 member.Group.Accept=function(msg,sender)
    if msg.t=='R' and msg.open and sender==names[1] then
        replies=replies+1
        if replies==1 then return end
    end
    return receive(msg,sender)
 end
 wait('retry after lost request and reply',function()return member.Data().activeRaid==id end)
 local count=requests
 ticks(26)
 assert(count>=3 and replies==2 and requests==count,'unexpected repeat or periodic broadcast')
 print('PASS: local reload, lost request, lost reply, quiet confirmed raid')
 return
end
if arg[1]=='queue116' then
 local receiver=chars[22];local sync=receiver.Sync
 local before=receiver.Data().players[main[2]].ep
 for attempt=1,2 do
    local event=a.Model.MainPoints(d,main[2],'ep',5,'queue recovery',names[1],clock())
    a.Sync.Commit(d)
    local _,id=job(a,event.id);local e=assert(a.Sync.store.entries[id])
    local message=a.Wire.Encode({t='entry',e=e,season=a.season})
    local n=math.ceil(#message/178)
    if attempt==1 then
       assert(not sync.verifyQueue[1])
       for i=1,256 do sync.verifyQueue[i]={} end
    else
       assert(not next(sync.staged))
       for i=1,1024 do sync.staged[i]=true end
    end
    for part=1,n do
       sync.Receive(sync.prefix,('J2|111-222-%d|%d|%d|'):format(attempt,part,n)..message:sub(1+(part-1)*178,part*178),'GUILD',names[1])
    end
    if attempt==1 then sync.verifyQueue={}
    else
       for i=1,1000 do
          if not sync.verifying[id] then break end
          sync.Work(receiver.HistorySync.CPU()+10)
       end
       for i=1,1024 do sync.staged[i]=nil end
    end
    assert(sync.store.deferredOriginals[id] and not sync.store.entries[id])
    -- Remove the initial broadcast. The receiver must request the exact original.
    a.Sync.jobs['E:*:'..id]=nil
    local saw=false;local send=receiver.env.SendAddonMessage
    receiver.env.SendAddonMessage=function(pre,msg,...)
       if msg=='P?|'..id then saw=true end
       return send(pre,msg,...)
    end
    wait('deferred original recovered',function()
       return saw and sync.store.entries[id] and receiver.Data().players[main[2]].ep==before+attempt*5
    end,100)
    receiver.env.SendAddonMessage=send
    assert(history(receiver,event.id)==1)
 end
 print('PASS: both queue limits, exact ID request, both awards applied once')
 return
end
if arg[1]=='release108' or arg[1]=='sync114' then
 assert(loadfile('tests/'..arg[1]..'.lua'))()(a,make,names,main,ranks,clock,function(dt)T=T+dt end)
 return
end
if multi then
 local b=chars[11];b.SyncRaid=function()roster(b) end
 local aid=a.Model.StartRaid(d,'UBRS',names[1],clock());roster(a)
 if arg[1]=='multi' then wait('A known by B',function()return b.Data().raids[aid] end) end
 local bid=b.Model.StartRaid(b.Data(),'UBRS',names[11],clock());roster(b);assert(aid~=bid)
 for _,x in ipairs({{a,1,aid},{b,11,bid}}) do local c,i=x[1],x[2];local ns={};for j=i,i+9 do ns[#ns+1]=names[j] end;c.Model.Checkpoint(c.Data(),'Start',ns,names[i],clock());c.Sync.Commit(c.Data()) end
 wait('both runs / local binding',function()return all(function(c,i)
    local db=c.Data()
    for j=11,20 do if not db.players[main[j]] then return false end end
    return db.raids[aid] and db.raids[bid] and db.activeRaid==(i<=10 and aid or i<=20 and bid or nil)
 end) end)
 if arg[1]=='raidclose116' then
    local solo=chars[21]
    assert(not pcall(solo.Group.ManageRun,nil,true),'ambiguous close succeeded')
    assert(not pcall(chars[2].Group.ManageRun,aid,true),'member closed the raid')
    assert(not pcall(solo.Group.ManageRun,1,true),'unknown ID accepted')
    ranks[21]='Officer Alt'
    solo.Group.ManageRun(aid,true)
    assert(not pcall(solo.Group.ManageRun,aid,true),'duplicate close')
    wait('remote officer closed A only',function()return all(function(c)
        return c.Data().raids[aid].finish and not c.Data().raids[bid].finish
    end) end)
    assert(b.Group.BoundRaid(b.Data())==bid)
    solo.Group.ManageRun(nil,true)
    wait('lone remaining raid closed',function()return all(function(c)
        local done={}
        for _,e in ipairs(c.Data().ledger) do
            if e.kind=='raidEnd' then
                if e.actor~=names[21] or done[e.raid] then return false end
                done[e.raid]=true
            end
        end
        return done[aid] and done[bid]
    end) end)
    print('PASS: Officer Alt, explicit/implicit close, two raids, permissions, actor and exactly once')
    return
 end
 if arg[1]=='parallel' then
    -- A uses Group Loot, B uses ML, while three guild members are not in either raid.
    local prev,shown={},{}
    for i,c in ipairs(chars) do
        prev[i]=c.env.GetLootMethod
        if i<=10 or i>20 then c.env.GetLootMethod=function()return 'group' end end
        c.UI={Refresh=function()end,LootWarning=function(method)shown[i]=method end}
        c.Group.frame:OnEvent('PARTY_LOOT_METHOD_CHANGED')
    end
    ticks(.2)
    for i,c in ipairs(chars) do
        assert(shown[i]==(i<=10 and 'Group Loot' or nil))
        c.env.GetLootMethod=function()return 'master' end -- ML name unavailable
        c.Group.frame:OnEvent('PARTY_LOOT_METHOD_CHANGED')
    end
    ticks(.2);assert(not next(shown))
    for i,c in ipairs(chars) do c.UI=nil;c.env.GetLootMethod=prev[i] end
    print('PASS: Master Looter warning scoped to group A and cleared without an ML name')
 end
 if arg[1]=='release100' then
    assert(loadfile('tests/release100.lua'))()(chars,names,main,switched,notes,aid,bid,clock,ticks,wait,all,link,make)
    return
 end
 for _,x in ipairs({{a,1,aid},{b,11,bid}}) do local c,i,id=x[1],x[2],x[3];local ar,br={},{};for j=i,i+9 do ar[#ar+1]={character=names[j],present=j~=i+9};br[#br+1]={character=names[j],bossKill=true,topDamage=j==i+1} end
  assert(c.Model.Attendance(c.Data(),ar,names[i],clock()));c.BossChat.Confirm(c.Data(),'General Drakkisath',names[i],clock(),br);c.Drops.Scan();c.Drops.Scan();c.Sync.Commit(c.Data())
 end
 wait('separate kills and drops',function()return all(function(c)local v=c.Data().raids;return v[aid].bosses['General Drakkisath'] and v[bid].bosses['General Drakkisath'] and #(v[aid].drops or {})==1 and #(v[bid].drops or {})==1 end)end,180)
 -- System chat payloads can be restricted in PvP. Multiple joins, deaths
 -- and logouts must not mark either raid as dissolved.
 for _,c in ipairs({a,b,chars[21]}) do
  local env=c.env;env.ERR_GROUP_DISBANDED='Your group has disbanded.'
  env.issecretvalue=function(x)return x=='restricted' end
  local old=c.Data().activeRaid
  for _,msg in ipairs({'joined the instance group','restricted','has gone offline','restricted','has died','restricted'}) do
   c.Group.Lifecycle('CHAT_MSG_SYSTEM',msg)
  end
  c.Group.Lifecycle('GROUP_LEFT','restricted','fake')
  assert(not c.Group.disbanding and not c.Group.departure and c.Data().activeRaid==old)
 end
 a.Group.Lifecycle('CHAT_MSG_SYSTEM',a.env.ERR_GROUP_DISBANDED)
 assert(a.Group.disbanding==a.Group.CurrentScope() and not b.Group.disbanding)
 a.Group.disbanding=nil
 assert(not pcall(b.Loot.DisposeDrop,a.Drops.List(d)[1],'banked'))
 -- A reload must preserve personal scope without importing the other open raid.
 local saved=a.Model.Copy(chars[8].db);chars[8]=make(8,nil,saved);chars[8].SyncRaid=nil
 wait('reload sees only A',function()return chars[8].Group.BoundRaid(chars[8].Data())==aid end)
 if arg[1]=='parallel' then
     local c=chars[8];c.Group.Lifecycle('PLAYER_ENTERING_WORLD');c.Group.Lifecycle('GROUP_LEFT',nil,'group-A')
     switched[8]=2
     for _,v in ipairs(chars)do v.Group.Lifecycle('GROUP_ROSTER_UPDATE') end
     c.Group.Lifecycle('GROUP_JOINED',nil,'group-B')
     wait('member moves A to B',function()return c.Group.BoundRaid(c.Data())==bid end,45)
     assert(not a.Data().raids[aid].finish)
 end
 local sa=a.Loot.Start(link,0,1,{order=1,unit=1,record=d.raids[aid].drops[1],item='item:16868'});local sb=b.Loot.Start(link,0,1);local ia,ib=sa.id,sb.id
 assert(sa.raid==aid and sb.raid==bid)
 wait('separate bid windows',function()return all(function(c,i)local tab=c.Group.TabSessions();return i>20 and #tab==0 or i<=20 and #tab==1 and tab[1].sid==(team(i)==1 and ia or ib) end) end)
 a.Loot.Bid('ms',names[2]);b.Loot.Bid(arg[1]=='parallel' and 'minor' or 'ms',names[12])
 assert(sa.bids[names[2]],'A bid not captured: '..tostring(a.Loot.Active(d)==sa)..' / '..tostring(a.Group.ActiveOffer() and a.Group.ActiveOffer().owner)..' / '..tostring((select(2,a.Loot.Candidate(d,names[2])))))
 assert(sb.bids[names[12]],'B bid not captured');ticks(16)
 sa=d.lootSessions[ia];a.Loot.Finish(sa);assert(sa.bids[names[2]],'A missing bid');a.Loot.Assign(sa,names[2]);a.Loot.Confirm(sa);a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d)
 wait('end A does not close B',function()local x=b.Data();return x.raids[aid].finish and x.activeRaid==bid and x.lootSessions[ib].status=='bidding' end)
 sb=b.Data().lootSessions[ib];b.Loot.Finish(sb);assert(sb.bids[names[12]],'B missing bid');b.Loot.Assign(sb,names[12])
 local ctl=b
 if arg[1]=='parallel' then
     ctl=chars[12];wait('winner selection delivered',function()local s=ctl.Group.TabSessions()[1];return s and s.s=='pending' and s.selected==names[12] end)
     leaders[2]=12;masters[2]=12
     for _,v in ipairs(chars)do v.Group.Lifecycle('PLAYER_ENTERING_WORLD');v.Group.Lifecycle('PARTY_LEADER_CHANGED') end
     assert(not b.Access.CanControlRaid(b.Data()) and ctl.Access.CanControlRaid(ctl.Data()))
     assert(not b.Loot.CanConfirm(sb));ctl.Loot.Claim();sb=ctl.Data().lootSessions[ib]
     assert(sb.originalOwner==names[11] and sb.owner==names[12] and sb.bids[names[12]])
     assert(ctl.Loot.BidKind(sb,names[12])=='minor' and sb.minorFactor==.2)
     local _,_,q=ctl.Loot.Selection(sb)
     assert(q and q.osFactor==.2 and q.cost==math.floor(q.msCost*.2+.5))
     wait('ML handover, one window',function()return all(function(c,i)local tab=c.Group.TabSessions();return team(i)~=2 or (#tab==1 and tab[1].owner==names[12]) end)end,45)
 end
 sb=ctl.Data().lootSessions[ib];ctl.Loot.Confirm(sb);ctl.Sync.Commit(ctl.Data())
 assert(not ctl.Loot.CanConfirm(sb));ctl.Model.EndRaid(ctl.Data(),ctl.Compat.Actor(),clock());ctl.Sync.Commit(ctl.Data())
 wait('all 23 agree',function()local root=a.FullHistory.ReadyRoot();return root and all(function(c)local db=c.Data();local ss=db.lootSessions or {};return db.raids[bid].finish and ss[ia] and ss[ia].eventID and ss[ib] and ss[ib].eventID and c.FullHistory.ReadyRoot()==root end)end,200)
 for _,c in ipairs(chars) do local db=c.Data();for _,x in ipairs({{ia,aid,2},{ib,bid,12}})do local ss=db.lootSessions[x[1]];assert(ss.raid==x[2] and ss.winner==names[x[3]] and ss.gp>0 and db.players[main[x[3]]].gp==50+ss.gp and db.players[main[x[3]]].ep==16 and history(c,ss.eventID)==1) end
 assert(not db.activeRaid and db.raids[aid].attendance and db.raids[bid].attendance)
 local raw=c.Backup.Create(db,{},'Guild',clock());local imported=c.Backup.Read(raw).database;assert(imported.raids[aid].finish and imported.raids[bid].finish and imported.players[main[12]].gp==db.players[main[12]].gp and not imported.activeRaid)
 local restored=c.Journal.Project(c.Sync.store.entries);assert(restored.players[main[12]].gp==db.players[main[12]].gp and restored.raids[aid].finish and restored.raids[bid].finish and not restored.activeRaid) end
 print('PASS: two UBRS, identical boss/item, 23 clients, two awards, shared main balances, close isolation and deterministic replay');return
end
a.Model.StartRaid(d,'UBRS',names[1],clock());roster(a);local groupNames={};for i=1,20 do groupNames[i]=names[i] end
a.Model.Checkpoint(d,'Start',groupNames,names[1],clock());a.Sync.Commit(d)
local rid=d.activeRaid
wait('raid start',function()return all(function(c)return c.Data().raids[rid]~=nil end)end)
if arg[1]=='guildranks' then
 assert(loadfile('tests/guildRanks.lua'))()(a,chars,names,main,ranks,clock,ticks,wait,all,link,history)
 return
end
if arg[1]=='droporder' then
 assert(loadfile('tests/dropOrder.lua'))()(a,chars[2],rid,clock)
 return
end
if arg[1]=='raidawards' then
 assert(loadfile('tests/raidAwards.lua'))()(a,chars,names,main,ranks,clock,wait,all)
 return
end
if arg[1]=='lootqueue' then
 assert(loadfile('tests/lootQueue.lua'))()(a,chars,names,main,chat,clock,ticks,wait,all,link,history,function(f) deliveryFault=f end)
 return
end
if arg[1]=="load" then chars[21].Sync.RefreshHistory();assert(chars[21].HistorySync.run) end
if arg[1]=='release111' or arg[1]=='release109' or arg[1]=='release107' or arg[1]=='release106' or arg[1]=='release101' or arg[1]=='release102' or arg[1]=='release103' or arg[1]=='startup103' or arg[1]=='release105' then
 assert(loadfile('tests/'..arg[1]..'.lua'))()(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link,ranks)
 return
end
if arg[1]=='release98' then
 assert(loadfile('tests/release98.lua'))()(a,chars,names,main,rid,clock,wait,all,chat,corpse,link)
 return
end
local missing
if faults then local e=a.Model.MainPoints(d,main[1],'ep',1,'Earlier change',names[1],clock());a.Sync.Commit(d);local tag,id=job(a,e.id);missing=id;blocked[tag]={who=23,all=true} end
local rows={};for i=1,20 do rows[i]={character=names[i],present=i~=20} end
local attendance=a.Model.Attendance(d,rows,names[1],clock());a.Sync.Commit(d);assert(attendance.awardedMains==18)
if arg[1]=='smallRaid113' then
 local g=a.Group
 a.db.ui.syncDebug=true;a.env.date=os.date
 local scope=assert(g.CurrentScope());local memory=g.RunMemory(scope)
 memory.grouped=true;memory.groupSize=2;memory.controller=true;memory.groupGUID='A';g.groupGUID='A'
 g.Lifecycle('PLAYER_ENTERING_WORLD')
 g.Lifecycle('GROUP_LEFT',1,'A');g.clock=g.clock+4;g.Lifecycle()
 assert(not d.raids[rid].finish and not d.activeRaid and d.raids[rid].attendance)
 g.groupGUID='A';g.ManageRun(rid,false)
 assert(d.activeRaid==rid and d.raids[rid].attendance)
 a.env.ERR_GROUP_DISBANDED='Group disbanded'
 g.Lifecycle('CHAT_MSG_SYSTEM','Group disbanded');g.Lifecycle('GROUP_LEFT',1,'A')
 g.clock=g.clock+4;g.Lifecycle()
 assert(d.raids[rid].finish)
 local trace=a.SyncDebug.Text()
 for _,label in ipairs({'GROUP_LEFT','manual resume','confirmed group disband'}) do assert(trace:find(label,1,true),label) end
 print('PASS: leaving a two-player group preserves raid and attendance; resume and confirmed disband are logged')
 return
end

if faults then local tag=job(a,attendance.id);blocked[tag]={who=22,n=2} end
wait('attendance + history',function()return all(function(c,i)local db=c.Data();return (mixed and i==23 or history(c,attendance.id)==0) and db.players[main[2]].ep==10 and db.players[main[20]].ep==0 and (i==1 or mixed and i==23 or some(c.msgs,'On-time Attendance confirmed.')) end)end)
for i,c in ipairs(chars) do
 if not (mixed and i==23) then
  local shown,n={},0
  for _,row in ipairs(c.Model.ActivityHistory(c.Data())) do local e=row.event
   assert(not (e.id==attendance.id and row.kind=='attendance'),'unexpected attendance summary')
   if e.attendance==attendance.id then assert(e.currency=='ep' and e.delta==10 and not shown[e.main]);shown[e.main]=true;n=n+1 end
  end
  assert(n==18 and c.Data().raids[rid].attendance,'18 awards and internal confirmation must survive')
 end
end
for _,c in ipairs(chars) do for j=1,23 do local p=c.Data().players[main[j]];local expected=(j<20 and 10 or 0)+(faults and j==1 and c~=chars[23] and 1 or 0);assert((p and p.ep or 0)==expected,'attendance total '..j) end end
if arg[1]=='ui96' then
 wait('officer notes ready',function()return not a.MainDirectory.rx and a.Sync.notesScanned end)
 assert(loadfile('tests/ui96.lua'))()(a,rid);return
end
if faults then assert(not chars[23].Sync.store.entries[missing]);for _,v in pairs(blocked) do assert(v.hit) end end
local assess={};for i=1,20 do assess[i]={character=names[i],bossKill=i~=20,topDamage=i==2} end
a.BossChat.Confirm(d,'General Drakkisath',names[1],clock(),assess);a.Sync.Commit(d)
wait('boss + role-specific chat',function()return all(function(c,i)local s=i==1 and 'kill confirmed' or i>20 and 'General Drakkisath killed.' or i==20 and 'No EP change' or ' EP (';return c.Data().players[main[2]].ep==16 and some(c.msgs,s) end)end)
local function adjust(curr,amount,reason)
 local e=a.Model.MainPoints(d,main[2],curr,amount,reason,names[1],clock());a.Sync.Commit(d)
 wait(reason,function()return all(function(c)return history(c,e.id)==1 and some(c.msgs,reason) end)end);return e
end
adjust('gp',10,'Manual +10 GP');adjust('ep',-2,'Manual -2 EP')
-- Catch up a wholly missed unrelated transaction with the real pull-only login/full engine.
if faults then
 chars[23].Sync.RefreshHistory()
 wait('full recovery of omitted ID',function()return chars[23].Sync.store.entries[missing] and chars[23].Data().players[main[1]].ep==d.players[main[1]].ep end,220)
end
a.Drops.Scan();a.Drops.Scan()
wait('corpse drop + source',function()return all(function(c)local v=c.Data().raids[rid].drops;return v and #v==1 and v[1].item=='item:16868' and v[1].source=='General Drakkisath' and some(c.msgs,'General Drakkisath dropped') end)end)
assert(not pcall(chars[2].Model.MainPoints,chars[2].Data(),main[2],"gp",10,"unauthorized",names[2],clock()))
local s=assert(a.Loot.Start(link,0,1,{order=1,unit=1,record=d.raids[rid].drops[1],item='item:16868'}));local sid=s.id
if migrating then
 wait('open loot session',function()return all(function(c,i)local v=c.Data().lootSessions and c.Data().lootSessions[sid];local tab=c.Group.TabSessions();return v and v.status=='bidding' and (i<=20 and #tab==1 or i>20 and #tab==0) end)end)
else
 wait('open loot session',function()return all(function(c,i)local v=c.Data().lootSessions and c.Data().lootSessions[sid];local tab=c.Group.TabSessions();return (not v or v.transient) and (i<=20 and #tab==1 and tab[1].s=='bidding' or i>20 and #tab==0) end)end)
end
if migrating then
 a.Loot.Bid('+',names[2]);a.Loot.Bid('+',names[3])
else
 a.Loot.Bid('+',names[4]);assert(not s.bids[names[4]],'Obsolete MS trigger registered a bid')
 local offer=a.Group.ActiveOffer()
 local warning=a.Loot.WarningText('open',link,offer.price,nil,nil,offer.duration)
 assert(warning:find('ms, sit, minor, os, pvp',1,true) and not warning:find('+',1,true) and #warning<=255)
 assert(not pcall(a.Group.SendBid,offer,'+'))
 a.Group.SendBid(offer)
 assert(chat[#chat][2]=='ms' and chat[#chat][3]=='RAID','Main Spec button must send ms')
 a.Loot.Bid('ms',names[2]);a.Loot.Bid(' MS ',names[3])
end
if clock()<s.endsAt then ticks(s.endsAt-clock()+.2) end
a.Loot.Finish(s);a.Loot.Assign(s,names[2])
if migrating then
 wait('closed bidding',function()return all(function(c)local v=(c.Data().lootSessions or {})[sid];return v and v.status=='pending' and v.bids[names[2]] and v.bids[names[3]] and not v.eventID end)end)
else
 wait('closed bidding',function()return all(function(c,i)local v=c.Group.TabSessions()[1];return i>20 and not v or v and v.s=='pending' and #v.r==2 end)end)
end
a.Loot.Confirm(s);local award=s.eventID;local gp=s.gp;assert(award and gp>0)
wait('confirmed award / GP',function()return all(function(c)local v=(c.Data().lootSessions or {})[sid];return v and v.winner==names[2] and v.eventID==award and history(c,award)==1 and c.Data().players[main[2]].gp==60+gp and some(c.msgs,'Loot award:') end)end)
for i,c in ipairs(chars) do local list=c.Drops.AwardHistory(c.Data());local found=0;for _,v in ipairs(list) do if v.lootSession==sid and v.id==award and v.character==names[2] and v.delta==gp then found=found+1 end end;assert(found==1,'Award history projection '..i) end
a.partner=2;a.Loot.TradeShow()
a.env.GetTradePlayerItemLink=function(n)if n==1 then return link end end
a.env.GetTradePlayerItemInfo=function()return 'Simulation Pauldrons',1,1 end
a.Loot.TradeAccept(1,1);assert(a.Loot.trade.accepted);a.Loot.TradeClosed()
a.bagEmpty=true;a.Loot.TradeSuccess()
wait('delivered / no second GP',function()return all(function(c)local v=c.Data().lootSessions[sid];return v.deliveredAt and c.Data().players[main[2]].gp==60+gp end)end)
a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d)
wait('end / clear active tab',function()return all(function(c)return c.Data().raids[rid].finish and #c.Group.TabSessions()==0 end)end)
wait('all fingerprints identical',function()local root=a.FullHistory.ReadyRoot();return root and all(function(c)return c.FullHistory.ReadyRoot()==root end)end,200)
for _,c in ipairs(chars) do
 local att,bs,gpmsg,epmsg,awardmsg=0,0,0,0,0
 for _,m in ipairs(c.msgs) do
  if m:find('On-time Attendance confirmed.',1,true) then att=att+1 end
  if m:find('General Drakkisath killed',1,true) or m:find('General Drakkisath kill confirmed',1,true) then bs=bs+1 end
  if m:find('Manual +10 GP',1,true) then gpmsg=gpmsg+1 end
  if m:find('Manual -2 EP',1,true) then epmsg=epmsg+1 end
  if m:find('Loot award:',1,true) then awardmsg=awardmsg+1 end
 end
 assert(((c==a or mixed and c==chars[23]) and att==0 or att==1) and bs==1 and gpmsg==1 and epmsg==1 and awardmsg==1,'duplicate or missing chat on '..c.Compat.Actor()..': '..table.concat({att,bs,gpmsg,epmsg,awardmsg},'/'))
end
for i,c in ipairs(chars) do for j=1,23 do local p1=d.players[main[j]];local p2=c.Data().players[main[j]];assert((not p1 and not p2) or (p1 and p2 and p1.ep==p2.ep and p1.gp==p2.gp)) end end
print('PASS: 20 raiders + 3 online guild observers; ledger, points, drop, award, scope and root; faults='..tostring(faults))

if arg[1]=='upgrade100' then
 -- Use 0.9.9 to create the full Season 2 state above, then change code only.
 assert(a.version=='0.9.9' and a.season==2)
 local oldRoot=a.FullHistory.ReadyRoot()
 local raw=a.Backup.Create(d,{},'Guild',clock())
 local updated=make(1,nil,a.Model.Copy(a.db));updated.SyncRaid=nil;chars[1]=updated
 local current=updated.Data()
 assert(updated.season==2 and updated.Sync.prefix~=a.Sync.prefix and updated.Group.prefix~=a.Group.prefix)
 assert(updated.Backup.Read(raw).database.lootSessions[sid].gp==75)
 assert(updated.Rules.AttendanceEP(current)==10 and current.raids[rid].attendance.epPerMain==10)
 assert(current.players[main[2]].gp==d.players[main[2]].gp and current.players[main[2]].ep==d.players[main[2]].ep)
 wait('same Season 2 root',function()return oldRoot and updated.FullHistory.ReadyRoot()==oldRoot end)
 local cfg=updated.Rules.Defaults();cfg.referenceGP=200;cfg.attendanceEP=17
 updated.Rules.Save(current,cfg)
 updated.HistorySync.Start('login')
 wait('legacy clients excluded',function()return not updated.HistorySync.run and updated.HistorySync.last end,90)
 assert(not updated.Versions.Allows(names[2]) and chars[2].FullHistory.ReadyRoot()==oldRoot)
 local replay=updated.Journal.Project(updated.Sync.store.entries)
 assert(replay.lootSessions[sid].gp==75 and replay.rules.referenceGP==200 and replay.raids[rid].attendance.epPerMain==10)
 print('PASS: 0.9.9 saved data, backup, sealed quotes and history retained; old peers isolated');return
end
if migrating then
 assert(loadfile('tests/season2.lua'))()(chars,make,names,main,notes,roster,wait,clock,history)
 return
end
if faults then
 assert((seen['F3?'] or 0)>0 and (seen['F3!'] or 0)>0)
 assert(chars[22].SyncDebug.Text():find('missing parts',1,true))
 if chars[23].HistorySync.run then chars[23].HistorySync.StopFull('test finished previous run');ticks(3) end
 -- The very last event is lost in its entirety by an observer; no later live
 -- packet or per-event guild ACK is needed to notice it during explicit sync.
 local e=a.Model.MainPoints(d,main[2],'gp',2,'Final missing GP',names[1],clock());a.Sync.Commit(d)
 local msg,id=job(a,e.id);blocked[msg]={who=23,all=true}
 ticks(6);assert(blocked[msg].hit and not chars[23].Sync.store.entries[id])
 chars[23].Sync.RefreshHistory()
 wait('missing final GP recovered',function()local c=chars[23];return c.Sync.store.entries[id] and c.Data().players[main[2]].gp==d.players[main[2]].gp and history(c,e.id)==1 end,240)
 wait('root after final recovery',function()local r=a.FullHistory.ReadyRoot();return r and chars[23].FullHistory.ReadyRoot()==r end)
end
if wipe then
 local old=a.Sync.lastEntry.body.pk
 local db=a.db;db.pendingLocalHistoryClear={profile='Guild',season=a.season}
 assert(a.LocalHistory.ApplyRequested(db))
 a=make(1);chars[1]=a;a.db=db;a.SyncRaid=nil;assert(a.Sync.Bind());d=a.Data()
 assert(a.LocalHistory.Recovery(d) and not next(a.Sync.store.entries))
 local ok,err=pcall(a.Model.StartRaid,d,'UBRS',names[1],clock())
 assert(not ok and tostring(err):find('Local history was cleared',1,true) and not d.activeRaid)
 assert(not pcall(a.Model.MainPoints,d,main[2],'gp',1,'Before recovery',names[1],clock()))
 a.Sync.RefreshHistory()
 wait('history recovered and unlocked',function()return not a.LocalHistory.Recovery(d) and d.raids[rid] and d.raids[rid].finish and d.players[main[2]].gp==60+gp end,400)
 a.Model.StartRaid(d,'UBRS',names[1],clock());a.Sync.Commit(d)
 assert(d.activeRaid and d.activeRaid~=rid and a.Sync.lastEntry.body.pk~=old)
 print('PASS: wipe blocks start and manual changes until verified recovery; then a raid can start')

end

if arg[1]=='delta106' then
 for i,c in ipairs(chars) do
    local replay=c.Journal.Project(c.Sync.store.entries)
    assert(c.Journal.Equal(replay,c.Sync.canonical),'replay mismatch on '..i)
    assert(c.Sync.replayCount==0,'unexpected full replay on '..i..': '..table.concat(c.Sync.projections,' / '))
 end
 print('PASS: end-to-end live raid; no replay on any of 23 clients')
end
if arg[1]=='replay96' then
 -- A WoW protected C call is non-yieldable. Enforce that rule on the simulator's
 -- otherwise yieldable pcall and force replay to span many frame budgets.
 local c=chars[23];local S,H,E=c.Sync,c.HistorySync,c.env
 local before=c.FullHistory.ReadyRoot();local gp=c.Data().players[main[2]].gp
 assert(before and gp>50)
 local protected=E.pcall
 E.pcall=function(f,...)
  if f~=c.Journal.Project then return protected(f,...) end
  local args=table.pack(...);local outcome
  table.sort({1,2},function() outcome=table.pack(protected(f,table.unpack(args,1,args.n)));return false end)
  return table.unpack(outcome,1,outcome.n)
 end
 local cpu=0;H.CPU=function()cpu=cpu+1;return cpu end
 S.store.needsProjection=true;S.FullRebuild();assert(S.projectJob)
 local frames=0
 repeat S.StepProjection(cpu+3);frames=frames+1;assert(frames<100000) until not S.projectJob
 assert(frames>1 and not S.projectError and not S.store.needsProjection)
 assert(c.Data().players[main[2]].gp==gp and c.FullHistory.ReadyRoot()==before)
 print('PASS: replay yields safely across '..frames..' slices; totals and fingerprint unchanged')
end
if arg[1]=='archives' or arg[1]=='login85' or arg[1]=='diverged' or arg[1]=='both' or arg[1]=='pullonly' or arg[1]=='repair85' or arg[1]=='archloss' then
 -- New session, one officer holding a complete closed raid and one returning
 -- guild observer. The latter is not in the raid and has no current roster.
 local both=arg[1]=='both' or arg[1]=='pullonly';local observer=both and 21 or 23;local old=chars[observer];local remoteRoot=a.FullHistory.ReadyRoot()
 local own
 if both then
    old.Model.MainPoints(old.Data(),main[2],'gp',3,'Local-only +3',names[observer],clock());old.Sync.Commit(old.Data());own=old.Sync.lastEntry
    assert(own and own.body.op.events[1].delta==3)
 end
 local db=old.db;db.pendingLocalHistoryClear={profile=db.profile,season=old.season};assert(old.LocalHistory.ApplyRequested(db))
 local fresh=make(observer);fresh.db=db;fresh.SyncRaid=nil;while not fresh.Sync.Bind() do end
 chars[observer]=fresh
 -- Only this pair is reachable via addon messages.
 for n=2,23 do if n~=observer then chars[n].Sync.Receive=function()end;chars[n].env.SendAddonMessage=function()return true end end end
 local kinds={};local function hook(c)
  local io=c.HistorySync.io;local send=io.packet;io.packet=function(o,...)
   if arg[1]=='archloss' and c==a and o.k=='batch' and o.b85 then
    local w=a.FullHistory.watch[a.Compat.RosterNameKey(names[observer])];if w and w.tx and w.tx.archive and not archiveStream then archiveStream=true end
   end
   kinds[o.k or o.t]=(kinds[o.k or o.t] or 0)+1;return send(o,...)
  end
 end
 hook(a);hook(fresh)
 ticks(18)
 if arg[1]=='diverged' or both then
   -- Keep most of the raid, but remove some middle records. Create an
   -- independently valid local-only manual receipt with another writer stream.
   if both then
    assert(fresh.Sync.FullPut(own))
   end
   local missing={};local good=0
   for id,e in pairs(a.Sync.store.entries) do
    local es=e.body.op and e.body.op.events
    if es and es[1] and es[1].kind=='boss' then missing[id]=e
    else assert(fresh.Sync.FullPut(e));good=good+1 end
   end
   assert(good>0 and next(missing))
 end
 if arg[1]=='repair85' then
    local bad
    for id,e in pairs(a.Sync.store.entries)do assert(fresh.Sync.FullPut(fresh.Model.Copy(e)));if e.body.op and e.body.op.events and e.body.op.events[1] and e.body.op.events[1].kind=='boss' then bad=id end end
    assert(bad);fresh.Sync.store.entries[bad].body.clock=fresh.Sync.store.entries[bad].body.clock+50
    fresh.HistoryFingerprint.Audit()
    wait('damage found',function()local v=fresh.HistoryFingerprint.View();return v and v.bad[bad] end,120)
 end
 if arg[1]=='login85' or arg[1]=='pullonly' then fresh.HistorySync.Start('login') else fresh.Sync.RefreshHistory() end
 wait('closed raid copied',function()return not fresh.HistorySync.run and fresh.Data().lootSessions and fresh.Data().lootSessions[sid] and (arg[1]=='pullonly' and fresh.FullHistory.ReadyRoot() and a.FullHistory.ReadyRoot()==remoteRoot or fresh.FullHistory.ReadyRoot() and fresh.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot()) end,500)
 for id,e in pairs(a.Sync.store.entries)do assert(fresh.Journal.Equal(e,fresh.Sync.store.entries[id])) end
 assert(fresh.Data().lootSessions[sid].deliveredAt);assert(fresh.Data().players[main[2]].gp==60+gp+(both and 3 or 0) and d.players[main[2]].gp==60+gp+(arg[1]=='both' and 3 or 0))
 assert(arg[1]~='archloss' or archiveLost,'did not drop an archive fragment')
 if arg[1]=='archives' then
    local saved=a.Model.Copy(a.db)
    local reloaded=make(1,nil,saved);local U=reloaded.HistorySections
    while U.Pending() do reloaded.Sync.Work() end
    assert(U.compressed==0 and U.hits>0)
    local key='r'..('%.0f'):format(rid);local sec=assert(U.groups[key])
    assert(sec.archive and U.Select(key,sec,sec.list,function()end)==sec.archive)
    assert(U.compressed==0,'second transfer must reuse the archive')
    sec.archive[1].b85='corrupt'
    assert(U.Select(key,sec,sec.list,function()end) and U.compressed==1)
    print('PASS: archive reused after reload; damaged local bytes rebuilt on request')
 end
 if arg[1]=='repair85' then assert(not fresh.Sync.store.damaged);print('PASS: repaired local content from original verified peer copy')
 else assert(kinds.sections85 and kinds.getSec85 and kinds.end85) end;print('PASS: verified section exchange, preserved IDs, award, GP and delivered state',kinds.getSec85)
end

if arg[1]=='checkpoint-change' then
 assert(a.Gossip.Checkpoint():find('comparing',1,true))
 local run=a.Checkpoint.run
 wait('first ready response',function()return run.answers and next(run.answers) end,7)
 assert(run.root~='-')
 a.Model.MainPoints(d,main[2],'gp',1,'During checkpoint',names[1],clock());a.Sync.Commit(d)
 wait('updated local fingerprint',function()local r=a.FullHistory.ReadyRoot();return r and r~=run.root end,6)
 wait('changed checkpoint',function()return run.summary end,20)
 assert(run.summary:find('0 verified matches',1,true) and run.summary:find('pending or changed',1,true))
 print('PASS: changed local content invalidates earlier checkpoint responses')
end

if arg[1]=='checkpoint95' then
 -- Lose an entire edit on clients A and B; deliver the next edit only to A.
 -- A and B have identical heads but different GP. Leave gossip recovery
 -- for later so the checkpoint observes this exact snapshot.
 local member,pendingClient=chars[3],chars[2]
 local function doCheckpoint(c)
    assert(c.Gossip.Checkpoint():find('comparing',1,true))
    wait('checkpoint summary',function()return c.Checkpoint.run.summary end,40)
    return c.Checkpoint.run
 end
 local first=doCheckpoint(member);assert(first.summary=='19 verified matches.')
 for _,c in ipairs(chars) do c.Gossip.next=T+1000;c.Gossip.Tick=function()c.Checkpoint.Tick(T) end end
 local e=a.Model.MainPoints(d,main[2],'gp',2,'Gap',names[1],clock());a.Sync.Commit(d)
 local msg=job(a,e.id);blocked[msg]={who=2,also=3,all=true};ticks(.9)
 e=a.Model.MainPoints(d,main[2],'gp',3,'Later edit',names[1],clock());a.Sync.Commit(d)
 msg=job(a,e.id);blocked[msg]={who=3,all=true};ticks(2)
 assert(member.HistorySync.io.digest()==pendingClient.HistorySync.io.digest())
 assert(member.Data().players[main[2]].gp~=pendingClient.Data().players[main[2]].gp)
 assert(member.FullHistory.ReadyRoot() and not pendingClient.FullHistory.ReadyRoot())
 local second=doCheckpoint(member)
 assert(second.answers[member.Compat.RosterNameKey(names[2])]=='-')
 assert(second.summary:find('0 verified matches',1,true) and second.summary:find('different history:',1,true) and second.summary:find('not verified: '..names[2],1,true),second.summary)
 print('PASS: same journal / different GP, pending and divergent fingerprints classified separately')
 local own=doCheckpoint(pendingClient)
 assert(own.root=='-' and own.summary:find('0 verified matches',1,true) and own.summary:find('your fingerprint is pending',1,true),own.summary)
end

if arg[1]=='checkpoint-mixed' then
 -- Client 4 actually loads 0.9.4. Drop all of client 5's checkpoint replies;
 -- inject a 0.9.4 HS reply and an old 0.9.5 answer during a fresh checkpoint.
 local c=a;local orig=chars[5].env.SendAddonMessage
 chars[5].env.SendAddonMessage=function(pre,m,...)
   if m:sub(1,3)=='A5|' then return true end;return orig(pre,m,...)
 end
 c.Gossip.Checkpoint();ticks(2)
 local run=c.Checkpoint.run;assert(run.started)
 c.Sync.Receive(c.Sync.prefix..'R','HS|'..c.HistorySync.io.digest():sub(1,12),'RAID',names[4])
 c.Sync.Receive(c.Sync.prefix..'R','A5|1-1-1|'..c.FullHistory.ReadyRoot()..'|'..c.HistorySync.io.digest():sub(1,12),'RAID',names[5])
 wait('mixed checkpoint',function()return run.summary end,30)
 assert(run.summary:find('17 verified matches.',1,true) or run.summary:find('17 verified matches;',1,true),run.summary)
 assert(run.summary:find('not verified: '..names[4]..' (older addon)',1,true) and run.summary:find('no reply: '..names[5],1,true),run.summary)
 print('PASS: old version, stale answer and silent member never count as verified')
end
