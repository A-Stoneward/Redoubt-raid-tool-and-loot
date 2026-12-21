-- texlua tests/raid20.lua writer114
-- Two executions restore the same account, character, guild, clock, and
-- SavedVariables. Neither can know what the other has already broadcast.
return function(make,names,main,ranks,clock,advance,link,previous)
 local seed=make(1,previous and previous..'/')
 local S,M,J=seed.Sync,seed.Model,seed.Journal
 local who=main[2]
 local function grant(c,currency,amount)
    local s,d=c.Sync,c.Data()
    local event=c.Model.MainPoints(d,who,currency,amount,'writer test',names[1],clock())
    s.Commit(d);s.Flush()
    local e=s.lastEntry
    assert(e.body.op.events[1].id==event.id)
    s.FullCheck(e)
    return e,event.id
 end
 local function ready(c)
    for i=1,10000 do
       if c.FullHistory.ReadyRoot() then return c.FullHistory.ReadyRoot() end
       c.HistoryFingerprint.Work()
    end
    error('writer fingerprint stalled')
 end
 local function snapshot(c)
    c.Sync.Flush();ready(c)
    c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    assert(c.Sync.store.startup)
    return M.Copy(c.db)
 end
 local function restore(saved)
    local c=make(1,nil,M.Copy(saved))
    c.SyncRaid=nil
    assert(not c.Sync.own and J.Equal(c.db.historyWriterStreams,saved.historyWriterStreams))
    return c
 end
 local function receive(c,entries)
    local s=c.Sync
    for _,e in ipairs(entries) do
       s.FullCheck(e)
       assert(s.FullPut(e)=='add')
    end
    s.FullRebuild(true)
    while s.projectJob do s.StepProjection(math.huge) end
    assert(not s.projectError and not s.store.openReceipts and not s.store.needsProjection)
    assert(J.Equal(c.Journal.Project(s.store.entries),s.canonical))
    ready(c)
 end
 local function count(rows)
    local n=0
    for _ in pairs(rows) do n=n+1 end
    return n
 end
 M.AddPlayer(seed.Data(),names[2],who,0,50,names[1],clock(),'Member','WARRIOR')
 S.Commit(seed.Data())
 local last=grant(seed,'ep',100)
 local base=snapshot(seed)
 local a,b=restore(base),restore(base)
 assert(a.Sync.nonce==b.Sync.nonce and ready(a)==ready(b))
 local x,xid=grant(a,'ep',10)
 local y,yid=grant(b,'gp',30)
 assert(x.body.pk~=y.body.pk and xid~=yid)
 for _,e in ipairs({x,y}) do
    assert(e.body.by==last.body.by and e.body.pk~=last.body.pk and e.body.seq==1)
    assert(e.body.deps[last.body.pk]==last.id and not e.body.deps[e.body.pk])
 end
 local x2,xid2=grant(a,'gp',7)
 local y2,yid2=grant(b,'ep',5)
 assert(xid2-xid==4294967296 and yid2-yid==4294967296 and xid2~=yid2)
 for _,pair in ipairs({{x,x2},{y,y2}}) do
    local first,second=pair[1],pair[2]
    assert(second.body.pk==first.body.pk and second.body.seq==2)
    assert(count(second.body.deps)==1 and second.body.deps[first.body.pk]==first.id)
 end
 -- Opposite arrival order, including a successor before its predecessor.
 receive(a,{y2,y});receive(b,{x,x2})
 assert(ready(a)==ready(b) and J.Equal(a.Sync.canonical,b.Sync.canonical))
 assert(a.Data().players[who].ep==115 and a.Data().players[who].gp==87)
 assert(J.Equal(a.Sync.store.entries[last.id],last))
 local merged=restore(snapshot(a))
 local m=grant(merged,'ep',5)
 assert(count(m.body.deps)==2 and m.body.deps[x.body.pk]==x2.id and m.body.deps[y.body.pk]==y2.id)
 receive(a,{m});receive(b,{m})
 merged.Model.Decay(merged.Data(),names[1],clock());merged.Sync.Commit(merged.Data())
 local decay=merged.Sync.lastEntry
 assert(decay.body.deps[m.body.pk]==m.id and count(decay.body.deps)==1)
 receive(a,{decay});receive(b,{decay})
 assert(ready(a)==ready(b) and ready(a)==ready(merged))
 assert(a.Data().players[who].ep==96 and a.Data().players[who].gp==87*.8)
 print('PASS: restored writer forks avoided, concurrent awards merged once, ordered decay and equal roots')

 -- Cross the legacy dependency bound with successive independent sessions.
 -- Each new stream still covers every earlier record through its predecessor.
 local tip=decay
 local short,long
 for i=1,505 do
    merged.Sync.own=nil
    merged.Sync.jobs={};merged.Sync.queue={}
    local e=grant(merged,'ep',1)
    assert(e.body.seq==1 and e.body.pk~=tip.body.pk)
    assert(count(e.body.deps)==1 and e.body.deps[tip.body.pk]==tip.id)
    tip=e
    if i==496 then short=snapshot(merged) elseif i==504 then long=snapshot(merged) end
 end
 assert(count(merged.Sync.head)>500)
 local reloaded=restore(snapshot(merged))
 assert(ready(merged)==ready(reloaded))
 assert(reloaded.Data().players[who].ep==601 and reloaded.Data().players[who].gp==87*.8)
 assert(J.Equal(reloaded.Journal.Project(reloaded.Sync.store.entries),reloaded.Sync.canonical))
 print('PASS: 505 successive writer rotations with one dependency each, reload and replay')

 -- Miss one broadcast, then nine. The first is repaired by HG alone. In
 -- the second case two older parents fall outside the seven recent heads.
 local function background(saved,missing)
    local net,wire={},{}
    local expected=ready(reloaded)
    local beacon
    local function join(i,db)
       local c=make(i,nil,M.Copy(db));net[i]=c
       c.SyncRaid=nil;c.HistorySync.login=true;c.MainDirectory.asked=true
       c.env.SendAddonMessage=function(pre,m,ch,to)
          assert(#m<=255)
          if i==21 and m:sub(1,3)=='HB|' then
             assert(m:find('|1/1|0=0,',1,true) and m:find(tip.body.pk:sub(1,10)..'=1',1,true))
             beacon=m
          end
          wire[#wire+1]={i,pre,m,ch,to};return true
       end
       return c
    end
    local donor,bank=join(21,reloaded.db),join(22,saved)
    local check
    for frame=1,6000 do
       advance(.05)
       for _,c in pairs(net) do c.Sync.frame:OnUpdate(.05);assert(not c.Sync.lastError,c.Sync.lastError) end
       local q=wire;wire={}
       for _,p in ipairs(q) do
          local i,pre,m,ch,to=table.unpack(p)
          local j=i==21 and 22 or 21;local c=net[j];local key=c.Compat.RosterNameKey
          if ch=='GUILD' or ch=='WHISPER' and key(to)==key(names[j]) then c.Sync.Receive(pre,m,ch,names[i]) end
       end
       check=check or bank.HistorySync.run
       if frame>=1200 and not bank.HistorySync.run and bank.FullHistory.ReadyRoot()==expected then break end
    end
    assert(beacon and donor.FullHistory.ReadyRoot()==expected and bank.FullHistory.ReadyRoot()==expected)
    assert(bank.Data().players[who].ep==601 and bank.Gossip.stats.requests>0)
    if missing==1 then assert(not check and bank.Gossip.stats.requests==1)
    else assert(check and check.background and check.finalResult=='matched') end
    if previous then
       local peer=seed.Compat.RosterNameKey(names[21])
       seed.Versions.peers[peer]={version=donor.version};seed.Sync.firstRoster=1
       seed.Gossip.Raw(beacon,peer,'GUILD')
       assert(seed.Gossip.want[tip.body.pk:sub(1,10)],'legacy peer did not recognize recent writer')
    end
 end
 background(long,1);background(short,9)
 print('PASS: large guild advertisement, inexpensive single-gap repair and automatic recovery beyond the sample')
end
