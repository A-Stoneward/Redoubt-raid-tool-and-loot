local _,A=...
-- Format 2 describes content-addressed history, independent of the addon release. Session
-- and display state never participate. Disk cache is an index, not a second journal.
local P={format=2};A.HistoryFingerprint=P
local X,B=A.HistoryHash,A.Backup
local function sorted(m)local a={};for k in pairs(m) do a[#a+1]=k end;table.sort(a);return a end
local function mark(p,k)
    p.dirty[k]=true;p.cache.blocks[k]=nil;p.cache.root=nil;p.root=nil;p.job=nil
end
local function set(p,id,status)
    local k=id:sub(1,2)
    if not p.members[k] then p.members[k]={} end
    p.members[k][id]=true
    if p.status[id]~=status then mark(p,k) end
    p.status[id]=status
    p.bad[id]=status=='-' or nil
end
local function build(g,force,step)
    local c=g.historyFingerprint
    if type(c)~='table' or c.format~=2 or c.scope~=g.scope or c.season~=g.season
        or type(c.verified)~='table' or type(c.blocks)~='table' then
        c={format=2,scope=g.scope,season=g.season,verified={},blocks={}};g.historyFingerprint=c
    end
    local p={g=g,cache=c,status={},bad={},members={},lists={},dirty={},unknown={},n=0}
    for id,e in pairs(g.entries) do
        if step then step() end
        if not X.ValidHex(id,64) then p.invalidKey=true
        else
            local k=id:sub(1,2);p.n=p.n+1
            local m=p.members[k] or {};p.members[k]=m;m[id]=true
            if not force and (g.damaged or {})[id] then p.status[id]='-';p.bad[id]=true;mark(p,k);c.verified[id]=nil
            elseif type(e)=='table' and e.id==id and c.verified[id]==true then p.status[id]='+'
            else p.unknown[id]=true;mark(p,k);c.verified[id]=nil end
            if not X.ValidHex(c.blocks[k],64) then mark(p,k) end
        end
    end
    for id in pairs(c.verified) do
        if step then step() end
        if not g.entries[id] then
            c.verified[id]=nil;if X.ValidHex(id,64) then mark(p,id:sub(1,2)) end
        end
    end
    for k in pairs(c.blocks) do if not p.members[k] then c.blocks[k]=nil;c.root=nil end end
    if not p.invalidKey and not next(p.unknown) and not next(p.dirty) and c.n==p.n and X.ValidHex(c.root,64) then p.root=c.root end
    return p
end
function P.Attach(g,force,step)
    P.p=build(g,force,step)
end
-- Keep the prospective replacement private across frame boundaries. The
-- caller rechecks its epoch and original chain immediately before commit.
function P.PrepareRepair(g,entries,step)
    local src=g.historyFingerprint
    local shadow={entries=entries,scope=g.scope,season=g.season,damaged=g.damaged}
    if src and src.verified and src.blocks then
        local cache={format=src.format,scope=src.scope,season=src.season,verified={},blocks={}}
        for id,ok in pairs(src.verified) do step();cache.verified[id]=ok end
        for key,digest in pairs(src.blocks) do step();cache.blocks[key]=digest end
        shadow.historyFingerprint=cache
    end
    local p=build(shadow,false,step)
    p.g=g
    return p
end
function P.CommitRepair(p)
    p.g.historyFingerprint=p.cache
    P.p=p
end
-- Called only after a local entry or a checked original has been committed.
function P.Written(id,e)
    local p=P.p;if not p or not e or p.g~=A.Sync.store then return end
    local k=id:sub(1,2)
    if not (p.members[k] and p.members[k][id]) then p.n=p.n+1 end
    p.unknown[id]=nil;p.cache.verified[id]=true;set(p,id,'+')
end
function P.View()
    local p=P.p;if p and (p.invalidKey or p.root) then return p end
end
function P.List(v,k)
    local l=v.lists[k];if not l then l=sorted(v.members[k] or {});v.lists[k]=l end;return l
end
local function task(p)
    local id=next(p.unknown)
    if id then
        local e=p.g.entries[id]
        return function() assert(e and e.id==id);A.Sync.FullCheck(e);return 'verified' end,id,e
    end
    local k=next(p.dirty)
    if k then return function()
        local l=sorted(p.members[k] or {});local a={}
        for i,id in ipairs(l) do a[i]=id..p.status[id] end
        local digest=#l>0 and X.Hash('RRT leaf 2:'..table.concat(a)) or nil
        p.lists[k]=l;p.cache.blocks[k]=digest;p.dirty[k]=nil
    end end
    return function()
        local rows={};for _,key in ipairs(sorted(p.cache.blocks)) do rows[#rows+1]=key..p.cache.blocks[key] end
        local root=X.Hash(B.Encode({'Redoubt content history',2,p.g.scope,p.g.season,p.n,table.concat(rows)}))
        p.cache.n=p.n;p.cache.root=root;p.root=root
        if p.audit then
            if not next(p.bad) then p.g.needsProjection=true;A.Sync.tail=nil;A.Sync.rebuildReason='explicit local audit';A.Sync.rebuildAt=0 end
            A.Print('Local history check complete: '..p.n..' records; '..(next(p.bad) and 'damaged records found.' or 'all verified.'))
            p.audit=nil
        end
    end
end
function P.Work(stop)
    local p=P.p;if not p or p.root or p.invalidKey then return end
    local deadline=stop or A.HistorySync.CPU()+1.5
    for i=1,32 do
        if not p.job then local fn,id,e=task(p);p.job={co=coroutine.create(fn),id=id,e=e} end
        local j=p.job
        X.steps=0;X.deadline=deadline
        local start=A.HistorySync.CPU()
        local ok,err=coroutine.resume(j.co);X.deadline=nil
        p.workUs=(p.workUs or 0)+math.floor((A.HistorySync.CPU()-start)*1000+.5)
        if ok and coroutine.status(j.co)~='dead' then break end
        p.job=nil;p.workDone=(p.workDone or 0)+1
        if j.id then
            if p.unknown[j.id] and p.g.entries[j.id]==j.e then
                p.unknown[j.id]=nil
                if ok and p.audit and p.g.damaged then
                    p.g.damaged[j.id]=nil;if not next(p.g.damaged) then p.g.damaged=nil;p.g.needsProjection=true end
                end
                if ok then p.cache.verified[j.id]=true;set(p,j.id,'+')
                else p.g.damaged=p.g.damaged or {};p.g.damaged[j.id]=true;set(p,j.id,'-') end
            end
        elseif not ok then p.invalidKey=true;A.Print('History fingerprint unavailable: '..tostring(err));break end
        if p.root or A.HistorySync.CPU()>=deadline then break end
    end
end
function P.Audit()
    if not A.Sync.Bind() then return end
    local p=P.p;if p.audit then return end
    -- Do not lose the old verified receipt for unrelated rows in a normal sync.
    -- An explicit audit intentionally discards it and checks actual stored bodies.
    p.g.startup=nil;p.g.historyFingerprint=nil;p.g.sectionCache=nil;p.g.mainDigests=nil;A.HistorySections.Reset();A.MainDirectory.Changed();P.Attach(p.g,true);P.p.audit=true
    A.FullHistory.epoch=A.FullHistory.epoch+1
    A.Print('Checking local history in the background.')
end
