-- texlua tests/raid20.lua release106
return function(a,clients,names,main,rid,clock,ticks,wait,all,chat,make,link)
 local d,M,S,E,B=a.Data(),a.Model,a.Sync,a.env,a.Buffs
 local function ep(n)
    M.MainPoints(d,main[2],'ep',n,'test',names[1],clock());S.Commit(d)
    return S.lastEntry
 end
 local function finish(c)
    local s=c.Sync
    local slices=0
    while s.projectJob do
       s.StepProjection(c.HistorySync.CPU()+.4)
       slices=slices+1;assert(slices<10000)
    end
    assert(not s.projectError,s.projectError and s.projectError.reason)
    return slices
 end
 local function matching(c)
    local expected=c.Journal.Project(c.Sync.store.entries)
    for k,v in pairs(expected) do assert(c.Journal.Equal(v,c.Sync.canonical[k]),'replay mismatch '..k) end
    assert(c.Journal.Equal(expected,c.Sync.canonical))
    local db=c.Data()
    for _,k in ipairs({'players','ledger','rules','lootSessions'}) do assert(c.Journal.Equal(expected[k],db[k]),'view mismatch '..k) end
    assert(not next(c.Sync.staged) and not c.Sync.store.inbox,table.concat(c.Sync.projections,' / ')..' :: '..table.concat(c.msgs,' | '))
 end
 local function seal(c)
    local fp=c.HistoryFingerprint
    while not fp.View() do fp.Work() end
    return fp.View().root
 end
 local function queue(c,entries)
    local s=c.Sync
    for _,e in ipairs(entries) do
        s.staged[e.id]=e
        if c.Journal.Standalone(e) or e.body.seq>(s.head[e.body.pk] and s.head[e.body.pk].n or 0)+1 then s.independent[e.id]=true end
    end
    s.applyAt=0;s.Tick()
    local n=finish(c)
    return n
 end
 E.IsInInstance=function()return true,'raid' end;E.UnitIsVisible=function()return true end
 local original=E.UnitClass
 local classes={}
 E.UnitClass=function(u) local k=classes[u];if k then return k,k end;return original() end
 local raw=B.Auras
 B.Auras=function()
    local t={complete=true,seen={}}
    for _,k in ipairs(B.columns) do t[k.key]={code='N'} end
    t._might={code='N'};t._wisdom={code='N'};return t
 end
 local function check(pal,other,expect)
    classes.raid2=pal>0 and 'PALADIN' or nil;classes.raid3=pal>1 and 'PALADIN' or nil
    classes.raid4=other and 'DRUID';classes.raid5=other and 'PRIEST';classes.raid6=other and 'MAGE'
    local rows=B.Snapshot();assert(#rows==20)
    local n,r=B.ReportLines(rows,'raid')
    assert((expect==0 and n==0 or n==20) and #r==expect,table.concat(r,'/'))
    return rows
 end
 check(0,false,0);check(1,false,1);check(2,false,2);local mixed=check(2,true,7)
 for _,row in ipairs(mixed) do if row.class=='WARRIOR' then assert(row.states.int.code=='A' and row.states.spirit.code=='A') end end
 local states=B.Auras();states.mightWisdom.code='Y'
 assert(B.ForSetup(states,{PALADIN=1}).kings.code=='A' and B.ForSetup(states,{PALADIN=2}).kings.code=='N')
 B.Auras=raw;E.UnitClass=original
 print('PASS: raid provider counts, one/two paladins, class exclusions and report')
 M.EndRaid(d,names[1],clock());S.Commit(d)
 while #d.ledger<1159 do ep(1);if #d.ledger%100==0 then S.jobs={};S.queue={} end end
 S.jobs={};S.queue={}
 local root=seal(a)
 a.Sync.frame:OnEvent('PLAYER_LOGOUT');assert(S.store.startup,'clean logout')
 local backup=M.Copy(a.db)
 local c=make(22,nil,M.Copy(backup));c.SyncRaid=nil;c.db.ui.syncDebug=true
 assert(c.Sync.startupMode=='cached' and seal(c)==root)
 local before=c.Sync.replayCount
 local function track(label)
    print(label,c.Sync.incrementalCount,c.Sync.replayCount)
    matching(c);assert(seal(a)==seal(c));assert(c.Sync.replayCount==before)
 end
 local prior=S.lastEntry
 local function since(last)
    local list={}
    for _,e in pairs(S.store.entries) do if a.Journal.Compare(last,e) then list[#list+1]=e end end
    return list
 end
 local inst='Hyjal Summit';local boss='Nythus the Dreambound'
 a.Instances={{name=inst,bosses={boss}}};c.Instances=a.Instances
 E.GetInstanceInfo=function()return 'Mount Hyjal','raid' end
 local id=M.StartRaid(d,inst,names[1],clock())
 a.SyncRaid()
 M.Checkpoint(d,'Start',{names[1],names[2]},names[1],clock());S.Commit(d)
 M.Break(d,2,names[1],clock());S.Commit(d)
 local burst=since(prior);assert(#burst>=3)
 local copy,validate=c.Model.Copy,c.Backup.Validate
 c.Model.Copy=function(t,...)assert(t~=c.Sync.canonical and t~=c.Sync.canonical.ledger);return copy(t,...) end
 c.Backup.Validate=function(t,...)assert(#t.database.ledger<1159);return validate(t,...) end
 queue(c,burst);queue(c,burst)
 c.Model.Copy=copy;c.Backup.Validate=validate
 track('1159+ rows: start + roster + break, duplicates')
 local last=S.lastEntry
 E.GetNumLootItems=function()return 2 end
 local guid='GameObject-0-1-2-3-12345-ABCD'
 E.GetLootSourceInfo=function()return guid,1 end
 a.Drops.Scan();assert(not (d.raids[id].drops or {})[1])
 a.BossChat.Confirm(d,boss,names[1],clock(),{{character=names[1],bossKill=true},{character=names[2],bossKill=true}})
 S.Commit(d)
 a.Drops.Scan();a.Drops.Scan()
 local drop=assert(d.raids[id].drops[1])
 assert(drop.source==boss and drop.quantity==2 and #d.raids[id].drops==1)
 guid=guid..'2';a.Drops.Scan();assert(#d.raids[id].drops==1)
 local session=a.Loot.Start(link,0,1,{order=1,unit=1,record=drop,item=drop.item})
 assert(session and session.dropKey)
 a.Loot.Cancel(session);S.Commit(d)
 M.EndRaid(d,names[1],clock());S.Commit(d)
 queue(c,since(last));track('chest: 2 copies, reopen, bid, end')
 local err=c.Journal.Incremental
 local event=ep(11)
 c.Journal.Incremental=function()error('Model.lua:15: script ran too long')end
 local old=c.Data().players[main[2]].ep
 queue(c,{event});assert(c.Sync.staged[event.id] and c.Data().players[main[2]].ep==old)
 assert(c.Sync.applyAt>E.GetTime()+1 and table.concat(c.Sync.projections):find('script ran too long'))
 c.Journal.Incremental=err;queue(c,{event});assert(c.Data().players[main[2]].ep==old+11)
 track('interrupted + retry exactly once')
 local gap=ep(5);local higher=ep(1)
 local function refuse(owner,key,pending)
    local original=owner[key]
    local count,players,nextID=#d.ledger,M.Copy(d.players),d.nextID
    owner[key]=pending
    local ok,reason=pcall(M.Decay,d,names[1],clock())
    owner[key]=original
    assert(not ok and reason:find('complete guild history',1,true),tostring(reason))
    assert(#d.ledger==count and d.nextID==nextID and a.Journal.Equal(players,d.players))
 end
 refuse(S.store,'openReceipts',{[higher.id]=true})
 refuse(S.store,'inbox',{[higher.id]='pending'})
 refuse(S,'staged',{[higher.id]=higher})
 refuse(S,'verifying',{[higher.id]={}})
 refuse(S,'projectJob',{reason='history'})
 refuse(a.HistoryFingerprint.p,'audit',true)
 refuse(a.HistorySync,'loginWanted',true)
 refuse(a.HistorySync,'run',{mode='login'})
 refuse(a.HistorySync,'run',{mode='full'})
 refuse(a.Gossip,'want',{pending={}})
 refuse(S.store,'conflict',higher.id)
 refuse(S,'noteForks',{[higher.body.pk]={}})
 local detached=M.New()
 M.AddPlayer(detached,names[1],main[1],100,55,names[1],clock())
 local wanted=a.HistorySync.loginWanted
 a.HistorySync.loginWanted=true
 M.Decay(detached,names[1],clock())
 a.HistorySync.loginWanted=wanted
 assert(detached.players[main[1]].ep==80 and detached.players[main[1]].gp==50)
 print('PASS: incomplete live history blocks decay without modifying balances or ledger')
 M.Decay(d,names[1],clock());S.Commit(d)
 local decay=S.lastEntry
 assert(a.Journal.HasDecay(decay) and not a.Journal.HasDecay(gap))
 assert(a.Journal.HasDecay({body={op={events={{kind='points'},decay.body.op.events[1]}}}}))
 local rows=#c.Data().ledger
 local gp=c.Data().players[main[2]].gp
 queue(c,{higher,decay})
 assert(c.Data().players[main[2]].ep==old+12 and c.Data().players[main[2]].gp==gp)
 assert(#c.Data().ledger==rows+1 and c.Sync.staged[decay.id] and not c.Sync.store.entries[decay.id])
 queue(c,{gap})
 if c.Sync.staged[decay.id] then
    assert(c.Sync.applyAt,'late parent did not reschedule decay')
    local time=c.env.GetTime
    c.env.GetTime=function()return time()+1 end
    c.Sync.Tick();finish(c)
    c.env.GetTime=time
 end
 assert(c.Data().players[main[2]].ep==(old+17)*.8)
 assert(c.Data().players[main[2]].gp==math.max(M.MIN_GP,gp*.8))
 assert(#c.Data().ledger==rows+2+#decay.body.op.events)
 queue(c,{gap,decay})
 before=before+1;track('late points before decay, applied exactly once')
 local tail={ep(3),ep(2),ep(1)}
 for _,e in ipairs(tail) do assert(c.Sync.FullPut(e)=='add') end
 c.Sync.FullRebuild(true);finish(c);track('append-only catch-up')
 local interrupted=ep(4)
 c.Sync.store.needsProjection=true
 c.Sync.FullRebuild(true);c.Sync.StepProjection(0)
 assert(c.Sync.projectJob and c.Sync.FullPut(interrupted)=='add')
 finish(c);assert(c.Sync.store.needsProjection)
 c.Sync.FullRebuild(true);assert(finish(c)>1)
 before=before+1;track('superseded replay')
 print('PASS: large history, late decay, restart and consistent totals/roots')
 -- Completed writer prefixes are counted by peer, even with repeated fragments.
 local G=c.Gossip;local p='stoneward warr';c.Versions.peers[p]={version='1.0.6'}
 c.Sync.firstRoster=1
 local pk,h=next(c.Sync.head);local prefix=pk:sub(1,10)
 local function hint(body,part,tag)
    G.Raw('HB|'..(tag or '000000000001')..'|'..(part or '1/1')..'|'..body,p,'GUILD')
 end
 hint(prefix..'='..(h.n+1),'1/2');assert(G.Detail():find('unknown'))
 hint('','2/2');hint('','2/2');assert(G.Detail():find('newer') and G.stats.differing==1)
 hint(prefix..'='..(h.n-1));assert(G.Detail():find('older'))
 hint(prefix..'='..(h.n-1)..',ffffffffff=1');assert(G.Detail():find('diverged'))
 hint(prefix..'='..h.n);assert(G.Detail():find('unknown'))
 hint('',nil,c.HistorySync.io.digest():sub(1,12));assert(G.Detail():find('no differences'))
 print('PASS: per-peer directions and multipart deduplication')
 -- Simulate decimal truncation in SavedVariables. Restored transaction bodies
 -- and player totals must be identical, including the original content IDs.
 local prev=S.lastEntry
 M.Decay(d,names[1],clock());S.Commit(d)
 local env=S.lastEntry;assert(env~=prev)
 queue(c,{env});track('fractional decay')
 c.Sync.Flush();c.Sync.frame:OnEvent('PLAYER_LOGOUT')
 local saved=M.Copy(c.db);local g=saved.profiles.Guild.guildSync
 assert(g.startup and g.startup.precision[env.id])
 local function round(t)
    for k,v in pairs(t) do
        if type(v)=='table' then round(v)
        elseif type(v)=='number' and v%1~=0 then t[k]=tonumber(('%.14g'):format(v)) end
    end
 end
 round(saved)
 local back=make(22,nil,saved);assert(back.Sync.startupMode=='cached')
 assert(back.JournalStorage.run.cached>0)
 assert(back.Journal.Equal(back.Sync.store.entries[env.id],env))
 assert(back.Journal.Equal(back.Data().players,d.players) and seal(back)==seal(a))
 print('PASS: decimal cache, balances and unchanged original ID')

end
