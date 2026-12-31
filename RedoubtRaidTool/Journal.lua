local _,A=...
local J={};A.Journal=J
local M,B,C=A.Model,A.Backup,A.Compat
local fields={'schema','season','players','characters','classes','ranks','ledger','nextID','raids','rules','lastRaid','lootSessions','nextLootID','journalOrder','retired'}
local stride=4294967296
function J.ID(d,nextID)
    if not A.db or d~=A.Data() then return nextID end
    local guid=C.UnitGUID('player');local low=guid and guid:match('(%x+)$')
    -- A restored snapshot can repeat both the actor GUID and the previous
    -- event counter. Keep the compact batch stride, but use the current
    -- writer's stable suffix for newly created event and loot IDs.
    local owner=A.Sync and A.Sync.WriterTag and A.Sync.WriterTag(d)
        or low and tonumber(low:sub(-8),16) or tonumber(A.HistoryHash.Hash(C.FullNameKey(C.Actor())):sub(1,8),16)
    -- Preserve a writer's high-water mark across backups/imports as well.
    local clocks=A.db.journalIDs or {};A.db.journalIDs=clocks
    local k=tostring(guid or C.FullNameKey(C.Actor()))
    local tick=math.max(math.floor((nextID-1)/stride),clocks[k] or 0)+1
    local id=tick*stride+owner
    assert(id<9007199254740990,'Guild history ID limit reached.');clocks[k]=tick;return id
end
function J.State(d,step,skipLedger)
    local t={};for _,k in ipairs(fields)do if not skipLedger or k~='ledger' then t[k]=M.Copy(d[k],step) end end
    for id,s in pairs(t.lootSessions or {}) do if s.transient then t.lootSessions[id]=nil end end
    for _,r in pairs(t.raids)do r.members=nil;r.participants=nil;r.breakUntil=nil end
    return t
end
function J.Validate(s,allowPendingStart,step)
    B.Validate({format='RedoubtRaidTool',version=2,season=A.season,addonVersion=A.version or 'Guild',createdAt=0,profile='Guild',database=s,guild={}},allowPendingStart,step)
    for _,p in pairs(s.players) do assert(p.gp>=50,'Invalid GP minimum.')end
end
-- The per-client observation contains only mutable metadata, never balances.
-- Raid progress and balances are projections of the immutable event stream.
function J.Meta(d,step)
    local t={players={},characters=M.Copy(d.characters,step),classes=M.Copy(d.classes,step),ranks=M.Copy(d.ranks,step),rules=M.Copy(d.rules,step),loot=M.Copy(d.lootSessions or {},step),drops={},rowRefs={}}
    for id,s in pairs(t.loot) do if s.transient then t.loot[id]=nil end end
    for k,p in pairs(d.players)do if step then step() end; t.players[k]={name=p.name,rank=p.rank}end
    for id,r in pairs(d.raids)do if step then step() end; if r.drops then t.rowRefs[id]=r.drops;t.drops[id]={rows=M.Copy(r.drops,step),rev=r.dropRevision or 0,master=r.dropMaster,witness=r.dropWitness}end end
    return t
end
local function equal(a,b)
    if a==b then return true end;if type(a)~='table' or type(b)~='table' then return false end
    for k,v in pairs(a)do if not equal(v,b[k]) then return false end end
    for k in pairs(b)do if a[k]==nil then return false end end;return true
end
J.Equal=equal
-- Only bid fields may be patched. Financial and lifecycle transitions always
-- carry the complete session; original v3 envelopes remain byte-for-byte valid.
local bidFields={bids=true,waitingBids=true,bidSnapshot=true,osBids=true}
local function mapDiff(a,b)
    local changes={}
    for k,v in pairs(b or {}) do if not a or a[k]~=v then changes[k]=v end end
    for k in pairs(a or {}) do if not b or b[k]==nil then changes[k]=false end end
    return next(changes) and changes
