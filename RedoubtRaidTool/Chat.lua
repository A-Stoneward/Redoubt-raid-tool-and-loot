local _,A=...
local C=A.Compat
local H={since=C.Now()};A.Chat=H
local DECAY='Decay. -20% EP a GP.'
local seen=setmetatable({},{__mode='k'})
local function once(db,id,msg)
    local t=seen[db] or {};seen[db]=t
    if t[id] then return end
    -- Group and journal delivery can be minutes apart. Keep the receipt until logout.
    t[id]=true;A.Print(msg)
end
local function author(d,e)return A.Model.DisplayMain(d,e.actorMain or A.Model.AuthorMain(d,e.actor)) or C.CharacterLabel(e.actor) end
local function dropKey(id,v)return 'drop:'..string.format('%.0f',id)..':'..v.sourceGUID..':'..v.item end
function H.Drop(d,id,v)
    if not v.mlCapture or not v.sourceGUID or not A.Drops.Eligible(v.quality) then return end
    local k=dropKey(id,v);if seen[d] and seen[d][k] then return end
    local name,link=C.ItemDetails(v.item)
    once(d,k,v.source..' dropped '..(link and link:find('|Hitem:',1,true) and link or name)..(v.quantity>1 and (' x'..v.quantity) or '')..'.')
end
function H.RaidNotice(d,id,kind,by,raid)
    if kind=='raidEnd' and not raid then
        once(d,id,by..' ended a raid.');return
    end
    local t=seen[d] or {};seen[d]=t
    if t[id] then return end;t[id]=true
    once(d,kind..':'..string.format('%.0f',raid or id),by..(kind=='raidStart' and ' started a raid.' or ' ended a raid.'))
