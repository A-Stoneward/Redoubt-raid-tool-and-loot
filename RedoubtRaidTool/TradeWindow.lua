local _,A=...
-- Loot that can still be traded to raid members for a limited time (two hours
-- on Classic-style realms). Reads only this client's bags and tooltips;
-- nothing is sent or stored in the journal.
local T={items={},warned={}};A.TradeWindow=T
local C,O=A.Compat,A.OfficerTools
local WARN={30,15,5} -- minutes
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function call(fn,...) if not fn then return end;local ok,a,b=pcall(fn,...);if ok then return readable(a),readable(b) end end
local function escape(s) return (s:gsub('([%(%)%.%%%+%-%*%?%[%]%^%$])','%%%1')) end
local pattern
local function tradePattern()
    if pattern then return pattern end
    local g=C.Text(BIND_TRADE_TIME_REMAINING)
    if g and g:find('%s',1,true) then
        local a,b=g:find('%s',1,true)
        pattern='^'..escape(g:sub(1,a-1))..'(.+)'..escape(g:sub(b+1))
    else pattern='You may trade this item with players that were also eligible to loot this item for the next (.+)%.' end
    return pattern
end
-- "1 hour 59 min", "45 min", "30 sec"; hours / minutes / seconds in any order.
function T.ParseDuration(s)
    if type(s)~='string' then return end
    local total,found=0,false
    local h=s:match('(%d+)%s*[Hh]') ;local m=s:match('(%d+)%s*[Mm]');local sec=s:match('(%d+)%s*[Ss]')
    if h then total=total+tonumber(h)*3600;found=true end
    if m then total=total+tonumber(m)*60;found=true end
    if sec then total=total+tonumber(sec);found=true end
    return found and total or nil
