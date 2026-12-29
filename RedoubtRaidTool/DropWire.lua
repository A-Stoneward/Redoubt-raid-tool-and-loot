local _,A=...
local W={};A.DropWire=W
local B,C,D,G=A.Backup,A.Compat,A.Drops,A.Group
local function int(n,lo,hi)return type(n)=='number' and n>=lo and n<=hi and n%1==0 end
local function text(s,n)return type(s)=='string' and #s>0 and #s<=n and not s:find('[%c|]') end
local function hash(x)return B.Checksum(B.Encode(x)) end
local function array(t,limit)
    if type(t)~='table' or #t>limit then return end
    local n=0;for k in pairs(t) do if not int(k,1,#t) then return end;n=n+1 end
    return n==#t
end
local function refresh() if A.UI and A.UI.dropShown then A.UI.RefreshDrop() end end
function W.Reset() W.host=nil;W.reader=nil;W.scope=nil;W.replica=nil end
function W.View(db,k)
    local r=W.reader
    if k and r and r.db==db and r.scope==k and (r.partial or r.complete) then return r.partial or r.complete end
    local m=G.RunMemory(k);return m and m.feed
end
local function source(db,k)
    local id,scope,raid,peer=D.View(db)
    if k~=scope or not k or (not raid and not peer) then return end
    return D.Master(),id,raid or peer
end
local function head(h)
    G.SendDropPacket({t='DH',scope=h.scope,name=h.name,keys=h.keys,run=G.nonce,relay=h.relay},'drop-head')
    h.sent=G.clock
end
local function refreshDigest(h)
    h.digest=A.HistoryHash.Hash(B.Encode(h.keys))
end
local function heartbeat(h)
    if not h.checkedGroup or G.clock-h.checkedGroup>=20 then
        h.checkedGroup=G.clock;h.allCompact=true
        for _,r in ipairs(A.Loot.Roster()) do
            if C.RosterNameKey(r.name)~=C.RosterNameKey(C.Actor()) and r.online~=false and A.Sync.GuildPeer(r.name) and not A.Versions.Compact(r.name) then h.allCompact=false;break end
        end
    end
    if not h.allCompact then head(h);return end
    if not h.digest then refreshDigest(h) end
    G.SendDropPacket({t='DR',scope=h.scope,run=G.nonce,n=#h.keys,root=h.digest},'drop-pulse')
    h.sent=G.clock
end
local function page(h,i,previous)
    G.SendDropPacket({t='DP',scope=h.scope,i=i,key=h.keys[i],rows=h.pages[i],relay=h.relay,previous=previous,run=G.nonce},'drop-page-'..i)
end
local validStatus={bidding=true,pending=true,review=true,awarded=true,delivered=true,undone=true,cancelled=true}
local function pack(h,db,id,raid,replica)
    if not replica and raid==db.raids[id] then D.Normalize(db,id) end
    local sessions,byDrop={},{}
    local function remember(k,s)
        local old=sessions[k];if not old or old.id<s.id then sessions[k]=s end
    end
    for _,s in pairs(not replica and (id==db.activeRaid and A.Loot.CurrentSessions(db) or db.lootSessions) or {}) do if s.raid==id then
        remember(s.guid,s)
        if s.dropKey and s.dropUnit then
            local byUnit=byDrop[s.dropKey] or {};byDrop[s.dropKey]=byUnit
            if not byUnit[s.dropUnit] or byUnit[s.dropUnit].id<s.id then byUnit[s.dropUnit]=s end
        end
    end end
    local pages,keys={},{}
    for i,e in ipairs(raid.drops or raid.rows or {}) do
        local k=e.wireKey or D.RowKey(e,i)
        local row={k,e.item,e.quality,e.quantity,e.time,e.source,e.sourceGUID or false}
        local awards=A.Model.Copy(e.awards or {})
        for unit,guid in pairs(e.itemGUIDs or {}) do
            local s=sessions[guid];if s then
                awards[unit]={s.id,s.status,s.eventID and s.winner or '',s.deliveredAt~=nil}
            end
        end
        -- A different ML may have bound the GUID before the host received it.
        for _,s in pairs(byDrop[k] or {}) do
            awards[s.dropUnit]={s.id,s.status,s.eventID and s.winner or '',s.deliveredAt~=nil}
        end
        if next(awards) then row[8]=awards end
        pages[i]={row};keys[i]=hash(pages[i])
    end
    local old=h.keys or {};h.pages=pages;h.keys=keys;h.name=raid.name;h.ref=raid;h.rev=raid.dropRevision
    if not h.digest or not A.Journal.Equal(old,keys) then refreshDigest(h) end
    local updated=#keys~=#old
    for i,key in ipairs(keys) do if old[i]~=key then page(h,i,old[i]) end end
    -- Existing copies can update independently; send the manifest on structural
    -- changes, bootstrap, requested repairs and the ordinary recovery heartbeat.
    if updated or not h.sent then head(h) end
end
function W.Invalidate() if W.host then W.host.dirty=true end end
local function matches(r,i)return r.pages[i] and r.keys and r.pages[i].key==r.keys[i] end
-- The organizer (or a remaining guild officer in this group) can attest
-- physical rows from the game's actual ML. A PUG/non-officer ML gets no
-- authority to author balances, bids, winners or delivery confirmations.
function W.Archive(db,k)
    if not A.Sync or not A.Sync.Commit then return end
    local m=G.RunMemory(k);local r=m and db.raids[m.id]
    if not r or r.finish or r.start~=m.start or C.FullNameKey(r.owner or D.Owner(db,m.id))~=C.FullNameKey(m.owner) then return end
    local f=m.feed;local ml=m.feedMaster
    if not f or not ml or ml~=C.FullNameKey(D.Master()) or G.CurrentScope()~=k then return end
    if W.archivedFeed==f and W.archivedRaid==r then return end
    if not A.Access.CanEdit(db) then return end
    W.archivedFeed=f;W.archivedRaid=r
    local found={};for i,e in ipairs(r.drops or {}) do found[D.RowKey(e,i)]=e end
    local updated=false
    for _,v in ipairs(f.rows) do
        if D.Eligible(v.quality) and v.sourceGUID and v.wireKey==D.RowKey(v) then
            local old=found[v.wireKey]
            if not old then
                local e={item=v.item,sourceGUID=v.sourceGUID,source=v.source,time=v.time,quantity=v.quantity,quality=v.quality,mlCapture=true}
                r.drops=r.drops or {};r.drops[#r.drops+1]=e;found[v.wireKey]=e;updated=true
            elseif v.quantity>old.quantity then old.quantity=v.quantity;updated=true end
        end
    end
    if updated then
        r.dropMaster=ml;r.dropWitness=C.Actor();r.dropRevision=(r.dropRevision or 0)+1;A.Sync.Commit(db)
    end
end
local function finish(r)
    if not r.keys then return end
    local list={};for i=1,#r.keys do if not matches(r,i) then return end end
    if r.complete and r.complete.keys==r.keys then return end
    for i=1,#r.keys do for _,row in ipairs(r.pages[i].rows) do list[#list+1]=row end end
    r.partial=nil;r.complete={rows=list,name=r.name,keys=r.keys}
    local m=G.RunMemory(r.scope);if m then m.feed=r.complete;m.feedMaster=r.master end
    W.Archive(r.db,r.scope)
    refresh()
end
local function reader(db,k)
    local r=W.reader
    if not r or r.db~=db or r.scope~=k then
        r={db=db,scope=k,pages={},oldRuns={}};W.reader=r
    end
    return r
end
local function request(r)
    if r.lastAsk and G.clock-r.lastAsk<5 then return end
    local missing={}
    if r.keys then for i=1,#r.keys do if not matches(r,i) then missing[#missing+1]=i;if #missing==8 then break end end end end
    if r.keys and #missing==0 then return end
    G.SendDropPacket({t='DQ',scope=r.scope,pages=missing},'drop-query');r.lastAsk=G.clock
end
function W.Tick(k)
    if W.scope~=k then W.scope=k;W.host=nil;if W.reader and W.reader.scope~=k then W.reader=nil end;refresh() end
    if not k or not G.registered then return end
    if W.nextTick and G.clock<W.nextTick then return end;W.nextTick=G.clock+1
    local db=A.Data();local owner,id,raid=source(db,k);if not owner then return end
    if C.FullNameKey(owner)==C.FullNameKey(C.Actor()) and raid then
        raid=D.HostRaid(db,id,k,raid);if not raid then return end
        local h=W.host
        if not h or h.scope~=k or h.db~=db then h={scope=k,db=db};W.host=h end
        if h.dirty or h.ref~=raid or h.rev~=raid.dropRevision or h.loot~=db.lootSessions then
            -- Offers and results carry the state of a running auction. Send the
            -- table after it, or at once when a new item dropped.
            h.since=h.since or G.clock
            local rows=raid.drops or raid.rows or {}
            if not h.keys or #rows~=#h.keys or G.clock-h.since>=45 or not (G.Busy() or A.Loot.Pending(db)) then
                h.since=nil;h.dirty=nil;h.loot=db.lootSessions;pack(h,db,id,raid)
            end
        end
        if h.sent and G.clock-h.sent>=60 then heartbeat(h) end
    else
        W.Archive(db,k)
        W.host=nil
        local r=reader(db,k)
        if r.master~=C.FullNameKey(owner) then W.reader=nil;r=reader(db,k);r.master=C.FullNameKey(owner) end
        request(r)
    end
end
local function unpackRows(t,raid)
    if not array(t,24) then return end
    local rows={}
    for i,v in ipairs(t) do
        if type(v)~='table' or not text(v[1],400) or not text(v[2],32) or not v[2]:match('^item:%d+$')
            or not int(v[3],3,5) or not int(v[4],1,100000) or not int(v[5],0,1e12) or not text(v[6],200)
            or (v[7]~=false and not text(v[7],120)) then return end
        if v[8] then
            if type(v[8])~='table' then return end
            for n,a in pairs(v[8]) do
                if not int(n,1,v[4]) or type(a)~='table' or not int(a[1],1,9007199254740991) or not (validStatus[a[2]] or A.Model.LootDestinations[a[2]])
                    or (a[3]~='' and not text(a[3],200)) or type(a[4])~='boolean' or (A.Model.LootDestinations[a[2]] and (a[3]~='' or a[4])) then return end
            end
        end
        local show=D.Eligible(v[3])
        if not show then -- A legacy ML may still capture blues. Keep previously archived copies visible.
            for j,e in ipairs(raid and raid.drops or {}) do if D.RowKey(e,j)==v[1] then show=true;break end end
        end
        if show then rows[#rows+1]={wireKey=v[1],item=v[2],quality=v[3],quantity=v[4],time=v[5],source=v[6],sourceGUID=v[7] or nil,awards=v[8]} end
    end
    return rows
end
function W.Receive(p,sender)
    if not text(p.scope,280) or not G.Member(sender) then return end
    local db=A.Data();local owner,id,raid=source(db,p.scope);if not owner then return end
    if p.t=='DQ' and not array(p.pages,8) then return end
    local relay=(p.t=='DQ' or p.relay) and G.Replica(owner,raid and raid.owner)
    local self=C.FullNameKey(C.Actor())
    if p.t=='DQ' and C.FullNameKey(relay)==self then
        local m=G.RunMemory(p.scope)
        if not m or not m.feed or m.feedMaster~=C.FullNameKey(owner) then return end
        local h=W.replica
        if not h or h.scope~=p.scope or h.ref~=m.feed or h.relay~=owner then
            h={db=db,scope=p.scope,relay=owner};W.replica=h;pack(h,db,id,m.feed,true)
        end
    end
    if C.FullNameKey(owner)==self or (p.t=='DQ' and C.FullNameKey(relay)==self) then
        if p.t=='DQ' and array(p.pages,8) then
            local h=C.FullNameKey(owner)==self and W.host or W.replica;if not h or h.db~=db or h.scope~=p.scope or not h.keys then return end
            if #p.pages==0 then if G.clock-(h.lastReply or -10)>=2 then h.lastReply=G.clock;head(h) end;return end
            h.replies=h.replies or {}
            for _,i in ipairs(p.pages) do if int(i,1,#h.keys) and G.clock-(h.replies[i] or -10)>=10 then h.replies[i]=G.clock;page(h,i) end end
        end
        return
    end
    if p.relay then
        if type(p.relay)~='string' or C.FullNameKey(p.relay)~=C.FullNameKey(owner) or C.FullNameKey(sender)~=C.FullNameKey(relay) then return end
    elseif C.FullNameKey(sender)~=C.FullNameKey(owner) then return end
    local r=reader(db,p.scope)
    if r.master and r.master~=C.FullNameKey(owner) then W.reader=nil;r=reader(db,p.scope) end
    if r.sender and r.sender~=C.FullNameKey(sender) then W.reader=nil;r=reader(db,p.scope) end
    r.master=C.FullNameKey(owner);r.sender=C.FullNameKey(sender)
    local _,_,actual,peer=D.View(db);G.RunMemory(p.scope,actual or peer,id)
    if p.t=='DR' then
        if not int(p.n,0,2048) or not text(p.run,80) or r.oldRuns[p.run] or not A.HistoryHash.ValidHex(p.root,64) then return end
        if r.run==p.run and r.v and p.v<r.v then return end
        if r.keys and r.run==p.run and #r.keys==p.n then
            if r.digestKeys~=r.keys then r.digest=A.HistoryHash.Hash(B.Encode(r.keys));r.digestKeys=r.keys end
            if r.digest==p.root then request(r);return end
        end
        if not r.lastList or G.clock-r.lastList>=5 then r.lastList=G.clock;G.SendDropPacket({t='DQ',scope=r.scope,pages={}},'drop-query') end
        return
    elseif p.t=='DH' then
        if not array(p.keys,2048) or not text(p.name,200) or not text(p.run,80) or r.oldRuns[p.run] then return end
        for _,key in ipairs(p.keys) do if not text(key,12) or not key:match('^%d+$') then return end end
        if r.run==p.run and p.v<=(r.v or 0) then return end
        if r.run and r.run~=p.run then if p.at<r.at then return end;r.oldRuns[r.run]=true end
        r.run,r.v,r.at,r.name=p.run,p.v,p.at,p.name
        if not r.keys or not A.Journal.Equal(r.keys,p.keys) then r.keys=p.keys end
        finish(r);request(r)
    elseif p.t=='DP' then
        if not int(p.i,1,2048) or not text(p.key,12) or not p.key:match('^%d+$') then return end
        local prior=r.pages[p.i]
        if prior and prior.v and p.run==prior.run and p.v<prior.v then return end
        if p.run and r.oldRuns[p.run] then return end
        if prior and prior.key==p.key and (not p.previous or not r.keys or r.keys[p.i]==p.key) then return end
        local rows=unpackRows(p.rows,raid);if not rows or hash(p.rows)~=p.key then return end
        if r.run==p.run and r.keys and p.v<=(r.v or 0) and r.keys[p.i]~=p.key then return end
        if p.run and p.run==r.run and p.v>(r.v or 0) and r.keys and r.keys[p.i]==p.previous and p.previous then
            local keys={};for j,k in ipairs(r.keys) do keys[j]=k end;keys[p.i]=p.key;r.keys=keys
        end
        r.pages[p.i]={key=p.key,rows=rows,v=p.v,run=p.run}
        local base=r.partial or r.complete or (G.RunMemory(r.scope) or {}).feed
        local list,idx={},{}
        for i,v in ipairs(base and base.rows or {}) do list[i]=v;idx[v.wireKey]=i end
        for _,v in ipairs(rows) do local at=idx[v.wireKey] or (#list+1);list[at]=v;idx[v.wireKey]=at end
        r.partial={rows=list,name=r.name or (raid and raid.name) or (peer and peer.name)}
        finish(r)
        for _,v in ipairs(rows) do if v.sourceGUID and v.time>=A.Chat.since then
            v.mlCapture=true;A.Chat.Drop(db,id,v)
        end end
        refresh()
    end
end
