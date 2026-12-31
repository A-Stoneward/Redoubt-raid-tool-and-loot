local _,A=...
-- Ephemeral group notices and loot offers. Never writes received data to EP/GP.
local G={prefix='RRT_G5S'..A.season,queue={},incoming={},seen={},offers={},published=setmetatable({},{__mode='k'}),serial=0,clock=0};A.Group=G
local C,B=A.Compat,A.Backup
local function now()return C.Now()end
local function key(n)return C.NameKey(n)end
local function plain(s,max)return type(s)=='string' and #s>0 and #s<=(max or 200) and not s:find('[%c|]')end
local function number(n)return type(n)=='number' and n==n and math.abs(n)<1000000000000 end
function G.Channel()
    if IsInRaid and IsInRaid() then return 'RAID' end
    if IsInGroup and IsInGroup() then return 'PARTY' end
end
-- A one-person raid shell still returns IsInRaid() on some Forever builds.
-- Remember the original group category; an instance party cannot keep a
-- disbanded home raid alive. Count offline members as present.
local function safe(fn,...)
    if fn then local ok,v=pcall(fn,...);if ok and not (issecretvalue and issecretvalue(v)) then return v end end
end
local HOME=LE_PARTY_CATEGORY_HOME or 1
local INSTANCE=LE_PARTY_CATEGORY_INSTANCE or 2
local function category()
    if safe(IsInGroup,HOME) or safe(IsInRaid,HOME) then return HOME end
    if safe(IsInGroup,INSTANCE) or safe(IsInRaid,INSTANCE) then return INSTANCE end
end
function G.HasParty(cat)
    if cat and not (safe(IsInRaid,cat) or safe(IsInGroup,cat)) then return false end
    if not cat and not G.Channel() then return false end
    local n=safe(GetNumGroupMembers,cat)
    if type(n)=='number' then return n>=2 end
    return (cat and (safe(IsInRaid,cat) or safe(IsInGroup,cat))) or G.Channel()~=nil
end
-- Display/transport roster, never used to authorize an EP/GP award.
local cachedRows,cacheChannel,cacheDB,expires,rosterVersion,completeRows=nil,nil,nil,0,0,false
local function roster()
    local ch=G.Channel();local db=A.db and A.Data()
    if not cachedRows or ch~=cacheChannel or db~=cacheDB or G.clock>=expires then
        cachedRows=A.Loot.Roster();cacheChannel=ch;cacheDB=db;rosterVersion=rosterVersion+1
        local n=safe(GetNumGroupMembers)
        local complete=#cachedRows>0 and (not n or n==#cachedRows)
        completeRows=complete;expires=G.clock+(complete and 60 or 1)
    end
    return cachedRows
end
function G.RosterMember(name)
    if G.Channel() then return C.MatchMember(name,roster()) end
end
function G.Member(name)
    local wanted=key(name);if not wanted or not G.Channel() then return false end
    return G.RosterMember(name)~=nil
end
local function refresh()
    if A.UI and A.UI.dropShown and A.UI.RefreshDrop then A.UI.RefreshDrop() end
    if A.UI and A.UI.RefreshLootTab then A.UI.RefreshLootTab() end
end
-- Local ledger IDs can coincide across hosts. A run is identified by its
-- raid-start event, timestamp and the character who started it, never its name.
local function scope(id,start,owner)
    local who=C.FullNameKey(owner)
    if who and id and start then return string.format('%.0f',id)..';'..start..';'..who end
end
local function raidScope(d,id)
    local r=id and d.raids[id]
    if r then return scope(id,r.start,r.owner or A.Drops.Owner(d,id)) end
end
-- Never use the last saved guild's run, timers or officer settings while its
-- profile is suspended. Party-only state can still live in memory.
local guestStore
function G.LocalStore()
    if not (A.Sync and A.Sync.suspended) then return A.db end
    guestStore=guestStore or {profile='Guest'}
    return guestStore
end
-- One current/last run per character and profile. Never serialize a DB/frame reference.
local function memory()
    if not A.db then return end
    local actor=C.FullNameKey(C.Actor());if not actor or actor=='local' then return end
    local db=G.LocalStore()
    local key=(db.profile or '')..':'..actor
    db.groupRuns=db.groupRuns or {}
    return db.groupRuns,key
end
function G.RunMemory(k,r,id)
    local store,key=memory();if not store or not k then return end
    local m=store[key]
    if (not m or m.scope~=k) and r and id then
        m={scope=k,id=id,start=r.start,owner=r.owner or A.Drops.Owner(A.Data(),id),name=r.name};store[key]=m
    end
    return m and m.scope==k and m or nil
end
function G.Started(d,id,r)
    if not A.db or d~=A.Data() then return end
    local m=G.RunMemory(raidScope(d,id),r,id)
    if m then m.grouped=G.HasParty() or false;m.controller=true;m.category=category();m.left=nil;m.detaching=nil;m.groupGUID=G.groupGUID end
    G.binding=id;G.bindingDB=d;G.uncertain=nil;G.departure=nil
end
local function lastRun() local t,k=memory();return t and t[k] end
function G.Detached(d)
    if not d.activeRaid then return false end
    local m=lastRun()
    return m and m.left and m.scope==raidScope(d,d.activeRaid) or false
end
function G.Offline(owner)
    if not owner then return false end
    local row=C.MatchMember(owner,roster());return row and row.online==false
end
-- If the recorded source is offline, elect one online reader to repeat its last
-- complete copy. Relayed data is display-only, and never an input to GP awards.
function G.Replica(offline,preferred)
    if not G.Offline(offline) then return end
    local best
    for _,r in ipairs(roster()) do if r.online~=false and C.FullNameKey(r.name)~=C.FullNameKey(offline) and A.Sync.GroupPeer(r) then
        if C.FullNameKey(r.name)==C.FullNameKey(preferred) then return r.name end
        if not best or C.FullNameKey(r.name)<C.FullNameKey(best) then best=r.name end
    end end
    return best
end
local function leaderIs(n)
    local who=C.FullNameKey(n)
    for _,u in ipairs(A.Monitor.Units()) do if safe(UnitIsGroupLeader,u) and C.FullNameKey(C.Identity(u))==who then return true end end
    return false
end
function G.RefreshBinding(d)
    if not d then return end
    local m=lastRun();local id=m and m.id;local r=id and d.raids[id]
    if G.bindingDB~=d then G.binding=nil;G.bindingDB=d end
    local good=m and not m.left and not m.detaching and (not G.groupGUID or not m.groupGUID or m.groupGUID==G.groupGUID) and
        not G.closedRaids[m.scope] and (not r or (not r.finish and not r.pendingStart and raidScope(d,id)==m.scope))
    if good and not G.binding then
        if not m.grouped and not G.Channel() and key(m.owner)==key(C.Actor()) then G.binding=id
        elseif m.grouped and G.Channel() and (m.groupGUID and m.groupGUID==G.groupGUID or
            leaderIs(m.owner) and (key(m.owner)~=key(C.Actor()) or (r and G.Continuity(d,id)))) then G.binding=id end
    end
    if not good or G.binding~=id or m.grouped and not G.Channel() then G.binding=nil end
    d.activeRaid=G.binding and r and id or nil
    return d.activeRaid
end
function G.Continuity(d,id)
    local r=d.raids[id];if not r then return end
    local me=key(C.Actor());local shared,total=0,0
    for _,v in ipairs(r.latestSnapshot or {}) do if key(v.character)~=me then total=total+1;if G.Member(v.character) then shared=shared+1 end end end
    return shared>0 and shared*2>total
end
function G.BoundRaid(d) return G.RefreshBinding(d) end
function G.CurrentScope()
    local d=A.Data();G.RefreshBinding(d);local m=lastRun()
    return G.binding and m and m.scope or nil
end
function G.Ambiguous(d)
    if G.CurrentScope() then return false end
    local m=lastRun()
    if m and m.grouped and not m.left and d.raids[m.id] and not d.raids[m.id].finish and G.Channel() and
       (not G.groupGUID or m.groupGUID==G.groupGUID) then return true end
    for id,r in pairs(d.raids) do if not r.finish and not r.pendingStart and G.Channel() and
       (not m or not m.left or m.id~=id) and (leaderIs(r.owner) and key(r.owner)~=key(C.Actor()) or G.Continuity(d,id)) then return true end end
    return false
end
G.closedRaids={}
local function closeScope(k)
    if not k then return end
    G.closedRaids[k]=true
    local m=G.RunMemory(k)
    if m then
        local d=A.Data()
        for id,s in pairs(d.lootSessions or {}) do if s.transient and s.raid==m.id then d.lootSessions[id]=nil end end
        A.Loot.Invalidate()
    end
    if m then m.left=true;m.grouped=nil;m.capture=nil;m.feed=nil;m.offers=nil;m.copies=nil end
    if G.remoteRaid and G.remoteRaid.scope==k then G.remoteRaid=nil end
    if m and G.binding==m.id then G.binding=nil;A.Data().activeRaid=nil end
    for id,o in pairs(G.offers) do if o.scope==k then G.offers[id]=nil end end
    if G.current and not G.offers[G.current] then G.current=nil end
end
function G.Reset(silent)
    A.Loot.preview=nil
    if G.repeatOpen and G.repeatOpen.session.waitingOpen then
        G.repeatOpen.session.waitingOpen=nil
        G.repeatOpen.session.status='cancelled'
    end
    G.repairCache={};G.nextRecovery=nil
    G.copyScope=nil;G.copies=nil;G.fastWait=nil;G.repeatOpen=nil;G.results=nil;G.fastReply=nil
    G.readyVersion=nil
    if A.DropWire then A.DropWire.Reset() end
    G.waitingOffers=nil;G.remoteRaid=nil;G.queue={};G.incoming={};G.offers={};G.published=setmetatable({},{__mode='k'});G.active=nil;G.bulk=nil;G.replay=nil;G.current=nil;G.peers=nil;G.queryAttempt=nil;G.nextQuery=nil;G.lastReply=nil;G.alerts=nil;G.relayed=nil
    if not silent then refresh() end
end
-- Detach without ending the stored raid or redrawing the outgoing profile.
-- Keep the physical party GUID and transport duplicate filter across rebinds.
function G.ProfileChanged(oldDB)
    if oldDB then oldDB.activeRaid=nil end
    G.Reset(true)
    guestStore,cachedRows,cacheDB=nil,nil,nil
    G.database,G.bindingDB,G.binding,G.lastScope=nil,nil,nil,nil
    G.departure,G.leaveAt,G.lostStamp,G.disbanding=nil,nil,nil,nil
    G.lootScope,G.warnedNames,G.warnedMethod,G.stacked=nil,nil,nil,nil
    G.closedRaids={}
    if A.Chat then A.Chat.since=now() end
    for _,name in ipairs({'Loot','Drops','Buffs','OfficerTools','UI'}) do
        local module=A[name]
        if module and module.ProfileChanged then module.ProfileChanged() end
    end
