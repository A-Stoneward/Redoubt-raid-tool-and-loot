local _,A=...
local J,M=A.Journal,A.Model
-- Use the same validation, arithmetic and loot rules as full replay on a
-- small, private projection. Mutate the live database only after it validates.
-- Build indexes once; append newly authored records lazily, never rescan on emit.
function J.Incremental(S,env,step)
    local o=env.body.op;local base,d=S.canonical,S.d
    if not o or o.restore or o.setup or d.pendingSetup or env.body.base then return end
    -- A replacement can affect later decays and floor-clamped GP entries.
    for _,s in pairs(o.loot or {}) do if s.replaced then return end end
    if not S.eventIndex then
        local ix,guids={},{}
        for id,s in pairs(base.lootSessions or {}) do step();if s.eventID and s.status~='undone' then guids[s.guid]=id end end
        S.eventIndex,S.guidIndex,S.indexed=ix,guids,0
    end
    for i=S.indexed+1,#base.ledger do step();local e=base.ledger[i];S.eventIndex[e.id]=e;S.indexed=i end
    local ix,gi=S.eventIndex,S.guidIndex
    local pre=M.New();pre.nextID=base.nextID;pre.journalOrder=1;pre.nextLootID=base.nextLootID
    local included,parents,raids,sessions={},{},{},{}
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
    for k in pairs(o.players or {}) do player(k) end
    for _,k in pairs(o.characters or {}) do player(k) end
    local decision=o.profile
    local retained
    if decision then
        local key=decision.key;player(key)
        if base.retired and base.retired[key] then pre.retired={[key]=base.retired[key]} end
        if decision.action=='remove' and base.players[key] and not A.Profiles.Empty(base,key,step) then retained=base.players[key] end
    end
    for _,e in ipairs(o.events or {}) do
        step()
        if ix[e.id] or (e.boss and not parents[e.boss]) or (e.attendance and not parents[e.attendance])
            or (e.decay and not parents[e.decay]) then return end
        if e.kind=='raidStart' then
            if base.raids[e.id] then return end
            raids[e.id]=true
        elseif not raid(e.raid) then return end
        local r=e.raid and base.raids[e.raid]
        if r and (e.kind=='boss' and r.bosses[e.name] or e.kind=='attendance' and r.attendance or e.kind=='raidEnd' and r.finish) then return end
        parents[e.id]=true
        for _,field in ipairs({'roster','assessments','attendanceChecks'}) do
            for _,row in ipairs(e[field] or {}) do player(row.main) end
        end
        player(e.main)
    end
    for id in pairs(o.bidChanges or {}) do sessions[id]=true end
    for id in pairs(o.loot or {}) do sessions[id]=true end
    for id in pairs(sessions) do
        local s=(o.loot or {})[id] or o.bidChanges[id]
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
        if not pre.raids[id] then return end
        pre.raids[id].drops=base.raids[id].drops
    end
    local start=#pre.ledger
    step('project delta')
    local post=J.Project({env},pre,step)
    if retained then post.players[decision.key]=retained end
    step('copy delta')
    local view=M.Copy(post,step)
    local meta=J.Meta(view,step)
    local function publish(db,from)
        db.journalOrder=1;db.nextID=from.nextID
        for k,p in pairs(from.players) do db.players[k]=p end
        for _,k in ipairs({'characters','classes','ranks'}) do
            for id,v in pairs(o[k] or {}) do db[k][id]=v end
        end
        if o.rules then db.rules=from.rules end
        if decision then
            local k=decision.key
            db.players[k]=from.players[k]
            db.retired=db.retired or {};db.retired[k]=from.retired and from.retired[k]
            if not next(db.retired) then db.retired=nil end
        end
        for id in pairs(raids) do
            local r,v=db.raids[id],from.raids[id]
            if not r then db.raids[id]=v
            else
                for k,e in pairs(v.bosses) do r.bosses[k]=e end
                for _,key in ipairs(v.checkpoints) do r.checkpoints[#r.checkpoints+1]=key end
                if v.latestSnapshot then r.latestSnapshot=v.latestSnapshot;r.snapshotTime=v.snapshotTime end
                if v.finish then r.finish=v.finish;r.members=nil;r.participants=nil;r.breakUntil=nil end
                if o.drops and o.drops[id] then
                    r.drops=v.drops;r.dropRevision=v.dropRevision;r.dropMaster=v.dropMaster;r.dropWitness=v.dropWitness
                end
            end
        end
        if from.lastRaid then db.lastRaid=from.lastRaid end
        for id,s in pairs(from.lootSessions or {}) do
            db.lootSessions=db.lootSessions or {};db.lootSessions[id]=s;db.nextLootID=from.nextLootID
        end
        for i=start+1,#from.ledger do
            local e=from.ledger[i];db.ledger[#db.ledger+1]=e
            if e.kind=='attendance' then db.raids[e.raid].attendance=e end
            if db==base then ix[e.id]=e end
        end
    end
    -- No yield or callbacks until both views and the indexes agree.
    return function()
        publish(base,post);publish(d,view)
        S.count=#d.ledger;S.indexed=#base.ledger
        for _,k in ipairs({'players','characters','classes','ranks','loot','drops','rowRefs'}) do
            for id,v in pairs(meta[k]) do S.meta[k][id]=v end
        end
        if decision then S.meta.players[decision.key]=meta.players[decision.key] end
        if o.rules then S.meta.rules=meta.rules end
        for id,s in pairs(post.lootSessions or {}) do
            if s.eventID then gi[s.guid]=s.status~='undone' and id or nil end
        end
    end,view
end
