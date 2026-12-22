local _,A=...
-- A discovery message contains no history. Only selected peers receive manifests,
-- range requests and original records, via whispers.
local H={};A.HistorySync=H
local C,X,D=A.Compat,A.HistoryHash,A.SyncDebug
local loginWindow=10
local function clock()return GetTime and GetTime() or A.Sync.clock end
local function count(t)local n=0;for _ in pairs(t or {})do n=n+1 end;return n end
local function ms(t)return math.floor(t*1000+.5) end
function H.Enabled()return A.db and A.db.ui and A.db.ui.syncMeasurements end
function H.CPU()return debugprofilestop and debugprofilestop() or os and os.clock and os.clock()*1000 or clock()*1000 end
function H.Record(s)if H.Enabled() then H.lines=H.lines or {};table.insert(H.lines,1,s);H.lines[13]=nil end end
function H.FrameTime(cost,operation,size)
    if H.run and (H.Enabled() or H.run.debug) then
        H.run.peak=math.max(H.run.peak,cost)
        if H.run.debug then A.SyncTrace.Peak(operation or 'verification',cost,size) end
    end
end
function H.Text()
    local lines={};for i,v in ipairs(H.lines or {}) do lines[i]=v end
    if H.Enabled() and H.buffSamples and H.buffSamples>0 then
        lines[#lines+1]=('Buff Check: %d scans; mean %.3f ms; peak %.3f ms'):format(H.buffSamples,H.buffCPU/H.buffSamples,H.buffPeak)
    end
    return table.concat(lines,'\n')
end
function H.World(initial,reload)
    D.World(initial,reload)
    if initial or reload then H.entered=true end
    if initial==true and reload~=true and not H.loginConsumed then H.loginWanted=H.loginWanted or 'initial character login' end
end
function H.Reset(io)
    H.reviewed=nil;H.retryReview=nil
    if H.run then
        local r=H.run
        if not next(r.selected) then D.End(r,nil,false,D.Error('interrupted')) end
        for p,c in pairs(r.selected) do if not c.reported then D.End(r,p,false,D.Error('interrupted')) end end
    end
    if A.FullHistory then A.FullHistory.Reset() end
    A.Gossip.Reset()
    H.io=io;H.waitHello={};H.run=nil;H.login=nil;H.watch={};H.enabledPeers={};H.trace={};H.tracePeer={};H.metrics={};H.liveStates={};H.nextTick=0;H.cleanup=0;H.last=nil
end
function H.Start(mode,peer,reason)
    if H.run then return 'History sync already running: '..D.Brief(H.run)..'. Settings > Copy debug report for details.' end
    if mode=='login' then reason=reason or (peer and 'background peer comparison') or H.loginWanted or 'history comparison requested' end
    H.login=true;H.loginConsumed=true;H.loginWanted=nil
    local s=A.Sync;s.serial=s.serial+1
    local r={mode=mode,trigger=reason,id=s.nonce..'-'..s.serial,start=clock(),progress=clock(),peers={},selected={},asked={},sending={},last=clock(),peak=0,rx=0,tx=0,bytes=0,parts=0}
    H.run=r;r.unknownAtStart=s.diag and s.diag.unknown or 0;D.Start(r)
    if mode=='login' then
        A.Versions.announced=true;A.Versions.seen[C.RosterNameKey(C.Actor())]=A.version
    end
    if peer then
        -- Background discovery already established a session with this peer.
        -- Compare the original IDs even when both sets have equal counts.
        r.background=true;r.peers[peer]=true;r.selected[peer]={}
        r.chosen=true;r.selectedAt=r.start;r.discoveryDone=r.start;r.usefulAt=r.start
        D.Peer(r,peer).selectedAt=r.start
        A.FullHistory.Select(r,peer)
        return
    end
    -- Same season-scoped discovery for both modes. Keep the token for late
    -- version reports, but only the running attempt can confirm history.
    r.order={};A.Versions.challenge=r.id;r.advertised=A.FullHistory.ReadyRoot() or '-'
    H.io.raw('FV?|'..A.version..'|'..r.id..'|2|'..r.advertised,nil,function(sent) if sent then r.broadcastAt=clock() end end)
    return 'History sync: discovering online addon users.'
end
local function gaps(s)
    local n=count(s.staged)+count(s.store and s.store.openReceipts);return n
end
-- Once a pull stops, release the deferred projection for records already
-- verified and stored. Never force a different peer's active transfer.
local function releaseRun(r)
    H.run=nil
    local s=A.Sync
    local c=s.transfer
    if c and c.initiator and r.selected[c.peer]==c and s.store.needsProjection and not next(s.staged) then
        s.FullRebuild()
    end
end
local function finish(r,result)
    local names={};for peer in pairs(r.selected)do names[#names+1]=peer end;table.sort(names)
    local summary=('History sync (%s): %s; %d selected / %d replies%s.'):format(r.mode,result,#names,count(r.peers),#names==1 and (' / '..names[1]) or '')
    if r.mode=='login' then
        local n=r.added or 0
        summary='login sync over, '..(result=='matched' and (n==0 and 'no updates' or ('added '..n..(n==1 and ' record' or ' records')))
            or (not next(r.selected) and result~='discovery timed out') and 'no partner found' or 'partial sync')
        if result=='subset' then summary='login sync over, partner has only part of the local history' end
        if r.background then summary=summary:gsub('^login','background') end
    else
        summary='full sync over, '..(result=='discovery timed out' and 'partial sync (discovery timed out)' or next(r.selected) and ('synced '..(r.completed or 0)..((r.completed==1) and ' database' or ' databases')) or 'no partners')
        if result=='partial' then summary=summary..', partial sync' end
    end
    if r.debug and r.trace then H.Record(A.SyncTrace.Total(r)) end
    if r.mode=='login' and names[1] then
        D.End(r,names[1],result=='matched',result=='matched' and summary or (r.failure or 'incomplete'))
    elseif #names==0 then
        D.End(r,nil,result~='discovery timed out',result=='discovery timed out' and D.Error('discover') or 'no compatible replies')
    end
    r.finalResult=result;H.last=summary
    -- One discovery per binding. A failed transfer must not be mistaken for
    -- an empty guild. A later successful background pull also clears the gate.
    H.reviewed=result=='matched' or result=='subset' or result=='complete' or result=='no partners'
        or result=='no compatible reply' and not next(r.peers)
    H.retryReview=not H.reviewed and clock()+45 or nil
    if r.mode=='login' and A.Perf.login then A.Perf.login.finished=true end
    if r.mode=='full' and (r.debug or result=='discovery timed out' or #names>(r.completed or 0)) then D.Snapshot(r,'Last full sync ('..result..')') end
    H.Record(('%s %d ms; first reply %s ms; last apply %s ms; RX/TX %d/%d transactions; %d bytes / %d packets; pending %d; peak step %.2f ms'):format(summary,ms(clock()-r.start),r.first and ms(r.first-r.start) or '-',r.applied and ms(r.applied-r.start) or '-',A.SyncTrace.Received(r),r.tx,r.bytes,r.parts,gaps(A.Sync),r.peak))
    if r.mode=='login' and not r.discoveryMatch then for p in pairs(r.selected) do H.io.packet({t='hd',run=r.id},p,2) end end
    releaseRun(r)
    if (r.mode=='login' and result=='matched') or (r.mode=='full' and result=='complete' and (r.completed or 0)>0) then
        A.LocalHistory.Reconciled()
    end
    A.Print(summary)
    if A.LocalHistory.Recovery(A.Sync.d) then
        A.Print('Local history recovery is incomplete. Guild changes remain read-only here. Retry Full history sync when a member with the missing records is online.')
    end
end
local function unsettled()
    local s=A.Sync
    return s.store.damaged or s.store.inbox or s.store.openReceipts or next(s.staged) or next(s.verifying)

end
local function manifest(peer,id)
    local w=H.watch[peer];if not w or w.id~=id then return end
    w.at=clock()
    local tag='M:'..peer..':'..id
    -- A job owns an immutable encoded snapshot. Never clear a newer dirty
    -- flag by merging it into the old bytes, even after the first chunk.
    if A.Sync.jobs[tag] then w.dirty=clock()+.35;return end
    local s=A.Sync;local tip=s.store.openReceipts and next(s.store.openReceipts)
    local state=w.diag and (s.store.damaged and 'damaged'
        or next(s.verifying) and 'verifying' or s.store.needsProjection and 'rebuild' or 'ready') or nil
    H.io.packet({t='hm',ds=state,run=id,h=s.head,confirm=1,busy=unsettled() and true or nil,
        tip=tip,gap=tip and next(H.io.missing()) or nil,damaged=s.store.damaged and true or nil,
        missing=s.store.damaged and next(s.store.damaged) or nil},peer,2,tag)
end
local function okid(id)return type(id)=='string' and #id<=40 and id:match('^[%d%-]+$')end
local function heard(r,peer,rank)
    -- After early selection keep late replies to this challenge as possible
    -- fallbacks. They cannot interrupt or confirm the active transfer.
    if r.mode=='login' and (r.background or r.broadcastAt and clock()>r.broadcastAt+loginWindow) then return end
    if r.peers[peer]==nil then r.usefulAt=clock() end
    D.First(r,peer);r.first=r.first or clock();
    if r.mode=='login' and A.Perf.login then A.Perf.login.reply=r.first-(r.broadcastAt or r.start) end
    r.peers[peer]=rank and true or false
    local k=C.RosterNameKey(peer);if k then r.answered=r.answered or {};r.answered[k]=true end
    if r.mode=='full' and not r.discoveryDone and A.Versions.Allows(peer) and not r.selected[peer] then
        A.FullHistory.Enqueue(r,peer);D.FetchPrevious(peer)
    end
    return true
end
function H.Raw(m,peer,rank,ch)
    if D.TraceMessage(m,peer,ch) then return true end
    if m:sub(1,2)=='FV' then
        local op,ver,id,root=m:match('^FV([?!])|([%d%.]+)|(%d+%-%d+%-%d+)|2|([%da-f%-]+)$')
        if not op or not okid(id) or (root~='-' and not X.ValidHex(root,64)) then return true end
        local row=H.io.member(peer);if not row then return true end
        if op=='?' and ch=='GUILD' then
            A.Versions.Receive('RV?|'..ver..'|'..id,ch,peer,row,function()
                if A.Versions.Sequential(peer) then H.io.raw('FV!|'..A.version..'|'..id..'|2|'..(A.FullHistory.ReadyRoot() or '-'),peer) end
            end)
        elseif op=='!' and ch=='WHISPER' and A.Versions.challenge==id then
            local ok,reply=A.Versions.Receive('RV!|'..ver..'|'..id,ch,peer,row,H.io.raw)
            local r=H.run
            if ok and reply==id and r and r.id==id and (not r.discoveryDone or r.mode=='login') then
                if not A.Versions.Allows(peer) then
                    if r.mode=='full' then
                        local k=C.RosterNameKey(peer)
                        if k then r.answered=r.answered or {};r.answered[k]=true end
                    end
                    return true
                end
                if not heard(r,peer,rank) then return true end
                if r.mode=='login' then
                    r.roots=r.roots or {};r.roots[peer]=root~='-' and root or nil
                    if root~='-' then r.firstReady=r.firstReady or clock() end
                end
                if r.mode=='full' then
                    A.FullHistory.Discovery(r,r.selected[peer],root)
                elseif rank and r.peers[peer] and not r.chosen and next(A.Sync.store.entries) and not A.LocalHistory.Recovery(A.Sync.d)
                    and root~='-' and root==r.advertised and root==A.FullHistory.ReadyRoot() then
                    A.FullHistory.Enqueue(r,peer)
                    if A.FullHistory.Discovery(r,r.selected[peer],root) then
                        r.discoveryDone=clock();r.discoveryMatch=true
                        finish(r,'matched')
                    else
                        r.selected[peer]=nil;r.order[#r.order]=nil
                    end
                end
            end
        end
        return true
    end
    if m:sub(1,3)=='HF2' then return A.FullHistory.Raw(m,peer,ch) end
    if A.Gossip.Raw(m,peer,ch) then return true end
    local probe,run,hash=m:match('^HC([?!])|([%d%-]+)|(%x+)$')
    if probe then
        if ch~='WHISPER' or not okid(run) or not X.ValidHex(hash,32) or not A.Versions.Allows(peer) then return true end
        local r,w=H.run,H.watch[peer]
        if probe=='?' and w and w.id==run then
            if not unsettled() and H.io.digest()==hash then H.io.raw('HC!|'..run..'|'..hash,peer) else manifest(peer,run) end
        elseif probe=='!' and r and r.id==run and r.selected[peer] then
            local v=r.selected[peer]
            if v.probed==hash and H.io.digest()==hash then v.confirmed=hash end
        end
        return true
    end
    local op,id=m:match('^(Y[?!])|([%d%-]+)$')
    if op and okid(id) then
        if op=='Y?' and ch=='GUILD' then
            A.Versions.Discovery(peer,id)
            if A.Versions.Allows(peer) then H.io.raw('Y!|'..id,peer)
            else
                H.waitHello[peer]={id=id,at=clock()}
            end
        elseif op=='Y!' and ch=='WHISPER' and H.run and H.run.id==id then
            heard(H.run,peer,rank)
        end;return true
    end
    if m=='TM|1' or m=='TM|0' or m=='TM|A' then
        H.enabledPeers[peer]=m~='TM|0' and true or nil
        if m=='TM|1' and ch=='GUILD' and H.Enabled() then H.io.raw('TM|A',peer) end
        return true
    end
    local phase,key=m:match('^TA|([ca])|(%x+)$')
    if phase and ch=='WHISPER' then local t=H.trace[key]
        if t and t.peer==peer and not t[phase] then t[phase]=true;H.Record(('Live %s / %s / %s: %d ms (round trip)'):format(key:sub(1,10),peer,phase=='c' and 'display' or 'applied',ms(clock()-t.at))) end;return true
    end
    return false
end
function H.VersionSeen(peer,reply,rank)
    local wait=H.waitHello[peer]
    if wait and A.Versions.Allows(peer) then
        H.waitHello[peer]=nil;if clock()-wait.at<12 then H.io.raw('Y!|'..wait.id,peer) end
    end
    local r=H.run
    if r and (reply==r.id or r.peers[peer]~=nil) then heard(r,peer,rank) end
end
function H.Toggle()
    A.db.ui.syncMeasurements=not H.Enabled()
    if H.io then H.io.raw('TM|'..(H.Enabled() and '1' or '0')) end
end
function H.TraceStart(id,start,appliedOnly)
    if not H.Enabled() then return end
    local peer=next(H.enabledPeers);if not peer then return end
    H.trace[id]={peer=peer,at=start,appliedOnly=appliedOnly};return C.RosterNameKey(peer)
end
function H.Mark(id,peer,to,phase)
    if not id or not H.Enabled() or not X.ValidHex(id,64) then return end
    if H.liveStates[id] and H.liveStates[id][phase or 'armed'] then return end
    if to and to==C.RosterNameKey(C.Actor()) then H.tracePeer[id]=peer end
    local dest=H.tracePeer[id];if not dest then return end
    if phase then H.liveStates[id]=H.liveStates[id] or {at=clock()};H.liveStates[id][phase]=true end
    if phase=='a' then H.io.raw('TA|a|'..id,dest);H.tracePeer[id]=nil
    elseif phase=='c' then H.io.raw('TA|c|'..id,dest) end
end
function H.Applied(e)
    A.SyncTrace.Result(e,'added')
    local r=H.run
    if r then
        r.last=clock();r.progress=clock();r.applied=clock()
        local source=r.sources and r.sources[e.id]
        if source then
            r.sources[e.id]=nil
            r.usefulAt=clock();D.Put(r,source);D.Step(r,source,'verified record written',true)
            if r.mode=='login' then r.added=(r.added or 0)+1
            elseif r.selected[source] then local v=r.selected[source];v.add=(v.add or 0)+1 end
        end
    end
    H.Mark(e.id,nil,nil,'a')
    local v=H.metrics[e.id]
    if v then
        H.Record(('Receive %s: assembly %.0f ms; verification queue %.0f ms; content check CPU %.2f ms (peak slice %.2f); verified to applied %.0f ms'):format(
            e.id:sub(1,10),ms(v.received-v.first),v.started and ms(v.started-v.received) or 0,v.cpu or 0,v.peak or 0,ms(clock()-(v.verified or clock()))))
        H.metrics[e.id]=nil
    end
    for _,w in pairs(H.watch) do w.dirty=clock()+.35;w.at=clock() end
end
function H.Received(e,peer,ch)
    local r=H.run
    if r and ch=='WHISPER' and r.selected[peer] then
        r.entries=r.entries or {};if not r.entries[e.id] then r.entries[e.id]=true;r.rx=r.rx+1;D.In(r,peer);D.Reply(r,peer,'record');D.Step(r,peer,'record received',true);if not A.Sync.store.entries[e.id] then r.sources=r.sources or {};r.sources[e.id]=peer end end
    end
end
function H.Sent(peer,id,run)
    local r=H.run;if not r or not r.selected[peer] or (run and r.selected[peer].run~=run) then return end
    r.sent=r.sent or {};local k=peer..':'..id
    if not r.sent[k] then r.sent[k]=true;r.tx=r.tx+1;r.usefulAt=clock();D.Sent(r,peer) end
end
function H.IO(peer,bytes)
    local r=H.run;if r and peer and r.selected[peer] then r.bytes=r.bytes+bytes;r.parts=r.parts+1;r.last=clock() end
end
function H.Handle(o,peer,ch)
    if ch~='WHISPER' or not A.Versions.Allows(peer) or not okid(o.run) then return end
    local r=H.run;local s=A.Sync
    if o.t=='hq' then
        if not H.watch[peer] or H.watch[peer].id~=o.run then H.watch[peer]={id=o.run,at=clock()} end
        H.watch[peer].diag=o.diag==1
        manifest(peer,o.run)
    elseif o.t=='hd' then if H.watch[peer] and H.watch[peer].id==o.run then H.watch[peer]=nil end
    elseif o.t=='hm' and r and o.run==r.id and r.selected[peer] then
        assert(type(o.h)=='table' and count(o.h)<=500)
        for pk,v in pairs(o.h) do assert(X.ValidHex(pk,64) and type(v)=='table' and type(v.n)=='number' and v.n>0 and v.n%1==0 and v.n<=9007199254740991 and X.ValidHex(v.id,64)) end
        local v=r.selected[peer];D.Reply(r,peer,'summary');D.Step(r,peer,'history summary received',true);D.Wait(r,peer,'history comparison')
        if not v.h or not A.Journal.Equal(v.h,o.h) then v.rangeAfter=clock()+2 end
        if not v.h or not A.Journal.Equal(v.h,o.h) or v.damaged~=(o.damaged==true) or v.missing~=o.missing
            or v.busy~=(o.busy==true) or v.tip~=o.tip or v.gap~=o.gap then
            r.progress=clock();v.attempts=0
        end
        if o.ds=='damaged' or o.ds=='verifying' or o.ds=='rebuild' or o.ds=='ready' then
            D.Peer(r,peer).remoteState=o.ds
        end
        v.check=o.confirm==1;v.busy=o.busy==true
        if not A.Journal.Equal(v.h,o.h) or v.busy then v.confirmed=nil end
        v.tip=X.ValidHex(o.tip,64) and o.tip or nil;v.gap=X.ValidHex(o.gap,64) and o.gap or nil
        v.h=o.h;v.damaged=o.damaged==true;v.missing=X.ValidHex(o.missing,64) and o.missing or nil;v.at=clock();r.last=clock()
    elseif o.t=='hr' and X.ValidHex(o.pk,64) and type(o.a)=='number' and type(o.z)=='number' and o.a%1==0 and o.z%1==0 and o.a>=1 and o.z>=o.a and o.z-o.a<8 then
        local stream=s.streams[o.pk] or {}
        if stream[o.a-1]~=o.prev then H.io.packet({t='hx',run=o.run},peer,0);return end
        for i=o.a,o.z do local e=s.store.entries[stream[i]];if e then H.io.entry(e,peer,2) end end
    elseif o.t=='hx' and r and r.id==o.run and r.selected[peer] then r.selected[peer].conflict=true end
end
-- Version-only probes: no manifests or records go to an unconfirmed peer.
-- Direct roster probes are exclusive to manual full scans.
local function everyoneAnswered(r)
    if not r.broadcastAt or not r.answered or not H.io.member(C.Actor()) then return false end
    local self=C.RosterNameKey(C.Actor())
    for _,row in ipairs(A.Sync.members or {}) do
        local k=C.RosterNameKey(row.name)
        if row.online and k~=self and (not k or not r.answered[k]) then return false end
    end
    return true
end
local function probeList(r)
    H.io.member(C.Actor()) -- refresh the shared roster cache if stale
    local list,seen={},{};local self=C.RosterNameKey(C.Actor())
    for _,row in ipairs(A.Sync.members or {}) do
        local k=C.RosterNameKey(row.name);local p=A.Versions.Peer(row.name)
        if row.online and k and k~=self and not seen[k] and not (r.answered and r.answered[k])
            and not (r.tried and r.tried[k]) then
            seen[k]=true
            list[#list+1]={key=k,to=p and p.address or row.name:gsub('%-$',''),officer=C.WriterRank(row.rank) and true or false,known=p~=nil}
        end
    end
    table.sort(list,function(a,b)
        if a.officer~=b.officer then return a.officer end
        if a.known~=b.known then return a.known end
        return a.key<b.key
    end)
    return list
end
local function discoveryReady(r,t)
    if everyoneAnswered(r) then r.probes=r.probes or {};r.pos=r.pos or 1;return true end
    if not r.probes or r.roster~=A.Sync.members then
        if not r.broadcastAt and t-r.start<12 then return false end
        if r.broadcastAt and t-r.broadcastAt<3 then return false end
        r.tried=r.tried or {}
        local pending=probeList(r);r.roster=A.Sync.members
        r.probes=r.probes or {};r.pos=r.pos or 1
        for i=#r.probes,r.pos,-1 do r.probes[i]=nil end
        for _,p in ipairs(pending) do r.probes[#r.probes+1]=p end
        r.probeAt=r.probeAt or t;r.lastProbe=r.lastProbe or t
    end
    if r.probeQueued then return false end
    while r.probes[r.pos] do
        local p=r.probes[r.pos];local known=A.Versions.Peer(p.key)
        if not (r.answered and r.answered[p.key]) then
            if not known or known.offline then break end
            -- Skip the version-only whisper. A cached version cannot prove
            -- equality: queue a fresh fingerprint comparison for silent peers.
            if A.Versions.Allows(p.key) and not r.selected[p.key] then
                A.FullHistory.Enqueue(r,p.key)
            end
        end
        r.tried[p.key]=true;r.pos=r.pos+1
    end
    local p=r.probes[r.pos]
    if p then
        if t>=r.probeAt then
            r.tried[p.key]=true;r.pos=r.pos+1;r.probeQueued=true;r.probeTarget=p.to
            H.io.raw('RV?|'..A.version..'|'..r.id,p.to,function(sent)
                r.probeQueued=nil;r.probeAt=clock()+.2
                if sent then r.lastProbe=clock() end
            end)
        end
        return false
    end
    return t-r.lastProbe>=1.5
end
-- Prefer a source which has finished its own replay. A commonly advertised
-- root only affects whom we ask first. It cannot authorize a replacement.
local function loginPeer(r,t)
    local elapsed=t-r.broadcastAt
    local early=elapsed<loginWindow
    -- Give competing responses a short window. Only peers offering an
    -- actual fingerprint qualify early. An empty local/remote pair cannot
    -- establish whether a new member has found a source of guild history.
    if early and (not r.firstReady or elapsed<1 or t-r.firstReady<.2) then return nil,true end
    local emptyRoot=not next(A.Sync.store.entries) and A.FullHistory.ReadyRoot()
    local votes,eligible,roots={},{},r.roots or {}
    for p,officer in pairs(r.peers) do
        if A.Versions.Allows(p) then
            local root=roots[p]
            if root then votes[root]=(votes[root] or 0)+1 end
            if not (r.tried and r.tried[p]) then eligible[p]=officer end
        end
    end
    local pool,best,most={},0,0
    for p,officer in pairs(eligible) do
        local root=roots[p]
        local tier=(root and root~=emptyRoot and 2 or 0)+(officer and 1 or 0)
        local n=votes[root] or 0
        if tier>best or tier==best and n>most then pool={};best=tier;most=n end
        if tier==best and n==most then pool[#pool+1]=p end
    end
    if early and (best<2 or best==2 and elapsed<1.6) then return nil,true end
    if #pool>0 then return pool[math.random(#pool)] end
end
local function selectLogin(r,p,t)
    r.selected[p]={}
    r.chosen=true;r.selectedAt=t;r.discoveryDone=t;r.usefulAt=t;D.Peer(r,p).selectedAt=t
    if A.Versions.Fingerprint(p) then A.FullHistory.Select(r,p)
    else D.Step(r,p,'summary requested');D.Wait(r,p,'history summary');H.io.packet({t='hq',run=r.id,diag=r.debug and 1 or nil},p,1) end
end
local function finishPull(r,result)
    local p,c=next(r.selected)
    if result=='matched' and c and c.peerRoot and c.peerRoot~=A.FullHistory.ReadyRoot() then
        -- A one-way pull can account for a subset without matching the peer.
        result='subset';r.failure='partner has a subset of local history'
    end
    if result~='matched' and c and not r.background and not A.Sync.store.conflict then
        r.tried=r.tried or {};r.tried[p]=true
        local t=clock()
        local other,waiting=loginPeer(r,t)
        if waiting then
            -- A partial result can now arrive before slower donors have
            -- answered. Do not send further requests to this finished peer.
            if not r.waitingResult then
                A.Sync.CloseHistoryPeer(c);c.retired=true
                r.waitingResult=result
            end
            return
        end
        if other and A.Versions.Fingerprint(other) then
            r.retryPeer=true;r.waitingResult=nil
            D.End(r,p,false,r.failure or 'incomplete')
            A.Sync.CloseHistoryPeer(c);c.retired=true
            r.selected={};r.failure=nil
            r.priorAdds=(r.priorAdds or 0)+(r.added or 0);r.added=nil;r.applied=nil
            selectLogin(r,other,t)
            return
        end
    end
    r.added=(r.added or 0)+(r.priorAdds or 0)
    finish(r,result)
end
local function tick()
    local t=clock()
    if not H.login and H.loginWanted and not H.loginConsumed then
        if not A.Sync.firstRoster and not H.io.member(C.Actor()) then return end
        H.Start('login');if H.Enabled() then H.io.raw('TM|1') end
    end
    if t>=H.cleanup then H.cleanup=t+30
        for p,w in pairs(H.waitHello) do if t-w.at>=12 then H.waitHello[p]=nil end end
        for id,v in pairs(H.liveStates) do if t-v.at>180 then H.liveStates[id]=nil;H.tracePeer[id]=nil end end
        for id,v in pairs(H.metrics)do if t-v.received>180 then H.metrics[id]=nil end end
        for id,v in pairs(H.trace) do if t-v.at>180 then
            if not (v.a and (v.appliedOnly or v.c)) then H.Record(('Live %s / %s: incomplete (missing acknowledgment)'):format(id:sub(1,10),v.peer)) end
            H.trace[id]=nil
        end end
    end
    for peer,w in pairs(H.watch) do
        if not A.Versions.Allows(peer) or t-w.at>180 then H.watch[peer]=nil elseif w.dirty and t>=w.dirty then w.dirty=nil;manifest(peer,w.id) end
    end
    A.FullHistory.Tick(t)
    local r=H.run;if not r then return end
    if r.mode=='full' then
        if not r.discoveryDone then
            if discoveryReady(r,t) then r.discoveryDone=t
            elseif t-r.start>math.max(45,12+#(r.probes or {})*1.5) then r.discoveryDone=t;r.discoveryTimedOut=true end
        end
        if r.discoveryDone and not next(r.selected) then finish(r,r.discoveryTimedOut and 'discovery timed out' or 'no partners');return end
        A.FullHistory.Run(r,finish);return
    end
    if r.waitingResult then finishPull(r,r.waitingResult);return end
    if not r.chosen then
        if not r.broadcastAt and t-r.start>45 then finish(r,'discovery timed out');return end
        if not r.broadcastAt then return end
        local p,waiting=loginPeer(r,t)
        if waiting then return end
        if not p then finish(r,'no compatible reply');return end
        selectLogin(r,p,t)
    end
    if r.fpLogin then
        -- A pull from a partner that is itself incomplete can exchange requests
        -- without end. After four minutes without a stored record, close it;
        -- the background comparison continues with other members.
        if A.HistoryFingerprint.View() and t-math.max(r.applied or 0,r.selectedAt or r.start)>240 then
            r.failure=D.Error('loginNoWrite')
            if r.debug then local _,c=next(r.selected);A.SyncTrace.Freeze(c) end
            if A.Sync.StopHistoryRun then A.Sync.StopHistoryRun(r) end
            finishPull(r,'partial');return
        end
        A.FullHistory.Run(r,finishPull);return
    end
    -- A login is a one-way pull. Never offer our longer stream or repair a peer here.
    local p,v=next(r.selected)
    if not A.Versions.Allows(p) or v.conflict or r.rejected or t-r.start>1800 or t-r.last>45 or t-r.progress>100 then
        local code=not A.Versions.Allows(p) and 'offline' or v.conflict and 'conflict' or r.rejected and (r.rejectCode or 'invalid') or t-r.start>1800 and 'limit' or t-r.last>45 and 'loginIdle' or 'loginStuck'
        r.failure=D.Error(code,r.rejected);finish(r,'partial');return
    end
    if not v.h then
        if t-(v.retryHQ or r.selectedAt)>7 then v.retryHQ=t;H.io.packet({t='hq',run=r.id,diag=r.debug and 1 or nil},p,1) end
        return
    end
    local s=A.Sync
    if s.store.damaged then
        local id=next(s.store.damaged)
        if v.missing==id then r.failure=D.Error('missing',id);finish(r,'partial');return end
        D.Wait(r,p,'valid replacement record')
        if id~=v.wantRepair or t-(v.repairAt or 0)>12 then v.wantRepair=id;v.repairAt=t;H.io.raw('P?|'..id,p) end
        return
    end
    local gap=next(H.io.missing())
    if gap and not s.verifying[gap] and (gap~=v.wantGap or t-(v.gapAt or 0)>12) then
        v.wantGap=gap;v.gapAt=t;H.io.raw('P?|'..gap,p)
    end
    local more=false
    for pk,h in pairs(v.h) do
        local l=s.head[pk];local n=l and l.n or 0
        if n>=h.n and (s.streams[pk] or {})[h.n]~=h.id then r.failure=D.Error('conflict',h.id);finish(r,'partial');return end
        if n<h.n then
            more=true;local prev=r.asked[pk]
            if not prev or n>=prev.z or t-prev.at>20 then
                D.Wait(r,p,'requested history records');local z=math.min(n+4,h.n);r.asked[pk]={at=t,z=z}
                H.io.packet({t='hr',run=r.id,pk=pk,a=n+1,z=z,prev=l and l.id},p,1)
            end
        end
    end
    if not more and not unsettled() then
        if v.tip and not s.store.entries[v.tip] then
            if t-(v.tipAt or -100)>=12 then v.tipAt=t;H.io.raw('P?|'..v.tip,p) end
        elseif v.damaged or s.store.needsProjection then r.failure=D.Error(v.damaged and 'damaged' or 'localBusy');finish(r,'partial')
        else finish(r,'matched') end
    end
end
-- A tick is healthy only if it actually returned. Throttled/skipped ticks and
-- exceptions must not mask a stalled driver. The watchdog runs outside S.Tick.
function H.Tick()
    local t=clock();if t<(H.nextTick or 0) then return end;H.nextTick=t+.35
    tick();if H.run then H.run.tickOK=t end
    A.Gossip.Tick()
end
function H.StopFull(reason)
    local r=H.run
    if not r or r.mode~='full' then return 'No full history sync running.' end
    releaseRun(r)
    H.last='full sync over, partial sync ('..reason..')'
    D.Snapshot(r,'Last incomplete full sync ('..reason..')')
    if A.Sync.StopHistoryRun then A.Sync.StopHistoryRun(r) end
    return H.last..'. Settings > Copy debug report. You can retry Full history sync.'
end
function H.Watchdog()
    local r=H.run;if not r or r.mode~='full' then return end
    local t=clock();if t<(r.watchAt or 0) then return end;r.watchAt=t+1
    local fp=A.HistoryFingerprint.p;local w=A.FullHistory.worker
    local work=fp and fp.workDone or 0;local legacy=w and w.i or 0
    if work~=(r.fpWork or 0) or legacy~=(r.legacyWork or 0) then r.usefulAt=t;r.fpWork=work;r.legacyWork=legacy end
    if t-(r.tickOK or r.start)>45 then
        A.Print(H.StopFull('local sync loop stalled'))
    elseif r.chosen and t-(r.usefulAt or r.selectedAt or r.start)>180 then
        A.Print(H.StopFull('no transfer or comparison progress for 180s'))
    elseif r.debug and t-r.start>=15 and t>=(r.noticeAt or 0) then
        r.noticeAt=t+30;D.Snapshot(r,'Last sampled full sync')
        if not A.FullHistory.Reporting(r,t) then A.Print('History sync: '..D.Brief(r)..'.') end
    end
end
