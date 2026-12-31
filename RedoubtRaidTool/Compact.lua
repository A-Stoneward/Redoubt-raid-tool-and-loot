local _,A=...
local Q={};A.Compact84=Q
local X,B,J,M,D=A.HistoryHash,A.Backup,A.Journal,A.Model,A.Deflate
local floor=math.floor
-- Binary integers and length-prefixed strings; printable encoding is applied
-- only at the transport boundary. No floating-point journal IDs are truncated.
local function writer()
    local t={}
    local function n(v)
        assert(type(v)=='number' and v>=0 and v<=9007199254740991 and floor(v)==v)
        repeat local c=v%128;v=floor(v/128);t[#t+1]=string.char(c+(v>0 and 128 or 0)) until v==0
    end
    local function s(v) if v==nil then n(0) else assert(type(v)=='string' and #v<=512);n(#v+1);t[#t+1]=v end end
    local function h(v)assert(X.ValidHex(v,64));t[#t+1]=(v:gsub('..',function(c)return string.char(tonumber(c,16))end))end
    return n,s,h,function()return table.concat(t)end
end
local function reader(raw)
    local p=1
    local function take(c)assert(p+c-1<=#raw);local s=raw:sub(p,p+c-1);p=p+c;return s end
    local function n(max)
        local v,fac=0,1
        for i=1,8 do local c=take(1):byte();v=v+(c%128)*fac;if c<128 then assert(v<=(max or 9007199254740991));return v end;fac=fac*128 end
        error('Invalid compact number.')
    end
    local function s()local l=n(513);if l>0 then return take(l-1)end end
    local function h()return(take(32):gsub('.',function(c)return ('%02x'):format(c:byte())end))end
    return n,s,h,function()assert(p==#raw+1)end
end
local function zig(v)return v>=0 and 2*v or -2*v-1 end
local function unzig(v)return floor(v%2==0 and v/2 or -(v+1)/2)end
local function only(t,k)for a in pairs(t)do if a~=k then return false end end;return true end
local function rowsOf(rs)
    local t={};for i,r in ipairs(rs or {}) do t[i]={character=r.character,main=r.main,pug=r.pug} end;return t
end
local function snapshot(raid,id)
    local r=A.Data().raids[raid];if not r then return end
    if r.attendance and r.attendance.id==id then return r.attendance.roster end
    if not id then return end
    local l=A.Data().ledger;for i=#l,1,-1 do local e=l[i];if e.id==id then
        if e.raid==raid and (e.kind=='checkpoint' or e.kind=='attendance') then return e.roster end;return end end
end
local function candidates(raid)
    local r=A.Data().raids[raid];return r and {r.checkpoints and r.checkpoints[#r.checkpoints] or false,r.attendance and r.attendance.id or false} or {}
end
local function members(n,s,rows)
    n(#rows);for _,r in ipairs(rows)do s(r.character);s(r.main or nil);n((r.main==nil and 4 or 0)+(r.pug==nil and 0 or r.pug and 2 or 1))end
end
local function readMembers(n,s)
    local rows={};for i=1,n(40)do local ch,m=s(),s();local f=n(6);assert(ch and f%4<3);local r={character=ch,main=m or false};if f>=4 then r.main=nil end;if f%4~=0 then r.pug=f%4==2 end;rows[i]=r end;return rows
end
local function membership(k)
    local rows=rowsOf(k.assessments)
    for _,id in ipairs(candidates(k.raid))do if id then local r=snapshot(k.raid,id);if r and J.Equal(r,rows) then return id,rows end end end
    return nil,rows
end
local function common(e,n,s)
    s(e.actor);s(e.actorMain);n(e.id);n(e.time);n(e.raid or 0)
end
local function readCommon(season,n,s)
    local e={actor=s(),actorMain=s(),season=season,syncExplicitScope=true};e.id=n();e.time=n();local raid=n();if raid~=0 then e.raid=raid end;return e
end
local function manual(e,n,s)
    assert(e.scope=='main' and e.manual==1 and e.syncExplicitScope and (e.currency=='gp' or e.currency=='ep'))
    s(e.main);s(e.manualRank);s(e.reason);n(e.currency=='gp' and 1 or 0)
    -- Decimal form round-trips both integer and fractional EP/GP adjustments.
    s(('%.17g'):format(e.delta))
end
local function readManual(e,n,s)
    e.main=s();e.manualRank=s();e.reason=s();e.currency=n(1)==1 and 'gp' or 'ep';e.delta=assert(tonumber(s()))
    e.kind='points';e.scope='main';e.manual=1;return e
end
-- In new v3-compatible boss originals the balance pair is a deterministic
-- representation of the delta, not the player's balance. Both 0.8.3 and
-- 0.8.4 project the real before/after from their own ordered journal.
function Q.Shaped(es)
    local out=M.Copy(es)
    for i=2,#out do local p=out[i];p.before=math.max(0,-p.delta);p.after=p.before+p.delta end
    return out
end
local function compactBoss(es,n,s,h,inline)
    local k=es[1];assert(k.bossAccounting==2 and k.bossNotice==1 and k.assessments and #k.assessments<=40)
    s(k.name);s(k.raidName)
    for _,key in ipairs(M.BossFlags) do n(zig(k.epValues[key])) end
    local ref,rows=membership(k)
    if ref and not inline then n(1);n(ref);h(X.Hash(B.Encode(rows))) else n(0);members(n,s,rows) end
    local exceptions={}
    for i,r in ipairs(k.assessments) do
        local mask=0;for j,key in ipairs(M.BossFlags) do assert(type(r[key])=='boolean');if r[key]then mask=mask+2^(j-1)end end
        if mask~=1 then exceptions[#exceptions+1]={i,mask} end
    end
    n(#exceptions);for _,r in ipairs(exceptions)do n(r[1]);n(r[2])end
end
local function readBoss(k,n,s,h)
    k.kind='boss';k.name=s();k.raidName=s();k.bossNotice=1;k.bossAccounting=2;k.epValues={}
    for _,key in ipairs(M.BossFlags)do k.epValues[key]=unzig(n(20000))end
    local rows
    if n(1)==1 then local id=n();local hash=h();local snap=snapshot(k.raid,id)
        if not snap or X.Hash(B.Encode(snap))~=hash then return nil,'snapshot' end
        rows=rowsOf(snap)
    else rows=readMembers(n,s)end
    local ex={};for i=1,n(#rows)do local j=n(#rows);assert(j>=1 and ex[j]==nil);ex[j]=n(127)end
    local ac={}
    for i,r in ipairs(rows)do
        for j,key in ipairs(M.BossFlags)do r[key]=floor((ex[i] or 1)/2^(j-1))%2==1 end
        if r.main then local f=ac[r.main] or {};ac[r.main]=f;for _,key in ipairs(M.BossFlags)do if r[key]then f[key]=true end end end
    end
    k.assessments=rows;local es={k};local mains={};for m in pairs(ac)do mains[#mains+1]=m end;table.sort(mains)
    for _,m in ipairs(mains)do local delta,mixed,why=M.BossAmounts(ac[m],k.epValues)
        if delta~=0 or mixed then
            local before=math.max(0,-delta)
            es[#es+1]={kind='points',scope='main',currency='ep',actor=k.actor,actorMain=k.actorMain,season=k.season,time=k.time,raid=k.raid,boss=k.id,id=k.id+#es*4294967296,syncExplicitScope=true,main=m,delta=delta,before=before,after=before+delta,reason=M.BossReason(k.name,why)}
        end
    end
    return es
end
local function encodeLive(env,trace,inline)
    local b=env.body;local es=b.op and b.op.events;local k=es and es[1]
    if b.v~=3 or not k or not only(b.op,'events') or not k.syncExplicitScope or b.by~=A.Compat.FullNameKey(k.actor) then return end
    local mode=k.progress and b.proto==9 and J.ProgressBatch(es) and 3
        or k.kind=='boss' and 2 or #es==1 and A.Journal.ManualEvent(k) and 1
    if not mode then return end
    if mode==3 and k.raidAward then
        -- Legacy readers accept the full tagged Progress events via Wire.
        if not A.Versions.CompactRaidAwards() then return end
        mode=4
    end
    local n,s,h,result=writer();n(mode+(b.proto==9 and 2 or 0));n(b.season);h(env.id);h(b.pk);n(b.seq);n(b.clock);s(trace)
    local ds={};for pk in pairs(b.deps)do ds[#ds+1]=pk end;table.sort(ds);n(#ds)
    for _,pk in ipairs(ds)do n(pk==b.pk and 0 or 1);if pk~=b.pk then h(pk)end;h(b.deps[pk])end
    common(k,n,s)
    if mode==3 or mode==4 then
        -- Actor, raid, timestamp, amount and reason are common to the entire award.
        if mode==4 then s(k.raidAward) end
        s(('%.17g'):format(k.delta));n(#es)
        for _,e in ipairs(es) do s(e.character);s(e.main) end
    elseif mode==1 then manual(k,n,s) else compactBoss(es,n,s,h,inline) end
    return result()
end
function Q.Read(raw,scope)
    local n,s,h,done=reader(raw);local mode=n(6);assert(mode>0);local proto=mode>2 and 9 or nil;if proto then mode=mode-2 end;local season=n();assert(season==A.season)
    local id=h();local pk=h();local body={proto=proto,v=3,g=scope,season=season,pk=pk,seq=n(),clock=n(),deps={}};local trace=s()
    for i=1,n(500)do local key=n(1)==0 and pk or h();assert(not body.deps[key]);body.deps[key]=h()end
    local k=readCommon(season,n,s);body.by=A.Compat.FullNameKey(k.actor)
    local es
    if mode==3 or mode==4 then
        if mode==4 then
            k.raidAward=s()
            assert(A.Rules.RaidAwardByCommand[k.raidAward],'Unknown raid award.')
        end
        local delta=assert(tonumber(s()));es={}
        for i=1,n(40) do
            local e=M.Copy(k);e.kind='points';e.progress=true;e.reason='Progress';e.currency='ep';e.delta=delta
            e.id=k.id+(i-1)*4294967296;e.character=s();e.main=s();es[i]=e
        end
        assert(J.ProgressBatch(es))
    elseif mode==1 then es={readManual(k,n,s)} else es=readBoss(k,n,s,h);if not es then return nil,id end end
    done();body.op={events=es};return {t='entry',season=season,e={body=body,id=id},trace=trace}
end
function Q.Live(env,trace)
    local raw=encodeLive(env,trace);if not raw then return end
    -- Defend against optional/new event fields and nonconsecutive projected
    -- row IDs. Only use this schema if it reproduces the original object.
    local obj=Q.Read(raw,env.body.g);if not obj or not J.Equal(obj.e,env) then return end
    return D:EncodeForWoWAddonChannel(raw)
end
-- Historical batches are self-contained: their initial parent and last hash
-- travel with the data. A gap or another writer starts a new independent run.
local function strings(n,s)
    local map,count={},0
    return function(v)
        if v==nil then n(0);return end
        local key=map[v];if key then n(key+1);return end
        n(1);s(v);count=count+1;map[v]=count
    end
end
local function readStrings(n,s)
    local vals={}
    return function()local j=n(512);if j==0 then return end
        if j==1 then local v=assert(s());vals[#vals+1]=v;return v end;return assert(vals[j-1])
    end
end
local function simple(env)
    local b=env.body;local e=b.op and b.op.events and b.op.events[1]
    if type(b.g)~='string' or #b.g>512 or not (b.v==3 and e and #b.op.events==1 and only(b.op,'events') and J.Standalone(env) and J.ManualEvent(e) and e.syncExplicitScope==true and e.season==b.season and e.raid~=0) then return end
    if e.currency~='gp' and e.currency~='ep' then return end
    if e.time<0 or e.time%1~=0 or (e.raid and (e.raid<0 or e.raid%1~=0)) then return end
    return e
end
local function sameDependencies(b,other)
    for k,v in pairs(b.deps)do if k~=b.pk and v~=other.deps[k] then return false end end
    for k in pairs(other.deps)do if k~=b.pk and not b.deps[k] then return false end end
    return true
end
local function runs(rows,step)
    local n,s,h,bytes=writer();local short=strings(n,s);local pos=1;local protocol=rows[1] and rows[1].body.proto;if protocol==9 then n(0) end;n(#rows)
    while pos<=#rows do
        local e=rows[pos];local b=e.body;if b.proto~=protocol then return end;local v=simple(e);if not v then return end
        local last=pos
        while last<#rows do local x=rows[last+1];local xb=x.body
            if xb.proto~=protocol or not simple(x) or xb.pk~=b.pk or xb.by~=b.by or xb.g~=b.g or xb.season~=b.season or xb.seq~=b.seq+last+1-pos or xb.clock~=b.clock+last+1-pos or xb.deps[b.pk]~=rows[last].id or not sameDependencies(b,xb) then break end
            last=last+1
        end
        n(last-pos+1);h(b.pk);short(b.by);short(b.g);n(b.season);n(b.seq);n(b.clock);if b.seq>1 then h(b.deps[b.pk])end;h(rows[last].id)
        local extra={};for pk in pairs(b.deps)do if pk~=b.pk then extra[#extra+1]=pk end end
        table.sort(extra);n(#extra);for _,pk in ipairs(extra)do h(pk);h(b.deps[pk])end
        local prevTime,prevID=0,0
        for i=pos,last do local ev=rows[i].body.op.events[1]
            short(ev.main);short(ev.actor);short(ev.actorMain);short(ev.reason);short(ev.manualRank);short(('%.17g'):format(ev.delta))
            n(ev.currency=='ep' and 0 or 1);n(ev.raid or 0)
            -- Time and ID may decrease after imports: use a reset code.
            if ev.time<prevTime or ev.id<prevID then n(1);prevTime,prevID=0,0 else n(0)end
            n(ev.time-prevTime);n(ev.id-prevID);prevTime,prevID=ev.time,ev.id
            if step then step()end
        end
        pos=last+1
    end
    return bytes()
end
local function unruns(raw,step,limit,receipts)
    local n,s,h,done=reader(raw);local short=readStrings(n,s);local total=n(limit or 20);local proto;if total==0 then proto=9;total=n(limit or 20) end;assert(total>0);local rows={}
    while #rows<total do
        local count=n(total-#rows);assert(count>0);local pk=h();local by=short();local g=short();local season=n();local seq=n();local clock=n()
        local parent=seq>1 and h() or nil;local tail=h();local dependencies={};for i=1,n(500)do local k=h();assert(k~=pk and not dependencies[k]);dependencies[k]=h()end;local tm,id=0,0
        for j=1,count do
            local e={kind='points',scope='main',manual=1,syncExplicitScope=true,season=season}
            e.main=short();e.actor=short();e.actorMain=short();e.reason=short();e.manualRank=short();e.delta=assert(tonumber(short()));e.currency=n(1)==0 and 'ep' or 'gp';local raid=n();if raid~=0 then e.raid=raid end
            if n(1)==1 then tm,id=0,0 end;tm=tm+n();id=id+n();e.time,e.id=tm,id
            local b={proto=proto,v=3,by=by,g=g,pk=pk,season=season,seq=seq+j-1,clock=clock+j-1,deps={[pk]=parent},op={events={e}}}
            for k,v in pairs(dependencies)do b.deps[k]=v end
            parent=X.Hash(B.Encode(b));rows[#rows+1]={id=parent,body=b}
            if step then step()end
        end
        assert(parent==tail,'Batch tail hash mismatch.')
    end
    done();if receipts then for _,e in ipairs(rows) do receipts[e]=e.id end end;return rows
end
function Q.Batch(rows,step)
    local raw=runs(rows,step);local kind=raw and 'm' or 'g'
    if not raw then raw=A.Wire.EncodeRecords(rows,step,true) end
    if #raw>24576 then return end
    local enc=D:EncodeForPrint(D:CompressDeflate(raw,{level=4},step))
    if #enc<=6144 then return kind..enc,#raw end
end
function Q.Unbatch(s,len,step)
    assert(type(s)=='string' and #s<=6145 and (s:sub(1,1)=='m' or s:sub(1,1)=='g'))
    local raw,extra=D:InflateLimited(assert(D:DecodeForPrint(s:sub(2))),len)
    assert(raw and #raw==len and extra==0,'Invalid compressed history batch.')
    if s:sub(1,1)=='m' then return unruns(raw,step) end
    return A.Wire.DecodeRecords(raw,step)
end

-- A schema table describes recurring shapes (award, kill assessment, attendance,
-- etc.) once per batch. Values and unknown fields are preserved, not rederived
-- from the receiver's current raid or settings. W.Encode shares string refs.
local function columns(rows,step)
    local schemas,known={},{};local ticks=0
    local function pack(v)
        if type(v)~='table' then return v end
        ticks=ticks+1;if step and ticks%16==0 then step() end
        local keys={};local array=true
        for k in pairs(v) do keys[#keys+1]=k;if type(k)~='number' or k%1~=0 or k<1 or k>#v then array=false end end
        if array and #keys==#v then
            local a={0};for i=1,#v do a[i+1]=pack(v[i]) end;return a
        end
        table.sort(keys,function(a,b)if type(a)~=type(b) then return type(a)<type(b) end;return a<b end)
        local sig=B.Encode(keys);local pos=known[sig]
        if not pos then pos=#schemas+1;known[sig]=pos;schemas[pos]=keys end
        local a={pos};for i,k in ipairs(keys)do a[i+1]=pack(v[k]) end;return a
    end
    local data={};for i,e in ipairs(rows)do data[i]=pack(e) end
    return A.Wire.Encode({schemas,data},step,true)
end
local function expand(raw,step)
    local obj=A.Wire.Decode(raw,step);local schemas,rows=obj[1],obj[2]
    assert(type(schemas)=='table' and #schemas<=4096 and type(rows)=='table' and #rows>=1 and #rows<=40)
    local ticks=0
    local function get(v)
        if type(v)~='table' then return v end
        ticks=ticks+1;if step and ticks%16==0 then step() end
        local tag=v[1];assert(type(tag)=='number' and tag%1==0 and tag>=0)
        local keys=schemas[tag];assert(tag==0 or type(keys)=='table' and #keys==#v-1)
        local r={};for i=2,#v do local k=tag==0 and i-1 or keys[i-1]
            assert((type(k)=='number' or type(k)=='string') and r[k]==nil);r[k]=get(v[i]) end;return r
    end
    local out={};for i,v in ipairs(rows) do out[i]=get(v) end;return out
end
function Q.Batch85(rows,step)
    assert(#rows>=1 and #rows<=40)
    local raw=runs(rows,step);local kind='m'
    if not raw then raw=columns(rows,step);kind='c' end
    if #raw>24576 then return end
    local wire=D:EncodeForWoWAddonChannel(D:CompressDeflate(raw,{level=4},step))
    if #wire<=6144 then return kind..wire,#raw end
end
function Q.Unbatch85(s,len,step,receipts)
    assert(type(s)=='string' and #s<=6145 and (s:sub(1,1)=='m' or s:sub(1,1)=='c'))
    assert(type(len)=='number' and len>=1 and len<=24576 and len%1==0)
    local raw,extra=D:InflateLimited(assert(D:DecodeForWoWAddonChannel(s:sub(2))),len)
    assert(raw and #raw==len and extra==0)
    if s:sub(1,1)=='m' then return unruns(raw,step,40,receipts) end
    return expand(raw,step)
end
