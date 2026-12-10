local _,A=...
-- Season 1 stays on disk. A content-addressed, officer-confirmed list defines
-- which original pre-multiraid envelopes may cross the new transport.
local T={};A.Cutover=T
local X,B,C=A.HistoryHash,A.Backup,A.Compat
local function hex(s)return type(s)=='string' and X.ValidHex(s,64) end
local function root(scope,ids)return X.Hash(B.Encode({'Redoubt baseline 1',A.season,scope,ids})) end
local function setup(g)
    if T.g~=g then
        T.g=g;T.rx=nil;T.last=nil;T.delay=5;T.conflict=nil;T.allowed={};T.pending=false;T.queries={}
        local m=g.baseline97
        if m then
            assert(type(m.ids)=='table' and root(g.scope,m.ids)==m.root,'Invalid stored baseline; original history retained.')
            for _,id in ipairs(m.ids) do T.allowed[id]=true end
        else
            for _,e in pairs(g.entries) do if type(e)~='table' or type(e.body)~='table' or e.body.proto~=9 then T.pending=true;break end end
        end
    end
end
function T.Bind(g) setup(g) end
function T.Allows(e)
    return type(e)=='table' and type(e.body)=='table' and (e.body.proto==9 or e.body.proto==nil and T.allowed and T.allowed[e.id])
end
function T.Status()
    local s=A.Sync;if not s.bound then return 'History baseline: waiting for guild.' end
    local m=s.store.baseline97;local review=s.store.pre97Review;local n=0
    for _ in pairs(review and review.entries or {}) do n=n+1 end
    if m then return ('Season 1 baseline %s: %d originals, confirmed by %s; %d extra local records held for review.'):format(m.root:sub(1,12),#m.ids,m.by,n) end
    return T.pending and 'Local Season 1 history retained. Waiting for the officer-approved baseline. Use /rr baseline confirm on the synchronized officer copy between raids.' or 'No legacy baseline yet; new protocol active.'
end
local function install(m)
    local s=A.Sync;local g=s.store
    assert(not g.baseline97 and root(g.scope,m.ids)==m.root)
    local accepted={};for _,id in ipairs(m.ids) do accepted[id]=true end
    local keep,extra={},{}
    for id,e in pairs(g.entries) do
        if type(e)=='table' and type(e.body)=='table' and e.body.proto==9 or accepted[id] then keep[id]=e else extra[id]=e end
    end
    if next(extra) then
        -- Never destroy or rewrite a discrepant original. Keep a portable view too.
        local view=A.Model.Copy(B.Profile(s.d))
        local copies=g.reviewCopies or {};copies[#copies+1]={at=C.Now(),reason='Unlisted pre-0.9.7 records (before reconciliation)',data=view}
        g.reviewCopies=copies;g.pre97Review={entries=extra,exactNumbers={},at=C.Now()}
        for id in pairs(extra) do
            if g.exactNumbers then g.pre97Review.exactNumbers[id]=g.exactNumbers[id];g.exactNumbers[id]=nil end
            if g.damaged then g.damaged[id]=nil end
        end
        if g.damaged and not next(g.damaged) then g.damaged=nil end
        g.entries=keep;g.historyFingerprint=nil;g.openReceipts=nil;g.needsProjection=true
        g.directoryLinks=nil;g.displayMains=nil;g.mainLabels=nil
        for id in pairs(g.noteProofs or {}) do if not accepted[id] then g.noteProofs[id]=nil end end
    end
    g.baseline97=m;T.allowed=accepted;T.pending=false;T.rx=nil
    if next(extra) then s.bound=false;A.JournalStorage.run=nil;s.Bind();s.rebuildAt=0 end
    A.Print(T.Status())
end
function T.Confirm()
    local s=A.Sync;assert(s.Bind() and A.Access.CanEdit(s.d),'Officer rank and guild required.')
    local g=s.store;if g.baseline97 then return T.Status() end
    assert(not g.damaged and not g.needsProjection and not g.openReceipts and not g.inbox and not A.LocalHistory.Recovery(s.d)
        and A.FullHistory.ReadyRoot(),'Wait for a complete verified local history fingerprint.')
    for _,r in pairs(s.d.raids) do assert(r.finish or r.pendingStart,'End all raids before confirming the baseline.') end
    local ids={};for id,e in pairs(g.entries) do if e.body.proto~=9 then ids[#ids+1]=id end end
    assert(#ids>0,'There is no pre-update history on this character to confirm.')
    table.sort(ids);install({root=root(g.scope,ids),ids=ids,by=C.Actor()})
    return 'Season 1 baseline confirmed. Keep the pre-update export until the guild has updated.'
end
local width=32
function T.Raw(msg,peer,row,ch,raw,packet)
    if msg:sub(1,3)~='Z9|' then return false end
    local s=A.Sync;local g=s.store;local m=g.baseline97
    local op=msg:sub(4,4)
    if op=='?' and msg=='Z9|?' and m and A.Access.CanEdit(s.d) then
        local t=GetTime();if t-(T.queries[peer] or -10)>3 then T.queries[peer]=t
            packet({t='baseline97',root=m.root,n=#m.ids,by=m.by},peer,0,'Z:info:'..peer) end
    elseif op=='P' and m and ch=='WHISPER' then
        local h,i=msg:match('^Z9|P|(%x+)|(%d+)$');i=tonumber(i)
        if h==m.root and i and i>=1 and i<=math.ceil(#m.ids/width) then
            local a={};for j=(i-1)*width+1,math.min(i*width,#m.ids) do a[#a+1]=m.ids[j] end
            packet({t='baseline97',root=h,i=i,ids=a},peer,1,'Z:page:'..peer..':'..i)
        end
    end
    return true
end
function T.Message(o,peer,row,ch)
    if ch~='WHISPER' or not hex(o.root) then return end
    local g=A.Sync.store
    if g.baseline97 then
        if g.baseline97.root~=o.root and T.conflict~=o.root then T.conflict=o.root;A.Print('Different Season 1 baseline from '..row.name..'; retained the locally confirmed baseline.') end
        return
    end
    local r=T.rx
    if not o.i then
        if not C.WriterRank(row.rank) then return end -- first trust anchor comes directly from a current officer
        if r or type(o.n)~='number' or o.n<0 or o.n>1000000 or o.n%1~=0 or type(o.by)~='string' then return end
        if #o.by>200 then return end
        r={root=o.root,by=o.by,peer=peer,n=o.n,ids={},i=1,at=GetTime()};T.rx=r
    else
        if not r or r.root~=o.root or r.peer~=peer or o.i~=r.i or type(o.ids)~='table'
            or #o.ids~=math.min(width,r.n-#r.ids) then return end
        local last=r.ids[#r.ids]
        for _,id in ipairs(o.ids) do if not hex(id) or last and last>=id then return end;last=id end
        for _,id in ipairs(o.ids) do r.ids[#r.ids+1]=id end
        r.i=r.i+1;r.at=GetTime();r.sent=nil
    end
    if #r.ids==r.n then
        if root(g.scope,r.ids)==r.root then install({root=r.root,by=r.by,ids=r.ids}) else T.rx=nil end
    end
end
function T.Tick(raw)
    if T.g.baseline97 then return end
    local t=GetTime();local r=T.rx
    if r and t-r.at>40 then T.rx=nil;r=nil end
    if r then if not r.sent or t-r.sent>=8 then r.sent=t;raw('Z9|P|'..r.root..'|'..r.i,r.peer) end
    elseif not T.last or t-T.last>=T.delay then T.last=t;T.delay=math.min(300,T.delay*2);raw('Z9|?') end
end
