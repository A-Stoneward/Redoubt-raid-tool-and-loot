local _, A = ...
A.Compat = {}
local C = A.Compat
-- Forever uses the modern secret-value API. Do not branch on, format or store
-- restricted values; wait for readable roster data from a later event.
local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end
local function connected(unit)
    if not UnitIsConnected then return true end
    return readable(UnitIsConnected(unit))
end
function C.Text(v)
    v=readable(v)
    if type(v) ~= 'string' or v == '' then return nil end
    return v
end
local interface
function C.Interface()
    if interface then return interface end
    if not GetBuildInfo then return 0 end
    local _, _, _, n = GetBuildInfo(); interface=tonumber(n);return interface or 0
end
function C.IsForever() local n=C.Interface(); return n>=16000 and n<20000 end
-- Forever returns first name and surname as one hyphenated identity. Only
-- format character labels; database keys, Main labels and wire IDs retain their spelling.
function C.CharacterLabel(name)
    if name and name:find('-',1,true) and C.IsForever() then
        return (name:gsub('%s*%-%s*',' ',1))
    end
    return name
end
function C.Identity(unit)
    local fn=UnitFullName or UnitName
    if not fn then return nil end
    local ok, first, second=pcall(fn,unit)
    if not ok then return nil end
    if issecretvalue and (issecretvalue(first) or issecretvalue(second)) then return nil end
    first,second=C.Text(first),C.Text(second)
    if not first then return nil end
    -- TBC always uses Name-Realm, even on the local realm. Forever preserves
    -- the two components exactly; its adapter still needs in-client validation.
    if not second and not C.IsForever() then
        second=(GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
        second=C.Text(second)
        if second then second=second:gsub('%s+','') end
    end
    return second and (first..'-'..second) or first
end
function C.UnitGUID(unit)
    if not UnitGUID then return end
    local ok,guid=pcall(UnitGUID,unit);if ok then return C.Text(guid) end
end
-- A nonempty different guild on the unit is positive evidence even while the
-- roster is loading. A nil guild name on a remote unit is not such evidence.
local function guildOf(unit)
    if GetGuildInfo then local ok,v=pcall(GetGuildInfo,unit);return ok and C.Text(v) end
end
local function otherGuild(unit,own)
    if not GetGuildInfo then return end
    local theirs=guildOf(unit)
    return own and theirs and own~=theirs or nil
end
function C.Roster()
    local out={};local own=guildOf('player')
    local function add(unit)
        local name=C.Identity(unit)
        if not name then return end
        local ok,localized,token,id=pcall(UnitClass,unit)
        local class=ok and C.ClassToken(token,localized,id) or nil
        out[#out+1]={name=name,class=class,online=connected(unit),guid=C.UnitGUID(unit),otherGuild=otherGuild(unit,own)}
    end
    if IsInRaid and IsInRaid() then
        for i=1,GetNumGroupMembers() do add('raid'..i) end
    else
        add('player')
        local n=GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
        for i=1,n do add('party'..i) end
    end
    return out
end
function C.Actor() return C.Identity('player') or 'local' end
function C.Now() return time and time() or 0 end
function C.BreakWarning(minutes)
    if not IsInRaid or not IsInRaid() then return false,'Nejsi v hernim raidu.' end
    local leader=UnitIsGroupLeader and readable(UnitIsGroupLeader('player'))
    local assistant=UnitIsGroupAssistant and readable(UnitIsGroupAssistant('player'))
    if not leader and not assistant then return false,'Raid warning vyzaduje raid leadera nebo assistanta.' end
    local send=(C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false,'Klient nema dostupne odesilani raid warningu.' end
    local ok,result=pcall(send,'Break Starting: '..tostring(minutes)..' minut','RAID_WARNING')
    if not ok or (issecretvalue and issecretvalue(result)) or result==false then return false,'Klient odmitl odeslat raid warning.' end
    return true
end
function C.Build()
    if not GetBuildInfo then return 'unknown' end
    local version,build,_,interface=GetBuildInfo()
    return tostring(version)..' / build '..tostring(build)..' / Interface '..tostring(interface)
end
function C.Item(token)
    if type(token)~='string' then return nil end
    local id=token:match('item:(%d+)') or token:match('^%s*(%d+)%s*$')
    return id and ('item:'..id) or nil
end
function C.ClassColor(class)
    local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[class or '']
    if c then return c.r,c.g,c.b end
    return .8,.8,.82
end
function C.ItemDetails(item)
    local name,link,quality,icon
    local get=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    if get then
        local ok,n,l,q,level,minLevel,itemType,subType,stack,equip,texture=pcall(get,item)
        if ok then name,link,quality,icon=C.Text(n),C.Text(l),readable(q),readable(texture) end
    end
    -- A cold cache at Confirm must not insert a raw |H hyperlink into the
    -- ledger reason (the audit format rejects |). ID alone is always usable.
    local id=C.Item(item)
    return name or (C.Text(item) and item:match('%[([^%]|]+)%]')) or ('Item #'..(id and id:sub(6) or '?')),link or item,quality,icon or 'Interface\\Icons\\INV_Misc_QuestionMark'
end
function C.GPItem(value)
    local item=C.Item(value)
    if not item then return nil,'Zadej item ID nebo item link.' end
    local get=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil,'Item API neni dostupne. Zadej GP rucne.' end
    -- Retain the complete link for bonus/scaling information when available.
    local query=value:find('|Hitem:',1,true) and value or item
    local ok,name,link,quality,level,_,_,_,_,equip,_,_,classID,subclassID=pcall(get,query)
    if not ok or not C.Text(name) then return nil,'Item data se nacitaji; pockej nebo zadej GP rucne.' end
    -- Empty equip location is valid for a quest item. Never turn a missing
    -- or restricted location into a free award while the cache is loading.
    quality,level,equip,subclassID=readable(quality),readable(level),readable(equip),readable(subclassID)
    if type(equip)~='string' then return nil,'Item slot unavailable. Wait for item data and try again.' end
    local detailed=(C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if detailed then
        local success,current=pcall(detailed,query);current=readable(current)
        if success and type(current)=='number' and current>0 then level=current end
    end
    if type(quality)~='number' or type(level)~='number' then return nil,'Item data nejsou dostupna. Zadej GP rucne.' end
    return {item=item,name=C.Text(name),itemLevel=level,quality=quality,equipLoc=equip,subclassID=subclassID}
end
-- Count physical copies carried by the player. Omit bank, reagent bank and
-- account storage; a multi-charge oil is one item, not several uses.
function C.BagCount(id)
    local get=(C_Item and C_Item.GetItemCount) or GetItemCount
    if not get then return end
    local ok,n=pcall(get,id,false,false)
    if ok then n=readable(n);if type(n)=='number' and n>=0 then return n end end
end
-- Use the item's numeric weapon subclass; a polearm is two-handed but is not a staff.
function C.PlayerHasStaff()
    if not GetInventoryItemID then return end
    local ok,item=pcall(GetInventoryItemID,'player',16)
    if not ok or (issecretvalue and issecretvalue(item)) then return end
    if not item then return false end
    local get=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not get then return end
    local good,_,_,_,_,_,classID,subClassID=pcall(get,item)
    classID,subClassID=readable(classID),readable(subClassID)
    if good and type(classID)=='number' and type(subClassID)=='number' then return classID==2 and subClassID==10 end
end
function C.RequestItem(value)
    local item=C.Item(value);local request=C_Item and C_Item.RequestLoadItemDataByID
    if item and request then return pcall(request,tonumber(item:match('%d+'))) end
end
-- Only original WoW class textures are used.
C.Classes={'WARRIOR','PALADIN','HUNTER','ROGUE','PRIEST','SHAMAN','MAGE','WARLOCK','DRUID'}
local coords={WARRIOR={0,.25,0,.25},MAGE={.25,.5,0,.25},ROGUE={.5,.75,0,.25},DRUID={.75,1,0,.25},HUNTER={0,.25,.25,.5},SHAMAN={.25,.5,.25,.5},PRIEST={.5,.75,.25,.5},WARLOCK={.75,1,.25,.5},PALADIN={0,.25,.5,.75}}
function C.ValidClass(class) return type(class)=='string' and coords[class]~=nil end
function C.ApplyClassIcon(texture,class)
    texture:SetVertexColor(1,1,1,1); texture:SetAlpha(1); texture:SetTexCoord(0,1,0,1); texture:Show()
    if C.ValidClass(class) then
        local getInfo=C_Texture and C_Texture.GetAtlasInfo or GetAtlasInfo
        if getInfo and texture.SetAtlas then
            local atlas='classicon-'..class:lower()
            local ok,info=pcall(getInfo,atlas)
            if ok and info then
                local applied=pcall(texture.SetAtlas,texture,atlas,false)
                if applied then return 'atlas' end
            end
        end
        local accepted=texture:SetTexture('Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes')
        if accepted~=false then texture:SetTexCoord(unpack(coords[class])); return 'legacy sheet' end
    end
    texture:SetTexture('Interface\\Icons\\INV_Misc_QuestionMark')
    return C.ValidClass(class) and 'client texture unavailable' or 'class unknown'
end

-- Normalize lookup keys only; never rename stored characters or their ledger.
local writerRanks={['guild master']=true,officer=true,['officer alt']=true}
function C.WriterRank(rank)
    rank=C.Text(rank);return rank~=nil and writerRanks[rank:match('^%s*(.-)%s*$'):lower()]==true
end
function C.NameKey(name)
    name=C.Text(name); if not name then return nil end
    name=name:match('^%s*(.-)%s*$')
    if C.IsForever() then return name:lower() end
    local first,realm=name:match('^([^%-]+)%-(.+)$')
    if not first then
        first=name
        realm=(GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName())
        realm=C.Text(realm)
    end
    if realm then realm=realm:gsub('%s+','') end
    return (first..(realm and ('-'..realm) or '')):lower()
end
-- Match a complete live identity, never a first name alone. GUID is preferred
-- for chat events; ambiguous aliases are rejected rather than guessed.
function C.FullNameKey(name)
    local value=C.NameKey(name)
    if value and C.IsForever() then value=value:gsub('%s*%-%s*',' '):gsub('%s+',' ') end
    return value
end
-- Forever's unit, guild roster and chat APIs need not spell the same
-- full name alike: "Stoneward-Warr", "Stoneward Warr-" (empty realm),
-- or a complete regional name followed by a transport realm.
-- Do not change FullNameKey: it is part of existing history journal data.
function C.RosterNameKey(name)
    if not C.IsForever() then return C.FullNameKey(name) end
    name=C.Text(name);if not name then return end
    local s=name:gsub('\194\160',' '):gsub('_',' '):match('^%s*(.-)%s*$')
    local full=s:match('^(%S+%s+[^%s%-]+)%s*%-.*$')
    if full then s=full end
    s=s:gsub('%-',' '):gsub('%s+',' '):match('^%s*(.-)%s*$')
    -- For First-Last-Realm only discard the known transport realm. Never
    -- identify a character by the first name in a two-part spelling.
    if s:match('^%S+ %S+ ') then
        local realm=C.Text(GetNormalizedRealmName and GetNormalizedRealmName()) or C.Text(GetRealmName and GetRealmName())
        if realm then
            local first,last,tail=s:match('^(%S+) (%S+) (.+)$')
            local function flat(v)return v:lower():gsub('[%s%-]','') end
            if first and flat(tail)==flat(realm) then s=first..' '..last end
        end
    end
    return s~='' and s:lower() or nil
end
-- These keys depend only on the name and the realm. The same few dozen names
-- are looked up many times per second, so keep the results.
do
    local realm
    local caches={}
    -- Called with the realm each time the guild identity is read. The client
    -- can supply it late, which changes the keys.
    function C.UseRealm(r)
        if r~=realm then realm=r;for k in pairs(caches) do caches[k]={n=0,rows={}} end end
        return r
    end
    for _,k in ipairs({'NameKey','FullNameKey','RosterNameKey'}) do
        local fn=C[k];caches[k]={n=0,rows={}}
        C[k]=function(name)
            name=C.Text(name);if not name then return end
            local cache=caches[k];local v=cache.rows[name];if v then return v end
            v=fn(name)
            if v then
                if cache.n>=4000 then cache={n=0,rows={}};caches[k]=cache end
                cache.rows[name]=v;cache.n=cache.n+1
            end
            return v
        end
    end
end
function C.MatchMember(name,rows,guid)
    guid=C.Text(guid)
    if guid then
        local known,found=false,nil
        for _,row in ipairs(rows) do
            local actual=C.Text(row.guid)
            if actual then known=true;if actual==guid then if found then return nil,'Ambiguous identity' end;found=row end end
        end
        if found then return found end
        if known then return nil,'Sender GUID is not in this group' end
    end
    local exact=C.NameKey(name);if not exact then return nil,'Name unavailable' end
    local function find(keyFunction,wanted)
        local found
        for _,row in ipairs(rows) do if keyFunction(row.name)==wanted then
            if found then return nil,'Ambiguous identity' end;found=row
        end end
        return found
    end
    local found,err=find(C.NameKey,exact);if found or err then return found,err end
    local wanted=C.RosterNameKey(name);if not wanted then return nil,'Name unavailable' end
    found,err=find(C.RosterNameKey,wanted)
    return found,err or (not found and 'Character is not in this roster' or nil)
end
-- CHAT_MSG_ADDON can append the local transport realm to a Forever full
-- character name. Prefer exact roster identity; never match a first name alone.
function C.ChatMember(sender,rows)
    if not C.IsForever() then return C.MatchMember(sender,rows) end
    local wanted=C.RosterNameKey(sender);if not wanted or not wanted:find(' ',1,true) then return end
    local found
    for _,row in ipairs(rows) do if C.RosterNameKey(row.name)==wanted then
        if found then return end
        found=row
    end end
    return found
end
function C.ItemQualityColor(quality)
    local colors={[0]={.62,.62,.62},[1]={1,1,1},[2]={.12,1,0},[3]={0,.44,.87},[4]={.64,.21,.93},[5]={1,.5,0},[6]={.9,.8,.5},[7]={0,.8,1},[8]={0,.8,1}}
    local c=colors[quality] or {.8,.8,.82}
    return c[1],c[2],c[3],1
end
function C.ClassToken(token,localized,id)
    token=C.Text(token)
    if token and C.ValidClass(token:upper()) then return token:upper() end
    localized=C.Text(localized)
    if localized then
        if C.ValidClass(localized:upper()) then return localized:upper() end
        for _,key in ipairs(C.Classes) do
            if (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[key]==localized)
                or (LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[key]==localized) then return key end
        end
    end
    if issecretvalue and issecretvalue(id) then return nil end
    local ids={[1]='WARRIOR',[2]='PALADIN',[3]='HUNTER',[4]='ROGUE',[5]='PRIEST',[7]='SHAMAN',[8]='MAGE',[9]='WARLOCK',[11]='DRUID'}
    return type(id)=='number' and ids[id] or nil
end
-- Only an explicit roster observation may inspect officer notes. Ordinary roster
-- consumers (rank checks, loot, exports) receive membership metadata only.
function C.GuildMembers(observe)
    local rows={}
    if (IsInGuild and not IsInGuild()) or not GetNumGuildMembers or not GetGuildRosterInfo then return rows,false end
    local ok,n=pcall(GetNumGuildMembers,true)
    n=readable(n)
    if not ok or type(n)~='number' then return rows,false end
    local notes=observe and {} or nil;local online=observe and {} or nil
    for i=1,n do
        local ok,name,rank,rankIndex,_,localized,_,_,officerNote,isOnline,_,token,_,_,_,_,_,guid=pcall(GetGuildRosterInfo,i)
        if ok then
            name=C.Text(name)
            if name then
                rows[#rows+1]={name=name,guid=C.Text(guid),class=C.ClassToken(token,localized),rank=C.Text(rank),rankIndex=tonumber(readable(rankIndex)),online=not not readable(isOnline)}
                if notes then notes[#rows]=readable(officerNote);if readable(isOnline) then online[name]=true end end
            end
        end
    end
    local unitGUID=C.UnitGUID('player');local own=C.MatchMember(C.Actor(),rows,unitGUID)
    if not own then
        local named=C.ChatMember(C.Actor(),rows)
        if named and (not unitGUID or not named.guid or unitGUID==named.guid) then own=named end
    end
    local complete=n>0 and #rows==n and own~=nil
    if not notes or not complete or not C.WriterRank(own.rank) then return rows,complete end
    local view=(C_GuildInfo and C_GuildInfo.CanViewOfficerNote) or CanViewOfficerNote
    if view then local ok,allowed=pcall(view);if not ok or not readable(allowed) then return rows,complete end end
    local seen,changes,positive={},{},false
    for i,row in ipairs(rows) do
        local key=C.RosterNameKey(row.name);local v=notes[i]
        if not key then return rows,complete end
        if seen[key] then changes[key]=nil
        elseif type(v)=='string' then
            v=v:match('^%s*(.-)%s*$')
            if #v<=200 and not v:find('[%c|]') then
                changes[key]={main=v~='' and v or false,guid=row.guid}
                if v~='' then positive=true end
            end
        end
        seen[key]=true
    end
    -- With no permission API a nonempty readable note proves visibility; a
    -- roster of hidden empty strings or nils must not erase the directory.
    if view or positive then return rows,complete,changes,online end
    return rows,complete
end
-- Short-lived read-through for UI/sync consumers. Permissions and final
-- awards continue to call GuildMembers directly for a fresh server read.
local shared
function C.InvalidateRoster() shared=nil end
function C.SharedGuildMembers(observe)
    local t=GetTime and GetTime() or C.Now()
    if shared and shared.db==A.db and t-shared.at<.75 and (not observe or shared.observe) then
        if observe then return shared.rows,true,shared.notes,shared.online end
        return shared.rows,true
    end
    local rows,complete,notes,online=C.GuildMembers(observe)
    shared=complete and {db=A.db,at=t,rows=rows,observe=observe,notes=notes,online=online} or nil
    return rows,complete,notes,online
end
function C.RaidRoster()
    if not IsInRaid or not IsInRaid() then return {} end
    local rows={};local own=guildOf('player')
    for i=1,GetNumGroupMembers() do
        local unit='raid'..i
        local name=C.Identity(unit)
        local ok,localized,token,id=pcall(UnitClass,unit)
        local class=ok and C.ClassToken(token,localized,id) or nil
        if (not name or not class) and GetRaidRosterInfo then
            local success,fallback,_,_,_,localClass,fileClass=pcall(GetRaidRosterInfo,i)
            if success then name=name or C.Text(fallback); class=class or C.ClassToken(fileClass,localClass) end
        end
        -- A unit may be temporarily unresolved during a join; retry on the next event.
        if name then rows[#rows+1]={name=name,class=class,online=connected(unit),guid=C.UnitGUID(unit),otherGuild=otherGuild(unit,own)} end
    end
    return rows
end
function C.RequestGuildRoster()
    if IsInGuild and not IsInGuild() then return false end
    local fn=(C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
    if not fn then return false end
    local now=C.Now()
    if C.guildRequestedAt and now-C.guildRequestedAt<5 then return false end
    C.guildRequestedAt=now
    return pcall(fn)
end