end
-- One announcement for the whole transaction, after applying the points.
function H.Progress(d,rows)
    local first=rows[1]
    once(d,first.id,('%s: +%s EP for %d %s.'):format(A.Rules.EventReason(first),first.delta,#rows,#rows==1 and 'player' or 'players'))
end
function H.Applied(d,transactions,first)
    local wanted,dropRaids={},{}
    for _,env in ipairs(transactions) do
        for _,e in ipairs(env.body.op and env.body.op.events or {}) do
            if (e.chatVersion==1 or e.bossNotice==1 or e.kind=='loot' or e.kind=='attendance' or (e.progress and e==env.body.op.events[1]) or A.Journal.ManualEvent(e)) and e.time>=H.since and C.RosterNameKey(e.actor)~=C.RosterNameKey(C.Actor()) then
                wanted[e.id]=env
            end
        end
        if env.body.op and env.body.op.drops then
            for id,snap in pairs(env.body.op.drops) do
                local touched=dropRaids[id] or {};dropRaids[id]=touched
                for _,v in ipairs(snap.rows or {}) do if v.mlCapture and v.sourceGUID and v.time>=H.since then
                    local k=dropKey(id,v);if not touched[k] or A.Journal.Compare(env,touched[k]) then touched[k]=env end
                end end
            end
        end
    end
    if not next(wanted) and not next(dropRaids) then return end
    -- Walk accepted events in actual ledger order, not transport order or
    -- grouped by notice type. Ignored duplicates are absent from this ledger.
    local ordered,awards,position,dropPosition={},{},{},{}
    for i=first or 1,(next(wanted) and #d.ledger or 0) do local e=d.ledger[i]
        if wanted[e.id] then
            ordered[#ordered+1]=e;position[e.id]=i
            if e.kind=='raidEnd' or e.kind=='loot' then
                local env=wanted[e.id];dropPosition[env]=dropPosition[env] or i-.5
            end
        end
        if e.boss and wanted[e.boss] then
            local t=awards[e.boss] or {};awards[e.boss]=t;t[e.main]=e
        end
    end
    for id,touched in pairs(dropRaids) do
        local r=d.raids[id]
        for i,v in ipairs(r and r.drops or {}) do
            if v.mlCapture and v.sourceGUID and v.time>=H.since then
                local k=dropKey(id,v)
                if touched[k] and not (seen[d] and seen[d][k]) then
                    local event={kind='dropNotice',id=k,time=v.time,raid=id,row=v}
                    ordered[#ordered+1]=event;wanted[k]=touched[k];position[k]=dropPosition[touched[k]] or math.huge
                end
            end
        end
    end
    table.sort(ordered,function(a,b)
        if a.time~=b.time then return a.time<b.time end
        if wanted[a.id]~=wanted[b.id] then return A.Journal.Compare(wanted[a.id],wanted[b.id]) end
        if position[a.id]==position[b.id] then return a.id<b.id end
        return position[a.id]<position[b.id]
    end)
    for _,e in ipairs(ordered) do
        if e.kind=='raidStart' or e.kind=='raidEnd' then H.RaidNotice(d,e.id,e.kind,author(d,e),e.raid or e.id)
        elseif e.kind=='attendance' then once(d,e.id,'On-time Attendance confirmed.')
        elseif e.kind=='boss' and A.BossChat then A.BossChat.Announce(d,e,awards[e.id] or {},position[e.id])
        elseif e.progress then H.Progress(d,wanted[e.id].body.op.events)
        elseif A.Journal.ManualEvent(e) then H.Manual(d,e)
        elseif e.kind=='loot' then H.LootNotice(d,e)
        elseif e.kind=='dropNotice' then H.Drop(d,e.raid,e.row)
        elseif e.kind=='decay' then once(d,e.id,DECAY) end
    end
end
function H.PointLine(d,e)
    return ('%s / %s / %s %s%.2f / %s'):format(author(d,e),A.Model.DisplayMain(d,e.main),e.currency:upper(),
        (e.undoLoot or e.delta<0) and '-' or '+',math.abs(e.delta),A.Rules.EventReason(e))
end
function H.Manual(d,e)
    local line=H.PointLine(d,e)
    if e.requestedDelta and e.requestedDelta~=e.delta then
        line=line..(' (requested %+.2f %s)'):format(e.requestedDelta,e.currency:upper())
    end
    once(d,e.id,line)
end
function H.LootNotice(d,e) once(d,e.id,H.PointLine(d,e)) end
local function breakStore()
    local db=A.Group.LocalStore()
    db.localBreaks=db.localBreaks or {}
    return db.localBreaks,(db.profile or '')..':'..(C.FullNameKey(C.Actor()) or '')
end
function H.Break(d,id,raid,at,minutes,grouped,leader)
    local store,key=breakStore();local old=store[key]
    if old and old.raid==raid and (old.at>at or (old.at==at and old.id>=id)) then return end
    local ends=at+minutes*60
    if ends<=C.Now() then return end
    store[key]={id=id,raid=raid,at=at,ends=ends,grouped=grouped,leader=leader}
    once(d,id,('Break Starting: %d %s.'):format(minutes,minutes==1 and 'minute' or 'minutes'))
end
function H.EndBreak(raid)
    local store,key=breakStore()
    if store[key] and store[key].raid==raid then store[key]=nil end
end
function H.Tick()
    if not A.db then return end
    local store,key=breakStore();local b=store[key];if not b then return end
    if C.Now()<b.ends then return end
    store[key]=nil
    if b.ends<H.since then return end
    local d=A.Data();local r=d.raids[b.raid]
    if r and r.finish then return end
    if b.grouped then
        local scope=A.Group.CurrentScope()
        if not A.Group.HasParty() then return end
        if scope then
            if scope:match('^(%d+);')~=string.format('%.0f',b.raid) then return end
        else
            -- A guest has no guild ledger. A delayed or missing heartbeat from the
            -- leader does not cancel a break for a guest who stayed in that run.
            local peer=A.Group.remoteRaid
            if not peer or peer.id~=b.raid or not A.Group.Member(b.leader) or A.Group.closedRaids[peer.scope] then return end
        end
    elseif d.activeRaid~=b.raid then return end
    A.Print('Break Over.')
end
function H.Author(d,e)
    if e.kind~='raidStart' and e.kind~='raidEnd' and e.kind~='decay' and e.kind~='break' then return end
    if not A.db or d~=A.Data() or C.FullNameKey(e.actor)~=C.FullNameKey(C.Actor()) then return end
    if e.kind=='raidStart' then once(d,'raidStart:'..string.format('%.0f',e.id),'Raid Started.')
    elseif e.kind=='raidEnd' then H.EndBreak(e.raid);once(d,'raidEnd:'..string.format('%.0f',e.raid),'Raid Ended.')
    elseif e.kind=='decay' then once(d,e.id,DECAY)
    elseif e.kind=='break' then H.Break(d,e.id,e.raid,e.time,e.delta,A.Group.HasParty(),e.actor) end
end
function H.Award(d,e)
    local line=H.PointLine(d,e)
    once(d,e.id,line)
    if A.Group then A.Group.SayNotice(line,e.kind=='loot' and e.id or nil) end
end
