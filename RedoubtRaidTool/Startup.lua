local _,A=...
-- A disposable local receipt, never exported or used as evidence by a peer.
-- The immutable history and the explicit audit remain authoritative.
local P={format=1};A.Startup=P
local J=A.Journal
local function clean(d,g)
    return g.contentOnly and g.precisionFormat==1 and not (d.pendingSetup or g.needsProjection
        or g.openReceipts or g.damaged or g.inbox or g.legacy or g.restore
        or A.db.pendingLocalHistoryClear or A.LocalHistory.Recovery(d))
end

-- Keep the existing ledger, with a separate array for future canonical appends.
-- Fold IDs and amounts in order without reconstructing or comparing event tables.
local function snapshot(d,head,root,corrections,step)
    local s=J.State(d,step,true)
    -- Restore only decimal precision lost in SavedVariables. Any real change
    -- fails the digest below and falls back to replay. No live mutations here.
    local patch={}
    local function decimals(t,known)
        local result={}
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
    local order,money,recipients=0,0,0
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
        order=(order*257+(e.id%2147483647))%2147483647
        money=(money*257+math.floor((e.delta or 0)*10000+.5))%2147483647
        local identity=(e.main or '')..':'..(e.currency or e.kind)
        for j=1,#identity do recipients=(recipients*257+identity:byte(j))%2147483647 end
    end
    -- Backup.Encode sorts keys and includes a checksum. The input here has no ledger.
    local encoded=A.Backup.Encode({P.format,A.db.profile,d.guildSync.guild,d.guildSync.scope,
        root,head,#events,order,money,recipients,s,corrections or patch})
    s.ledger=events
    return s,encoded:match('CHECKSUM (%d+)'),patch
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
    local state,check,patch=snapshot(d,sync.head,v.root)
    -- Only save a view consistent with the accepted projection. In particular
    -- never promote pending bids or local-only player metadata to guild state.
    if not J.Equal(state,sync.canonical) then return end
    -- The sparse decimal corrections are local cache data, never wire data.
    local receipts={}
    for id,patch in pairs(g.exactNumbers or {}) do
        if g.entries[id] then
            receipts[id]=type(patch)=='string' and A.Backup.Checksum(patch) or A.Backup.Encode(patch):match('CHECKSUM (%d+)')
        end
    end
    g.startup={precision=receipts,format=P.format,profileRules=1,profile=A.db.profile,root=v.root,n=v.n,
        head=A.Model.Copy(sync.head),checksum=check,patch=patch}
end
function P.Restore(d,repairs,step)
    local g=d.guildSync
    local mark=g.startup;g.startup=nil
    if type(mark)~='table' or mark.format~=P.format or mark.profile~=A.db.profile
        or type(mark.patch)~='table' or type(mark.head)~='table' or not clean(d,g) or (repairs and repairs.fixed>0) then return end
    local v=A.HistoryFingerprint.View()
    if not v or v.g~=g or not v.root or v.root~=mark.root or v.n~=mark.n or next(v.bad) then return end
    local state,check=snapshot(d,mark.head,v.root,mark.patch,step)
    if check and check==mark.checksum then return state,mark.head,mark.patch end
end
