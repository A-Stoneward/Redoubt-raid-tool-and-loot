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
function U.Reset() U.g=nil;U.dirty=nil;U.job=nil;U.cache=nil end
local function invalidate(k,sec)
    -- Drop the complete previous revision, including compressed transfer units.
    if sec.bytes then U.bytes=U.bytes-sec.bytes end
    sec.hash=nil;sec.archive=nil;sec.units=nil;sec.bytes=nil;sec.queued=nil;sec.epoch=(sec.epoch or 0)+1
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
    U.seed=coroutine.create(function()
        for id,e in pairs(g.entries) do
            if type(e)=='table' and type(e.body)=='table' and not (g.damaged or {})[id] then add(U.Key(e),id) end;step()
        end
    end)
end
local function blocks(ids,step)
    local res={};local function part(i,j)
        local rows,keys={},{}
        for k=i,j do keys[#keys+1]=ids[k];rows[#rows+1]=A.Sync.store.entries[ids[k]] end
        local wire,len=A.Compact84.Batch85(rows,step)
        if not wire and i<j then local mid=math.floor((i+j)/2);part(i,mid);part(mid+1,j);return end
        res[#res+1]={ids=keys,b85=wire,len=len,cost=wire and #wire+20+40*math.ceil((#wire+20)/205) or math.huge};step()
    end
    for i=1,#ids,40 do part(i,math.min(#ids,i+39)) end
    return res
end
local function cost(list)local n=0;for _,p in ipairs(list)do n=n+p.cost end;return n end
local function build(k,sec,archive)
    local epoch=sec.epoch
    return coroutine.create(function()
        if not archive then
            local ids=sorted(sec.ids);local hash=X.Hash(B.Encode({'Redoubt section',1,U.g.scope,U.g.season,k,ids}))
            if sec.epoch==epoch then sec.hash=hash;sec.list=ids;U.dirty[k]=nil end
        else
            local ids={};for i,id in ipairs(sec.list)do ids[i]=id end
            table.sort(ids,function(a,b)return A.Journal.Compare(U.g.entries[a],U.g.entries[b]) end)
            local all=blocks(ids,step);local ac=cost(all);if ac==math.huge or U.bytes+ac>2097152 then return end
            local units,total={},ac
            for _,id in ipairs(ids) do local p=blocks({id},step)[1];units[id]=p;total=total+p.cost
                if total+U.bytes>2097152 then units=nil;total=ac;break end
            end
            if sec.epoch==epoch and U.bytes+total<=2097152 then
                sec.archive=all;sec.units=units;sec.bytes=total;U.bytes=U.bytes+total
            end
        end
    end)
end
function U.Pending()
    local g=A.Sync.store;if not g or not A.Sync.bound then return false end
    if U.g~=g or U.seed or U.job or next(U.dirty or {}) then return true end
    return U.nextArchive~=false
end
function U.Work(deadline)
    local g=A.Sync.store;if not g then return end
    if U.g~=g then bind(g);U.nextArchive=true end
    U.deadline=deadline
    if not U.seed and not U.job then
        local k=next(U.dirty);if k then U.job=build(k,U.groups[k],false);U.nextArchive=true
        else
            for name,sec in pairs(U.groups)do
                local id=tonumber(name:match('^r(%d+)$'));local r=id and A.Sync.d.raids[id]
                if r and r.finish and not sec.queued and #sec.list<=3000 then
                    sec.queued=true;U.job=build(name,sec,true);break
                end
            end
            if not U.job then U.nextArchive=false;return end
        end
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
-- Immutable per-revision compressed chunks. Compare actual stored sizes, including
-- a frame allowance, with the individually sendable missing records. The receiver
-- always merges originals; no profile replacement is possible.
function U.Select(sec,missing)
    if not sec.archive or #missing==0 then return end
    if #missing==#sec.list then return sec.archive end
    if not sec.units then return end
    local parts={};for i,id in ipairs(missing) do parts[i]=sec.units[id];if not parts[i] then return end end
    return cost(parts)<cost(sec.archive) and parts or sec.archive
end
