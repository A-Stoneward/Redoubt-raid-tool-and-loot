local _,A=...
-- Readiness checks and invitations are local tools, independent of the guild journal.
local O={};A.OfficerTools=O
local generation=0
function O.ProfileChanged()
    generation=generation+1
    local invites,ready=A.Invites,A.Readiness
    if invites then invites.queue,invites.log,invites.pending,invites.waitSince={},{},0,nil end
    if ready then ready.results,ready.nonce,ready.askedAt={},nil,nil end
    if A.ToolsUI and A.ToolsUI.ProfileChanged then A.ToolsUI.ProfileChanged() end
end
-- Invite preferences are local to the current guild profile.
function O.Profile()
    local db=A.Group.LocalStore()
    local all,key=db.officerTools,db.profile
    if type(all)~='table' then all={};db.officerTools=all end
    if type(all.profiles)~='table' then all.profiles={} end
    local p=all.profiles[key]
    if type(p)~='table' then p={};all.profiles[key]=p end
    return p
end
function O.Trim(s) return type(s)=='string' and s:match('^%s*(.-)%s*$') or '' end
-- Names on Forever can contain spaces, so lists are split by comma, semicolon or line.
function O.Split(text)
    local out={}
    for part in tostring(text or ''):gmatch('[^,;\n]+') do
        part=O.Trim(part);if part~='' then out[#out+1]=part end
    end
    return out
end
function O.Clock(t) return date and date('%d.%m. %H:%M',t) or tostring(t) end
function O.Pad(s,w)
    s=tostring(s or '');if #s>w then return s:sub(1,w) end
    return s..string.rep(' ',w-#s)
end
function O.LPad(s,w)
    s=tostring(s or '');if #s>=w then return s end
    return string.rep(' ',w-#s)..s
end
function O.After(seconds,fn)
    if not (C_Timer and C_Timer.After) then return fn() end
    local d,scheduled=A.Data(),generation
    C_Timer.After(seconds,function()
        if scheduled==generation and d==A.Data() then fn() end
    end)
end
-- Send plain lines to raid (or party) chat, each at most 255 characters.
function O.SayGroup(lines)
    local channel=(IsInRaid and IsInRaid()) and 'RAID' or (IsInGroup and IsInGroup()) and 'PARTY' or nil
    if not channel then for _,l in ipairs(lines) do A.Print(l) end;return false end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    for _,l in ipairs(lines) do
        while #l>0 do
            local part=l:sub(1,250);l=l:sub(251)
            pcall(send,part,channel)
        end
    end
    return true
end
-- Slash commands of the officer tools. Returns true when the command was handled.
function O.Command(cmd,rest)
    rest=O.Trim(rest)
    if cmd=='tools' then A.UI.Show('Tools');return true end
    if cmd=='ready' then
        if rest=='announce' then A.Readiness.Announce() else A.Readiness.Request();A.UI.Show('Tools');A.ToolsUI.Select('ready') end
        return true
    end
    if cmd=='inv' or cmd=='invite' then
        A.Print(A.Invites.Command(rest));if A.UI then A.UI.Refresh() end;return true
    end
end
O.commands={tools=true,ready=true,inv=true,invite=true}
