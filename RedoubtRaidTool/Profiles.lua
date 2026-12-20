local _,A=...
local P={};A.Profiles=P
local M,C=A.Model,A.Compat

-- Decisions are separate from point events. A Main ID is case sensitive;
-- a historical character link is not proof of current guild membership.
local function identity(v)
    return type(v)=='string' and #v>0 and #v<=200 and not v:find('[%c|]')
end
function P.Validate(v,by)
    assert(type(v)=='table' and identity(v.key) and identity(v.actor)
        and (not by or C.FullNameKey(v.actor)==by)
        and (v.action=='archive' or v.action=='remove' or v.action=='restore')
        and type(v.time)=='number' and v.time>0 and v.time%1==0,'Invalid profile decision.')
    for k in pairs(v) do assert(k=='key' or k=='actor' or k=='action' or k=='time','Unexpected profile data.') end
end
function P.Apply(d,v,by)
    P.Validate(v,by)
    if v.action=='restore' then
        if d.retired then
            local old=d.retired[v.key]
            if old and old.action=='remove' then
                -- An explicitly re-opened empty ID has no saved profile attributes.
                local p=d.players[v.key]
                if not p or (p.ep==0 and p.gp==M.MIN_GP) then
                    d.players[v.key]={name=v.key,rank='Member',ep=0,gp=M.MIN_GP}
                end
            end
            d.retired[v.key]=nil
            if not next(d.retired) then d.retired=nil end
        end
    else
        d.retired=d.retired or {};d.retired[v.key]=M.Copy(v)
    end
end

local function includes(rows,key,chars)
    for _,row in ipairs(rows or {}) do
        if row.main==key or chars[row.character] then return true end
    end
end
local function loot(s,key,chars)
    if s.main==key or chars[s.winner] or (s.choice and (s.choice.main==key or chars[s.choice.character])) then return true end
    for name in pairs(s.bids or {}) do if chars[name] then return true end end
    for name in pairs(s.waitingBids or {}) do if chars[name] then return true end end
    for _,rows in ipairs({s.finalBids or {},s.bidSnapshot or {}}) do
        for _,row in ipairs(rows) do if row[2]==key or chars[row[1]] then return true end end
    end
end
local function inspect(d,key,step)
    local p=d.players[key];local chars,names={},{}
    local info={key=key,name=p.name,ep=p.ep,gp=p.gp,characters=names,records=0,last=0,
        retired=d.retired and d.retired[key]}
    for name,id in pairs(d.characters) do if id==key then chars[name]=true;names[#names+1]=name end end
    table.sort(names)
    for _,e in ipairs(d.ledger) do
        if step then step() end
        if e.main==key or e.actorMain==key or chars[e.character] or chars[e.actor]
            or includes(e.roster,key,chars) or includes(e.assessments,key,chars) or includes(e.attendanceChecks,key,chars) then
            info.records=info.records+1;info.last=math.max(info.last,e.time or 0)
            if e.raid and d.raids[e.raid] and not d.raids[e.raid].finish then info.active=true end
        end
    end
    for _,r in pairs(d.raids) do
        if not r.finish then
            if includes(r.latestSnapshot,key,chars) or chars[r.owner] then info.active=true end
            for _,name in ipairs(r.members or {}) do if chars[name] then info.active=true end end
            for name,m in pairs(r.participants or {}) do if m.player==key or chars[name] then info.active=true end end
        end
    end
    for _,s in pairs(d.lootSessions or {}) do
        if step then step() end
        if loot(s,key,chars) then
            info.loot=true;info.last=math.max(info.last,s.startedAt or 0,s.deliveredAt or 0)
            if s.eventID then
                if s.status=='awarded' and not s.deliveredAt and (s.main==key or chars[s.winner]) then info.pending=true end
            elseif s.status~='cancelled' and s.status~='undone' and not M.LootDestinations[s.status] then
                info.pending=true
            end
        end
    end
    info.empty=#names==0 and info.records==0 and not info.loot and not info.active and p.ep==0 and p.gp==M.MIN_GP
    return info
end

-- Prune only after the entire replay. Late points or links keep the original
-- account and its history, but never make it active without a restore.
function P.Empty(d,key,step) return inspect(d,key,step).empty end
function P.Prune(d,step)
    for key,v in pairs(d.retired or {}) do
        if v.action=='remove' and d.players[key] and inspect(d,key,step).empty then d.players[key]=nil end
    end
end

local function checkRoster(d,key,restoring)
    local rows,complete,observed=C.GuildMembers(true)
    local directory=M.Directory(d)
    assert(complete and observed and directory and not A.MainDirectory.rx and A.Sync.notesScanned,
        'Wait for the complete guild roster and Officer Notes.')
    local p=d.players[key];local seen={};local returning
    for _,member in ipairs(rows) do
        local id=C.RosterNameKey(member.name)
        local current=observed[id];local entry=directory[id]
        assert(not seen[id] and current and entry and entry.value.main==current.main and
            (not current.guid or not entry.value.guid or current.guid==entry.value.guid)
            and (M.MemberMain(d,member,directory) or false)==current.main,
            'Officer Notes are incomplete or have changed. Refresh the guild roster.')
        seen[id]=true
        local note=current.main
        if restoring and note and note:lower()==key:lower() then returning=true end
        if not restoring and note then
            local match=note==key or (not d.players[note] and
                (note:lower()==key:lower() or note:lower()==p.name:lower()))
            assert(not match,'This profile is linked to a guild member.')
        end
    end
    assert(p or returning,'Removed profile has no returning guild member.')
end
function P.Preview(key)
    local d=A.Data()
    A.Access.Require(d)
    local retired=d.retired and d.retired[key]
    assert(identity(key) and (d.players[key] or retired and retired.action=='remove'),'Select an existing profile.')
    local info=d.players[key] and inspect(d,key) or
        {key=key,name=key,characters={},ep=0,gp=M.MIN_GP,records=0,last=0,retired=retired}
    checkRoster(d,key,info.retired)
    if info.retired then info.action='restore'
    else
        assert(not info.active,'This profile is part of an active raid.')
        assert(not info.pending,'Resolve outstanding loot before removing this profile.')
        info.action=info.empty and 'remove' or 'archive'
    end
    info.guild=A.Sync.scope
    return info
end
