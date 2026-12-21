-- texlua tests/raid20.lua sync114
-- A guildmate asks for old records just before a manual transfer. Both the
-- initial guild repair and whispered retry must yield to the transfer and live EP.
return function(a,make,names,main,ranks,clock,advance)
 local S,H,G,F,E=a.Sync,a.HistorySync,a.Gossip,a.FullHistory,a.env
 local peer=a.Compat.RosterNameKey(names[2])
 local now=E.GetTime
 local checkpoints=0
 E.SendAddonMessage=function(pre,m,ch,to)
    assert(#m<=255)
    if pre==S.prefix..'R' and m:sub(1,3)=='Q5|' then checkpoints=checkpoints+1 end
    return true
 end
 local function pump()
    advance(.11);S.Pump(now())
 end
 local function drain()
    for i=1,1000 do
       if not next(S.jobs) and not S.queue[1] then return end
       pump()
    end
    error('send queue stalled')
 end
 local function grant()
    advance(1)
    local event=a.Model.MainPoints(a.Data(),main[2],'ep',1,'sync test',names[1],clock())
    S.Commit(a.Data())
    local e=S.lastEntry
    assert(e.body.op.events[1].id==event.id)
    return e
 end
 a.Versions.Receive('RV?|'..a.version..'|123-45','GUILD',peer,{name=names[2]},function()end)
 assert(S.firstRoster and a.Versions.Allows(peer))
 G.Reset()
 local old=grant()
 drain()
 local seq=old.body.seq
 local request='HG|'..old.body.pk:sub(1,10)..'|'..seq..'|'..seq
 assert(G.Raw(request,peer,'WHISPER'))
 assert(G.Raw(request,peer,'WHISPER'))
 local group=assert(S.jobs['E:*:'..old.id])
 local direct=assert(S.jobs['E:'..peer..':'..old.id])
 local batch=H.io.packet({t='fa',k='batch',token=1,single=old,run='234-56-7',side='r'},peer,3,'test:batch')
 local live=assert(S.jobs['E:*:'..grant().id])
 G.Checkpoint();a.Checkpoint.Tick(now())
 assert(checkpoints==0,'checkpoint overtook a pending live EP update')
 pump()
 assert(live.i==2 and batch.i==1 and group.i==1 and direct.i==1,'live EP did not go first')
 for i=2,live.n do pump() end
 a.Checkpoint.Tick(now())
 assert(checkpoints==1 and group.i==1,'checkpoint waited for a background guild repair')
 pump()
 assert(batch.i==2 and group.i==1 and direct.i==1,'background replies delayed the manual transfer')
 H.io.entry(old,nil,1)
 assert(S.jobs[group.tag]==group and group.priority==live.priority,'live resend must promote the existing job')
 pump()
 assert(group.i==2,'promoted live resend was delayed')
 drain()
 assert(direct.i==direct.n+1 and batch.i==batch.n+1,'queued requests were abandoned')
 print('PASS: live EP, history batch, then background repairs, including promotion and queue drain')

 -- Advance the clock without delivering data. A gap announcement stays valid
 -- for 200 s, enough to test both the startup delay and the stalled transfer.
 local function advertise()
    G.Reset()
    local key='ffeeddccbb'
    assert(G.Raw('HB|0123456789ab|1/1|'..key..'=12',peer,'GUILD'))
    assert(G.want[key] and G.want[key].peers[peer])
    return G.stats.requests
 end
 local function received(before)
    assert(G.stats.requests==before+1 and G.Expecting(peer),'background fallback did not resume')
    local q=S.queue[#S.queue]
    assert(q.m=='HG|ffeeddccbb|1|8' and q.target==peer,'wrong background repair range')
 end
 local before=advertise()
 H.Start('full')
 local run=assert(H.run)
 advance(115);G.Tick()
 assert(G.stats.requests==before,'initial request suppression lost')
 F.Enqueue(run,peer)
 run.active=peer
 local c=run.selected[peer];c.started=true;c.collecting=true;c.pullOnly=true
 c.secWait={key='r42',request=1,root=old.id,haveSet={}}
 F.Handle({run=c.run,side='r',k='end85',key='r42',request=1,root=old.id,extra={}},peer)
 assert(not c.secWait)
 advance(12);G.next=now()
 G.Checkpoint();G.Tick()
 assert(checkpoints==2 and S.queue[#S.queue].m:sub(1,3)=='HB|','checkpoint or beacon blocked by transfer')
 assert(G.stats.requests==before,'initiator started duplicate repair after 120s')
 advance(35);c.at=now();run.usefulAt=now();G.Tick()
 received(before)
 H.run=nil
 drain()
 print('PASS: full transfer defers HG after 120s, checkpoint and beacon continue, idle fallback ignores pings')

 -- In the pull-only collection pass the passive sender has no H.run.
 -- A raid starts after the manifest leaves but before the request arrives.
 local function ready()
    for i=1,1000 do
       if F.ReadyRoot() and not a.HistorySections.Pending() then return F.ReadyRoot() end
       S.Work(H.CPU()+10)
    end
    error('local history did not settle')
 end
 local runID='345-67-8'
 local function incoming(o)
    o.run=runID;o.side='i';F.Handle(o,peer)
 end
 local root=ready()
 F.Raw('HF2?|'..runID..'|L|-',peer,'WHISPER')
 local responder=assert(F.watch[peer])
 incoming({k='details'})
 local key=a.HistorySections.Key(old)
 local hash=a.HistorySections.groups[key].hash
 local raid=a.Model.StartRaid(a.Data(),'UBRS',names[1],clock())
 assert(not a.HistoryFingerprint.View() and a.HistorySections.groups[key].hash==hash)
 local get={k='getSec85',key=key,request=1,root=root,hash=hash,have={}}
 before=advertise()
 incoming(get)
 local sending=assert(responder.tx,'unrelated write restarted a valid transfer')
 -- The sender can receive corrections while building a batch. It must
 -- still make progress on immutable records during a local replay.
 S.store.needsProjection=true
 S.FullRebuild(true)
 assert(S.projectJob and sending.preparing)
 S.Work(H.CPU()+10)
 assert(not sending.preparing,'preparation starved behind local replay')
 local latest=ready()
 assert(latest~=root and a.HistorySections.groups[key].hash==hash)
 incoming(get)
 assert(responder.tx==sending and responder.offeredSections.root==root,'retry replaced the active section')
 advance(12);G.Tick()
 assert(G.stats.requests==before,'serving client started a duplicate repair')
 advance(35);responder.at=now();G.Tick()
 received(before)
 -- Simulate batch acknowledgements, then check against the stale root.
 for i=1,100 do
    F.Work(H.CPU()+10);F.Tick(now())
    if not responder.tx then break end
    for token in pairs(sending.flight) do incoming({k='batchAck',token=token}) end
 end
 assert(not responder.tx and responder.lastSecEnd.root==root)
 incoming(get)
 assert(not responder.tx and responder.offeredSections.root==root,'repeat end started a new transfer')
 incoming({k='check',root=root})
 assert(responder.offeredSections.root==latest,'final comparison did not refresh the changed manifest')
 -- The next request is for a section which actually changed.
 local raidKey='r'..('%.0f'):format(raid)
 local raidHash=a.HistorySections.groups[raidKey].hash
 advance(1)
 a.Model.EndRaid(a.Data(),names[1],clock())
 local ended=ready()
 assert(ended~=latest and a.HistorySections.groups[raidKey].hash~=raidHash)
 incoming({k='getSec85',key=raidKey,request=2,root=latest,hash=raidHash,have={}})
 assert(not responder.tx and responder.offeredSections.root==ended,'changed section sent against stale manifest')
 print('PASS: unchanged sections survive unrelated writes and retries, changed sections require fresh comparison')
 before=advertise()
 advance(12);G.Tick()
 assert(G.stats.requests==before)
 incoming({k='bye'})
 advance(2);G.Tick()
 received(before)
 print('PASS: passive sender defers HG until its transfer stalls or ends')

 -- Previously a request for at least 25% of a raid could compress both
 -- a complete archive and the missing records before sending anything.
 local U=a.HistorySections
 local sec=U.groups[raidKey]
 local subset={}
 for i=1,math.ceil(#sec.list/2) do subset[i]=sec.list[i] end
 assert(a.Data().raids[raid].finish and #subset<#sec.list and not sec.archive)
 local compressed=U.compressed
 local function step() end
 assert(not U.Select(raidKey,sec,subset,step) and U.compressed==compressed and not sec.archive)
 local archive=assert(U.Select(raidKey,sec,sec.list,step))
 assert(#archive>0 and sec.archive==archive and U.compressed==compressed+1)
 assert(not U.Select(raidKey,sec,subset,step) and U.compressed==compressed+1)
 assert(U.Select(raidKey,sec,sec.list,step)==archive and U.compressed==compressed+1)
 print('PASS: partial raid uses missing IDs, whole raid still builds and reuses an archive')
end