end
-- Rows are ordered. Send changed/added rows with their final positions; move
-- unchanged rows for the rare case where their relative order changed.
function J.RowDiff(a,b)
    a=a or {};b=b or {};local old,seen,remove,place={},{},{},{}
    for i,r in ipairs(a) do old[r[1]]={i,r} end
    local last=0
    for i,r in ipairs(b) do
        local v=old[r[1]];seen[r[1]]=true
        if v and v[1]>last and equal(v[2],r) then last=v[1]
        else place[#place+1]={i,M.Copy(r)} end
    end
    for _,r in ipairs(a) do if not seen[r[1]] then remove[#remove+1]=r[1] end end
    if #place+#remove>0 then return {at=place,del=remove} end
end
local function name(n)return type(n)=='string' and #n>0 and #n<=200 and not n:find('[%c|]') end
function J.PatchRows(a,p)
    assert(type(p)=='table' and type(p.at)=='table' and type(p.del)=='table' and #p.at<=40 and #p.del<=40,'Invalid bid patch.')
    local skip,slots,queue={},{},{}
    for _,n in ipairs(p.del) do assert(name(n) and not skip[n]);skip[n]=true end
    for _,v in ipairs(p.at) do
        local i,r=v[1],v[2];assert(type(i)=='number' and i%1==0 and i>=1 and i<=40 and not slots[i] and type(r)=='table' and name(r[1]) and not skip[r[1]])
        slots[i]=r;skip[r[1]]=true
    end
    for _,r in ipairs(a or {}) do if not skip[r[1]] then queue[#queue+1]=r end end
    local n=#queue+#p.at;assert(n<=40);local result={};local j=1
    for i=1,n do if slots[i] then result[i]=slots[i] else result[i]=assert(queue[j]);j=j+1 end end
    assert(j==#queue+1);return result
end
function J.BidDiff(a,b)
    if not a or a.status~='bidding' or b.status~='bidding' then return end
    for k,v in pairs(a) do if not bidFields[k] and not equal(v,b[k]) then return end end
    for k in pairs(b) do if not bidFields[k] and a[k]==nil then return end end
    local p={guid=b.guid,raid=b.raid}
    p.b=mapDiff(a.bids,b.bids);p.w=mapDiff(a.waitingBids,b.waitingBids)
    p.os=mapDiff(a.osBids,b.osBids)
    p.r=J.RowDiff(a.bidSnapshot,b.bidSnapshot)
    if (a.waitingBids==nil)~=(b.waitingBids==nil) then p.hasWaiting=b.waitingBids~=nil end
    if (a.bidSnapshot==nil)~=(b.bidSnapshot==nil) then p.hasRows=b.bidSnapshot~=nil end
    return p
end
local function patchMap(m,ops,waiting)
    local out={};for k,v in pairs(m or {}) do out[k]=v end
    for k,v in pairs(ops or {}) do assert(name(k) and (type(v)=='boolean' or (waiting and name(v))));out[k]=v or nil end
    return out
end
-- Immutable result: never change a table shared with an earlier journal entry.
function J.PatchBid(s,p,writer)
    assert(s and s.status=='bidding' and s.guid==p.guid and s.raid==p.raid and C.FullNameKey(s.owner)==writer,'Missing matching bid baseline.')
    local out={};for k,v in pairs(s) do out[k]=v end
    if p.b then out.bids=patchMap(s.bids,p.b) end
    if p.os then
        local os=patchMap(s.osBids,p.os)
        out.osBids=next(os) and os or nil
    end
    if p.w or p.hasWaiting~=nil then out.waitingBids=patchMap(s.waitingBids,p.w);if p.hasWaiting==false then out.waitingBids=nil end end
    if p.r then out.bidSnapshot=J.PatchRows(s.bidSnapshot,p.r) end
    if p.hasRows==false then out.bidSnapshot=nil elseif p.hasRows and not out.bidSnapshot then out.bidSnapshot={} end
    return out
end
-- Scan identities (which can change via guild notes), but reuse immutable
-- observations. A point-only change must not copy every archived bid and drop.
function J.Delta(d,meta,count,touched)
    local o={};local edits={}
    local function diff(kind,id,value,previous)
        if kind=='loot' and value.transient then return end
        if not equal(value,previous) then
            if kind=='loot' and previous and previous.status=='bidding' and value.status=='bidding' and J.BidDiff(previous,value) then return end
            local v=M.Copy(value);edits[kind]=edits[kind] or {};edits[kind][id]=v
            o[kind]=o[kind] or {};o[kind][id]=v
            if kind=='drops' and previous then
                -- Row coordinates refer to the author's preceding signed snapshot.
                -- A keyed patch survives independent additive observations.
                local old,seen,changed,removed={},{},{},{}
                for i,r in ipairs(previous.rows) do old[A.Drops.RowKey(r,i)]={r,i} end
                for i,r in ipairs(v.rows) do local k=A.Drops.RowKey(r,i);seen[k]=true
                    if not old[k] or old[k][2]~=i or not equal(old[k][1],r) then changed[#changed+1]={i,k,r} end
                end
                for k in pairs(old) do if not seen[k] then removed[#removed+1]=k end end
                local rows,keys,pos={},{},{}
                for i,x in ipairs(changed) do pos[i]=x[1];keys[i]=x[2];rows[i]=x[3] end
                o.drops[id]={rows=rows,keys=keys,pos=pos,remove=removed,rev=v.rev,master=v.master,witness=v.witness}
            end
        end
    end
    for k,p in pairs(d.players) do local old=meta.players[k]
        if not old or old.rank~=p.rank or old.name~=p.name then diff('players',k,{name=p.name,rank=p.rank},old) end
    end
    for _,k in ipairs({'characters','classes','ranks'}) do for id,v in pairs(d[k]) do diff(k,id,v,meta[k][id]) end end
    if touched then
        for id in pairs(touched) do local s=d.lootSessions and d.lootSessions[id];if s then diff('loot',id,s,meta.loot[id]) end end
    else for id,s in pairs(d.lootSessions or {}) do diff('loot',id,s,meta.loot[id]) end end
    local refs={}
    for id,r in pairs(d.raids) do if r.drops then local old=meta.drops[id]
        if not old or old.rev~=(r.dropRevision or 0) or old.master~=r.dropMaster or old.witness~=r.dropWitness or ((not r.finish or meta.rowRefs[id]~=r.drops) and not equal(old.rows,r.drops)) then
            diff('drops',id,{rows=r.drops,rev=r.dropRevision or 0,master=r.dropMaster,witness=r.dropWitness},old)
        end
        if meta.rowRefs[id]~=r.drops then refs[id]=r.drops end
    end end
    for id,rows in pairs(refs) do if not (edits.drops and edits.drops[id]) then meta.rowRefs[id]=rows end end
    if edits.drops then
        edits.rowRefs=refs
        for id,v in pairs(o.drops) do
            local packet={};for k,x in pairs(v) do packet[k]=x end
            packet.raidName=d.raids[id].name;o.drops[id]=packet
        end
    end
    if not equal(meta.rules,d.rules) and d.rules then o.rules=M.Copy(d.rules) end
    if #d.ledger>count then o.events={};for i=count+1,#d.ledger do o.events[#o.events+1]=M.Copy(d.ledger[i])end end
    return next(o) and o or nil,edits
end
function J.AcceptDelta(meta,edits,op)
    for k,t in pairs(edits) do for id,v in pairs(t) do meta[k][id]=v end end
    if op.rules then meta.rules=op.rules end
end
-- Advance the private rollback state only after successfully signing the delta.
function J.Advance(state,d,o,edits)
    for _,k in ipairs({'schema','season','nextID','lastRaid','nextLootID','journalOrder'}) do state[k]=d[k] end
    local players,raids={},{}
    for k in pairs(edits.players or {}) do players[k]=true end
    for k in pairs(edits.drops or {}) do raids[k]=true end
    for _,e in ipairs(o.events or {}) do
        state.ledger[#state.ledger+1]=e
        if e.main then players[e.main]=true end
        if e.kind=='raidStart' then raids[e.id]=true elseif e.raid and e.kind~='points' and e.kind~='loot' then raids[e.raid]=true end
    end
    for k in pairs(players) do state.players[k]=M.Copy(d.players[k]) end
    for k in pairs(raids) do local r=M.Copy(d.raids[k]);if r then r.members=nil;r.participants=nil;r.breakUntil=nil;state.raids[k]=r end end
    for _,k in ipairs({'characters','classes','ranks'}) do for id,v in pairs(edits[k] or {}) do state[k][id]=v end end
    if edits.loot then state.lootSessions=state.lootSessions or {};for id,v in pairs(edits.loot) do state.lootSessions[id]=v end end
    if o.rules then state.rules=o.rules end
end
function J.Compare(a,b)
    if a.body.clock~=b.body.clock then return a.body.clock<b.body.clock end
    if a.body.by~=b.body.by then return a.body.by<b.body.by end
    return a.id<b.id
end
local function compatible(older,newer)
    if #older.ledger>#newer.ledger then return false end
    for i,e in ipairs(older.ledger)do if not equal(e,newer.ledger[i]) then return false end end
    if #older.ledger==#newer.ledger then
        for _,k in ipairs({'ep','gp'})do local init=k=='ep' and 0 or 50
            for name,p in pairs(older.players)do if p[k]~=(newer.players[name] and newer.players[name][k] or init)then return false end end
            for name,p in pairs(newer.players)do if not older.players[name] and p[k]~=init then return false end end
        end
    end
    return true
end
local function chooseBase(entries)
    local root
    for _,env in pairs(entries) do if env.body.base then
        local s=env.body.base
        if not root or #s.ledger>#root.body.base.ledger or (#s.ledger==#root.body.base.ledger and env.id>root.id)then root=env end
    end end
    if root then for _,env in pairs(entries)do if env.body.base then assert(compatible(env.body.base,root.body.base),'Conflicting pre-0.5.20 histories; keep both exports for reconciliation.')end end end
    return root
end
-- Only the session owner's drop snapshot describes the physical drops. A
-- separate ML writes a binding for the copy they own, sometimes from a stale
-- view. Replaying that writer's snapshot must not erase the host's newer loot.
local function applyDrops(db,id,v,writer)
    local r=assert(db.raids[id],'Waiting for drop raid.')
    if v.master and v.witness and C.FullNameKey(v.witness)==writer and C.FullNameKey(v.master)~=writer then
        -- A officer observation is additive. Never use a partial or
        -- stale replica to erase rows, to bind physical items, or to grant GP.
        local index={};for i,e in ipairs(r.drops or {}) do index[A.Drops.RowKey(e,i)]=e end
        for _,e in ipairs(v.rows) do if e.sourceGUID and e.mlCapture then
            local k=A.Drops.RowKey(e);local old=index[k]
            if old then old.quantity=math.max(old.quantity,e.quantity)
            else
                local row={source=e.source,sourceGUID=e.sourceGUID,item=e.item,quality=e.quality,quantity=e.quantity,time=e.time,mlCapture=true}
                r.drops=r.drops or {};r.drops[#r.drops+1]=row;index[k]=row
            end
        end end
        r.dropRevision=math.max(r.dropRevision or 0,v.rev);r.dropMaster=v.master;r.dropWitness=v.witness
        return
    end
    if (v.master and C.FullNameKey(v.master)==writer) or (not v.master and not r.dropMaster and (not r.owner or C.FullNameKey(r.owner)==writer)) then
        if v.keys then
            local touched,slots,rest={},{},{}
            assert(#v.rows==#v.keys and #v.rows==#v.pos)
            for _,k in ipairs(v.remove) do touched[k]=true end
            for i,k in ipairs(v.keys) do local n=v.pos[i];assert(type(n)=='number' and n>=1 and n%1==0 and not slots[n] and A.Drops.RowKey(v.rows[i],n)==k)
                touched[k]=true;slots[n]=M.Copy(v.rows[i])
            end
            for i,row in ipairs(r.drops or {}) do if not touched[A.Drops.RowKey(row,i)] then rest[#rest+1]=row end end
            local rows={};local j=1;for i=1,#rest+#v.rows do
                if slots[i] then rows[i]=slots[i] else rows[i]=assert(rest[j]);j=j+1 end
            end
            r.drops=rows
        else r.drops=M.Copy(v.rows) end;r.dropRevision=v.rev;r.dropMaster=v.master;r.dropWitness=nil
        return
    end
    if not r.drops then return end
    local mine={}
    for _,s in pairs(db.lootSessions or {}) do
        if s.raid==id and C.FullNameKey(s.owner)==writer then mine[s.guid]=true end
    end
    local indexed,bound={},{}
    for i,e in ipairs(r.drops) do
        indexed[A.Drops.RowKey(e,i)]=e
        for _,guid in pairs(e.itemGUIDs or {}) do bound[guid]=true end
    end
    for i,e in ipairs(v.rows) do
        local dest=indexed[v.keys and v.keys[i] or A.Drops.RowKey(e,i)]
        if dest and dest.item==e.item then for unit,guid in pairs(e.itemGUIDs or {}) do
            if mine[guid] and not bound[guid] and type(unit)=='number' and unit>=1 and unit<=dest.quantity and
                not (dest.itemGUIDs and dest.itemGUIDs[unit]) then
                dest.itemGUIDs=dest.itemGUIDs or {};dest.itemGUIDs[unit]=guid;bound[guid]=true
            end
        end end
    end
end
-- Migration setup has strictly lower priority than all journal transactions.
-- It may register a Main with default balances but cannot carry points or raids.
function J.AddSetup(d,setup)
    if not setup then return end
    local added=false
    for id,p in pairs(setup.players or {})do if not d.players[id] then
        d.players[id]={name=p.name,rank=p.rank,ep=0,gp=M.MIN_GP};added=true
    end end
    for _,k in ipairs({'characters','classes','ranks'})do for id,v in pairs(setup[k] or {})do
        if d[k][id]==nil then d[k][id]=v;added=true end
    end end
    if not d.rules and setup.rules then d.rules=M.Copy(setup.rules);added=true end
    return added
end
-- A standalone manual delta or a complete signed boss assessment may cross a gap.
-- No loot, directory, settings, raid state or restore may ride along.
function J.ManualEvent(e)
    return type(e)=='table' and e.kind=='points' and e.manual==1 and e.scope=='main'
        and not e.character and not e.boss and not e.attendance and not e.decay and not e.undoLoot and not e.lootSession
        and (e.currency=='gp' or e.currency=='ep') and type(e.main)=='string'
end
local allowedManual={kind=true,manual=true,manualRank=true,scope=true,id=true,season=true,main=true,currency=true,
    delta=true,reason=true,raid=true,actor=true,actorMain=true,time=true,syncExplicitScope=true}
local function only(t,keys)
    for k in pairs(t) do if not keys[k] then return false end end
    return true
end
local bossFields={kind=true,id=true,season=true,actor=true,actorMain=true,time=true,syncExplicitScope=true,
    raid=true,name=true,assessments=true,epValues=true,bossNotice=true,bossAccounting=true,raidName=true}
local awardFields={kind=true,id=true,season=true,actor=true,actorMain=true,time=true,syncExplicitScope=true,
    raid=true,boss=true,scope=true,main=true,currency=true,delta=true,before=true,after=true,reason=true}
local function arraySize(t,max)
    if type(t)~='table' then return end
    local n=#t;if n>max then return end
    local count=0;for i in pairs(t) do if type(i)~='number' or i%1~=0 or i<1 or i>n then return end;count=count+1 end
    if count==n then return n end
end
-- Do not detach a points row from its assessment. Check completeness against
-- the recorded flags/rates, including zero-net awards and shared Main accounts.
function J.BossBatch(es)
    local n=arraySize(es,41);if not n or n==0 then return end
    local k=es[1]
    if type(k)~='table' or k.kind~='boss' or not only(k,bossFields) or type(k.raid)~='number' or not name(k.name)
        or (k.raidName and not name(k.raidName)) or (k.bossAccounting~=nil and k.bossAccounting~=2)
        or type(k.epValues)~='table' or (k.assessments~=nil and not arraySize(k.assessments,40)) then return end
    for _,flag in ipairs(M.BossFlags) do local v=k.epValues[flag];if type(v)~='number' or v%1~=0 or math.abs(v)>10000 then return end end
    local flags={}
    for _,r in ipairs(k.assessments or {}) do
        if type(r)~='table' or (r.main~=false and not name(r.main)) or (r.pug and r.main) then return end
        if r.main then
            local f=flags[r.main] or {};flags[r.main]=f
            for _,flag in ipairs(M.BossFlags) do if r[flag] then f[flag]=true end end
        end
    end
    local need={}
    for main,f in pairs(flags) do local d,mixed=M.BossAmounts(f,k.epValues)
        if d~=0 or (mixed and k.bossAccounting==2) then need[main]=d end
    end
    for i=2,n do local p=es[i]
        if type(p)~='table' or not only(p,awardFields) or p.kind~='points' or p.scope~='main' or p.currency~='ep'
            or p.boss~=k.id or p.raid~=k.raid or p.actor~=k.actor or p.time~=k.time or not name(p.main)
            or need[p.main]==nil or p.delta~=need[p.main] or type(p.before)~='number' or type(p.after)~='number'
            or math.abs(p.after-p.before-p.delta)>1e-7 then return end
        need[p.main]=nil
    end
    return not next(need) and k or nil
end
-- A single attendance snapshot and all its awards form one additive operation.
function J.AttendanceBatch(es)
    local n=arraySize(es,41);local e=n and es[1]
    if type(e)~='table' or e.kind~='attendance' or type(e.raid)~='number' or not A.Rules.ValidAttendanceEP(e.epPerMain) or
        not arraySize(e.attendanceChecks,40) or not arraySize(e.roster,40) or #e.roster==0 then return end
    local expected,chars,at,pending,count={},{},0,0,0
    for _,r in ipairs(e.attendanceChecks) do
        if type(r)~='table' or not name(r.character) or chars[r.character] or type(r.present)~='boolean' then return end
        chars[r.character]=true
        if r.present then
            at=at+1;local s=e.roster[at]
            if type(s)~='table' or s.character~=r.character or s.main~=r.main or s.pug~=r.pug then return end
            if r.main then
                if r.pug or not name(r.main) then return end
                if not expected[r.main] then expected[r.main]=r.character;count=count+1 end
            else pending=pending+1 end
        end
    end
    if at~=#e.roster or count~=e.awardedMains or pending~=e.pendingCharacters or n~=count+1 then return end
    for i=2,n do local r=es[i]
        if type(r)~='table' or r.kind~='points' or r.raid~=e.raid or r.attendance~=e.id or r.actor~=e.actor or r.time~=e.time
            or r.season~=e.season or r.currency~='ep' or r.delta~=e.epPerMain or not r.main or not expected[r.main] or expected[r.main]~=r.character
            or r.boss or r.lootSession or r.decay or r.undoLoot or r.manual then return end
        expected[r.main]=nil
    end
    return not next(expected) and e or nil
end
-- One command creates one set of equal awards for distinct player accounts.
function J.ProgressBatch(rows)
    local n=arraySize(rows,40);local first=n and rows[1]
    if type(first)~='table' or type(first.raid)~='number' or type(first.delta)~='number'
        or not (first.delta>0 and first.delta<=100000000) then return end
    if first.raidAward~=nil and (not A.Rules.RaidAwardByCommand[first.raidAward] or not A.Rules.ValidRaidAwardEP(first.delta)) then return end
    local mains,characters={},{}
    for _,e in ipairs(rows) do
        if type(e)~='table' or e.raidAward~=first.raidAward or e.progress~=true or e.kind~='points' or e.reason~='Progress'
            or e.currency~='ep' or e.delta~=first.delta or e.raid~=first.raid or e.actor~=first.actor
            or e.time~=first.time or not name(e.main) or not name(e.character) or mains[e.main] or characters[e.character]
            or e.manual or e.attendance or e.boss or e.decay or e.undoLoot or e.lootSession then return end
        mains[e.main]=true;characters[e.character]=true
    end
    return first
end
-- One journal operation can contain multiple events. A decay can follow
-- another event in the same commit, so checking only the first is unsafe.
function J.HasDecay(env)
    local o=env.body.op
    if not (o and o.events) then return false end
    for _,e in ipairs(o.events) do
        if e.kind=='decay' or e.decay then return true end
    end
    return false
end
function J.Standalone(env)
    local o=env.body.op;if not o or env.body.base or type(o.events)~='table' or not o.events[1] then return end
    for k in pairs(o) do if k~='events' then return end end
    if type(o.events[1])~='table' then return end
    if o.events[1].progress then return J.ProgressBatch(o.events) end
    if o.events[1].kind=='boss' then return J.BossBatch(o.events) end
    if o.events[1].kind=='attendance' then return J.AttendanceBatch(o.events) end
    for k in pairs(o.events) do if k~=1 then return end end
    local e=o.events[1];if not J.ManualEvent(e) or type(e.delta)~='number' or e.delta==0 or not (math.abs(e.delta)<=100000000)
        or (e.manualRank~=nil and (type(e.manualRank)~='string' or #e.manualRank>200)) then return end
    for k in pairs(e) do if not allowedManual[k] then return end end
    return e
end
-- Incremental stable merge sort for the private projection. A native table.sort
-- comparator cannot yield on the game client's Lua 5.1 VM.
local function orderEntries(t,step)
    if not step or #t<64 then table.sort(t,J.Compare);return t end
    local tmp,width,n={},1,#t
    while width<n do
        for a=1,n,width*2 do
            local mid=math.min(n+1,a+width);local finish=math.min(n,a+2*width-1)
            local i,j=a,mid
            for k=a,finish do
                if k%16==0 then step() end
                if i<mid and (j>finish or not J.Compare(t[j],t[i])) then tmp[k]=t[i];i=i+1
                else tmp[k]=t[j];j=j+1 end
            end
        end
        t,tmp=tmp,t;width=width*2
    end
    return t
end
J.OrderEntries=orderEntries
-- Never remove a transaction from the author's stream. A normal reversal
-- also works on older peers. Here the replaced receipt and its reversal
-- disappear together, including on a replay from a completely empty client.
function J.RetireLoot(d,id,s,step)
    local old=(d.lootSessions or {})[id]
    if not old or old.guid~=s.guid or old.raid~=s.raid or old.owner~=s.owner then return end
    if old.eventID then
        if s.status~='undone' or not s.undoEvent or old.eventID~=s.eventID then return end
        local keep,gp,reversed={},nil,false
        for _,e in ipairs(d.ledger) do
            if step then step() end
            if e.lootSession==id then
                gp=e.before
            elseif e.undoLoot==id then
                assert(e.id==s.undoEvent and e.main==old.main and e.currency=='gp' and
                    (e.delta==-old.gp or e.after==M.MIN_GP and e.before-old.gp<=M.MIN_GP),'Invalid replacement receipt.')
                reversed=true
            else
                if gp and e.main==old.main and e.currency=='gp' then
                    local delta=e.requestedDelta or e.delta
                    local nextGP=math.max(M.MIN_GP,math.min(100000000,e.decay and gp*.8 or gp+delta))
                    e=M.Copy(e);e.before=gp;e.after=nextGP
                    if e.kind~='loot' then
                        if e.manual and nextGP~=gp+delta then e.requestedDelta=delta end
                        e.delta=nextGP-gp
                    end
                    gp=nextGP
                end
                keep[#keep+1]=e
            end
        end
        assert(gp and reversed,'Missing replacement receipt.')
        d.players[old.main].gp=gp;d.ledger=keep
    end
    d.lootSessions[id]=nil
    return true
end
function J.Project(entries,start,step)
    for _,env in pairs(entries)do if step then step() end; assert(env.body.season==A.season,'Entry belongs to a different history.') end
    if start then assert(start.season==A.season,'Wrong history baseline.') end
    local root=chooseBase(entries);local d=start and M.Copy(start,step) or (root and M.Copy(root.body.base,step)) or M.New()
    local order={};for _,env in pairs(entries)do if step then step() end; if env.body.op then order[#order+1]=env end end;order=orderEntries(order,step)
    for _,env in ipairs(order)do if step then step() end; J.AddSetup(d,env.body.op.setup) end
    local ids,skip,guids
    d.activeRaid=nil -- pre-0.9.7 backup hint is not guild state
    local function index()
        ids,skip,guids={},{},{}
        for _,e in ipairs(d.ledger)do if step then step() end;ids[e.id]=true end
        for id,s in pairs(d.lootSessions or {})do if step then step() end;if s.eventID and s.status~='undone' then guids[s.guid]=id end end
    end
    index()
    for _,env in ipairs(order) do if step then step() end;
        local o=env.body.op
        if o.restore then d=M.Copy(o.restore,step);index()end
        if o.profile then A.Profiles.Apply(d,o.profile,env.body.by) end
        for k,r in pairs(o.players or {})do
            local p=d.players[k] or {ep=0,gp=50};d.players[k]=p;p.rank=r.rank;p.name=r.name
        end
        for _,k in ipairs({'characters','classes','ranks'})do for id,v in pairs(o[k] or {})do d[k][id]=v end end
        if o.rules then d.rules=M.Copy(o.rules)end
        if o.loot then
            d.lootSessions=d.lootSessions or {}
            for id,s in pairs(o.loot)do
                local prev=d.lootSessions[id];assert(not prev or prev.guid==s.guid,'Loot ID collision.')
                if M.LootDestinations[s.status] and C.FullNameKey(s.owner)~=env.body.by then
                    -- Only the session owner's recorded decision can resolve an unclaimed item.
                elseif prev and M.LootDestinations[prev.status] then
                    -- A completed non-player disposition is final, even on delayed replay.
                    assert(not s.eventID,'Cannot charge GP for an already resolved item.')
                elseif prev and ((s.handoff or 0)<(prev.handoff or 0) or
                    (s.owner~=prev.owner and not (s.handoff==(prev.handoff or 0)+1 and s.previousOwner==prev.owner and s.originalOwner==(prev.originalOwner or prev.owner) and not prev.eventID and s.raid==prev.raid))) then
                    -- A late snapshot from the former ML cannot take ownership back.
                elseif prev and C.FullNameKey(s.owner)~=env.body.by then
                    -- Another officer's stale replica is not a transition of this ML's session.
                elseif prev and prev.eventID and not s.eventID then
                    -- A pending snapshot cannot remove an already committed charge.
                elseif s.eventID and guids[s.guid] and guids[s.guid]~=id then skip[s.eventID]=true
                else
                    if s.eventID then guids[s.guid]=s.status~='undone' and id or nil end
                    d.lootSessions[id]=M.Copy(s,step);d.nextLootID=math.max(d.nextLootID or 1,id+1)
                end
            end
        end
        for id,patch in pairs(o.bidChanges or {}) do
            local s=d.lootSessions and d.lootSessions[id]
            -- A restore/award ordered ahead of a stale bid wins; never reopen it.
            if s and s.guid==patch.guid and s.raid==patch.raid and s.status=='bidding' and C.FullNameKey(s.owner)==env.body.by then
                d.lootSessions[id]=J.PatchBid(s,patch,env.body.by)
            end
        end
        local progress=o.events and o.events[1] and o.events[1].progress
        if progress then assert(J.ProgressBatch(o.events),'Invalid progress awards.') end
        for _,src in ipairs(o.events or {})do if step then step() end;
            assert((not src.progress and src.raidAward==nil) or progress,'Unexpected progress award.')
            local e=M.Copy(src,step);local k=e.kind
            assert(not ids[e.id],'Duplicate event ID from distinct transactions.');ids[e.id]=true
            local r=e.raid and d.raids[e.raid]
            if k=='boss' or k=='attendance' then
                local needs=not r
                local people=e.assessments or e.attendanceChecks or {}
                for _,row in ipairs(people) do if row.main and not d.players[row.main] then needs=true;break end end
                if needs and J.Standalone(env) then
                    if not r then
                        r={name=e.raidName or 'Raid',start=e.time,pendingStart=true,bosses={},checkpoints={}}
                        d.raids[e.raid]=r
                    end
                    for _,row in ipairs(people) do if row.main and not d.players[row.main] then
                        d.players[row.main]={name=row.main,rank='Member',ep=0,gp=M.MIN_GP}
                    end end
                end
            end
            if progress and not d.players[e.main] then
                d.players[e.main]={name=e.main,rank='Member',ep=0,gp=M.MIN_GP}
            end
            if J.ManualEvent(e) then
                -- Signed originals retain the raid ID. An older arrival triggers ordered
                -- replay and restores the folder; never invent a raid or a balance.
                if e.raid and not r then e.manualRaid=e.raid;e.raid=nil end
                if not d.players[e.main] then d.players[e.main]={name=e.main,rank=e.manualRank or 'Member',ep=0,gp=M.MIN_GP} end
            end
            if e.raid then assert(r,'Waiting for raid start.')end
            d.nextID=math.max(d.nextID,e.id+1)
            if (k=='raidEnd' and r.finish) or (k=='attendance' and r.attendance) or (k=='boss' and r.bosses[e.name]) or skip[e.attendance] or skip[e.boss] then skip[e.id]=true end
            if not skip[e.id] then
                if k=='raidStart' then
                    d.raids[e.id]={name=e.name,owner=e.actor,start=e.time,startedGrouped=e.startedGrouped,lootRecorder=e.lootRecorder,bosses={},checkpoints={}};d.lastRaid=e.id
                elseif k=='raidEnd' then r.finish=e.time;d.lastRaid=e.raid
                elseif k=='checkpoint' or k=='attendance' then
                    if k=='checkpoint' then r.checkpoints[#r.checkpoints+1]=e.id else r.attendance=e end
                    r.latestSnapshot=e.roster;r.snapshotTime=e.time
                elseif k=='boss' then r.bosses[e.name]=e.id
                elseif k=='points' or k=='loot' then
                    local p=assert(d.players[e.main],'Waiting for Main account.');local c=e.currency;local low=c=='gp' and 50 or 0
                    local before=p[c];local requested=e.delta
                    local after=math.max(low,math.min(100000000,e.decay and before*.8 or before+requested))
                    if e.decay or e.before~=nil or after~=before+requested then
                        e.before=before;e.after=after
                        -- After a decay GP can be fractional. Round-off in (after-before)
                        -- must not invalidate an integer item price during guild replay.
                        if k~='loot' or after~=before+requested then e.delta=after-before end
                        if J.ManualEvent(e) and after~=before+requested then e.requestedDelta=requested end
                    end
                    p[c]=after
                end
                d.ledger[#d.ledger+1]=e
            end
        end
        for id,s in pairs(o.loot or {}) do
            if s.replaced and C.FullNameKey(s.owner)==env.body.by and J.RetireLoot(d,id,s,step) and guids[s.guid]==id then guids[s.guid]=nil end
        end
        for id,v in pairs(o.drops or {})do applyDrops(d,id,v,env.body.by) end
    end
    -- IDs, unlike display order, never change when an older transaction arrives.
    if root or (not start) then M.RepairRaidEnds(d,step) end
    -- The active group is local state, never selected by history order.
    d.activeRaid=nil
    if d.retired then A.Profiles.Prune(d,step) end
    d.journalOrder=1;if step then step("validation") end;J.Validate(d,true,step);return d
end
function J.Apply(d,s)
    for id,r in pairs(s.raids)do local old=d.raids[id];if old then
        if not r.finish then r.members=old.members;r.participants=old.participants;r.breakUntil=old.breakUntil end
    end end
    for _,k in ipairs(fields)do d[k]=s[k]end;d.journalOrder=1
    if A.Group and A.db and d==A.Data() then A.Group.RefreshBinding(d) end
end
