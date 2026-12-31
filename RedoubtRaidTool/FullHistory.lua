local _,A=...
-- Full history and pull-only login. HF2 compares verified journal roots first;
-- older wire protocols use a different addon prefix.
local F={};A.FullHistory=F
local H,X,B,C=A.HistorySync,A.HistoryHash,A.Backup,A.Compat
local function now()return GetTime and GetTime() or A.Sync.clock end
local function sorted(m)local a={};for k in pairs(m) do a[#a+1]=k end;table.sort(a,function(x,y) if type(x)~=type(y) then return type(x)<type(y) end;return x<y end);return a end
local function hex(x,n)return X.ValidHex(x,n) end
local function num(x,max)return type(x)=='number' and x%1==0 and x>=0 and x<=max end
local function pending(s)return s.projectJob or s.dirty and next(s.created) or next(s.verifying) or next(s.staged) or s.store.inbox end
local function quantity(n)return n..(n==1 and ' record' or ' records') end
function F.Reset()
    F.epoch=0;F.watch={};F.tasks={};A.HistorySections.Reset()
end
function F.Changed(id)
    local e=A.Sync.store.entries[id]
    if e and e.body.op and e.body.op.decaySkip then A.DecayReminder.Index(A.Sync.decaySkips,e.body) end
    A.HistoryFingerprint.Written(id,A.Sync.store.entries[id]);A.HistorySections.Written(A.Sync.store.entries[id])
    F.epoch=(F.epoch or 0)+1
end
local P=A.HistoryFingerprint
local D,T=A.SyncDebug,A.SyncTrace
local waitFor={open='history summary',page='list of record IDs',get='requested records',data='peer receipt / write',check='final confirmation of matching databases'}
local peerState={verify='verifying records',rebuild='rebuilding history',done='complete',audit='auditing history',ready='ready',failed='rejected record or sync'}
local function send(c,k,p,tag,priority)
    p=p or {};p.t='fa';p.k=k;p.run=c.run;p.side=c.initiator and 'i' or 'r'
    if c.initiator then
        local r=H.run
        if r and r.selected[c.peer]==c then
            if k=='open' and not c.remote then D.Step(r,c.peer,'summary requested') end
            if waitFor[k] and (k~='open' or not c.remote) then D.Wait(r,c.peer,waitFor[k]) end
            if k=='open' and r.debug then p.diag=1 end
            if k=='get' then D.Step(r,c.peer,'records requested') end
            if k=='data' then D.Step(r,c.peer,'records queued for transfer') end
            if k=='check' then D.Step(r,c.peer,'final confirmation requested') end
        end
    elseif c.debugPeer and (k=='ack' or k=='done' or k=='busy' or k=='fail' or k=='summary') then
        p.rc=c.received or 0;p.wc=c.add+c.repair
        p.ds=c.failed and 'failed' or c.pendingVerify and next(c.pendingVerify) and 'verify'
            or k=='done' and 'done' or c.check and 'rebuild' or c.reply and 'audit' or 'ready'
    end
    if c.stats and not c.initiator and (k=='done' or k=='fail' or (not A.Versions.Compact(c.peer) and (k=='equal' or k=='heads' or k=='summary'))) then
        local m={};for key,val in pairs(c.stats) do if key~='begin' then m[key]=val end end
        p.perf=m
    end
    -- Smaller class than bulk pages, below live loot and EP/GP. Only pin one
    -- queued copy of each reply; resending a probe must not enqueue a second stream.
    local fp=k=='equal' or k=='heads' or k=='summary'
    if fp or k=='done' or k=='check' or k=='busy' or k=='bye' or k=='received' then
        priority=-1;tag=tag or k
    end
    local j=H.io.packet(p,c.peer,priority or 2,tag and ('F:'..c.run..':'..c.peer..':'..p.side..':'..tag))
    T.Queued(c,k,j,p)
    if k=='askTail' then c.tailRequest=j end
    if j and fp and not c.initiator then c.fpJob=j end
    if j and not c.initiator and c.debugPeer and fp then
        j.fpTrace=true;D.Handshake('serve',c.peer,c.run,'queued')
    end
    if j and c.stats then j.measure=c.stats;j.queuedAt=j.queuedAt or now() end
end

-- Per peer, direction and run; count original IDs in storage, not packets or
-- queued writes. A passive peer may be serving somebody else's manual sync.
local function full(c)return c.initiator and (c.collecting or not c.pullOnly) or not c.initiator and c.accept end
local function plan(c,key,total)
    if not num(total,20000000) or total==0 then return end
    if c.initiator and H.run and H.run.debug then local x=D.Peer(H.run,c.peer);x.planAt=x.planAt or now() end
    if not full(c) then return end
    local m=c[key] or {done=key=='inMeter' and (c.gotCount or 0) or 0};c[key]=m
    if key=='outMeter' and not m.ids then m.ids={} end
    if not m.nextAt or not m.active then m.nextAt=now()+15 end
    m.total=total;m.active=m.done<total;m.touched=now()
    return m
end
local function touch(m)
    if m and m.active then m.touched=now() end
end
local function cancelTailRetry(c)
    local j=c.tailRequest
    if c.tailRetries and j and j.i==1 and A.Sync.jobs[j.tag]==j then
        A.Sync.jobs[j.tag]=nil;c.tailRequest=nil
    end
end
local function tailProgress(c)
    if c.initiator and c.suffix=='receive' and not c.finishedStream then
        cancelTailRetry(c)
        c.tailProgress=now();c.tailDelay=12;c.tailRetryAt=c.tailProgress+c.tailDelay
    end
end
local function stored(c,id)
    if c.got[id] then return end
    tailProgress(c)
    c.got[id]=true;c.gotCount=(c.gotCount or 0)+1
    local m=c.inMeter;if m then m.done=c.gotCount;touch(m) end
end
local function confirmed(c,ids,except)
    local m=c.outMeter;if not m then
        if c.tx and c.tx.delta then c.beforePlan=c.beforePlan or {};for _,id in ipairs(ids) do if not (except and except[id]) then c.beforePlan[id]=true end end end
        return
    end
    for _,id in ipairs(ids) do if not (except and except[id]) and not m.ids[id] then
        m.ids[id]=true;m.done=m.done+1
    end end
    touch(m)
end
local function announce(c,t)
    if not full(c) or c.failed or c.reported or c.same then return end
    local function one(m,out)
        if not m or not m.active then return end
        if m.done>=m.total then m.active=false;return end
        if t>=m.nextAt and m.touched>(m.last or -1) then
            local row=H.io.member(c.peer);local name=C.CharacterLabel(row and row.name or c.peer)
            A.Print((out and 'Sending missing records to ' or 'Receiving missing records from ')..name..' '..m.done..'/'..m.total)
            m.last=t;m.nextAt=t+15
        end
    end
    one(c.inMeter,false);one(c.outMeter,true)
end
local function pauseMeters(c)
    if c.inMeter then c.inMeter.active=false end
    if c.outMeter then c.outMeter.active=false end
end
-- Keep the watchdog snapshot for diagnostics without a second generic chat
-- reminder while this run already displays its per-character counters.
function F.Reporting(r,t)
    for _,c in pairs(r.selected) do
        if not c.failed and not c.reported and not c.same then
            local a,b=c.inMeter,c.outMeter
            if (a and a.active and t-a.touched<=15) or (b and b.active and t-b.touched<=15) then return true end
        end
    end
end
local function countPlan(c,key,ids)
    local m=c[key];local n=key=='inMeter' and (c.gotCount or 0) or (m and m.done or 0)
    local seen=key=='inMeter' and c.got or (m and m.ids or {})
    for id in pairs(ids) do if not seen[id] then n=n+1 end end
    return n
end
local function resetPass(c)
    pauseMeters(c)
    c.section=nil;c.secWait=nil;c.secReady=nil;c.secRetry=nil;c.secSource=nil
    c.delta8=nil;c.deferHeads=nil;c.getIDs=nil;c.req=nil;c.remote=nil;c.want={};c.give={};c.pages=nil;c.work=nil;c.scanAt=nil;c.waitAck=nil;c.same=nil;c.peerRoot=nil
    c.tailRetryAt=nil;c.tailRequest=nil;c.tailDelay=nil;c.tailProgress=nil;c.tailRetries=nil
    c.suffix=nil;c.tx=nil;c.receiveRange=nil;c.finishedStream=nil;c.tailAccepted=nil;c.checkAt=nil;c.tailSent=nil;c.checkRoot=nil;c.checkedLocal=nil;c.tailHello=nil;c.tailRanges=nil
end
local function newPeer(r,p)
    local c={peer=p,run=r.id,initiator=true,start=now(),at=now(),sent={},got={},add=0,repair=0,hisAdd=0,hisRepair=0}
    resetPass(c);return c
end
local function view(c)
    return P.View()
end
local function healthy(v)
    local s=A.Sync
    return v and v.root and not v.invalidKey and not next(v.bad) and not pending(s) and not (s.dirty and next(s.touched or {}))
        and not s.store.damaged and not s.store.needsProjection and not s.store.openReceipts and not s.HistoryBlocked()
end
function F.ReadyRoot()
    local v=P.View();return healthy(v) and v.root or nil
end
local function probe(c)
    if c.probeQueued then return end
    local r=H.run;local x=D.Peer(r,c.peer)
    if r.debug then
        c.stats=c.stats or x.localStats or {begin=now()};x.localStats=c.stats
        c.fpStarted=c.fpStarted or now();c.fpCPU=c.fpCPU or (P.p and P.p.workUs or 0)
    end
    local v=P.View();if not v then D.Wait(r,c.peer,'local fingerprint');return end
    if v.invalidKey then c.failed=true;c.failure=D.Error('audit');return end
    if c.stats and not c.stats.localReadyMs then
        c.stats.localReadyMs=math.floor((now()-c.fpStarted)*1000+.5)
        c.stats.fpUs=math.max(0,(P.p.workUs or 0)-c.fpCPU)
    end
    c.probed=healthy(v) and v.root or '-';c.probedEpoch=F.epoch
    x.probeQueued=x.probeQueued or now();c.probeQueued=true
    D.Wait(r,c.peer,'fingerprint request in local send queue')
    D.RememberAttempt(r,c.peer,c.run)
    local diag=r.debug and A.Versions.Sequential(c.peer)
    H.io.raw('HF2?|'..c.run..'|'..(c.pullOnly and 'L' or 'F')..'|'..c.probed..(diag and '|1' or ''),c.peer,function(sent)
        c.probeQueued=nil;c.openAt=now()
        if H.run~=r or r.selected[c.peer]~=c then return end
        if sent then
            x.probeSent=x.probeSent or now();x.probes=(x.probes or 0)+1
            if not c.firstSend then c.firstSend=now();c.at=c.firstSend end
            D.Wait(r,c.peer,'peer fingerprint reply')
        end
    end)
end
function F.Enqueue(r,p)
    local c=newPeer(r,p);r.selected[p]=c;r.order[#r.order+1]=p
    D.Wait(r,p,'queued behind active peer')
end
-- A matching response requires no transfer slot, even during another transfer.
function F.Discovery(r,c,root)
    if not c or c.started or c.failed or c.run~=r.id then return end
    c.advertised=root
    if not root or root=='-' or root~=F.ReadyRoot() or not A.Versions.Allows(c.peer) then return end
    local t=now();local x=D.Peer(r,c.peer)
    r.chosen=true;r.selectedAt=r.selectedAt or t;r.usefulAt=t
    x.selectedAt=t;x.answerAt=t
    c.started=true;c.start=t;c.at=t;c.fast=true;c.confirmedRoot=root;c.same=F.epoch;c.retired=true
    D.Step(r,c.peer,'matching discovery fingerprint',true)
    return true
end
-- Reconfirming an unchanged peer while waiting for someone else isn't new work.
local function matchedProgress(r,c)
    if c.lastMatchedEpoch~=F.epoch then r.usefulAt=now();c.lastMatchedEpoch=F.epoch end
end
local function open(c)
    probe(c)
end
function F.Select(r,p)
    if r.selected[p] and r.selected[p].peer then return end
    local c=newPeer(r,p);r.selected[p]=c
    D.First(r,p);D.Wait(r,p,'history summary')
    c.fast=true;c.pullOnly=r.mode=='login'
    if c.pullOnly then r.fpLogin=true end
    T.Attach(c)
    probe(c)
end
local function line(c,ok)
    if c.reported then return end;c.reported=true
    local a={}
    if c.add>0 then a[#a+1]='updated my history with '..quantity(c.add) end
    local adds=c.hisAdd+(c.baseAdd or 0);if adds>0 then a[#a+1]='updated his history '..quantity(adds) end
    if c.repair>0 then a[#a+1]='repaired '..c.repair..' of my records' end
    local repairs=c.hisRepair+(c.baseRepair or 0);if repairs>0 then a[#a+1]='repaired '..repairs..' of his records' end
    if not ok then a[#a+1]='partial sync' elseif #a==0 then a[1]='no update' end
    D.End(H.run,c.peer,ok,ok and 'matched' or (c.failure or 'incomplete'))
    local row=H.io.member(c.peer)
    A.Print('full sync with '..C.CharacterLabel(row and row.name or c.peer)..' over, '..table.concat(a,', '))
end
local function closed(c)
    if c.failed or not A.Sync.GuildPeer(c.peer) then return true end
    if c.initiator then return not H.run or H.run.selected[c.peer]~=c or c.retired or c.reported end
    return F.watch[c.peer]~=c
end
local function fail(c,code,id)
    if c.failed then return end
    c.failed=true;c.failure=D.Error(code or 'rebuild',id)
    if not c.initiator then send(c,'fail',{why=code or 'rebuild',bad=id},'fail',1) end
end
-- Bulk compression/decoding is resumable. Live messages still use the
-- existing higher-priority queue; idle clients do no work here.
local function slice()
    if H.CPU()>=F.deadline then coroutine.yield() end
end
local function schedule(c,fn,tx)
    F.tasks[#F.tasks+1]={c=c,co=coroutine.create(fn),tx=tx}
end
function F.Work(stop,sendOnly)
    stop=stop or H.CPU()+(A.Sync.workBudget or 1.3)
    local q=F.tasks
    if not q or not q[1] then if P.p and not P.p.root and not P.p.invalidKey then P.Work(stop) elseif A.HistorySections.Pending() then A.HistorySections.Work(stop) end;return end
    F.deadline=stop
    repeat
        if sendOnly and not q[1].tx then break end
        local task=table.remove(q,1)
        if not closed(task.c) then
            local m=task.c.stats;local start=m and H.CPU()
            local ok=coroutine.resume(task.co)
            if m then m.codecUs=(m.codecUs or 0)+math.floor((H.CPU()-start)*1000+.5) end
            if not ok then fail(task.c,'rows')
            elseif coroutine.status(task.co)~='dead' then q[#q+1]=task end
        end
    until not q[1] or H.CPU()>=F.deadline
    F.deadline=nil
end
local safeHeads
-- Advertise support explicitly. A released peer with the same addon
-- version may still accept just one section per transfer.
local SECTION_WINDOW=3
local SECTION_ROWS=192
local function summary(c)
    if A.Sync.store.conflict then fail(c,'conflict',A.Sync.store.conflict);return end
    local v=view(c);if not v then c.reply=true;return end
    c.reply=nil
    if c.stats and not c.stats.readyMs then
        c.stats.readyMs=math.floor((now()-c.stats.begin)*1000+.5)
        c.stats.fpUs=math.max(0,(P.p.workUs or 0)-(c.fpCPU or 0))
    end
    if v.invalidKey then fail(c,'audit');return end
    if c.fast and c.offered==v.root and healthy(v) then
        if c.accept then A.LocalHistory.Reconciled() end
        if c.add+c.repair>0 or c.debugPeer then
            send(c,'equal',{fmt=2,root=v.root,a=c.add,b=c.repair})
        else H.io.raw('HF2!|'..c.run..'|'..v.root,c.peer) end
        return
    end
    if not c.noTail and healthy(v) and safeHeads(A.Sync.head,v.n) then
        send(c,'heads',{root=v.root,n=v.n,h=A.Sync.head},'heads:'..v.root);return
    end
    if not c.noSections and A.Versions.Events85(c.peer) and not v.invalidKey and not next(v.bad) then
        local index=A.HistorySections.Manifest(v)
        if not index then c.reply=true;return end
        -- Keep only this requester's last offer. A write in a different
        -- section does not invalidate the immutable IDs in the one requested.
        c.offeredSections={root=v.root,index=index,view=v}
        send(c,'sections85',{root=v.root,index=index,n=v.n,win85=SECTION_WINDOW},'sections:'..v.root);return
    end
    local modern=A.Versions.Blocks(c.peer)
    if modern and c.askedEmpty==nil and c.offered and c.offered~='-' and c.offered~=v.root then
        -- The empty history root is guild/season scoped and independent of writer streams.
        local p=P.p;p.emptyRoot=p.emptyRoot or X.Hash(B.Encode({'Redoubt content history',2,p.g.scope,p.g.season,0,''}))
        if c.offered==p.emptyRoot then c.askedEmpty=true end
    end
    if modern and not c.noTail and not c.delayedSummary and not next(v.bad) and pending(A.Sync) then
        c.delayedSummary=now()+1.2;c.reply=true;return
    end
    if c.delayedSummary and now()<c.delayedSummary then c.reply=true;return end
    local totals
    if modern then
        totals={};for k in pairs(v.cache.blocks) do
            local n=#P.List(v,k);totals[k]=n
        end
        for id in pairs(v.bad) do local k=id:sub(1,2);totals[k]=(totals[k] or 1)-1 end
    end
    local empty=modern and c.askedEmpty and not next(v.bad)
    local hashes=c.fast and v.cache.blocks or v.blocks;local absent,counts= nil,totals
    if modern and not empty and c.blockMask then
        local list={};local h={};counts={}
        for _,k in ipairs(sorted(hashes)) do
            if c.blockMask[k] then h[k]=hashes[k];counts[k]=totals[k]
            else list[#list+1]=k..tostring(totals[k]) end
        end
        hashes=h;absent=table.concat(list,',')
    end
    send(c,'summary',{h=not empty and hashes or {},root=v.root,fmt=2,absent8=absent,base8=absent and c.maskRoot or nil,
        blocks8=modern or nil,whole8=empty or nil,n=modern and v.n or nil,counts=not empty and counts or nil,
        why=modern and (c.why8 or (not healthy(v) and 'pending or incomplete source' or 'writer sequence gap')) or nil},'sum:'..v.root..':'..(c.maskRoot or '')..(empty and ':0' or ''))
end
local function ack(c)
    send(c,'ack',{a=c.add,b=c.repair}) -- cumulative, duplicate packets do not inflate counts
end
local function take(c,o,checked)
    local e=o.e;if type(e)~='table' or not hex(e.id,64) or type(e.body)~='table' or not hex(e.body.pk,64) or type(e.body.by)~='string' then return end
    local s=A.Sync;local id=e.id
    if c.initiator and not c.want[id] then return end
    T.In(e,c.peer,c,'history')
    if c.got[id] then if not c.initiator and not o.batch then ack(c) end;return end
    if not c.initiator and not c.accept then return end
    if c.initiator or c.debugPeer then
        c.seenData=c.seenData or {}
        if not c.seenData[id] then
            c.seenData[id]=true;c.received=(c.received or 0)+1
            if c.initiator then D.In(H.run,c.peer);D.Step(H.run,c.peer,'record received',true) end
        end
    end
    if s.store.entries[id] and not (s.store.damaged and s.store.damaged[id]) then
        stored(c,id);if c.initiator then c.want[id]=nil elseif not o.batch then ack(c) end;return
    end
    if c.initiator then D.Wait(H.run,c.peer,'local content check') end
    if c.debugPeer then c.pendingVerify=c.pendingVerify or {};c.pendingVerify[id]=true end
    local task=H.io.verify('fa:'..c.run..':'..c.peer..':'..id,function() s.FullCheck(e,checked) end,function()
        if closed(c) then return end
        if c.trace then
            T.Mark(c,'verified')
            if c.trace.checking then c.trace.checking[id]=nil end
        end
        local function complete(kind,err,start)
            if closed(c) then return end
            if err then T.Result(e,'rejected',c,'conflict')
            elseif kind then T.Result(e,kind=='add' and 'added' or 'repaired',c) end
            if start then c.stats.putUs=(c.stats.putUs or 0)+math.floor((H.CPU()-start)*1000+.5) end
            if err then fail(c,'conflict',id);return end
            if c.pendingVerify then c.pendingVerify[id]=nil end
            stored(c,id);c.want[id]=nil;c.at=now();T.Timer(c,'record stored')
            if kind then c.progress=now();c[kind]=c[kind]+1
                if c.initiator and H.run then H.run.rx=H.run.rx+1;H.run.applied=now();H.run.usefulAt=now();D.Put(H.run,c.peer);D.Step(H.run,c.peer,'verified record written',true) end
            end
            if not c.initiator and not o.batch then ack(c) end
        end
        if s.ResolveNote(e,c.peer,function(ok,kind)
            if ok then complete(kind) else complete(nil,'conflict') end
        end,c) then return end
        local start=c.stats and H.CPU();local kind,err=s.FullPut(e,c)
        complete(kind,err,start)
    end,function(err)
        if c.trace and c.trace.checking then c.trace.checking[id]=nil end
        if not closed(c) then T.Result(e,'rejected',c,D.Code(err));fail(c,D.Code(err),id) end
    end)
    if task and c.trace then c.trace.checking=c.trace.checking or {};c.trace.checking[id]=true end
    if task and c.stats then task.measure=c.stats;task.enqueued=now() end
end
local function rebuild(c)
    local v=view(c);if not v or v.invalidKey or next(v.bad) then return false end
    if A.Sync.store.conflict then fail(c,'conflict',A.Sync.store.conflict);return false end
    if c.fast and healthy(v) then return true end
    if pending(A.Sync) then return false end
    local ok,good=pcall(A.Sync.FullRebuild,true)
    if ok and good then return true end
    return false
end
-- Each head's ID hashes its body, including its previous ID. Compare at the
-- SHORTER peer's sequence, not merely the last sequence number or record count.
safeHeads=function(h,n)
    if type(h)~='table' or not num(n,10000000) then return end
    local sum,keys=0,0
    for pk,v in pairs(h) do
        if not hex(pk,64) or type(v)~='table' or not num(v.n,10000000) or v.n==0 or not hex(v.id,64) then return end
        keys=keys+1;sum=sum+v.n;if keys>500 or sum>n then return end
    end
    return sum==n
end
local function covers(short)
    local s=A.Sync
    for pk,h in pairs(short) do
        if not s.head[pk] or s.head[pk].n<h.n or s.streams[pk][h.n]~=h.id then return false end
    end
    return true
end
local function longer(h)
    for pk,one in pairs(A.Sync.head) do if one.n>(h[pk] and h[pk].n or 0) then return false end end
    return true
end
local function span(c,short,long)
    local list={};for _,pk in ipairs(sorted(long)) do
        local first=(short[pk] and short[pk].n or 0)+1
        if first<=long[pk].n then list[#list+1]={pk=pk,i=first,z=long[pk].n} end
    end
    return list
end
local function tell(c,step)
    if c.initiator then D.Step(H.run,c.peer,step,true);D.Wait(H.run,c.peer,step) end
end
local function startTx(c,ranges,ids,total)
    c.bulkAt=now()
    if ranges then
        total=(c.outMeter and c.outMeter.done or 0)
        for _,r in ipairs(ranges) do total=total+r.z-r.i+1 end
    end
    plan(c,'outMeter',total)
    c.tx={ranges=ranges,ids=ids,i=1,j=1,flight={}};tell(c,'streaming history batches')
end
local function nextID(tx)
    if tx.retry and #tx.retry>0 then return table.remove(tx.retry) end
    if tx.hold then local id=tx.hold;tx.hold=nil;return id end
    if tx.ids then local id=tx.ids[tx.i];tx.i=tx.i+1;return id end
    while tx.ranges[tx.j] do local r=tx.ranges[tx.j]
        if r.i<=r.z then local id=(A.Sync.streams[r.pk] or {})[r.i];r.i=r.i+1;assert(id,'Missing local history range');return id end
        tx.j=tx.j+1
    end
end
local Z=A.HistoryBatch
local function fill(c,tx)
    local rows,ids={},{}
    local size=0
    local modern=A.Versions.Events85(c.peer)
    local cap=modern and ((c.batchSeq or 0)==0 and 10 or 40) or Z.rows
    while #rows<cap do
        local id=nextID(tx);if not id then break end
        local e=A.Sync.store.entries[id];assert(e and not (A.Sync.store.damaged or {})[id],'Invalid local batch source')
        local bytes=modern and 0 or #A.Wire.EncodeRecords({e},slice,A.Versions.Compact(c.peer))
        if #rows>0 and size+bytes>Z.rawMax then tx.hold=id;break end
        size=size+bytes;rows[#rows+1]=e;ids[#ids+1]=id
    end
    if #ids==0 then return end
    local function split(a,keys)
        local token=(c.batchSeq or 0)+1
        if modern then
            local wire,len=A.Compact84.Batch85(a,slice)
            if wire then
                c.batchSeq=token;tx.ready[#tx.ready+1]={packet={b85=wire,len=len,token=token},ids=keys,token=token}
                if c.stats then c.stats.batches=(c.stats.batches or 0)+1;c.stats.packed=(c.stats.packed or 0)+#wire;c.stats.raw=(c.stats.raw or 0)+len end
                return
            elseif #a>1 then
                local l,lk,r,rk={},{},{},{};for i,e in ipairs(a) do if i<=math.floor(#a/2) then l[#l+1]=e;lk[#lk+1]=keys[i] else r[#r+1]=e;rk[#rk+1]=keys[i] end end
                split(l,lk);split(r,rk);return
            end
        end
        if A.Versions.Events84(c.peer) then
            local packed,len=A.Compact84.Batch(a,slice)
            if packed then
                c.batchSeq=token
                tx.ready[#tx.ready+1]={packet={b84=packed,len=len,token=token},ids=keys,token=token}
                if c.stats then local m=c.stats;m.raw=(m.raw or 0)+len;m.packed=(m.packed or 0)+#packed;m.batches=(m.batches or 0)+1 end
                return
            end
        end
        local raw=A.Wire.EncodeRecords(a,slice,A.Versions.Compact(c.peer))
        local z=#raw<=Z.rawMax and Z.Pack(raw,slice)
        if not z or #z>Z.packedMax then
            if #keys>1 then
                local l,lk,r,rk={},{},{},{}
                for i,e in ipairs(a) do if i<=math.floor(#a/2) then l[#l+1]=e;lk[#lk+1]=keys[i] else r[#r+1]=e;rk[#rk+1]=keys[i] end end
                split(l,lk);split(r,rk);return
            end
        end
        if c.stats then local m=c.stats;m.raw=(m.raw or 0)+#raw;m.packed=(m.packed or 0)+(z and #z<=Z.packedMax and #z or #raw);m.batches=(m.batches or 0)+1 end
        c.batchSeq=token
        local packet=(z and #z<=Z.packedMax) and {z=z,len=#raw,token=token} or {single=a[1],token=token}
        tx.ready[#tx.ready+1]={packet=packet,ids=keys,token=token}
    end
    split(rows,ids)
end
-- Compression is demand-driven and shares the normal cancellable transfer queue.
local function prepareSections(c,groups)
    local tx=c.tx;tx.preparing=true
    schedule(c,function()
        if c.tx~=tx then return end
        local ready,rest={},{}
        for _,group in ipairs(groups) do
            local chunks=A.HistorySections.Select(group.key,group.sec,group.ids,slice)
            if c.tx~=tx then return end
            if chunks then
                for _,p in ipairs(chunks) do
                    c.batchSeq=(c.batchSeq or 0)+1
                    ready[#ready+1]={packet={token=c.batchSeq,len=p.len,b85=p.b85},ids=p.ids,token=c.batchSeq}
                end
            else
                for _,id in ipairs(group.ids) do rest[#rest+1]=id end
            end
        end
        tx.ready=ready;tx.ids=rest;tx.archive=#ready>0;tx.eof=#rest==0;tx.preparing=nil
        H.nextTick=0
    end,tx)
end
-- While the receiver verifies two flights, prepare at most one more group
-- of rows in the existing sliced queue. Prepared bytes never count as a
-- receipt. A retry remains eligible even if it arrives during compression.
local function prefetch(c,tx)
    if #tx.ready>0 or tx.build then return end
    if tx.eof then return end
    tx.build=true
    schedule(c,function()
        if c.tx~=tx then return end
        fill(c,tx)
        tx.build=nil;tx.eof=#tx.ready==0 and not (tx.retry and #tx.retry>0)
        H.nextTick=0
    end,tx)
end
local function pump(c,t)
    local tx=c.tx;if not tx or tx.preparing then return end
    tx.ready=tx.ready or {}
    local active=0
    local function transmit(b)
        local tag='batch:'..b.token
        local wiretag='F:'..c.run..':'..c.peer..':'..(c.initiator and 'i' or 'r')..':'..tag
        if A.Sync.jobs[wiretag] then b.at=t;return end
        if c.outMeter then b.packet.pt=c.outMeter.total end
        send(c,'batch',b.packet,tag,3);b.at=t;b.queued=t
        local job=A.Sync.jobs[wiretag]
        if job then job.measureBatch=b;job.progressMeter=c.outMeter;if c.initiator then job.historyIDs=b.ids end end
    end
    for _,b in pairs(tx.flight) do active=active+1;if t-b.at>18 then
        local tag='F:'..c.run..':'..c.peer..':'..(c.initiator and 'i' or 'r')..':batch:'..b.token
        if not A.Sync.jobs[tag] then send(c,'batchStatus',{token=b.token,ids=not A.Versions.Compact(c.peer) and b.ids or nil},'status:'..b.token,2) end;b.at=t
    end end
    while active<2 do
        local b=table.remove(tx.ready,1);if not b then break end
        active=active+1;tx.flight[b.token]=b;transmit(b)
    end
    prefetch(c,tx)
    if active==0 and tx.eof and not tx.build then c.tx=nil
        if tx.secEnd then
            c.lastSecEnd=tx.secEnd;send(c,'end85',tx.secEnd,'sectionEnd:'..tx.secEnd.key,2)
        elseif tx.delta then
            c.lastDelta=tx.delta;send(c,'blockEnd',tx.delta,'end:'..tx.delta.num,2)
        elseif c.suffix then
            send(c,'streamEnd',{a=c.add,b=c.repair},'streamEnd',2);c.finishedStream=true
            if c.initiator then c.checkAt=nil end
        end
        return true
    end
end
local function byWriter(ids)
    local g=A.Sync.store.entries
    table.sort(ids,function(i,j) local a,b=g[i].body,g[j].body
        if a.pk~=b.pk then return a.pk<b.pk end
        if a.seq~=b.seq then return a.seq<b.seq end
        return i<j end)
    return ids
end
local function receivedBatch(c,o)
    if not num(o.token,10000000) or not c.initiator and not c.accept then return end
    c.batchDone=c.batchDone or {};c.batchRx=c.batchRx or {}
    local function receipt() send(c,'batchAck',{token=o.token,a=c.add,b=c.repair},'ack:'..o.token,1) end
    if c.batchDone[o.token] then receipt();return end
    if c.batchRx[o.token] then return end
    local verified=setmetatable({},{__mode="k"})
    local rows=o.b85 and A.Compact84.Unbatch85(o.b85,o.len,slice,verified) or o.b84 and A.Compact84.Unbatch(o.b84,o.len,slice) or (o.single and {o.single} or A.Wire.DecodeRecords(Z.Unpack(o.z,o.len,slice),slice))
    T.Mark(c,'unpacked')
    if c.trace then c.trace.batchRows=#rows end
    local ids,seen={},{}
    for _,e in ipairs(rows) do
        if type(e)~='table' or not hex(e.id,64) or type(e.body)~='table' or not hex(e.body.pk,64) or not num(e.body.seq,10000000) or seen[e.id] then fail(c,'rows');return end
        local range=c.receiveRange and c.receiveRange[e.body.pk]
        if c.suffix and not (range and e.body.seq>=range[1] and e.body.seq<=range[2]) then fail(c,'rows');return end
        local d=c.delta8;local q=d and d.request
        if c.initiator and c.secWait and not c.got[e.id] then
            local key=A.HistorySections.Key(e)
            if not c.secWait.keys[key] then fail(c,'rows');return end
            c.want[e.id]=true
        end
        if c.initiator and q and (q.all or q.keys[e.id:sub(1,2)]) then c.want[e.id]=true end
        if c.initiator and not c.suffix and not c.want[e.id] and not c.got[e.id] then fail(c,'rows');return end
        seen[e.id]=true;ids[#ids+1]=e.id
        if c.initiator and c.suffix then c.want[e.id]=true end
    end
    if #A.Sync.verifyQueue+#ids>240 then return end
    tailProgress(c)
    c.bulkAt=now()
    if c.secWait then c.secWait.at=c.bulkAt;H.nextTick=0 end
    c.batchRx[o.token]=ids
    for _,e in ipairs(rows) do take(c,{e=e,batch=true},verified[e]) end
end
local function receipts(c)
    local acked={}
    for token,ids in pairs(c.batchRx or {}) do
        local done=true;for _,id in ipairs(ids) do if not c.got[id] then done=false;break end end
        if done then
            c.batchRx[token]=nil;c.batchDone[token]=true
            if A.Versions.Events85(c.peer) then acked[#acked+1]=token else send(c,'batchAck',{token=token,a=c.add,b=c.repair},'ack:'..token,1) end
        end
    end
    if #acked>0 then
        local q=c.acks or {};c.acks=q;for _,token in ipairs(acked) do q[#q+1]=token end
        c.ackAt=c.ackAt or now()+.25
    end
    -- Release a flight as soon as every original in it has been stored.
    if c.acks and (c.secWait or #c.acks>=2 or now()>=c.ackAt) then
        send(c,'stored85',{tokens=c.acks,a=c.add,b=c.repair},'acks:'..c.acks[1],1);c.acks=nil;c.ackAt=nil
    end
end
local function receivePlan(c,short,long)
    c.receiveRange={};local n=c.gotCount or 0
    for _,r in ipairs(span(c,short,long)) do c.receiveRange[r.pk]={r.i,r.z};n=n+r.z-r.i+1 end
    plan(c,'inMeter',n)
    c.suffix='receive';tell(c,'receiving missing history suffix')
end
local function fallback(c,why,otherN)
    pauseMeters(c)
    if c.initiator and H.run then local v=P.View();local x=D.Peer(H.run,c.peer)
        x.compareWhy=(why or 'snapshot changed')..' (local '..tostring(v and v.n or '?')..', peer '..tostring(otherN or '?')..')'
        D.Step(H.run,c.peer,'detailed comparison: '..x.compareWhy,true) end
    c.noTail=true;c.delta8=nil;c.suffix=nil;c.tx=nil;c.receiveRange=nil;c.finishedStream=nil;c.suffixCheck=nil
    if c.initiator then
        c.remote=nil;c.pulled=nil;c.openAt=now();local v=P.View();local req={empty=v and v.n==0 and healthy(v) or nil,plain85=v and next(v.bad)~=nil or nil}
        if A.Versions.Blocks(c.peer) and v and v.root and not v.invalidKey then
            req.keys=table.concat(sorted(v.cache.blocks));req.base=v.root
        end
        c.detailReq=req;send(c,'details',req,'details')
    else c.why8=why;summary(c) end
end
local function onFast(c,o,k)
    local s=A.Sync;local v=P.View()
    if k=='sections85' and c.initiator and A.Versions.Events85(c.peer) then
        if not hex(o.root,64) or type(o.index)~='table' or not num(o.n,10000000) then return true end
        if c.section and c.remote and c.remote.root==o.root then return true end
        local count=0;for key,val in pairs(o.index)do
            if type(key)~='string' or #key>90 or not key:match('^[rw][%da-f:]+$') or type(val)~='table' or not hex(val[1],64) or not num(val[2],10000000) then return true end
            count=count+val[2]
        end
        if count~=o.n then return true end
        resetPass(c);c.hasAnswer=true;c.remote={root=o.root,modern=true}
        c.section={index=o.index,window=o.win85==SECTION_WINDOW and SECTION_WINDOW or 1};c.progress=now()
        H.nextTick=0
        H.run.usefulAt=now();D.Step(H.run,c.peer,'comparing raid and non-raid sections');return true
    elseif k=='getSec85' and not c.initiator and A.Versions.Events85(c.peer) then
        -- A retry must not replace the receiver's plan while a batch from
        -- that very plan is still in flight, even if the source changed.
        if c.tx then return true end
        local key=o.key
        if type(key)~='string' or not hex(o.root,64) or not num(o.request,10000000) then return true end
        local requests={o}
        if o.more~=nil then
            if type(o.more)~='table' or #o.more<1 or #o.more>=SECTION_WINDOW then return true end
            for _,other in ipairs(o.more) do requests[#requests+1]=other end
        end
        if c.lastSecEnd and c.lastSecEnd.root==o.root and c.lastSecEnd.key==key and c.lastSecEnd.request==o.request then
            send(c,'end85',c.lastSecEnd,'sectionEnd:'..key);return true end
        -- The global root can still be rebuilding after an unrelated write.
        -- An audit or rebind replaces the view and invalidates previous offers.
        local offer,p=c.offeredSections,P.p
        local offered=offer and offer.view==p and offer.root==o.root and offer.index
        if not p or p.g~=s.store or p.audit or p.invalidKey or next(p.bad) or next(p.unknown) then
            c.noTail=true;summary(c);return true
        end
        -- Validate the complete window before queuing any of it. One
        -- changed section invalidates the plan, never the final root check.
        local groups,extra,keys,total,size={},{},{},0,0
        for _,q in ipairs(requests) do
            if type(q)~='table' or type(q.key)~='string' or keys[q.key] or not hex(q.hash,64)
                or type(q.have)~='table' or #q.have>100000 then return true end
            keys[q.key]=true
            local sec=A.HistorySections.groups and A.HistorySections.groups[q.key]
            local proof=offered and offered[q.key]
            if not sec or sec.hash~=q.hash or ((#requests>1 or p.root~=o.root) and not (proof and proof[1]==q.hash)) then
                c.noTail=true;summary(c);return true
            end
            size=size+math.max(#sec.list,#q.have)
            if #requests>1 and size>SECTION_ROWS then return true end
            local have,miss={},{}
            for _,id in ipairs(q.have)do
                if not hex(id,64) or have[id] then return true end
                have[id]=true;if not sec.ids[id] then extra[#extra+1]=id end
            end
            for _,id in ipairs(sec.list)do if not have[id] then miss[#miss+1]=id end end
            groups[#groups+1]={key=q.key,sec=sec,ids=byWriter(miss)}
            total=total+#miss
        end
        startTx(c,nil,{},total)
        prepareSections(c,groups)
        c.tx.secEnd={key=key,request=o.request,root=o.root,extra=extra,count=#requests>1 and #requests or nil};return true
    elseif k=='end85' and c.initiator and c.secWait then
        local q=c.secWait
        if o.root==q.root and o.key==q.key and o.request==q.request and (o.count or 1)==(q.count or 1) and type(o.extra)=='table' then
            for _,id in ipairs(o.extra)do if q.haveSet[id] and s.store.entries[id] and not c.pullOnly then c.give[id]=true end end
            c.secWait=nil;c.progress=now();H.run.usefulAt=now();c.bulkAt=now();H.nextTick=0
        end
        return true
    end
    if k=='progressPlan' then
        if not c.initiator and c.accept and not c.suffix then plan(c,'inMeter',o.pt) end
        return true
    end
    if k=='batch' then
        if o.b85 and not A.Versions.Events85(c.peer) then return true end
        if not c.initiator and c.accept then plan(c,'inMeter',o.pt) end
        touch(c.inMeter)
        if not num(o.token,10000000) then return true end
        c.decoding=c.decoding or {}
        if not c.decoding[o.token] and #F.tasks<128 then
            c.decoding[o.token]=true;schedule(c,function() receivedBatch(c,o);c.decoding[o.token]=nil end)
        end
        return true
    end
    if k=='batchStatus' and o.ids==nil and A.Versions.Compact(c.peer) then
        if not num(o.token,10000000) or not (c.initiator or c.accept) then return true end
        if c.batchDone and c.batchDone[o.token] then send(c,'batchAck',{token=o.token,a=c.add,b=c.repair},'ack:'..o.token,1)
        elseif not (c.batchRx and c.batchRx[o.token]) and not (c.decoding and c.decoding[o.token]) then
            send(c,'batchUnknown',{token=o.token},'unknown:'..o.token,1)
        end
        return true
    end
    if k=='batchUnknown' and A.Versions.Compact(c.peer) then
        local b=c.tx and c.tx.flight[o.token];if b then send(c,'batchStatus',{token=b.token,ids=b.ids},'ids:'..b.token,2) end
        return true
    end
    if k=='batchStatus' then
        if not num(o.token,10000000) or type(o.ids)~='table' or #o.ids<1 or #o.ids>(A.Versions.Events85(c.peer) and 40 or Z.rows) or not (c.initiator or c.accept) then return true end
        local missing,slots={},{}
        for i,id in ipairs(o.ids) do
            if not hex(id,64) then return true end
            if not c.got[id] and A.Sync.store.entries[id] and not (A.Sync.store.damaged or {})[id] then
                stored(c,id);c.want[id]=nil
            end
            if not c.got[id] then missing[#missing+1]=id;slots[#slots+1]=i end
        end
        if #missing==0 then send(c,'batchAck',{token=o.token,a=c.add,b=c.repair},'ack:'..o.token,1)
        elseif not (c.batchRx and c.batchRx[o.token]) and not (c.decoding and c.decoding[o.token]) then send(c,'batchRetry',A.Versions.Compact(c.peer) and {token=o.token,slots=slots} or {token=o.token,ids=missing},'retry:'..o.token,2) end
        return true
    end
    if k=='batchRetry' then
        if not num(o.token,10000000) then return true end
        local tx=c.tx;local b=tx and tx.flight[o.token]
        if b and o.slots and A.Versions.Compact(c.peer) then
            if type(o.slots)~='table' or #o.slots<1 or #o.slots>#b.ids then return true end
            o.ids={};for i,n in ipairs(o.slots) do if not num(n,#b.ids) or n<1 then return true end;o.ids[i]=b.ids[n] end
        end
        if not b or type(o.ids)~='table' or #o.ids<1 or #o.ids>#b.ids then return true end
        if c.stats then c.stats.retries=(c.stats.retries or 0)+#o.ids end
        local allowed,asked={},{};for _,id in ipairs(b.ids) do allowed[id]=true end
        for _,id in ipairs(o.ids) do if not allowed[id] or asked[id] then return true end;asked[id]=true end
        confirmed(c,b.ids,asked);tx.flight[o.token]=nil;tx.eof=nil
        for _,id in ipairs(b.ids) do if not asked[id] and c.give then c.give[id]=nil end end
        for _,id in ipairs(o.ids) do tx.retry=tx.retry or {};tx.retry[#tx.retry+1]=id end;return true
    end
    if k=='stored85' and A.Versions.Events85(c.peer) then
        if type(o.tokens)=='table' and #o.tokens<=40 then
            for _,token in ipairs(o.tokens) do onFast(c,{token=token,a=o.a,b=o.b},'batchAck') end
        end
        return true
    end
    if k=='batchAck' then
        if not num(o.token,10000000) then return true end
        local tx=c.tx;local b=tx and tx.flight[o.token]
        if b then
            if c.stats and b.flushed then c.stats.ackMs=(c.stats.ackMs or 0)+math.floor((now()-b.flushed)*1000+.5) end
            if c.trace then c.trace.lastAck=b.token end
            confirmed(c,b.ids);tx.flight[o.token]=nil;c.at=now();c.progress=now();c.bulkAt=now()
            H.nextTick=0
            for _,id in ipairs(b.ids) do if c.give then c.give[id]=nil end end
            if c.initiator then
                local r=H.run;r.usefulAt=now();D.Reply(r,c.peer,'batch acknowledged')
                if num(o.a,10000000) and num(o.b,10000000) then c.hisAdd=math.max(c.hisAdd,o.a);c.hisRepair=math.max(c.hisRepair,o.b);D.Peer(r,c.peer).peerPut=c.hisAdd+c.hisRepair end
            end
        end
        return true
    end
    if k=='heads' and c.initiator then
        if c.noTail then send(c,'details',c.detailReq or {},'details');return true end
        if c.suffix then return true end
        D.Reply(H.run,c.peer,'writer heads');H.run.usefulAt=now()
        if not healthy(v) and not c.waitedHeads and (not v or pending(s) or s.dirty and next(s.touched or {})) then
            c.waitedHeads=true;c.deferHeads={o=o,at=now()+1.2};return true
        end
        if not hex(o.root,64) or not safeHeads(o.h,o.n) or not healthy(v) or not safeHeads(s.head,v.n) then
            local why=not v and 'local index not ready' or s.store.damaged and 'local damaged records'
                or s.store.openReceipts and 'gap in local writer sequence' or s.store.needsProjection and 'local projection pending'
                or not healthy(v) and 'pending local writes or verification'
                or not safeHeads(s.head,v.n) and 'gap in local writer sequence' or 'invalid peer writer heads'
            fallback(c,why,o.n);return true
        end
        if A.Versions.Events85(c.peer) and (o.n==0 or v.n==0) then fallback(c,'first copy by section',o.n);return true end
        if covers(o.h) and o.n<v.n then
            if c.pullOnly then c.remote={root=o.root};c.checkedLocal=v.root;c.checkRoot=o.root;c.suffix='subset';send(c,'check',{root=o.root},'check')
            else
                c.suffix='send';c.pulled=true;c.tailFrom=o.root;c.tailTo=v.root
                c.tailHello={base=o.root,goal=v.root,h=A.Model.Copy(s.head),n=v.n};c.tailRanges=span(c,o.h,s.head)
                send(c,'offerTail',c.tailHello,'offerTail')
            end
        elseif longer(o.h) and v.n<o.n then
            receivePlan(c,s.head,o.h);c.tailTo=o.root
            c.tailDelay=12;c.tailRetryAt=now()+c.tailDelay;c.tailProgress=nil;c.tailRetries=nil
            c.tailHello={base=v.root,goal=o.root,h=A.Model.Copy(s.head),n=v.n};send(c,'askTail',c.tailHello,'askTail')
        else fallback(c,'different writer histories',o.n) end
        return true
    end
    if (k=='askTail' or k=='offerTail') and not c.initiator then
        if c.noTail then summary(c);return true end
        if not safeHeads(o.h,o.n) or not healthy(v) or not safeHeads(s.head,v.n) then
            if not c.suffix then fallback(c) end;return true
        end
        if k=='askTail' then
            if c.suffix=='send' then if c.finishedStream then send(c,'streamEnd',{},'streamEnd',2) end;return true end
            if v.root~=o.goal or not covers(o.h) or o.n>=v.n then fallback(c);return true end
            c.suffix='send';startTx(c,span(c,o.h,s.head))
        else
            if not c.accept then return true end
            if c.suffix=='receive' and c.tailTo==o.goal then send(c,'acceptTail',{base=o.base,goal=o.goal},'acceptTail',1);return true end
            if not hex(o.goal,64) or o.base~=v.root or not longer(o.h) or o.n<=v.n then fallback(c);return true end
            receivePlan(c,s.head,o.h);c.tailTo=o.goal;send(c,'acceptTail',{base=v.root,goal=o.goal},'acceptTail',1)
        end
        return true
    end
    if k=='acceptTail' and c.initiator and c.suffix=='send' and o.base==c.tailFrom and o.goal==c.tailTo then
        if not c.tailAccepted then c.tailAccepted=true;startTx(c,c.tailRanges) end;return true
    end
    if k=='details' and not c.initiator then
        c.noSections=o.plain85==true;c.askedEmpty=o.empty==true;c.blockMask=nil;c.maskRoot=nil
        if A.Versions.Blocks(c.peer) and type(o.keys)=='string' and #o.keys<=512 and #o.keys%2==0 and hex(o.base,64) then
            local mask={};for i=1,#o.keys,2 do local key=o.keys:sub(i,i+1);if not hex(key,2) then return true end;mask[key]=true end
            c.blockMask=mask;c.maskRoot=o.base
        end
        fallback(c,'detailed comparison requested');return true
    end
    if k=='streamEnd' and c.suffix=='receive' then cancelTailRetry(c);c.finishedStream=true;return true end
end

local function tickTail(c,r,t)
    if c.suffix=='send' then
        if not c.tailAccepted then
            if t-(c.tailSent or t-6)>=6 then c.tailSent=t;send(c,'offerTail',c.tailHello,'offerTail') end
            return
        end
        if not r.push then return end
        if c.tx then pump(c,t) end
        if not c.finishedStream then return end
    elseif c.suffix=='receive' and not c.finishedStream then
        if c.tailRequest then
            if A.Sync.jobs[c.tailRequest.tag]==c.tailRequest then return end
            c.tailRequest=nil;c.tailRetryAt=t+c.tailDelay
        end
        if t>=c.tailRetryAt then
            c.tailRetries=(c.tailRetries or 0)+1
            c.tailDelay=math.min(c.tailDelay*2,48);c.tailRetryAt=t+c.tailDelay
            if r.debug then D.Step(r,c.peer,('askTail retry %d; next after %d s idle from submission'):format(c.tailRetries,c.tailDelay)) end
            send(c,'askTail',c.tailHello,'askTail')
        end
        return
    end
    local v=P.View();if not v then return end
    if c.suffix~='subset' then
        if v.root~=c.tailTo then fallback(c);return end
        if not rebuild(c) then if not pending(A.Sync) then fail(c,'rebuild') end;return end
        c.checkedLocal=v.root;c.checkRoot=v.root;c.pulled=true
    end
    if not c.checkAt or t-c.checkAt>5 then c.checkAt=t;send(c,'check',{root=c.checkRoot},'check') end
end
local function processWatch(c,t)
    announce(c,t)
    receipts(c);if c.tx then pump(c,t) end
    if c.reply then summary(c) end
    if c.check then
        local v=view(c)
        if v then
            if c.check~=v.root then c.check=nil;if c.suffix then fallback(c) else summary(c) end
            elseif (not c.accept and A.Versions.Blocks(c.peer) and not v.invalidKey and not next(v.bad) and not pending(A.Sync)) or rebuild(c) then
                -- A pull-only requester may complete our missing links locally.
                -- We attest only our unchanged verified set; never claim it was repaired.
                if c.accept then A.LocalHistory.Reconciled() end
                send(c,'done',{root=v.root,a=c.add,b=c.repair},'done:'..v.root);c.check=nil
            elseif not pending(A.Sync) then fail(c);c.check=nil end
        end
    end
    if (c.reply or c.check) and t-(c.beat or 0)>8 then c.beat=t;send(c,'busy',nil,'busy') end
end
-- Only a chunk explicitly scoped to this peer, attempt and direction
-- can keep a handshake alive. Older peers still make progress on decoded packets.
function F.Part(peer,run,side,own)
    if not run then return end
    local c=F.watch[peer]
    if c and c.run==run and side~='r' then c.at=now();T.Timer(c,own and 'own TX fragment' or 'peer RX fragment');touch(c.inMeter) end
    local r=H.run;local target=r and r.selected[peer]
    if target and target.run==run and side~='i' and not target.retired and (r.mode~='full' or r.active==peer) then
        if not own then tailProgress(target) end
        target.at=now();T.Timer(target,own and 'own TX fragment' or 'peer RX fragment');r.usefulAt=now();touch(target.inMeter)
    end
end
function F.Tick(t)
    for p,c in pairs(F.watch) do
        if t-c.at>180 or not A.Versions.Allows(p) then A.Sync.CloseHistoryReply(c);F.watch[p]=nil
        elseif not c.failed then processWatch(c,t) end
    end

end
-- A short scoped whisper is enough for the equal case. Never transfer an
-- original or report success on a discovery message, a timeout or a version guess.
function F.Raw(m,p,ch)
    if ch~='WHISPER' then return true end
    if not A.Versions.Fingerprint(p) then
        if D.Enabled() then D.Handshake('local',p,m:match('^HF2[?!]|(%d+%-%d+%-%d+)'),'incompatible') end
        return true
    end
    local base=m:match('^(HF2%?.+)|1$');local run,mode,root=(base or m):match('^HF2%?|(%d+%-%d+%-%d+)|([FL])|([%da-f%-]+)$')
    if run and #run<=40 and (root=='-' or hex(root,64)) then
        if base then D.Handshake('serve',p,run,'seen') end
        local c=F.watch[p]
        if c and c.run~=run then
            local ns,seq=run:match('^(%d+%-%d+)%-(%d+)$');local last,n=c.run:match('^(%d+%-%d+)%-(%d+)$')
            if ns==last and tonumber(seq)<tonumber(n) then if base then D.Handshake('serve',p,run,'stale') end;return true end
        end
        if not c or c.run~=run then
            if c then A.Sync.CloseHistoryReply(c) end
            c={run=run,peer=p,fast=true,add=0,repair=0,got={},want={}};F.watch[p]=c
        end
        if not c.fast then return true end
        c.accept=mode=='F';T.Attach(c);T.Timer(c,'fingerprint request')
        if c.offered and c.offered~=root and c.suffix then
            pauseMeters(c)
            c.suffix=nil;c.finishedStream=nil;c.tx=nil;c.receiveRange=nil;c.noTail=true
        end
        c.debugPeer=c.debugPeer or (base~=nil);if c.debugPeer then c.fpCPU=c.fpCPU or (P.p and P.p.workUs or 0);c.stats=c.stats or {begin=now()};c.stats.requests=(c.stats.requests or 0)+1 end
        if A.Versions.Scoped(p) and (not c.noted or c.offered~=root) then
            c.noted=true;send(c,'received',{},'received')
        end
        if c.fpJob and A.Sync.jobs[c.fpJob.tag]==c.fpJob and c.offered==root and c.fpEpoch==F.epoch then c.at=now();return true end
        c.fpEpoch=F.epoch
        if not P.View() and A.Versions.Sequential(p) and (not c.notReadyAt or now()-c.notReadyAt>5) then
            c.notReadyAt=now();send(c,'busy',{},'busy',1)
        end
        c.at=now();c.offered=root
        if not P.View() then c.reply=true else summary(c) end
        return true
    end
    run,root=m:match('^HF2!|(%d+%-%d+%-%d+)|([%da-f]+)$')
    local r=H.run;local c=r and r.selected[p];if c and (c.run~=run or (r.mode=='full' and r.active~=p)) then c=nil end
    if c and c.fast and not c.reported and not c.failed and hex(root,64) then
        local v=P.View()
        if c.probed==root and c.probedEpoch==F.epoch and healthy(v) and v.root==root then
            matchedProgress(r,c)
            c.same=F.epoch;c.pulled=true;c.at=now()
            D.Reply(r,p,'fingerprint');D.Step(r,p,'matching history fingerprints confirmed',true)
        end
    end
    return true
end
function F.Handle(o,p,assemblyStart)
    if type(o.run)~='string' or #o.run>40 or not o.run:match('^%d+%-%d+%-%d+$') then return end
    local r=H.run;local c
    if o.side=='i' then
        c=F.watch[p]
    elseif o.side=='r' and r and (r.mode=='full' or r.fpLogin) and (r.mode~='full' or r.active==p) then c=r.selected[p] end
    if not c or c.run~=o.run or c.retired or c.reported or (c.failed and o.k~='bye') then
        if D.Enabled() and o.side=='r' and (o.k=='heads' or o.k=='equal' or o.k=='summary') then D.Handshake('local',p,o.run,'inactive') end
        return
    end
    c.at=now();T.Timer(c,'peer RX message')
    local k=o.k
    if c.initiator and (k=='equal' or k=='heads' or k=='summary') then c.hasAnswer=true end
    if k=='received' and c.initiator then
        c.transportAck=c.transportAck or now();D.Step(r,p,'fingerprint request received by peer');D.Wait(r,p,'peer fingerprint reply')
        return
    end
    if c.initiator and r.debug then
        local x=D.Peer(r,p)
        if k=='heads' or k=='equal' or k=='summary' then x.answerAt=x.answerAt or now();D.Handshake('local',p,o.run,'accepted') end
        if type(o.perf)=='table' then
            x.remoteStats=x.remoteStats or {}
            for _,key in ipairs(D.fields) do if num(o.perf[key],1e13) then x.remoteStats[key]=o.perf[key] end end
        end
        if k=='batch' then x.firstBatch=x.firstBatch or now();x.lastBatch=now() end
    end
    if k=='batch' and c.stats and assemblyStart then
        local m=c.stats;m.assemblyMs=(m.assemblyMs or 0)+math.floor((now()-assemblyStart)*1000+.5)
    end
    if onFast(c,o,k) then return end
    if not c.initiator then
        if k=='pages8' and A.Versions.Blocks(p) and type(o.q)=='table' and #o.q>0 and #o.q<=12 then
            local v=view(c);if not v or o.root~=v.root then summary(c);return end
            local pages={};for _,q in ipairs(o.q) do
                if type(q)~='table' or not hex(q[1],2) or not num(q[2],10000000) or q[2]<1 then return end
                local ids=P.List(v,q[1]);local rows={}
                for i=q[2],math.min(q[2]+15,#ids) do local id=ids[i];rows[#rows+1]=id..v.status[id] end
                pages[#pages+1]={q[1],q[2],rows,q[2]+#rows>#ids}
            end
            send(c,'rows8',{root=o.root,pages=pages},'rows8:'..o.q[1][1]..':'..o.q[1][2])
        elseif k=='blockGet' and A.Versions.Blocks(p) and num(o.num,10000000) and hex(o.root,64)
            and type(o.blocks)=='string' and #o.blocks<=512 and #o.blocks%2==0 and type(o.ids)=='table' and #o.ids<=48 then
            if c.lastDelta and c.lastDelta.num==o.num and c.lastDelta.root==o.root then send(c,'blockEnd',c.lastDelta,'end:'..o.num);return end
            if c.tx or c.suffix then return end
            local v=view(c);if not v or v.root~=o.root then summary(c);return end
            local seen,list={},{}
            local function add(id) if v.status[id]=='+' and not seen[id] then seen[id]=true;list[#list+1]=id end end
            -- Only a pinned fingerprint can authorize the block contents.
            if o.all==true then for id in pairs(v.status) do add(id) end
            else
                for i=1,#o.blocks,2 do local key=o.blocks:sub(i,i+1);if not hex(key,2) then return end
                    for _,id in ipairs(P.List(v,key)) do add(id) end end
                for _,id in ipairs(o.ids) do if not hex(id,64) then return end;add(id) end
            end
            startTx(c,nil,byWriter(list),o.pt);c.tx.delta={root=o.root,num=o.num}
        elseif k=='deltaTotal' and num(o.pt,20000000) and A.Versions.Blocks(p) then
            local m=plan(c,'outMeter',o.pt)
            if m and c.beforePlan then for id in pairs(c.beforePlan) do confirmed(c,{id}) end;c.beforePlan=nil end
        elseif k=='bye' then A.Sync.CloseHistoryReply(c);F.watch[p]=nil
        elseif k=='page' and hex(o.block,c.fast and 2 or 1) and num(o.pos,10000000) and o.pos>=1 then
            local v=view(c);if not v or o.root~=v.root then summary(c);return end
            local list=P.List(v,o.block);local rows={}
            for i=o.pos,math.min(o.pos+31,#list) do local id=list[i];rows[#rows+1]={id,v.status[id]} end
            send(c,'rows',{root=v.root,block=o.block,pos=o.pos,rows=rows,last=o.pos+#rows>#list})
        elseif k=='get' and type(o.ids)=='table' and #o.ids<=40 and not c.suffix then
            local ids={};for _,id in ipairs(o.ids) do if hex(id,64) and A.Sync.store.entries[id] and not (A.Sync.store.damaged or {})[id] then ids[#ids+1]=id end end
            if #ids>0 and not c.tx then startTx(c,nil,ids,o.pt) end
        elseif k=='data' then take(c,o)
        elseif k=='check' and hex(o.root,64) then c.check=o.root;processWatch(c,now())
        elseif k=='ping' then ack(c) end
    else
        local z=D.Peer(r,p)
        if k=='summary' or k=='rows' or k=='data' or k=='busy' or k=='ack' or k=='done' or k=='fail' then D.Reply(r,p,k) end
        if num(o.rc,10000000) then z.peerIn=math.max(z.peerIn or 0,o.rc) end
        if num(o.wc,10000000) then z.peerPut=math.max(z.peerPut or 0,o.wc) end
        if peerState[o.ds] then z.remoteState=peerState[o.ds] end
        if k=='busy' and r.mode=='full' then
            local progress=math.max(c.progress or 0,c.bulkAt or 0)
            if not c.busySince or c.busyProgress~=progress then
                c.busySince=now();c.busyProgress=progress;c.deferBusy=nil
            elseif now()-c.busySince>=4 then
                c.deferBusy=true
            end
        elseif k=='fail' then c.failed=true;c.failure=D.Error(o.why,o.bad,true)
        elseif (k=='ack' or k=='done' or k=='equal' and c.fast and o.fmt==2) and num(o.a,10000000) and num(o.b,10000000) then
            z.peerPut=math.max(z.peerPut or 0,o.a+o.b)
            if o.a+o.b>c.hisAdd+c.hisRepair then c.changedRemote=true;c.progress=now();r.usefulAt=now();D.Step(r,p,'peer confirmed write',true) end
            c.hisAdd=math.max(c.hisAdd,o.a);c.hisRepair=math.max(c.hisRepair,o.b)
            local v=view(c)
            if k=='equal' and c.fast and healthy(v) and o.root==v.root and c.probed==v.root and c.probedEpoch==F.epoch then
                matchedProgress(r,c)
                c.same=F.epoch;c.pulled=true;D.Reply(r,p,'fingerprint');D.Step(r,p,'matching history fingerprints confirmed',true)
            end
            if k=='done' and o.root==c.checkRoot and v and (c.pullOnly and c.checkedLocal==v.root or v.root==o.root)
                and (c.fast and healthy(v)) then
                matchedProgress(r,c)
                c.same=F.epoch;c.peerRoot=o.root;D.Step(r,p,c.pullOnly and v.root~=o.root and 'all partner records accounted for' or 'matching databases confirmed',true)
            end
        elseif k=='summary' then
            c.noTail=true
            if not hex(o.root,64) or type(o.h)~='table' or c.fast and o.fmt~=2 then return end
            for key,v in pairs(o.h) do if not hex(key,c.fast and 2 or 1) or not hex(v,64) then return end end
            if o.absent8~=nil then
                if c.remote and c.remote.root==o.root and c.delta8 then return end
                local v=P.View()
                if not A.Versions.Blocks(c.peer) or type(o.absent8)~='string' or #o.absent8>3072 or not hex(o.base8,64) or type(o.counts)~='table' then return end
                if not v or o.base8~=v.root then
                    c.detailReq={};send(c,'details',{},'plain-details');return
                end
                for text in o.absent8:gmatch('[^,]+') do
                    local key,n=text:match('^(%x%x)(%d+)$');n=tonumber(n)
                    if not key or not hex(key,2) or not num(n,10000000) or o.h[key] or v.cache.blocks[key] then return end
                    o.h[key]=true;o.counts[key]=n
                end
            end
            if not c.remote or c.remote.root~=o.root or c.remote.whole~=(o.whole8==true) then
                D.Step(r,p,'history summary received',true);D.Wait(r,p,'local audit and comparison');resetPass(c);c.remote={root=o.root,h=o.h,modern=o.blocks8 and A.Versions.Blocks(p) and num(o.n,10000000),whole=o.whole8==true,n=o.n,counts=o.counts,base=o.base8}
                if c.remote.modern and not z.compareWhy then z.compareWhy=('source: %s (local %s, peer %d)'):format(tostring(o.why):sub(1,48),tostring(P.p and P.p.n or '?'),o.n) end
                c.progress=now();r.usefulAt=now()
            end
        elseif k=='rows8' and c.delta8 and c.remote and c.remote.root==o.root and type(o.pages)=='table' and #o.pages<=12 then
            local d=c.delta8
            for _,pg in ipairs(o.pages) do
                if type(pg)~='table' or not hex(pg[1],2) or type(pg[3])~='table' or #pg[3]>16 or type(pg[4])~='boolean' then return end
                local q=d.pages[pg[1]]
                if q and q.pos==pg[2] and q.sent then
                    if #pg[3]==0 and not pg[4] then fail(c,'rows');return end
                    for _,val in ipairs(pg[3]) do
                        if type(val)~='string' or #val~=65 or not hex(val:sub(1,64),64) or val:sub(1,2)~=pg[1] then fail(c,'rows');return end
                        local id,flag=val:sub(1,64),val:sub(65);if flag~='+' and flag~='-' then fail(c,'rows');return end
                        q.seen[id]=flag
                        if flag=='+' and P.p.status[id]~='+' and not c.got[id] then c.want[id]=true end
                    end
                    if c.stats then c.stats.pages=(c.stats.pages or 0)+1 end
                    if pg[4] then
                        for _,id in ipairs(P.List(P.p,pg[1])) do if P.p.status[id]=='+' and q.seen[id]~='+' and not c.got[id] then c.give[id]=true end end
                        d.pages[pg[1]]=nil
                    else q.pos=q.pos+#pg[3];q.sent=nil end
                    c.progress=now();r.usefulAt=now()
                end
            end
        elseif k=='blockEnd' and c.delta8 and c.delta8.request and c.remote.root==o.root and c.delta8.request.num==o.num then
            c.delta8.request=nil;c.progress=now();r.usefulAt=now()
        elseif k=='rows' and c.pages and c.remote and c.remote.root==o.root and type(o.rows)=='table' and #o.rows<=32 then
            local q=c.pages[1];if not q or q.k~=o.block or q.pos~=o.pos then return end
            for _,row in ipairs(o.rows) do
                if type(row)~='table' or not hex(row[1],64) or row[1]:sub(1,c.fast and 2 or 1)~=q.k or (row[2]~='+' and row[2]~='-') then fail(c,'rows');return end
                q.ids[row[1]]=row[2]
            end
            if c.stats then c.stats.pages=(c.stats.pages or 0)+1 end
            if o.last then c.remoteRows[q.k]=q.ids;table.remove(c.pages,1) else q.pos=q.pos+#o.rows end
            c.pageAt=nil;c.progress=now();r.usefulAt=now()
        elseif k=='data' then take(c,o)
        end
    end
end
-- Only dig into shared, differing buckets. Ask for absent buckets together;
-- overlap comparisons and content transfer on the same immutable peer snapshot.
local function examine8(c,v,t)
    local rem=c.remote;local d=c.delta8
    if not d then
        if rem.base and rem.base~=v.root then c.remote=nil;c.detailReq={};send(c,'details',{},'plain-details');return end
        d={pages={},whole={},wholeN=0};c.delta8=d;c.planned=nil
        if rem.whole and (v.n~=0 or not healthy(v)) then
            send(c,'details',{empty=false},'details-again');c.remote=nil;c.delta8=nil;return
        elseif rem.whole then d.all=true;d.wholeN=rem.n
        else
            if type(rem.counts)~='table' then fail(c,'rows');return end
            for k,root in pairs(rem.h) do
                if v.cache.blocks[k]~=root then
                    if c.stats then c.stats.blockDiff=(c.stats.blockDiff or 0)+1 end
                    if not v.cache.blocks[k] then
                        if not num(rem.counts[k],10000000) then fail(c,'rows');return end
                        d.whole[k]=true;d.wholeN=d.wholeN+rem.counts[k]
                    else d.pages[k]={pos=1,seen={}} end
                end
            end
            for k in pairs(v.cache.blocks) do if not rem.h[k] then
                for _,id in ipairs(P.List(v,k)) do if v.status[id]=='+' then c.give[id]=true end end
            end end
        end
        d.base=c.gotCount or 0
    end
    if next(d.pages) then
        local qs={};local outstanding=0
        for _,q in pairs(d.pages) do if q.sent and t-q.sent<20 then outstanding=outstanding+1 end end
        if outstanding<12 then
            for _,k in ipairs(sorted(d.pages)) do local q=d.pages[k]
                if not q.sent or t-q.sent>=20 then qs[#qs+1]={k,q.pos};q.sent=t;if #qs>=12-outstanding then break end end end
            if #qs>0 then send(c,'pages8',{root=rem.root,q=qs},'p8:'..qs[1][1]..':'..qs[1][2]) end
        end
    elseif not d.total then
        local total=d.base+d.wholeN
        for _ in pairs(d.sharedIDs or {}) do total=total+1 end
        for id in pairs(c.want) do if not (d.sharedIDs or {})[id] and not (d.request and (d.request.all or d.request.keys[id:sub(1,2)])) then total=total+1 end end
        d.total=total;plan(c,'inMeter',total)
        if total>0 and not c.pullOnly then send(c,'deltaTotal',{pt=total},'deltaTotal:'..total) end
    end
    if not d.request and (d.all or next(d.whole) or next(c.want)) then
        local ids,keys={},d.whole
        for id in pairs(c.want) do ids[#ids+1]=id;d.sharedIDs=d.sharedIDs or {};d.sharedIDs[id]=true;if #ids==48 then break end end
        c.requestNum=(c.requestNum or 0)+1
        d.request={num=c.requestNum,keys=keys,all=d.all,ids=ids,blocks=table.concat(sorted(keys))}
        d.whole={};d.all=nil
    end
    local q=d.request
    if q then
        if not q.at or t-q.at>18 then q.at=t
            send(c,'blockGet',{root=rem.root,num=q.num,all=q.all,blocks=q.blocks,ids=q.ids,pt=d.total},'b8:'..q.num)
        end
        return
    end
    if next(d.pages) then return end
    if not c.planned then c.planned=true;D.Step(H.run,c.peer,'compared history blocks',true) end
    return true
end
local function examine(c,v)
    if c.localEpoch~=F.epoch or not c.pages then
        c.localEpoch=F.epoch;c.pages={};c.remoteRows={};c.pageAt=nil;c.planned=nil
        local blocks=c.fast and v.cache.blocks or v.blocks;local keys={}
        for k in pairs(blocks) do keys[k]=true end;for k in pairs(c.remote.h) do keys[k]=true end
        for _,k in ipairs(sorted(keys)) do
            if blocks[k]~=c.remote.h[k] then
                if c.stats then c.stats.blockDiff=(c.stats.blockDiff or 0)+1 end
                if c.remote.h[k] then c.pages[#c.pages+1]={k=k,pos=1,ids={}} else c.remoteRows[k]={} end
            end
        end
    end
    local q=c.pages[1]
    if q then
        if not c.pageAt or now()-c.pageAt>20 then c.pageAt=now();send(c,'page',{root=c.remote.root,block=q.k,pos=q.pos},'page') end
        return
    end
    if not c.planned then
        c.want={};c.give={}
        for k,remote in pairs(c.remoteRows) do
            for id,sg in pairs(remote) do
                if sg~='-' and (not v.status[id] or v.bad[id]) then c.want[id]=true
                elseif v.status[id] and not v.bad[id] and sg~='-' and v.status[id]~=sg then fail(c,'conflict',id);return end
            end
            for _,id in ipairs(c.fast and P.List(v,k) or v.lists[k] or {}) do
                if not v.bad[id] and (not remote[id] or remote[id]=='-') then c.give[id]=true end
            end
        end
        if next(c.want) then plan(c,'inMeter',countPlan(c,'inMeter',c.want)) end
        D.Step(H.run,c.peer,'history compared');c.planned=true;c.work=nil
    end
    return true
end
local function tickPeer(r,c,t)
    if c.failed then return end
    if not A.Sync.GuildPeer(c.peer) then fail(c,'offline');return end
    announce(c,t)
    if c.fast and c.same then
        if c.same==F.epoch and healthy(P.View()) then
            -- Completed confirmations are scoped to a fingerprint, not a 30-second lease.
            return
        end
        resetPass(c);c.pulled=nil;c.openAt=nil
    end
    if r.fpLogin and not r.background and c.firstSend and not c.probeQueued
        and t-math.max(c.firstSend,c.at,c.bulkAt or 0,r.applied or 0)>18
        and not pending(A.Sync) and P.View() then
        for peer,root in pairs(r.roots or {}) do
            if peer~=c.peer and root and not (r.tried and r.tried[peer]) and A.Versions.Allows(peer) then
                fail(c,'idle');return
            end
        end
    end
    if c.fast and not P.View() then c.at=t end -- first migration is sliced and resumable
    if c.probeQueued and not c.firstSend and t-c.start>45 then fail(c,'localQueue');return end
    if t-c.start>1800 or (not (c.probeQueued and not c.firstSend) and t-c.at>110) or not A.Versions.Allows(c.peer) then
        fail(c,t-c.start>1800 and 'limit' or t-c.at>110 and 'idle' or 'offline');return
    end
    receipts(c)
    if c.deferHeads then local hold=c.deferHeads;if healthy(P.View()) or t>=hold.at then c.deferHeads=nil;onFast(c,hold.o,'heads') end;return end
    if c.suffix then tickTail(c,r,t);return end
    if c.tx then if pump(c,t) then resetPass(c);c.openAt=nil;c.pulled=nil end;return end
    if not c.remote then
        if c.fast and (not c.openAt or c.probedEpoch~=F.epoch or t-c.openAt>(c.transportAck and 18 or 8)) then probe(c)
        end;return
    end
    if t-(c.beat or c.start)>14 then c.beat=t;send(c,'ping',nil,'ping') end
    local v=view(c);if not v or c.pulled and not r.push then c.progress=t;return end
    if not c.progress then c.progress=t end
    if t-c.progress>140 then fail(c,'stuck');return end
    if v.invalidKey then fail(c,'audit');return end
    if c.changedRemote then c.changedRemote=nil;c.scanAt=t+.5 end
    if c.scanAt and t>=c.scanAt then c.scanAt=nil;open(c) end
    -- While pulling, the remote snapshot and its list of missing IDs are still
    -- valid. Avoid fetching every page again after each batch we just stored.
    if c.section then
        local d=c.section;local U=A.HistorySections
        if not d.keys then
            if next(v.bad) then c.section=nil;fallback(c,'repair local records by ID');return end
            local m=U.Manifest(v);if not m then return end;d.keys={};d.pos=1
            for k,remote in pairs(d.index)do if not m[k] or m[k][1]~=remote[1] then d.keys[#d.keys+1]=k end end
            if not c.pullOnly then for k in pairs(m)do if not d.index[k] then for _,id in ipairs(U.groups[k].list)do c.give[id]=true end end end end
            table.sort(d.keys)
        end
        if not c.secWait and d.keys[d.pos] then
            c.secSerial=(c.secSerial or 0)+1
            local q={root=c.remote.root,haveSet={},keys={},request=c.secSerial,count=0}
            local size=0
            while d.keys[d.pos] and q.count<d.window do
                local k=d.keys[d.pos];local sec=U.groups[k];local have=sec and sec.list or {}
                size=size+math.max(#have,d.index[k][2])
                if q.count>0 and size>SECTION_ROWS then break end
                for _,id in ipairs(have) do q.haveSet[id]=true end
                if q.count==0 then q.key=k;q.hash=d.index[k][1];q.have=have
                else q.more=q.more or {};q.more[#q.more+1]={key=k,hash=d.index[k][1],have=have} end
                q.keys[k]=true;q.count=q.count+1;d.pos=d.pos+1
            end
            c.secWait=q
        end
        local q=c.secWait
        if q then
            if not q.at or t-q.at>=15 then q.at=t;send(c,'getSec85',{key=q.key,root=q.root,hash=q.hash,have=q.have,request=q.request,more=q.more},'section:'..q.key) end
            return
        end
        c.planned=true
    elseif c.remote and c.remote.modern then
        if not examine8(c,v,t) then return end
    elseif not (c.fast and c.planned and next(c.want)) and not examine(c,v) then return end
    if c.getIDs then
        local remaining=false
        for _,id in ipairs(c.getIDs) do if c.want[id] then remaining=true;break end end
        if not remaining then c.getIDs=nil;c.work=nil end
    end
    if next(c.want) then
        if not c.work or t-c.work>12 then
            local ids={};for id in pairs(c.want) do if not c.got[id] then ids[#ids+1]=id;if #ids==40 then break end end end
            if #ids>0 then c.getIDs=ids;send(c,'get',{ids=ids,pt=c.inMeter and c.inMeter.total},'get');c.work=t end
        end
    elseif c.pullOnly then
        if not rebuild(c) then
            if not pending(A.Sync) then fail(c,'rebuild') end;return
        end
        -- The collecting client can own extra records. Confirm the peer's
        -- unchanged snapshot and remember which LOCAL snapshot we compared.
        if c.checkedLocal~=v.root or c.checkRoot~=c.remote.root or t-(c.checkAt or 0)>6 then
            c.checkedLocal=v.root;c.checkRoot=c.remote.root;c.checkAt=t
            send(c,'check',{root=c.checkRoot},'check')
        end
    elseif not r.push then c.pulled=true;return
    elseif next(c.give) then
        local total=countPlan(c,'outMeter',c.give)
        send(c,'progressPlan',{pt=total},'progressPlan:'..total,2)
        local ids=byWriter(sorted(c.give));startTx(c,nil,ids,total)
        if c.section then
            local groups,index={},{}
            for _,id in ipairs(ids) do
                local key=A.HistorySections.Key(A.Sync.store.entries[id])
                local group=index[key]
                if not group then
                    group={key=key,sec=A.HistorySections.groups[key],ids={}}
                    groups[#groups+1]=group;index[key]=group
                end
                group.ids[#group.ids+1]=id
            end
            prepareSections(c,groups)
        end
        pump(c,t)
    elseif c.remote.root==v.root and rebuild(c) then
        if c.checkRoot~=v.root or t-(c.checkAt or 0)>12 then
            c.checkRoot=v.root;c.checkAt=t;send(c,'check',{root=v.root},'check')
        end
    elseif c.remote.modern and not next(v.bad) and not pending(A.Sync) and (c.rescans or 0)<3 then
        c.rescans=(c.rescans or 0)+1;resetPass(c);c.openAt=nil
    elseif not pending(A.Sync) then
        local id=next(v.bad);fail(c,id and 'damaged' or 'rebuild',id) end
end
function F.Run(r,finish)
    local t=now()
    if r.fpLogin then
        local _,c=next(r.selected);r.push=true;tickPeer(r,c,t)
        if c.failed or c.same==F.epoch and healthy(P.View()) then
            r.added=c.add+c.repair;r.failure=c.failure;send(c,'bye',nil,'bye')
            finish(r,c.failed and 'partial' or 'matched')
        end
        return
    end
    -- One active peer per outgoing full run. Discovery and live events stay independent.
    local v=P.View();local root=healthy(v) and v.root or nil
    local function retire(c)
        T.Freeze(c,not c.failed and c.same~=nil)
        c.retired=true;pauseMeters(c)
        if A.Sync.CloseHistoryPeer then A.Sync.CloseHistoryPeer(c) end
        if c.firstSend then send(c,'bye',nil,'bye',1) end
    end
    local function fresh(old)
        local c=newPeer(r,old.peer)
        A.Sync.serial=A.Sync.serial+1;c.run=A.Sync.nonce..'-'..A.Sync.serial
        c.add=old.add;c.repair=old.repair
        c.baseAdd=(old.baseAdd or 0)+old.hisAdd;c.baseRepair=(old.baseRepair or 0)+old.hisRepair
        c.retry=old.retry;c.passes=old.passes;c.busyRetries=old.busyRetries
        r.selected[c.peer]=c;return c
    end
    local c=r.active and r.selected[r.active]
    if c then
        local waiting=c.firstSend and not c.remote and not c.suffix and not c.same and not c.tx
        if waiting and not c.hasAnswer and (t-c.firstSend>90 or t-math.max(c.firstSend,c.at)>45) then fail(c,'replyMissing') end
        if c.deferBusy and not c.failed and not c.same and c.busyProgress==math.max(c.progress or 0,c.bulkAt or 0) then
            if (c.busyRetries or 0)<2 then
                retire(c)
                local retry=fresh(c)
                retry.busyRetries=(c.busyRetries or 0)+1
                retry.retry=true;retry.after=t+15*retry.busyRetries
                r.active=nil;r.usefulAt=t
                D.Step(r,c.peer,'peer busy; comparison deferred',true)
                D.Wait(r,c.peer,'queued for a fresh fingerprint after busy')
                return
            end
            c.failed=true;c.failure='peer still busy after two deferred comparisons'
        end
        tickPeer(r,c,t);root=F.ReadyRoot()
        if c.failed then
            retire(c);line(c,false);r.active=nil;r.usefulAt=t
        elseif c.same and c.same==F.epoch and root then
            c.confirmedRoot=c.peerRoot or root;retire(c);r.active=nil;r.usefulAt=t
        end
        return
    end
    -- First-time peers before retries, and retries before reconciling prior roots.
    local first,delayed,old;local waiting=false
    for _,p in ipairs(r.order) do local x=r.selected[p]
        if not x.started and not x.failed then
            if x.after and t<x.after then waiting=true
            elseif x.retry then delayed=delayed or x else first=first or x end
        elseif x.confirmedRoot and root and x.confirmedRoot~=root and not x.failed then old=old or x end
    end
    -- Collect with the read-only protocol first. A subset acknowledgement
    -- confirms the PARTNER root, not equality. Only distribute after discovery
    -- and all first passes, revisiting every partner whose root is now stale.
    if r.discoveryDone and not first and not delayed and not waiting and root then r.push=true end
    c=first or delayed or (r.push and old)
    if c then
        if c.confirmedRoot then
            if (c.passes or 0)>=3 then c.failed=true;c.failure='history kept changing';line(c,false);return end
            c=fresh(c);c.passes=(c.passes or 0)+1
        end
        if F.Discovery(r,c,c.advertised) then return end
        c.pullOnly=not r.push;c.collecting=c.pullOnly
        r.active=c.peer;r.chosen=true;r.selectedAt=r.selectedAt or t;r.usefulAt=t
        T.Attach(c)
        c.started=true;c.start=t;c.at=t;c.fast=true;local x=D.Peer(r,c.peer)
        x.selectedAt=x.selectedAt or t;D.Step(r,c.peer,'selected for comparison')
        probe(c)
        return
    end
    if not r.discoveryDone or waiting then return end
    if not root then
        local confirmed=false;for _,p in ipairs(r.order) do if r.selected[p].confirmedRoot and not r.selected[p].failed then confirmed=true;break end end
        if confirmed and not (v and v.invalidKey) and t-(r.usefulAt or r.start)<110 then return end
    end
    local partial=r.discoveryTimedOut
    r.completed=0
    for _,p in ipairs(r.order) do local x=r.selected[p]
        local ok=not x.failed and root~=nil and x.confirmedRoot==root and A.Versions.Allows(p)
        if ok then r.completed=r.completed+1 else partial=true end
        line(x,ok)
    end
    finish(r,partial and 'partial' or 'complete')
end
