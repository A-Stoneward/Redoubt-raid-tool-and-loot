local _,A=...
local P={};A.Access=P
function P.CanEdit(database)
    if A.Sync and A.Sync.suspended then return false,'Waiting for guild identity' end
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

    if A.Group and A.db and d==A.Data() then A.Group.RefreshBinding(d) end
    if (IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()) then
        local leader=UnitIsGroupLeader and UnitIsGroupLeader('player')
        if (issecretvalue and issecretvalue(leader)) or not leader then return false end
        local id=d.activeRaid
        if not id then return true end
        return A.Group and A.Group.BoundRaid(d)==id or false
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
    if database and A.Sync and database==A.Sync.guest then return true end
    for _,profile in pairs(A.db and A.db.profiles or {}) do if profile==database then return true end end
end
function P.Require(database)
    -- Detached models are used for validation; every live database
    -- entry point still checks the actual logged-in character immediately.
    if A.Sync and A.Sync.guest and database==A.Sync.guest then
        error('Guild identity unavailable. No change was recorded.')
    end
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
        assert(d.activeRaid or (not P.RaidInProgress(d) and not A.Group.Ambiguous(d)),'A raid is already in progress. Waiting for raid data.')
        P.Require(d)
    end
end
