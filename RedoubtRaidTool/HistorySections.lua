local _,A=...
local U={};A.HistorySections=U
local X,B=A.HistoryHash,A.Backup
local function sorted(t)local a={};for k in pairs(t) do a[#a+1]=k end;table.sort(a);return a end
-- Use the raid named by the original event, not the current group or wall clock.
function U.Key(e)
    local b=e.body;local op=b.op or {};local raid,mixed
    local function see(id)
        if type(id)=='number' and id>0 then if raid and raid~=id then mixed=true end;raid=id end
    end
    for _,v in ipairs(op.events or {}) do see(v.kind=='raidStart' and v.id or v.raid) end
    for id in pairs(op.drops or {}) do see(id) end
    for _,v in pairs(op.loot or {}) do see(v.raid) end
    for _,v in pairs(op.bidChanges or {}) do see(v.raid) end
    if raid and not mixed then return 'r'..('%.0f'):format(raid) end
    return 'w'..b.pk..':'..math.floor((b.seq-1)/64)
end
function U.Reset()
    U.g=nil;U.dirty=nil;U.job=nil;U.cache=nil;U.seed=nil;U.groups=nil;U.byID=nil
end
local function invalidate(k,sec)
    -- Drop the complete previous revision, including compressed transfer units.
    if not U.seed then U.cache[k]=nil end
    if sec.bytes then U.bytes=U.bytes-sec.bytes end
    sec.hash=nil;sec.archive=nil;sec.bytes=nil;sec.epoch=(sec.epoch or 0)+1
    U.dirty[k]=true
end
local function add(k,id)
    local old=U.byID[id]
    if old and old~=k then
        local sec=U.groups[old];sec.ids[id]=nil;invalidate(old,sec)
        if not next(sec.ids) then U.groups[old]=nil;U.dirty[old]=nil end
    end
    U.byID[id]=k
    local sec=U.groups[k] or {ids={}};U.groups[k]=sec;sec.ids[id]=true;invalidate(k,sec)
end
function U.Written(e) if e and U.g==A.Sync.store and U.g then add(U.Key(e),e.id) end end
local function step()
    if A.HistorySync.CPU()>=U.deadline then coroutine.yield() end
end
local function bind(g)
    U.g=g;U.byID={};U.groups={};U.dirty={};U.bytes=0;U.job=nil
    local saved=g.sectionCache
    if type(saved)~='table' or saved.scope~=g.scope or saved.season~=g.season
        or saved.format~=1 or type(saved.groups)~='table' then
        saved={scope=g.scope,season=g.season,format=1,groups={}};g.sectionCache=saved
    end
    U.cache=saved.groups;U.hits=0;U.built=0;U.compressed=0
    U.seed=coroutine.create(function()
        for id,e in pairs(g.entries) do
            if type(e)=='table' and type(e.body)=='table' and not (g.damaged or {})[id] then add(U.Key(e),id) end;step()
        end
        for k in pairs(U.cache) do if not U.groups[k] then U.cache[k]=nil end end
    end)
end
local function blocks(ids,step,store)
    local res={};local function part(i,j)
        local rows,keys={},{}
        for k=i,j do keys[#keys+1]=ids[k];rows[#rows+1]=store.entries[ids[k]] end
        local wire,len=A.Compact84.Batch85(rows,step)
        if not wire and i<j then local mid=math.floor((i+j)/2);part(i,mid);part(mid+1,j);return end
        res[#res+1]={ids=keys,b85=wire,len=len,cost=wire and #wire+20+40*math.ceil((#wire+20)/205) or math.huge};step()
    end
    for i=1,#ids,40 do part(i,math.min(#ids,i+39)) end
    return res
end
local function cost(list)local n=0;for _,p in ipairs(list)do n=n+p.cost end;return n end
-- A section receipt is valid only for this exact list of immutable original IDs.
-- Never re-hash unrelated raids, nor read compressed bytes during login.
local function build(k,sec)
    local epoch=sec.epoch
    return coroutine.create(function()
        local ids=sorted(sec.ids)
        local old=U.cache[k]
        local hit=type(old)=='table' and X.ValidHex(old.hash,64) and type(old.ids)=='table' and #old.ids==#ids
        if hit then
            for i,id in ipairs(ids) do if id~=old.ids[i] then hit=false;break end;step() end
        end
        if hit and old.check~=B.Checksum(k..old.hash) then hit=false end
        local hash=hit and old.hash or X.Hash(B.Encode({'Redoubt section',1,U.g.scope,U.g.season,k,ids},step))
        if sec.epoch~=epoch then return end
        if hit then U.hits=U.hits+1 else U.built=U.built+1;old={ids=ids,hash=hash,check=B.Checksum(k..hash)};U.cache[k]=old end
        sec.hash=hash;sec.list=ids;U.dirty[k]=nil
        local n=old.bytes
        if type(old.archive)=='table' and type(n)=='number' and n>0 and n+U.bytes<=2097152 then
            U.bytes=U.bytes+n;sec.bytes=n;sec.archive=old.archive
        else old.archive=nil;old.bytes=nil end
    end)
end
function U.Pending()
    local g=A.Sync.store
    return g and A.Sync.bound and (U.g~=g or U.seed~=nil or U.job~=nil or next(U.dirty or {})~=nil)
end
function U.Work(deadline)
    local g=A.Sync.store;if not g then return end
    if U.g~=g then bind(g) end
    U.deadline=deadline
    if not U.seed and not U.job then
        local k=next(U.dirty);if not k then return end
        U.job=build(k,U.groups[k])
    end
    local co=U.seed or U.job
    X.steps=0;X.deadline=deadline
    local ok,err=coroutine.resume(co);X.deadline=nil
    if coroutine.status(co)=='dead' then if U.seed==co then U.seed=nil else U.job=nil end end
    if not ok then error(err) end
end
function U.Manifest(v)
    if not v or not v.root or v.g~=U.g or U.seed or next(U.dirty) or next(v.bad) then return end
    local out={};for k,sec in pairs(U.groups) do if not sec.hash then return end;out[k]={sec.hash,#sec.list} end
    return out
end
-- Only called by a transfer worker. A stale revision falls back to the normal
-- record stream. Check the packed payload again before reusing it from disk.
local function partCheck(p,step)
    return B.Checksum(p.len..':'..table.concat(p.ids)..':'..p.b85,step)
end
local function validParts(parts,sec,step)
    local seen,n={},0
    if #parts==0 then return false end
    for _,p in ipairs(parts) do
        if type(p)~='table' or type(p.ids)~='table' or type(p.b85)~='string' or #p.b85>6145
            or type(p.len)~='number' or p.len<1 or p.len>24576 or type(p.cost)~='number' then return false end
        for _,id in ipairs(p.ids) do
            if seen[id] or not sec.ids[id] then return false end
            seen[id]=true;n=n+1
        end
        if p.check~=partCheck(p,step) then return false end
        step()
    end
    return n==#sec.list
end
function U.Select(key,sec,missing,step)
    local id=tonumber(key:match('^r(%d+)$'))
    local r=id and A.Sync.d.raids[id]
    if not (r and r.finish and sec and sec.hash and sec.list and #sec.list<=3000) or #missing==0 then return end
    local rev,store=sec.epoch,U.g
    local function current() return store==U.g and store==A.Sync.store and U.groups[key]==sec and sec.epoch==rev end
    local all=sec.archive
    if all and not validParts(all,sec,step) then
        if not current() then return end
        U.bytes=U.bytes-sec.bytes;sec.archive=nil;sec.bytes=nil;all=nil
        U.cache[key].archive=nil;U.cache[key].bytes=nil
    end
    if not current() then return end
    -- Do not compress an entire large raid to answer a small request.
    if not all and #missing*4<#sec.list then return end
    if not all then
        local ids={};for i,v in ipairs(sec.list)do ids[i]=v end
        table.sort(ids,function(a,b)return A.Journal.Compare(store.entries[a],store.entries[b]) end)
        all=blocks(ids,step,store)
        local ac=cost(all);if ac==math.huge or not current() then return end
        for _,p in ipairs(all)do p.check=partCheck(p,step);step() end
        if not current() then return end
        U.compressed=U.compressed+1
        if U.bytes+ac<=2097152 and not sec.archive then
            sec.bytes=ac;sec.archive=all;U.bytes=U.bytes+ac
            U.cache[key].archive=all;U.cache[key].bytes=ac
        end
    end
    if #missing==#sec.list then return all end
    local partial=blocks(missing,step,store)
    if current() then return cost(partial)<cost(all) and partial or all end
end
