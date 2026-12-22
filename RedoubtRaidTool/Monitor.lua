local _,A=...
local N={prefix='RRT_MON1',peers={},clock=0};A.Monitor=N
local C=A.Compat
local rebirthRanks={26994,20748,20747,20742,20739,20484}
local function public(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end
local function call(fn,...)
    if not fn then return nil end
    local ok,value=pcall(fn,...);if ok then return public(value) end
end
function N.Now() return GetTime and GetTime() or N.clock end
function N.Channel()
    if call(IsInRaid) then return 'RAID' end
    if call(IsInGroup) or (call(GetNumSubgroupMembers) or 0)>0 then return 'PARTY' end
end
function N.Units()
    local units={}
    if call(IsInRaid) then
        for i=1,math.min(40,call(GetNumGroupMembers) or 0) do units[#units+1]='raid'..i end
    else
        units[1]='player'
        for i=1,math.min(4,call(GetNumSubgroupMembers) or 0) do units[#units+1]='party'..i end
    end
    return units
end
local function classOf(unit)
    if not UnitClass then return nil end
    local ok,label,token,id=pcall(UnitClass,unit)
    if ok then return C.ClassToken(token,label,id) end
end
-- Keep full first name + surname on Forever, or name + realm on Classic.
function N.Key(name) return C.FullNameKey(name) end
local function knows(id)
    local checked=false
    local function try(fn,...)
        local v=call(fn,...)
        if v==true or v==1 then return true end
        if v==false or v==0 then checked=true end
    end
    if try(IsPlayerSpell,id) or try(IsSpellKnown,id) or try(C_SpellBook and C_SpellBook.IsSpellKnown,id)
        or try(C_SpellBook and C_SpellBook.IsSpellInSpellBook,id,Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0) then return true end
    if checked then return false end
end
local function learnedRank()
    local checked=false
    for _,id in ipairs(rebirthRanks) do local v=knows(id);if v then return id elseif v==false then checked=true end end
    return nil,checked
end
function N.LocalCooldown()
    if classOf('player')~='DRUID' then return nil end
    local spell,checked=learnedRank()
    if not spell then return {state=checked and 'UNLEARNED' or 'UNKNOWN',remaining=0} end
    local start,duration,enabled,rate,onGCD
    local info=call(C_Spell and C_Spell.GetSpellCooldown,spell)
    if type(info)=='table' then
        start,duration,enabled,rate,onGCD=public(info.startTime),public(info.duration),public(info.isEnabled),public(info.modRate),public(info.isOnGCD)
    end
    if (type(start)~='number' or type(duration)~='number') and GetSpellCooldown then
        local ok,s,d,e,r=pcall(GetSpellCooldown,spell)
        if ok then start,duration,enabled,rate=public(s),public(d),public(e),public(r) end
    end
    if type(start)~='number' or type(duration)~='number' or enabled==false or enabled==0 then return {state='UNKNOWN',remaining=0} end
    rate=type(rate)=='number' and rate>0 and rate or 1
    local remaining=math.max(0,start+duration/rate-N.Now())
    if duration<=1.5 or (onGCD==true and duration<=2) or remaining==0 then return {state='READY',remaining=0} end
    return {state='CD',remaining=math.ceil(remaining)}
end
function N.Snapshot()
    local healers,druids={},{}
    local current={};local playerKey=N.Key(C.Identity('player'))
    for _,unit in ipairs(N.Units()) do
        local name=C.Identity(unit);local class=classOf(unit)
        if name and class then
            local key=N.Key(name);current[key]=true
            local role=C.Text(call(UnitGroupRolesAssigned,unit))
            local row={unit=unit,name=name,class=class,online=call(UnitIsConnected,unit),dead=call(UnitIsDeadOrGhost,unit)}
            if role=='HEALER' then healers[#healers+1]=row end
            if class=='DRUID' then
                if key==playerKey then row.cooldown=N.LocalCooldown()
                else
                    local peer=N.peers[key]
                    if peer and (not peer.guid or peer.guid==C.UnitGUID(unit)) and N.Now()-peer.received<=(peer.slow and 100 or 18) and row.online~=false then
                        row.cooldown={state=peer.state,remaining=math.max(0,math.ceil(peer.expires-N.Now()))}
                        -- A fresh peer packet must confirm readiness after a countdown.
                        if peer.state=='CD' and row.cooldown.remaining==0 then row.cooldown.state='UNKNOWN' end
                    end
                end
                druids[#druids+1]=row
            end
        end
    end
    for key in pairs(N.peers) do if not current[key] then N.peers[key]=nil end end
    local function order(a,b) return a.name<b.name end
    table.sort(healers,order);table.sort(druids,order)
    return healers,druids
end
function N.Receive(prefix,message,channel,sender)
    if C.Text(prefix)~=N.prefix then return end
    message,channel,sender=C.Text(message),C.Text(channel),C.Text(sender)
    local expected=N.Channel()
    if not expected or not message or #message>64 or not sender or channel~=expected then return end
    local state,seconds=message:match('^1;([A-Z]+);(%d+)$');seconds=tonumber(seconds)
    if not seconds or seconds>7200 or not ({READY=true,CD=true,UNKNOWN=true,UNLEARNED=true})[state] then return end
    if state~='CD' and seconds~=0 then return end
    local rows={}
    for _,unit in ipairs(N.Units()) do
        rows[#rows+1]={name=C.Identity(unit),unit=unit,guid=C.UnitGUID(unit)}
    end
    local who=C.ChatMember(sender,rows)
    if who and A.Sync.GuildPeer(who.name) and classOf(who.unit)=='DRUID' then
        N.peers[N.Key(who.name)]={state=state,expires=N.Now()+seconds,received=N.Now(),slow=A.Versions.Compact(who.name),guid=who.guid}
    end
end
local function quietGroup()
    for _,unit in ipairs(N.Units()) do
        local name=C.Identity(unit)
        if name and A.Sync.GuildPeer(name) and (N.Key(name)~=N.Key(C.Actor()) and not A.Versions.Compact(name)) then return false end
    end
    return true
end
function N.Share()
    if not N.registered then return end
    local channel=N.Channel();if not channel then N.peers={};return end
    local cooldown=N.LocalCooldown();if not cooldown then return end
    local now=N.Now();local state=cooldown.state
    if N.lastSend and now-N.lastSend<1 then return end
    if N.lastSend and N.lastState==state and (state~='CD' or math.abs((N.lastExpiry or 0)-now-cooldown.remaining)<2) then
        if now-N.lastSend<5 then return end
        if N.slow==nil then N.slow=quietGroup() end
        if N.slow and now-N.lastSend<45 then return end
    end
    local send=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not send then return end
    -- Only this client's readable Rebirth status is sent; no mana, EP or GP.
    local ok,res=pcall(send,N.prefix,'1;'..state..';'..cooldown.remaining,channel)
    if ok and not (issecretvalue and issecretvalue(res)) and (res==nil or res==true or res==0) then N.lastSend=now;N.lastState=state;N.lastExpiry=now+cooldown.remaining end
end
function N.Init()
    if N.frame then return end
    local register=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then local ok,result=pcall(register,N.prefix);N.registered=ok and not (issecretvalue and issecretvalue(result)) and (result==nil or result==true or result==0) end
    local f=CreateFrame('Frame');N.frame=f
    f:RegisterEvent('CHAT_MSG_ADDON');f:RegisterEvent('GROUP_ROSTER_UPDATE')
    f:SetScript('OnEvent',function(_,event,...)
        if event=='CHAT_MSG_ADDON' then N.Receive(...)
        else
            local channel=N.Channel();if channel~=N.lastChannel then N.peers={} end
            N.lastChannel=channel;N.lastSend=nil;N.slow=nil
        end
    end)
    local elapsedTotal=0
    f:SetScript('OnUpdate',function(_,elapsed)
        N.clock=N.clock+elapsed;elapsedTotal=elapsedTotal+elapsed
        if elapsedTotal<.5 or not A.db then return end
        elapsedTotal=0;N.Share()
        if A.UI and A.UI.monitorFrame and A.UI.monitorFrame:IsShown() then A.UI.RefreshMonitor() end
    end)
end
function N.PaintMana(row,member)
    row.bar:SetMinMaxValues(0,100);row.bar:SetValue(0)
    if member.online==false then row.value:SetText('Offline');return 0 end
    if member.dead then row.value:SetText('Dead');return 0 end
    if not UnitPower or not UnitPowerMax then row.value:SetText('Unknown');return end
    local ok,current=pcall(UnitPower,member.unit,0);local okMax,maximum=pcall(UnitPowerMax,member.unit,0)
    if not ok or not okMax then row.value:SetText('Unknown');return end
    if issecretvalue and (issecretvalue(current) or issecretvalue(maximum)) then
        -- Let the game scale restricted mana. Only pass the result to display
        -- widgets, never include it in the Lua aggregate or a saved variable.
        if UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
            local okPct,pct=pcall(UnitPowerPercent,member.unit,0,false,CurveConstants.ScaleTo100)
            if okPct and (issecretvalue(pct) or type(pct)=='number') then
                if pcall(row.value.SetFormattedText,row.value,'%.0f%%',pct) then
                    if pcall(row.bar.SetValue,row.bar,pct) then return end
                end
            end
        end
        row.value:SetText('—')
        pcall(function() row.bar:SetMinMaxValues(0,maximum);row.bar:SetValue(current) end)
    elseif type(current)=='number' and type(maximum)=='number' and maximum>0 then
        local percent=math.max(0,math.min(100,current/maximum*100));row.bar:SetValue(percent);row.value:SetText(string.format('%.0f%%',percent));return percent
    else row.value:SetText('Unknown') end
end