end
local scanner
local function tooltipLines(bag,slot)
    local lines={}
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local data=call(C_TooltipInfo.GetBagItem,bag,slot)
        if type(data)=='table' and type(data.lines)=='table' then
            for _,l in ipairs(data.lines) do local t=C.Text(l.leftText);if t then lines[#lines+1]=t end end
            return lines
        end
    end
    if not scanner then
        scanner=CreateFrame('GameTooltip','RedoubtTradeScanTip',nil,'GameTooltipTemplate')
    end
    scanner:SetOwner(WorldFrame or UIParent,'ANCHOR_NONE');scanner:ClearLines()
    if not pcall(scanner.SetBagItem,scanner,bag,slot) then return lines end
    for i=1,math.min(40,scanner:NumLines() or 0) do
        local fs=_G['RedoubtTradeScanTipTextLeft'..i];local t=fs and C.Text(fs:GetText())
        if t then lines[#lines+1]=t end
    end
    scanner:Hide()
    return lines
end
local function sessionFor(d,guid)
    if not guid then return end
    local best
    for _,s in pairs(d.lootSessions or {}) do if s.guid==guid and (not best or s.id>best.id) then best=s end end
    return best
end
local function itemName(link)
    local name=link and link:match('%[(.-)%]');return name or link or '?'
end
-- Each tradeable item in the bags with the seconds left on its trade timer.
function T.Scan(force)
    if not A.db or not A.Loot then return T.items end
    local now=GetTime and GetTime() or C.Now()
    if not force and T.scannedAt and now-T.scannedAt<5 then return T.items end
    T.scannedAt=now
    local d=A.Data();local list={}
    local ignored=O.Profile().tradeIgnored or {}
    for _,item in ipairs((A.Loot.Bags())) do
        local lines=tooltipLines(item.bag,item.slot)
        for _,l in ipairs(lines) do
            local rest=l:match(tradePattern())
            if rest then
                local seconds=T.ParseDuration(rest)
                local s=sessionFor(d,item.guid)
                list[#list+1]={link=item.link,name=itemName(item.link),bag=item.bag,slot=item.slot,guid=item.guid,
                    seconds=seconds,raw=rest,expires=seconds and now+seconds,session=s,ignored=item.guid and ignored[item.guid] or false}
                break
            end
        end
    end
    table.sort(list,function(a,b) return (a.seconds or 1e9)<(b.seconds or 1e9) end)
    T.items=list
    return list
end
local function state(e)
    local s=e.session
    if not s then return 'no loot session' end
    if s.status=='awarded' then return (s.deliveredAt and 'traded: ' or 'TRADE TO: ')..C.CharacterLabel(s.winner or '?') end
    if s.status=='pending' or s.status=='review' then return 'waiting for a winner' end
    if s.status=='bidding' then return 'bidding' end
    if s.status=='undone' then return 'award undone' end
    return tostring(s.status or '?')
end
T.State=state
local function left(e)
    if not e.seconds then return e.raw or '?' end
    local now=GetTime and GetTime() or C.Now()
    local sec=math.max(0,math.floor((e.expires or now)-now))
    return ('%d:%02d'):format(math.floor(sec/3600),math.floor(sec%3600/60))..' h'
end
T.Left=left
function T.Lines(list)
    list=list or T.items;local lines={}
    lines[1]=('Tradeable loot in your bags: %d'):format(#list)
    if #list>0 then lines[2]=O.LPad('Left',9)..'  '..O.Pad('Status',34)..'Item' end
    if #list==0 then lines[2]='  Nothing with a trade timer. (The timer is read from the item tooltip.)' end
    for _,e in ipairs(list) do
        lines[#lines+1]=('  %s  %s%s%s'):format(O.LPad(left(e),7),O.Pad(state(e),34),e.name,e.ignored and '   [ignored]' or '')
    end
    return lines
end
-- Items that still need a decision: no session, waiting, or awarded but not traded.
-- Items without a session warn only a master looter (this session), so raiders
-- are not warned about their own loot.
local function needsAction(e)
    if e.ignored then return false end
    local s=e.session
    if not s then return T.wasML==true end
    return s.status=='pending' or s.status=='review' or s.status=='bidding' or (s.status=='awarded' and not s.deliveredAt)
end
function T.Check()
    if not A.db then return end
    if A.Loot.MasterUnit and A.Loot.MasterUnit() and A.Loot.IsML() then T.wasML=true end
    local list=T.Scan(false)
    local now=GetTime and GetTime() or C.Now()
    for _,e in ipairs(list) do
        if e.seconds and needsAction(e) then
            local minutes=(e.expires-now)/60
            for _,limit in ipairs(WARN) do
                local key=(e.guid or e.link)..':'..limit
                if minutes<=limit and minutes>limit-5 and not T.warned[key] then
                    T.warned[key]=true
                    local text=('Trade window: %s can be traded for only %d more minutes (%s).'):format(e.link or e.name,math.max(1,math.floor(minutes)),state(e))
                    A.Print(text)
                    if RaidNotice_AddMessage and RaidWarningFrame then
                        pcall(RaidNotice_AddMessage,RaidWarningFrame,text,ChatTypeInfo and ChatTypeInfo.RAID_WARNING or {r=1,g=.3,b=.1})
                    end
                    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound,SOUNDKIT.RAID_WARNING) end
                    break
                end
            end
        end
    end
    if A.ToolsUI and A.ToolsUI.tab=='trade' then A.ToolsUI.Refresh() end
end
function T.IgnoreListed()
    local p=O.Profile();p.tradeIgnored=p.tradeIgnored or {};local n=0
    for _,e in ipairs(T.items) do if e.guid and not e.ignored then p.tradeIgnored[e.guid]=true;e.ignored=true;n=n+1 end end
    return n
end
function T.ResetIgnored() O.Profile().tradeIgnored={};for _,e in ipairs(T.items) do e.ignored=false end end
function T.Init()
    if T.frame then return end
    local f=CreateFrame('Frame');T.frame=f
    pcall(f.RegisterEvent,f,'BAG_UPDATE_DELAYED');pcall(f.RegisterEvent,f,'PLAYER_ENTERING_WORLD')
    f:SetScript('OnEvent',function() T.dirty=true end)
    local elapsed=0
    f:SetScript('OnUpdate',function(_,dt)
        elapsed=elapsed+dt
        -- Full scan once a minute, or five seconds after the bags changed.
        if elapsed>=60 or (T.dirty and elapsed>=5) then
            elapsed=0;T.dirty=false
            local ok,err=pcall(T.Check);if not ok then A.Print('Trade window: '..tostring(err)) end
        end
    end)
end
