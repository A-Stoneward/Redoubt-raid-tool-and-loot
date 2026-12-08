local _,A=...
local R={};A.BuffAlert=R
local B,C,N=A.Buffs,A.Compat,A.Monitor
local peers={}
local advertised,lastSend
local frame
local slots={}
local ICON_PX,GAP_PX=32,2

local function token(id,stamp)
    return string.format('%.0f',id)..';'..tostring(stamp)
end
local function rosterUnit(key)
    for _,unit in ipairs(N.Units()) do
        if C.FullNameKey(C.Identity(unit))==key then return unit end
    end
end
function R.Receive(message,sender)
    local mode,id,stamp=message:match('^S;([01]);(%d+);(%d+)$')
    if not mode or #id>16 or #stamp>12 or tonumber(id)<1 then return end
    local key=C.FullNameKey(sender)
    if not key or key==C.FullNameKey(C.Identity('player')) or not rosterUnit(key) then return end
    local value=token(tonumber(id),tonumber(stamp))
    if mode=='1' then peers[key]={id=tonumber(id),value=value,at=N.Now()}
    elseif peers[key] and peers[key].value==value then peers[key]=nil end
end
local function send(mode,value)
    local fn=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if B.registered and fn then pcall(fn,B.prefix,'S;'..mode..';'..value,'RAID') end
end
-- Guild-wide activeRaid alone is not evidence that this player's group is running it.
-- The session owner advertises only to the actual raid. Repetition covers joins/reloads.
function R.Resend() lastSend=nil end
function R.Session(channel)
    if channel~='RAID' then
        advertised,lastSend=nil,nil
        if next(peers) then peers={} end
        return
    end
    local db=A.Data()
    local id=db.activeRaid
    local raid=id and db.raids[id]
    local own=C.FullNameKey(C.Identity('player'))
    local current=raid and not raid.finish and own and C.FullNameKey(raid.owner)==own and token(id,raid.start) or nil
    local now=N.Now()
    if advertised~=current then
        if advertised then send('0',advertised) end
        advertised,lastSend=current,nil
    end
    if current then
        if not lastSend then send('1',current);lastSend=now end
        return own..';'..current
    end
    if raid and not raid.finish and raid.owner then
        local key=C.FullNameKey(raid.owner);local unit=rosterUnit(key)
        if unit and UnitIsConnected(unit) then return key..';'..token(id,raid.start) end
    end
    local selected
    for key,p in pairs(peers) do
        local known=db.raids[p.id]
        local same=known and C.FullNameKey(known.owner)==key and token(p.id,known.start)==p.value
        local unit=rosterUnit(key)
        local offline=same and id==p.id and unit and UnitIsConnected(unit)==false
        if not unit or (same and known.finish) or offline then peers[key]=nil
        else
            local candidate=key..';'..p.value
            if not selected or candidate<selected then selected=candidate end
        end
    end
    return selected
end

function R.Hide()
    if frame and frame:IsShown() then frame:Hide() end
end
function R.IsEnabled()
    return not (A.db and A.db.ui and A.db.ui.showMissing==false)
end
function R.SetEnabled(on)
    if not A.db then return end
    A.db.ui.showMissing=not not on
    if on then B.Share() else R.Hide() end
end
local function iconFor(c)
    local kind,id
    if c.link then kind,id=c.link:match('^(%a+):(%d+)$');id=tonumber(id) end
    local spell=c.spell or (kind=='spell' and id)
    if spell then
        local fn=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
        if fn then
            local ok,texture=pcall(fn,spell)
            if ok and not (issecretvalue and issecretvalue(texture)) and texture then return texture end
        end
    end
    if c.icon then return c.icon end
    if kind=='item' then
        local fn=C_Item and C_Item.GetItemIconByID or GetItemIcon
        if fn then
            local ok,texture=pcall(fn,id)
            if ok and not (issecretvalue and issecretvalue(texture)) and texture then return texture end
        end
        local get=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if get then
            local ok,_,_,_,_,texture=pcall(get,id)
            if ok and not (issecretvalue and issecretvalue(texture)) then return texture end
        end
    end
end
function R.ShowMissing(choices)
    local count=#choices
    if count==0 or not R.IsEnabled() then R.Hide();return end
    if not frame then
        frame=CreateFrame('Frame',nil,UIParent)
        frame:SetFrameStrata('HIGH');frame:EnableMouse(false)
        frame:SetPoint('TOPLEFT',UIParent,'TOPLEFT',0,0)
    end
    local _,height
    if GetPhysicalScreenSize then _,height=GetPhysicalScreenSize() end
    local px=(height and height>0) and UIParent:GetHeight()/height or 1/UIParent:GetEffectiveScale()
    if frame.count~=count or frame.pixel~=px then
        frame:SetSize((count*(ICON_PX+GAP_PX)-GAP_PX)*px,ICON_PX*px)
    end
    for i,c in ipairs(choices) do
        local art=slots[i]
        if not art then art=frame:CreateTexture(nil,'ARTWORK');slots[i]=art end
        if art.pixel~=px then
            art:ClearAllPoints();art:SetPoint('TOPLEFT',frame,'TOPLEFT',(i-1)*(ICON_PX+GAP_PX)*px,0)
            art:SetSize(ICON_PX*px,ICON_PX*px);art.pixel=px
        end
        local texture=iconFor(c) or 'Interface\\Icons\\INV_Misc_QuestionMark'
        if art.icon~=texture then art:SetTexture(texture);art.icon=texture end
        art:Show()
    end
    for i=count+1,frame.count or 0 do slots[i]:Hide() end
    frame.count,frame.pixel=count,px
    if not frame:IsShown() then frame:Show() end
end
