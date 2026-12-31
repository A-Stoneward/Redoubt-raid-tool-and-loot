local _,A=...
-- 0.9.9 rejects custom attendance and GP quotes. Isolate that live channel,
-- but keep the Season 2 journal format, writer streams and fingerprints intact.
local S={prefix='RRT_J10S'..A.season,clock=0,serial=0};A.Sync=S
local B,C,M,J,X=A.Backup,A.Compat,A.Model,A.Journal,A.HistoryHash
local H,R,T=A.HistorySync,A.JournalStorage,A.SyncTrace
local io={};local N=A.MainDirectory;local directoryIO={}
local function currentEntry(e)
    return type(e)=='table' and type(e.body)=='table' and e.body.proto==9 and e.body.season==A.season
end
local function now()return GetTime and GetTime() or S.clock end
local function actor()return C.FullNameKey(C.Actor())end
local GP=A.GuildProfiles
local guild=GP.Guild
local function channel(g)return GP.Scope(g or S.guild) end
local function currentGuild()
    return S.bound and S.d==A.Data() and S.guild==guild() and S.scope==channel()
end
local function verifiedRoster()
    if not currentGuild() then return end
    if not S.members or now()-(S.rosterAt or 0)>5 then
        local rows,complete=C.SharedGuildMembers()
        if not complete then S.members=nil;return end
        S.UseRoster(rows)
    end
    return S.members
end
function S.GuildPeer(name)
    if not name or name=='' then return end
    local rows=verifiedRoster();if not rows then return end
    if S.guildMapRows~=rows then
        S.guildMapRows=rows;S.guildMap={}
        for _,r in ipairs(rows) do local k=C.RosterNameKey(r.name);if k then
            if S.guildMap[k]~=nil then S.guildMap[k]=false else S.guildMap[k]=r end
        end end
    end
    local k=C.RosterNameKey(name)
    if C.IsForever() and (not k or not k:find(' ',1,true)) then return end
    local row=k and S.guildMap[k]
    if row==nil and not C.IsForever() then row=C.ChatMember(name,rows) end
    return row or nil
end
local member=S.GuildPeer
function S.GroupPeer(r)
    if not r or r.otherGuild then return end
    local m=member(r.name)
    if m and (not r.guid or not m.guid or r.guid==m.guid) then return m end
end
-- RAID and PARTY include guests. Route group data through GUILD unless
-- every slot is positively identified; receivers still check group scope.
function S.GroupTransport(ch)
    if not ch or not currentGuild() then return nil end
    local n=GetNumGroupMembers and GetNumGroupMembers()
    if (issecretvalue and issecretvalue(n)) or not n or n<1 then return 'GUILD' end
    local rows=C.Roster()
    if #rows~=n then return 'GUILD' end
    for _,r in ipairs(rows) do if not S.GroupPeer(r) then return 'GUILD' end end
    return ch
end
-- Only freshly observed server rows enter the permission/peer cache.
function S.UseRoster(rows)
    if S.members==rows and S.firstRoster then return end
    S.members=rows;S.rosterAt=now();A.Versions.Roster(rows)
    if S.bound and not S.firstRoster and C.ChatMember(C.Actor(),rows) then
        S.firstRoster=true;S.lastHello=nil
    end
end
-- Only an unambiguous server roster match can create a route. The lookup key
-- never goes on the wire as the destination of a discovered partner.
function S.Address(peer)
    local k=peer and C.RosterNameKey(peer);local route=k and S.routes and S.routes[k]
    return route and route.address or peer
