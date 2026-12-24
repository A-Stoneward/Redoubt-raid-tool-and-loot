local _,A=...
-- Local, bounded diagnostics. No journal contents or free-form remote errors in reports.
local D={};A.SyncDebug=D
local function clock()return GetTime and GetTime() or A.Sync.clock end
local function ui()return A.db and A.db.ui end
-- These are local report strings, not guild history. Keep a report across an
-- ordinary UI reload; discard old-format reports even when updating via reload.
function D.World(initial,reload)
    if D.sessionReady then return end
    local cfg=ui();if not cfg or (initial~=true and reload~=true) then return end
    if (initial==true and reload~=true) or cfg.syncDebugVersion~=A.version then
        cfg.syncRunSnapshot=nil;cfg.syncDebugFailure=nil;cfg.syncDebugReports=nil;cfg.syncHandshakeLog=nil
    end
    cfg.syncDebugVersion=A.version;D.sessionReady=true
end
function D.Enabled()return ui() and ui().syncDebug==true end
function D.RecordEvent(phase,id,detail)
    if not D.Enabled() or not id then return end
    D.events=D.events or {}
    if #D.events>=96 then table.remove(D.events,1) end
    D.events[#D.events+1]=('%.2fs %s %s %s'):format(clock(),phase,tostring(id):sub(1,32),tostring(detail or ''))
end
function D.Toggle()
    ui().syncDebug=not D.Enabled()
    local r=A.HistorySync.run
    if r then
        r.debug=D.Enabled()
        if r.debug then A.SyncTrace.Start(r) else r.trace=nil end
        for _,c in pairs(r.selected) do
            c.trace=nil;if r.debug and c.peer then A.SyncTrace.Attach(c) end
        end
        for _,x in pairs(r.observed) do x.steps=r.debug and (x.steps or {}) or nil end end
end
local why={hash='record content does not match ID',invalid='invalid record',auth='waiting for author verification',
    conflict='history conflict',audit='invalid journal index',rebuild='could not rebuild history',rows='invalid history summary',
    peer='peer reported failure; no details',idle='no protocol reply for 110 s',stuck='no comparison progress for 140 s',loginNoWrite='no applied records for 240 s (login)',limit='session time limit',
    replyMissing='no fingerprint or transfer reply after retry',offline='peer no longer compatible or available',legacy='older protocol cannot confirm complete integrity',
    missing='both peers lack a valid original',damaged='unresolved damaged history',localBusy='local history not ready',
    localQueue='fingerprint still in local send queue after 45 s',loginIdle='no traffic for 45 s',loginStuck='no progress for 100 s',discover='discovery timed out',interrupted='local sync restarted'}
function D.Code(err)
    local s=tostring(err):lower()
    if s:find('integrity',1,true) then return 'hash' end
    if s:find('conflict',1,true) then return 'conflict' end
    return 'invalid'
end
function D.Error(code,id,remote)
    return (remote and 'peer: ' or '')..(why[code] or why.peer)..(A.HistoryHash.ValidHex(id,64) and (' ['..id:sub(1,12)..']') or '')
end
local function version(p)local v=p and A.Versions.Peer(p);return v and v.version or '?' end
local function label(p)
    local v=A.Versions.Peer(p);return A.Compat.CharacterLabel(v and v.label or p)
end
-- Per-login bounded traces: no history, officer notes or arbitrary remote text.
-- A trace reply is diagnostic only; it cannot start or confirm a sync.
local traceCodes={firstChunk='first reply fragment submitted',seen='request received',queued='reply queued',sent='reply submitted to game',sendfail='reply send failed',
    stale='older attempt ignored',unmatched='no unique guild roster match',inactive='no matching active attempt',
    incompatible='peer not compatible',accepted='fingerprint reply accepted',none='no retained trace'}
local function validRun(run)return type(run)=='string' and #run<=40 and run:match('^%d+%-%d+%-%d+$') end
local function traceRow(role,p,run,create)
    local cfg=ui();local scope=A.Sync.scope
    if not cfg or not scope or not p or not validRun(run) then return end
    local a=cfg.syncHandshakeLog
    if not a then if not create then return end;a={};cfg.syncHandshakeLog=a end
    for _,x in ipairs(a) do if x.scope==scope and x.role==role and x.peer==p and x.id==run then return x end end
    if create then local x={scope=scope,role=role,peer=p,id=run};table.insert(a,1,x);a[33]=nil;return x end
end
function D.Handshake(role,p,run,code)
    if not traceCodes[code] then return end
    local x=traceRow(role,p,run,true);if not x then return end
    x.times=x.times or {};x.times[code]=x.times[code] or clock()
    if code=='seen' then x.seen=(x.seen or 0)+1 end
    if not x.code or (code~='seen' and (code~='queued' or x.code~='sent')) then x.code=code end
end
function D.RememberAttempt(r,p,run)
    if not r.debug then return end
    local x=D.Peer(r,p);x.attempts=x.attempts or {}
    if x.attempts[#x.attempts]~=run and #x.attempts<8 then x.attempts[#x.attempts+1]=run end
end
function D.FetchPrevious(p)
    local cfg=ui()
    if not cfg or not cfg.syncHandshakeLog or not A.Versions.HandshakeTrace(p) then return end
    -- At most once per failed attempt per subsequent full run, only to the same member.
    local r=A.HistorySync.run;if not r or not r.debug then return end
    for _,x in ipairs(cfg.syncHandshakeLog) do
        if x.scope==A.Sync.scope and x.role=='failed' and x.peer==p and not x.remote and x.asked~=r.id then
            x.asked=r.id;A.HistorySync.io.raw('HT?|'..x.id,p)
        end
    end
end
function D.TraceMessage(m,p,ch)
    if m:sub(1,2)~='HT' then return end
    if ch~='WHISPER' or not A.Versions.HandshakeTrace(p) then return true end
    local run=m:match('^HT%?|(%d+%-%d+%-%d+)$')
    if validRun(run) then
        local x=traceRow('serve',p,run,false)
        A.HistorySync.io.raw('HT!|'..run..'|'..(x and x.code or 'none'),p)
    else
        local id,code=m:match('^HT!|(%d+%-%d+%-%d+)|(%a+)$')
        local x=traceRow('failed',p,id,false)
        if x and x.asked and traceCodes[code] then x.remote=code end
    end
    return true
end
function D.Start(r) r.debug=D.Enabled();r.observed={};A.SyncTrace.Start(r) end
function D.Peer(r,p)
    local x=r.observed[p]
    if not x then x={peer=p,remote=version(p),sent=0,localIn=0,localPut=0,steps=r.debug and {} or nil};r.observed[p]=x end
    return x
end
local function delta(r,t)return ('%.2fs'):format(t-r.start) end
function D.Step(r,p,phase,confirmed)
    if not r or not p then return end
    local x=D.Peer(r,p);local t=clock()
    if confirmed then x.last=phase;x.lastAt=t end
    if x.phase==phase then return end
    x.phase=phase
    if x.steps then
        local a=x.steps;if #a>=18 then table.remove(a,5) end
        a[#a+1]=delta(r,t)..' '..phase
    end
end
function D.Reply(r,p,kind)
    local x=D.Peer(r,p);x.reply=kind;x.replyAt=clock()
end
function D.First(r,p)
    local x=D.Peer(r,p)
    if not x.found then x.found=clock();D.Step(r,p,'partner found',true) end
end
function D.Wait(r,p,s)if r and p then D.Peer(r,p).wait=s end end
function D.Sent(r,p) local x=D.Peer(r,p);x.sent=x.sent+1 end
function D.In(r,p)local x=D.Peer(r,p);x.localIn=x.localIn+1 end
function D.Put(r,p)
    local x=D.Peer(r,p);x.localPut=x.localPut+1
    if r.debug then local t=clock();x.firstWrite=x.firstWrite or t
        if x.lastWrite then x.maxWriteGap=math.max(x.maxWriteGap or 0,t-x.lastWrite) end
        x.lastWrite=t
    end
end
D.fields={'requests','readyMs','bytes','dataBytes','packets','queueMs','throttles','batches','raw','packed','codecUs','ackMs','retries','pages','blockDiff','verifyUs','verifyQueueMs','putUs','assemblyMs','fpUs','localReadyMs','throttleWaitMs'}
local function perf(m)
    if not m then return 'unknown' end
    return ('packets %d / %d B (batch %d B); queue sum %d ms; throttles %d; batches %d, raw/packed %d/%d B; codec CPU %.2f ms; ACK wait sum %d ms; retried IDs %d; differing blocks/pages %d/%d; request to ready %s ms'):format(
        m.packets or 0,m.bytes or 0,m.dataBytes or 0,m.queueMs or 0,m.throttles or 0,m.batches or 0,m.raw or 0,m.packed or 0,(m.codecUs or 0)/1000,m.ackMs or 0,m.retries or 0,m.blockDiff or 0,m.pages or 0,m.readyMs or m.localReadyMs or '-')..('; assembly / verification queue sums %d/%d ms; content check / store CPU %.2f/%.2f ms'):format(m.assemblyMs or 0,m.verifyQueueMs or 0,(m.verifyUs or 0)/1000,(m.putUs or 0)/1000)..('; fingerprint CPU %.2f ms; throttle wait %d ms'):format((m.fpUs or 0)/1000,m.throttleWaitMs or 0)
end
local function count(t)local n=0;for _ in pairs(t or {}) do n=n+1 end;return n end
local function ago(t) return t and ('%.1fs ago'):format(math.max(0,clock()-t)) or 'never' end
local function summary(r)
    if r.finalResult then return r.finalResult end
    if r.active then return 'working with '..label(r.active)..(r.discoveryDone and '' or '; discovery continues') end
    if not r.chosen then
        if not r.broadcastAt then return 'waiting for guild broadcast to send' end
        if r.probeQueued then return 'sending roster probe to '..(r.probeTarget or '?') end
        return r.probes and 'waiting for roster probe replies' or 'waiting for discovery replies'
    end
    return r.push and 'comparing / sending missing records' or 'comparing / receiving missing records'
end
function D.Brief(r)
    return ('%s, %.0fs; %s; %d replies, %d selected'):format(r.mode,clock()-r.start,summary(r),count(r.peers),count(r.selected))
end
local function queueStatus(r)
    if r.finalResult then return 'History queue: finished ('..r.finalResult..')' end
    local peer=r.active or (r.mode=='login' and next(r.selected))
    local c=peer and r.selected[peer]
    local reason,due,action
    if c then
        local x=r.observed[peer] or {}
        reason=A.SyncTrace.State(c,x) or x.wait or 'comparison'
        if c.suffix=='receive' and not c.finishedStream and c.tailRetryAt then
            if c.tailRequest and A.Sync.jobs[c.tailRequest.tag]==c.tailRequest then
                reason='askTail in local send queue';action='after submission'
            else
                reason=c.tailProgress and 'next batch fragment or streamEnd' or 'first batch or streamEnd'
                due=c.tailRetryAt;action='askTail if idle'
            end
        elseif c.secWait and c.secWait.at then
            due=c.secWait.at+15;action='section request'
        elseif c.checkRoot and c.checkAt then
            due=c.checkAt+(c.suffix and 5 or c.pullOnly and 6 or 12);action='confirmation check'
        elseif not c.remote and not c.suffix and c.openAt and not c.probeQueued then
            due=c.openAt+(c.transportAck and 18 or 8);action='fingerprint probe'
        end
    else
        for _,p in ipairs(r.order or {}) do
            local candidate=r.selected[p]
            if candidate and not candidate.started and not candidate.failed then
                if not candidate.after or candidate.after<=clock() then
                    return 'History queue: free; next peer eligible now'
                elseif not due or candidate.after<due then due=candidate.after;action='retry '..label(p) end
            end
        end
        reason=due and 'busy peer cooldown' or summary(r)
    end
    local nextTry=due and ('%s in %.1f s'):format(action,math.max(0,due-clock())) or action or 'event-driven'
    return ('History queue: %s | waiting for %s | next: %s'):format(peer and label(peer) or 'free',reason,nextTry)
end
function D.Live(r)
    local s=A.Sync;local fp=A.HistoryFingerprint.p;local job=A.FullHistory.worker;local diag=s.diag or {}
    local n=0;for p in pairs(r.peers) do if A.Versions.Allows(p) then n=n+1 end end
    local lines={
        ('%s %s | %s %s | %s'):format(r.mode,r.id,A.Compat.CharacterLabel(A.Compat.Actor()),A.version,D.Brief(r)),
        ('Discovery: guild send %s; first reply %s; compatible %d/%d; roster probes visited %d/%s'):format(ago(r.broadcastAt),ago(r.first),n,count(r.peers),math.max(0,(r.pos or 1)-1),r.probes and #r.probes or '?'),
        ('Local: history tick returned %s; guild bound %s; channel registered %s; roster rows %d; fingerprint %s'):format(ago(r.tickOK),tostring(s.bound==true and not s.inactive),tostring(not not s.registered),#(s.members or {}),not fp and 'not loaded' or fp.invalidKey and 'invalid' or fp.root and fp.root:sub(1,12) or ('building (unchecked %d; remaining blocks %d)'):format(count(fp.unknown),count(fp.dirty))),
        ('Queues: outbound %d raw / %d jobs; incoming assemblies %d; content checks %d; unknown roster senders %d; throttled %d times this run; last send failure %s'):format(#(s.queue or {}),count(s.jobs),count(s.rx),#(s.verifyQueue or {}),(diag.unknown or 0)-(r.unknownAtStart or 0),r.throttles or 0,r.sendFailure or 'none'),
        ('Transfer: %d received / %d sent records; %d bytes / %d packets with selected peers; last progress %s'):format(A.SyncTrace.Received(r),r.tx,r.bytes,r.parts,ago(r.usefulAt))
    }
    lines[#lines+1]=queueStatus(r)
    if r.trigger then lines[#lines+1]='Login sync trigger: '..r.trigger end
    if r.debug and not r.finalResult then
        local p=r.active or (r.mode=='login' and next(r.selected))
        if p then lines[#lines+1]=A.SyncTrace.Detail(r.selected[p],r.observed[p]) end
        lines[#lines+1]=A.SyncTrace.Total(r)
    end
    if job then lines[#lines+1]=('Local history audit: %d/%d'):format(job.i-1,#job.ids) end
    if r.fault then lines[#lines+1]='Last local error: '..r.fault..' ('..ago(r.faultAt)..')' end
    local keys={};for p in pairs(r.peers) do keys[#keys+1]=p end;table.sort(keys)
    for i=1,math.min(40,#keys) do
        local p=keys[i];local c=r.selected[p];local x=r.observed[p] or {}
        local state=not c and (A.Versions.Allows(p) and 'not selected' or 'not compatible') or c.failed and (c.failure or 'failed') or c.confirmedRoot and (fp and fp.root==c.confirmedRoot and 'fingerprint confirmed' or 'awaiting final comparison') or not c.started and r.order and 'queued' or c.same and 'matched' or c.fast and not c.openAt and not c.remote and 'waiting for local fingerprint' or c.pulled and not r.push and 'waiting for other partners' or A.SyncTrace.State(c,x) or x.wait or 'discovered'
        lines[#lines+1]=('%s %s | %s | last reply: %s (%s) | records sent/received/written: %d/%d/%d'):format(label(p),version(p),state,x.reply or 'discovery',ago(x.replyAt or x.found),x.sent or 0,c and A.SyncTrace.Received(r,c) or x.localIn or 0,x.localPut or 0)
    end
    if #keys>40 then lines[#lines+1]=('... %d more peers'):format(#keys-40) end
    return table.concat(lines,'\n')
end
function D.Snapshot(r,label)
    local cfg=ui();if cfg then cfg.syncRunSnapshot=label..':\n'..D.Live(r) end
end
local function qty(n)return n==nil and '?' or tostring(n) end
function D.End(r,p,ok,reason)
    local cfg=ui();if not cfg or (ok and not r.debug) then return end
    local x=p and D.Peer(r,p) or {};local at=clock()
    local lines={('%s %s | %s %s -> %s %s | %s at %s'):format(r.mode,r.id,A.Compat.CharacterLabel(A.Compat.Actor()),A.version,
        p and label(p) or '(discovery)',x.remote or '?',reason or (ok and 'complete' or 'partial'),delta(r,at))}
    if r.trigger then lines[#lines+1]='Login sync trigger: '..r.trigger end
    local c=p and r.selected[p]
    if r.debug then
        lines[#lines+1]=A.SyncTrace.Detail(c,x,ok)
        lines[#lines+1]=A.SyncTrace.Total(r)
    end
    if x.last then lines[#lines+1]='Last confirmed: '..x.last..' at '..delta(r,x.lastAt) end
    if x.reply then lines[#lines+1]='Last peer reply: '..x.reply..' at '..delta(r,x.replyAt) end
    local failure=A.Sync.projectError
    if not ok and failure and failure.epoch==A.FullHistory.epoch then lines[#lines+1]='Local history replay failed: '..failure.reason end
    if not ok and not (c and c.trace) and x.wait and x.wait~='local content check' then lines[#lines+1]='Waiting for: '..x.wait end
    if x.remoteState then lines[#lines+1]='Peer last reported: '..x.remoteState end
    if p then lines[#lines+1]=('Records: sent %s; peer received %s; peer wrote %s; locally received %s; locally wrote %s'):format(qty(x.sent),qty(x.peerIn),qty(x.peerPut),qty(c and A.SyncTrace.Received(r,c) or x.localIn),qty(x.localPut)) end
    if r.debug and p then
        local function at(v)return v and delta(r,v) or '-' end
        lines[#lines+1]=('Timeline: found %s; selected %s; discovery finished %s; fingerprint queued/sent/answered %s/%s/%s (%d sends); missing range known %s; first/last batch received %s/%s; first/last write %s/%s; longest write gap %.2fs'):format(at(x.found),at(x.selectedAt),at(r.discoveryDone),at(x.probeQueued),at(x.probeSent),at(x.answerAt),x.probes or 0,at(x.planAt),at(x.firstBatch),at(x.lastBatch),at(x.firstWrite),at(x.lastWrite),x.maxWriteGap or 0)
        if x.compareWhy then lines[#lines+1]='Comparison: '..x.compareWhy end
        for _,id in ipairs(x.attempts or {}) do
            local localTrace=traceRow('local',p,id,false)
            lines[#lines+1]='Fingerprint attempt '..id..': '..(localTrace and traceCodes[localTrace.code] or 'no reply recorded')
            if not ok then traceRow('failed',p,id,true) end
        end
        local route=A.Sync.routes and A.Sync.routes[p]
        if route then lines[#lines+1]='Roster key: '..p..' / whisper: '..route.address..
            (route.other and route.other~=route.address and ' / alternate sender: '..route.other or '') end
        lines[#lines+1]='Local transfer: '..perf(x.localStats)
        lines[#lines+1]='Peer transfer: '..perf(x.remoteStats)
    end
    local brief=table.concat(lines,'\n')
    if not ok then cfg.syncDebugFailure=brief end
    if r.debug then
        if x.steps and #x.steps>0 then lines[#lines+1]='Steps: '..table.concat(x.steps,' / ') end
        cfg.syncDebugReports=cfg.syncDebugReports or {};table.insert(cfg.syncDebugReports,1,table.concat(lines,'\n'));cfg.syncDebugReports[13]=nil
    end
end
function D.RaidChange(id,action,reason)
    if not id or not D.Enabled() then return end
    local cfg=ui()
    local rows=cfg.raidTransitions or {}
    cfg.raidTransitions=rows
    rows[#rows+1]=('%s | raid %.0f | %s | %s'):format(date('%Y-%m-%d %H:%M:%S',A.Compat.Now()),id,action,reason)
    if #rows>40 then table.remove(rows,1) end
end
function D.Text()
    local cfg=ui();if not cfg then return '' end
    local a={};if cfg.syncDebugFailure then a[#a+1]='Last incomplete sync:\n'..cfg.syncDebugFailure end
    for _,s in ipairs(cfg.syncDebugReports or {}) do
        if cfg.syncDebugFailure and s:sub(1,#cfg.syncDebugFailure)==cfg.syncDebugFailure then a[1]='Last incomplete sync:\n'..s
        else a[#a+1]=s end
    end
    if cfg.raidTransitions then a[#a+1]='Raid transitions:\n'..table.concat(cfg.raidTransitions,'\n') end
    if cfg.syncRunSnapshot then a[#a+1]=cfg.syncRunSnapshot end
    if A.Sync.firstWriteDepsMs then
        a[#a+1]=('First local write: collecting journal dependencies %.2f ms'):format(A.Sync.firstWriteDepsMs)
    end
    local inbound={}
    for p,c in pairs(A.FullHistory.watch or {}) do
        if #inbound>=40 then break end
        inbound[#inbound+1]=('%s %s | run %s | last request %s | %s | locally added %d, repaired %d'):format(label(p),version(p),c.run,ago(c.at),c.failed and (c.failure or 'failed') or c.auth and next(c.auth) and 'waiting for author' or c.check and 'final comparison' or c.reply and 'preparing summary' or 'waiting for next request',c.add or 0,c.repair or 0)
    end
    if D.Enabled() then
        if A.SyncTrace.review then table.insert(a,1,A.SyncTrace.review) end
        local n=0
        for p,c in pairs(A.FullHistory.watch or {}) do
            if n>=4 then break end
            if c.trace then inbound[#inbound+1]=label(p)..' '..version(p)..' / '..A.SyncTrace.Detail(c);n=n+1 end
        end
        for _,v in ipairs(A.SyncTrace.served or {}) do a[#a+1]=v end
    end
    local traces={}
    for _,x in ipairs(cfg.syncHandshakeLog or {}) do
        if x.scope==A.Sync.scope then
            if x.role=='serve' then
                local t=x.times or {};local function offset(v)return v and t.seen and ('%.2fs'):format(v-t.seen) or '-' end
                traces[#traces+1]=('Served %s / %s: %s (%d requests); queued / first / last fragment: %s / %s / %s'):format(label(x.peer),x.id,traceCodes[x.code] or '?',x.seen or 0,offset(t.queued),offset(t.firstChunk),offset(t.sent))
            elseif x.role=='failed' and x.remote then traces[#traces+1]='Previous attempt '..x.id..' / '..label(x.peer)..': peer reported '..traceCodes[x.remote]
            elseif x.role=='local' and (x.code=='unmatched' or x.code=='inactive' or x.code=='incompatible') then traces[#traces+1]='Ignored '..x.id..' / '..label(x.peer)..': '..traceCodes[x.code] end
        end
    end
    if #traces>0 then a[#a+1]='Fingerprint diagnostics:\n'..table.concat(traces,'\n') end
    local failure=A.Sync.projectError
    if failure and failure.epoch==A.FullHistory.epoch then a[#a+1]='Local history replay failed: '..failure.reason end
    if #inbound>0 then table.sort(inbound);table.insert(a,1,'Serving incoming sync:\n'..table.concat(inbound,'\n')) end
    if A.HistorySync.run then table.insert(a,1,'Current sync:\n'..D.Live(A.HistorySync.run)) end
    if D.Enabled() then
        a[#a+1]=A.Perf.LoginText()
        local sync=A.Sync
        local status=sync.bindStatus or (sync.bound and 'connected' or 'waiting')
        local profile=sync.suspended and '(paused)' or A.db.profile
        a[#a+1]=('Guild sync: %s | guild %s | realm %s | profile %s%s'):format(status,
            A.GuildProfiles.Guild() or '-',A.GuildProfiles.Realm()~='' and A.GuildProfiles.Realm() or '(empty)',
            profile,sync.profileNotice and (' | '..sync.profileNotice) or '')
        local storage=A.JournalStorage.run
        if storage and storage.done then
            a[#a+1]=('Local history: %d startup checks | %d legacy copies converted'):format(storage.i-1,storage.converted)
        end
        local u=A.HistorySections
        a[#a+1]=('Sections: %d cached, %d computed; raid archives built on request: %d'):format(u.hits or 0,u.built or 0,u.compressed or 0)
        a[#a+1]=A.MainDirectory.Debug()
        local s=A.Sync
        a[#a+1]=('Projection: %d incremental, %d full replays\n'):format(s.incrementalCount or 0,s.replayCount or 0)..table.concat(s.projections or {},'\n')
        if A.Gossip and A.Gossip.Detail then a[#a+1]=A.Gossip.Detail() end
        if D.events and #D.events>0 then a[#a+1]='Live journal (local):\n'..table.concat(D.events,'\n') end
    end
    return #a>0 and table.concat(a,'\n\n') or 'No sync reports yet. Enable Sync debug, then run Full history sync.'
end
