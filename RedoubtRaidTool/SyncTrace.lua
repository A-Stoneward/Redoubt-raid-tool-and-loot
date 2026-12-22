local _,A=...
-- Local observer only. Never put trace fields on wire objects or stored records.
local D=A.SyncDebug
local T={};A.SyncTrace=T
local function clock()return GetTime and GetTime() or A.Sync.clock end
local function root()local p=A.HistoryFingerprint.p;return p and p.root end
local function short(id)return type(id)=='string' and id:sub(1,12) or '?' end
local function delta(t,v)return v and ('%.2fs'):format(v-t.start) or '-' end
local function active()
    local r=A.HistorySync.run
    return r and r.debug and r.trace
end
local function peerRun()
    local r=A.HistorySync.run
    if r and r.debug then
        local p=r.active or (r.mode=='login' and next(r.selected))
        return p and r.selected[p]
    end
end
local function stats(start)
    return {start=start,firstRoot=root(),traffic={},seen={},signatures={},ns=0,n=0,raw=0,dup=0,known=0,
        added=0,repaired=0,rejected=0,overlap=0,other=0,unique=0,pending=0,origins={}}
end
function T.Start(r)
    if r.debug then r.trace=stats(r.start) end
end
function T.Attach(c)
    if not D.Enabled() or c.trace then return end
    local r=A.HistorySync.run
    local t=stats(c.initiator and r.start or clock())
    t.firstRoot=c.initiator and r.trace and r.trace.firstRoot or t.firstRoot
    t.since=clock();t.mode=(c.initiator and r.mode or c.accept and 'full' or 'login')
    t.epoch=A.FullHistory.epoch;c.trace=t
end
function T.Mark(c,key)
    local t=c and c.trace
    if t and D.Enabled() then t[key]=t[key] or clock() end
end
function T.Timer(c,cause)
    local t=c and c.trace
    if t and D.Enabled() then t.timer=clock();t.cause=cause end
end
function T.TickStep(name,ms)
    local t=active()
    if t and ms>(t.stepMs or 0) then t.stepMs=ms;t.step=name end
end
function T.Peak(name,ms,size)
    local t=active()
    if not t or ms<=(t.peak or 0) then return end
    t.peak=ms;t.operation=name;t.size=size;t.when=clock()
    local c=peerRun()
    t.phase=c and c.trace and c.trace.checking and next(c.trace.checking) and 'verification'
        or c and c.suffix or c and c.remote and 'comparison' or 'discovery / handshake'
    t.rows=c and c.trace and c.trace.batchRows
end
function T.Projected()
    local c=peerRun()
    if c and c.trace and c.trace.write then T.Mark(c,'projection') end
end
function T.Review(reason)
    if D.Enabled() then T.review='Review copy / startup: replay / '..reason end
    return true
