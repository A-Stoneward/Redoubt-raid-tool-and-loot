local _,A=...
-- Profile names are local SavedVariables keys. Only the original guild and
-- realm recorded with the journal identify the data that can be reused.
local P={};A.GuildProfiles=P
local C=A.Compat

function P.Guild()
    if not GetGuildInfo or (IsInGuild and not IsInGuild()) then return end
    return C.Text((GetGuildInfo('player')))
end
function P.Realm()
    return C.UseRealm(C.Text(GetNormalizedRealmName and GetNormalizedRealmName()) or C.Text(GetRealmName and GetRealmName()) or '')
end
function P.Scope(guild)
    if guild then return guild..'\031'..P.Realm() end
end
-- Forever can give an empty string for both realm APIs for an entire
-- session. Allow a short window for late login data; keep the exact historical
-- empty suffix when no realm is supplied. Never guess a realm from a profile.
function P.Current(t)
    local g=P.Guild()
    if not g then P.waiting=nil;return nil,nil,'waiting for guild membership' end
    local realm=P.Realm()
    if realm=='' then
        if P.waiting~=g then P.waiting=g;P.since=t end
        if not C.IsForever() or t-P.since<2 then return nil,nil,'waiting for realm' end
    else P.waiting=nil end
    if C.Actor()=='local' then return nil,nil,'waiting for player identity' end
    return g,g..'\031'..realm
end
local function matches(d,g,scope)
    local s=d and d.guildSync
    if not s or s.guild~=g then return false end
    if s.scope then return s.scope==scope end
    -- In older stores the save can precede completion of the first bind.
    -- A stored journal body, when present, still binds the original realm.
    local _,row=next(s.entries or {})
    return not row or (type(row)=='table' and type(row.body)=='table' and row.body.g==scope)
end
function P.Choose(db,g,scope)
    local profiles,current=db.profiles,db.profile
    local active=profiles[current]
    if matches(active,g,scope) then return current end
    local found
    for name,d in pairs(profiles) do
        if matches(d,g,scope) and (not found or name<found) then found=name end
    end
    if found then return found end
    -- A never-bound installation can keep its existing local key. A bound
    -- profile (including an empty ledger) always stays with its original guild.
    if not active.guildSync and not next(active.ledger) and not next(active.raids)
        and not next(active.players) and not next(active.characters or {}) and not next(active.guildSnapshot or {})
        and not active.pendingSetup and not active.rules then return current end
    local key=g
    local n=1
    while profiles[key] do n=n+1;key=g..' ('..n..')' end
    profiles[key]=A.Model.New()
    return key
end