end
-- Delivery failures can arrive in system chat after the send API returns success.
local whisperPeers={}
local function stopWhispers(k)
    for tag,j in pairs(S.jobs or {}) do
        if j.target and C.RosterNameKey(S.Address(j.target))==k then S.jobs[tag]=nil end
    end
    local callbacks={}
    for i=#(S.queue or {}),1,-1 do
        local v=S.queue[i]
        if v.target and C.RosterNameKey(S.Address(v.target))==k then
            table.remove(S.queue,i)
            if v.done then callbacks[#callbacks+1]=v.done end
        end
    end
    N.PeerOffline(k)
    for i=#callbacks,1,-1 do callbacks[i](false) end
end
function S.WhisperAvailable(address,row)
    local k=C.RosterNameKey(address)
    local state=k and whisperPeers[k]
    if state and state.blocked then
        if row and row.online==false then state.sawOffline=true end
        if row and row.online and state.sawOffline or now()>=state.blocked then state.blocked=nil
        else return false end
    end
    return not row or row.online~=false or state and state.provenRow==row and now()-state.heard<5 or false
end
local function failedWhisper(message)
    message=C.Text(message)
    if not message then return end
    local fmt=C.Text(ERR_CHAT_PLAYER_NOT_FOUND_S) or "No player named '%s' is currently playing."
    local left,right=fmt:match('^(.-)%%s(.-)$')
    if not left or message:sub(1,#left)~=left or (#right>0 and message:sub(-#right)~=right) then return end
    local k=C.RosterNameKey(message:sub(#left+1,#message-#right))
    local state=k and whisperPeers[k]
    if state and state.sent and now()-state.sent<10 then
        state.blocked=now()+60;state.provenRow=nil;state.sawOffline=nil;state.sent=nil
        stopWhispers(k)
    end
end
local function seenRoute(k,address,handshake)
    local route=S.routes[k]
    if not route then route={address=address};S.routes[k]=route end
    -- At most one extra observed server spelling, never a lookup based on first name.
    if route.address~=address then route.other=handshake and route.address or address end
    if not route.handshake or handshake then
        route.address=address;route.handshake=handshake
    end
end
local function officer(row)return row and C.WriterRank(row.rank) end
local function report(err)
    local s=tostring(err)
    if H.run then H.run.fault=s:gsub('[%c|]',' '):sub(1,180);H.run.faultAt=now() end
    local key=s:find('script ran too long',1,true) and 'script ran too long' or s
    if S.lastError~=key or now()-(S.errorAt or 0)>90 then S.lastError=key;S.errorAt=now();A.Print('Guild sync: '..s)end
end
-- Independent of historical d.characters: older journals/backups contain
-- Public Note links, which are never evidence of a current officer identity.
local function checkNotes(rows)
    assert(type(rows)=='table','Invalid Main directory.')
    local n=0
    for key,v in pairs(rows) do
        n=n+1;assert(n<=2000 and type(key)=='string' and #key>0 and #key<=200 and not key:find('[%c|]')
            and type(v)=='table' and (v.guid==nil or (type(v.guid)=='string' and #v.guid>0 and #v.guid<=160 and not v.guid:find('[%c|]')))
            and (v.main==false or (type(v.main)=='string' and #v.main>0 and #v.main<=200 and not v.main:find('[%c|]')
            and v.main==v.main:match('^%s*(.-)%s*$'))),'Invalid Main directory entry.')
    end
end
-- Store only pointers to accepted originals, never a second copy of an Officer Note.
-- This index is local to the profile's guild/realm/season and never grants write authority.
local function rememberDisplay(key,id)
    local ix=S.buildDisplay or S.store.displayMains
    if ix then ix[key]=id end
    S.displayView=nil
end
local function releaseNote(id)
    S.noteRefs[id]=S.noteRefs[id]-1
    if S.noteRefs[id]==0 then
        S.noteRefs[id]=nil
        local proofs=S.buildProofs or S.store.noteProofs
        proofs[id]=nil
    end
end
local function indexNotes(e)
    local b=e.body;local rows=b.v==5 and b.op and b.op.mainNotes
    if not rows then return end
    for key,v in pairs(rows) do
        -- Normalize the lookup only. Preserve the original (including
        -- the trailing space produced by the 0.6.15 empty-realm spelling).
        key=C.RosterNameKey(key) or key
        local prev=S.notes[key]
        if not prev or J.Compare(prev.entry,e) or (prev.entry.id==e.id and not prev.entry.body.op) then
            local link=S.store.directoryLinks and S.store.directoryLinks[key]
            if link and (link.entry.id==e.id or J.Compare(link.entry,e)) then S.store.directoryLinks[key]=nil end
            if prev then releaseNote(prev.entry.id) end
            rememberDisplay(key,e.id);S.notes[key]={value=v,entry=e};S.noteRefs[e.id]=(S.noteRefs[e.id] or 0)+1
            N.Changed();S.notesByGUID=nil;S.noteClock=math.max(S.noteClock,b.clock)
        end
    end
end
-- A late directory snapshot must not reintroduce a superseded local note.
local function archivedNote(id)
    local old=A.db.noteRepairArchive and A.db.noteRepairArchive[id]
    return old and S.store.entries[old.replacement]
end
-- Only current character revisions are shared; a directory receipt is never a journal write.
local function applyLink(key,r)
    if archivedNote(r.entry.id) then return false end
    local old=S.notes[key]
    if old and not J.Compare(old.entry,r.entry) then return false end
    if old then releaseNote(old.entry.id) end
    S.notes[key]=r;S.noteRefs[r.entry.id]=(S.noteRefs[r.entry.id] or 0)+1
    S.noteClock=math.max(S.noteClock,r.entry.body.clock);S.notesByGUID=nil;S.displayView=nil
    N.Changed();return true
end
function S.Directory(d)
    if S.bound and S.d==d and S.guild==guild() and S.scope==channel() then
        if N.pending and N.observedStore==S.store and not A.LocalHistory.Recovery(d) and A.Access.CanEdit(d) then return N.observed end
        return S.notes
    end
end
-- UI only. Use existing 0.7.8 originals on the first upgrade; subsequent
-- cold starts dereference the saved IDs without replaying the EP/GP ledger.
function S.DisplayDirectory(d)

    local g=guild();local store=d.guildSync
    if not g or not store or store.guild~=g or store.scope~=channel(g) or
        store.season~=A.season or d.season~=A.season then return end
    local cached=S.displayView
    if cached and cached.store==store and cached.bad==store.damaged then return cached.rows end
    local rows,ids,seen={},{},{}
    local function ingest(id,e)
        if seen[id] or (store.damaged and store.damaged[id]) then return end
        seen[id]=true
        local b=type(e)=='table' and e.body
        if type(b)~='table' or e.id~=id or b.g~=store.scope or b.season~=store.season or b.v~=5
            or type(b.clock)~='number' or type(b.by)~='string' or type(b.op)~='table' or type(b.op.mainNotes)~='table' then return end
        for key,v in pairs(b.op.mainNotes) do
            local k=C.RosterNameKey(key)
            if k and type(v)=='table' and (v.main==false or type(v.main)=='string') then
                local old=rows[k]
                if not old or J.Compare(old.entry,e) then rows[k]={value=v,entry=e};ids[k]=id end
            end
        end
    end
    if type(store.displayMains)=='table' then
        for _,id in pairs(store.displayMains) do ingest(id,store.entries[id] or (store.noteProofs or {})[id]) end
    else
        for id,e in pairs(store.entries or {}) do if type(e)=='table' and type(e.body)=='table' and e.body.v==5 then ingest(id,e) end end
        for id,e in pairs(store.noteProofs or {}) do ingest(id,e) end
        store.displayMains=ids
    end
    N.Overlay(store,rows)
    local map={}
    for _,r in pairs(rows) do local guid=r.value.guid
        if guid and (not map[guid] or J.Compare(map[guid].entry,r.entry)) then map[guid]=r end
    end
    S.displayView={store=store,bad=store.damaged,rows=rows,guids=map};return rows
end
function S.DirectoryGUID(index,guid)
    if N.pending and index==N.observed and guid then return N.pending[guid] end
    if S.displayView and index==S.displayView.rows then return S.displayView.guids[guid] end
    if not guid or index~=S.notes then return end
    if not S.notesByGUID then
        local map={}
        for _,r in pairs(index) do
            local g=r.value.guid
            if g and (not map[g] or J.Compare(map[g].entry,r.entry)) then map[g]=r end
        end
        S.notesByGUID=map
    end
    return S.notesByGUID[guid]
end
-- Receipt and completeness are different: only a gap-free, hash-linked prefix
-- is advertised as a writer's head. Open receipts are durable, original records.
local function linked(env,heads,lookup)
    local b=env.body;local h=heads[b.pk]
    if b.seq~=(h and h.n+1 or 1) or b.deps[b.pk]~=(h and h.id or nil) then return false end
    for pk,id in pairs(b.deps) do
        local parent=lookup[id];local head=heads[pk]
        if not parent or parent.body.pk~=pk or parent.body.clock>=b.clock
            or (pk==b.pk and parent.body.seq~=b.seq-1)
            or not head or head.n<parent.body.seq then return false end
    end
    return true
end
local function closeGaps()
    local open=S.store.openReceipts;if not open then return end
    local advanced=true
    while advanced do
        advanced=false
        for id in pairs(open) do
            local e=S.store.entries[id]
            if e and linked(e,S.head,S.store.entries) then
                S.head[e.body.pk]={n=e.body.seq,id=id};open[id]=nil;advanced=true;S.digest=nil
                if S.held and S.held[id] then S.store.needsProjection=true;S.rebuildAt=now()+.45;S.tail=nil end
                if S.staged and next(S.staged) then S.applyAt=S.applyAt or now()+.15 end
            end
        end
    end
    if not next(open) then S.store.openReceipts=nil end
end
local function buildIndex(entries,damaged,head,step)
    local streams,headMap,high,maxClock,lastEntry,open={},{},{},0
    local skips={}
    local notes={}
    local eligible,valid={},true
    for id,e in pairs(entries)do
        if not (damaged and damaged[id]) then
        if step then step() end
        if e.body.v==5 then notes[#notes+1]=e end
        if not lastEntry or J.Compare(lastEntry,e)then lastEntry=e end
        local b=e.body;local t=streams[b.pk] or {};streams[b.pk]=t
        if b.op and b.op.decaySkip then A.DecayReminder.Index(skips,b) end
        -- A pre-1.0.5 client can relay profile decisions but cannot apply them.
        -- Its cached balances alone must not qualify as a complete projection.
        if head and b.op and b.op.profile and not S.profileCache then valid=false end
        if head and (t[b.seq] or b.seq<1 or b.seq%1~=0) then valid=false end
        t[b.seq]=id
        if not high[b.pk] or b.seq>high[b.pk].n then high[b.pk]={n=b.seq,id=id} end
        eligible[#eligible+1]=e
        maxClock=math.max(maxClock,b.clock)
        end
    end
    -- Reconstruct a real contiguous prefix even if a SavedVariables row vanished.
    local total=0
    if head then for _,h in pairs(high) do total=total+h.n end end
    if head and valid and total==#eligible and J.Equal(head,high) then
        headMap=head
    else
        head=nil
        eligible=J.OrderEntries(eligible,step)
        for _,e in ipairs(eligible) do
            if step then step() end
            if linked(e,headMap,entries) then headMap[e.body.pk]={n=e.body.seq,id=e.id}
            else open=open or {};open[e.id]=true end
        end
    end
    return {streams=streams,head=headMap,high=high,maxClock=maxClock,lastEntry=lastEntry,
        open=open,notes=notes,decaySkips=skips,cached=head~=nil}
end
local function resetIndex(head,step,prepared)
    local index=prepared or buildIndex(S.store.entries,S.store.damaged,head,step)
    local notes=index.notes
    -- Publish indexes only when every stream is ready. Cancelling a rebuild
    -- must never leave the next packet looking at half a writer sequence.
    S.streams,S.head,S.high=index.streams,index.head,index.high
    S.decaySkips=index.decaySkips
    S.maxClock,S.lastEntry,S.store.openReceipts=index.maxClock,index.lastEntry,index.open
    if S.displayView then S.displayChanged=true end
    -- Switching guilds can cancel this coroutine at any step. Publish the
    -- rebuilt display index and proofs together, once both are complete.
    S.buildDisplay={};S.buildProofs={};S.displayView=nil;N.Changed()
    S.notes={};S.noteRefs={};S.noteClock=0;S.notesByGUID=nil
    local proofs=S.store.noteProofs or {}
    S.noteGaps=nil
    for _,e in ipairs(notes) do
        if step then step() end
        indexNotes(e)
        local b=e.body
        local child=S.store.entries[index.streams[b.pk][b.seq+1]]
        local want=child and child.body.deps[b.pk]
        if want and want~=e.id and not S.store.entries[want] then
            S.noteGaps=S.noteGaps or {}
            S.noteGaps[e.id]={child=child}
        end
    end
    -- Same trust boundary as saved verified journal entries. Keep only the
    -- still-referenced, previously verified directory proofs outside the journal.
    for id,e in pairs(proofs) do
        if step then step() end
        if type(e)=='table' and type(e.body)=='table' and not S.store.entries[id] and e.id==id and e.body.v==5 and e.body.season==A.season and e.body.g==S.scope then
            indexNotes(e);if S.noteRefs[id] then S.buildProofs[id]=e end
        end
    end
    for k,r in pairs(S.store.directoryLinks or {}) do
        if step then step() end
        if not (S.store.damaged or {})[r.entry.id] then applyLink(k,r) end
    end
    S.store.displayMains,S.store.noteProofs=S.buildDisplay,S.buildProofs
    S.buildDisplay=nil;S.buildProofs=nil;S.displayView=nil
    S.digest=nil;S.historyOrder=nil
    return index.cached
end
-- Replay everything that is stored. A record whose own history is still
-- incomplete (an open receipt) is included only while the result stays a
-- valid state; otherwise it is held back until its predecessors arrive.
-- The outcome depends only on the set of stored records, never on arrival order.
-- WoW Lua cannot yield through pcall. resume protects each slice while
-- allowing the replay to retain its local state between frame budgets.
local function tryProject(entries,step)
    if not step then return pcall(J.Project,entries) end
    local worker=coroutine.create(function() return J.Project(entries,nil,step) end)
    while true do
        local ok,result=coroutine.resume(worker)
        if not ok or coroutine.status(worker)=='dead' then return ok,result end
        coroutine.yield()
    end
end
local function projectionLog(msg)
    local a=S.projections or {};S.projections=a
    if #a>=32 then table.remove(a,1) end
    a[#a+1]=msg
end
local function projectAll(entries,extra,step,reason)
    local started,t=H.CPU(),now()
    local set,held,n={},{},0
    local open=S.store.openReceipts or {}
    if next(open) and extra then
        local heads,waiting={},{}
        for pk,h in pairs(S.head) do heads[pk]=h end
        for id in pairs(open) do if entries[id] then waiting[#waiting+1]=entries[id] end end
        waiting[#waiting+1]=extra;open={}
        for _,e in ipairs(J.OrderEntries(waiting,step)) do
            if linked(e,heads,entries) then heads[e.body.pk]={n=e.body.seq,id=e.id}
            else open[e.id]=true end
        end
    end
    for id,e in pairs(entries) do
        if step then step('classify') end
        -- A standalone award can cross a gap. Changes needing missing context
        -- stay in the journal until the gap closes, never trial-replay each one.
        if open[id] and (J.HasDecay(e) or not J.Standalone(e) and e.body.v~=5) then
            held[id]=true
        else set[id]=e;n=n+1 end
    end
    if step then step('replay') end
    local ok,state=tryProject(set,step)
    S.replayCount=(S.replayCount or 0)+1
    if A.SyncDebug.Enabled() then projectionLog(('full replay: %s | %d records | %.2f ms | %s'):format(reason or 'startup',n,math.max(H.CPU()-started,(now()-t)*1000),ok and 'complete' or 'failed')) end
    if not ok then error(state,0) end
    return state,next(held) and held or nil
end
local function digest()if not S.digest then S.digest=X.Hash(B.Encode(S.head)):sub(1,32)end;return S.digest end
local function clearInbox(id)
    if S.store.deferredOriginals then S.store.deferredOriginals[id]=nil end
    if S.originalAsked then S.originalAsked[id]=nil end
    local box=S.store.inbox
    if box then box[id]=nil;if not next(box) then S.store.inbox=nil end end
end
local function put(env)
    A.SyncDebug.RecordEvent("written",env.id,env.body.by)
    local independent=S.independent and S.independent[env.id]
    if independent then S.independent[env.id]=nil end
    clearInbox(env.id);R.Remember(S.store,env);local b=env.body;S.store.entries[env.id]=env;A.FullHistory.Changed(env.id);indexNotes(env);S.store.noteProofs[env.id]=nil
    local t=S.streams[b.pk] or {};S.streams[b.pk]=t;t[b.seq]=env.id
    if not S.high[b.pk] or b.seq>S.high[b.pk].n then S.high[b.pk]={n=b.seq,id=env.id} end
    if independent then
        -- The transaction is committed. A separate history worker advances
        -- contiguous sync heads using local receipts only; no repair request.
        S.store.openReceipts=S.store.openReceipts or {};S.store.openReceipts[env.id]=true
        S.indexAt=S.indexAt or now()+.25
    elseif linked(env,S.head,S.store.entries) then S.head[b.pk]={n=b.seq,id=env.id};closeGaps()
    else S.store.openReceipts=S.store.openReceipts or {};S.store.openReceipts[env.id]=true end
    S.maxClock=math.max(S.maxClock,b.clock);S.digest=nil
    if not S.lastEntry or J.Compare(S.lastEntry,env) then S.lastEntry=env end
    if S.historyOrder then
        local tail=S.historyOrder[#S.historyOrder]
        if not tail or J.Compare(tail,env) then S.historyOrder[#S.historyOrder+1]=env else S.historyOrder=nil end
    end
end
-- Keep evidence outside the portable live database. Only the explicit Export
-- review action reads it; a journal projection, restore or relay never signs it.
local function archive(d,why,step)
    local r=S.store.reviewCopies or {};S.store.reviewCopies=r
    local profile=B.Profile(d)
    for _,copy in ipairs(r) do if J.Equal(copy.data,profile) then return end end
    r[#r+1]={at=C.Now(),reason=why,data=M.Copy(profile,step)}
    A.Print('Guild sync: '..why..' Local copy kept in Export > Review copy. Guild history continues syncing.')
end
local function localBidsFor(d,verified)
    -- Bids are local until close. An unrelated guild award can rebuild every
    -- session while this ML is taking bids. Keep only the live owner's inputs;
    -- canonical history and the diff baseline must remain unmodified.
    local localBids={}
    for id,new in pairs(verified.lootSessions or {}) do
        local old=d.lootSessions and d.lootSessions[id]
        if old and new.status=='bidding' and old.status=='bidding' and old.raid==new.raid and old.guid==new.guid
            and actor()==C.FullNameKey(old.owner) and old.owner==new.owner and old.handoff==new.handoff then
            localBids[id]=old
        end
    end
    if d.activeRaid then for id,s in pairs(A.Loot.CurrentSessions(d)) do
        if s.transient and actor()==C.FullNameKey(s.owner) and not (verified.lootSessions or {})[id] then localBids[id]=s end
    end end
    return localBids
end
local function keepLocalBids(d,localBids)
    for id,old in pairs(localBids) do local s=(d.lootSessions or {})[id]
        if old.transient then
            local r=d.raids[old.raid]
            if r and not r.finish then
                d.lootSessions=d.lootSessions or {};d.lootSessions[id]=old
                d.nextLootID=math.max(d.nextLootID or 1,id+1)
            end
        else
            s.bids=old.bids;s.bidSnapshot=old.bidSnapshot;s.waitingBids=old.waitingBids;s.osBids=old.osBids
            s.bidKinds=old.bidKinds;s.minorBids=old.minorBids
        end
    end
end
local function adopt(d,verified,step)
    local bids=localBidsFor(d,verified);S.eventIndex=nil;local base=J.State(verified,step);J.AddSetup(verified,d.pendingSetup);local meta=J.Meta(verified,step)
    J.Apply(d,verified);S.canonical=base;S.meta=meta;S.count=#d.ledger;S.touched={};keepLocalBids(d,bids)
end
-- Only the persisted projection can have passed through SavedVariables' decimal
-- representation. Keep this one-way comparison outside all journal/wire checks.
local function savedNumberMatches(saved,exact)
    return type(saved)=='number' and type(exact)=='number'
        and saved==tonumber(('%.16g'):format(exact))
end
local function balanceMatches(saved,exact)
    if type(saved)~='number' or type(exact)~='number' then return false end
    -- Compare endpoints directly: subtracting two nearby doubles can turn a
    -- change of exactly one cent into 0.00999999999999.
    if not (saved>exact-.01 and saved<exact+.01) then return false end
    if math.abs(exact-saved)<.01-math.max(1,math.abs(exact),math.abs(saved))*2^-51 then return true end
    -- At the boundary, compare decimal inputs on their common integer grid.
    -- Stop before doubles lose integer precision.
    local scale=100
    while math.max(math.abs(saved),math.abs(exact))*scale<2^52 do
        local a,b=math.floor(saved*scale+.5),math.floor(exact*scale+.5)
        if a/scale==saved and b/scale==exact then return math.abs(a-b)<scale/100 end
        scale=scale*10
    end
    return math.abs(saved-exact)<.01
end
local function mismatch(d,verified,step)
    if #d.ledger~=#verified.ledger then return T.Review(('row count %d -> %d'):format(#d.ledger,#verified.ledger)) end
    local corrections={}
    local function compare(target,key,exact,matches)
        if J.Equal(target[key],exact) then return true end
        if not matches or not matches(target[key],exact) then return false end
        corrections[#corrections+1]={target,key,exact}
        return true
    end
    for i,row in ipairs(d.ledger) do
        if step then step() end
        local ref=verified.ledger[i]
        if not J.Equal(row,ref) then
            local points=ref.kind=='points' or ref.kind=='loot'
            for key in pairs(row) do
                local matches=points and ((key=='before' or key=='after') and balanceMatches or key=='delta' and savedNumberMatches)
                if not compare(row,key,ref[key],matches) then return T.Difference(d.ledger,verified.ledger,i) end
            end
            for key in pairs(ref) do if row[key]==nil then return T.Difference(d.ledger,verified.ledger,i) end end
        end
    end
    for k,p in pairs(d.players) do
        local v=verified.players[k]
        if not compare(p,'ep',v and v.ep or 0,savedNumberMatches) or not compare(p,'gp',v and v.gp or 50,savedNumberMatches) then return T.Balance(k,p,v) end
    end
    for k,p in pairs(verified.players)do if not d.players[k] and (p.ep~=0 or p.gp~=50) then return T.Balance(k,nil,p) end end
    -- Preserve the untouched original for archive() if any later check differs.
    for _,patch in ipairs(corrections) do patch[1][patch[2]]=patch[3] end
    return false
end
-- Stop every consumer of the previous profile before publishing the next
-- one. No logout flush here: the live guild may already be different.
local function detach()
    local old=A.Data()
    S.inactive=true;S.bound=false
    H.Reset(io)
    H.loginConsumed=nil;H.loginWanted=nil;H.lines=nil
    A.Versions.Reset(nil);A.HistoryFingerprint.p=nil
    A.Startup.running=nil;R.run=nil
    N.Unbind()
    S.outPending=false;S.queue={};S.jobs={};S.rx={};S.rxBytes=0
    S.verifying={};S.verifyQueue={};S.projectJob=nil;S.projectError=nil
    S.early=nil;S.loadingJob=nil;S.loadingStore=nil;S.loadPhase=nil
    S.members=nil;S.guildMapRows=nil;S.guildMap=nil;S.firstRoster=nil;S.own=nil
    S.lastHello=nil;S.notesScanned=nil;S.rankRetry=nil;S.notes=nil;S.displayView=nil
    S.buildDisplay=nil;S.buildProofs=nil;S.notesByGUID=nil;S.noteRefs=nil
    S.canonical=nil;S.meta=nil;S.head=nil;S.high=nil;S.streams=nil;S.lastEntry=nil
    S.pending={};S.staged={};S.awardRepeat={};S.eventIndex=nil;S.held=nil
    S.profileNotice=nil;T.review=nil;T.served=nil
    S.displayChanged=nil;S.rebuildAt=nil;S.rebuildReason=nil;S.applyAt=nil
    S.startupMode=nil;S.startupMs=nil;S.dirty=false;S.created={};S.routes={};whisperPeers={}
    S.d=nil;S.store=nil;S.guild=nil;S.scope=nil;S.noteForks=nil
    S.selectedDB=nil;S.selectedScope=nil;S.resumeReview=nil
    S.nonce=tostring(C.Now())..'-'..tostring(math.random(1,99999999))
    S.projections={};S.replayCount=0;S.incrementalCount=0
    A.currentRaidMembers=nil;A.currentGuildMembers=nil;A.guildComplete=false
    C.InvalidateRoster();C.guildRequestedAt=nil
    if A.Group and A.Group.ProfileChanged then A.Group.ProfileChanged(old) end
end

function S.SelectGuild()
    local db=A.db;if not db then return end
    local g,scope,wait=GP.Current(now())
    if not g then
        S.bindStatus=wait
        if not S.suspended then
            if S.selectedDB then
                S.suspendedLogin=S.resumeReview or {scope=S.selectedScope,db=S.selectedDB,wanted=H.loginWanted,
                    consumed=H.loginConsumed,reviewed=H.reviewed,retry=H.retryReview,
                    interrupted=H.run and H.run.mode=='login'}
                detach()
            end
            S.suspended=true;S.guest=M.New();S.refreshProfile=true
        end
        return
    end
    local current=db.profiles[db.profile]
    if S.conflict and S.conflict.db==current and S.conflict.scope==scope then
        S.bindStatus=S.conflict.reason
        return
    end
    S.conflict=nil
    if S.selectedScope==scope and S.selectedDB==current then return g,scope end
    local name=GP.Choose(db,g,scope)
    local prior=S.suspendedLogin
    local sameBinding=prior and prior.scope==scope and prior.db==db.profiles[name]
    local switched=name~=db.profile or (prior and not sameBinding) or (S.selectedScope and S.selectedScope~=scope)
    local changed=S.selectedDB or S.suspended
    if changed then
        local wanted=H.loginWanted
        detach()
        H.loginWanted=wanted
    end
    if sameBinding then
        S.resumeReview=prior
        H.loginWanted=prior.wanted or H.loginWanted
        if prior.interrupted then H.loginWanted='resume interrupted login sync' end
        if not H.loginWanted then H.loginConsumed=prior.consumed;H.login=prior.consumed end
    end
    S.suspended=nil;S.guest=nil;S.suspendedLogin=nil
    db.profile=name
    local d=db.profiles[name]
    S.selectedDB=d;S.selectedScope=scope
    if not d.guildSync then d.guildSync={v=3,season=A.season,guild=g,scope=scope,entries={}} end
    if switched then
        H.loginConsumed=nil;H.loginWanted='guild or guild profile changed'
        local was=current.guildSync and current.guildSync.guild
        S.profileNotice=was and was~=g and ('switched from '..was..' to '..g) or ('selected profile for '..g)
    end
    if changed or switched then S.refreshProfile=true end
    S.bindStatus='loading guild profile'
    return g,scope
end

local function bind(g,scope,d,step)
    local old=d.guildSync
    if d.season~=A.season or old.season~=A.season or old.v~=3 then
        S.bindStatus='incompatible guild profile or season';return false
    end
    if old.guild~=g or (old.scope and old.scope~=scope) then
        S.bindStatus='stored guild or realm conflict';return false
    end
    if S.d~=d or S.scope~=scope or not S.bound then
        if C.Actor()=='local' then return false end
        S.bound=false
        S.d=d;S.guild=g;S.scope=scope
        S.store=d.guildSync;T.review=nil;T.served=nil
        if S.loadingStore~=S.store then
            S.loadingStore=S.store;S.loadingAt=now();S.loadingCPU=H.CPU()
            S.projections={};S.replayCount=0;S.incrementalCount=0
        end
        S.loadPhase='guild check'
        for id,env in pairs(S.store.entries) do
            step()
            local body=type(env)=='table' and env.body
            if type(body)=='table' and type(body.g)=='string' and body.g~=scope then
                S.bindStatus='stored history belongs to another guild or realm';return false
            end
        end
        S.loadPhase='saved numbers'
        local storage=R.Load(d,step)
        if not storage.done then
            S.loadPhase='repair'
            while not R.Ready(d) do coroutine.yield() end
        end
        -- The old signature was outside the hashed body. Never rewrite body,
        -- ID, sequence, dependencies, author or balances during this migration.
        if not S.store.contentOnly then
            for _,e in pairs(S.store.entries) do if type(e)=='table' then e.sig=nil end end
            for _,e in pairs(S.store.noteProofs or {}) do if type(e)=='table' then e.sig=nil end end
            S.store.certs=nil;S.store.seals=nil;S.store.historyFingerprint=nil
            S.store.contentOnly=true
        end
        S.loadPhase='receipts'
        for id,env in pairs(S.store.entries)do
            step()
            if type(env)~='table' or env.id~=id or type(env.body)~='table' or not X.ValidHex(env.body.pk,64)
                or type(env.body.clock)~='number' or type(env.body.seq)~='number' or type(env.body.by)~='string' or type(env.body.deps)~='table' then
                S.store.damaged=S.store.damaged or {};S.store.damaged[id]=true
            elseif not currentEntry(env) then S.bindStatus='incompatible history entry';return false
            elseif not (S.store.damaged and S.store.damaged[id]) and env.body.g~=scope then
                S.bindStatus='stored history belongs to another guild or realm';return false
            end
        end
        S.store.scope=scope
        S.eventIndex=nil;S.held=nil
        A.HistoryFingerprint.Attach(S.store,nil,step)
        S.profileCache=type(S.store.startup)=='table' and S.store.startup.profileRules==1
        S.loadPhase='local cache'
        local cacheJob=coroutine.create(function() return A.Startup.Restore(d,R.run,step) end)
        local restored,ref,head,patch
        repeat
            restored,ref,head,patch=coroutine.resume(cacheJob)
            if coroutine.status(cacheJob)~='dead' then coroutine.yield() end
        until coroutine.status(cacheJob)=='dead'
        if not restored then ref,head=nil,nil end
        S.loadPhase='writer index'
        local fast=resetIndex(head,step)
        if fast then
            -- A restored snapshot is private: keep live writes independent of it.
            for i in pairs(patch) do
                if type(i)=='number' then d.ledger[i]=M.Copy(ref.ledger[i]) end
            end
            for key in pairs(patch.state) do
                if key=='raids' then
                    for id in pairs(patch.state.raids) do
                        local old=d.raids[id];local raid=M.Copy(ref.raids[id])
                        raid.members,raid.participants,raid.breakUntil=old.members,old.participants,old.breakUntil
                        d.raids[id]=raid
                    end
                else d[key]=M.Copy(ref[key]) end
            end
        else ref=nil;M.RepairRaidEnds(d,step) end
        A.db.journalIdentities=nil;A.db.journalTrust=nil
        -- Without a clean local receipt always reconstruct from the original entries.
        if d.pendingSetup then for _,env in pairs(S.store.entries)do
            if type(env)=='table' and type(env.body)=='table' and type(env.body.op)=='table' and env.body.op.restore then d.pendingSetup=nil;break end
        end end
        S.loadPhase='projection'
        if not fast and not S.store.damaged and next(S.store.entries) then
            local worker=coroutine.create(function() return projectAll(S.store.entries,nil,step,'startup') end)
            local ok,state,held
            repeat
                ok,state,held=coroutine.resume(worker)
                if coroutine.status(worker)~='dead' then coroutine.yield() end
            until coroutine.status(worker)=='dead'
            if ok then ref=state;S.held=held;if not S.store.openReceipts then S.store.needsProjection=nil end else S.store.needsProjection=true end
        end
        ref=ref or ((S.store.damaged or S.store.needsProjection) and J.State(d,step)) or M.New()
        S.touched=nil;S.created={};S.count=#ref.ledger;S.canonical=ref
        local visible=fast and ref or J.State(ref,step);J.AddSetup(visible,d.pendingSetup);S.meta=J.Meta(visible,step)
        if S.store.damaged then
            -- Keep the local view read-only until exact original records are available.
        elseif S.store.legacy or S.store.restore then
            -- Preserve old unsigned installations for an explicit officer restore.
            -- Do not silently mint a signed baseline under the first officer to log in.
            archive(d,'Unsigned legacy profile or pending restore.',step);S.store.legacy=nil;S.store.restore=nil;adopt(d,ref,step)
        elseif not fast and mismatch(d,ref,step) then
            archive(d,'Local history differs from the history journal.',step);adopt(d,ref,step)
        elseif not fast and not J.Equal(d.retired,ref.retired) then
            adopt(d,ref,step)
        elseif R.run and (R.run.fixed>0 or R.run.restored>0) and not J.Equal(d.lootSessions,visible.lootSessions) then
            -- Correct frozen PR in the materialized view too. No new ledger events.
            d.lootSessions=M.Copy(visible.lootSessions);d.rules=M.Copy(visible.rules)
        elseif not J.Equal(d.rules,visible.rules) then
            -- Settings are shared: a stale local field is not an officer edit.
            -- Keep migration defaults only until a shared rule set supersedes them.
            d.rules=M.Copy(visible.rules)
        end
        S.dirty=true;S.needBoss84={};S.bossReply84={};S.bossReplyID84={};S.routes={};whisperPeers={};S.outPending=false;S.queue={};S.jobs={};S.rx={};S.rxBytes=0;S.liveSent={};S.liveFinished={};S.repairRate={};S.repairAt=nil;S.staged={};S.pending={};S.remote={};S.asked={};S.manifests={};S.timers={}
        S.notesScanned=nil;S.scanAt=nil;S.lastHello=nil;S.members=nil;S.own=nil;S.busy=nil
        S.noteRefresh=nil;S.firstRoster=nil;S.manualAt=nil
        S.historyRun=nil;S.historyAt=nil;S.historyIdle=nil;S.historyLast=nil;S.historyNext=1;S.historyManual=nil
        S.indexAt=nil;S.independent={};S.inboxCheck=0;S.firstWriteDepsMs=nil;S.nextOriginal=0;S.originalAsked={};S.gapSent={};S.inboxReplay={}
        for id in pairs(S.store.inbox or {}) do S.inboxReplay[#S.inboxReplay+1]=id end
        S.echo={};S.echoAt=nil;S.echoJob=nil;S.seedRecent=true
        S.liveTail=nil;S.liveEcho=nil;S.liveSeen={};S.liveKeys={}
        S.awardRepeat={};if A.AwardDisplay then A.AwardDisplay.Prune(d) end
        S.projectJob=nil;S.projectError=nil;S.verifying={};S.verifyQueue={};S.noteForks={};H.Reset(io);A.Versions.Reset(scope)
        if S.resumeReview then
            H.reviewed=S.resumeReview.reviewed;H.retryReview=S.resumeReview.retry;S.resumeReview=nil
        end
        S.startupMode=fast and 'cached' or 'replay';S.startupMs=math.max(H.CPU()-S.loadingCPU,1000*(now()-S.loadingAt))
        S.loadingStore=nil;S.tail=nil;S.transfer=nil;S.retries={};S.blocked={};S.pendingLive=nil
        S.verifyPeak=nil;S.verifyCPU=nil;S.diag={tx=0,rx=0,unknown=0,parts=0};S.bound=true;S.bindStatus=nil;N.Bind(directoryIO);if A.Group then A.Group.RefreshBinding(d) end
    end
    return true
end
-- A cold startup (migration, unclean logout, repair) gets the same bounded
-- worker as a network replay. Do not start it over at every roster callback.
function S.Bind()
    local g,scope=S.SelectGuild()
    if not g then return false end
    local d=A.Data()
    if not d then return false end
    if S.bound and S.d==d and S.guild==g and S.scope==scope and d.season==A.season
        and S.store==d.guildSync and S.store.guild==S.guild and S.store.scope==S.scope then return true end
    local j=S.loadingJob
    if not j or j.d~=d or j.scope~=scope then
        j={d=d,scope=scope};S.loadingJob=j
        j.co=coroutine.create(function()
            return bind(g,scope,d,function() if H.CPU()>=j.stop then coroutine.yield() end end)
        end)
    elseif coroutine.status(j.co)=='running' or coroutine.status(j.co)=='normal' then return false end
    local from=H.CPU()
    j.stop=S.frameStop or from+1.3
    if j.stop<=from then return false end
    local ok,result=coroutine.resume(j.co)
    A.Perf.Sample(S.loadPhase or 'bind',from)
    if coroutine.status(j.co)~='dead' then return false end
    S.loadingJob=nil
    S.early=ok and result and j.early or nil
    if not ok then error(result,0) end
    if not result and S.bindStatus and S.bindStatus~='loading guild profile' then
        -- Quarantine contradictory metadata without modifying the saved
        -- profile or repeatedly scanning a rejected journal each frame.
        S.conflict={db=d,scope=scope,reason=S.bindStatus}
        detach()
        S.suspended=true;S.guest=M.New();S.refreshProfile=true
    end
    return result
end
function S.Authored(d,e)
    if d==S.d and S.bound and C.FullNameKey(e.actor)==actor() then S.created[e.id]=e end
end
function S.TouchLoot(d,id)
    if S.d==d and S.touched and id then S.touched[id]=true end
end
function S.Dirty(d)
    if A.db and d==A.Data() then S.dirty=true end
end
-- SavedVariables can be rolled back together with their last writer ID.
-- Only continue a stream this session owns and whose exact tip we still have.
-- Reading, joining and reloading alone never create a journal stream.
local function writer()
    local by=actor();local own=S.own
    if own and own.by==by then
        local head=S.high[own.pk]
        if (head and head.id or nil)==own.tip and (not head or S.store.entries[head.id]) then return own end
    end
    local ids=A.db.historyWriterStreams or {};A.db.historyWriterStreams=ids
    local key=channel()..'\031protocol9\031'..by
    local used={}
    for pk in pairs(S.streams) do used[pk:sub(1,8)]=true end
    if X.ValidHex(ids[key],64) then used[ids[key]:sub(1,8)]=true end
    local guid=C.UnitGUID('player') or ''
    local pk,attempt=nil,0
    repeat
        attempt=attempt+1
        pk=X.Hash(B.Encode({'writer stream 2',key,A.season,guid,C.Now(),now(),S.nonce or '',
            tostring({}),math.random(1,99999999),attempt}))
    until not used[pk:sub(1,8)] and pk:sub(1,8)~=guid:sub(-8):lower()
    ids[key]=pk
    S.own={pk=pk,by=by,tag=tonumber(pk:sub(1,8),16)}
    return S.own
end
function S.WriterTag(d)
    if S.bound and d==S.d then return writer().tag end
end
local function raw(message,target,done)
    S.queue[#S.queue+1]={m=message,target=target,done=done};S.outPending=true
end
-- Paced chunk jobs. Live awards take precedence over a historical download.
local function packet(obj,target,priority,tag,encoded)
    local history=obj.t=='fa' or obj.t=='entry' or obj.t=='award1' or obj.t=='hq' or obj.t=='hr' or obj.t=='hm' or obj.t=='hd' or obj.t=='hx'
    if history and target and not A.Versions.Allows(target) and not (tag and tag:sub(1,9)=='K4repair:') then return end
    if tag and S.jobs[tag] then
        local job=S.jobs[tag];job.priority=math.min(job.priority,priority or 2);return job
    end
    obj.season=A.season
    local compact=target and A.Versions.Compact(target) and (obj.t=='fa' or obj.t=='entry')
    local packed,legacyTargets
    if not encoded and not target and obj.t=='entry' and A.Versions.Live84() then
        local ok,result=pcall(A.Compact84.Live,obj.e,obj.trace);if ok and result then
            local _,candidates=A.Versions.LiveRoute()
            if candidates and #candidates>0 then
                local old=A.Wire.Encode(obj);local yes,list=A.Versions.LiveRoute(#result+3,#old+24*math.ceil(#old/178))
                if yes then packed=result;legacyTargets=list else encoded=old end
            else packed=result end
        end
    end
    local direct=packed and #packed+3<=255 and ('K4|'..packed)
    -- Multipart compact entries use the existing fragment repair protocol.
    local bulk=obj.t=='fa' and obj.k=='batch' and obj.b85 and A.Versions.Events85(target) and
        ('~85|'..obj.token..'|'..obj.len..'|'..(obj.pt or 0)..'|'..obj.b85)
    local s=bulk or packed and (direct and packed or ('~4'..A.Deflate:EncodeForPrint(A.Deflate:DecodeForWoWAddonChannel(packed)))) or encoded or A.Wire.Encode(obj,nil,compact)
    assert(#s<=12*1024*1024,'Journal packet too large.')
    S.serial=S.serial+1
    local scoped=obj.t=='fa' and target and A.Versions.Scoped(target)
    local width=compact and (scoped and math.min(220,255-#('H9|'..obj.run..'|'..obj.side..'|'..S.serial)-14) or 205) or 178
    local job={direct=direct or nil,width=width,serial=S.serial,s=s,i=1,n=direct and 1 or math.ceil(#s/width),id=S.nonce..'-'..S.serial,target=target,tag=tag,priority=priority or 2,history=history,groupHistory=history and not target,entryID=(obj.t=='entry' or (obj.t=='fa' and obj.k=='data' and obj.side=='i')) and obj.e.id or nil,transferRun=obj.t=='fa' and obj.run or nil}
    job.run=obj.run;job.syncSide=obj.side
    if legacyTargets then for _,address in ipairs(legacyTargets) do
        packet({t='direct85',e=obj.e,trace=obj.trace},address,priority,'direct85:'..address..':'..obj.e.id)
    end end
    job.scopedHistory=obj.t=='fa' and target and A.Versions.Scoped(target);S.jobs[tag or job]=job;S.outPending=true;return job
end
-- A non-officer may broadcast physical loot only. The receiver checks the ML
-- named by the officer's raid start; this path cannot carry an award or a GP delta.
function S.ObserveDrop(d,id,raid,e)
    if not e.mlCapture or not A.Drops or C.FullNameKey(A.Drops.Master())~=actor()
        or not S.registered or not S.Bind() or d~=S.d then return end
    if A.Access.CanEdit(d) then
        if not A.Versions.All85() then packet({t='drop7',raid=id,name=raid.name,start=raid.start,owner=raid.owner,row={sourceGUID=e.sourceGUID,source=e.source,item=e.item,quality=e.quality,quantity=e.quantity,time=e.time}},nil,-2) end;return
    end
    local p={t='corpse',raid=id,start=raid.start,owner=raid.owner,item=e.item,guid=e.sourceGUID,
        boss=e.source,n=e.quantity,q=e.quality,at=e.time}
    packet(p,nil,0)
end
local function receiveCorpse(p,row)
    local r=S.d.raids[p.raid]
    if type(p.raid)~='number' or not r or r.start~=p.start or C.FullNameKey(r.owner)~=C.FullNameKey(p.owner)
        or not r.lootRecorder or C.FullNameKey(r.lootRecorder)~=C.FullNameKey(row.name)
        or (r.dropMaster and C.FullNameKey(r.dropMaster)~=C.FullNameKey(row.name)) then return end
    if type(p.guid)~='string' or #p.guid>120 or not p.guid:match('^[%w%-]+$')
        or type(p.item)~='string' or #p.item>32 or not p.item:match('^item:%d+$')
        or not A.Drops.Eligible(p.q) or type(p.n)~='number' or p.n%1~=0 or p.n<1 or p.n>100000
        or type(p.at)~='number' or p.at<r.start or p.at>C.Now()+30 or (r.finish and p.at>r.finish)
        or type(p.boss)~='string' or #p.boss>200 or not A.Drops.ValidSource(r,p.guid,p.boss) then return end
    local kind=p.guid:match('^(%a+)%-');if kind~='Creature' and kind~='Vehicle' and kind~='GameObject' then return end
    local changed=false;r.drops=r.drops or {}
    local old
    for _,v in ipairs(r.drops) do if v.item==p.item and (v.sourceGUID==p.guid or (v.sourceAliases and v.sourceAliases[p.guid])) then old=v;break end end
    if not old then
        r.drops[#r.drops+1]={item=p.item,quality=p.q,source=p.boss,sourceGUID=p.guid,quantity=p.n,time=p.at,mlCapture=true};changed=true
    else
        if old.quantity<p.n then old.quantity=p.n;changed=true end
        if old.source=='Trash' and p.boss~='Trash' then old.source=p.boss;changed=true end
    end
    if changed then
        r.dropMaster=row.name;r.dropRevision=(r.dropRevision or 0)+1
        if A.Access.CanEdit(S.d) then r.dropWitness=C.Actor();S.Commit(S.d) end
        if A.Chat and p.at>=A.Chat.since then A.Chat.Drop(S.d,p.raid,old or r.drops[#r.drops]) end
        if A.UI and A.UI.RefreshLoot then A.UI.RefreshLoot() end
    end
end
local function entry(e,target,priority,trace,background)
    if not currentEntry(e) then return end
    if S.store.damaged and S.store.damaged[e.id] then return end
    -- A requested copy of an old entry is bulk repair work even when its
    -- author can broadcast it. A real live write can promote the same job.
    local rank=background and 4 or (not target and math.min(priority or 1,-1.5) or priority)
    local j=packet({t='entry',e=e,trace=trace},target,rank,'E:'..(target or '*')..':'..e.id)
    if j then j.background=j.priority==4 or nil end
    if j and not target then j.repairable=e.id;if A.SyncDebug.Enabled() then A.SyncDebug.RecordEvent("queued",e.id,j.id.." / "..j.n.." parts") end end
end
local function verifyJob(key,fn,done,failed)
    if S.verifying[key] or #S.verifyQueue>=256 then return end
    local task={id=key,co=coroutine.create(fn),done=done,failed=failed}
    S.verifying[key]=task;S.verifyQueue[#S.verifyQueue+1]=task;return task
end
-- Keep every independent tip, including early receipts across gaps. Only
-- a contiguous chain can prove that it already covers another exact ID.
-- Subsequent writes use the previous local receipt to skip the old prefix.
local function dependencies(k)
    local prior=S.head[k.pk]
    local seen=prior and prior.id==k.tip and k.covered or {}
    local deps,covered,count={},{},0
    for pk,h in pairs(S.high) do
        covered[pk]=h.id
        if pk==k.pk or seen[pk]~=h.id then deps[pk]=h.id;count=count+1 end
    end
    if count>1 then
        for pk,h in pairs(S.head) do
            -- A tip already removed above can itself cover an older tip.
            if h.id==covered[pk] and h.id~=seen[pk] and pk~=k.pk then
                local stream=S.streams[pk]
                for i=h.n,1,-1 do
                    local id=stream[i]
                    if id==seen[pk] then break end
                    for p,parent in pairs(S.store.entries[id].body.deps) do
                        if p~=k.pk and deps[p]==parent then deps[p]=nil;count=count-1 end
                    end
                    if count==1 then break end
                end
            end
            if count==1 then break end
        end
    end
    assert(count<=500,'Too many concurrent history branches. No journal entry was broadcast.')
    return deps,covered
end
local function prepare(op)
    assert(not A.LocalHistory.Recovery(S.d),A.LocalHistory.readOnly)
    local k=writer();local old=S.high[k.pk]
    local firstWriteTime=not k.tip and H.Enabled() and H.CPU()
    local deps,covered=dependencies(k)
    if firstWriteTime then S.firstWriteDepsMs=H.CPU()-firstWriteTime end
    local recovery=A.LocalHistory.Recovery(S.d)
    assert(not op.mainNotes,'Main links must use the directory.')
    local tick=math.max(S.maxClock,recovery and recovery.clock or 0)
    local body={proto=9,v=op.bidChanges and 4 or 3,season=A.season,g=channel(),pk=k.pk,by=k.by,seq=old and old.n+1 or 1,clock=tick+1,deps=deps,op=op}
    local id=X.Hash(B.Encode(body))
    k.tip=id;k.covered=covered
    return {body=body,id=id}
end
local function displayJob(body,tag)
    if S.jobs[tag] then return end
    if #body+3>230 then packet({t='award1',body=body},nil,-3,tag);return end
    S.serial=S.serial+1
    S.jobs[tag]={serial=S.serial,n=1,i=1,tag=tag,direct='AF2|'..body,priority=-3};S.outPending=true
end
local function finishWrite(t)
    local env=t.env;put(env)
    local rows=env.body.op and env.body.op.events
    if A.Chat and rows then
        if rows[1] and rows[1].progress then A.Chat.Progress(S.d,rows) end
        for _,e in ipairs(rows) do if J.ManualEvent(e) then A.Chat.Manual(S.d,e) end end
    end
    entry(env,nil,t.priority,t.trace)
    if A.BossChat and env.body.op and env.body.op.events then A.BossChat.Authored(S.d,env) end
    for _,w in pairs(H.watch) do w.dirty=now()+.35 end
end
local function emit(op)
    local start=now()
    if op.events and op.events[1] and op.events[1].kind=='boss' and J.BossBatch(op.events) and A.Versions.Live84() then
        local o={};for k,v in pairs(op)do o[k]=v end;o.events=A.Compact84.Shaped(op.events);op=o
    end
    local env=prepare(op)
    local appliedOnly=false
    for _,e in ipairs(op.events or {}) do if e.kind=='boss' or e.progress or J.ManualEvent(e) then appliedOnly=true;break end end
    local trace=(op.events or op.loot or op.drops) and H.TraceStart(env.id,start,appliedOnly)
    finishWrite({env=env,trace=trace,priority=(op.events or op.drops) and 0 or 1})
    if A.AwardDisplay and op.loot then
        local ok,err=pcall(function()
            for _,r in ipairs(A.AwardDisplay.Collect(op,S.meta,S.d,env.body.by)) do
                local body=A.AwardDisplay.Encode(r);local tag='F:'..r.kind..':'..('%.0f'):format(r.session)
                if trace then packet({t='award1',body=body,id=env.id,trace=trace},nil,-3,tag)
                else displayJob(body,tag) end;if not A.Versions.All85() then S.awardRepeat[tag]={at=now()+3,body=body} end
            end
        end)
        if not ok then report('Live loot display: '..tostring(err)) end
    end
    -- Only freshly committed local actions create live receipts. History replay,
    -- restore and member relays never mint or resend a live announcement.
    if A.LiveNotices and (op.events or op.drops) then
        local k=writer()
        local ok,err=pcall(function()
            local list=A.LiveNotices.Build(op,S.meta,k.by,S.d)
            A.LiveNotices.Publish(S,list,function(rows)
                local hash=env.id..':'..tostring(rows[#rows][4])
                local obj={t='notice',rows=rows,id=env.id,trace=trace}
                local tag='L:'..hash;packet(obj,nil,-2,tag)
                -- The history journal remains the fallback for a missed display notice.
            end)
        end)
        if not ok then report('Live chat: '..tostring(err)) end
    end
end
function S.SkipDecayReminder()
    local d=A.Data()
    A.Access.Require(d)
    S.Flush()
    local state,by,week,stamp,offset=A.DecayReminder.Status(d)
    if state=='skipped' then return 'Decay reminder already skipped by '..by..' this week.' end
    if state=='done' then return 'Decay already recorded this week.' end
    assert(week and currentGuild() and not S.dirty and not S.projectJob and not d.pendingSetup and not A.db.pendingLocalHistoryClear,
        'Wait for guild history and server time before skipping the decay reminder.')
    local op={decaySkip={actor=C.Actor(),time=stamp,week=week,offset=offset}}
    assert(A.DecayReminder.Valid({v=3,by=actor(),op=op}),'Invalid decay reminder decision.')
    emit(op)
    return 'Decay reminder skipped for all officers until Wednesday 05:00 server time. EP and GP unchanged.'
end
-- Profile decisions carry no balances, so late replay retains historical awards.
function S.ChangeProfile(preview)
    local d=A.Data()
    A.Access.Require(d);S.Flush()
    assert(S.d==d and not S.dirty and not d.pendingSetup and not S.projectJob
        and not next(S.staged) and not next(S.verifying) and not S.store.openReceipts
        and not S.store.needsProjection and not S.store.damaged and not A.db.pendingLocalHistoryClear,
        'Finish history recovery before managing profiles.')
    local info=A.Profiles.Preview(preview.key)
    assert(J.Equal(info,preview) and J.Equal(d.players[info.key],S.canonical.players[info.key]),
        'The profile changed. Review it again.')
    local change={key=info.key,action=info.action,time=C.Now(),actor=C.Actor()}
    A.Profiles.Validate(change,actor())
    emit({profile=change})
    for _,db in ipairs({d,S.canonical}) do
        A.Profiles.Apply(db,change,actor());db.journalOrder=1
        if change.action=='remove' then db.players[change.key]=nil end
    end
    local player=d.players[change.key]
    S.meta.players[change.key]=player and {name=player.name,rank=player.rank} or nil
    if A.SyncRaid then A.SyncRaid(false) end
end
-- Never publish from a restored officer profile until the first history
-- comparison finishes. An unchanged /reload needs no additional request.
local function notesReady()
    if S.store.openReceipts or S.store.needsProjection or S.store.damaged or S.HistoryBlocked()
        or S.projectJob or next(S.staged) or next(S.verifying) or A.Gossip.PendingComparison()
        or H.run or H.loginWanted then return false end
    if H.entered then
        if not H.reviewed then
            if S.firstRoster and now()>=(H.retryReview or 0) then H.Start('login',nil,'officer notes require history comparison') end
            return false
        end
        if not A.FullHistory.ReadyRoot() then return false end
    end
    return true
end
-- Never queue the observed values for later publication. Reread the roster
-- after recovery, even when it takes several minutes to catch up.
function S.PublishNotes(d,observed)
    N.Observe(d,observed)
    N.rosterStamp=nil
    if A.LocalHistory.Recovery(d) or not observed or not S.registered or not S.Bind() or S.d~=d or not A.Access.CanEdit(d) then return end
    local delta={}
    for key,v in pairs(observed) do
        local old=S.notes[key];old=old and old.value
        if old and not v.guid then v.guid=old.guid end
        if not old or old.main~=v.main or old.guid~=v.guid then delta[key]=v end
    end
    if next(delta) then
        checkNotes(delta)
        if not notesReady() then
            N.Observe(d,observed,true)
            S.notesScanned=nil;S.scanAt=now()+(H.run and 2 or 1);return
        end
        N.Publish(delta)
    end
    S.notesScanned=true;S.scanAt=nil
    -- Partial snapshots may contribute readable notes but cannot stand in
    -- for a complete authoritative roster.
    if not S.members or #S.members==0 then return end
    for _,row in ipairs(S.members) do
        if not observed[C.RosterNameKey(row.name)] then return end
    end
    N.rosterStamp=now()
end
-- Only necessary if an unsigned row appears in an already running session.
-- Preserve the whole local copy, but publish only newly authored events and
-- their own account/loot dependencies. Never sign the foreign metadata batch.
local function recoverMixed(op)
    archive(S.d,'Local changes found outside the history journal.')
    local own={events={}};local accepted={}
    for _,e in ipairs(op.events or {})do
        local source=S.created[e.id]
        if source and C.FullNameKey(e.actor)==actor() and J.Equal(source,e) then
            own.events[#own.events+1]=e;accepted[e.id]=true
        end
    end
    if #own.events>0 then
        local function account(main,char)
            if main and not S.canonical.players[main] and op.players and op.players[main] then
                own.players=own.players or {};own.players[main]=op.players[main]
            end
            if char and op.characters and op.characters[char]==main then
                own.characters=own.characters or {};own.characters[char]=main
                if op.classes and op.classes[char] then own.classes=own.classes or {};own.classes[char]=op.classes[char] end
            end
        end
        for _,e in ipairs(own.events)do
            account(e.main,e.character)
            for _,r in ipairs(e.roster or {})do account(r.main,r.character) end
            for _,r in ipairs(e.attendanceChecks or e.assessments or {})do account(r.main,r.character) end
        end
        for id,s in pairs(op.loot or {})do if (accepted[s.eventID] or accepted[s.undoEvent]) and C.FullNameKey(s.owner)==actor() then
            own.loot=own.loot or {};own.loot[id]=s
        end end
        local ok,state=pcall(J.Project,{{body={season=A.season,by=actor(),op=own}}},S.canonical)
        if ok then emit(own);adopt(S.d,state) else
            adopt(S.d,M.Copy(S.canonical))
            report('Local actions depend on unverified data and were kept in the review copy; they were not published.')
        end
    else adopt(S.d,M.Copy(S.canonical)) end
    S.created={};S.dirty=false;S.lastHello=nil
end
function S.Flush()
    if A.db and (A.db.pendingLocalHistoryClear or A.LocalHistory.Recovery(A.Data())) then return end
    if A.Group and A.Group.WaitResult and A.Group.WaitResult() then return end
    if not S.registered or not S.Bind() or S.store.damaged or S.store.needsProjection then return end
    if S.store.broadcast then
        local env=S.store.entries[S.store.broadcast];if env then entry(env,nil,1) end
        S.store.broadcast=nil
    end
    if not S.dirty then return end
    if S.rankRetry and now()<S.rankRetry then return end
    local can,rank=A.Access.CanEdit(S.d)
    if not can then
        if rank=='Guild rank unavailable' then S.rankRetry=now()+2
        else
            if #S.d.ledger~=S.count or next(S.created) then
                archive(S.d,'Uncommitted history without edit rights.');adopt(S.d,M.Copy(S.canonical));S.created={};S.lastHello=nil
            end
            S.dirty=false
        end
        return
    end
    S.rankRetry=nil
    if S.d.pendingSetup then
        local available=J.State(S.canonical)
        if J.AddSetup(available,S.d.pendingSetup) then emit({setup=S.d.pendingSetup});S.canonical=available end
        S.d.pendingSetup=nil
    end
    local op,edits=J.Delta(S.d,S.meta,S.count,S.touched)
    if op then
        for _,e in ipairs(op.events or {})do
            if not S.created[e.id] or C.FullNameKey(e.actor)~=actor() or not J.Equal(S.created[e.id],e) then return recoverMixed(op) end
        end
        -- Keep a command independent of incidental roster/metadata edits, including
        -- the very first adjustment to a Main. Preserve order and atomic raid batches.
        local manuals=op.events and #op.events>0
        for _,e in ipairs(op.events or {}) do if not J.ManualEvent(e) then manuals=false;break end end
        local boss=op.events and op.events[1] and op.events[1].kind=='boss' and J.BossBatch(op.events)
        local attendance=op.events and J.AttendanceBatch(op.events)
        local progress=op.events and op.events[1] and op.events[1].progress and J.ProgressBatch(op.events)
        if manuals or boss or attendance or progress then
            local meta={};for k,v in pairs(op) do if k~='events' then meta[k]=v end end
            if next(meta) then emit(meta) end
            if boss or attendance or progress then emit({events=op.events}) else for _,e in ipairs(op.events) do emit({events={e}}) end end
        else emit(op) end
        S.d.journalOrder=1;J.AcceptDelta(S.meta,edits,op);J.Advance(S.canonical,S.d,op,edits);A.Startup.Advance(S.canonical)
        for id,v in pairs(edits.loot or {}) do if v.replaced then
            J.RetireLoot(S.d,id,v);J.RetireLoot(S.canonical,id,v)
            S.meta.loot[id]=nil;S.eventIndex=nil;A.Startup.running=nil
        end end
        if S.eventIndex then for id,v in pairs(edits.loot or {}) do
            if v.eventID then S.guidIndex[v.guid]=v.status~='undone' and id or nil end
        end end
    end
    S.count=#S.d.ledger;S.touched={};S.dirty=false
    S.created={}
end
-- Finalized actions enqueue their guild transaction now. Transmission
-- stays paced; a missing guild or temporary rank/roster delay is retried.
function S.Commit(d)
    if not A.db or d~=A.Data() then return end
    S.Dirty(d)
    local ok,err=pcall(S.Flush);if not ok then S.dirty=true;report(err) end
end
function S.PrepareRestore(old,stage)

    assert(A.Access.CanEdit(old) and S.registered and S.Bind() and S.d==old,'Guild identity unavailable; restore was not applied.')
    S.Flush()
    local state=J.State(stage);J.Validate(state)
    local env=prepare({restore=state})
    assert(not S.store.damaged,'Finish journal recovery before restoring a backup.');stage.guildSync=M.Copy(S.store);stage.guildSync.startup=nil;stage.guildSync.historyFingerprint=nil;R.Remember(stage.guildSync,env);stage.guildSync.entries[env.id]=env;stage.guildSync.broadcast=env.id
end
local function finite(n)return type(n)=='number' and n>=1 and n<=9007199254740991 and n%1==0 end
local function verifyStep()
    if X.deadline and H.CPU()>=X.deadline then coroutine.yield() end
end
local function envelope(env,checked)
    assert(currentEntry(env) and env.sig==nil and X.ValidHex(env.id,64))
    local b=env.body;assert(type(b)=='table' and (b.v==3 or b.v==4 or b.v==5) and b.season==A.season and b.g==channel() and X.ValidHex(b.pk,64)
        and type(b.by)=='string' and #b.by<=200 and finite(b.seq) and finite(b.clock) and type(b.deps)=='table'
        and ((type(b.op)=='table' and b.base==nil) or (b.op==nil and type(b.base)=='table')))
    assert(not (b.op and b.op.bidChanges) or b.v==4,'Bid delta requires journal v4.')
    if b.op and b.op.decaySkip~=nil then
        assert(A.DecayReminder.Valid(b),'Invalid decay reminder decision.')
    end
    if b.op and b.op.profile then
        assert(b.v==3,'Invalid profile operation.')
        for k in pairs(b.op) do assert(k=='profile','Unexpected operation with profile change.') end
        A.Profiles.Validate(b.op.profile,b.by)
    end
    if b.v==5 or (b.op and b.op.mainNotes) then
        assert(b.v==5 and b.op and b.op.mainNotes,'Invalid Main directory version.')
        for k in pairs(b.op) do assert(k=='mainNotes','Invalid Main directory operation.') end
        checkNotes(b.op.mainNotes)
    end
    local n=0;for pk,id in pairs(b.deps)do n=n+1;assert(n<=500 and X.ValidHex(pk,64) and X.ValidHex(id,64))end
    assert((b.seq==1 and not b.deps[b.pk]) or (b.seq>1 and b.deps[b.pk]))
    assert(checked==env.id or X.Hash(B.Encode(b))==env.id,'Journal integrity check failed.')
end
-- Keep only the missing ID and a previously accepted sender. Recover the
-- original through the existing exact-ID whisper and verify it normally.
local function deferOriginal(id,peer)
    if not peer then return end
    local g=S.store
    g.deferredOriginals=g.deferredOriginals or {}
    if not g.deferredOriginals[id] then
        g.deferredOriginals[id]=peer
        A.SyncDebug.RecordEvent('awaiting verification',id,peer)
    end
end
local function retryOriginal(t)
    local pending=S.store.deferredOriginals
    if not pending or t<(S.nextOriginal or 0) or #S.verifyQueue>=128 then return end
    S.nextOriginal=t+1
    local staged=0
    for _ in pairs(S.staged) do staged=staged+1 end
    if staged>=1024 then return end
    S.originalAsked=S.originalAsked or {}
    for id,peer in pairs(pending) do
        if S.store.entries[id] or S.staged[id] or archivedNote(id) then
            pending[id]=nil;S.originalAsked[id]=nil
        elseif not S.verifying[id] and A.Versions.Allows(peer) and t>=(S.originalAsked[id] or 0) then
            raw('P?|'..id,peer);S.originalAsked[id]=t+15
            A.SyncDebug.RecordEvent('requested again',id,peer)
            return
        end
    end
    if not next(pending) then S.store.deferredOriginals=nil end
end
local function stage(env,peer,verified)
    if not currentEntry(env) then return end
    if type(env.id)~='string' or S.store.entries[env.id] or S.staged[env.id] then return end
    if archivedNote(env.id) then return end
    if S.verifying[env.id] then return end
    if not X.ValidHex(env.id,64) or type(env.body)~='table' or not X.ValidHex(env.body.pk,64) or type(env.body.by)~='string' then return end
    local b=env.body
    local run=H.run;local traced=run and run.mode=='login' and run.sources and run.sources[env.id]==peer
    if not verified then
        if #S.verifyQueue>=256 then deferOriginal(env.id,peer);return end
        if traced then A.SyncDebug.Step(run,peer,'verifying record');A.SyncDebug.Wait(run,peer,'local content check') end
        local task={id=env.id,co=coroutine.create(function()
            S.FullCheck(env)
        end),env=env,peer=peer}
        S.verifying[env.id]=task
        local pos=1;while S.verifyQueue[pos] and S.verifyQueue[pos].env do pos=pos+1 end
        table.insert(S.verifyQueue,pos,task);return
    end
    if peer and S.ResolveNote(env,peer) then return end
    if b.v==5 then
        if not S.store.noteProofs[env.id] then N.Verified(env.id,'guild change') end
        local h=S.head[b.pk]
        if h and b.seq<=h.n then return end
        -- Only this self-contained, separately validated operation may be
        -- displayed early. It cannot change balances or advance journal heads.
        indexNotes(env)
        if S.noteRefs[env.id] and not S.store.noteProofs[env.id] then
            S.store.noteProofs[env.id]=env;S.noteRefresh=S.noteRefresh or now()+.35
        end
    end
    if traced then A.SyncDebug.Step(run,peer,'content checked');A.SyncDebug.Wait(run,peer,'local application') end
    local size=0;for _ in pairs(S.staged) do size=size+1 end
    if size<1024 then
        S.staged[env.id]=env;S.applyAt=S.applyAt or now()+.15
        A.SyncDebug.RecordEvent("verified",env.id,peer)
        local independent=J.Standalone(env)
        local alone=not linked(env,S.head,S.store.entries)
        -- A lost broadcast must not hold back unrelated later records: apply
        -- this one now if the resulting state is valid, and link it later.
        if not independent and alone and b.v~=5 and not b.base and b.op then independent=true end
        if independent then S.independent[env.id]=true end
        local box=S.store.inbox or {};S.store.inbox=box
        if not box[env.id] then box[env.id]=A.Wire.Encode({t='entry',e=env}) end
    else deferOriginal(env.id,peer) end
end
local function workOne(stop)
    if not (S.verifyQueue and S.verifyQueue[1]) then A.FullHistory.Work(stop);return end
    local q=S.verifyQueue;local task=q and q[1];if not task then return end
    local start=H.CPU();X.deadline=stop or start+1.3;X.steps=0
    local v=H.metrics[task.id];if v then v.started=v.started or now() end
    local ok,err=coroutine.resume(task.co);X.deadline=nil
    if task.measure then local m=task.measure;m.verifyUs=(m.verifyUs or 0)+math.floor((H.CPU()-start)*1000+.5)
        if task.enqueued then m.verifyQueueMs=(m.verifyQueueMs or 0)+math.floor((now()-task.enqueued)*1000+.5);task.enqueued=nil end
    end
    if v then local cost=H.CPU()-start;v.cpu=(v.cpu or 0)+cost;v.peak=math.max(v.peak or 0,cost)
        if coroutine.status(task.co)=='dead' then v.verified=now() end
    end
    if not ok or coroutine.status(task.co)=='dead' then
            S.verifying[task.id]=nil;table.remove(q,1)
            if ok then
                if task.done then task.done()
                elseif task.fromInbox or not task.peer or member(task.peer) then stage(task.env,task.peer,true) end
            else
                if task.env then T.Result(task.env,'rejected',nil,A.SyncDebug.Code(err)) end
                if task.failed then task.failed(err) end
                if task.fromInbox then clearInbox(task.id) end
                if H.run and task.env and H.run.sources and H.run.sources[task.id] then H.run.rejectCode=A.SyncDebug.Code(err);H.run.rejected=task.id;H.run.badPeers=H.run.badPeers or {};H.run.badPeers[task.peer]=true end
                report(err)
            end
    end
    local cost=H.CPU()-start;H.FrameTime(cost,'verify + store',#q+1)
    if H.Enabled() then S.verifyPeak=math.max(S.verifyPeak or 0,cost);S.verifyCPU=(S.verifyCPU or 0)+cost end
end
local function historyWork()
    if S.loadingJob then return end
    local fp=A.HistoryFingerprint.p
    return (S.verifyQueue and S.verifyQueue[1]) or S.projectJob
        or (A.FullHistory.tasks and A.FullHistory.tasks[1])
        or (S.bound and fp and not fp.root and not fp.invalidKey) or A.HistorySections.Pending()
end
-- Each stage can make a different stage runnable (e.g. unpack -> verify ->
-- fingerprint). Do not pay one entire render frame for each transition.
-- Pass a single absolute deadline through all workers, never a new allowance.
function S.Work(stop)
    stop=stop or H.CPU()+(S.workBudget or 1.3)
    local f=A.FullHistory
    local tx=f.tasks and f.tasks[1]
    local first=S.verifyQueue and S.verifyQueue[1]
    if tx and tx.tx and (S.projectJob or first) and not (first and first.env) then
        local t=H.CPU()
        if t<stop then f.Work(t+(stop-t)*.35,true) end
    end
    -- The iteration cap also bounds work if the profiler clock stops moving.
    local limit=(debugprofilestop or os and os.clock) and 32 or 1
    for _=1,limit do
        if H.CPU()>=stop or not historyWork() then break end
        local check=S.verifyQueue and S.verifyQueue[1]
        if S.projectJob and (S.projectJob.reason=='live' or not check) then
            S.StepProjection(stop)
            if S.projectJob then break end
            H.nextTick=0
        else
            local bulk=f.tasks and f.tasks[1]
            workOne(stop)
            if check and (not S.verifyQueue or not S.verifyQueue[1]) or bulk and not f.tasks[1] then H.nextTick=0 end
        end
    end
end
-- A peer's newer directory must not be overwritten using our possibly stale
-- roster cache. Ask WoW for fresh data; publish only on the next roster event.
local function refreshAfterApply(ready)
    for _,env in ipairs(ready) do if env.body.v==5 then
        S.noteRefresh=S.noteRefresh or now()+.35
        if A.Access.CanEdit(S.d) then C.RequestGuildRoster() end
        break
    end end
end
-- Reject contradictions we can already see. Missing records are not a veto for
-- a recorded manual delta. Compare both neighbours so a late fork cannot replace
-- a slot which was already materialised.
local function consistent(env,replacement)
    local damaged=S.store.damaged or {};local b=env.body;local stream=S.streams[b.pk] or {}
    -- Check a proposed pair against a private view before changing either slot.
    if replacement then
        local n=replacement.body.seq
        stream={[b.seq-1]=stream[b.seq-1],[b.seq]=stream[b.seq],[b.seq+1]=stream[b.seq+1]}
        stream[n]=replacement.id
    end
    if stream[b.seq] and not damaged[stream[b.seq]] and stream[b.seq]~=env.id then return false end
    if stream[b.seq-1] and not damaged[stream[b.seq-1]] and stream[b.seq-1]~=b.deps[b.pk] then return false end
    local child=S.store.entries[stream[b.seq+1]]
    if child and not damaged[stream[b.seq+1]] and (child.body.deps[b.pk]~=env.id or child.body.clock<=b.clock) then return false end
    for pk,id in pairs(b.deps) do local parent=S.store.entries[id]
        if parent and not damaged[id] and (parent.body.pk~=pk or parent.body.clock>=b.clock or
            (pk==b.pk and parent.body.seq~=b.seq-1)) then return false end
    end
    return true
end
local function identify(job,env)
    job.entry=env
    local o=env.body.op or {}
    job.kind=o.events and o.events[1] and o.events[1].kind or next(o) or 'base'
end
local function startProjection(reason,fn)
    local j={store=S.store,db=S.d,epoch=A.FullHistory.epoch,reason=reason,phase='prepare',at=now(),cpu=0,peak=0}
    S.projectJob=j
    j.co=coroutine.create(function()
        local function step(phase)
            if phase then j.phase=phase end
            if H.CPU()>=j.stop then coroutine.yield() end
        end
        fn(j,step)
    end)
end
local function notify(env,first)
    local o=env.body.op or {}
    H.Applied(env)
    if A.DropDisplay and o.drops then A.DropDisplay.Verified(S.d,env) end
    if A.Group and o.loot then A.Group.Settled(o) end
    if A.AwardDisplay and (o.loot or S.store.awardDisplay or S.store.dropDisplay) then A.AwardDisplay.Prune(S.d,o) end
    refreshAfterApply({env})
    if A.Chat then A.Chat.Applied(S.d,{env},first) end
    if A.UI then
        if A.UI.JournalChanged and not (o.rules or o.restore or o.setup) then A.UI.JournalChanged(o)
        elseif A.UI.Refresh then A.UI.Refresh() end
    end
end
-- Prepare a private overlay. The child coroutine is also the error boundary
-- in Lua 5.1, where a protected call cannot be suspended.
local function incremental(env,step)
    local co=coroutine.create(function() return J.Incremental(S,env,step) end)
    while true do
        local ok,commit,view=coroutine.resume(co)
        if not ok then
            if tostring(commit):find('script ran too long',1,true) then error(commit,0) end
            return nil,commit
        end
        if coroutine.status(co)=='dead' then
            if not commit then return end
            step('publish delta')
            local bids=localBidsFor(S.d,view)
            commit();A.Startup.Advance(S.canonical);keepLocalBids(S.d,bids)
            S.incrementalCount=S.incrementalCount+1
            return true
        end
        coroutine.yield()
    end
end
local function replaceProjection(entries,reason,step,extra)
    local projected,held=projectAll(entries,extra,step,reason)
    step('copy state')
    local visible=J.State(projected,step)
    J.AddSetup(visible,S.d.pendingSetup)
    step('metadata')
    local meta=J.Meta(visible,step)
    step('publish replay')
    local bids=localBidsFor(S.d,visible)
    J.Apply(S.d,visible);keepLocalBids(S.d,bids)
    S.held=held;S.canonical=projected;S.eventIndex=nil;S.meta=meta;S.count=#S.d.ledger;S.touched={}
    S.dirty=false
end
local function apply()
    if S.store.damaged then return end
    if S.store.needsProjection then
        -- Merge concurrent live arrivals with the transfer. Notifications wait
        -- for publication, even if a network transfer ends prematurely.
        for id,e in pairs(S.staged) do
            local kind,err=S.FullPut(e)
            if err then report('Conflicting writer sequence; kept existing history.');return end
            if kind then S.pendingLive=S.pendingLive or {};S.pendingLive[id]=e end
        end
        S.FullRebuild()
        return
    end
    S.Flush()
    if S.dirty and next(S.created) then S.applyAt=now()+1;return end
    startProjection('live',function(job,step)
        local ready={}
        for id,env in pairs(S.staged) do
            step('queue')
            if S.blocked[id]~=job.epoch then ready[#ready+1]=env end
        end
        ready=J.OrderEntries(ready,step)
        for _,env in ipairs(ready) do
            step('dependencies')
            identify(job,env)
            local id,b=env.id,env.body
            if S.store.entries[id] then
                S.staged[id]=nil;S.independent[id]=nil;clearInbox(id)
            elseif not consistent(env) then
                S.staged[id]=nil;S.independent[id]=nil;clearInbox(id)
                report('Conflicting writer sequence; kept existing history.')
            elseif (S.independent[id] and not J.HasDecay(env)) or linked(env,S.head,S.store.entries) then
                local first=#S.d.ledger+1
                local newer=not S.lastEntry or J.Compare(S.lastEntry,env)
                local good,why
                if newer then good,why=incremental(env,step) end
                local alone=not linked(env,S.head,S.store.entries)
                if not good and alone and not J.Standalone(env) then
                    -- Retry when a prerequisite arrives, not on the next tick.
                    S.independent[id]=nil;S.blocked[id]=job.epoch
                else
                    if not good then
                        local entries={[id]=env}
                        for k,v in pairs(S.store.entries) do step('collect');entries[k]=v end
                        local reason=not newer and 'late entry' or b.base and 'baseline' or b.op.restore and 'restore' or why and 'context validation' or 'shared context'
                        replaceProjection(entries,reason,step,env)
                        if b.op and b.op.restore then S.d.pendingSetup=nil end
                        first=nil
                    end
                    if not alone then S.independent[id]=nil end
                    put(env);S.staged[id]=nil;S.blocked[id]=nil;S.retries[id]=nil
                    job.epoch=A.FullHistory.epoch;S.projectError=nil
                    if A.Group and b.op and b.op.events then A.Group.RefreshBinding(S.d) end
                    job.phase='notify';notify(env,first)
                    if S.store.needsProjection or job.epoch~=A.FullHistory.epoch or S.dirty then break end
                end
            end
        end
        if next(S.staged) and (S.dirty or S.store.needsProjection) then S.applyAt=now()+.35 end
    end)
    if not S.frameStop or H.CPU()<S.frameStop then S.StepProjection(S.frameStop or H.CPU()+1.3) end
end
local function later(key,delay,fn)
    if not S.timers[key] then S.timers[key]={at=now()+delay,fn=fn} end
end
local function missingParents()
    local ids={}
    local function collect(e) for pk,id in pairs(e.body.deps) do
        if not S.store.entries[id] and not S.staged[id] then ids[id]=pk end
    end end
    for _,e in pairs(S.staged) do collect(e) end
    for id in pairs(S.store.openReceipts or {}) do collect(S.store.entries[id]) end
    return ids
end
-- On reload, reverify queued originals just like new network arrivals. Limit
-- ingestion per tick and retry on delayed roster/key discovery.
local function resumeInbox(t)
    local list=S.inboxReplay
    if not list[1] or t<S.inboxCheck or #S.verifyQueue>=8 then return end
    S.inboxCheck=t+.15
    local id=table.remove(list);local bytes=S.store.inbox and S.store.inbox[id]
    if not bytes then return end
    if S.store.entries[id] then clearInbox(id);return end
    if S.staged[id] or S.verifying[id] then return end
    local ok,obj=pcall(A.Wire.Decode,bytes)
    if ok and type(obj)=='table' and obj.t=='entry' and type(obj.e)=='table' and obj.e.id==id
        and type(obj.e.body)=='table' and obj.e.body.season==A.season then
        obj.e.sig=nil;stage(obj.e,obj.e.body.by)
        if S.verifying[id] then S.verifying[id].fromInbox=true end
    else clearInbox(id);report('Invalid saved pending entry; request a full history sync.') end
end
local function receiveLive(obj,row)
    local L=A.LiveNotices
    if not L or not officer(row) or not X.ValidHex(obj.id,64) or type(obj.rows)~='table' or #obj.rows<1 or #obj.rows>6 then return end
    local fresh=false;local at=C.Now()
    for i=1,#obj.rows do
        local r=obj.rows[i];if not L.Valid(r) then return end
        if r[2]>=A.Chat.since and r[2]>=at-90 and r[2]<=at+5 then fresh=true end
    end
    if not fresh then return end
    local id=obj.id..':'..tostring(obj.rows[#obj.rows][4])
    if S.liveSeen[id] then return end
    S.liveSeen[id]=at;L.Show(S,obj.rows)
    local last=obj.rows[#obj.rows][1];return last~='P' and last~='B'
end
local function handle(obj,peer,row,ch,first)
    if obj.t=='direct85' then
        if ch~='WHISPER' or not officer(row) or type(obj.e)~='table' or type(obj.e.body)~='table' or C.RosterNameKey(obj.e.body.by)~=peer then return end
        obj.t='entry';ch='GUILD'
    end
    if obj.t=='award1' and not officer(row) then return end
    if obj.t=='fa' then if ch=='WHISPER' and A.Versions.Deep(peer) then
            if S.noteGaps then S.RequestLinkedNote(peer) end
            A.FullHistory.Handle(obj,peer,first)
        end
    elseif obj.t=='notice' and ch=='GUILD' and officer(row) then if receiveLive(obj,row) then H.Mark(obj.id,peer,obj.trace,'c') end
    elseif obj.t=='hq' or obj.t=='hr' or obj.t=='hm' or obj.t=='hx' or obj.t=='hd' then H.Handle(obj,peer,ch)
    elseif obj.t=='award1' and ch=='GUILD' and officer(row) and A.AwardDisplay then
        local r=A.AwardDisplay.Decode(obj.body,row.name);if r and A.AwardDisplay.Accept(S,r) then H.Mark(obj.id,peer,obj.trace,'c') end
    elseif obj.t=='m9' then N.Handle(obj,peer,ch,officer(row))
    elseif obj.t=='drop7' and ch=='GUILD' and officer(row) and A.DropDisplay and type(obj.row)=='table' then
        local r=S.d.raids[obj.raid]
        if not r or (obj.start==r.start and C.FullNameKey(obj.owner)==C.FullNameKey(r.owner) and
            (not (r.dropMaster or r.lootRecorder) or C.FullNameKey(r.dropMaster or r.lootRecorder)==C.FullNameKey(row.name))) then
            A.DropDisplay.Accept(S.d,obj.raid,obj.name,obj.row,true)
        end
    elseif obj.t=='corpse' then if ch=='GUILD' and A.Drops then receiveCorpse(obj,row) end
    elseif obj.t=='entry' then
        if type(obj.e)~='table' or type(obj.e.body)~='table' or obj.e.body.season~=A.season then return end
        local e=obj.e
        if not currentEntry(e) or e.body.g~=S.scope then return end
        if e.sig~=nil or type(e.body.by)~='string' then return end
        -- Live: the server supplies the sender; never accept an authored change
        -- from a member. Historical relays use the negotiated FullHistory path.
        if ch=='GUILD' and (not officer(row) or C.RosterNameKey(e.body.by)~=C.RosterNameKey(row.name)) then return end
        if ch=='WHISPER' and S.NoteReply(e,peer) then return end
        local exactRetry=S.store.deferredOriginals and S.store.deferredOriginals[e.id]==peer
            and S.originalAsked and S.originalAsked[e.id] and A.Versions.Allows(peer)
        if ch=='WHISPER' and not exactRetry and not (H.run and H.run.selected[peer]) and not A.Gossip.Expecting(peer) then
            local req=S.needBoss84 and S.needBoss84[e.id]
            if not (req and req.peer==peer and req.expires>=now() and officer(row) and C.RosterNameKey(e.body.by)==peer and e.body.op and e.body.op.events and e.body.op.events[1].kind=='boss') then return end
            S.needBoss84[e.id]=nil;ch='GUILD'
        end
        if type(e.id)=='string' and S.store.damaged and S.store.damaged[e.id] then
            local old=S.store.entries[e.id]
            if old and X.ValidHex(e.id,64) then
                verifyJob('recover:'..e.id,function() S.FullCheck(e) end,function()
                    if not member(peer) then return end
                    S.store.entries[e.id]=e;R.Remember(S.store,e);A.FullHistory.Changed(e.id)
                    local first=next(S.store.damaged);local last=first==e.id and not next(S.store.damaged,first)
                    if last then
                        -- Rebuild from the complete verified bodies once, keeping the
                        -- current full scan, peer requests and verified arrivals alive.
                        S.store.damaged=nil;S.tail=nil;S.rebuildReason='recovered originals'
                        S.store.needsProjection=true;S.rebuildAt=now()+.45
                        if next(S.staged) then S.applyAt=now()+.15 end
                        if H.run then H.run.progress=now() end
                        for _,w in pairs(H.watch) do w.dirty=now()+.35 end
                        if A.UI then A.UI.Refresh() end
                        A.Print('Guild history: recovered all missing originals from a guild peer.')
                    else
                        S.store.damaged[e.id]=nil;if H.run then H.run.progress=now() end
                        for _,w in pairs(H.watch) do w.dirty=now()+.35 end
                    end
                end)
            end
            return
        end
        if H.Enabled() and X.ValidHex(obj.e.id,64) and not S.store.entries[obj.e.id] and not H.metrics[obj.e.id] then
            H.metrics[obj.e.id]={first=first or now(),received=now()}
        end
        T.In(obj.e,peer,nil,ch=='GUILD' and 'live' or A.Gossip.Expecting(peer) and 'background' or 'whisper')
        H.Received(obj.e,peer,ch)
        if obj.trace and officer(row) then H.Mark(obj.e.id,peer,obj.trace) end
        stage(obj.e,peer)
    end
end
function S.RequestBoss84(id,peer,address,send)
    if S.store.entries[id] then return end
    S.needBoss84=S.needBoss84 or {};local count=0
    for k,r in pairs(S.needBoss84)do if r.expires<now() then S.needBoss84[k]=nil else count=count+1 end end
    if not S.needBoss84[id] and count<64 then S.needBoss84[id]={peer=peer,expires=now()+180};send('K4?|'..id,address) end
end
function S.Receive(prefix,message,ch,peer)
    -- The separate prefix carries group checkpoints and history hints.
    local raidPrefix=prefix==S.prefix..'R' and (ch=='RAID' or ch=='PARTY' or ch=='GUILD')
    if not raidPrefix and (prefix~=S.prefix or (ch~='GUILD' and ch~='WHISPER')) then return end
    message=C.Text(message);peer=C.Text(peer);if not message or #message>255 or not peer then return end
    if C.RosterNameKey(peer)==C.RosterNameKey(C.Actor()) then return end
    -- Do not advance a whole login slice for each incoming message. Hold a
    -- bounded burst for the active profile and run normal checks after bind.
    if S.loadingJob then
        local j=S.loadingJob
        if j.scope~=GP.Scope(guild()) or j.d~=A.Data() then return end
        j.early=j.early or {}
        if #j.early<256 then j.early[#j.early+1]={prefix,message,ch,peer} end
        return
    end
    if not S.Bind() then return end
    local row=member(peer)
    if not row then
        S.diag.unknown=S.diag.unknown+1;S.diag.unmatched=peer
        if message:sub(1,3)=='HF2' and A.SyncDebug.Enabled() then
            local run=message:match('^HF2[?!]|(%d+%-%d+%-%d+)')
            if run then A.SyncDebug.Handshake('local',C.RosterNameKey(peer),run,'unmatched') end
        end
        return
    end
    local address=peer;peer=C.RosterNameKey(row.name)
    if not peer then return end
    -- A sender the cached roster lists offline proves that cache is stale:
    -- keep the peer eligible and ask the server for current rows.
    local state=whisperPeers[peer]
    if state or row.online==false then
        state=state or {};whisperPeers[peer]=state
        state.blocked=nil;state.provenRow=row;state.heard=now()
    end
    A.Versions.Heard(peer)
    if row.online==false and now()>=(S.rosterAskAt or 0) then
        S.rosterAskAt=now()+(C.RequestGuildRoster() and 30 or 5)
    end
    local originalBytes=#message;T.Packet('RX',message,peer)
    local op=message:sub(1,3)
    seenRoute(peer,address,op=='FV?' or op=='FV!' or op=='RV?' or op=='RV!')
    if raidPrefix then
        local group=A.Gossip.GroupChannel()
        if not group or (ch~='GUILD' and ch~=group) or not S.GroupPeer(C.ChatMember(address,C.Roster())) then return end
        ch=group
        if not A.Checkpoint.Raw(message,peer,ch) then A.Gossip.Raw(message,peer,ch) end
        return
    end
    if ch=='WHISPER' then H.IO(peer,#message) end
    S.diag.rx=S.diag.rx+1;S.diag.peer=row.name
    if op=='K4|' then
        if ch~='GUILD' or not officer(row) then return end
        local obj,missing=A.Compact84.Read(assert(A.Deflate:DecodeForWoWAddonChannel(message:sub(4))),channel())
        if obj then handle(obj,peer,row,ch,now())
        elseif missing then S.RequestBoss84(missing,peer,address,raw) end
        return
    elseif message:sub(1,4)=='K4?|' then
        local id=message:sub(5)
        if ch=='WHISPER' and X.ValidHex(id,64) and (not S.bossReply84[peer] or now()-S.bossReply84[peer]>0.25 or S.bossReplyID84[peer]~=id) then
            local e=S.store.entries[id]
            if e and e.body.by==actor() and e.body.op and e.body.op.events and e.body.op.events[1].kind=='boss' then
                local job=packet({t='entry',e=e,season=A.season},address,0,'K4repair:'..peer..':'..id)
                if job then S.bossReply84[peer]=now();S.bossReplyID84[peer]=id end
            end
        end
        return
    end
    local awardHeader=message:match('^(AF2?|)')
    if ch=='GUILD' and awardHeader then
        if A.Versions.Allows(peer) and officer(row) and A.AwardDisplay then
            local r=A.AwardDisplay.Decode(message:sub(#awardHeader+1),row.name);if r then A.AwardDisplay.Accept(S,r) end
        end
        return
    end
    if message:sub(1,2)=='RV' then
        local handled,reply=A.Versions.Receive(message,ch,peer,row,raw)
        if handled then H.VersionSeen(peer,reply,officer(row));return end
    end
    if N.Raw(message,peer,officer(row),ch) then return end
    local historyRun,historySide,wire=message:match('^H9|(%d+%-%d+%-%d+)|([ir])|(.*)$')
    if historyRun then
        if ch~='WHISPER' or #historyRun>40 or not wire:match('^%d+|') then return end
        message='D|'..wire
    end
    local mainRun;local mainLive=message:sub(1,4)=='M9L|'
    local mainChunk=mainLive or message:sub(1,4)=='M9D|'
    if mainLive then
        if ch~='GUILD' or not officer(row) then return end
        N.LivePart(#message);message='D|'..message:sub(5)
    elseif mainChunk then
        if ch~='WHISPER' then return end
        local run,rest=message:match('^M9D|(%d+%-%d+%-%d+)|(%d+|.*)$')
        if not run or #run>40 or not N.Part(peer,#message,run) then return end
        mainRun=run;message='D|'..rest
    end
    if H.Raw(message,peer,officer(row),ch) then return end
    -- A receiver which already saw part of an officer's guild publication may
    -- ask that officer for individual missing fragments. Never broadcast ACKs.
    if ch=='WHISPER' and message:sub(1,3)=='F3?' then
        local id,parts=message:match('^F3%?|([%d%-]+)|([%d,]+)$')
        local j=id and S.liveSent[id]
        if not j or not A.Versions.Compact(peer) or now()-j.finished>120 or #parts>48 or now()-(S.repairRate[peer] or -10)<1 then return end
        local seen={};local count=0
        for n in parts:gmatch('%d+') do n=tonumber(n);if not n or n<1 or n>j.n or seen[n] or count>=8 then return end;seen[n]=true;count=count+1 end
        S.repairRate[peer]=now()
        for n in pairs(seen) do raw('F3!|'..id..'|'..n..'|'..j.n..'|'..j.s:sub((n-1)*178+1,n*178),peer) end
        return
    elseif ch=='WHISPER' and message:sub(1,4)=='F3!|' then
        local id,part=message:match('^F3!|([%d%-]+)|(%d+)|');local t=id and S.rx[peer..'::'..id]
        if not t or not t.askedParts or not t.askedParts[tonumber(part)] or not officer(row) then return end
        ch='GUILD';message='J2|'..message:sub(5)
    end
    local parent=ch=='WHISPER' and message:match('^P%?|(%x+)$')
    if parent and X.ValidHex(parent,64) and A.Versions.Allows(peer) then local e=S.store.entries[parent];if e then entry(e,peer,1) end;return end
    local liveJournal=message:sub(1,3)=='J2|'
    if liveJournal then
        if ch~='GUILD' or not officer(row) then return end
        message='D'..message:sub(3)
    end
    local id,part,total,s=message:match('^D|([%w%-]+)|(%d+)|(%d+)|(.*)$')
    part,total=tonumber(part),tonumber(total)
    if not id or #id>40 or total>(mainLive and 192 or 71000) or part<1 or part>total or #s>((ch=='WHISPER' and A.Versions.Compact(peer)) and 220 or 178) then return end
    S.diag.parts=S.diag.parts+1
    local k=peer..':'..(historyRun and (historyRun..historySide) or mainRun or mainLive and 'M9L' or '')..':'..id;if liveJournal and S.liveFinished[k] then return end;local t=S.rx[k]
    if not t then
        -- Only officers publish large guild messages; a member's own broadcast
        -- (loot corpse) fits a few parts. Refuse the rest before buffering it.
        if ch=='GUILD' and not liveJournal and total>8 and not officer(row) then return end
        -- Officers' live entries keep their own slots, so bulk transfers in
        -- progress cannot crowd out an award made at the same moment.
        local n,live=0,0;for _,v in pairs(S.rx)do if v.live then live=live+1 else n=n+1 end end
        if (liveJournal and live>=16) or (not liveJournal and n>=64) then return end
        t={n=total,p={},c=0,bytes=0,ch=ch,peer=peer,id=id,live=liveJournal,at=now(),first=now()};S.rx[k]=t end
    if t.n~=total or t.ch~=ch then return end
    T.Fragment(t,historyRun,historySide,originalBytes)
    if t.p[part] and t.p[part]~=s then S.rxBytes=S.rxBytes-t.bytes;S.rx[k]=nil;return end
    if not t.p[part] then t.wireBytes=(t.wireBytes or 0)+#message; if S.rxBytes+#s>(t.live and 17 or 16)*1024*1024 then return end;S.rxBytes=S.rxBytes+#s;t.p[part]=s;t.c=t.c+1;t.bytes=t.bytes+#s
        if historyRun and (total>4 or t.p[1] and t.p[1]:sub(1,4)=='~85|') then
            A.FullHistory.Part(peer,historyRun,historySide)
        end

    end;t.at=now()
    if t.bytes>12*1024*1024 then S.rxBytes=S.rxBytes-t.bytes;S.rx[k]=nil;return end
    if t.c==total then
        S.rxBytes=S.rxBytes-t.bytes;S.rx[k]=nil
        local payload=table.concat(t.p);local obj
        if liveJournal and payload:sub(1,2)=='~4' then
            local missing;obj,missing=A.Compact84.Read(assert(A.Deflate:DecodeForPrint(payload:sub(3))),channel())
            if not obj then S.RequestBoss84(missing,peer,address,raw);return end
        elseif historyRun and payload:sub(1,4)=='~85|' and A.Versions.Events85(peer) then
            local tk,len,pt,at=payload:match('^~85|(%d+)|(%d+)|(%d+)|()')
            if not at or #tk>8 or #len>5 or #pt>8 or #payload-at>6145 then return end
            obj={t='fa',k='batch',season=A.season,run=historyRun,side=historySide,token=tonumber(tk),len=tonumber(len),pt=tonumber(pt),b85=payload:sub(at)}
        else obj=A.Wire.Decode(payload) end
        if type(obj)~='table' or obj.season~=A.season then return end
        if historyRun and (obj.t~='fa' or obj.run~=historyRun or obj.side~=historySide) then return end
        if mainChunk~=(obj.t=='m9') or mainRun and mainRun~=obj.run or mainChunk and mainLive~=(obj.k=='live') then return end
        T.Assembled(t,obj)
        handle(obj,peer,row,ch,t.first)
        if liveJournal then S.liveFinished[k]=now();if A.SyncDebug.Enabled() and obj.t=="entry" and obj.e then A.SyncDebug.RecordEvent("assembled",obj.e.id,id.." / "..total.." parts") end end
    end
end
local function transmit()
    local item=S.queue[1];local job
    -- First fingerprint request is control traffic. It can pass bulk/snapshots
    -- but not a fresh raid award or balance change.
    local rawIndex=1
    for i,v in ipairs(S.queue) do if v.m:sub(1,5)=='HF2?|' then rawIndex=i;item=v;break end end
    local threshold=item and item.m:sub(1,5)=='HF2?|' and -1 or 0
    for _,v in pairs(S.jobs)do
        if (not item or v.priority<threshold) and (not job or v.priority<job.priority or (v.priority==job.priority and v.serial<job.serial)) then job=v end
    end
    if job then
        if job.history and job.target and not A.Versions.Allows(job.target) and not (job.tag and job.tag:sub(1,9)=='K4repair:') then S.jobs[job.tag or job]=nil;return end
        local hdr=not job.direct and (job.mainLive and ('M9L|'..job.id) or job.main9 and ('M9D|'..job.mainRun..'|'..job.serial) or job.scopedHistory and ('H9|'..job.run..'|'..job.syncSide..'|'..job.serial) or (job.groupHistory and 'J2|' or 'D|')..job.id)
        item={m=job.direct or (hdr..'|'..job.i..'|'..job.n..'|'..job.s:sub((job.i-1)*(job.width or 178)+1,job.i*(job.width or 178))),target=job.target}
    end
    if not item then return end
    local fn=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not fn then if H.run then H.run.sendFailure='send API unavailable' end;return end
    -- A queued whisper can outlive guild membership. Re-check the actual
    -- route at the final send boundary, including every chunk and retry.
    local address=item.target and S.Address(item.target)
    if address then
        local row=member(address)
        if not row then
            if job then S.jobs[job.tag or job]=nil
            else table.remove(S.queue,rawIndex);if item.done then item.done(false) end end
            return
        end
        local k=C.RosterNameKey(address)
        if not S.WhisperAvailable(address,row) then stopWhispers(k);return end
        local state=whisperPeers[k] or {};whisperPeers[k]=state;state.sent=now()
    end
    local ok,res,code=pcall(fn,S.prefix,item.m,address and 'WHISPER' or 'GUILD',address)
    if ok and not (issecretvalue and issecretvalue(code)) and type(code)=='number' then res=code end
    if ok and not (issecretvalue and issecretvalue(res)) and (res==3 or (Enum and Enum.SendAddonMessageResult and res~=nil and res==Enum.SendAddonMessageResult.AddonMessageThrottle)) then
        if job and job.measure then job.measure.throttles=(job.measure.throttles or 0)+1;job.limitedAt=job.limitedAt or now() end
        if H.run then H.run.throttles=(H.run.throttles or 0)+1 end
        S.sendAfter=now()+1;return -- retry this exact chunk; never abandon a partially sent whisper
    end
    if not ok or (issecretvalue and issecretvalue(res)) or (res~=nil and res~=true and res~=0) then
        if job and job.fpTrace then A.SyncDebug.Handshake('serve',job.target,job.run,'sendfail') end
        A.SyncDebug.RecordEvent('send failed',job and (job.entryID or job.run or job.id) or item.target,(issecretvalue and issecretvalue(res)) and 'restricted' or res)
        S.diag.sendError=(issecretvalue and issecretvalue(res)) and 'restricted' or tostring(res):sub(1,80)
        if H.run then H.run.sendFailure=(item.target or 'GUILD')..': '..S.diag.sendError end
        -- A whisper to a disconnected peer must not block guild broadcasts.
        if item.target then if job then S.jobs[job.tag or job]=nil else table.remove(S.queue,rawIndex);if item.done then item.done(false) end end
        else S.sendAfter=now()+2 end
        return
    end
    T.Packet('TX',item.m,item.target,job)
    N.Sent(item.m);H.IO(item.target,#item.m);S.diag.tx=S.diag.tx+1
    if job then
        if job.measure then
            local m=job.measure
            if job.limitedAt then m.throttleWaitMs=(m.throttleWaitMs or 0)+math.floor((now()-job.limitedAt)*1000+.5);job.limitedAt=nil end
            if job.i==1 and job.fpTrace then A.SyncDebug.Handshake('serve',job.target,job.run,'firstChunk') end
            if job.i==1 and job.queuedAt then m.queueMs=(m.queueMs or 0)+math.floor((now()-job.queuedAt)*1000+.5) end
            m.bytes=(m.bytes or 0)+#item.m;m.packets=(m.packets or 0)+1
            if job.measureBatch then
                m.dataBytes=(m.dataBytes or 0)+#item.m
                if job.i==job.n then job.measureBatch.flushed=now() end
            end
        end
        if job.progressMeter and job.progressMeter.active then job.progressMeter.touched=now() end
        if job.syncSide and job.target and job.n>4 then A.FullHistory.Part(job.target,job.run,job.syncSide=='i' and 'r' or 'i',true) end
        if job.syncSide=='i' and H.run and H.run.selected[job.target or ''] and job.run==H.run.selected[job.target].run and job.n>4 then H.run.usefulAt=now() end
        job.i=job.i+1;if job.i>job.n then
        S.jobs[job.tag or job]=nil
        if job.repairable then A.SyncDebug.RecordEvent("submitted",job.repairable,job.id) end
        if job.repairable and job.n>1 and #job.s<=262144 then
            local used=0
            for key,other in pairs(S.liveSent) do
                if now()-other.finished>120 then S.liveSent[key]=nil
                else used=used+#other.s end
            end
            while used+#job.s>1048576 do
                local oldest;for key,j in pairs(S.liveSent) do if not oldest or j.finished<S.liveSent[oldest].finished then oldest=key end end
                if not oldest then break end;used=used-#S.liveSent[oldest].s;S.liveSent[oldest]=nil
            end
            S.liveSent[job.id]={finished=now(),s=job.s,n=job.n}
        end
        if job.fpTrace then A.SyncDebug.Handshake('serve',job.target,job.run,'sent') end
        if job.historyIDs and job.target then for _,id in ipairs(job.historyIDs) do H.Sent(job.target,id,job.run) end end
        if job.entryID and job.target then H.Sent(job.target,job.entryID,job.transferRun) end
    end else table.remove(S.queue,rawIndex);if item.done then item.done(true) end end
end
-- Keep the existing shared ten messages/second ceiling, throttle backoff and
-- live-job priority. Only the next eligible packet is sent; never catch up in bursts.
function S.Pump(t)
    if not S.outPending or S.inactive or not S.bound or not S.registered or t<(S.sendAfter or 0)
        or S.lastSend and t-S.lastSend<.1-1e-8 then return end
    if not currentGuild() then return end
    if not S.queue[1] and not next(S.jobs) then S.outPending=false;return end
    S.lastSend=t;transmit()
    S.outPending=S.queue[1]~=nil or next(S.jobs)~=nil
end
function S.CloseHistoryReply(c)
    T.Served(c)
    for k,j in pairs(S.jobs) do if j.target==c.peer and j.run==c.run and j.syncSide=='r' then S.jobs[k]=nil end end
end
function S.CloseHistoryPeer(c)
    for i=#S.queue,1,-1 do local m=S.queue[i]
        if m.target==c.peer and m.m:match('^HF2%?|([^|]+)|')==c.run then table.remove(S.queue,i) end
    end
    for k,j in pairs(S.jobs) do if j.run==c.run and j.target==c.peer and j.syncSide=='i' then S.jobs[k]=nil end end
end
function S.StopHistoryRun(r)
    -- Release only this initiator's requests, never live awards or unrelated transfers.
    for i=#(S.queue or {}),1,-1 do
        local m=S.queue[i].m
        if m:match('^FV%?|[^|]+|([^|]+)|')==r.id or m=='Y?|'..r.id or m=='RV?|'..A.version..'|'..r.id or m:match('^HF2%?|([^|]+)|')==r.id then table.remove(S.queue,i) end
    end
    for _,c in pairs(r.selected) do if c.peer then S.CloseHistoryPeer(c) end end
    for k,j in pairs(S.jobs or {}) do if j.run==r.id and j.history and j.syncSide~='r' then S.jobs[k]=nil end end
    if not S.inactive and S.registered and S.bound then
        for p,c in pairs(r.selected) do
            if A.Versions.Deep(p) then packet({t='fa',k='bye',side='i',run=c.run or r.id},p,2) end
            packet({t='hd',run=r.id},p,2)
        end
    end
end
local function lap(start,name)
    if start then
        local t=H.CPU();T.TickStep(name,t-start);return t
    end
end
function S.Tick()
    local mark=H.run and H.run.debug and H.CPU()
    local bound=S.Bind()
    if S.refreshProfile and (bound or S.suspended) then
        S.refreshProfile=nil
        if bound then C.RequestGuildRoster() end
        local u=A.UI
        if u and u.frame and u.frame:IsVisible() then u.Refresh() end
    end
    if not bound or not S.registered then S.inactive=true;return end
    if S.inactive then S.inactive=nil;S.lastHello=nil end
    S.Flush()
    mark=lap(mark,'bind + flush')
    if not S.repairAt or now()>=S.repairAt then
        S.repairAt=now()+2
        for id,j in pairs(S.liveSent) do if now()-j.finished>120 then S.liveSent[id]=nil end end
        for _,t in pairs(S.rx) do
            if t.live and now()-t.at>3 and now()-(t.lastAsk or -10)>5 and (t.tries or 0)<6 and A.Versions.Compact(t.peer) then
                local a={};t.askedParts=t.askedParts or {}
                for n=1,t.n do if not t.p[n] then a[#a+1]=n;t.askedParts[n]=true;if #a==8 then break end end end
                if #a>0 then if A.SyncDebug.Enabled() then A.SyncDebug.RecordEvent("missing parts",t.id,table.concat(a,',')) end;raw('F3?|'..t.id..'|'..table.concat(a,','),t.peer);t.tries=(t.tries or 0)+1;t.lastAsk=now();break end
            end
        end
    end
    -- Wait cheaply during a long pull, then read the current roster once.
    if not S.notesScanned and now()>=(S.scanAt or 0) then
        if N.pending and not notesReady() then S.scanAt=now()+1
        else
            S.scanAt=now()+60
            if A.Access.CanEdit(S.d) and A.SyncRaid then A.SyncRaid(false,true) end
        end
    end
    if not S.lastHello or now()-S.lastHello>=60 then
        S.lastHello=now()
        for k,t in pairs(S.liveFinished) do if now()-t>120 then S.liveFinished[k]=nil end end
        for k,t in pairs(S.rx)do if now()-(t.at or now())>120 then T.Incomplete(t);S.rxBytes=S.rxBytes-t.bytes;S.rx[k]=nil end end
        for k,t in pairs(S.pending) do if now()-t>=15 then S.pending[k]=nil end end
        for k,t in pairs(S.gapSent) do if now()-t>=8 then S.gapSent[k]=nil end end
        for id,t in pairs(S.liveSeen) do if C.Now()-t>90 then S.liveSeen[id]=nil end end
        for k,t in pairs(S.asked)do if now()-t>=60 then S.asked[k]=nil end end
    end
    if not N.asked and not S.firstRoster and (not N.rosterRetry or now()>=N.rosterRetry) then
        N.rosterRetry=now()+2
        local rows,complete=C.SharedGuildMembers();if complete then S.UseRoster(rows) end
    end
    mark=lap(mark,'roster + fragment cleanup')
    N.Tick(S.firstRoster)
    mark=lap(mark,'main directory')
    if S.rebuildAt and now()>=S.rebuildAt then
        if not S.projectJob and not next(S.verifying) and not next(S.staged) then
            S.rebuildAt=nil;if S.store.needsProjection then S.FullRebuild() end
        end
    end
    resumeInbox(now());retryOriginal(now());mark=lap(mark,'rebuild + inbox')
    if next(S.noteForks) then S.StepNoteRepair() end
    H.Tick();mark=lap(mark,'history + background')
    A.Versions.Tick(raw,S.firstRoster or H.login)
    if S.indexAt and now()>=S.indexAt then S.indexAt=nil;closeGaps() end
    for tag,v in pairs(S.awardRepeat) do if now()>=v.at and not S.jobs[tag] then
        S.awardRepeat[tag]=nil;if A.Access.CanEdit(S.d) then displayJob(v.body,tag) end
    end end
    for k,t in pairs(S.timers)do if now()>=t.at then S.timers[k]=nil;t.fn()end end
    mark=lap(mark,'timers + indexes')
    if not S.projectJob and S.applyAt and now()>=S.applyAt then
        S.applyAt=nil;apply()
    end
    mark=lap(mark,'apply records')
    if S.displayChanged then
        S.displayChanged=nil
        local u=A.UI
        if u and u.view=='Guild' and u.frame and u.frame:IsVisible() then u.RefreshGuild() end
    end
    if S.noteRefresh and now()>=S.noteRefresh then
        S.noteRefresh=nil
        local u=A.UI
        if A.SyncRaid and (S.d.activeRaid or (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid())) then A.SyncRaid(false) end
        if u and u.frame and u.frame:IsVisible() then
            if u.view=='Guild' then u.RefreshGuild() elseif u.view=='Raid' then u.Refresh() end
        end
    end
    lap(mark,'roster + UI refresh')
    if not S.frame and S.outPending then S.Pump(now()) end
end
function S.MainStatus()
    if not S.registered then return 'Main sync: channel unavailable' end
    if not S.Bind() then return 'Main sync: '..(S.bindStatus or 'waiting for guild') end
    local rows=S.Directory(S.d) or S.notes
    local count=0;for _,r in pairs(rows) do if r.value.main then count=count+1 end end
    local s,m=S.diag,N.metrics or {}
    local pending=N.pending and rows==N.observed
    local source=pending and ' links from Officer Notes' or ' confirmed character links'
    local status=pending and 'waiting for history before sharing' or m.wait or 'local lookup'
    return 'Main sync: '..count..source..' | directory sent '..(m.tx or 0)..', received '..(m.rx or 0)..' | '..status..' | directory partner: '..(m.partner or 'none')..
        (s.unmatched and (' | unmatched: '..s.unmatched..' ('..s.unknown..')') or '')..
        (s.sendError and (' | last send error: '..s.sendError) or '')
end
function S.HistoryStatus()
    if not S.registered or not S.Bind() then
        local r=R.run;if r and not r.done and r.ids and #r.ids>0 then
            return ('History sync: %s %d/%d'):format(r.legacy and 'migrating old history' or 'repairing local records',r.i-1,#r.ids)
        end
        return 'History sync: '..(S.bindStatus or 'waiting for guild')
    end
    local n,waiting=0,0;for _,v in pairs(S.head) do n=n+v.n end;for _ in pairs(S.staged) do waiting=waiting+1 end
    for _ in pairs(S.store.openReceipts or {}) do n=n+1 end
    local gaps=0;for _ in pairs(missingParents()) do gaps=gaps+1 end
    local recovery=A.LocalHistory.Recovery(S.d) and ' | Local history recovery: sync with a member who has the missing records.' or ''
    local status=H.run and (' | '..A.SyncDebug.Brief(H.run)) or (H.last and (' | '..H.last) or '')
    if S.diag.notesRepaired then status=status..' | Main revisions repaired automatically: '..S.diag.notesRepaired end
    if next(S.noteForks) then status=status..' | verifying conflicting Main revisions'
    elseif S.store.conflict then status=status..' | unresolved history conflict: '..S.store.conflict:sub(1,12) end
    if R.run and R.run.done then status=status..' | startup checks: '..(R.run.i-1) end
    return ('History sync: %d transactions applied | %d waiting for earlier entries | %d history events | missing parents: %d | journal: %s | fingerprint: %s'):format(n,waiting,#S.d.ledger,gaps,digest():sub(1,12),(A.FullHistory.ReadyRoot() or 'pending'):sub(1,12))..(' | startup: %s %.1f ms'):format(S.startupMode,S.startupMs)..status..recovery..(S.projectError and S.projectError.epoch==A.FullHistory.epoch and (' | last replay error: '..S.projectError.reason) or '')..(S.store.damaged and (' | unverified local record: '..next(S.store.damaged):sub(1,12)) or '')
end
function S.RefreshHistory()
    if not S.registered or not S.Bind() then return S.HistoryStatus() end
    return H.Start('full')
end
function S.RefreshMains()

    if not S.registered or not S.Bind() then return S.MainStatus() end
    if S.manualAt and now()-S.manualAt<15 then return S.MainStatus() end
    if N.rx then return 'Main sync: already running.' end
    S.manualAt=now();C.RequestGuildRoster()
    if A.SyncRaid then A.SyncRaid(false,true) end
    N.Query('manual');return 'Main sync: looking for a directory.'

end
-- Full sync only: original IDs bind the writer stream and original guild/season.
-- The peer supplies history; preserve original authors and reject damaged bodies.
function S.FullCheck(e,checked)
    envelope(e,checked)
    if e.body.base then J.Validate(e.body.base,nil,verifyStep) elseif e.body.op.restore then J.Validate(e.body.op.restore,nil,verifyStep) end
    for _,event in ipairs(e.body.op and e.body.op.events or {}) do
        assert(event.season==A.season and C.FullNameKey(event.actor)==e.body.by,'Invalid full history author.')
    end
end
-- Only a previously unreferenced, pure directory revision can be replaced.
-- Other originals are immutable. Requests use the existing guild protocol:
-- the successor identifies the full replacement ID even on a fresh install.
do
local function available()
    return currentGuild() and not S.store.damaged and not A.db.pendingLocalHistoryClear
        and not (A.HistoryFingerprint.p and A.HistoryFingerprint.p.audit)
end
function S.HistoryBlocked()
    return S.store and S.store.conflict or S.noteForks and next(S.noteForks)
end
local function isolated(q)
    local g=S.store
    local stream=S.streams[q.pk] or {}
    local archive=A.db.noteRepairArchive and A.db.noteRepairArchive[q.old.id]
    if g~=q.store or g.entries[q.old.id]~=q.old or stream[q.seq]~=q.old.id or stream[q.seq+1]~=(q.localChild and q.localChild.id)
        or (q.localChild and g.entries[q.localChild.id]~=q.localChild)
        or (q.anchor and g.entries[stream[q.seq+2]]~=q.anchor)
        or (archive and archive.replacement~=q.want) then return false end
    local function blocked(e)
        local b=e.body
        if b.pk==q.pk and b.seq==q.seq and e.id~=q.old.id and e.id~=q.want then return true end
        if b.pk==q.pk and b.seq==q.seq+1 and (b.deps[q.pk]~=q.want or q.middleID and e.id~=q.middleID) then return true end
        for _,id in pairs(b.deps) do if id==q.old.id then return true end end
    end
    for id,e in pairs(g.entries) do
        if blocked(e) or (e.body.pk==q.pk and e.body.seq==q.seq and id~=q.old.id) then return false end
    end
    for _,e in pairs(S.staged) do if blocked(e) then return false end end
    for _,e in pairs(g.noteProofs or {}) do if blocked(e) then return false end end
    for id,data in pairs(g.inbox or {}) do
        if id==q.old.id or type(data)~='string' or data:find(q.old.id,1,true) then return false end
    end
    return true
end
-- A conflict between actual transactions cannot be resolved by a vote, a
-- longer sequence or a later timestamp. Preserve evidence and withhold decay.
local function conflict(id,peer,e)
    if S.store.conflict or not officer(member(peer)) then return end
    S.store.conflict=id
    S.store.conflictInfo={peer=peer,other=e.id,at=C.Now()}
    A.Print('Guild history conflict ['..id:sub(1,12)..']. Local records kept. Decay is paused.')
end
local function offer(q,e)
    local b=e.body
    if b.pk~=q.pk then return end
    if b.seq==q.seq and e.id==q.want then q.note=q.note or e;return true end
    if b.seq==q.seq+1 and (not q.middleID or q.middleID==e.id) and b.deps and type(b.deps)=='table' and b.deps[q.pk]==q.want then
        q.middleID=e.id;q.middle=q.middle or e;return true
    end
end
function S.NoteReply(e,peer)
    if not X.ValidHex(e.id,64) or not X.ValidHex(e.body.pk,64) then return end
    local q=S.noteForks[e.body.pk]
    if q and peer==q.peer and A.Versions.Allows(peer) then return offer(q,e) end
end
-- Called only after normal full validation. Hold the batch receipt until both
-- bodies have been checked and stored. Direct replies are verified separately.
function S.ResolveNote(e,peer,done,context)
    local b=e.body
    local stream=S.streams[b.pk]
    if not stream then return end
    local n=b.seq;local slot=stream[n]
    if slot==e.id then return end
    local want=e.id
    if not slot then
        n=n-1;slot=stream[n];want=b.deps[b.pk]
        if not slot or slot==want then return end
    end
    local old=S.store.entries[slot]
    if not old or not available() or not A.Versions.Allows(peer) then return end
    if old.body.v~=5 or (b.seq==n and b.v~=5) then
        conflict(old.id,peer,e)
        return
    end
    local child=S.store.entries[stream[n+1]]
    if child and (child.body.deps[b.pk]~=want or not J.Equal(b.op,old.body.op)) then return end
    if b.by~=old.body.by or archivedNote(want) then return end
    if b.seq==n and b.deps[b.pk]~=old.body.deps[b.pk] then return end
    local q=S.noteForks[b.pk]
    if not q then
        local anchor=S.store.entries[stream[n+2]]
        -- Without a local anchor the only acceptable source of the pair is
        -- an officer. With one, exact IDs are already pinned by local history.
        if not child and not anchor and not officer(member(peer)) then return end
        local middleID=anchor and anchor.body.deps[b.pk] or (b.seq==n+1 and e.id or nil)
        if b.seq==n+1 and e.id~=middleID then return end
        q={store=S.store,peer=peer,old=old,pk=b.pk,seq=n,want=want,anchor=anchor,
            middleID=child and child.id or middleID,middle=child,localChild=child,at=now(),wait={},context=context}
        if not isolated(q) then
            if anchor then conflict(old.id,peer,e) end
            return
        end
        S.noteForks[b.pk]=q
    end
    if q.want~=want or q.old~=old or not offer(q,e) then return end
    if done then
        q.context=q.context or context
        q.wait[context]=q.wait[context] or {}
        q.wait[context][e.id]=done
    end
    return true
end
-- A stored successor already names the exact missing original. Ask a
-- compatible history partner on contact, even if its batch travels the other way.
function S.RequestLinkedNote(peer)
    if not available() or not A.Versions.Allows(peer) then return end
    for id,gap in pairs(S.noteGaps or {}) do
        local child=gap.child
        local old=S.store.entries[id]
        if old and not S.noteForks[old.body.pk] and now()>=(gap.nextTry or 0) then
            gap.nextTry=now()+45
            local pk=old.body.pk
            local q={store=S.store,peer=peer,old=old,pk=pk,seq=old.body.seq,want=child.body.deps[pk],
                localChild=child,middle=child,middleID=child.id,at=now(),wait={}}
            if not archivedNote(q.want) and isolated(q) then S.noteForks[pk]=q end
        end
    end
end
-- Sorting a thousand old envelopes and rebuilding their fingerprint in the
-- commit callback can stall a frame. Use the same validators and ordering on
-- an unpublished candidate. Live writes invalidate it, never the originals.
local function prepareRepair(q)
    local g,epoch=q.store,A.FullHistory.epoch
    local entries={}
    for id,e in pairs(g.entries) do
        verifyStep()
        if epoch~=A.FullHistory.epoch or g~=S.store then return end
        if id~=q.old.id then entries[id]=e end
    end
    entries[q.note.id]=q.note;entries[q.middle.id]=q.middle
    local index=buildIndex(entries,g.damaged,nil,verifyStep)
    if epoch~=A.FullHistory.epoch or g~=S.store then return end
    local fp=A.HistoryFingerprint.PrepareRepair(g,entries,verifyStep)
    if epoch==A.FullHistory.epoch and g==S.store then
        q.plan={index=index,fp=fp,epoch=epoch}
    end
end
local function install(q)
    local g,id,e,m=q.store,q.old.id,q.note,q.middle
    -- All checks are complete. Archive outside the shared profile before
    -- replacing the single note. Save the original envelopes without edits.
    A.db.noteRepairArchive=A.db.noteRepairArchive or {}
    A.db.noteRepairArchive[id]=A.db.noteRepairArchive[id] or
        {entry=q.old,replacement=e.id,successor=m.id,profile=A.db.profile,at=C.Now(),peer=q.peer}
    g.startup=nil;g.mainDigests=nil
    if g.exactNumbers then g.exactNumbers[id]=nil end
    if g.numberTags then g.numberTags[id]=nil end
    g.noteProofs[id]=nil
    local function purge(rows)
        for k,r in pairs(rows or {}) do if r.entry.id==id then rows[k]=nil end end
    end
    purge(g.directoryLinks);purge(g.mainLabels and g.mainLabels.rows)
    g.needsProjection=true;S.tail=nil;S.rebuildReason='isolated note repair';S.rebuildAt=now()+.45
    g.entries[id]=nil
    A.HistoryFingerprint.CommitRepair(q.plan.fp)
    A.HistorySections.Reset()
    for _,v in ipairs(q.localChild and {e} or {e,m}) do
        g.entries[v.id]=v;R.Remember(g,v);clearInbox(v.id)
        S.staged[v.id]=nil;S.independent[v.id]=nil;g.noteProofs[v.id]=nil
        A.FullHistory.Changed(v.id)
    end
    resetIndex(nil,nil,q.plan.index);S.noteRefresh=now()+.35
    if q.context then S.transfer=q.context end
end
local function step(q)
    if q.error or not available() or q.store~=S.store or not A.Versions.Allows(q.peer)
        or (not q.localChild and not q.anchor and not officer(member(q.peer))) or now()-q.at>45 then return false end
    local c=q.context
    if c and (c.failed or c.retired or c.reported or (c.initiator and (not H.run or H.run.selected[c.peer]~=c))
        or (not c.initiator and A.FullHistory.watch[c.peer]~=c)) then return false end
    if not (q.note and q.middle) then
        if not q.retry or now()>=q.retry then
            q.retry=now()+8
            if not q.note or q.middleID then
                io.raw('P?|'..(not q.note and q.want or q.middleID),q.peer)
            else
                S.serial=S.serial+1
                io.packet({t='hr',run=S.nonce..'-'..S.serial,pk=q.pk,a=q.seq+1,z=q.seq+1,prev=q.want},q.peer,1)
            end
        end
        return
    end
    if not q.plan or q.plan.epoch~=A.FullHistory.epoch then
        if not q.checking then
            q.checking=verifyJob('note:'..q.old.id,function()
                for _,v in ipairs({q.old,q.note,q.middle,q.anchor}) do S.FullCheck(v) end
                prepareRepair(q)
            end,function() q.checking=nil end,function() q.error=true end)
        end
        return
    end
    if S.projectJob or next(S.verifying) or next(S.created) or (S.dirty and next(S.touched or {})) then return end
    local b,m=q.note.body,q.middle.body
    if q.localChild and not J.Equal(b.op,q.old.body.op) then return false end
    if b.v~=5 or b.by~=q.old.body.by or (q.anchor and q.anchor.body.by~=b.by)
        or b.deps[q.pk]~=q.old.body.deps[q.pk] or m.by~=b.by or m.deps[q.pk]~=q.note.id
        or m.clock<=b.clock or not consistent(q.note,q.note) or not consistent(q.middle,q.note) then return false end
    if not isolated(q) then conflict(q.old.id,q.peer,q.note);return false end
    install(q)
    return true
end
function S.StepNoteRepair()
    for pk,q in pairs(S.noteForks) do
        local ok=step(q)
        if ok~=nil then
            S.noteForks[pk]=nil
            for c,callbacks in pairs(q.wait) do
                if ok and c.give then c.give[q.old.id]=nil end
                for id,done in pairs(callbacks) do done(ok, id==q.want and 'repair' or 'add') end
            end
            if ok then
                S.diag.notesRepaired=(S.diag.notesRepaired or 0)+1
                S.notesScanned=nil;S.scanAt=now()+1
                if next(S.staged) then S.applyAt=now()+.15 end
                A.Print('Main history repaired automatically. Original note archived locally.')
            end
        end
    end
end
end
function S.FullPut(e,context)
    if not currentEntry(e) then return nil,'record belongs to another season or protocol' end
    if e.body.g~=S.scope or not currentGuild() then return nil,'record belongs to another guild or realm' end
    local old=S.store.entries[e.id]
    if old and not (S.store.damaged and S.store.damaged[e.id]) then return end
    if not consistent(e) then
        -- A damaged row's old metadata is not evidence against its exact original.
        resetIndex();if not consistent(e) then return nil,'conflict' end
    end
    if S.store.damaged then S.store.damaged[e.id]=nil;if not next(S.store.damaged) then S.store.damaged=nil end end
    S.store.entries[e.id]=e;R.Remember(S.store,e);clearInbox(e.id)
    S.staged[e.id]=nil;S.independent[e.id]=nil
    if not S.store.needsProjection and not S.store.openReceipts and not S.held then
        S.tail={last=S.lastEntry,list={}}
    end
    if old or e.body.base or e.body.op and e.body.op.restore then
        S.tail=nil;S.rebuildReason=old and 'repair' or 'restore or baseline'
    end
    if S.tail then S.tail.list[#S.tail.list+1]=e end
    if context then S.transfer=context end
    if next(S.staged) then S.applyAt=S.applyAt or now()+.15 end
    S.store.needsProjection=true;S.rebuildAt=now()+.45
    if e.body.v==5 then N.Verified(e.id,'history');indexNotes(e);S.store.noteProofs[e.id]=nil;S.noteRefresh=S.noteRefresh or now()+.35 end
    S.streams[e.body.pk]=S.streams[e.body.pk] or {};S.streams[e.body.pk][e.body.seq]=e.id
    local h=S.high[e.body.pk]
    if not h or h.n<e.body.seq then S.high[e.body.pk]={n=e.body.seq,id=e.id} end
    S.maxClock=math.max(S.maxClock,e.body.clock)
    A.FullHistory.Changed(e.id)
    return old and 'repair' or 'add'
end
-- Keep transfers private until their comparison finishes. A contiguous suffix
-- needs only the new writer slots; older gaps/replacements need one replay.
function S.FullRebuild(final)
    if S.store.damaged or S.dirty and next(S.created) or next(S.verifying) or S.projectJob then return false end
    if S.projectError and S.projectError.epoch==A.FullHistory.epoch then return false end
    if not S.store.needsProjection then return not S.store.openReceipts end
    local c=S.transfer
    if c and not final and not (c.failed or c.reported or c.retired)
        and (c.initiator and H.run and H.run.selected[c.peer]==c or A.FullHistory.watch[c.peer]==c) then
        S.rebuildAt=now()+1;return false
    end
    S.transfer=nil
    startProjection('history',function(job,step)
        local tail=S.tail
        if tail then
            local heads={}
            for pk,h in pairs(S.head) do heads[pk]=h end
            tail.list=J.OrderEntries(tail.list,step)
            local last=tail.last
            for _,e in ipairs(tail.list) do
                step('suffix')
                if last and not J.Compare(last,e) or not linked(e,heads,S.store.entries) then tail=nil;break end
                heads[e.body.pk]={n=e.body.seq,id=e.id};last=e
            end
        end
        if tail then
            -- A cancelled partial suffix must be reconstructed from originals.
            S.tail=nil
            for _,e in ipairs(tail.list) do
                identify(job,e)
                if not incremental(e,step) then tail=nil;break end
            end
        end
        if not tail then
            step('index')
            resetIndex(nil,step)
            replaceProjection(S.store.entries,S.rebuildReason or 'gap or shared context',step)
        else
            local last=tail.last
            for _,e in ipairs(tail.list) do S.head[e.body.pk]={n=e.body.seq,id=e.id};last=e end
            S.lastEntry=last;S.digest=nil;S.historyOrder=nil
            if A.Group then A.Group.RefreshBinding(S.d) end
        end
        S.tail=nil;S.rebuildReason=nil;S.projectError=nil
        S.store.needsProjection=nil;S.dirty=false;T.Projected();A.HistorySections.nextArchive=true
        if next(S.staged) then S.applyAt=now()+.15 end
        if S.pendingLive then
            local list={}
            for id,e in pairs(S.pendingLive) do if not (S.held and S.held[id]) then list[#list+1]=e end end
            table.sort(list,J.Compare)
            for _,e in ipairs(list) do S.pendingLive[e.id]=nil;notify(e) end
            if not next(S.pendingLive) then S.pendingLive=nil end
        end
        if A.UI then A.UI.Refresh() end
    end)
    return false
end
function S.StepProjection(stop)
    local j=S.projectJob
    if j.store~=S.store or j.db~=S.d or j.epoch~=A.FullHistory.epoch or S.dirty and next(S.created) then
        S.projectJob=nil;S.rebuildAt=now()+.35
        if next(S.staged) then S.applyAt=S.rebuildAt end
        if A.SyncDebug.Enabled() then projectionLog(j.reason..' | stale snapshot discarded: '..j.phase) end
        return
    end
    j.stop=stop
    local start=H.CPU()
    local ok,why=coroutine.resume(j.co)
    local elapsed=H.CPU()-start;j.cpu=j.cpu+elapsed;j.peak=math.max(j.peak,elapsed)
    if ok and coroutine.status(j.co)~='dead' then return end
    S.projectJob=nil
    local id=j.entry and j.entry.id or 'state'
    local attempt=(S.retries[id] or 0)+1
    if A.SyncDebug.Enabled() then
        local n=0;for _ in pairs(S.staged) do n=n+1 end
        local message=('%s | %s %s %s | queue %d attempt %d | CPU %.2f ms step %.2f ms peak %.2f ms | %s'):format(
            j.reason,j.phase,id:sub(1,12),j.kind or '-',n,attempt,j.cpu,elapsed,j.peak,ok and 'done' or tostring(why):sub(1,180))
        projectionLog(message)
    end
    if not ok then
        S.retries[id]=attempt
        if j.reason=='live' then
            if attempt>=2 then S.blocked[id]=j.epoch end
            if next(S.staged) then S.applyAt=now()+math.min(60,5*attempt) end
        elseif attempt==1 and tostring(why):find('script ran too long',1,true) then S.rebuildAt=now()+5
        else S.projectError={epoch=j.epoch,reason=tostring(why):sub(1,240)} end
        report(why)
    end
end
io.verify=verifyJob
io.missing=missingParents;io.digest=digest;io.raw=raw;io.packet=packet;io.entry=entry;io.member=member
directoryIO.packet=packet;directoryIO.raw=raw
directoryIO.apply=function(k,r)
    -- MainDirectory verifies the season-bound snapshot. Revisions are not journal envelopes.
    if not applyLink(k,r) then return false end
    local saved=S.store.directoryLinks or {};S.store.directoryLinks=saved;saved[k]=r
    S.noteRefresh=S.noteRefresh or now()+.35
    return true
end
function S.Init()
    if S.frame then return end
    if not A.Perf.login then A.Perf.BeginLogin() end
    S.nonce=tostring(C.Now())..'-'..tostring(math.random(1,99999999))
    local fn=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if fn then
        local ok,res,code=pcall(fn,S.prefix)
        if ok and type(code)=='number' then res=code end
        S.registered=ok and (res==nil or res==true or res==0 or res==1)
        pcall(fn,S.prefix..'R')
    end
    local f=CreateFrame('Frame');S.frame=f
    for _,ev in ipairs({'CHAT_MSG_ADDON','CHAT_MSG_SYSTEM','GUILD_ROSTER_UPDATE','PLAYER_LOGIN','PLAYER_LOGOUT','PLAYER_GUILD_UPDATE'})do f:RegisterEvent(ev)end
    f:SetScript('OnEvent',function(_,event,...)
        local ok,err
        local start=(H.Enabled() or A.SyncDebug.Enabled()) and H.CPU();if event=='CHAT_MSG_ADDON' then ok,err=pcall(A.Perf.Run,'receive',S.Receive,...)
        elseif event=='CHAT_MSG_SYSTEM' then ok,err=pcall(failedWhisper,...)
        elseif event=='PLAYER_LOGOUT' then ok,err=pcall(function() if A.Group then A.Group.results=nil end;S.Flush();A.Startup.Save(S) end)
        else C.InvalidateRoster();S.members=nil;S.rankRetry=nil
            if event=='PLAYER_LOGIN' then H.entered=true end
            S.SelectGuild()
            if event~='GUILD_ROSTER_UPDATE' then S.lastHello=nil;S.firstRoster=nil
            end -- Core coalesces roster events and supplies fresh rows via UseRoster.
            return
        end
        if start then H.FrameTime(H.CPU()-start,event) end
        if not ok then report(err)end
    end)
    local elapsed=0
    local function task(name,fn,...)
        local at=H.CPU()
        local ok,err=pcall(A.Perf.Run,name,fn,...)
        if not ok then report(err) end
        A.Perf.Sample(name,at)
        if H.run and H.run.debug then H.FrameTime(H.CPU()-at,name,#(S.verifyQueue or {})) end
    end
    f:SetScript('OnUpdate',function(_,dt)
        S.clock=S.clock+dt;elapsed=elapsed+dt
        local from=H.CPU()
        local combat=InCombatLockdown and InCombatLockdown()
        local budget=H.run and H.run.mode=='full' and dt<.034 and not combat and 3 or 1.3
        -- Preserve the slow-frame ceiling for both ends of a transfer,
        -- including queued receipts and the last section after a pull ends.
        if not combat and dt>.05 and (S.loadingJob or H.run or historyWork()
            or next(A.FullHistory.watch or {})) then budget=math.min(5,dt*30) end
        -- Leave headroom for finishing the last unit and accounting for it.
        S.frameStop=from+budget-math.min(.25,budget*.06)
        if S.loadingJob then
            local ok,err=pcall(S.Bind)
            if not ok then report(err) end
        else
            if elapsed>=.08 then
                elapsed=0;task('tick',S.Tick)
                if H.run and H.run.mode=='full' then task('watchdog',H.Watchdog) end
            end
            if S.early then
                for i=1,4 do
                    if H.CPU()>=S.frameStop then break end
                    local msg=table.remove(S.early,1)
                    if not msg then S.early=nil;break end
                    task('login inbox',S.Receive,msg[1],msg[2],msg[3],msg[4])
                    if not S.early then break end
                end
            end
            -- Send due traffic first. If the queue is empty, the worker may
            -- create the first ACK or batch during this very frame.
            local t=now()
            local due=t>=(S.sendAfter or 0) and (not S.lastSend or t-S.lastSend>=.1-1e-8)
            if due and S.outPending and H.CPU()<S.frameStop then task('send',S.Pump,t);due=false end
            local main=N.work and N.work[1]
            local work=historyWork()
            if (main or work) and not currentGuild() then
                S.SelectGuild();main=nil;work=nil
            end
            if main and work then S.mainFirst=not S.mainFirst end
            if main and work and S.mainFirst then
                local at=H.CPU()
                if at<S.frameStop then task('mains',N.Work,at+(S.frameStop-at)*.4) end
            end
            if work and H.CPU()<S.frameStop then task('work',S.Work,S.frameStop) end
            if main and N.work[1] and H.CPU()<S.frameStop then task('mains',N.Work,S.frameStop) end
            if due and S.outPending and H.CPU()<S.frameStop then task('send',S.Pump,t) end
        end
        S.frameStop=nil
        A.Perf.Frame(from,budget)
    end)
    local from=H.CPU();S.Bind();A.Perf.Frame(from,1.3)
end
