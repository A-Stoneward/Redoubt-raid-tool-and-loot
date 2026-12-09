local _,A=...
-- Raid invites: a whisper keyword ("inv") and bulk invites of online guild
-- raiders or a typed list. Local settings only; nothing enters the journal.
-- Whether the client allows InviteUnit outside a click is checked in game.
local I={queue={},log={}};A.Invites=I
local C,M,O=A.Compat,A.Model,A.OfficerTools
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function call(fn,...) if not fn then return end;local ok,v=pcall(fn,...);if ok then return readable(v) end end
local function cfg()
    local p=O.Profile();local s=p.invites
    if type(s)~='table' then s={};p.invites=s end
    if s.enabled==nil then s.enabled=false end
    if type(s.keyword)~='string' or s.keyword=='' then s.keyword='inv' end
    if s.guildOnly==nil then s.guildOnly=true end
    return s
end
I.Config=cfg
local function note(text)
    I.log[#I.log+1]=(date and date('%H:%M:%S ') or '')..text
    while #I.log>60 do table.remove(I.log,1) end
    if A.ToolsUI and A.ToolsUI.tab=='invite' then A.ToolsUI.Refresh() end
end
local function inRaid() return call(IsInRaid)==true end
local function grouped() return call(IsInGroup)==true end
local function size() return call(GetNumGroupMembers) or 0 end
local function canInvite()
    if not grouped() then return true end
    return call(UnitIsGroupLeader,'player')==true or call(UnitIsGroupAssistant,'player')==true
end
local function inGroup(name)
    local key=C.FullNameKey(name)
    for _,unit in ipairs(A.Monitor.Units()) do
        local n=C.Identity(unit);if n and C.FullNameKey(n)==key then return true end
    end
    return false
end
local function invite(name)
    local fn=(C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if not fn then return false,'Invites are not available.' end
    local ok,err=pcall(fn,name)
    if not ok then return false,tostring(err) end
    return true
end
local function convert()
    local fn=(C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid
    if fn then pcall(fn) end
end
-- Guild membership from the live roster, matched like the rest of the addon.
local function guildRow(name)
    return C.MatchMember(name,A.GuildMembers())
end
function I.Whisper(message,sender,...)
    local s=cfg();if not s.enabled then return end
    message=C.Text(message);sender=C.Text(sender);if not message or not sender then return end
    if O.Trim(message):lower()~=s.keyword:lower() then return end
    if s.guildOnly and not guildRow(sender) then note('Ignored "'..s.keyword..'" from '..sender..' (not in the guild).');return end
    if not canInvite() then note('Cannot invite '..sender..': you are not the leader or an assistant.');return end
    if inGroup(sender) then return end
    I.Enqueue({sender})
end
-- Online guild members with a main rank (Raider, Core Raider, Officer ...), not in the group yet.
function I.GuildRaiders()
    local list={};local own=C.FullNameKey(C.Actor())
    for _,r in ipairs(A.GuildMembers()) do
        if r.online and M.GuildRole(r.rank)=='main' and C.FullNameKey(r.name)~=own and not inGroup(r.name) then list[#list+1]=r.name end
    end
    table.sort(list);return list
end
function I.Enqueue(names)
    local added=0
    for _,n in ipairs(names) do
        local dup=false;for _,q in ipairs(I.queue) do if C.FullNameKey(q)==C.FullNameKey(n) then dup=true;break end end
        if not dup and not inGroup(n) then I.queue[#I.queue+1]=n;added=added+1 end
    end
    I.waitSince=nil
    return added
end
-- One invite every 0.3 s. A party holds five, so after four invites the queue
-- waits for someone to join, converts to a raid and continues.
function I.Tick()
    if #I.queue==0 then return end
    if not canInvite() then note('Invite queue stopped: you are not the leader or an assistant.');I.queue={};return end
    if not inRaid() then
        if grouped() and size()>=2 then convert();return end
        if (I.pending or 0)>=4 then
            I.waitSince=I.waitSince or C.Now()
            if C.Now()-I.waitSince>60 then note('Nobody accepted within 60 seconds; '..#I.queue..' invites not sent.');I.queue={};I.pending=0 end
            return
        end
    elseif size()>=40 then note('The raid is full; '..#I.queue..' invites not sent.');I.queue={};return end
    local name=table.remove(I.queue,1)
    if inGroup(name) then return end
    local ok,err=invite(name)
    if ok then I.pending=(I.pending or 0)+1;note('Invited '..C.CharacterLabel(name)..'.')
    else note('Invite failed for '..name..': '..tostring(err)) end
end
function I.Command(rest)
    local s=cfg();rest=O.Trim(rest);local lower=rest:lower()
    if lower=='' or lower=='status' then
        return ('Invites: whisper "%s" %s, %s. Queue: %d. /rr inv on|off|keyword X|guild on|off|raiders|Name, Name'):format(s.keyword,s.enabled and 'ON' or 'off',s.guildOnly and 'guild members only' or 'anyone',#I.queue)
    elseif lower=='on' or lower=='off' then s.enabled=lower=='on';return 'Whisper invites '..(s.enabled and 'ON: whisper "'..s.keyword..'" to get an invite.' or 'off.')
    elseif lower:match('^keyword%s') then
        local k=O.Trim(rest:sub(9));assert(k~='' and #k<=20 and not k:find('%s'),'Keyword: one word, up to 20 characters.')
        s.keyword=k;return 'Invite keyword: '..k
    elseif lower=='guild on' or lower=='guild off' then s.guildOnly=lower=='guild on';return s.guildOnly and 'Whisper invites: guild members only.' or 'Whisper invites: anyone.'
    elseif lower=='raiders' then
        C.RequestGuildRoster()
        local list=I.GuildRaiders();local n=I.Enqueue(list)
        return n>0 and ('Inviting '..n..' online guild raiders.') or 'No online guild raiders outside the group.'
    elseif lower=='clear' then I.queue={};return 'Invite queue cleared.'
    else
        local n=I.Enqueue(O.Split(rest))
        return n>0 and ('Inviting '..n..' players.') or 'Nobody to invite.'
    end
end
function I.Lines()
    local s=cfg();local lines={}
    lines[1]=('Whisper invites: %s  /  keyword "%s"  /  %s'):format(s.enabled and 'ON' or 'off',s.keyword,s.guildOnly and 'guild members only' or 'anyone')
    lines[2]=('Queue: %d%s'):format(#I.queue,#I.queue>0 and (' ('..table.concat(I.queue,', ')..')') or '')
    lines[3]=''
    lines[4]='Log:'
    if #I.log==0 then lines[5]='  (empty)' end
    for i=#I.log,1,-1 do lines[#lines+1]='  '..I.log[i] end
    return lines
end
function I.Init()
    if I.frame then return end
    local f=CreateFrame('Frame');I.frame=f
    f:RegisterEvent('CHAT_MSG_WHISPER');f:RegisterEvent('GROUP_ROSTER_UPDATE')
    f:SetScript('OnEvent',function(_,event,...)
        if not A.db then return end
        if event=='CHAT_MSG_WHISPER' then local ok,err=pcall(I.Whisper,...);if not ok then note('Error: '..tostring(err)) end
        else I.pending=0;I.waitSince=nil end
    end)
    local elapsed=0
    f:SetScript('OnUpdate',function(_,dt)
        if #I.queue==0 then return end
        elapsed=elapsed+dt
        if elapsed>=.3 then elapsed=0;local ok,err=pcall(I.Tick);if not ok then note('Error: '..tostring(err));I.queue={} end end
    end)
end
