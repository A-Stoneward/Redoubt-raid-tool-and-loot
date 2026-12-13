local _,A=...
local J,M=A.Journal,A.Model
-- Use the same validation, arithmetic and loot rules as full replay on a
-- small, private projection. Mutate the live database only after it validates.
-- Out-of-order, duplicate semantic actions, restores and decays use full replay.
function J.Incremental(S,env)
    local o=env.body.op;local base,d=S.canonical,S.d
    if not o or d.pendingSetup or not S.lastEntry or not J.Compare(S.lastEntry,env) then return end
    for k in pairs(o) do if k~='events' and k~='loot' and k~='drops' then return end end
    if not S.eventIndex then
        local ix,guids={},{};for _,e in ipairs(base.ledger) do ix[e.id]=e end
        for id,s in pairs(base.lootSessions or {}) do if s.eventID and s.status~='undone' then guids[s.guid]=id end end
        S.eventIndex,S.guidIndex=ix,guids
    end
    local ix,gi=S.eventIndex,S.guidIndex
    local pre=M.New();pre.nextID=base.nextID;pre.journalOrder=1;pre.nextLootID=base.nextLootID
    local included,parents,raids,accounts={},{},{},{}
    local function old(id)
        if id and not included[id] then local e=ix[id];if not e then return false end
            included[id]=true;pre.ledger[#pre.ledger+1]=e
        end;return true
    end
    local function player(k)
        if k and not pre.players[k] then pre.players[k]=base.players[k] end
    end
    local function raid(id)
        if not id then return true end
        if not raids[id] then local r=base.raids[id];if not r or not old(id) then return false end
            raids[id]=true;pre.raids[id]={name=r.name,owner=r.owner,start=r.start,bosses={},checkpoints={},dropMaster=r.dropMaster,dropWitness=r.dropWitness,dropRevision=r.dropRevision}
        end;return true
    end
    for _,e in ipairs(o.events or {}) do
        if e.decay or ix[e.id] or (e.boss and not parents[e.boss]) or (e.attendance and not parents[e.attendance]) or not raid(e.raid) then return end
        if e.kind=='boss' or e.kind=='attendance' then
            local r=base.raids[e.raid];if not r or r.finish or (e.kind=='boss' and r.bosses[e.name]) or (e.kind=='attendance' and r.attendance) then return end
            parents[e.id]=true
            for _,field in ipairs({'roster','assessments','attendanceChecks'}) do for _,row in ipairs(e[field] or {}) do
                if row.main and not base.players[row.main] then return end
                player(row.main)
            end end
        elseif e.kind~='points' and e.kind~='loot' then return end
        if (J.ManualEvent(e) or e.progress) and not base.players[e.main] then return end
        player(e.main);if e.main then accounts[e.main]=true end
    end
    for id,s in pairs(o.loot or {}) do
        if not raid(s.raid) or (gi[s.guid] and gi[s.guid]~=id) then return end
        local previous=(base.lootSessions or {})[id]
        if previous then
            if previous.guid~=s.guid or not old(previous.eventID) or not old(previous.undoEvent) then return end
            pre.lootSessions=pre.lootSessions or {};pre.lootSessions[id]=previous
        end
        local function char(k)if k then local m=base.characters[k];pre.characters[k]=m;player(m) end end
        for _,v in ipairs({previous or {},s}) do
            player(v.main);char(v.winner);if v.choice then player(v.choice.main);char(v.choice.character) end
            for k in pairs(v.bids or {}) do char(k) end
        end
    end
    for id,v in pairs(o.drops or {}) do
        if not raid(id) then return end
        if v.master and A.Compat.FullNameKey(v.master)~=env.body.by and not v.witness then return end
        pre.raids[id].drops=base.raids[id].drops
    end
    local start=#pre.ledger;local ok,post=pcall(J.Project,{env},pre)
    -- A historical reference not represented in this small projection takes
    -- the normal complete validation path; no partial mutation has occurred.
    if not ok then return end
    local function publish(db,live)
        db.journalOrder=1;db.nextID=post.nextID
        for k in pairs(accounts) do local p=db.players[k]
            if p then p.ep=post.players[k].ep;p.gp=post.players[k].gp end
        end
        for id in pairs(raids) do
            local r,from=db.raids[id],post.raids[id]
            for k,e in pairs(from.bosses) do r.bosses[k]=e end
            if from.attendance then
                r.attendance=M.Copy(from.attendance);r.latestSnapshot=M.Copy(from.latestSnapshot);r.snapshotTime=from.snapshotTime
            end
            if o.drops and o.drops[id] then r.drops=M.Copy(from.drops);r.dropRevision=from.dropRevision;r.dropMaster=from.dropMaster;r.dropWitness=from.dropWitness end
        end
        for id in pairs(o.loot or {}) do db.lootSessions=db.lootSessions or {};db.lootSessions[id]=M.Copy(post.lootSessions[id]);db.nextLootID=post.nextLootID end
        for i=start+1,#post.ledger do local e=live and M.Copy(post.ledger[i]) or post.ledger[i];db.ledger[#db.ledger+1]=e
            if not live then ix[e.id]=e end
        end
    end
    publish(base,false);publish(d,true);S.count=#d.ledger
    for id in pairs(o.loot or {}) do local s=base.lootSessions[id];S.meta.loot[id]=s
        if s and s.eventID then gi[s.guid]=s.status~='undone' and id or nil end
    end
    for id in pairs(o.drops or {}) do local r=d.raids[id];S.meta.rowRefs[id]=r.drops
        S.meta.drops[id]={rows=M.Copy(r.drops),rev=r.dropRevision or 0,master=r.dropMaster,witness=r.dropWitness}
    end
    return true
end
