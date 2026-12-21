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

-- SavedVariables may shorten a floating-point literal. Keep a sparse tree
-- of exact decimal strings, local to this installation and never transmitted.
-- Sensitive numeric keys are rare: retain the canonical body in that case.
local function sensitive(n)return n%1~=0 or math.abs(n)>=1000000000000 end
local function precision(t)
    local p
    for k,v in pairs(t) do
        if type(k)=='number' and sensitive(k) then return nil,true end
        local x,raw
        if type(v)=='number' and sensitive(v) then x=('%.17g'):format(v)
        elseif type(v)=='table' then x,raw=precision(v);if raw then return nil,true end end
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
    if patch then g.exactNumbers=g.exactNumbers or {};g.exactNumbers[e.id]=patch
    elseif g.exactNumbers then g.exactNumbers[e.id]=nil end
end
local function slice()
    if X.deadline and A.HistorySync.CPU()>=X.deadline then coroutine.yield() end
end
-- A pcall boundary cannot be yielded across in WoW Lua. Resume a private
-- worker so a large saved numeric patch can be decoded across frames.
local function recover(fn)
    local co=coroutine.create(fn)
    repeat
        local ok,value=coroutine.resume(co)
        if not ok or coroutine.status(co)=='dead' then return ok,value end
        coroutine.yield()
    until false
end
local function repair(r,id,e)
    assert(type(e)=='table' and e.id==id and X.ValidHex(id,64) and type(e.body)=='table')
    local b=e.body
    local patch=r.g.exactNumbers and r.g.exactNumbers[id]
    if patch and r.receipts and not r.retrying then
        local ok,corrected=recover(function()
            local tag
            if r.receiptFormat==1 then
                tag=type(patch)=='string' and B.Checksum(patch,slice) or B.Encode(patch,slice):match('CHECKSUM (%d+)')
            else tag=A.Startup.PrecisionTag(patch,slice) end
            assert(r.receipts[id]==tag and r.g.historyFingerprint.verified[id])
            if type(patch)=='string' then return B.DecodeSliced(patch,slice) end
            return restore(b,patch,true)
        end)
        if ok then
            if corrected~=b then e.body=corrected;r.restored=r.restored+1 end
            r.cached=r.cached+1;return
        end
        r.g.startup=nil;r.receipts=nil;r.retrying=true
    end
    if patch then
        local ok,c=recover(function()
            if type(patch)=='string' then return B.DecodeSliced(patch,slice) end
            return restore(b,patch)
        end)
        if ok and c==b and not r.legacy and not r.retrying then return end
        if ok and c~=b and X.Hash(B.Encode(c))==id then
            e.body=c;r.restored=r.restored+1;return
        end
    end
    if X.Hash(B.Encode(b))~=id then
        r.candidate=nil
        if P.test(e,r)~='PR_MATCH' then r.bad[id]=true;return end
        e.body=r.candidate;r.candidate=nil;r.fixed=r.fixed+1
    end
    P.Remember(r.g,e)
end
-- First upgrade: audit in slices, including entries without bidders. On later
-- logins visit only precision-protected or previously rejected entries.
function P.Ready(d)
    local g=d.guildSync;if not g then return true end
    local r=P.run
    if r and r.g==g and r.done then return true end
    if not r or r.g~=g then
        r={profile=d,g=g,legacy=g.precisionFormat~=1,bad={},fixed=0,restored=0,ids={},i=1}
        for id in pairs(g.damaged or {})do r.bad[id]=true end
        if r.legacy then for id in pairs(g.entries)do r.ids[#r.ids+1]=id end
        else
            for id in pairs(g.exactNumbers or {})do if g.entries[id] then r.ids[#r.ids+1]=id end end
            for id in pairs(r.bad)do if not(g.exactNumbers and g.exactNumbers[id]) then r.ids[#r.ids+1]=id end end
        end
        local mark,fp=g.startup,g.historyFingerprint
        r.cached=0
        if not r.legacy and not (g.damaged or g.needsProjection or g.inbox or g.openReceipts or d.pendingSetup)
            and type(mark)=='table' and (mark.format==A.Startup.format or mark.format==1) and mark.profile==A.db.profile and mark.profileRules==1
            and type(mark.precision)=='table' and type(fp)=='table' and fp.root and fp.root==mark.root and fp.n==mark.n then
            r.receipts=mark.precision;r.receiptFormat=mark.format
            for id in pairs(r.receipts) do
                if not (g.entries[id] and g.exactNumbers and g.exactNumbers[id]) then
                    r.receipts=nil;g.startup=nil;r.legacy=true;r.ids={}
                    for key in pairs(g.entries) do r.ids[#r.ids+1]=key end
                    break
                end
            end
        end
        P.run=r
    end
    local deadline=A.Sync.frameStop or A.HistorySync.CPU()+1.5
    local steps=0
    repeat
        steps=steps+1
        local id=r.ids[r.i]
        if not id then
            r.done=true;r.receipts=nil;g.precisionFormat=1;g.damaged=next(r.bad) and r.bad or nil;r.index=nil;r.ids=nil
            if r.fixed>0 then A.Print(('Guild history: restored %d original records. No points reapplied.'):format(r.fixed)) end
            if g.damaged then A.Print('Guild history: unreadable records retained. Looking for verified originals during sync.') end
            return true
        end
        if not r.co then
            r.co=coroutine.create(function()r.retrying=r.bad[id];r.bad[id]=nil;repair(r,id,g.entries[id])end)
        end
        X.deadline=deadline;X.steps=0;local ok=coroutine.resume(r.co);X.deadline=nil
        if not ok then r.bad[id]=true end
        if not ok or coroutine.status(r.co)=='dead' then r.co=nil;r.i=r.i+1 else return false end
    until (not r.receipts and steps>=8) or A.HistorySync.CPU()>=deadline
    return false
end