end
function G.Ready()
    local d=A.db and A.Data();local channel=G.Channel()
    if d~=G.database then G.closedRaids={} end
    if d~=G.database or (not channel and G.peers) then G.Reset();G.database=d end
    if not d or not channel then return false end
    local rows=roster();if G.peers and G.readyVersion==rosterVersion then return true end
    local peers={};local shared=not G.peers;local me=key(C.Actor())
    for _,r in ipairs(rows) do local k=key(r.name);if k and k~=me and A.Sync.GroupPeer(r) then peers[k]=true;if G.peers and G.peers[k] then shared=true end end end
    if completeRows and not shared and next(peers) and G.peers and next(G.peers) then
        local m=lastRun();if m and m.grouped then A.SyncDebug.RaidChange(m.id,'detached','group roster replaced');m.left='local';m.detaching=nil end
        G.binding=nil;d.activeRaid=nil;G.Reset()
    end
    G.readyVersion=rosterVersion;if completeRows or not G.peers then G.peers=peers end;G.database=d;return true
end
-- Close is a single authoritative snapshot. Keep the 1.0.6 encoding
-- in mixed raids; a client never has to merge separate pieces of bid state.
local function encodeGroup(p)
    if p.t=='L' and (p.s=='pending' or p.s=='review') then
        local compact=true
        for _,r in ipairs(roster()) do
            if A.Versions.Peer(r.name) and not A.Versions.CompactClose(r.name) then compact=false;break end
        end
        if compact then
            local raw=A.Wire.Encode(p)
            if #raw<=A.HistoryBatch.rawMax then
                local z=A.HistoryBatch.Pack(raw)
                if #z<=A.HistoryBatch.packedMax then return 'L7|'..#raw..'|'..z end
            end
        end
    end
    return B.Encode(p):gsub('%%','%%25'):gsub('\n','%%0A')
end
local function decodeGroup(raw)
    if raw:sub(1,3)=='L7|' then
        local n,z=raw:match('^L7|(%d+)|(.+)$')
        local p=A.Wire.Decode(A.HistoryBatch.Unpack(z,tonumber(n)))
        assert(p.t=='L' and (p.s=='pending' or p.s=='review'))
        return p
    end
    return B.Decode((raw:gsub('%%0A','\n'):gsub('%%25','%%')))
end
-- The server allows each prefix 10 messages, then one per second. The drop
-- table is large and repeats itself, so it only uses what live loot messages
-- leave over, and never the last few: the next offer must go out at once.
local ALLOWANCE,RESERVE=10,5
local function allowance()
    local t=G.clock
    G.tokens=math.min(ALLOWANCE,(G.tokens or ALLOWANCE)+math.max(0,t-(G.tokensAt or t)));G.tokensAt=t
    return G.tokens
end
local function transmit(msg)
    local ch=A.Sync.GroupTransport(G.Channel());local send=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if not ch or not send or not G.registered then return false end
    local ok,v=pcall(send,G.prefix,msg,ch)
    ok=ok and not (issecretvalue and issecretvalue(v)) and (v==nil or v==true or v==0)
    G.tokens=ok and math.max(0,allowance()-1) or 0
    return ok
end
local function background(b) return b.topic~=nil and b.topic:sub(1,5)=='drop-' end
local function take(bulk)
    for i,b in ipairs(G.queue) do if background(b)==bulk then return table.remove(G.queue,i) end end
end
-- True while loot messages still wait for the allowance.
function G.Busy()
    if G.active or G.results and G.results[1] or G.repeatOpen and not G.repeatOpen.sent then return true end
    for _,b in ipairs(G.queue) do if not background(b) then return true end end
    return false
