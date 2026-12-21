-- texlua tests/raid20.lua speed114
-- RRT_BASELINE=../verify-directory-113/RedoubtRaidTool compares two builds.
-- RRT_PREVIOUS=../check-105/RedoubtRaidTool also tests an unchanged sender.
-- RRT_BPS sets the simulated per-sender throughput, default 1070 B/s.
-- RRT_PERF=1 adds receiver CPU measurements. RRT_DETAIL=1 dumps the full trace.
-- Synthetic journal with the size and shape of a real login. Measure only
-- from the start of HistorySync (the harness already bound each database).
return function(make,names,main,ranks,clock,advance,link,previous)
 local baseline=os.getenv('RRT_BASELINE')
 local legacyNotes=assert(loadfile('tests/legacyNotes.lua'))()
 ranks[22]='Officer Alt'
 local seed=make(1)
 local M,J,S,C=seed.Model,seed.Journal,seed.Sync,seed.Compat
 local copy,equal=M.Copy,J.Equal
 local function profile(db)return db.profiles[db.profile] end
 local function ready(c)
    for n=1,10000 do
       if c.FullHistory.ReadyRoot() and not c.HistorySections.Pending() then return c.FullHistory.ReadyRoot() end
       c.Sync.Work(c.HistorySync.CPU()+10)
    end
    error('local journal stalled')
 end
 local function save(c)
    ready(c);c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    assert(c.Sync.store.startup,c.Sync.lastError)
    return copy(c.db)
 end
 local function count(t)local n=0;for _ in pairs(t) do n=n+1 end;return n end
 for i=24,154 do
    names[i]='Guild Player'..i;ranks[i]='Member';main[i]='Account'..i
 end
 local d=seed.Data()
 local rows={}
 for i,name in ipairs(names) do rows[C.RosterNameKey(name)]={main=main[i]} end
 local function note(c,i,value)
    return legacyNotes(c,{[C.RosterNameKey(names[i])]={main=value}})
 end
 local function commit()
    S.Commit(d)
    assert(not S.lastError,S.lastError)
    S.jobs={};S.queue={}
    return S.lastEntry
 end
 local function grant(points,currency)
    advance(1)
    local ev=M.MainPoints(d,main[2],currency or 'ep',points,'Manual award',names[1],clock())
    local e=commit()
    assert(e.body.op.events[1].id==ev.id)
    return e
 end
 local function untilSeq(n)
    while S.lastEntry.body.seq<n do grant(1) end
    assert(S.lastEntry.body.seq==n)
 end
 legacyNotes(seed,rows);seed.SyncRaid();commit()
 grant(30,'gp')
 untilSeq(49)
 local base=save(seed)
 local corrected=note(seed,4,'Updated')
 local award=grant(6)
 local anchor=note(seed,5,'Another account')
 assert(corrected.body.seq==50 and award.body.seq==51 and anchor.body.seq==52)
 untilSeq(64)

 -- The two copies have identical original IDs across 40 complete sections.
 -- Pick fixed fixture stream IDs so every run exercises exactly the same data.
 local function session(n)
    local pk=seed.HistoryHash.Hash('speed114 stream '..n)
    S.own={pk=pk,by=C.FullNameKey(C.Actor()),tag=tonumber(pk:sub(1,8),16)}
    seed.db.historyWriterStreams[S.scope..'\031protocol9\031'..C.FullNameKey(C.Actor())]=pk
 end
 -- Twenty-six archived raids and non-raid sections. The last raid is
 -- missing eight of its twelve records. A 1.0.5 peer can prefer its entire
 -- precomputed archive (including four known records) to individual rows.
 local function archive(n)
    advance(10);M.StartRaid(d,'UBRS',names[1],clock())
    for i=1,n-2 do
       advance(60);M.Checkpoint(d,'Checkpoint '..i,{names[1],names[2]},names[1],clock());commit()
    end
    advance(60);M.EndRaid(d,names[1],clock())
 end
 session(2)
 for i=1,4 do archive(16) end
 for n=2,11 do
    if n~=2 then session(n) end
    for part=n==2 and 2 or 1,n<=5 and 2 or 1 do
       if n<=9 then archive(17);archive(17) else grant(1) end
       untilSeq(part*64)
    end
 end
 session(12);grant(1);untilSeq(52)
 local missing={[corrected.id]=true,[award.id]=true}
 local function absent(e)missing[e.id]=true end
 local ep,gp=d.players[main[2]].ep,d.players[main[2]].gp
 advance(10);M.StartRaid(d,'UBRS',names[1],clock())
 for i=1,10 do
    local participants={}
    for j=1,20 do if (i+j)%5~=0 then participants[#participants+1]=names[j] end end
    advance(60);M.Checkpoint(d,'Checkpoint '..i,participants,names[1],clock())
    local e=commit()
    if i>3 then absent(e) end
 end
 advance(60);M.EndRaid(d,names[1],clock());absent(S.lastEntry)
 assert(S.lastEntry.body.seq==64)
 for i=1,3 do absent(grant(1)) end
 ready(seed)
 advance(1);M.Decay(d,names[1],clock())
 local decay=commit();absent(decay)
 assert(decay.body.op.events[1].kind=='decay')
 -- Older clients still put changes to officer notes in the journal.
 local updates={[C.RosterNameKey(names[4])]={main='Updated'}}
 for i=24,154 do updates[C.RosterNameKey(names[i])]={main='Main'..i,guid=('Player-1-%08x'):format(i)} end
 absent(legacyNotes(seed,updates))
 for i=1,9 do absent(grant(1)) end
 -- Build the same cached M9 digest as an officer who already answered a
 -- directory query. Only the journal has to be brought back into agreement.
 seed.MainDirectory.Query()
 while not seed.MainDirectory.rx.queryAt do
    seed.MainDirectory.Work(seed.HistorySync.CPU()+10)
    assert(not seed.MainDirectory.metrics.error,seed.MainDirectory.Debug())
 end
 local donor=save(seed)
 local expected=J.State(d)
 local root=assert(seed.FullHistory.ReadyRoot())
 assert(count(S.store.entries)==1038 and count(S.streams)==12 and count(seed.HistorySections.groups)==43)
 assert(count(missing)==24 and expected.players[main[2]].ep==(ep+3)*.8+9 and expected.players[main[2]].gp==gp*.8)
 local fork=make(1,nil,base)
 local wrong=note(fork,4,'Stale')
 assert(wrong.body.pk==corrected.body.pk and wrong.body.seq==50 and wrong.id~=corrected.id)
 local stale=copy(donor)
 local store=profile(stale).guildSync
 for id in pairs(missing) do
    store.entries[id]=nil
    if store.exactNumbers then store.exactNumbers[id]=nil end
    if store.numberTags then store.numberTags[id]=nil end
 end
 store.entries[wrong.id]=copy(wrong);seed.JournalStorage.Remember(store,wrong)
 -- Just like on a real login, the separate Main directory can already
 -- agree with the peer even though some original v5 envelopes are absent.
 store.directoryLinks={}
 for k in pairs(updates) do
    local row=assert(S.notes[k])
    local e=row.entry
    store.directoryLinks[k]={entry={id=e.id,body={clock=e.body.clock,by=e.body.by}},value=copy(row.value)}
 end
 store.startup=nil
 assert(count(store.entries)==1015)
 local different={}
 for id in pairs(missing) do different[seed.HistorySections.Key(S.store.entries[id])]=true end
 assert(count(different)==3)
 print(('FIXTURE 1015 -> 1038 | +23, 1 note repair | 3/43 sections | %.2f EP %.2f GP | %s'):format(
    expected.players[main[2]].ep,expected.players[main[2]].gp,root:sub(1,12)))
 local rate,latency=tonumber(os.getenv('RRT_BPS')) or 1070,.05
 assert(rate>0)
 print(('NETWORK %.0f B/s per sender, %.0f ms one way'):format(rate,latency*1000))
 local function trial(build,source,peerDir,sendFPS,recvFPS)
    local net,wire,available,bytes={},{},{},{}
    local function join(i,dir,data)
       local db=copy(data);db.ui.syncDebug=true
       local c=make(i,dir and dir..'/',db)
       net[i]=c
       c.SyncRaid=nil
       bytes[i]=0;available[i]=0
       c.env.SendAddonMessage=function(pre,m,ch,to)
          assert(#m<=255)
          local j=i==21 and 22 or 21
          local key=c.Compat.RosterNameKey
          if net[j] and (ch=='GUILD' or ch=='WHISPER' and key(to)==key(names[j])) then
             local at=math.max(c.env.GetTime(),available[i])+#m/rate
             available[i]=at;bytes[i]=bytes[i]+#m
             wire[#wire+1]={i,j,pre,m,ch,at+latency}
          end
          return true
       end
       c.Sync.frame:OnEvent('PLAYER_LOGIN')
       c.HistorySync.World(i==22,i==21)
       return c
    end
    -- Serialize each sender's bytes independently and deliver due packets
    -- on the very next destination frame, before its OnUpdate.
    local function frame(i,fps)
       local c=net[i]
       local now=c.env.GetTime()
       local k=1
       while k<=#wire do
          local p=wire[k]
          if p[2]==i and p[6]<=now+1e-8 then
             table.remove(wire,k)
             c.Sync.Receive(p[3],p[4],p[5],names[p[1]])
          else k=k+1 end
       end
       c.Sync.frame:OnUpdate(1/fps)
       assert(not c.Sync.lastError,c.Sync.lastError)
    end
    math.randomseed(13967)
    local peer=join(21,peerDir,donor)
    for _=1,sendFPS*12 do advance(1/sendFPS);frame(21,sendFPS) end
    assert(peer.FullHistory.ReadyRoot()==root,peer.Sync.HistoryStatus())
    local bank=join(22,source,stale)
    assert(bank.Sync.store.entries[wrong.id] and bank.Sync.store.openReceipts)
    local h=bank.HistorySync
    local run,done
    for tick=1,60*300 do
       advance(1/60)
       if tick%(60/sendFPS)==0 then frame(21,sendFPS) end
       if tick%(60/recvFPS)==0 then
          frame(22,recvFPS)
          run=run or h.run
          if run and not h.run then done=bank.env.GetTime();break end
       end
    end
    assert(done and run.finalResult=='matched',bank.SyncDebug.Text())
    local t=run.trace
    assert(t.added==23 and t.repaired==1 and t.rejected==0 and t.pending==0)
    assert(bank.MainDirectory.metrics.applied==0,bank.MainDirectory.Debug())
    local a=assert(bank.db.noteRepairArchive[wrong.id])
    assert(equal(a.entry,wrong) and a.replacement==corrected.id and a.successor==award.id)
    for _,c in pairs(net) do
       assert(c.FullHistory.ReadyRoot()==root)
       assert(equal(c.Sync.store.entries,S.store.entries))
       assert(equal(c.Journal.State(c.Data()),expected))
    end
    local function dt(time)return time-run.start end
    print(('%s | sender %s %d FPS, receiver %d FPS | selected %.2fs, write %.2f..%.2fs, confirmed %.2fs | %d B received, %d B sent | root %s'):format(
       build,peer.version,sendFPS,recvFPS,dt(run.selectedAt),dt(t.write),dt(t.lastWrite),dt(done),bytes[21],bytes[22],root:sub(1,12)))
    if os.getenv('RRT_PERF') then
       local p=bank.Perf.login
       print(('CPU receiver | peak tick %.2f ms | peak frame %.2f ms | %d/%d over budget | total %.2f ms'):format(
          p.phases.tick.peak,p.peak,p.over,p.frames,p.cpu))
    end
    if os.getenv('RRT_DETAIL') then print(bank.SyncDebug.Text()) end
 end
 local function suite(build,dir)
    for _,pair in ipairs({{60,15},{5,60},{60,5},{60,60}}) do trial(build,dir,dir,pair[1],pair[2]) end
    if previous then trial(build..' mixed',dir,previous,60,15) end
 end
 if baseline then suite('baseline',baseline) end
 suite('current',nil)
end
