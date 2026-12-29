local _,A=...
-- Current identities are independent of EP/GP history. Old v5 envelopes
-- remain immutable. Seasonal display labels are never published as proof.
local N={};A.MainDirectory=N
local C,X,B,J=A.Compat,A.HistoryHash,A.Backup,A.Journal
local function clock()return GetTime and GetTime() or A.Sync.clock end
local function valid(s,n)return X.ValidHex(s,n) end
local function mark(k)local m=N.metrics;if m and not m[k] then m[k]=clock() end end
local function displayMark(m,source)
    if m then m.source=source end
end
local function overlayLinks(g,rows)
    for k,r in pairs(g.directoryLinks or {}) do
        if not (g.damaged or {})[r.entry.id] and (not rows[k] or J.Compare(rows[k].entry,r.entry)) then rows[k]=r end
    end
end
local function stamp(e)return {id=e.id,body={clock=e.body.clock,by=e.body.by}} end
function N.Keep(g,season)
    if not g or g.season~=season or not g.scope or not g.guild then return end
    local prev=g.mainLabels
    local rows={}
    if prev and prev.scope==g.scope and prev.season==season then
        for k,r in pairs(prev.rows) do if not (g.damaged or {})[r.entry.id] then rows[k]=r end end
    end
    local function ingest(id,e)
        if not e or e.id~=id or (g.damaged or {})[id] then return end
        local b=e.body
        if not b or b.g~=g.scope or b.season~=season or b.v~=5 or not (b.op and b.op.mainNotes) or type(b.clock)~='number' or type(b.by)~='string' then return end
        local revision=stamp(e)
        for key,v in pairs(b.op.mainNotes) do local k=C.RosterNameKey(key)
            if k and type(v)=='table' and (v.main==false or type(v.main)=='string') and (not rows[k] or J.Compare(rows[k].entry,e)) then
                rows[k]={value={main=v.main,guid=v.guid},entry=revision}
            end
        end
    end
    if g.displayMains then
        local seen={};for _,id in pairs(g.displayMains) do if not seen[id] then seen[id]=true;ingest(id,(g.entries or {})[id] or (g.noteProofs or {})[id]) end end
    else for id,e in pairs(g.entries or {}) do ingest(id,e) end;for id,e in pairs(g.noteProofs or {}) do ingest(id,e) end end
    overlayLinks(g,rows)
    return {scope=g.scope,season=season,rows=rows}
end
-- Keep only display names. An old revision must never take precedence over a
-- new Officer Note (including a removal), count as verified, or be advertised.
function N.SeasonLabels(g)
    local ok,cache=pcall(N.Keep,g,g.season)
    if not ok or not cache then return end
    local rows={}
    for key,r in pairs(cache.rows) do
        local v=type(r)=='table' and r.value
        if type(v)=='table' and type(v.main)=='string' then
            rows[key]={value={main=v.main,guid=v.guid},entry={id='',body={clock=0,by=''}}}
        end
    end
    return {scope=g.scope,season=A.season,rows=rows}
end
function N.Overlay(g,rows)
    overlayLinks(g,rows)
    local cached=g.mainLabels
    if cached and cached.scope==g.scope and cached.season==g.season then
        for k,r in pairs(cached.rows) do
            if not (g.damaged or {})[r.entry.id] and (not rows[k] or J.Compare(rows[k].entry,r.entry)) then rows[k]=r end
        end
    end
    if N.observedStore==g and N.observed then for k,r in pairs(N.observed) do rows[k]=r end end
end
function N.Observe(d,observed,pending)
    N.localStamp=nil
    local s=A.Sync
    if N.observed then N.observed=nil;N.observedStore=nil;N.pending=nil;s.displayView=nil end
    if not observed then return end
    mark('roster')
    if not pending and not A.LocalHistory.Recovery(d) then return end
    local g=d.guildSync;local guild=GetGuildInfo and C.Text((GetGuildInfo('player')))
    local realm=C.Text(GetNormalizedRealmName and GetNormalizedRealmName()) or C.Text(GetRealmName and GetRealmName()) or ''
    if not guild or not g or g.guild~=guild or g.scope~=guild..'\031'..realm or g.season~=A.season
        or not A.Access.CanEdit(d) then return end
    local temp={}
    for k,v in pairs(observed) do temp[k]={value={main=v.main,guid=v.guid},entry={id='',body={clock=9007199254740991,by=''}}} end
    -- Directly visible Officer Notes may be used locally while waiting.
    -- They are absent from snapshots, the on-disk directory and the journal.
    if pending then
        local complete=s.members and #s.members>0
        for _,row in ipairs(s.members or {}) do
            if not temp[C.RosterNameKey(row.name)] then complete=false;break end
        end
        if complete then N.localStamp=clock() end
        N.pending={}
        for _,r in pairs(temp) do if r.value.guid then N.pending[r.value.guid]=r end end
    end
    N.observed=temp;N.observedStore=d.guildSync;s.displayView=nil;displayMark(N.metrics,pending and 'local Officer Notes' or 'officer roster')
