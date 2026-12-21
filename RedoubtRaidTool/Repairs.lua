local _,A=...
local X,B=A.HistoryHash,A.Backup
local P={};A.JournalStorage=P
local function clone(v)
    if type(v)~='table' then return v end
    local t={};for k,w in pairs(v)do t[k]=clone(w)end;return t
end
local function number(v)return type(v)=='number' and v==v and v>=0 and v<math.huge end
-- Run backwards from current balances so imports need no assumed starting balance.
local function index(profile)
    local ix,bal={},{}
    local function add(main,p)
        if not (number(p.ep) and number(p.gp)) then return end
        local r=p.ep/math.max(50,p.gp);local set=ix[main] or {};ix[main]=set;set[r]=true
    end
    for main,p in pairs(profile.players or {})do bal[main]={ep=p.ep,gp=p.gp};add(main,bal[main]) end
    local ledger=profile.ledger or {}
    for i=#ledger,1,-1 do
        if i%50==0 then coroutine.yield() end
        local e=ledger[i]
        if e.main and (e.currency=='gp' or e.currency=='ep') then
            local p=bal[e.main] or {};bal[e.main]=p
            p[e.currency]=e.after;add(e.main,p);p[e.currency]=e.before;add(e.main,p)
        end
    end
    return ix
end
local function alternatives(v,seen)
    local a,used,history={},{},{}
    local function take(n)
        if number(n) and n~=v and not used[n] and math.abs(n-v)<=math.max(1,math.abs(v))*5e-6 then
            used[n]=true;a[#a+1]=n
        end
    end
    for n in pairs(seen or {}) do history[n]=true;take(n) end
    -- Small-denominator convergents also cover players whose old balances
    -- aren't present in the local ledger. All candidates still require exact ID.
    local x,n0,d0,n1,d1=v,0,1,1,0
    for i=1,28 do
        local f=math.floor(x);local n,d=f*n1+n0,f*d1+d0
        if d>100000 or n>1000000000 then break end
        take(n/d);local rest=x-f;if rest<1e-15 then break end
        n0,d0,n1,d1=n1,d1,n,d;x=1/rest
    end
    table.sort(a,function(l,r)
        if history[l]~=history[r] then return history[l]==true end
        local dl,dr=math.abs(l-v),math.abs(r-v);return dl<dr or (dl==dr and l<r)
    end)
    if seen and seen[v] then table.insert(a,1,v) else a[#a+1]=v end;return a
end
function P.test(e,r)
    local op=e.body.op
    if type(op)~='table' or not(op.loot or op.bidChanges) then return 'UNRESOLVED' end
    if not r.index then r.index=index(r.profile) end
    local b=clone(e.body);op=b.op
    local groups,map={},{}
    local function row(x)
        if type(x)~='table' or type(x[2])~='string' or not number(x[3]) then return end
        local v,main=x[3],x[2];local by=map[main] or {};map[main]=by
        local g=by[v]
        if g==nil then
            local a=alternatives(v,r.index[main]);g=false
            if #a>1 then g={a=a,rows={}};groups[#groups+1]=g end
            by[v]=g
        end
        if g then g.rows[#g.rows+1]=x end
    end
    for _,s in pairs(op.loot or {}) do
        for _,list in ipairs({'bidSnapshot','finalBids'}) do for _,x in ipairs(s[list] or {}) do row(x) end end
    end
    for _,patch in pairs(op.bidChanges or {})do
        for _,at in ipairs(patch.r and patch.r.at or {})do row(at[2]) end
    end
    if #groups==0 then return 'UNRESOLVED' end
    if #groups>40 then return 'LIMIT' end
    local tries=0
    local function search(i)
        if tries>=64 then return 'LIMIT' end
        local g=groups[i]
        if not g then
            tries=tries+1;coroutine.yield()
            if X.Hash(B.Encode(b))==e.id then
                r.candidate=b;return 'PR_MATCH'
            end
        else
            for _,val in ipairs(g.a) do
                for _,x in ipairs(g.rows) do x[3]=val end
                local result=search(i+1);if result then return result end
            end
        end
    end
    return search(1) or 'UNRESOLVED'
end

-- Most writer/loot IDs exceed 10^12 but still survive the client's 14
-- significant digits exactly. Only a key that could actually change needs
-- the serialized fallback (two distinct keys could collapse into one).
local function losesDigits(n)
    return (n%1~=0 or math.abs(n)>=1e14) and tonumber(('%.14g'):format(n))~=n
end
local function precision(t,step)
    local p
    if step then step() end
    for k,v in pairs(t) do
        if type(k)=='number' and losesDigits(k) then return nil,true end
        local x,raw
        if type(v)=='number' and (v%1~=0 or losesDigits(v)) then x=('%.17g'):format(v)
        elseif type(v)=='table' then x,raw=precision(v,step);if raw then return nil,true end end
        if x then p=p or {};p[k]=x end
    end
    return p
end
local function restore(t,p,strict)
    local out
    for k,v in pairs(p) do
        local old=t[k];local x
        if type(v)=='table' and type(old)=='table' then x=restore(old,v,strict)
        elseif type(v)=='string' and type(old)=='number' then x=tonumber(v);assert(x and x==x and math.abs(x)<math.huge)
            if strict then assert(x==old or ('%.14g'):format(x)==('%.14g'):format(old)) end
        else error('Invalid local precision data') end
        if x~=old then
            if not out then out={};for key,val in pairs(t)do out[key]=val end end
            out[k]=x
        end
    end
    return out or t
end
function P.Remember(g,e)
    local patch,raw=precision(e.body)
    if raw then patch=B.Encode(e.body) end
    if patch then
        g.exactNumbers=g.exactNumbers or {};g.exactNumbers[e.id]=patch
        g.numberTags=g.numberTags or {};g.numberTags[e.id]=A.Startup.PrecisionTag(patch)
    else
        if g.exactNumbers then g.exactNumbers[e.id]=nil end
        if g.numberTags then g.numberTags[e.id]=nil end
    end
end
local function slice()
    if X.deadline and A.HistorySync.CPU()>=X.deadline then coroutine.yield() end
end
-- A pcall boundary cannot be yielded across in WoW Lua. Resume a private
-- worker so a large saved numeric patch can be decoded across frames.
local function recover(fn)
    local co=coroutine.create(fn)
    repeat
        local ok,value,extra=coroutine.resume(co)
        if not ok or coroutine.status(co)=='dead' then return ok,value,extra end
        coroutine.yield()
    until false
end
local function repair(r,id,e)
    assert(type(e)=='table' and e.id==id and X.ValidHex(id,64) and type(e.body)=='table')
    local b=e.body
    local patch=r.g.exactNumbers and r.g.exactNumbers[id]
    if patch then
        local ok,c=recover(function()
            if type(patch)=='string' then return B.DecodeSliced(patch,slice) end
            return restore(b,patch)
        end)
        if ok and c~=b and X.Hash(B.Encode(c))==id then
            e.body=c;r.restored=r.restored+1;P.Remember(r.g,e);return
        end
    end
    if X.Hash(B.Encode(b))~=id then
        r.candidate=nil
        if P.test(e,r)~='PR_MATCH' then r.bad[id]=true;return end
        e.body=r.candidate;r.candidate=nil;r.fixed=r.fixed+1
    end
    P.Remember(r.g,e)
end
-- Numeric corrections are separate from the history. Check their local
-- storage tag before changing a rounded value, including after an interrupted
-- logout. No journal contents are encoded or hashed on the normal path.
local function numberTag(patch,oldFormat,step)
    if oldFormat then
        if type(patch)=='string' then return B.Checksum(patch,step) end
        return B.Encode(patch,step):match('CHECKSUM (%d+)')
    end
    return A.Startup.PrecisionTag(patch,step)
end
-- 1.0.13 stored many whole records for otherwise stable numeric table keys.
-- Import those once, retaining only the sparse corrections on future logins.
local function unpackNumbers(e,patch,tag,oldFormat,step)
    assert(type(e)=='table' and type(e.body)=='table')
    if type(patch)=='table' then
        local body=restore(e.body,patch,true)
        if body~=e.body and tag then assert(tag==numberTag(patch,oldFormat,step)) end
        return body,patch
    end
    assert(type(patch)=='string')
    if tag then assert(tag==numberTag(patch,oldFormat,step)) end
    local exact=B.DecodeSliced(patch,step)
    local compact,raw=precision(exact,step)
    if raw then
        -- A rounded key cannot be looked up reliably in the loaded table.
        assert(tag and exact.g==e.body.g and exact.season==e.body.season and exact.pk==e.body.pk
            and exact.seq==e.body.seq and exact.by==e.body.by)
        return exact,patch
    end
    local body=compact and restore(e.body,compact,true) or e.body
    assert(A.Journal.Equal(body,exact))
    return body,compact
end
function P.Load(d,step)
    local g=d.guildSync
    local r={profile=d,g=g,legacy=g.precisionFormat~=1,bad={},fixed=0,restored=0,ids={},i=1,cached=0,converted=0}
    P.run=r
    for id in pairs(g.damaged or {}) do r.bad[id]=true end
    local mark=g.startup
    local oldFormat=type(mark)=='table' and mark.format==1
    local tags=type(mark)=='table' and type(mark.precision)=='table' and mark.precision
        or type(g.numberTags)=='table' and g.numberTags or {}
    g.numberTags=oldFormat and {} or tags
    local patches=g.exactNumbers or {}
    if r.legacy then
        -- One-time migration of journals predating exact numeric storage.
        for id in pairs(g.entries) do step();r.ids[#r.ids+1]=id end
    else
        local function suspect(id)
            g.startup=nil
            r.ids[#r.ids+1]=id
        end
        for id in pairs(tags) do
            step()
            if not g.entries[id] then g.startup=nil;tags[id]=nil
            elseif patches[id]==nil and not r.bad[id] then suspect(id) end
        end
        for id,patch in pairs(patches) do
            step()
            local e=g.entries[id]
            if e and not r.bad[id] then
                local ok,body,compact
                if type(patch)=='table' and not oldFormat then
                    ok,body,compact=pcall(unpackNumbers,e,patch,tags[id],false)
                else
                    -- May yield inside the old, full-record decoder.
                    ok,body,compact=recover(function()return unpackNumbers(e,patch,tags[id],oldFormat,step) end)
                end
                if not ok then
                    -- Check only the inconsistent row, never the entire profile.
                    suspect(id)
                else
                    if body~=e.body then e.body=body;r.restored=r.restored+1 end
                    if compact~=patch or not tags[id] or oldFormat then
                        if compact~=patch then patches[id]=compact;r.converted=r.converted+1 end
                        g.numberTags[id]=compact and A.Startup.PrecisionTag(compact) or nil
                    end
                    r.cached=r.cached+1
                end
            end
        end
    end
    if #r.ids==0 then
        g.precisionFormat=1;r.done=true;r.ids=nil
    end
    return r
end
-- Only legacy migration and concrete storage errors reach the repair worker.
function P.Ready(d)
    local r=P.run
    if r.done then return true end
    local g=d.guildSync
    local deadline=A.Sync.frameStop or A.HistorySync.CPU()+1.5
    local steps=0
    repeat
        steps=steps+1
        local id=r.ids[r.i]
        if not id then
            r.done=true;g.precisionFormat=1;g.damaged=next(r.bad) and r.bad or nil;r.index=nil;r.ids=nil
            if r.fixed>0 then A.Print(('Guild history: restored %d original records. No points reapplied.'):format(r.fixed)) end
            if g.damaged then A.Print('Guild history: unreadable records retained. Looking for verified originals during sync.') end
            return true
        end
        if not r.co then
            r.co=coroutine.create(function()r.bad[id]=nil;repair(r,id,g.entries[id])end)
        end
        X.deadline=deadline;X.steps=0;local ok=coroutine.resume(r.co);X.deadline=nil
        if not ok then r.bad[id]=true end
        if not ok or coroutine.status(r.co)=='dead' then r.co=nil;r.i=r.i+1 else return false end
    until steps>=8 or A.HistorySync.CPU()>=deadline
    return false
end
