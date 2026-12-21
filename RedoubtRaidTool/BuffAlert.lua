local _,A=...
local R={};A.BuffAlert=R
local B,C,N=A.Buffs,A.Compat,A.Monitor
local peers={}
local advertised,lastSend
local frame
local slots={}
local ICON_PX,GAP_PX=32,2
R.MinIconSize,R.MaxIconSize=16,64
local editing,dragging,live
local preview={{icon=134829},{icon=134831},{icon=134824},{icon=134838}}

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
    live=nil
    if not editing and frame and frame:IsShown() then frame:Hide() end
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
    if not c.preferItem then
        if spell then
            local fn=C_Spell and C_Spell.GetSpellTexture or GetSpellTexture
            if fn then
                local ok,texture=pcall(fn,spell)
                if ok and not (issecretvalue and issecretvalue(texture)) and texture then return texture end
            end
        end
        if c.icon then return c.icon end
    end
    if kind=='item' then
        local fn=C_Item and C_Item.GetItemIconByID or GetItemIcon
        if fn then
            local ok,texture=pcall(fn,id)
            if ok and not (issecretvalue and issecretvalue(texture)) and texture then return texture end
        end
        local get=C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if get then
            local ok,_,_,_,_,texture=pcall(get,id)
            if ok and not (issecretvalue and issecretvalue(texture)) and texture then return texture end
        end
        if c.preferItem then
            local _,_,_,texture=C.ItemDetails(c.link)
            return texture
        end
    end
end
local function size(value)
    return math.max(R.MinIconSize,math.min(R.MaxIconSize,math.floor((tonumber(value) or ICON_PX)+.5)))
end
function R.IconSize()
    return size(A.db.ui.missingIconSize)
end
local function place()
    local pos=A.db.ui.missingPosition
    local x,y=0,0
    if pos then
        x=math.max(0,math.min(pos.x*UIParent:GetWidth(),UIParent:GetWidth()-frame:GetWidth()))
        y=math.max(0,math.min(pos.y*UIParent:GetHeight(),UIParent:GetHeight()-frame:GetHeight()))
    end
    frame:ClearAllPoints()
    frame:SetPoint('TOPLEFT',UIParent,'TOPLEFT',x,-y)
end
local function stopDrag()
    if not dragging then return end
    dragging=false;frame:StopMovingOrSizing()
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    if w>0 and h>0 then
        A.db.ui.missingPosition={x=frame:GetLeft()/w,y=(h-frame:GetTop())/h}
    end
    place()
end
local function draw()
    if dragging then return end
    local choices=editing and preview or live
    if not choices then R.Hide();return end
    if not frame then
        frame=CreateFrame('Frame',nil,UIParent)
        frame:SetMovable(true);frame:SetClampedToScreen(true)
        frame:RegisterForDrag('LeftButton')
        frame:SetScript('OnDragStart',function(self)
            if editing then self:StartMoving();dragging=true end
        end)
        frame:SetScript('OnDragStop',stopDrag)
    end
    local count=#choices
    local _,height
    if GetPhysicalScreenSize then _,height=GetPhysicalScreenSize() end
    local px=(height and height>0) and UIParent:GetHeight()/height or 1/UIParent:GetEffectiveScale()
    local edge=R.IconSize()*px
    local step=edge+GAP_PX*px
    local w,h=UIParent:GetWidth(),UIParent:GetHeight()
    local cols=math.max(1,math.min(count,math.floor((w+GAP_PX*px)/step)))
    if frame.count~=count or frame.edge~=edge or frame.step~=step or frame.screenWidth~=w or frame.screenHeight~=h or frame.editing~=editing then
        frame:EnableMouse(not not editing);frame:SetFrameStrata(editing and 'FULLSCREEN_DIALOG' or 'HIGH')
        frame:SetSize((cols-1)*step+edge,math.floor((count-1)/cols)*step+edge)
        place()
        frame.edge,frame.step,frame.screenWidth,frame.screenHeight,frame.editing=edge,step,w,h,editing
    end
    for i,c in ipairs(choices) do
        local art=slots[i]
        if not art then art=frame:CreateTexture(nil,'ARTWORK');slots[i]=art end
        if art.edge~=edge or art.step~=step or art.cols~=cols then
            art:ClearAllPoints()
            art:SetPoint('TOPLEFT',frame,'TOPLEFT',((i-1)%cols)*step,-math.floor((i-1)/cols)*step)
            art:SetSize(edge,edge);art.edge,art.step,art.cols=edge,step,cols
        end
        local texture=iconFor(c) or 'Interface\\Icons\\INV_Misc_QuestionMark'
        if art.icon~=texture then art:SetTexture(texture);art.icon=texture end
        art:Show()
    end
    for i=count+1,frame.count or 0 do slots[i]:Hide() end
    frame.count=count
    if not frame:IsShown() then frame:Show() end
end
function R.ShowMissing(choices)
    if #choices==0 or not R.IsEnabled() then R.Hide();return end
    live=choices
    if not editing then draw() end
end
function R.SetIconSize(value)
    A.db.ui.missingIconSize=size(value)
    draw()
end
function R.Editing() return editing end
function R.SetEditing(on)
    if not on then stopDrag() end
    editing=not not on
    if frame and not editing then frame:EnableMouse(false);frame.editing=nil end
    draw()
end
function R.ResetLayout()
    stopDrag()
    A.db.ui.missingPosition=nil;A.db.ui.missingIconSize=nil
    if frame then frame.screenWidth=nil end
    draw()
end
