local _,A=...
-- A disposable local receipt, never exported or used as evidence by a peer.
-- The immutable history and the explicit audit remain authoritative.
local P={format=2};A.Startup=P
local J=A.Journal
local function clean(d,g)
    return g.contentOnly and g.precisionFormat==1 and not (d.pendingSetup or g.needsProjection
        or g.openReceipts or g.damaged or g.inbox or g.legacy or g.restore
        or A.db.pendingLocalHistoryClear or A.LocalHistory.Recovery(d))
end

-- A numerical, order-independent fold for maps, with distinct tags for types.
-- No serialization or whole-profile text buffer on the normal startup path.
local prime=2147483647
local function check(value,step)
    local limit=0
    local function fold(v,depth)
        limit=limit+1;assert(depth<60 and limit<=5000000)
        if step and limit%128==0 then step() end
        local t=type(v)
        if t=='table' then
            local h=71
            for k,x in pairs(v) do
                local pair=(fold(k,depth+1)*65537+fold(x,depth+1))%prime
                h=(h+pair* (pair%4093+17))%prime
            end
            return h
        elseif t=='boolean' then return v and 11 or 13
        elseif t=='number' and v%1==0 then return (v%prime+31)%prime end
        local h=19
        if t=='number' then v=("%.17g"):format(v);h=29 end
        for i=1,#v do h=(h*257+v:byte(i))%prime end
        return h
    end
    return fold(value,1)
end
-- String patches already have an embedded checksum verified by Decode.
function P.PrecisionTag(patch,step)
    if type(patch)=='string' then return patch:match('^RRTBACKUP 1\nCHECKSUM (%d+)') end
    return check(patch,step)
end
-- Extend the ledger receipt as canonical events land, invalidate on replay.
local function extend(a,e)
    a.order=(a.order*257+(e.id%prime))%prime
    a.money=(a.money*257+math.floor((e.delta or 0)*10000+.5))%prime
    local identity=(e.main or '')..':'..(e.currency or e.kind)
    for j=1,#identity do a.who=(a.who*257+identity:byte(j))%prime end
    a.n=a.n+1
end
function P.Advance(state)
    local a=P.running
    if not a or a.source~=state.ledger then P.running=nil;return end
    for i=a.n+1,#state.ledger do extend(a,state.ledger[i]) end
end
-- Keep the existing ledger, with a separate array for future canonical appends.
-- Fold IDs and amounts in order without reconstructing or comparing event tables.
local function snapshot(d,head,root,corrections,step,legacy)
    local s=J.State(d,step,true)
    -- Restore only decimal precision lost in SavedVariables. Any real change
    -- fails the digest below and falls back to replay. No live mutations here.
    local patch={}
    local function decimals(t,known)
        local result={}
        if step then step() end
        for k,v in pairs(t) do
            if type(v)=='table' then
                local nested=decimals(v,known and known[k])
                if next(nested) then result[k]=nested end
            elseif type(v)=='number' and known and known[k] then
                local exact=tonumber(known[k])
                if exact and ('%.14g'):format(exact)==('%.14g'):format(v) then t[k]=exact end
            elseif type(v)=='number' and v%1~=0 and tonumber(('%.14g'):format(v))~=v then
                result[k]=('%.17g'):format(v)
            end
        end
        return result
    end
    patch.state=decimals(s,corrections and corrections.state)
    local a={order=0,money=0,who=0,n=0}
    local events={}
    for i=1,#d.ledger do
        if step and i%16==0 then step() end
        local e=d.ledger[i]
        local fixes=corrections and corrections[i]
        if fixes then
            e=A.Model.Copy(e)
            decimals(e,fixes)
        elseif not corrections and (e.before or e.after or e.delta) then
            local exact=decimals(e)
            if next(exact) then patch[i]=exact end
        end
        events[i]=e
        extend(a,e)
    end
    local payload={legacy and 1 or P.format,A.db.profile,d.guildSync.guild,d.guildSync.scope,
        root,head,#events,a.order,a.money,a.who,s,corrections or patch}
    local tag
    if legacy then tag=A.Backup.Encode(payload,step):match('CHECKSUM (%d+)')
    else tag=check(payload,step) end
    s.ledger=events
    a.source=events
    return s,tag,patch,a
end
function P.Save(sync)
    local g,d=sync.store,sync.d
    if not g then return end
    g.startup=nil
    if not sync.bound or d~=A.Data() or d.guildSync~=g or not clean(d,g) or not next(g.entries)
        or sync.dirty or sync.projectJob or sync.projectError or next(sync.created)
        or next(sync.staged) or next(sync.verifying) or A.HistorySync.run
        or #d.ledger~=sync.count or not J.Equal(sync.high,sync.head) then return end
    local v=A.HistoryFingerprint.View()
    if not v or v.g~=g or not v.root or v.audit or next(v.bad) then return end
    local state,check,patch,tally=snapshot(d,sync.head,v.root)
    local a=P.running
    if a and a.source==sync.canonical.ledger and (a.n~=tally.n or a.money~=tally.money or a.order~=tally.order or a.who~=tally.who) then return end
    -- Only save a view consistent with the accepted projection. In particular
    -- never promote pending bids or local-only player metadata to guild state.
    if not J.Equal(state,sync.canonical) then return end
    -- The sparse decimal corrections are local cache data, never wire data.
    local receipts={}
    for id,patch in pairs(g.exactNumbers or {}) do
        if g.entries[id] then
            receipts[id]=P.PrecisionTag(patch)
        end
    end
    g.startup={precision=receipts,format=P.format,profileRules=1,profile=A.db.profile,root=v.root,n=v.n,
        head=A.Model.Copy(sync.head),checksum=check,patch=patch}
    -- On a clean exit keep just one copy in the existing snapshot format.
    -- Without a snapshot the per-write numeric tags survive independently.
    g.numberTags=nil
end
function P.Restore(d,repairs,step)
    P.running=nil
    local g=d.guildSync
    local mark=g.startup;g.startup=nil
    if type(mark)~='table' or (mark.format~=P.format and mark.format~=1) or mark.profile~=A.db.profile
        or type(mark.patch)~='table' or type(mark.head)~='table' or not clean(d,g) or (repairs and repairs.fixed>0) then return end
    local v=A.HistoryFingerprint.View()
    if not v or v.g~=g or not v.root or v.root~=mark.root or v.n~=mark.n or next(v.bad) then return end
    -- An older client can cache a visible reversal before it understands
    -- replacements. Reproject only those caches; clean upgrades stay fast.
    for _,s in pairs(d.lootSessions or {}) do if step then step() end;if s.replaced then return end end
    local state,check,_,a=snapshot(d,mark.head,v.root,mark.patch,step,mark.format==1)
    if check and check==mark.checksum then P.running=a;return state,mark.head,mark.patch end
end
