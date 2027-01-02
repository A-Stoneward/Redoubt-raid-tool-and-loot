local _,A=...
-- "Tools" page of the main window: one sub-tab per officer tool. Loaded before
-- UI.lua so the navigation entry exists when the window is built; the page
-- itself is built by UI.lua through the navigation entry's build function.
local T={tab='ready'};A.ToolsUI=T
function T.ProfileChanged()
    for _,key in ipairs({'output','inviteEdit','keywordEdit'}) do
        local edit=T[key]
        if edit then edit:ClearFocus();edit:SetText('') end
    end
end
if A.Skin then -- absent in the headless simulator
    local nav=A.Skin.layout.navigation
    local at=#nav+1;for i,item in ipairs(nav) do if item.id=='Export' then at=i;break end end
    A.Skin.sidebarIconPaths=A.Skin.sidebarIconPaths or {};A.Skin.sidebarIconPaths.Tools='Interface\\Icons\\INV_Misc_Note_01'
    table.insert(nav,at,{id='Tools',title='Officer tools',caption='Tools',build=function(f,L,U) return T.Build(f,L,U) end})
end
local TABS={{'ready','Readiness'},{'invite','Invites'}}
local function setText(lines)
    if not T.output then return end
    T.output:SetText(type(lines)=='table' and table.concat(lines,'\n') or tostring(lines or ''))
    T.output:SetCursorPosition(0)
end
function T.Select(id)
    T.tab=id
    for _,t in ipairs(TABS) do
        A.Skin.SetButtonState(T.tabs[t[1]],t[1]==id)
        T.panels[t[1]]:SetShown(t[1]==id)
    end
    T.Refresh()
end
function T.Refresh()
    if not T.page or not T.page:IsVisible() then return end
    local ok,err=pcall(function()
        if T.tab=='ready' then setText(A.Readiness.Lines())
        elseif T.tab=='invite' then
            local s=A.Invites.Config()
            A.Skin.SetToggle(T.invToggle,s.enabled,'Whisper invites: ON','Whisper invites: off')
            A.Skin.SetToggle(T.guildToggle,s.guildOnly,'Guild only','Anyone')
            if not T.keywordEdit:HasFocus() then T.keywordEdit:SetText(s.keyword) end
            setText(A.Invites.Lines())
        end
    end)
    if not ok then setText('Error: '..tostring(err)) end
end
function T.Build(f,L,U)
    local W=U.W;local S=A.Skin
    local width=L.width-L.contentX-22;local height=L.contentHeight
    local page=S.CreateSection(f,'Officer Tools',L.contentX,L.contentY,width,height,W.label,nil,'Study');T.page=page
    -- Keep tool controls together in their own coordinate space under the full-size heading.
    local scale=1.65
    local body=CreateFrame('Frame',nil,page);body:SetScale(scale);body:SetPoint('TOPLEFT')
    width=width/scale;height=height/scale;body:SetSize(width,height)
    T.tabs={};T.panels={}
    local tw=math.floor((width-12-(#TABS-1)*4)/#TABS)
    for i,t in ipairs(TABS) do
        T.tabs[t[1]]=W.button(body,t[2],6+(i-1)*(tw+4),28,tw,22,function() T.Select(t[1]) end,false,11)
        local p=CreateFrame('Frame',nil,body);p:SetPoint('TOPLEFT',0,-56);p:SetSize(width,height-56);p:Hide();T.panels[t[1]]=p
    end
    -- One shared, copyable output box; each panel only holds its controls.
    local controls=56 -- height of the controls area inside each panel
    T.output=W.scrollText(body,6,56+controls,width-12,height-56-controls-6)
    T.output:SetMaxLetters(0)
    -- Tables are aligned with spaces, which needs a monospaced font (Source Code Pro, OFL).
    if not T.output:SetFont('Interface\\AddOns\\RedoubtRaidTool\\Media\\Fonts\\SourceCodePro-Regular.ttf',11,'') then
        T.output:SetFont('Fonts\\FRIZQT__.TTF',11,'')
    end
    local function btn(p,text,x,y,w,fn,accent) return W.button(p,text,x,y,w,22,function() A.Safe(fn);T.Refresh() end,accent,11) end
    -- Readiness
    local p=T.panels.ready
    W.label(p,'Asks every raider with addon 0.9.4+ for durability, free bag slots and consumables.',8,0,width-16,10,W.C.muted)
    btn(p,'Run check',6,20,110,function() A.Readiness.Request() end,true)
    btn(p,'Announce problems',122,20,140,function() A.Readiness.Announce() end)
    btn(p,'Blizzard ready check',268,20,150,function() if not A.Readiness.BlizzardReadyCheck() then A.Print('Ready check needs raid leader or assistant.') end end)
    -- Invites
    p=T.panels.invite
    W.label(p,'Whisper the keyword to get an invite. Bulk invites: online guild members with a main rank, or a typed list.',8,0,width-16,10,W.C.muted)
    T.invToggle=btn(p,'Whisper invites: off',6,20,150,function() local s=A.Invites.Config();A.Print(A.Invites.Command(s.enabled and 'off' or 'on')) end)
    W.label(p,'Keyword:',162,24,60,11,W.C.text)
    T.keywordEdit=W.input(p,218,20,60,22,'inv')
    T.keywordEdit:SetScript('OnEnterPressed',function(self) self:ClearFocus();A.Safe(function() A.Print(A.Invites.Command('keyword '..self:GetText())) end);T.Refresh() end)
    T.guildToggle=btn(p,'Guild only',284,20,90,function() local s=A.Invites.Config();A.Print(A.Invites.Command(s.guildOnly and 'guild off' or 'guild on')) end)
    btn(p,'Invite guild raiders',380,20,140,function() A.Print(A.Invites.Command('raiders')) end,true)
    T.inviteEdit=W.input(p,526,20,width-610,22,'')
    btn(p,'Invite list',width-80,20,74,function() A.Print(A.Invites.Command(T.inviteEdit:GetText()));T.inviteEdit:SetText('') end)
    page.refresh=function() T.Refresh() end
    page:SetScript('OnShow',function() T.Select(T.tab) end)
    T.Select(T.tab)
    -- Refresh replies and the invite log while visible, without interrupting copying.
    local elapsed=0
    page:SetScript('OnUpdate',function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=2 then
            elapsed=0
            if not T.output:HasFocus() then T.Refresh() end
        end
    end)
    return page
end
