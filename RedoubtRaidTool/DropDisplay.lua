local _,A=...
local F={};A.DropDisplay=F
local D,C=A.Drops,A.Compat
local function int(n,a,b)return type(n)=='number' and n>=a and n<=b and n%1==0 end
local function clean(s,n)return type(s)=='string' and #s>0 and #s<=n and not s:find('[%c|]') end
local function findDrop(rows,k)
    for i,e in ipairs(rows or {}) do if (e.wireKey or D.RowKey(e,i))==k then return e end end
end
local function cacheKey(id,k)return ('%.0f'):format(id)..'/'..k end
-- Independent physical receipts, separate from the history journal and GP.
-- A later authoritative copy supersedes them without inventing a raid start.
local groupOnly=setmetatable({},{__mode='k'})
local function storage(db)return db.guildSync or groupOnly[db] end
function F.Accept(db,id,raidName,v,live,group,batch)
    if not int(id,1,9007199254740991) or not clean(raidName,200) or type(v)~='table'
        or not clean(v.item,32) or not v.item:match('^item:%d+$') or not D.Eligible(v.quality) or not int(v.quantity,1,100000)
        or not int(v.time,1,1e12) or v.time>C.Now()+30 or not clean(v.source,200) or not D.ValidSource({name=raidName},v.sourceGUID,v.source) then return end
    local store=storage(db)
    if not store and group then store={};groupOnly[db]=store end
    if not store then return end
    local raid=db.raids[id];if raid and raid.name~=raidName then return end
    local k=D.RowKey(v);local key=cacheKey(id,k);local c=store.dropDisplay or {}
    local old=c[key];local known=findDrop(raid and raid.drops,k)
    if not known or known.quantity<v.quantity or known.source=='Trash' and v.source~='Trash' then
        if not old then
            local n,first,min=0,nil,math.huge
            for key,x in pairs(c) do n=n+1;if x.time<min then min=x.time;first=key end end
            if n>=2048 then c[first]=nil end
        end
        if not old or v.quantity>old.quantity or old.source=='Trash' and v.source~='Trash' then
            c[key]={raid=id,raidName=raidName,mlCapture=true,item=v.item,sourceGUID=v.sourceGUID,
                source=v.source=='Trash' and old and old.source or v.source,time=v.time,
                quantity=math.max(v.quantity,old and old.quantity or 0),quality=v.quality}
            store.dropDisplay=c
        end
    elseif old then c[key]=nil end
    if live and v.time>=A.Chat.since then A.Chat.Drop(db,id,c[key] or known) end
    if batch then return end -- JournalChanged refreshes the completed batch.
    local u=A.UI
    if u and u.view=='Loot' and u.frame and u.frame:IsShown() then u.RefreshLoot() end
    if u and u.dropShown then u.RefreshDrop() end
end
function F.Prune(db,op)
    local store=db.guildSync;local cache=store and store.dropDisplay;if not cache then return end
    if op and op.restore then store.dropDisplay=nil;return end
    if op and not op.drops then return end
    for k,e in pairs(cache) do if not op or op.drops and op.drops[e.raid] then
        local r=db.raids[e.raid];local row=findDrop(r and r.drops,D.RowKey(e))
        if row and row.quantity>=e.quantity and (row.source~='Trash' or e.source=='Trash') then cache[k]=nil end
    end end
    if not next(cache) then store.dropDisplay=nil end
end
function F.ByRaid(db)
    local store=storage(db);local groups={}
    for _,v in pairs(store and store.dropDisplay or {}) do
        local group=groups[v.raid] or {};groups[v.raid]=group;group[#group+1]=v
    end
    return groups
end
function F.Rows(db,id,rows,groups)
    local store=storage(db)
    local cache
    if groups then cache=groups[id] else cache=store and store.dropDisplay end
    if not cache then return rows end
    local out,idx={},{};for i,e in ipairs(rows or {}) do out[i]=e;idx[e.wireKey or D.RowKey(e,i)]=i end
    for _,v in pairs(cache) do if v.raid==id then
        local k=D.RowKey(v);local i=idx[k]
        if not i then out[#out+1]=v
        elseif v.quantity>out[i].quantity or out[i].source=='Trash' and v.source~='Trash' then
            local e={};for a,b in pairs(out[i]) do e[a]=b end
            e.quantity=math.max(e.quantity,v.quantity);if e.source=='Trash' then e.source=v.source end;out[i]=e
        end
    end end;return out
end
function F.Verified(db,env)
    local b=env.body
    for id,s in pairs(b.op and b.op.drops or {}) do
        if type(s)=='table' and type(s.rows)=='table' and (C.FullNameKey(s.master)==b.by or C.FullNameKey(s.witness)==b.by) then
            local r=db.raids[id]
            local name=r and r.name or s.raidName
            if name then for _,v in ipairs(s.rows) do if type(v)=='table' and v.mlCapture then F.Accept(db,id,name,v,true,nil,true) end end end
        end
    end
end