end
-- Directory revisions, not EP/GP journal entries. A request pins one peer's
-- snapshot. Compare revisions per character, including explicit clearances.
local function num(n,max)return type(n)=='number' and n>=0 and n%1==0 and n<=max end
local function text(s,n)return type(s)=='string' and #s>0 and #s<=n and not s:find('[%c|]') end
local function runID(s)return type(s)=='string' and #s<=40 and s:match('^%d+%-%d+%-%d+$') end
local function revision(v)return {id=v[4],body={clock=v[5],by=v[6]}} end
local function step()if A.HistorySync.CPU()>=N.deadline then coroutine.yield() end end
local function schedule(fn,owner)N.work[#N.work+1]={co=coroutine.create(fn),owner=owner} end
local function finish(r,why)
    if N.rx~=r then return end
    for tag,j in pairs(A.Sync.jobs) do if j.main9 and j.target==r.peer and j.mainRun==r.run then A.Sync.jobs[tag]=nil end end
    r.closed=true;N.metrics.wait=why;N.metrics.finish=clock();N.rx=nil
end
function N.PeerOffline(peer)
    local q=N.requests and N.requests[peer]
    if q then q.closed=true;N.requests[peer]=nil end
    if N.rx and N.rx.peer==peer then finish(N.rx,'incomplete: partner offline') end
end
function N.Work(stop)
    local task=table.remove(N.work,1);if not task or task.owner and task.owner.closed then return end
    if task.owner and task.owner.peer and not A.Sync.GuildPeer(task.owner.peer) then
        if task.owner==N.rx then finish(N.rx,'incomplete: membership unavailable') else task.owner.closed=true end
        return
    end
    N.deadline=stop or A.HistorySync.CPU()+1.3
    X.deadline=N.deadline;X.steps=0
    local ok,e=coroutine.resume(task.co);X.deadline=nil
    if not ok then
        if task.owner and task.owner==N.rx then finish(N.rx,'incomplete: invalid directory') end
        N.metrics.error='directory task failed'
    elseif coroutine.status(task.co)~='dead' then N.work[#N.work+1]=task end
end
function N.Changed()N.gen=(N.gen or 0)+1;N.cached=nil;N.checked={} end
function N.Unbind()
    N.io=nil;N.requests={};N.work={};N.rx=nil;N.rosterStamp=nil
    N.observed=nil;N.observedStore=nil;N.pending=nil;N.metrics=nil
    N.asked=false;N.rosterRetry=nil;N.Changed()
end
function N.Bind(io)
    N.pending=nil;N.localStamp=nil;N.announce=nil;N.beacon=nil;N.heard={};N.checked={};N.hintAt=nil
    N.io=io;N.serial=N.serial or 0;N.requests={};N.work={};N.rx=nil;N.rosterStamp=nil
    N.asked=false;N.cleanup=nil;N.rosterRetry=nil;N.seenRecords={};N.shown={};N.stamps={};N.Changed()
    N.metrics={start=clock(),tx=0,rx=0,txBytes=0,rxBytes=0,originals=0,applied=0,shown=0}
    if N.observedStore~=A.Sync.store then N.observed=nil;N.observedStore=nil end
end
function N.Visible(rows)
    local m=N.metrics;if not m then return end
    for _,r in ipairs(rows) do if not r.pending then for _,c in ipairs(r.characters or {}) do
        local k=c.character;if k and N.shown[k]~=r.main then
            if not N.shown[k] then m.shown=m.shown+1 end
            N.shown[k]=r.main;mark('ui');m.lastUI=clock()
        end
    end end end
end
function N.Verified(id,source)
    local m=N.metrics;if not m or N.seenRecords[id] then return end
    N.seenRecords[id]=true;m.originals=m.originals+1;displayMark(m,source)
end
local function countio(k,n)
    local m=N.metrics;if m then m[k]=m[k]+1;m[k..'Bytes']=m[k..'Bytes']+n end
end
function N.Sent(msg)if msg:sub(1,2)=='M9' then countio('tx',#msg) end end
function N.LivePart(n)countio('rx',n) end
function N.Part(peer,n,run)
    local r=N.rx;local q=N.requests[peer]
    if r and r.peer==peer and r.run==run then r.at=clock()
    elseif q and q.run==run then q.at=clock()
    else return false end
    countio('rx',n);return true
end
local function project(k,r)return {k,r.value.main,r.value.guid or false,r.entry.id,r.entry.body.clock,r.entry.body.by} end
local function rowHash(v)return X.Hash(B.Encode(v)):sub(1,32) end
local function rootOf(leaf)
    local keys={};for k in pairs(leaf) do keys[#keys+1]=k end;table.sort(keys)
    local pieces={'Redoubt M9',A.Sync.scope,tostring(A.season)}
    for _,k in ipairs(keys) do pieces[#pieces+1]=leaf[k];step() end
    return X.Hash(table.concat(pieces,'|')):sub(1,32),keys
end
local function snapshot()
    while not N.cached do
        local gen=N.gen;local leaf,values={},{};local active,count=0,0
        -- Copy row pointers before yielding: indexNotes can change the table between frames.
        local pinned={};for k,r in pairs(A.Sync.notes) do pinned[k]=r end
        local store=A.Sync.store
        local saved=store.mainDigests
        if type(saved)~='table' or saved.scope~=A.Sync.scope or saved.season~=A.season
            or type(saved.rows)~='table' then saved={rows={}} end
        local keep=saved.n~=nil and valid(saved.hash,32) and saved.check==B.Checksum(saved.hash)
        local disk={}
        for k,r in pairs(pinned) do
            local v=project(k,r);values[k]=v
            local stamp=N.stamps[k];local prev=saved.rows[k]
            if type(prev)=='table' and prev.id==v[4] and prev.main==v[2] and prev.guid==v[3]
                and prev.by==v[6] and prev.clock==v[5] and valid(prev.h,32) and prev.check==B.Checksum(k..prev.h) then
                stamp={ref=r,h=prev.h}
            else
                keep=false
                if not stamp or stamp.ref~=r then stamp={ref=r,h=rowHash(v)} end
            end
            N.stamps[k]=stamp
            disk[k]={id=v[4],main=v[2],guid=v[3],by=v[6],clock=v[5],h=stamp.h,check=B.Checksum(k..stamp.h)}
            leaf[k]=stamp.h;count=count+1;if v[2] then active=active+1 end;step()
        end
        local hash,keys
        if keep and count==saved.n then
            hash=saved.hash;keys={};for k in pairs(leaf) do keys[#keys+1]=k end;table.sort(keys)
        else hash,keys=rootOf(leaf) end
        if gen==N.gen and store==A.Sync.store then
            store.mainDigests={scope=A.Sync.scope,season=A.season,n=count,hash=hash,check=B.Checksum(hash),rows=disk}
            N.cached={hash=hash,keys=keys,v=values,h=leaf,n=count,active=active}
        end
    end
    return N.cached
end
local function send(k,q,p,tag)
    p.t='m9';p.k=k;p.run=q.run
    local j=N.io.packet(p,q.peer,k=='get' and -1 or 2,'M9:'..q.peer..':'..q.run..':'..tag)
    if j then j.main9=true;j.mainRun=q.run end
end
local function pages(q,k,items,extra)
    local total=math.max(1,math.ceil(#items/16))
    for page=1,total do
        local rows={};for j=(page-1)*16+1,math.min(page*16,#items) do rows[#rows+1]=items[j] end
        local wire=A.Wire.Encode(rows,step);local pack=A.HistoryBatch.Pack(wire,step)
        local body={page=page,pages=total,h=q.pin.hash}
        if #wire<=A.HistoryBatch.rawMax and #pack<=A.HistoryBatch.packedMax then body.z=pack;body.len=#wire else body.rows=rows end
        if extra then body.part=extra end
        send(k,q,body,k..':'..(extra or 0)..':'..page);step()
    end
end
-- A compact request is also a valid legacy full-directory request. Keep
-- pages bounded on both sides; a revision and author shared by many rows
-- use a single dictionary entry per page.
local function compressed(q,items)
    local blocks={}
    local function split(first,last)
        local rows={}
        for i=first,last do rows[#rows+1]=items[i] end
        local wire=A.Wire.Encode(rows,step,true)
        local packed=#wire<=24576 and A.Deflate:EncodeForPrint(A.Deflate:CompressDeflate(wire,{level=4},step))
        if packed and #packed<=6144 then
            blocks[#blocks+1]={z=packed,len=#wire,h=q.pin.hash}
        else
            local mid=math.floor((first+last)/2);assert(mid<last)
            split(first,mid);split(mid+1,last)
        end
        step()
    end
    for i=1,#items,160 do split(i,math.min(i+159,#items)) end
    for i,body in ipairs(blocks) do
        body.page=i;body.pages=#blocks
        send('bundle',q,body,'bundle:'..i);step()
    end
end
function N.Query(why,expected)
    if N.rx then return end
    N.asked=true;N.serial=N.serial+1
    local r={expectedRoot=expected,run=A.Sync.nonce..'-'..N.serial,start=clock(),offers={},at=clock()}
    N.rx=r;N.shown={};N.seenRecords={}
    N.metrics={start=clock(),tx=0,rx=0,txBytes=0,rxBytes=0,applied=0,shown=0,originals=0,wait='looking for a directory',source=why or 'login / reload'}
    schedule(function()
        local pin=snapshot();if r.closed then return end
        r.advertised=pin.hash;r.queryAt=clock();N.io.raw('M9?|'..r.run..'|'..pin.hash)
    end,r)
end
local function serverClock()return math.floor((GetServerTime and GetServerTime() or C.Now())*1000) end
local function checkData(v)
    return type(v)=='table' and text(v[1],200) and C.RosterNameKey(v[1])==v[1] and
        (v[2]==false or text(v[2],200) and v[2]==v[2]:match('^%s*(.-)%s*$')) and
        (v[3]==false or text(v[3],160)) and valid(v[4],64) and num(v[5],serverClock()+60000) and text(v[6],200)
end
-- A revision names one officer observation, with no writer sequence or
-- journal parents. Server time makes a restored clock advance independently
-- of old business events. Concurrent changes use the usual by/id tie break.
local function liveID(o)
    return X.Hash(B.Encode({'Redoubt directory',o.g,o.season,o.by,o.clock,o.rows}))
end
local function install(o,remote)
    local rev={id=o.id,body={clock=o.clock,by=o.by}}
    local changed=0
    for k,v in pairs(o.rows) do
        if N.io.apply(k,{value={main=v.main,guid=v.guid},entry=rev}) then changed=changed+1 end
    end
    if remote and changed>0 then
        local m=N.metrics;mark('first');m.last=clock();m.applied=m.applied+changed
        displayMark(m,'live officer directory')
        if A.Access.CanEdit(A.Sync.d) then A.Sync.notesScanned=nil;A.Sync.scanAt=clock()+1 end
    end
end
function N.Publish(rows)
    local s=A.Sync
    local o={t='m9',k='live',g=s.scope,season=A.season,by=C.FullNameKey(C.Actor()),
        clock=math.max(serverClock(),s.noteClock+1),rows=rows}
    local n=0;for _ in pairs(rows) do n=n+1 end
    if n<=32 then
        o.id=liveID(o)
        local job=N.io.packet(o,nil,1,'M9L:'..o.id)
        job.mainLive=true
    else
        -- A large import is pulled as a compact snapshot. Its individual
        -- values and root are verified incrementally by the existing M9 path.
        N.serial=N.serial+1
        o.id=X.Hash(B.Encode({'Redoubt directory snapshot',o.g,o.season,o.by,o.clock,s.nonce,N.serial,B.Checksum(B.Encode(rows))}))
    end
    install(o,false)
    N.announce=true;N.beacon=clock()+(n>32 and 0 or 12)
    N.metrics.source='local Officer Notes'
end
local function live(o,peer,ch,officer)
    if not officer or ch~='GUILD' or o.g~=A.Sync.scope or o.season~=A.season
        or not text(o.by,200) or C.RosterNameKey(o.by)~=C.RosterNameKey(peer)
        or not num(o.clock,serverClock()+60000) or not valid(o.id,64) or type(o.rows)~='table' then return end
    local n=0
    for k,v in pairs(o.rows) do
        n=n+1
        if n>32 or type(v)~='table' or v.guid==false or not checkData({k,v.main,v.guid or false,o.id,o.clock,o.by}) then return end
    end
    if n==0 then return end
    schedule(function()
        if liveID(o)~=o.id then return end
        local row=A.Sync.GuildPeer(peer)
        if row and C.WriterRank(row.rank) then install(o,true) end
    end,{peer=peer})
end
local function complete(r)
    if r.closed or r.completing or not r.ready or r.remaining~=0 then return end
    r.completing=true
    -- Verify the offered snapshot as a whole before exposing any of it.
    if rootOf(r.hashes)~=r.offer.hash then finish(r,'incomplete: directory fingerprint mismatch');return end
    if r.closed then return end
    for k,v in pairs(r.data) do
        local old=A.Sync.notes[k];if old and old.entry.id==v[4] and rowHash(project(k,old))~=r.hashes[k] then
            finish(r,'incomplete: conflicting revision');return
        end
        step()
    end
    if r.closed then return end
    local m=N.metrics
    for k,v in pairs(r.data) do
        if N.io.apply(k,{value={main=v[2],guid=v[3] or nil},entry=revision(v)}) then
            mark('first');m.last=clock();m.applied=m.applied+1
        end
    end
    N.checked[r.peer]=r.offer.hash
    finish(r,'complete')
    if A.Access.CanEdit(A.Sync.d) then A.Sync.notesScanned=nil;A.Sync.scanAt=clock()+1 end
end
local function postpone(root)
    if not N.announce and N.cached and N.cached.hash==root and A.Access.CanEdit(A.Sync.d) then
        N.beacon=clock()+90+math.random()*18
    end
end
function N.Raw(m,peer,rank,ch)
    if m:sub(1,2)~='M9' or m:sub(1,4)=='M9D|' or m:sub(1,4)=='M9L|' then return false end
    countio('rx',#m);local t=clock()
    local season,root=m:match('^M9~|(%d+)|(%x+)$')
    if root then
        if ch=='GUILD' and rank and tonumber(season)==A.season and valid(root,32) then
            N.heard[peer]=N.checked[peer]~=root and root or nil
            postpone(root)
        end
        return true
    end
    local run,h=m:match('^M9%?|(%d+%-%d+%-%d+)|(%x+)$')
    if ch=='GUILD' and runID(run) and valid(h,32) then
        local last=N.requests[peer];if last and (last.run==run or t-last.start<2) then return true end
        if last then
            last.closed=true
            for tag,j in pairs(A.Sync.jobs) do if j.main9 and j.target==peer and j.mainRun==last.run then A.Sync.jobs[tag]=nil end end
        end
        local q={run=run,peer=peer,at=t,start=t,parts={}};N.requests[peer]=q
        schedule(function()
            -- Refresh from the game only for a request, never from a network timer.
            if A.SyncRaid and A.Access.CanEdit(A.Sync.d) and (not N.rosterStamp or clock()-N.rosterStamp>3) then A.SyncRaid(false,true) end
            local pin=snapshot();if q.closed or not next(pin.v) or A.Sync.store.damaged then return end;q.pin=pin
            local fresh=N.rosterStamp and clock()-N.rosterStamp<=5 and not A.LocalHistory.Recovery(A.Sync.d)
            N.io.raw('M9!|'..run..'|'..pin.hash..'|'..pin.n..'|'..(fresh and '1' or '0'),peer)
        end,q)
    else
        local id,hash,n,f=m:match('^M9!|(%d+%-%d+%-%d+)|(%x+)|(%d+)|([01])$')
        local r=N.rx;n=tonumber(n)
        if ch=='WHISPER' and r and not r.peer and id==r.run and valid(hash,32) and n and n>=1 and n<=10000 then
            -- On a repair, prefer the announced snapshot over an earlier
            -- response from an officer who also missed the original update.
            local score=rank and hash==r.expectedRoot and 3 or rank and f=='1' and 2 or 1
            r.offers[peer]={hash=hash,n=n,score=score}
        end
    end
    return true
end
function N.Tick(ready)
    local t=clock()
    -- Recover a missed broadcast even if every EP/GP hash already matches.
    -- Only officers advertise, and a matching digest needs no response.
    if ready and (N.rosterStamp or N.announce) and t>=(N.beacon or 0) and A.Access.CanEdit(A.Sync.d) then
        N.beacon=t+90
        local due=N.beacon
        schedule(function()
            local pin=snapshot()
            if (N.beacon==due or N.announce) and (N.rosterStamp or N.announce) and pin.n>0 and A.Access.CanEdit(A.Sync.d) then
                N.announce=nil
                N.io.raw('M9~|'..A.season..'|'..pin.hash)
            end
        end)
    end
    if ready and N.asked and not N.rx and next(N.heard) and t>=(N.hintAt or 0) then
        local peer,root=next(N.heard);N.heard[peer]=nil;N.hintAt=t+1
        schedule(function()
            if snapshot().hash==root then N.checked[peer]=root;postpone(root)
            elseif not N.rx and N.checked[peer]~=root then
                N.hintAt=clock()+8;N.Query('directory changed',root)
            end
        end,{peer=peer})
    end
    if ready and not N.asked then
        local stamp=N.rosterStamp or N.localStamp
        if stamp and t-stamp<=5 and A.Access.CanEdit(A.Sync.d)
            and not A.LocalHistory.Recovery(A.Sync.d) and not A.Sync.store.damaged then
            N.asked=true;N.metrics.finish=t;N.metrics.wait='complete';N.metrics.source='local Officer Notes'
            N.metrics.roster=stamp
        else N.Query() end
    end
    local r=N.rx
    if r and not r.peer and r.queryAt then
        local best,chosen
        for p,o in pairs(r.offers) do
            if A.Sync.GuildPeer(p) and (not best or o.score>best.score or o.score==best.score and (o.n>best.n or o.n==best.n and p<chosen)) then best=o;chosen=p end
        end
        if best and (best.score==3 or not r.expectedRoot and best.score==2 or t-r.queryAt>=2.5) then
            r.peer=chosen;r.offer=best;r.at=t
            N.metrics.partner=chosen;N.metrics.expected=best.n;N.metrics.source=best.score>=2 and 'officer directory' or 'confirmed guild directory'
            schedule(function()
                local pin=snapshot();if r.closed then return end
                if best.hash==pin.hash then N.checked[chosen]=best.hash;finish(r,'same directory');return end
                r.empty=true;r.hashes={};r.data={};r.seen={};r.wanted={};r.remaining=0
                N.metrics.wait='receiving directory'
                send('get',r,{h=best.hash,empty=true,compact=1},'get')
            end,r)
        elseif t-r.queryAt>=10 then finish(r,'no compatible directory partner') end
    elseif r and (t-r.start>300 or r.peer and t-r.at>30) then finish(r,'incomplete: partner timed out') end
    if not N.cleanup or t>=N.cleanup then N.cleanup=t+10
        for p,q in pairs(N.requests) do if t-q.at>120 then q.closed=true;N.requests[p]=nil end end
    end
end
function N.Handle(o,peer,ch,officer)
    if o.k=='live' then return live(o,peer,ch,officer) end
    if ch~='WHISPER' or not runID(o.run) then return end
    local q=N.requests[peer];local r=N.rx
    if o.k=='get' or o.k=='need' then
        if not q or q.run~=o.run or not q.pin or o.h~=q.pin.hash then return end
        q.at=clock()
        if o.k=='get' then
            if q.sent or type(o.empty)~='boolean' then return end;q.sent=true
            schedule(function()
                local items={};for _,k in ipairs(q.pin.keys) do local v=q.pin.v[k]
                    items[#items+1]=o.empty and v or {k,v[4],v[5],v[6],q.pin.h[k]};step()
                end
                if o.empty and o.compact==1 then compressed(q,items)
                else pages(q,o.empty and 'data' or 'index',items) end
            end,q)
        else
            if not q.sent or not num(o.part,625) or o.part<1 or q.parts[o.part] or type(o.keys)~='table' or #o.keys>16 then return end
            q.parts[o.part]=true;schedule(function()
                local items={};for _,key in ipairs(o.keys) do if not q.pin.v[key] then return end;items[#items+1]=q.pin.v[key] end
                pages(q,'data',items,o.part)
            end,q)
        end
        return
    end
    if o.k=='bundle' then
        if not r or r.run~=o.run or r.peer~=peer or not r.hashes or o.h~=r.offer.hash or
            not num(o.pages,r.offer.n) or not num(o.page,o.pages) or o.page<1 or
            r.mode and r.mode~='bundle' or r.expected and r.expected~=o.pages or r.seen[o.page] then return end
        r.mode='bundle';r.expected=o.pages;r.seen[o.page]=true;r.at=clock()
        schedule(function()
            assert(type(o.z)=='string' and #o.z<=6144)
            local raw,extra=A.Deflate:InflateLimited(assert(A.Deflate:DecodeForPrint(o.z)),o.len)
            assert(raw and #raw==o.len and extra==0)
            local rows=A.Wire.Decode(raw,step)
            assert(type(rows)=='table' and #rows>0 and #rows<=160)
            for _,v in ipairs(rows) do
                assert(checkData(v) and not r.data[v[1]])
                r.data[v[1]]=v;r.hashes[v[1]]=rowHash(v);step()
            end
            r.n=(r.n or 0)+#rows;r.pages=(r.pages or 0)+1
            assert(r.n<=r.offer.n)
            if r.pages==r.expected then assert(r.n==r.offer.n);r.ready=true;complete(r) end
        end,r)
        return
    end
    if not r or r.mode=='bundle' or r.run~=o.run or r.peer~=peer or not r.hashes or o.h~=r.offer.hash or
        (o.k~='index' and o.k~='data') or not num(o.page,625) or not num(o.pages,625) or o.page<1 or o.page>o.pages then return end
    r.mode='legacy'
    local original=r.empty or o.k=='index'
    if (r.empty and o.k~='data') or (original and (o.part or o.pages~=math.ceil(r.offer.n/16))) or
        (not original and (not num(o.part,625) or o.pages~=1 or not r.needs or not r.needs[o.part])) then return end
    local token=o.k..':'..(o.part or 0)..':'..o.page;if r.seen[token] then return end;r.seen[token]=true;r.at=clock()
    schedule(function()
        local rows=o.rows or A.Wire.Decode(A.HistoryBatch.Unpack(o.z,o.len,step),step)
        assert(type(rows)=='table' and #rows>0 and #rows<=16)
        local keys={}
        for _,v in ipairs(rows) do
            if o.k=='data' then
                assert(checkData(v));local k=v[1];local h=rowHash(v)
                if r.empty then assert(not r.hashes[k]);r.hashes[k]=h
                else assert(r.wanted[k]==o.part and r.hashes[k]==h);r.remaining=r.remaining-1;r.wanted[k]=nil end
                r.data[k]=v
            else
                assert(type(v)=='table' and text(v[1],200) and valid(v[2],64) and num(v[3],9007199254740991) and text(v[4],200) and valid(v[5],32))
                local k=v[1];assert(not r.hashes[k]);r.hashes[k]=v[5]
                local old=A.Sync.notes[k];local rev={id=v[2],body={clock=v[3],by=v[4]}}
                if old and old.entry.id==v[2] then assert(rowHash(project(k,old))==v[5])
                elseif not old or J.Compare(old.entry,rev) then keys[#keys+1]=k;r.wanted[k]=o.page;r.remaining=r.remaining+1 end
            end
            step()
        end
        if #keys>0 then r.needs=r.needs or {};r.needs[o.page]=true;send('need',r,{h=r.offer.hash,part=o.page,keys=keys},'need'..o.page) end
        if original then
            r.n=(r.n or 0)+#rows;r.pages=(r.pages or 0)+1
            if r.pages==o.pages then assert(r.n==r.offer.n);r.ready=true end
        end
        complete(r)
    end,r)
end
function N.Debug()
    local m=N.metrics;if not m then return 'Main directory: '..(A.Sync.bindStatus or 'waiting for guild')..'.' end
    local function ms(x)return x and ('%.2fs'):format(x-m.start) or '-' end
    return ('Main directory: %s | source %s | partner %s | offered %s revisions; applied %d; first/last applied %s/%s; shown %d characters, first/last change %s/%s; finished %s | RX %d packets/%d B; TX %d packets/%d B%s'):format(
        m.wait or 'local lookup',m.source or '-',m.partner or '-',tostring(m.expected or '-'),m.applied,ms(m.first),ms(m.last),m.shown,ms(m.ui),ms(m.lastUI),ms(m.finish),m.rx,m.rxBytes,m.tx,m.txBytes,m.error and ' | '..m.error or N.pending and ' | waiting to publish until history is ready' or '')
end
return N