end
-- Narrow ordering diagnosis to a verified swap, not an arbitrary content mismatch.
function T.Difference(rows,expected,i)
    if not D.Enabled() then return true end
    local a,b=rows[i],expected[i]
    if a.id~=b.id then
        for j=i+1,math.min(i+32,#rows) do
            if rows[j].id==b.id and A.Journal.Equal(rows[j],b) then
                return T.Review(('order: row %d belongs at %d, ID %s'):format(j,i,short(tostring(b.id))))
            end
        end
    end
    return T.Review(('row %d: %s, ID %s -> %s'):format(i,a.id==b.id and 'content' or 'identity/order',
        short(tostring(a.id)),short(tostring(b.id))))
end
function T.Balance(key,p,v)
    if not D.Enabled() then return true end
    return T.Review(('account #%s: EP %s -> %s, GP %s -> %s'):format(
        short(A.HistoryHash.Hash(tostring(key))),p and p.ep or 0,v and v.ep or 0,p and p.gp or 50,v and v.gp or 50))
end

-- Keep only bounded ID sets in RAM. Count a second observation even when
-- another path already committed the same record; never count another write.
local function observe(t,e,path,peer,known)
    t.raw=t.raw+1
    t.origins[path]=(t.origins[path] or 0)+1
    if t.seen[e.id] then t.dup=t.dup+1;return end
    if t.n>=4096 then t.truncated=true;return end
    t.n=t.n+1;t.unique=t.unique+1
    local row={source=peer,path=path,state=known and 'known' or 'pending'}
    t.seen[e.id]=row
    if known then t.known=t.known+1 else t.pending=t.pending+1 end
end
local function inPlan(c,e)
    local b=e.body
    local q=c.receiveRange and c.receiveRange[b.pk]
    return (q and type(b.seq)=='number' and b.seq>=q[1] and b.seq<=q[2]) or c.want and c.want[e.id]
end
function T.In(e,peer,c,path)
    if not D.Enabled() or type(e)~='table' or type(e.body)~='table' or not A.HistoryHash.ValidHex(e.id,64) then return end
    local g=active()
    local s=A.Sync.store
    local known=s.entries[e.id] and not (s.damaged and s.damaged[e.id])
    if g then observe(g,e,path,peer,known) end
    local focus=peerRun()
    if c and c.trace then observe(c.trace,e,path,peer,known) end
    if focus and focus~=c and focus.trace and (focus.peer==peer or inPlan(focus,e)) then
        observe(focus.trace,e,path,peer,known)
    end
end
local function outcome(t,e,kind,reason,from)
    local row=t and t.seen[e.id]
    if not row or row.state~='pending' then return end
    row.state=kind;t.pending=t.pending-1;t[kind]=t[kind]+1
    if reason then t.reject=short(e.id)..' '..reason;return end
    t.write=t.write or clock();t.lastWrite=clock()
    t.author=type(e.body.by)=='string' and e.body.by:sub(1,48) or '?'
    t.source=from or row.source;t.path=row.path
end
function T.Result(e,kind,c,reason)
    if not D.Enabled() then return end
    local from=c and c.peer
    outcome(active(),e,kind,reason,from)
    if c then outcome(c.trace,e,kind,reason,from) end
    local p=peerRun()
    if not p or not p.trace then return end
    local t=p.trace
    if p~=c then outcome(t,e,kind,reason,from) end
    if not reason and inPlan(p,e) then
        t.progress=clock()
        if p~=c then t.other=t.other+1 end
    end
end
function T.Background(pk10,first,last)
    local c=peerRun()
    if not c or not c.trace or not c.receiveRange then return end
    for pk,q in pairs(c.receiveRange) do
        if pk:sub(1,10)==pk10 and first<=q[2] and last>=q[1] then
            c.trace.overlap=c.trace.overlap+1;return
        end
    end
end
-- Per-direction counters use actual bytes after successful submission and
-- original packet lengths on receive, including the scoped fragment header.
local function add(t,key,bytes,parts,complete,signature)
    local m=t.traffic[key]
    if not m then m={bytes=0,parts=0,calls=0,repeats=0};t.traffic[key]=m end
    m.bytes=m.bytes+bytes;m.parts=m.parts+parts
    if not complete then return end
    m.calls=m.calls+1
    if signature then
        local id=key..':'..signature
        if t.signatures[id] then m.repeats=m.repeats+1
        elseif t.ns<256 then t.signatures[id]=true;t.ns=t.ns+1
        else t.partialRetries=true end
    end
end
local keys={}
for word in ('askTail offerTail acceptTail heads details batch batchStatus batchRetry batchUnknown stored85 batchAck streamEnd check done fail busy received bye equal summary sections85 getSec85 end85 blockGet blockEnd progressPlan ping ack data get rows page pages8 rows8'):gmatch('%S+') do keys[word]=true end
local function message(t,dir,k,bytes,n,complete,token)
    local kind=keys[k] and k or 'other'
    local sig=(kind=='askTail' or kind=='offerTail' or kind=='check' or kind=='streamEnd' or kind=='done') and 'run'
        or type(token)=='number' and tostring(token)
    add(t,dir..' '..kind,bytes,n,complete,sig)
    if not complete then return end
    t[dir]=clock();t[dir..'Kind']=kind
    if kind=='streamEnd' or kind=='check' or kind=='done' or kind=='askTail' or kind=='batch' then
        local key=dir..kind;t[key]=t[key] or clock()
    end
    if kind=='askTail' or kind=='getSec85' or kind=='get' or kind=='blockGet' then
        local key=dir..'request';t[key]=t[key] or clock()
    end
    if dir=='TX' and (kind=='stored85' or kind=='batchAck') then t.ackSent=token end
    if kind=='batch' then t[dir..'Token']=type(token)=='number' and token or '?' end
end
function T.Queued(c,k,j,o)
    if not c.trace or not D.Enabled() or not j or j.traceKind then return end
    j.traceKind=k;j.traceToken=k=='stored85' and o.tokens[#o.tokens] or o.token;j.traceStart=clock()
    if k=='askTail' or k=='getSec85' or k=='get' or k=='blockGet' then T.Mark(c,'requestQ') end
    if k=='batch' then T.Mark(c,'prepared') end
    if k=='streamEnd' or k=='check' or k=='done' then T.Mark(c,k..'Q') end
end
local function context(peer,run,requester)
    local r=A.HistorySync.run
    local c
    if requester then c=r and r.selected[peer] else c=A.FullHistory.watch[peer] end
    return c and c.run==run and c.trace
end
local function channel(m)
    local h=m:sub(1,2)
    if h=='M9' then return 'Main' end
    if h=='HG' or h=='HB' or h=='HS' then return 'Background' end
    if h=='J2' or h=='K4' or h=='AF' or h=='F3' then return 'Live' end
    if h=='H9' or h=='HF' or h=='FV' or h=='RV' then return 'History' end
    if h=='D|' then return 'Unscoped' end
    return 'Other'
end
function T.Packet(dir,m,peer,job)
    if not D.Enabled() then return end
    local g=active()
    if g then
        local group=channel(m)
        if job and job.background then group='Background' end
        local single=not (m:match('^H9|') or m:match('^D|') or m:match('^J2|') or m:match('^M9D|'))
        add(g,dir..' '..group,#m,1,single or job and job.i==job.n)
    end
    if not job or not job.traceKind then return end
    local t=context(peer,job.run,job.syncSide=='i')
    if not t then return end
    t.txPart=clock()
    if job.i==1 then
        t.maxQueue=math.max(t.maxQueue or 0,clock()-job.traceStart)
        if job.traceKind=='batch' then t.firstSend=t.firstSend or clock() end
    end
    message(t,'TX',job.traceKind,#m,1,job.i==job.n,job.traceToken)
end
function T.Fragment(t,run,side,bytes)
    if not D.Enabled() then return end
    t.origBytes=(t.origBytes or 0)+bytes;t.traceRun=run;t.traceSide=side
    if run then local x=context(t.peer,run,side=='r');if x then x.rxPart=clock() end end
end
function T.Assembled(t,o)
    if not D.Enabled() then return end
    local g=active()
    if g then
        local key=t.traceRun and 'History' or o.t=='m9' and 'Main' or t.live and 'Live' or 'Unscoped'
        if key=='Unscoped' and o.t=='entry' and A.Gossip.Expecting(t.peer) then
            local bucket=g.traffic['RX Unscoped']
            if bucket and bucket.parts>=t.n and bucket.bytes>=(t.origBytes or 0) then
                bucket.parts=bucket.parts-t.n;bucket.bytes=bucket.bytes-(t.origBytes or 0)
                add(g,'RX Background',t.origBytes or 0,t.n,true)
            else add(g,'RX '..key,0,0,true) end
        else add(g,'RX '..key,0,0,true) end
    end
    if o.t~='fa' then return end
    local x=context(t.peer,o.run,o.side=='r');if not x then return end
    message(x,'RX',o.k,t.origBytes or t.wireBytes or 0,t.n,true,o.token)
    if o.k=='batch' then
        x.fragment=x.fragment or t.first;x.assembled=x.assembled or clock()
    elseif o.k=='heads' or o.k=='summary' or o.k=='equal' or o.k=='sections85' then
        if A.HistoryHash.ValidHex(o.root,64) then x.target=o.root end
    end
end
function T.Incomplete(t)
    if not D.Enabled() or not t.traceRun then return end
    local x=context(t.peer,t.traceRun,t.traceSide=='r')
    if x then x.expired=('%s: %d/%d parts'):format(short(t.id),t.c,t.n) end
end
local function traffic(t)
    local a={}
    for k,m in pairs(t.traffic) do
        a[#a+1]=('%s %d/%d/%d%s'):format(k,m.calls,m.parts,m.bytes,m.repeats>0 and (' repeat='..m.repeats) or '')
    end
    table.sort(a);return table.concat(a,'; ')..(t.partialRetries and ' [limited retry sample]' or '')
end
function T.Received(r,x)
    local t=x and x.trace or not x and r.trace
    if r.debug and t then return t.raw end
    if x then return (r.observed[x.peer] or {}).localIn or 0 end
    return r.rx
end
local function counts(t)
    local a={}
    for path,n in pairs(t.origins) do a[#a+1]=path..'='..n end
    table.sort(a)
    return ('raw %d, unique %d, duplicates %d, known %d, new %d, repaired %d, rejected %d, pending %d%s%s%s'):format(
        t.raw,t.unique,t.dup,t.known,t.added,t.repaired,t.rejected,t.pending,
        #a>0 and ' / '..table.concat(a,', ') or '',t.reject and ' / last rejection '..t.reject or '',t.truncated and ' [ID sample capped at 4096]' or '')
end
function T.Total(r)
    local t=r.trace;if not t or not r.debug then return end
    local step=(' / phase %s / last batch rows %s / longest tick component %s %.2f ms'):format(
        t.phase or '?',t.rows or '?',t.step or '?',t.stepMs or 0)
    return ('%s run traffic (messages/packets/B): %s\nRun records: %s\nPeak: %s %.2f ms at %s / size %s; last applied (any source) %s'):format(
        r.mode,traffic(t),counts(t),t.operation or 'unknown',t.peak or 0,delta(t,t.when),t.size or '?',delta(t,r.applied))..step
end
-- Inspect announced ranges only. Use continuous heads where possible;
-- put a hard bound on probing sparse, unindexed tails.
local function coverage(c)
    local s=A.Sync
    if c.section and c.section.keys then
        local done=c.section.pos-1-(c.secWait and (c.secWait.count or 1) or 0)
        return ('%d/%d differing sections received'):format(done,#c.section.keys)
    end
    if not c.receiveRange then
        local m=c.inMeter
        return m and ('%d/%d received'):format(m.done,m.total) or 'no range plan'
    end
    local got,total,budget,miss=0,0,512,{}
    local function gap(pk,i,z)
        if #miss<6 then miss[#miss+1]=pk:sub(1,10)..':'..i..'-'..z end
    end
    for pk,q in pairs(c.receiveRange) do
        local stream=s.streams[pk] or {}
        local h=s.head[pk];local n=not s.store.damaged and h and h.n or 0
        local first=math.min(q[2]+1,math.max(q[1],n+1))
        total=total+q[2]-q[1]+1;got=got+first-q[1]
        local z=math.min(q[2],first+math.max(0,budget)-1);local start
        for i=first,z do
            local id=stream[i]
            if id and s.store.entries[id] and not (s.store.damaged and s.store.damaged[id]) then
                got=got+1;if start then gap(pk,start,i-1);start=nil end
            elseif not start then start=i end
        end
        if start then gap(pk,start,z) end
        budget=budget-(q[2]-first+1)
    end
    return ('%s%d/%d in store%s%s'):format(budget<0 and 'at least ' or '',got,total,
        #miss>0 and '; missing (sample) '..table.concat(miss,', ') or '',budget<0 and '; remaining unknown' or '')
end
local function fragments(c)
    for _,a in pairs(A.Sync.rx or {}) do
        if a.traceRun==c.run and a.peer==c.peer and a.traceSide==(c.initiator and 'r' or 'i') then
            return ('%s: %d/%d parts (%d missing), idle %.2fs'):format(short(a.id),a.c,a.n,a.n-a.c,clock()-a.at)
        end
    end
end
local function phase(c,x,ok)
    if ok or c.confirmedRoot or c.same and c.same==A.FullHistory.epoch then return 'confirmed' end
    local t=c.trace
    local piece=fragments(c)
    if piece then return 'incomplete message '..piece end
    if c.decoding and next(c.decoding) then return 'decoding batch' end
    if t and t.checking and next(t.checking) then return 'local content check '..short(next(t.checking)) end
    if c.tx and next(c.tx.flight) then return 'batch delivery / ACK' end
    if c.suffix=='receive' and not c.finishedStream then return 'waiting for streamEnd' end
    if c.checkRoot or c.check then return 'final comparison / done' end
    if c.secWait then return 'waiting for section data or end85' end
    if c.section and (not c.section.keys or c.section.keys[c.section.pos]) then return 'comparing sections' end
    if A.Sync.projectJob or A.Sync.store.needsProjection then return 'local projection pending' end
    if x and x.wait and x.wait~='local content check' then return x.wait end
    return 'no outstanding check identified'
end
function T.State(c,x,ok)
    if c and c.trace and D.Enabled() then return phase(c,x,ok) end
end
function T.Detail(c,x,ok)
    if not c or not c.trace or not D.Enabled() then return end
    if c.trace.closed then return c.trace.closed end
    local t=c.trace
    local function at(v)return delta(t,v) end
    local goal=t.target or c.tailTo or c.checkRoot or c.advertised or c.confirmedRoot or c.offered
    if goal=='-' then goal=nil end
    local current=root()
    local state=not current and 'pending' or not goal and 'unknown' or goal==current and 'match' or 'different'
    local lines={
        ('Attempt %s / %s / %s: %s; %s; confirmation %s'):format(c.run,t.mode,c.initiator and 'initiator' or 'serving',
            phase(c,x,ok),coverage(c),ok and 'accepted' or t.RXdone and 'done received' or t.TXdone and 'done submitted' or 'not observed'),
        ('Fingerprint start/target/current: %s / %s / %s (%s); local revisions since selection %d'):format(
            short(t.firstRoot),short(goal),short(current),state,A.FullHistory.epoch-t.epoch),
        ('Last RX %s (%s), TX %s (%s); activity timer %s (%s); range progress %s; last store %s'):format(
            at(t.rxPart or t.RX),t.RXKind or '?',at(t.txPart or t.TX),t.TXKind or '?',at(t.timer),t.cause or '-',at(t.progress),at(t.lastWrite)),
        ('First request queued/submitted/received %s/%s/%s; batch ready/send %s/%s; max queue %.0f ms'):format(
            at(t.requestQ),at(t.TXrequest),at(t.RXrequest),at(t.prepared),at(t.firstSend),1000*(t.maxQueue or 0)),
        ('First batch fragment/assembled/unpacked %s/%s/%s; verified/stored/projected %s/%s/%s'):format(
            at(t.fragment),at(t.assembled),at(t.unpacked),at(t.verified),at(t.write),at(t.projection)),
        ('Batch token RX/TX %s/%s; ACK last received/submitted %s/%s; background requests overlapping plan %d; supplied via other paths %d'):format(
            t.RXToken or '-',t.TXToken or '-',t.lastAck or '-',t.ackSent or '-',t.overlap,t.other),
        ('End (queued/TX/RX): streamEnd %s/%s/%s; check %s/%s/%s; done %s/%s/%s'):format(
            at(t.streamEndQ),at(t.TXstreamEnd),at(t.RXstreamEnd),at(t.checkQ),at(t.TXcheck),at(t.RXcheck),at(t.doneQ),at(t.TXdone),at(t.RXdone)),
        'Records: '..counts(t),
        'Protocol (messages/packets/B): '..traffic(t)
    }
    if c.initiator and t.write then
        lines[#lines+1]=('Partner selected to first verified store: %.2fs'):format(t.write-t.since)
    end
    local last=t.progress or t.lastWrite or t.assembled or t.requestQ or t.since
    lines[#lines+1]=('Time since last range/write milestone: %.2fs; local projection %s'):format(
        math.max(0,clock()-last),A.Sync.projectJob and 'running' or A.Sync.store.needsProjection and 'pending' or 'idle')
    if t.source then lines[#lines+1]='Last store: author '..t.author..' via '..t.source..' ('..t.path..')' end
    if t.expired then lines[#lines+1]='Expired assembly: '..t.expired end
    for token,b in pairs(c.tx and c.tx.flight or {}) do
        lines[#lines+1]=('In flight #%d: %s'):format(token,b.flushed and ('awaiting ACK %.2fs'):format(clock()-b.flushed) or 'submission not confirmed')
    end
    return table.concat(lines,'\n')
end
function T.Freeze(c,ok)
    if not c or not c.trace or not D.Enabled() then return end
    local r=A.HistorySync.run
    c.trace.closed=T.Detail(c,c.initiator and r and r.observed[c.peer],ok)
    c.trace.seen={};c.trace.signatures={}
end
function T.Served(c)
    if not c.trace or not D.Enabled() then return end
    T.served=T.served or {}
    table.insert(T.served,1,('Served %s %s / %s\n%s'):format(c.peer,
        (A.Versions.Peer(c.peer) or {}).version or '?',c.failure or 'closed',T.Detail(c)))
    T.served[5]=nil
end
