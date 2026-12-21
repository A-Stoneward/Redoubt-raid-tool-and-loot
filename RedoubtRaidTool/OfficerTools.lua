local _,A=...
-- Officer tools (0.9.4): standby EP, trade timers, boss deaths, readiness,
-- season stats, audit and invites. Settings here are local to this client and
-- never enter the guild journal. Only Standby writes EP, and it does so with
-- the same manual entries as "/rr Main +5 ep reason".
local O={};A.OfficerTools=O
local C=A.Compat
local generation=0
function O.ProfileChanged()
    generation=generation+1
    local invites,ready,trade=A.Invites,A.Readiness,A.TradeWindow
    if invites then invites.queue,invites.log,invites.pending,invites.waitSince={},{},0,nil end
    if ready then ready.results,ready.nonce,ready.askedAt={},nil,nil end
    if trade then
        trade.items,trade.warned,trade.job,trade.wasML={},{},nil,nil
        trade.database,trade.raid=nil,nil
    end
    if A.Deaths then A.Deaths.attempt=nil end
    if A.ToolsUI and A.ToolsUI.ProfileChanged then A.ToolsUI.ProfileChanged() end
end
function O.Store()
    local db=A.Group.LocalStore()
    local all=db.officerTools
    if type(all)~='table' then all={};db.officerTools=all end
    return all,db.profile
end
-- Per profile (guild database) settings.
function O.Profile()
    local all,key=O.Store();all.profiles=all.profiles or {}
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
function O.Day(t) return date and date('%d.%m.%Y',t) or tostring(t) end
function O.Num(n)
    if type(n)~='number' then return tostring(n) end
    local s=('%.2f'):format(n):gsub('%.?0+$','');if s=='-0' then s='0' end;return s
end
function O.Signed(n) return (n>0 and '+' or '')..O.Num(n) end
function O.Pad(s,w)
    s=tostring(s or '');if #s>w then return s:sub(1,w) end
    return s..string.rep(' ',w-#s)
end
function O.LPad(s,w)
    s=tostring(s or '');if #s>=w then return s end
    return string.rep(' ',w-#s)..s
end
function O.MainName(d,key)
    return A.Model.DisplayMain(d,key) or '?'
end
function O.After(seconds,fn)
    if not (C_Timer and C_Timer.After) then return fn() end
    local d,scheduled=A.Data(),generation
    C_Timer.After(seconds,function()
        if scheduled==generation and d==A.Data() then fn() end
    end)
end
-- Discord accepts 2000 characters per message; tables stay in code blocks.
function O.Pack(lines,header,code)
    local LIMIT=1900;local messages={}
    local open,close=code and '```\n' or '',code and '\n```' or ''
    local current,size={},0
    local function start() current={};size=0;if header then current[1]=header;size=#header+1 end end
    local function flush()
        if #current>(header and 1 or 0) then messages[#messages+1]=open..table.concat(current,'\n')..close end
        start()
    end
    start()
    for _,line in ipairs(lines) do
        if size+#line+1+#open+#close>LIMIT then flush() end
        current[#current+1]=line;size=size+#line+1
    end
    flush()
    return messages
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
    if cmd=='standby' then
        local sub,arg=rest:match('^(%S*)%s*(.-)$');sub=(sub or ''):lower()
        local S=A.Standby
        if sub=='' or sub=='list' then for _,l in ipairs(S.Lines()) do A.Print(l) end
        elseif sub=='add' then local added,errors=S.Add(arg)
            A.Print('Standby: added '..(#added>0 and table.concat(added,', ') or 'nobody')..'.')
            for _,e in ipairs(errors) do A.Print('Standby: '..e) end
        elseif sub=='remove' or sub=='rm' then A.Print('Standby: removed '..S.Remove(arg)..'.')
        elseif sub=='clear' then S.Clear();A.Print('Standby list cleared.')
        elseif sub=='pct' or sub=='percent' then A.Print(S.SetPercent(arg))
        elseif sub=='auto' then A.Print(S.SetAuto(arg:lower()=='on'))
        elseif sub=='award' then
            local amount,reason=arg:match('^([+]?%d+%.?%d*)%s*(.-)$')
            if not amount then A.Print('Format: /rr standby award 5 Reason');return true end
            A.Safe(function() A.Print(A.Standby.AwardManual(A.Data(),tonumber(amount),reason)) end)
        else A.Print('Format: /rr standby [list|add Names|remove Names|clear|pct 50|auto on|off|award 5 Reason]') end
        if A.UI then A.UI.Refresh() end
        return true
    end
    if cmd=='ready' then
        if rest=='announce' then A.Readiness.Announce() else A.Readiness.Request();A.UI.Show('Tools');A.ToolsUI.Select('ready') end
        return true
    end
    if cmd=='trade' then
        local list=A.TradeWindow.Scan(true)
        for _,l in ipairs(A.TradeWindow.Lines(list)) do A.Print(l) end
        return true
    end
    if cmd=='deaths' then for _,l in ipairs(A.Deaths.Lines()) do A.Print(l) end;return true end
    if cmd=='stats' then
        local days=tonumber(rest);A.UI.Show('Tools');A.ToolsUI.ShowStats(days);return true
    end
    if cmd=='audit' then
        local days=tonumber(rest);A.UI.Show('Tools');A.ToolsUI.ShowAudit(days);return true
    end
    if cmd=='inv' or cmd=='invite' then
        A.Print(A.Invites.Command(rest));if A.UI then A.UI.Refresh() end;return true
    end
end
O.commands={tools=true,standby=true,ready=true,trade=true,deaths=true,stats=true,audit=true,inv=true,invite=true}