end
local function enqueue(payload,topic)
    if not G.Ready() or not G.registered then return end
    G.serial=G.serial+1;payload.season=A.season;payload.v=G.serial;payload.at=now()
    local raw=encodeGroup(payload)
    if #raw>23040 then return end
    -- Keep the in-flight transfer intact; replace only unsent snapshots.
    -- A drop page keeps its place: repeated requests for one page must not
    -- push the others back forever.
    local place
    if topic and topic:sub(1,5)=='drop-' then for i,v in ipairs(G.queue) do if v.topic==topic then place=i;break end end end
    if topic and not place then for i=#G.queue,1,-1 do if G.queue[i].topic==topic then table.remove(G.queue,i) end end end
    if #G.queue>=1000 and not place then return end
    local bundle={raw=raw,id=G.nonce..'-'..G.serial,part=1,total=math.ceil(#raw/180),topic=topic,created=G.clock}
    if place then G.queue[place]=bundle
    elseif topic and not background(bundle) then
        local at=1;local baseTopic=topic:match('^(.*):diff$')
        if baseTopic then for i,v in ipairs(G.queue) do if v.topic==baseTopic..':full' then at=i+1;break end end end
        table.insert(G.queue,at,bundle)
    else G.queue[#G.queue+1]=bundle end
    return true
end
-- Drop packets share the throttled, chunked raid/party transport. They are
-- presentation data; receiving one must never create a guild transaction.
function G.SendDropPacket(packet,topic) packet.dv=2;enqueue(packet,topic) end
function G.SayNotice(text,awardID) enqueue({t='N',scope=G.CurrentScope(),text=text,awardID=awardID}) end
function G.OnRecord(d,e)
    if not A.db or d~=A.Data() or key(e.actor)~=key(C.Actor()) or not G.Ready() then return end
    if e.kind=='raidStart' then
        enqueue({t='R',rid=e.id,start=e.time,host=e.actor,name=e.name,open=true},'raid-open')
    elseif e.kind=='raidEnd' then
        local raid=d.raids[e.raid];local host=raid.owner or A.Drops.Owner(d,e.raid)
        closeScope(scope(e.raid,raid.start,host))
        if not e.departed then enqueue({t='R',rid=e.raid,start=raid.start,host=host,open=false}) end
        refresh()
    end
    if e.kind=='raidStart' or (e.kind=='raidEnd' and not e.departed) then
        enqueue({t='RN',kind=e.kind,id=e.id,rid=e.raid or e.id,by=e.actorMain or C.CharacterLabel(e.actor)})
    elseif e.kind=='attendance' then return -- guild ledger announces after application
    elseif e.kind=='break' then
        enqueue({t='BR',id=e.id,rid=e.raid,minutes=e.delta,started=e.time})
    elseif e.kind=='points' and not A.Journal.ManualEvent(e) and not (e.attendance or e.boss or e.progress or e.decay or e.undoLoot) and e.delta~=0 then
        G.SayNotice(A.Chat.PointLine(d,e))
    end
end
function G.ActiveOffer()
    local k=G.CurrentScope();if not k then return end
    local best
    for _,o in pairs(G.offers) do
        local durable=o.sid and (A.Data().lootSessions or {})[o.sid]
        if o.scope==k and o.s=='bidding' and o.e>now() and (not durable or (durable.status=='bidding' and key(durable.owner)==key(o.owner))) and G.Member(o.owner) and
            (not best or o.e<best.e or (o.e==best.e and key(o.owner)<key(best.owner))) then best=o end
    end
    return best
end
-- One monotonic session ID per physical item and raid, including the saved
-- group snapshot. An older close/result must never resurrect the first bid.
local function copies(k)
    local m=G.RunMemory(k)
    if m then m.copies=m.copies or {};return m.copies end
    if G.copyScope~=k then G.copyScope=k;G.copies={} end
    return G.copies
end
function G.TrackCopy(k,guid,sid,owner)
    if not k or not guid then return true end
    local ids=copies(k)
    if ids[guid] and ids[guid]>sid then return false end
    ids[guid]=sid
    local m=G.RunMemory(k)
    local function discard(offers)
        for id,o in pairs(offers or {}) do
            if o.scope==k and o.guid==guid and (o.sid<sid or o.sid==sid and owner and key(o.owner)~=key(owner)) then
                offers[id]=nil
                if G.current==id then G.current=nil end
                if A.Loot.preview and A.Loot.preview.id==id then A.Loot.preview=nil end
                local token=id:match(':(loot%-.+)$')
                if token then
                    for i=#G.queue,1,-1 do if G.queue[i].topic==token..':full' then table.remove(G.queue,i) end end
                    for a in pairs(G.alerts or {}) do if a:sub(1,#token)==token then G.alerts[a]=nil end end
                end
            end
        end
    end
    discard(G.offers);discard(m and m.offers)
    local d=A.Data()
    for id,s in pairs(A.Loot.CurrentSessions(d)) do
        if s.guid==guid and s.transient and (id<sid or id==sid and owner and key(s.owner)~=key(owner)) then
            d.lootSessions[id]=nil;A.Loot.Invalidate()
        end
    end
    return true
end
-- A guild settlement can still arrive if the group open/close was lost.
-- Do not keep a cached bid or a former winner visible after that settlement.
function G.Settled(op)
    if not op or not op.loot then return end
    local d=A.Data();local k=G.CurrentScope()
    if not k then return end
    for id,s in pairs(op.loot) do if s.raid==d.activeRaid and s.guid then
        local final=(d.lootSessions or {})[id]
        if s.replaced and not final then G.TrackCopy(k,s.guid,id+1)
        elseif final and final.guid==s.guid then G.TrackCopy(k,s.guid,id) end
    end end
end
local function offerID(s) return key(s.originalOwner or s.owner)..':loot-'..string.format('%.0f',s.id)..'-'..s.startedAt end
-- A display lookup may also be for a completed raid. Never use it to authorize
-- an action (ManagedSession and OwnSession recheck the active raid and ML).
function G.SessionForOffer(o)
    if not o or not o.sid then return end
    local d=A.Data();local s=A.Loot.Sessions(d)[o.sid]
    if s and s.item==o.i and (not o.e or s.endsAt==o.e)
        and (not o.guid or s.guid==o.guid) and (not o.scope or raidScope(d,s.raid)==o.scope)
        and (not o.owner or C.FullNameKey(o.owner)==C.FullNameKey(s.owner)) then return s end
end
-- Carry only the numeric item string (including suffix, enchant and bonuses).
-- Chat markup and tooltip text from another client never enter SetHyperlink.
local function itemRef(link,item)
    local ref=link and (link:match('|H(item:[%d:%-]+)|h') or link:match('^(item:[%d:%-]+)$'))
    if ref and #ref<=512 and C.Item(ref)==item and ref~=item then return ref end
end
-- Resolve a source by the exact drop key. Do not scan the drop history for
-- every previous session when the visible session's countdown changes.
function G.OfferSource(o,s)
    if o.source then return o.source end
    local dk=o.dk or (s and s.dropKey)
    if not dk then return end
    local function find(rows)
        for i,r in ipairs(rows or {}) do
            if r.item==o.i and (r.wireKey or A.Drops.RowKey(r,i))==dk and plain(r.source) then return r.source end
        end
    end
    local d=A.Data()
    if s then
        local raid=d.raids[s.raid]
        return find(raid and raid.drops)
    end
    if not o.scope or o.scope~=G.CurrentScope() then return end
    local feed=A.DropWire and A.DropWire.View(d,o.scope)
    local _,_,raid=A.Drops.View(d)
    return find(feed and feed.rows) or find(raid and raid.drops)
end
local function displayFields(o,s)
    o.dk,o.du=s.dropKey,s.dropUnit
    o.ref=itemRef(s.link,s.item)
    o.origin=s.originalOwner
    local who,main,quote=A.Loot.Selection(s)
    if who and quote then o.selected,o.pickMain,o.pickGP=who,main,quote.cost end
    return o
end
function G.Snapshot(d,s)
    local rows=s.finalBids
    if not rows and s.bidSnapshot then rows=s.bidSnapshot end
    if not rows then
        rows={}
        for name in pairs(s.bids) do rows[#rows+1]={name,d.characters[name] or '—'} end
        table.sort(rows,function(a,b)return a[1]<b[1]end)
    end
    return displayFields({id=offerID(s),sid=s.id,guid=s.guid,scope=raidScope(d,s.raid),i=s.item,e=s.endsAt,duration=s.endsAt-s.startedAt,s=s.status,
        w=s.eventID and s.winner or '',r=rows,waiting=A.Loot.WaitingNames(s),gp=s.eventID and s.gp or nil,owner=s.owner,
        given=s.deliveredAt~=nil,price=A.Rules.PriceText(s.prices,s.originalOS or s.osFactor),kinds=A.Loot.BidKinds(s),sitFactor=s.sitFactor,minorFactor=s.minorFactor,pvpFactor=s.pvpFactor,os=s.osBids,main=s.main},s)
end
-- Combine the guild ledger with received bids not yet synchronized to it.
-- Only index the archive again when its identity, sequence or active raid changes.
local progress={bidding=1,review=2,pending=2,delivered=3,cancelled=4,disenchanted=4,banked=4,awarded=4,undone=5}
function G.TabSessions()
    local d=A.Data();local k=G.CurrentScope()
    if not k then G.tabIndex=nil;return {},nil end
    local ix=G.tabIndex
    if not ix or ix.scope~=k or ix.db~=d or ix.src~=d.lootSessions or ix.seq~=d.nextLootID or ix.raid~=d.activeRaid then
        ix={scope=k,db=d,src=d.lootSessions,seq=d.nextLootID,raid=d.activeRaid,ids={}};G.tabIndex=ix
        if d.activeRaid and raidScope(d,d.activeRaid)==k then
            for _,s in pairs(A.Loot.CurrentSessions(d)) do
                if s.raid==d.activeRaid and not s.directDrop then ix.ids[offerID(s)]=s.id end
            end
        end
    end
    local list,seen,ids={},{},copies(k)
    for id,sid in pairs(ix.ids) do
        seen[sid]=true
        local s=ix.src[sid];local currentID=key(s.owner)..':loot-'..string.format('%.0f',s.id)..'-'..s.startedAt
        local o=G.offers[currentID]
        local useWire=o and o.scope==k and o.i==s.item and
            ((progress[o.s]>progress[s.status]) or (o.s==s.status and (not s.eventID or o.given and not s.deliveredAt)))
        if useWire and key(s.owner)==key(C.Actor()) and o.s~=s.status then useWire=false end
        if not ids[s.guid] or ids[s.guid]<=sid then list[#list+1]=useWire and o or G.Snapshot(d,s) end
    end
    for id,o in pairs(G.offers) do if o.scope==k and not seen[o.sid] then seen[o.sid]=true;list[#list+1]=o end end
    table.sort(list,function(a,b)
        if a.e~=b.e then return a.e>b.e end
        if a.sid~=b.sid then return a.sid>b.sid end
        return a.id>b.id
    end)
    return list,k
end
function G.ManagedSession(o)
    if not o or not o.sid or not o.scope or o.scope~=G.CurrentScope() or C.FullNameKey(o.owner)~=C.FullNameKey(C.Actor()) then return end
    local d=A.Data();local s=A.Loot.Sessions(d)[o.sid]
    if s and s.raid==d.activeRaid and raidScope(d,s.raid)==o.scope and (offerID(s)==o.id or s.handoff and key(o.owner)==key(s.owner)) and s.item==o.i and s.endsAt==o.e then return s end
end
function G.OwnSession(o)
    local s=G.ManagedSession(o)
    if s and A.Loot.CanConfirm(s) then return s end
end
-- Compact live messages bypass queued drop manifests. They only update the
-- current run's display. GP is applied exclusively by the guild journal.
local sendNow=transmit
local function whole(n)return ('%.0f'):format(n)end
local function fields(msg)
    local f={};for a in (msg..'|'):gmatch('([^|]*)|') do f[#f+1]=a end;return f
end
function G.SendCorpse(d,id,r,e)
    if not G.Ready() or not G.registered or not e.sourceGUID then return end
    local k=G.CurrentScope();if not k then return end
    local msg=table.concat({'C7',k,whole(id),r.name,e.sourceGUID,e.item:sub(6),e.quality,e.quantity,e.time,e.source},'|')
    if #msg<=255 and sendNow(msg) then return end
    enqueue({t='C7',scope=k,rid=id,name=r.name,row={sourceGUID=e.sourceGUID,item=e.item,quality=e.quality,quantity=e.quantity,time=e.time,source=e.source}},nil)
end
-- O7 has a fixed field count on 1.1.5. Its run token is opaque to older
-- clients. Include exact rates there so buttons work before the full offer
-- arrives, even when the drop queue is backed up.
local function rateText(value)
    local text=tostring(value)
    if tonumber(text)==value then return text end
    return string.format('%.17g',value)
end
local function fastOpenPacket(d,s)
    local k=raidScope(d,s.raid);if not k or k~=G.CurrentScope() then return end
    local price=A.Rules.PriceText(s.prices,s.osFactor);if not plain(price,180) then return end
    local fields={'O7',k,whole(s.id),s.startedAt,s.endsAt,s.item:sub(6),price,G.nonce,s.guid}
    if s.sitFactor and s.minorFactor and s.pvpFactor then
        local token=G.nonce..'~'..table.concat({rateText(s.sitFactor),rateText(s.minorFactor),rateText(s.pvpFactor)},',')
        if #token<=80 then
            fields[8]=token
            local message=table.concat(fields,'|')
            if #message<=255 then return message end
            fields[8]=G.nonce
        end
    end
    return table.concat(fields,'|')
end
local function submitOpen(v)
    local s=v.session
    local start=now()
    local oldStart,oldEnd=s.startedAt,s.endsAt
    s.startedAt=start;s.endsAt=start+v.duration
    local msg=fastOpenPacket(v.db,s)
    if not msg or not sendNow(msg) then
        s.startedAt=oldStart;s.endsAt=oldEnd
        v.at=G.clock+.35
        return
    end
    s.waitingOpen=nil;G.tabIndex=nil
    v.msg=msg;v.sent=1;v.at=G.clock+.85
    v.opened()
end
function G.FastOpen(d,s,opened)
    if not G.Ready() or not G.registered then return end
    local msg=fastOpenPacket(d,s)
    if not msg or #msg>255 then return end
    local v={db=d,session=s,duration=s.endsAt-s.startedAt,opened=opened,scope=G.CurrentScope()}
    G.repeatOpen=v;s.waitingOpen=true
    submitOpen(v)
    return true
end
local function resultPacket(s,k)
    return {t='F7',scope=k,sid=s.id,i=s.item,started=s.startedAt,e=s.endsAt,w=s.winner,main=s.main,
        guid=s.guid,dk=s.dropKey,du=s.dropUnit,gp=s.gp,given=s.deliveredAt~=nil,run=G.nonce}
end
function G.PumpResult()
    local q=G.results;local t=q and q[1];if not t then return end
    if not G.Channel() or G.database~=t.db or t.scope~=G.CurrentScope() or G.clock-t.created>8 then
        table.remove(q,1);return -- durable guild settlement still proceeds after a lost group/transport
    end
    if sendNow(t.msgs[t.i]) then
        t.i=t.i+1;if not t.msgs[t.i] then table.remove(q,1) end
    end
end
function G.WaitResult()
    return G.results and G.results[1] and G.Channel() and G.database==G.results[1].db
end
function G.SendResult(s)
    if not G.Ready() or not G.registered then return end
    local d=A.Data();local k=raidScope(d,s.raid);if not k or k~=G.CurrentScope() then return end
    G.serial=G.serial+1
    local p=resultPacket(s,k);p.at=now();p.season=A.season;p.v=G.serial
    local msg=table.concat({'F7',k,whole(s.id),s.startedAt,s.endsAt,s.item:sub(6),s.winner,s.main,whole(s.gp),
        p.given and '1' or '0',s.guid,s.dropKey or '',s.dropUnit or '',G.nonce,p.v,p.at},'|')
    local msgs={}
    if #msg<=255 and not msg:find('[%c]') then msgs[1]=msg else
        local raw=B.Encode(p):gsub('%%','%%25'):gsub('\n','%%0A')
        local n=math.ceil(#raw/180);for i=1,n do
            msgs[i]=table.concat({'D',G.nonce..'-'..p.v,i,n,raw:sub((i-1)*180+1,i*180)},'|')
        end
    end
    G.results=G.results or {};G.results[#G.results+1]={db=d,scope=k,msgs=msgs,i=1,created=G.clock}
    G.PumpResult()
    local o=G.Snapshot(d,s)
    G.offers[o.id]=o
    local prev=G.published[s] or {};G.published[s]=prev
    prev.resultSent=G.clock;prev.status=s.status;prev.winner=s.winner;prev.gp=s.gp;prev.given=p.given
    refresh()
end
local function fastSender(sender)
    local ml=A.Drops.Master()
    if ml then return C.FullNameKey(ml)==C.FullNameKey(sender) end
    -- Bag bidding without master-loot mode retains the ordinary snapshot path.
    local member=C.MatchMember(sender,C.GuildMembers())
    return member and C.WriterRank(member.rank)
end
-- A delivery only advances an already identified award. The history journal
-- supplies the full award to late joiners and clients missing the live offer.
function G.PublishDelivered(sessions)
    local scope=G.CurrentScope()
    if not scope or not G.Ready() or not G.registered then return end
    local ids={}
    for _,s in ipairs(sessions) do
        if not s.directDrop and raidScope(A.Data(),s.raid)==scope and key(s.owner)==key(C.Actor()) then
            local o=G.Snapshot(A.Data(),s);G.offers[o.id]=o
            local prev=G.published[s] or {};G.published[s]=prev
            prev.status=s.status;prev.winner=s.winner;prev.gp=s.gp;prev.given=true
            ids[#ids+1]=whole(s.id)
        end
    end
    if #ids==0 then return end
    local msg='V7|'..scope..'|'..table.concat(ids,',')
    if #msg>255 or not sendNow(msg) then
        for _,s in ipairs(sessions) do G.Publish(s,true) end
    end
    refresh()
end
local function openVisible(o)
    G.current=o.id
    if A.UI and A.UI.LiveOffer then A.UI.LiveOffer(o.id) end
end
local function fastAccept(p,sender)
    if not G.Member(sender) or not fastSender(sender) or not plain(p.scope,280) or not plain(p.run,80)
        or type(p.sid)~='number' or p.sid<1 or p.sid>9007199254740991 or p.sid%1~=0
        or not plain(p.i,32) or not p.i:match('^item:%d+$') or not number(p.e) or not number(p.started)
        or p.e%1~=0 or p.started%1~=0 or p.e-p.started<A.Rules.MinBidSeconds or p.e-p.started>A.Rules.MaxBidSeconds then return end
    local start=p.t=='O7'
    if start then
        if not plain(p.price,180) or p.e<=now() or p.started>now()+5 then return end
    elseif not plain(p.w,200) or not plain(p.main,200) or not plain(p.guid,200) or not number(p.gp)
        or p.gp%1~=0 or p.gp<0 or p.gp>100000000 or type(p.given)~='boolean' or not number(p.at)
        or not number(p.v) or math.abs(now()-p.at)>120 or (p.dk and (not plain(p.dk,400)
        or not number(p.du) or p.du%1~=0 or p.du<1 or p.du>100000)) then return end
    local id=key(sender)..':loot-'..whole(p.sid)..'-'..p.started
    if p.scope~=G.CurrentScope() then
        if not G.closedRaids[p.scope] and (not G.fastWait or not start and G.fastWait.p.sid==p.sid) then
            G.fastWait={p=p,sender=sender,at=G.clock}
            if #p.scope<235 then sendNow('Q7|'..p.scope) end
        end
        return
    end
    if p.guid and (not plain(p.guid) or not G.TrackCopy(p.scope,p.guid,p.sid,sender)) then return end
    local old=G.offers[id]
    if old and (old.scope~=p.scope or old.i~=p.i or old.e~=p.e) then return end
    if start and old then return end
    if not start and old and (old.s=='undone' or old.s=='cancelled' or A.Model.LootDestinations[old.s]
        or old.s=='awarded' and (old.w~=p.w or old.gp~=p.gp or old.given or not p.given)) then return end
    local o=old or {id=id,scope=p.scope,sid=p.sid,i=p.i,e=p.e,duration=p.e-p.started,owner=sender,r={},waiting={}}
    o.at=p.at or p.started;o.v=p.v or 0;o.run=p.run
    if start then
        o.guid=p.guid;o.s='bidding';o.price=p.price;o.w=''
        o.sitFactor=p.sitFactor;o.minorFactor=p.minorFactor;o.pvpFactor=p.pvpFactor
    else o.s='awarded';o.dk=p.dk;o.du=p.du;o.w=p.w;o.gp=p.gp;o.main=p.main;o.given=p.given;o.guid=p.guid end
    G.offers[id]=o
    local m=G.RunMemory(p.scope);if m then m.offers=m.offers or {};m.offers[id]=o end
    if start then openVisible(o);A.Loot.BeginBids(o) end
    refresh()
end
local function validRate(v) return number(v) and v>=0 and v<=1 end
local function fastMessage(msg,sender)
    local f=fields(msg)
    if f[1]=='W7' and #f==3 and f[2]==G.CurrentScope() then
        local db=A.Data()
        local session=A.Loot.CurrentSessions(db)[tonumber(f[3])]
        if session and session.raid==db.activeRaid and key(session.owner)==key(C.Actor()) and session.eventID
            and session.status=='awarded' and not session.directDrop then
            local prev=G.published[session]
            if not prev or G.clock-(prev.resultSent or -10)>=2 then G.SendResult(session) end
        end
    elseif f[1]=='V7' and #f==3 then
        if f[2]~=G.CurrentScope() or not fastSender(sender) or not f[3]:match('^[%d,]+$') then return end
        local ids={};for id in f[3]:gmatch('%d+') do ids[tonumber(id)]=true end
        for _,o in pairs(G.offers) do
            if o.scope==f[2] and key(o.owner)==key(sender) and ids[o.sid] and o.s=='awarded' then o.given=true end
        end
        refresh()
    elseif f[1]=='C7' and #f==10 then
        local d=A.Data();local id,k,r,peer=A.Drops.View(d);r=r or peer
        if id==tonumber(f[3]) and k==f[2] and r and r.name==f[4] and C.FullNameKey(A.Drops.Master())==C.FullNameKey(sender) then
            local row={sourceGUID=f[5],item='item:'..f[6],quality=tonumber(f[7]),quantity=tonumber(f[8]),time=tonumber(f[9]),source=f[10],mlCapture=true}
            if row.time and row.time>=r.start then A.DropDisplay.Accept(d,id,r.name,row,true,true) end
        end
    elseif f[1]=='O7' and (#f==8 or #f==9) then
        local p={t='O7',scope=f[2],sid=tonumber(f[3]),started=tonumber(f[4]),e=tonumber(f[5]),i='item:'..f[6],price=f[7],run=f[8],guid=f[9]}
        if p.run:find('~',1,true) then
            local run,sit,minor,pvp=p.run:match('^([^~]+)~([^,]+),([^,]+),([^,]+)$')
            if not run or #p.run>80 then return end
            p.run=run;p.sitFactor=tonumber(sit);p.minorFactor=tonumber(minor);p.pvpFactor=tonumber(pvp)
            if not validRate(p.sitFactor) or not validRate(p.minorFactor) or not validRate(p.pvpFactor) then return end
        end
        fastAccept(p,sender)
    elseif f[1]=='F7' and #f==16 and (f[10]=='0' or f[10]=='1') then
        fastAccept({t='F7',scope=f[2],sid=tonumber(f[3]),started=tonumber(f[4]),e=tonumber(f[5]),i='item:'..f[6],w=f[7],main=f[8],
            gp=tonumber(f[9]),given=f[10]=='1',guid=f[11],dk=f[12]~='' and f[12] or nil,du=tonumber(f[13]),run=f[14],v=tonumber(f[15]),at=tonumber(f[16])},sender)
    elseif f[1]=='H7' and #f==3 and G.fastWait and G.fastWait.p.scope==f[2] then
        local id,at,owner=f[2]:match('^(%d+);(%d+);(.+)$')
        if tonumber(id) and tonumber(at) and owner==C.FullNameKey(sender) and plain(f[3],200) then
            G.Accept({t='R',rid=tonumber(id),start=tonumber(at),host=sender,name=f[3],open=true,season=A.season,v=1,at=now()},sender)
        end
    elseif f[1]=='Q7' and #f==2 and f[2]==G.CurrentScope() then
        local d=A.Data();local r=d.raids[d.activeRaid]
        if r and not r.finish and key(r.owner)==key(C.Actor()) and (not G.fastReply or G.clock-G.fastReply>1) then
            G.fastReply=G.clock
            local msg=table.concat({'H7',f[2],r.name},'|')
            if #msg<=255 then sendNow(msg) end
            enqueue({t='R',rid=d.activeRaid,start=r.start,host=r.owner,name=r.name,open=true},'raid-open')
        end
    end
end

-- One flag per displayed row, including unresolved bids. The complete mask
-- travels with every delta: a dropped bid update cannot swap MS and OS.
local function specMask(os,rows,waiting)
    if not os then return end
    local bits={}
    for _,r in ipairs(rows) do bits[#bits+1]=os[r[1]] and '1' or '0' end
    for _,n in ipairs(waiting) do bits[#bits+1]=os[n] and '1' or '0' end
    return table.concat(bits)
end
function G.Publish(s,replay)
    if s.directDrop or s.waitingOpen then return end
    local d=A.Data();local k=raidScope(d,s.raid)
    if not k or s.raid~=d.activeRaid or k~=G.CurrentScope() or key(s.owner)~=key(C.Actor()) then return end
    if s.status=='awarded' and s.eventID then
        local prev=G.published[s]
        if replay or not prev or prev.status~=s.status or prev.given~=(s.deliveredAt~=nil) then G.SendResult(s) end
        return
    end
    local previous=G.published[s]
    if not previous and not replay and s.status~='bidding' then replay=true end
    local inGroup=G.Ready()
    if not inGroup and not replay then return end
    local token='loot-'..string.format('%.0f',s.id)..'-'..s.startedAt
    -- A replay during bidding announces only the offer, never a bidder list.
    local bidding=s.status=='bidding'
    local rows=bidding and {} or s.finalBids or A.Loot.BidRows(s)
    local _,_,quality=C.ItemDetails(s.link or s.item)
    local state={t='L',scope=k,id=token,i=s.item,q=quality,e=s.endsAt,duration=s.endsAt-s.startedAt,s=s.status,w=s.eventID and s.winner or '',r=rows,waiting=bidding and {} or A.Loot.WaitingNames(s),sid=s.id,dk=s.dropKey,du=s.dropUnit,gp=s.eventID and s.gp or nil,run=G.nonce,price=A.Rules.PriceText(s.prices,s.osFactor),given=s.deliveredAt~=nil}
    state.sitFactor=s.sitFactor;state.minorFactor=s.minorFactor;state.pvpFactor=s.pvpFactor
    if not bidding then state.kinds=s.bidKinds;state.minorBids=s.minorBids end
    state.guid=s.guid;displayFields(state,s)
    state.source=G.OfferSource(state,s)
    if not bidding then state.specs=specMask(s.osBids,rows,state.waiting) end
    local sig=B.Encode(state)
    if replay or not previous or previous.signature~=sig then
        if not inGroup or not enqueue(state,token..':full') then return end
        G.published[s]={signature=sig,token=token,sent=G.clock,status=s.status,gp=s.gp,winner=s.winner,selected=state.selected}
        state.os=A.Model.Copy(s.osBids)
        if not bidding then state.kinds=A.Loot.BidKinds(s);state.minorBids=nil end
        state.owner=C.Actor();state.id=key(state.owner)..':'..token;G.offers[state.id]=state
        if bidding then
            A.Loot.BeginBids(state,s)
            if not previous then local best=G.ActiveOffer();openVisible(best or state) end
        end
        refresh()
    end
end
function G.SupportsOS(o)
    return o and o.price and o.price:find(' GP OS',1,true)~=nil
end
local function sendBid(o,message)
    o=o or G.offers[G.current];local active=G.ActiveOffer()
    assert(o and active and o.id==active.id,'This loot competition has closed.')
    local channel=G.Channel();assert(channel,'Join the group first.')
    local send=(C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage;assert(send,'Group chat unavailable.')
    assert(message=='ms' or message=='sit' or message=='minor' or message=='os' or message=='pvp' or message=='-','Invalid bid.')
    assert(message~='os' or G.SupportsOS(o),'Offspec bidding is unavailable for this session.')
    assert(message~='minor' or o.minorFactor~=nil,'Minor Upgrade is unavailable for this session.')
    local ok,result=pcall(send,message,channel)
    assert(ok and not (issecretvalue and issecretvalue(result)) and (result==nil or result==true or result==0),'Unable to send bid to group chat.')
end
function G.SendBid(o,offspec) return sendBid(o,type(offspec)=='string' and offspec or offspec and 'os' or 'ms') end
function G.WithdrawBid(o) return sendBid(o,'-') end
local statuses={bidding=true,pending=true,review=true,cancelled=true,delivered=true,awarded=true,undone=true}
-- Only one designated raid announcer forwards the owner's validated result.
local function announcer()
    local assistant
    for _,unit in ipairs(A.Monitor.Units()) do
        if UnitIsGroupLeader and UnitIsGroupLeader(unit) then return C.Identity(unit) end
        if not assistant and UnitIsGroupAssistant and UnitIsGroupAssistant(unit) then assistant=C.Identity(unit) end
    end
    return assistant
end
-- Separate keys let close and confirmation arrive in the same second without
-- replacing each other. Only one raid leader/assistant handles a phase.
local phases={open=1,close=2,win=3}
function G.RequestLootWarning(s,phase,text)
    local target=announcer()
    -- Older relays rebuild the warning locally and would advertise '+'.
    -- When the relay cannot confirm support, send the ML's own raid message.
    if not target or (phase=='open' and not A.Versions.MinorBids(target)) then A.Loot.Announce(text);return end
    local id='loot-'..string.format('%.0f',s.id)..'-'..s.startedAt
    local k=id..':'..phase
    G.alerts=G.alerts or {}
    G.alerts[k]={target=target,at=G.clock,session=s,phase=phase,text=text}
    enqueue({t='W',id=id,phase=phase,target=target,ms=phase=='open' or nil,w=phase=='win' and s.winner or nil})
end
local function warningPacket(p,sender)
    if G.Channel()~='RAID' or not plain(p.id,120) or not phases[p.phase] then return end
    local k=p.id..':'..p.phase
    if p.t=='K' then
        local a=G.alerts and G.alerts[k]
        if a and key(a.target)==key(sender) then G.alerts[k]=nil end
        return
    end
    if math.abs(now()-p.at)>7 or not plain(p.target) or key(p.target)~=key(C.Actor()) or key(announcer())~=key(C.Actor()) then return end
    local o=G.offers[key(sender)..':'..p.id]
    if not o or o.scope~=G.CurrentScope() then return end
    if p.phase=='open' and (not o.price or now()>=o.e) then return end
    if p.phase=='close' and (o.s=='bidding' and now()<o.e) then return end
    if p.phase=='win' and (o.s~='awarded' or not plain(p.w) or p.w~=o.w or not o.gp) then return end
    local ml=A.Loot.MasterUnit()
    if ml~=nil and (not ml or C.FullNameKey(C.Identity(ml))~=C.FullNameKey(sender)) then return end
    G.relayed=G.relayed or {}
    if (G.relayed[o.id] or 0)<phases[p.phase] then
        local _,link=C.ItemDetails(o.i)
        A.Loot.Announce(A.Loot.WarningText(p.phase,link,o.price,o.w,o.gp,o.duration,not p.ms and not o.minorFactor));G.relayed[o.id]=phases[p.phase]
    end
    enqueue({t='K',id=p.id,phase=p.phase})
end
function G.Accept(p,sender)
    if type(p)~='table' or p.season~=A.season or not number(p.v) or p.v%1~=0 or not number(p.at) or math.abs(now()-p.at)>120 then return end
    if p.t=='C7' then
        local d=A.Data();local id,k,r,peer=A.Drops.View(d);r=r or peer
        if id==p.rid and k==p.scope and r and r.name==p.name and C.FullNameKey(A.Drops.Master())==C.FullNameKey(sender)
            and type(p.row)=='table' and number(p.row.time) and p.row.time>=r.start then
            A.DropDisplay.Accept(d,id,r.name,p.row,true,true)
        end
        return
    end
    if p.t=='F7' then fastAccept(p,sender);return end
    if p.t=='RN' or p.t=='BR' then
        if not A.Chat or p.at<A.Chat.since or not plain(sender) or type(p.id)~='number' or p.id<1 or p.id>9007199254740991 or p.id%1~=0 then return end
        -- Only the actual leader's live control messages can announce raid state.
        local lead=false
        for _,unit in ipairs(A.Monitor.Units()) do if safe(UnitIsGroupLeader,unit) and C.FullNameKey(C.Identity(unit))==C.FullNameKey(sender) then lead=true;break end end
        if not lead then return end
        if p.t=='RN' then
            if (p.kind=='raidStart' or p.kind=='raidEnd') and plain(p.by) then
                -- Guild members get all notice types together from the history journal.
                -- Group transport is only the fallback for a guest without that path.
                if A.Sync and A.Sync.registered and A.Sync.Bind() and C.ChatMember(sender,A.Compat.GuildMembers()) then return end
                local rid=type(p.rid)=='number' and p.rid>=1 and p.rid<=9007199254740991 and p.rid%1==0 and p.rid or nil
                A.Chat.RaidNotice(A.Data(),p.id,p.kind,p.by,rid)
            end
        elseif (A.Group.binding==p.rid and G.CurrentScope()) and type(p.rid)=='number' and p.rid>=1 and p.rid<=9007199254740991 and p.rid%1==0 and number(p.started)
            and p.started>=A.Chat.since and math.abs(p.at-p.started)<=120 and number(p.minutes) and p.minutes%1==0 and p.minutes>=1 and p.minutes<=60 then
            A.Chat.Break(A.Data(),p.id,p.rid,p.started,p.minutes,true,sender)
        end
        return
    end
    if p.t=='BK' then return end -- older, unsigned preview
    if p.t=='BK3' then return end
    if p.t=='DH' or p.t=='DP' or p.t=='DQ' or p.t=='DR' then
        if p.dv==2 and A.DropWire then A.DropWire.Receive(p,sender) end
        return
    end
    if p.t=='W' or p.t=='K' then warningPacket(p,sender);return end
    if p.t=='R' then
        if not plain(p.host) or not (type(p.rid)=="number" and p.rid<=9007199254740991) or p.rid<1 or p.rid%1~=0 or not number(p.start) or p.start>now()+30 or type(p.open)~='boolean' then return end
        local k=scope(p.rid,p.start,p.host);local d=A.Data()
        if not k or not G.Member(sender) then return end
        if C.FullNameKey(p.host)~=C.FullNameKey(sender) then
            if p.open then
                if not leaderIs(sender) and (not p.relay or not G.Offline(p.host) or C.FullNameKey(G.Replica(p.host,A.Drops.Master()))~=C.FullNameKey(sender)) then return end
            else
            local member=C.MatchMember(sender,C.GuildMembers())
            local rank=member and C.Text(member.rank)
            rank=rank and rank:match('^%s*(.-)%s*$'):lower()
            if rank~='guild master' and rank~='officer' and rank~='officer alt' then return end
            end
        end
        if not p.open then if not G.closedRaids[k] then A.SyncDebug.RaidChange(p.rid,'ended','group close announcement') end;if A.Chat then A.Chat.EndBreak(p.rid) end;closeScope(k);refresh();return end
        if not leaderIs(sender) and not (p.relay and G.Offline(p.host) and G.remoteRaid and G.remoteRaid.scope==k) then return end
        local known=d.raids[p.rid]
        local previous=G.RunMemory(k)
        local rejoining=previous and (previous.left or previous.detaching or G.binding~=p.rid)
        if previous and previous.left==true then return end
        if previous and previous.left=='local' and G.Channel() then previous.left=nil;G.closedRaids[k]=nil end
        if G.closedRaids[k] or (known and known.finish and raidScope(d,p.rid)==k) then return end
        local old=G.remoteRaid
        if old and old.scope~=k and G.CurrentScope()==old.scope then return end
        G.remoteRaid={db=d,scope=k,id=p.rid,start=p.start,owner=p.host,name=plain(p.name) and p.name or nil,seen=now()}
        local m=G.RunMemory(k,G.remoteRaid,p.rid);if m then m.grouped=true;m.detaching=nil;m.groupGUID=G.groupGUID end
        G.bindingDB=d;G.binding=p.rid;G.RefreshBinding(d)
        if rejoining and G.binding==p.rid then A.SyncDebug.RaidChange(p.rid,'resumed','open raid confirmed by group') end
        local waiting=G.waitingOffers;G.waitingOffers=nil
        for _,w in pairs(waiting or {}) do
            if w.packet.scope==k and G.Member(w.sender) then G.Accept(w.packet,w.sender) end
        end
        refresh();return
    end
    if p.t=='Q' then
        if not p.offersOnly and G.lastReply and G.clock-G.lastReply<2 then return end
        if p.offersOnly and G.lastOfferReply and G.clock-G.lastOfferReply<2 then return end
        local d=A.Data();local id=d.activeRaid;local r=id and d.raids[id];local k=G.CurrentScope()
        local m=G.RunMemory(k)
        if not p.offersOnly and m and m.grouped and not m.left and C.FullNameKey(G.Replica(m.owner,A.Drops.Master()))==C.FullNameKey(C.Actor()) then
            enqueue({t='R',rid=m.id,start=m.start,host=m.owner,name=m.name,open=true,relay=true},'raid-open')
        end
        if not r or r.finish or not k or k~=raidScope(d,id) then return end
        if p.offersOnly then G.lastOfferReply=G.clock else G.lastReply=G.clock end
        for _,s in pairs(A.Loot.CurrentSessions(d)) do
            if s.raid==id and key(s.owner)==key(C.Actor()) then
                -- Finished items can wait for a quiet moment, the open one not.
                if s.status=='bidding' or s.status=='review' or s.status=='pending' then G.Publish(s,true)
                else G.replay=G.replay or {};G.replay[s.id]=true end
            end
        end
        local owner=r.owner or A.Drops.Owner(d,id)
        if not p.offersOnly and leaderIs(C.Actor()) then enqueue({t='R',rid=id,start=r.start,host=owner,name=r.name,open=true},'raid-open') end
        return
    end
    if p.t=='N' then
        if not p.scope or p.scope~=G.CurrentScope() then return end
        if p.awardID and A.Sync and A.Sync.registered and A.Sync.Bind() and C.ChatMember(sender,A.Compat.GuildMembers()) then return end
        if p.text=='On-time Attendance confirmed.' and A.Versions.Peer(sender) then return end
        if plain(p.text,750) and (not A.Chat or p.at>=A.Chat.since) then A.Print(p.text) end;return
    end
    local baseRows,baseVersion
    if p.t=='LD' then
        if p.s~='bidding' or not plain(p.id,120) or not number(p.base) then return end
        local old=G.offers[key(sender)..':'..p.id]
        if not old or old.scope~=p.scope or old.run~=p.run or old.s~='bidding' or old.sid~=p.sid or old.i~=p.i
            or old.e~=p.e or old.base~=p.base or not old.baseRows or p.v<=old.v then return end
        local ok,rows=pcall(A.Journal.PatchRows,old.baseRows,p.patch);if not ok then return end
        baseRows,baseVersion=old.baseRows,old.base
        p.r=rows;p.t='L'
    end
    if p.q~=nil and (not number(p.q) or p.q%1~=0 or p.q<0 or p.q>8) then return end
    if p.t~='L' or not plain(p.scope,280) or not plain(p.id,120) or not plain(p.i,40) or not p.i:match('^item:%d+$') or not number(p.e)
        or not (statuses[p.s] or A.Model.LootDestinations[p.s]) or type(p.r)~='table' or #p.r>40 or type(p.w)~='string' or (p.w~='' and not plain(p.w)) then return end
    if not (type(p.sid)=="number" and p.sid<=9007199254740991) or p.sid<1 or p.sid%1~=0 then return end
    if p.gp~=nil and (not number(p.gp) or p.gp<0 or p.gp>100000000 or p.gp%1~=0) then return end
    if p.price~=nil and not plain(p.price,180) then return end
    if p.given~=nil and type(p.given)~='boolean' then return end
    if A.Model.LootDestinations[p.s] and (p.w~='' or p.gp~=nil or p.given or next(p.r) or
        (p.waiting~=nil and (type(p.waiting)~='table' or next(p.waiting)))) then return end
    local seen={};local rows={}
    for _,r in ipairs(p.r) do
        if type(r)~='table' or not plain(r[1]) or not plain(r[2]) or not number(r[3]) or r[3]<0
            or (r[4]~='main' and r[4]~='alt') or not number(r[5]) or r[5]<0 or r[5]>7 or seen[r[1]] then return end
        seen[r[1]]=true;rows[#rows+1]={r[1],r[2],r[3],r[4],r[5]}
    end
    local waiting={}
    if p.waiting~=nil then
        if type(p.waiting)~='table' or #p.waiting>200 then return end
        for _,n in ipairs(p.waiting) do if not plain(n) or seen[n] then return end;seen[n]=true;waiting[#waiting+1]=n end
    end
    if p.kinds then
        if type(p.kinds)~='table' then return end
        for n,v in pairs(p.kinds) do if not seen[n] or (v~=true and v~='sit' and v~='pvp') then return end end
    end
    for _,field in ipairs({'sitFactor','minorFactor','pvpFactor'}) do
        if p[field]~=nil and not validRate(p[field]) then return end
    end
    local os
    if p.specs~=nil then
        if not G.SupportsOS(p) or type(p.specs)~='string' or #p.specs~=#rows+#waiting or p.specs:find('[^01]') then return end
        os={}
        for i=1,#p.specs do
            if p.specs:sub(i,i)=='1' then
                local n=i<=#rows and rows[i][1] or waiting[i-#rows]
                os[n]=true
            end
        end
    end
    local kinds=p.kinds
    if p.minorBids~=nil then
        if type(p.minorBids)~='table' or p.minorFactor==nil or not kinds or not os then return end
        for n,v in pairs(p.minorBids) do
            if v~=true or kinds[n]~=true or not os[n] then return end
        end
        kinds=A.Loot.BidKinds({bidKinds=kinds,minorBids=p.minorBids})
    end
    if p.ref~=nil and (not plain(p.ref,512) or itemRef(p.ref,p.i)~=p.ref) then return end
    if p.origin~=nil and not plain(p.origin) or p.source~=nil and not plain(p.source) then return end
    if p.pickMain~=nil and not plain(p.pickMain) then return end
    if p.pickGP~=nil and (not number(p.pickGP) or p.pickGP<0 or p.pickGP>100000000 or p.pickGP%1~=0) then return end
    local id=key(sender)..':'..p.id
    local current=G.CurrentScope()
    if p.scope~=current then
        -- A loot snapshot can arrive before the owner's start notice or guild sync.
        -- Hold only validated packets briefly; another run can never display them.
        if not G.closedRaids[p.scope] then
            local waiting=G.waitingOffers or {};G.waitingOffers=waiting
            local n=0;for _ in pairs(waiting) do n=n+1 end
            local old=waiting[id];local prev=old and old.packet
            if (n<64 or prev) and (not prev or p.at>=prev.at and (prev.run~=p.run or p.v>prev.v)) then
                waiting[id]={packet=p,sender=sender,since=G.clock}
            end
        end
        return
    end
    local old=G.offers[id]
    if p.run~=nil and not plain(p.run,80) then return end
    if old and old.s=='awarded' and (p.s=='bidding' or p.s=='review' or p.s=='pending') then
        -- A close snapshot may be overtaken by the compact result. Keep its
        -- validated bidder list for this exact session without reopening bidding.
        if (p.s=='review' or p.s=='pending') and old.scope==p.scope and old.i==p.i and old.e==p.e and old.sid==p.sid and (not old.closeV or p.v>old.closeV) then
            old.closeV=p.v
            old.r=rows;old.os=os;old.kinds=kinds;old.waiting=waiting
            old.sitFactor=p.sitFactor;old.minorFactor=p.minorFactor;old.pvpFactor=p.pvpFactor
            old.ref=p.ref or old.ref;old.source=p.source or old.source;old.origin=p.origin or old.origin
            old.price=p.price or old.price;refresh()
        end
        return
    end
    if old and (p.at<old.at or (p.run==old.run and p.v<=old.v)) then return end
    if p.dk~=nil then
        local master=A.Drops.Master()
        if not master or C.FullNameKey(master)~=C.FullNameKey(sender) then return end
    end
    if p.dk~=nil and (not plain(p.dk,400) or not number(p.du) or p.du<1 or p.du>100000 or p.du%1~=0) then return end
    if p.duration~=nil and (not number(p.duration) or p.duration%1~=0 or p.duration<A.Rules.MinBidSeconds or p.duration>A.Rules.MaxBidSeconds) then return end
    local horizon=now()+(p.duration or A.Rules.DefaultBidSeconds)+15
    local show=not old and p.s=='bidding' and p.e>now() and p.e<=horizon
    if not old and not show and (p.s=='bidding' or p.e>horizon) then return end
    if p.selected~=nil and not plain(p.selected) then return end
    if p.guid and (not plain(p.guid) or not fastSender(sender) or not G.TrackCopy(current,p.guid,p.sid,sender)) then return end
    if G.remoteRaid and G.remoteRaid.scope==current then G.remoteRaid.seen=now() end
    G.offers[id]={id=id,scope=p.scope,owner=sender,guid=p.guid,selected=p.selected,dk=p.dk,du=p.du,i=p.i,q=p.q,e=p.e,duration=p.duration,s=p.s,w=(p.s=='awarded' or p.s=='undone') and p.w or '',r=rows,waiting=waiting,os=os,kinds=kinds,sitFactor=p.sitFactor,minorFactor=p.minorFactor,pvpFactor=p.pvpFactor,v=p.v,received=G.clock,sid=p.sid,gp=(p.s=='awarded' or p.s=='undone') and p.gp or nil,at=p.at,run=p.run,price=p.price,given=p.given}
    local display=G.offers[id]
    display.ref,display.source,display.origin=p.ref,p.source,p.origin
    display.pickMain,display.pickGP=p.pickMain,p.pickGP
    if p.s=='bidding' then
        G.offers[id].base=baseVersion or p.v;G.offers[id].baseRows=baseRows or rows
        if not baseVersion and #rows==0 and #waiting==0 then A.Loot.BeginBids(G.offers[id]) end
    end
    if C.FullNameKey(sender)==C.FullNameKey(A.Drops.Master()) then
        local m=G.RunMemory(current);if m then m.offers=m.offers or {};m.offers[id]=G.offers[id] end
    end
    if show then local best=G.ActiveOffer();G.current=best and best.id or id;if fastSender(sender) then openVisible(best or G.offers[id]) end end;refresh()
end
function G.Receive(prefix,message,channel,sender)
    if C.Text(prefix)~=G.prefix then return end
    message,channel,sender=C.Text(message),C.Text(channel),C.Text(sender)
    if not G.Ready() or not G.Channel() or (channel~='GUILD' and channel~=G.Channel()) or key(sender)==key(C.Actor()) or not message or #message>255 then return end
    local member=C.ChatMember(sender,roster());if not A.Sync.GroupPeer(member) then return end
    sender=member.name;if key(sender)==key(C.Actor()) then return end
    if message:sub(1,3)=='P8|' then
        local id,part=message:match('^P8|([%w%-]+)|(%d+)$')
        local b=id and G.repairCache and G.repairCache[id]
        part=tonumber(part)
        if b and b.scope==G.CurrentScope() and part and part>=1 and part<=b.total and part%1==0 then
            local last=math.min(b.total,math.ceil(part/8)*8)
            b.requests=b.requests or {}
            b.resent=b.resent or {}
            for n=part,last do
                if n<b.part and G.clock-(b.resent[n] or -10)>=6 then b.requests[n]=true end
            end
        end
        return
    end
    if message:match('^[CHOFQVW]7|') then fastMessage(message,sender);return end
    local id,part,total,data=message:match('^D|([%w%-]+)|(%d+)|(%d+)|(.*)$');part,total=tonumber(part),tonumber(total)
    if not id or #id>80 or not part or not total or total<1 or total>128 or part<1 or part>total or #data>180 then return end
    local token=key(sender)..':'..id;if G.seen[token] then return end
    local transfer=G.incoming[token]
    if not transfer then
        local n=0;for _ in pairs(G.incoming)do n=n+1 end;if n>=80 then return end
        transfer={parts={},total=total,count=0,created=G.clock};G.incoming[token]=transfer
    end
    if transfer.total~=total then G.incoming[token]=nil;return end
    -- Each window can be completed and retained independently. The existing
    -- D packet numbering is also understood by older clients.
    local block=math.floor((part-1)/8)+1
    transfer.blocks=transfer.blocks or {}
    if not transfer.blocks[block] and not transfer.parts[part] then
        transfer.parts[part]=data;transfer.count=transfer.count+1;transfer.progress=G.clock
        local first=(block-1)*8+1
        local last=math.min(first+7,total)
        local ready=true
        for n=first,last do if not transfer.parts[n] then ready=false;break end end
        if ready then
            transfer.blocks[block]=table.concat(transfer.parts,'',first,last)
            for n=first,last do transfer.parts[n]=nil end
        end
    end
    if transfer.count==total then
        G.incoming[token]=nil;G.seen[token]=G.clock
        local ok,p=pcall(decodeGroup,table.concat(transfer.blocks));if ok then G.Accept(p,sender) end
    end
end
-- Roster APIs can briefly be empty during login, zoning and /reload. Only
-- act on a stable transition, and only the recorded controller closes the shared run.
function G.ListRuns()
    local d=A.Data();local ids={}
    for id,r in pairs(d.raids) do if not r.finish and not r.pendingStart then ids[#ids+1]=id end end
    table.sort(ids)
    if #ids==0 then A.Print('No open guild raids.');return end
    for _,id in ipairs(ids) do local r=d.raids[id]
        A.Print(('%s / %s / %s / ID %.0f%s'):format(r.name,C.CharacterLabel(r.owner or '?'),date and date('%H:%M',r.start) or r.start,id,G.BoundRaid(d)==id and ' (your group)' or ''))
    end
end
function G.ManageRun(id,closing)
    local d=A.Data();A.Access.Require(d)
    if closing and not id then
        id=G.BoundRaid(d)
        if not id then
            for candidate,raid in pairs(d.raids) do
                if not raid.finish and not raid.pendingStart then
                    if id then G.ListRuns();error('Choose an open raid with /rr raidclose ID.') end
                    id=candidate
                end
            end
        end
    end
    local r=id and d.raids[id]
    assert(r and not r.finish and not r.pendingStart,'Use /rr raids to list valid open raid IDs.')
    local m=lastRun();local own=key(r.owner)==key(C.Actor());local k=raidScope(d,id)
    if closing then
        return A.Model.CloseGuildRaid(d,id)
    end
    assert(G.Channel() and leaderIs(C.Actor()) and (own or (m and m.scope==k and G.Continuity(d,id))),'Only the current group leader with a link to this raid can resume it.')
    assert(not G.CurrentScope() or G.binding==id,'Already bound to a different raid.')
    m=G.RunMemory(k,r,id);m.left=nil;m.detaching=nil;m.grouped=true;m.groupGUID=G.groupGUID;m.controller=true
    G.closedRaids[k]=nil;G.bindingDB=d;G.binding=id;G.RefreshBinding(d)
    A.SyncDebug.RaidChange(id,'resumed','manual resume')
    A.Print('Resumed '..r.name..' for this group.')
end
function G.Lifecycle(event,cat,guid)
    if event=='CHAT_MSG_SYSTEM' then
        local msg=C.Text(cat)
        if msg and (msg==C.Text(ERR_GROUP_DISBANDED) or msg==C.Text(ERR_RAID_DISBANDED)) then
            local m=lastRun();if m and m.grouped and not m.left then G.disbanding=m.scope end
        end
        return
    end
    if event=='GROUP_LEFT' then
        if issecretvalue and issecretvalue(cat) then return end
        local m=lastRun()
        if cat~=nil and (cat~=HOME and cat~=INSTANCE or m and m.category and cat~=m.category) then return end
        -- Some clients omit the category. A known group GUID or actual loss of
        -- the tracked group is then needed before clearing its binding.
        if cat==nil and m and G.HasParty(m.category) and not (C.Text(guid) and (not m.groupGUID or m.groupGUID==C.Text(guid))) then return end
    end
    if event then cachedRows=nil end
    if not A.db then return end
    if event=='PLAYER_LOGOUT' or event=='PLAYER_LEAVING_WORLD' then G.world=false;G.leaveAt=nil;G.lostStamp=nil;G.departure=nil;return end
    if event=='PLAYER_ENTERING_WORLD' then G.world=true;G.settle=G.clock+8;G.leaveAt=nil;G.lostStamp=nil end
    if G.world==nil and safe(IsLoggedIn) then G.world=true;G.settle=G.clock+8 end
    if not G.world then return end
    if event=='GROUP_JOINED' then
        G.queryAttempt=nil;G.nextQuery=nil
        local nextGUID=C.Text(guid);local m=lastRun()
        if m and ((m.groupGUID and nextGUID and nextGUID~=m.groupGUID) or (m.detaching and not (G.departure and G.departure.guid and G.departure.guid==nextGUID))) then
            A.SyncDebug.RaidChange(m.id,'detached','joined a different group')
            m.left='local';m.detaching=nil;G.binding=nil;G.remoteRaid=nil;G.queryAttempt=nil;G.nextQuery=nil;G.departure=nil;G.disbanding=nil
        end
        G.groupGUID=nextGUID
    elseif event=='GROUP_LEFT' then G.groupGUID=nil end
    local d=A.Data();local m=lastRun();local me=C.FullNameKey(C.Actor())
    local id=d.activeRaid;local r=id and d.raids[id];local k=r and raidScope(d,id)
    G.RefreshBinding(d)
    if event=='GROUP_LEFT' and m and m.grouped and not m.left and (not cat or not m.category or cat==m.category) then
        if not m.detaching then A.SyncDebug.RaidChange(m.id,'detached','GROUP_LEFT') end
        m.detaching=true;G.binding=nil;G.remoteRaid=nil;d.activeRaid=nil
        if not G.departure or G.departure.scope~=m.scope then G.departure={scope=m.scope,stamp=now(),at=G.clock,guid=C.Text(guid)};G.leaveAt=G.clock end
    elseif event=='GROUP_JOINED' and m and m.grouped and G.departure and G.departure.guid and G.departure.guid==C.Text(guid) then
        m.detaching=nil;G.departure=nil;G.leaveAt=nil;G.disbanding=nil;G.RefreshBinding(d)
        if G.binding==m.id then A.SyncDebug.RaidChange(m.id,'resumed','same group returned') end -- same party converted to a raid
    end
    local leaving=G.departure and m and G.departure.scope==m.scope
    if event=='PARTY_LEADER_CHANGED' and m and not m.left then m.controller=leaderIs(C.Actor()) and A.Access.CanEdit(d) or false end
    if G.HasParty(m and m.grouped and m.category or nil) and not leaving then
        G.leaveAt=nil;G.lostStamp=nil
        local current=G.CurrentScope()
        if not current then return end
        local rid,_,raid,peer=A.Drops.View(d);m=G.RunMemory(current,raid or peer,rid)
        if m then
            m.grouped=true;m.left=nil;m.groupSize=safe(GetNumGroupMembers) or m.groupSize;m.category=m.category or category()
            m.controller=A.Access.CanControlRaid(d) and true or false
        end
        return
    end
    if not m or not m.grouped or m.left then return end
    if not leaving then return end -- absence during load, zoning or logout is not a disband
    if not G.leaveAt then G.leaveAt=G.clock;G.lostStamp=now() end
    if G.clock-G.leaveAt<3 then return end
    -- A departing leader cannot distinguish leaving a surviving raid from a disband.
    -- Close only on disband evidence; explicit End Raid remains available.
    local watched=d.raids[m.id]
    if m.controller and G.disbanding==m.scope and watched and raidScope(d,m.id)==m.scope and not watched.finish then
        m.controller=true
        if not A.Access.CanEdit(d) then return end -- retry after guild roster loads
        A.Model.EndDepartedRaid(d,m,leaving and G.departure.stamp or G.lostStamp or now())
    end
    if A.Chat then A.Chat.EndBreak(m.id) end
    closeScope(m.scope);m.left='local';G.disbanding=nil;G.departure=nil;G.leaveAt=nil;G.lostStamp=nil
    if A.UI and A.UI.Refresh then A.UI.Refresh() end
end
local function missingMains(scope)
    local n=A.MainDirectory
    if not scope or not A.Data().activeRaid or not UnitIsGroupLeader or not IsInRaid or not IsInRaid() then return end
    local lead=UnitIsGroupLeader('player')
    if (issecretvalue and issecretvalue(lead)) or not lead or not n.metrics then return end
    if not n.rosterStamp and (n.rx or not (n.metrics.wait=='complete' or n.metrics.wait=='same directory')) then return end
    local d=A.Data();local directory=A.Model.Directory(d)
    if not directory or not A.Sync.GuildPeer(C.Actor()) then return end
    local list={}
    for _,unit in ipairs(C.RaidRoster()) do
        local m=A.Sync.GroupPeer(unit)
        if m and not A.Model.MemberMain(d,m,directory) then list[#list+1]=C.CharacterLabel(m.name) end
    end
    table.sort(list)
    return list[1] and table.concat(list,', ') or nil
end
local function checkLootMethod(scope)
    if scope==G.lootScope and (not scope or G.clock<(G.nextLootCheck or 0)) then return end
    G.lootScope=scope;G.nextLootCheck=G.clock+2
    local method=scope and A.Loot.OtherLootMethod() or nil
    if method~=G.warnedMethod and A.UI and A.UI.LootWarning then
        A.UI.LootWarning(method);G.warnedMethod=method
    end
    if A.UI and A.UI.MainWarning then
        local names=missingMains(scope)
        if G.warnedNames~=names or G.stacked~=(method~=nil) then
            G.warnedNames=names;G.stacked=method~=nil;A.UI.MainWarning(names,G.stacked)
        end
    end
end
function G.Tick(dt)
    G.clock=G.clock+(dt or .1)
    if not G.lifeAt or G.clock>=G.lifeAt then G.lifeAt=G.clock+1;G.Lifecycle();if A.Chat then A.Chat.Tick() end end
    if not G.Ready() then checkLootMethod(nil);return end
    if G.results and G.results[1] then G.PumpResult() end
    if G.fastWait then
        local w=G.fastWait
        if w.p.scope==G.CurrentScope() then G.fastWait=nil;fastAccept(w.p,w.sender)
        elseif G.clock-w.at>8 or G.closedRaids[w.p.scope] then G.fastWait=nil end
    end
    if G.repeatOpen and G.clock>=G.repeatOpen.at then
        local v=G.repeatOpen
        if v.db~=A.Data() or v.session.status~='bidding' or raidScope(v.db,v.session.raid)~=G.CurrentScope() then
            if v.session.waitingOpen then v.session.waitingOpen=nil;v.session.status='cancelled' end
            G.repeatOpen=nil
        elseif not v.sent then
            submitOpen(v)
        elseif v.sent==1 then
            if sendNow(v.msg) then v.sent=2;v.at=G.clock+2.5 else v.at=G.clock+.35 end
        else -- a third copy for whoever lost both, only from spare allowance
            G.repeatOpen=nil
            if allowance()>RESERVE then sendNow(v.msg) end
        end
    end
    if G.alerts and next(G.alerts) then
        local expired={}
        for id,a in pairs(G.alerts) do if G.clock-a.at>7 then G.alerts[id]=nil;expired[#expired+1]=a end end
        table.sort(expired,function(a,b) if a.at~=b.at then return a.at<b.at end;return phases[a.phase]<phases[b.phase] end)
        for _,a in ipairs(expired) do
            if raidScope(A.Data(),a.session.raid)==G.CurrentScope() and (a.phase~='open' or a.session.status=='bidding') then A.Loot.Announce(a.text) end
        end
    end
    for token,t in pairs(G.incoming) do
        local idle=G.clock-(t.progress or t.created)
        if idle>30 then G.incoming[token]=nil
        elseif idle>4 and G.clock>=(t.nextRepair or 0) and t.total>8 then
            t.nextRepair=G.clock+6
            local id=token:match(':([%w%-]+)$')
            for n=1,t.total do
                if not t.blocks[math.floor((n-1)/8)+1] and not t.parts[n] then if id then sendNow('P8|'..id..'|'..n) end;break end
            end
        end
    end
    for token,t in pairs(G.seen)do if G.clock-t>180 then G.seen[token]=nil end end
    local db=A.Data()
    local k=G.CurrentScope()
    if k then
        G.queryAttempt=nil;G.nextQuery=nil
    elseif G.registered and (G.queryAttempt or 0)<5 and G.clock>=(G.nextQuery or 0) then
        enqueue({t='Q'},'raid-query')
        G.queryAttempt=(G.queryAttempt or 0)+1
        G.nextQuery=G.clock+3*2^(G.queryAttempt-1)
    end
    checkLootMethod(k)
    for id,w in pairs(G.waitingOffers or {}) do
        if w.packet.scope==k then G.waitingOffers[id]=nil;if G.Member(w.sender) then G.Accept(w.packet,w.sender) end
        elseif G.closedRaids[w.packet.scope] or G.clock-w.since>15 then G.waitingOffers[id]=nil end
    end
    if k and G.clock>=(G.nextRecovery or 0) then
        G.nextRecovery=G.clock+1
        for _,offer in pairs(G.offers) do
            if offer.scope==k and key(offer.owner)~=key(C.Actor()) and offer.e and now()>offer.e+3
                and (offer.s=='bidding' or offer.s=='pending' or offer.s=='review')
                and G.clock>=(offer.nextResultAsk or 0) then
                local stored=A.Loot.CurrentSessions(db)[offer.sid]
                if not stored or not stored.eventID then
                    offer.resultDelay=math.min(60,(offer.resultDelay or 2)*2)
                    offer.nextResultAsk=G.clock+offer.resultDelay
                    local msg='W7|'..k..'|'..whole(offer.sid)
                    if #msg<=255 then sendNow(msg) end
                    break
                end
            end
        end
    end
    if G.lastScope~=k then
        local m=G.RunMemory(k)
        if m and m.offers and db.activeRaid then
            for id,s in pairs(A.Loot.CurrentSessions(db)) do
                if s.guid and m.copies and m.copies[s.guid] and m.copies[s.guid]<id then G.TrackCopy(k,s.guid,id) end
            end
        end
        if m and m.offers then for id,o in pairs(m.offers) do
            if o.scope==k and not G.offers[id] then G.offers[id]=o end
        end end
        if A.Loot.preview and A.Loot.preview.scope~=k then A.Loot.preview=nil end
        G.lastScope=k;G.tabIndex=nil;G.current=nil
        if A.UI and A.UI.bossRows and A.UI.view=='Raid' then A.UI.RefreshRaid() end
        if k and G.registered then enqueue({t='Q',offersOnly=true},'loot-query') end
        refresh()
    end
    for id,o in pairs(G.offers)do if o.scope~=k then G.offers[id]=nil end end
    if A.DropWire then A.DropWire.Tick(k) end
    if G.clock-(G.lastPublish or 0)>=.25 then
        G.lastPublish=G.clock
        local best=G.ActiveOffer()
        for _,s in pairs(A.Loot.CurrentSessions(db))do
            -- Chat bids are group-wide, so simultaneous announcements must settle on
            -- one host (earliest deadline, then owner name), never two winners.
            if s.raid==A.Data().activeRaid and s.status=='bidding' and key(s.owner)==key(C.Actor()) and best and key(best.owner)~=key(s.owner) then pcall(A.Loot.Cancel,s) end
            local prev=G.published[s]
            if (s.status=='bidding' and not prev) or (prev and (prev.status~=s.status or prev.winner~=s.winner or prev.gp~=s.gp
                or s.status=='pending' and prev.selected~=A.Loot.Selection(s))) then G.Publish(s) end
        end
        local ui=A.UI;local card=ui and ui.lootTabPanel and ui.lootTabPanel.card
        if ui and ui.lootTabShown and card and card:IsVisible() and card.offer and card.offer.s=='bidding' and G.paintSecond~=now() then
            G.paintSecond=now();ui.RefreshLootTab()
        end
    end
    if not G.registered then return end
    local function part(b)
        if not transmit(table.concat({'D',b.id,b.part,b.total,b.raw:sub((b.part-1)*180+1,b.part*180)},'|')) then return end
        b.part=b.part+1;return b.part>b.total
    end
    if not G.active then G.active=take(false) end
    if G.active then
        local active=G.active
        local before=active.part
        if G.clock-(active.progress or active.created)>120 or part(active) then G.active=nil end
        if active.part~=before then active.progress=G.clock end
        return
    end
    if G.Busy() or allowance()<RESERVE+1 then return end
    if not G.bulk and G.replay then
        local id=next(G.replay)
        if id then
            G.replay[id]=nil;local s=A.Loot.CurrentSessions(db)[id]
            if s then G.Publish(s,true) end
            return
        end
        G.replay=nil
    end
    G.repairCache=G.repairCache or {}
    local repaired=false
    for id,cached in pairs(G.repairCache) do
        if cached~=G.bulk and G.clock-(cached.progress or cached.created)>60 then G.repairCache[id]=nil
        elseif cached.requests and not repaired and not G.forwardAfterRepair then
            local n=next(cached.requests)
            if n then
                if transmit(table.concat({'D',id,n,cached.total,cached.raw:sub((n-1)*180+1,n*180)},'|')) then
                    cached.requests[n]=nil;cached.resent[n]=G.clock
                end
                repaired=true
            else cached.requests=nil end
        end
    end
    G.forwardAfterRepair=repaired
    if repaired then return end
    if not G.bulk then
        G.bulk=take(true)
        if G.bulk and G.bulk.total>8 then
            G.bulk.scope=k;G.repairCache[G.bulk.id]=G.bulk
        end
    end
    local b=G.bulk
    if b then
        local before=b.part
        if part(b) then G.bulk=nil end
        if b.part~=before then b.progress=G.clock end
    end
end
function G.Init()
    if G.frame then return end
    G.nonce=tostring(now())..'-'..math.random(100000,999999)
    local register=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if register then local ok,r=pcall(register,G.prefix);G.registered=ok and not (issecretvalue and issecretvalue(r)) and (r==nil or r==true or r==0) end
    if A.db.ui then A.db.ui.lastLoot=nil end -- Unscoped 0.5.17 spectator cache, never an award record.
    G.database=A.Data();G.RefreshBinding(G.database)
    if hooksecurefunc then
        local function disband() G.disbanding=G.CurrentScope() end
        if C_PartyInfo and type(C_PartyInfo.DisbandParty)=='function' then hooksecurefunc(C_PartyInfo,'DisbandParty',disband)
        elseif type(DisbandGroup)=='function' then hooksecurefunc('DisbandGroup',disband) end
    end
    local f=CreateFrame('Frame');G.frame=f;f:RegisterEvent('CHAT_MSG_ADDON')
    for _,event in ipairs({'PARTY_LOOT_METHOD_CHANGED','CHAT_MSG_SYSTEM','PARTY_LEADER_CHANGED','GROUP_LEFT','GROUP_JOINED','GROUP_ROSTER_UPDATE','UNIT_CONNECTION','PLAYER_ENTERING_WORLD','PLAYER_LEAVING_WORLD','PLAYER_LOGOUT'}) do pcall(f.RegisterEvent,f,event) end
    f:SetScript('OnEvent',function(_,event,...)
        local ok,err
        if event=='PARTY_LOOT_METHOD_CHANGED' or event=='PLAYER_ENTERING_WORLD' then G.nextLootCheck=nil end
        if event=='PARTY_LOOT_METHOD_CHANGED' then return end
        if event=='CHAT_MSG_ADDON' then ok,err=pcall(G.Receive,...) else ok,err=pcall(G.Lifecycle,event,...) end
        if not ok then A.Print(err) end
    end)
    local elapsed=0;f:SetScript('OnUpdate',function(_,dt)elapsed=elapsed+dt;if elapsed>=.1 then local step=elapsed;elapsed=0;local ok,err=pcall(G.Tick,step);if not ok then A.Print(err) end end end)
end
