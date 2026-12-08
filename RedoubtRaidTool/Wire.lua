local _,A=...
-- Text-only, length-delimited network codec. No executable input. The original
-- canonical envelope is reconstructed before checking its original content hash.
local W={};A.Wire=W
local flags={'bossKill','topDamage','death','majorFuckup','specialAssignment1','specialAssignment2','specialAssignment3'}
-- Wire-only reversible representation of the entire 256-bit value. The journal
-- hash is always calculated from the original canonical object.
local alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
local index64={};for i=1,64 do index64[alphabet:sub(i,i)]=i-1 end
local function packedID(hex)
    local out={}
    for i=1,64,3 do
        local n=tonumber(hex:sub(i,i+2),16)
        if i==64 then out[#out+1]=alphabet:sub(n*4+1,n*4+1)
        else local a,b=math.floor(n/64)+1,n%64+1;out[#out+1]=alphabet:sub(a,a)..alphabet:sub(b,b) end
    end
    return table.concat(out)
end
local function originalID(s)
    assert(#s==43);local out={}
    for i=1,41,2 do local a,b=index64[s:sub(i,i)],index64[s:sub(i+1,i+1)];assert(a and b);out[#out+1]=('%03x'):format(a*64+b) end
    local n=index64[s:sub(43)];assert(n and n%4==0);out[#out+1]=('%x'):format(n/4);return table.concat(out)
end
local function clone(t)local d={};for k,v in pairs(t) do d[k]=v end;return d end
local function packEvents(obj)
    local e=obj.t=='entry' and obj.e;local op=e and e.body.op
    local es=op and op.events
    if not es or not es[1] or es[1].kind~='boss' or not es[1].assessments then return obj end
    local out=clone(obj);out.e=clone(e);out.e.body=clone(e.body);out.e.body.op=clone(op)
    local boss=clone(es[1]);local rows={}
    for i,r in ipairs(boss.assessments) do
        local extra=clone(r);local mask=0
        for j,k in ipairs(flags) do if type(r[k])~='boolean' then return obj end
            if r[k] then mask=mask+2^(j-1) end;extra[k]=nil
        end
        extra.character=nil;extra.main=nil
        rows[i]={r.character,r.main,mask,next(extra) and extra or nil}
    end
    boss.assessments=nil
    local shared=clone(es[2] or {});local keys,used={},{}
    for i=2,#es do for k,v in pairs(shared) do if es[i][k]~=v then shared[k]=nil end end end
    local points={}
    for i=2,#es do local p={};points[i-1]=p
        for k,v in pairs(es[i]) do if shared[k]==nil then
            if not used[k] then keys[#keys+1]=k;used[k]=#keys end;p[used[k]]=v
        end end
    end
    out.e.body.op.events=nil;out.bk={boss,rows,shared,keys,points};return out
end
local function restore(o)
    local b=o.bk;if not b then return o end
    assert(o.t=='entry' and not o.e.body.op.events and #b==5 and #b[2]<=80 and #b[5]<=200)
    local es={b[1]};es[1].assessments={}
    for i,r in ipairs(b[2]) do local x=r[4] or {};x.character=r[1];x.main=r[2]
        for j,k in ipairs(flags) do x[k]=math.floor(r[3]/2^(j-1))%2==1 end;es[1].assessments[i]=x
    end
    for i,p in ipairs(b[5]) do local x=clone(b[3]);for j,v in pairs(p) do x[b[4][j]]=v end;es[i+1]=x end
    o.bk=nil;o.e.body.op.events=es;return o
end
-- Use the same lossless boss-column representation for historical batches.
function W.EncodeRecords(entries,step,compact)
    local a={};for i,e in ipairs(entries) do a[i]=packEvents({t='entry',e=e}) end
    return W.Encode(a,step,compact)
end
function W.DecodeRecords(raw,step)
    local a=W.Decode(raw,step);assert(type(a)=='table' and #a>=1 and #a<=20)
    local list={};for i,row in ipairs(a) do assert(row.t=='entry');list[i]=restore(row).e end
    return list
end
function W.Encode(obj,step,compact)
    local out,dict={},{};local index,ticks=0,0
    local function add(s)out[#out+1]=s end
    local function enc(v)
        if step then ticks=ticks+1;if ticks>=256 then ticks=0;step() end end
        local k=type(v)
        if k=='string' then
            if dict[v] then add('@'..dict[v]..':') else
                index=index+1;dict[v]=index
                if compact and #v==64 and not v:find('[^0-9a-f]') then add('!'..packedID(v)) else add('$'..#v..':'..v) end
            end
        elseif k=='number' then add('#'..('%.17g'):format(v)..':')
        elseif k=='boolean' then add(v and '+' or '-')
        else assert(k=='table');local n=#v;local c=0;local arr=true
            for key in pairs(v) do c=c+1;if type(key)~='number' or key%1~=0 or key<1 or key>n then arr=false end end
            if arr and c==n then add('['..n..':');for i=1,n do enc(v[i]) end
            else add('{'..c..':');for key,x in pairs(v) do enc(key);enc(x) end end
        end
    end
    enc(packEvents(obj));return (table.concat(out):gsub('[%%%s%c\128-\255]',function(c)return ('%%%02X'):format(c:byte())end))
end
function W.Decode(raw,step)
    local s=raw:gsub('%%(%x%x)',function(x)return string.char(tonumber(x,16))end)
    local p,dict,nodes=1,{},0
    local function dec(depth)
        nodes=nodes+1;if step and nodes%256==0 then step() end;assert(depth<60 and nodes<=900000 and p<=#s)
        local k=s:sub(p,p);p=p+1;if k=='+' then return true elseif k=='-' then return false end
        if k=='!' then local v=originalID(s:sub(p,p+42));p=p+43;dict[#dict+1]=v;return v end
        local z=assert(s:find(':',p,true));assert(z-p<=25);local n=assert(tonumber(s:sub(p,z-1)));p=z+1
        if k=='#' then assert(n==n and math.abs(n)<math.huge);return n end
        assert(n>=0 and n%1==0)
        if k=='@' then return assert(dict[n]) elseif k=='$' then assert(n<=#s-p+1);local v=s:sub(p,p+n-1);p=p+n;dict[#dict+1]=v;return v end
        assert((k=='[' or k=='{') and n<=450000);local t={}
        for i=1,n do local key=k=='[' and i or dec(depth+1);assert((type(key)=='number' or type(key)=='string') and t[key]==nil);t[key]=dec(depth+1) end;return t
    end
    local obj=dec(0);assert(p==#s+1);return restore(obj)
end
