local _,A=...
local P={};A.Access=P
function P.CanEdit(database)

    if IsInGuild and not IsInGuild() then return false,'Not in a guild' end
    -- Never authorize from imported/cached rank data or the account's Main rank.
    local rank
    if GetGuildInfo then
        local ok,guild,r=pcall(GetGuildInfo,'player')
        if ok and A.Compat.Text(guild) then rank=A.Compat.Text(r) end
    end
    if not rank then
        local rows=A.Compat.GuildMembers()
        local row=A.Compat.MatchMember(A.Compat.Actor(),rows,A.Compat.UnitGUID('player'))
        rank=row and row.rank
    end
    return A.Compat.WriterRank(rank),rank or 'Guild rank unavailable'
end
-- Raid control follows the current group leader; guild rank and master loot
-- are separate permissions. A solo run is controlled by its own creator.
function P.CanLeadRaid(d)

    if (IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()) then
        local leader=UnitIsGroupLeader and UnitIsGroupLeader('player')
        if (issecretvalue and issecretvalue(leader)) or not leader then return false end
        local id=d.activeRaid
        if not id then return true end
        local raid=d.raids[id];if not raid then return false end
        local owner=raid.owner or (A.Drops and A.Drops.Owner(d,id))
        local actor=A.Compat.FullNameKey(A.Compat.Identity('player'))
        if owner and actor==A.Compat.FullNameKey(owner) then return true end
        -- The guild journal can contain a raid run by a different group.
        -- Leadership can also pass to a raider after the organizer leaves.
        local group=A.Compat.Roster()
        if owner and A.Compat.MatchMember(owner,group) then return true end
        for _,member in ipairs(raid.latestSnapshot or {}) do
            if A.Compat.MatchMember(member.character,group) then return true end
        end
        return false
    end
    local id=d.activeRaid
    if not id then return true end
    local actor=A.Compat.FullNameKey(A.Compat.Identity('player'))
    local r=d.raids[id];local owner=r and (r.owner or (A.Drops and A.Drops.Owner(d,id)))
    return actor~=nil and actor==A.Compat.FullNameKey(owner)
end
function P.CanControlRaid(d)
    return P.CanLeadRaid(d) and P.CanEdit(d)
end
function P.RaidInProgress(d)
    if A.Group then return A.Group.CurrentScope() end
    return d.activeRaid
end
local function liveProfile(database)
    for _,profile in pairs(A.db and A.db.profiles or {}) do if profile==database then return true end end
end
function P.Require(database)
    -- Detached models are used for validation; every live database
    -- entry point still checks the actual logged-in character immediately.
    if liveProfile(database) then
        assert(not A.LocalHistory.Recovery(database),A.LocalHistory.readOnly)
        local ok,rank=P.CanEdit(database)
        assert(ok,'EP/GP changes require Guild Master, Officer or Officer Alt ('..rank..').')
        if A.Sync then assert(A.Sync.registered and A.Sync.Bind() and A.Sync.d==database and not A.Sync.store.damaged and not A.Sync.store.needsProjection,'Guild journal unavailable; no change was recorded.') end
    end
end

function P.RequireRaidControl(d)
    if liveProfile(d) then
        assert(P.CanLeadRaid(d),'Only the raid leader can manage the raid or record a boss kill.')
        assert(d.activeRaid or not P.RaidInProgress(d),'A raid is already in progress. Waiting for raid data.')
        P.Require(d)
    end
end
