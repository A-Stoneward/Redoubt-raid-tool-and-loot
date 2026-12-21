local _,A=...
-- "Tools" page of the main window: one sub-tab per officer tool. Loaded before
-- UI.lua so the navigation entry exists when the window is built; the page
-- itself is built by UI.lua through the navigation entry's build function.
local T={tab='standby',statsDays=nil,auditDays=30,discord=nil};A.ToolsUI=T
local O=A.OfficerTools
function T.ProfileChanged()
    T.discord,T.discordIndex=nil,nil
    for _,key in ipairs({'output','standbyEdit','inviteEdit','keywordEdit','pctEdit'}) do
        local edit=T[key]
        if edit then edit:ClearFocus();edit:SetText('') end
    end
    if T.statsNote then T.statsNote:SetText('') end
end
if A.Skin then -- absent in the headless simulator
    local nav=A.Skin.layout.navigation
    local at=#nav+1;for i,item in ipairs(nav) do if item.id=='Export' then at=i;break end end
    A.Skin.sidebarIconPaths=A.Skin.sidebarIconPaths or {};A.Skin.sidebarIconPaths.Tools='Interface\\Icons\\INV_Misc_Note_01'
    table.insert(nav,at,{id='Tools',title='Officer tools',caption='Tools',build=function(f,L,U) return T.Build(f,L,U) end})
end
local TABS={{'standby','Standby'},{'ready','Readiness'},{'trade','Trade timer'},{'deaths','Deaths'},{'stats','Season stats'},{'audit','Audit'},{'invite','Invites'}}
local function setText(lines)
    if not T.output then return end
    T.output:SetText(type(lines)=='table' and table.concat(lines,'\n') or tostring(lines or ''))
    T.output:SetCursorPosition(0)
end
function T.Select(id)
    T.tab=id
    for _,t in ipairs(TABS) do
        local b=T.tabs[t[1]];b.active=t[1]==id
        b.bg:SetVertexColor(unpack(b.active and T.W.C.red or T.W.C.row))
        T.panels[t[1]]:SetShown(t[1]==id)
    end
    T.Refresh()
end
function T.Refresh()
    if not T.page or not T.page:IsVisible() then return end
    local ok,err=pcall(function()
        local d=A.Data();local id=T.tab
        if id=='standby' then
            local s=A.Standby.Config()
            T.autoButton.caption:SetText(s.auto and 'Automatic: on' or 'Automatic: off')
            if not T.pctEdit:HasFocus() then T.pctEdit:SetText(tostring(s.pct)) end
            setText(A.Standby.Lines())
        elseif id=='ready' then setText(A.Readiness.Lines())
        elseif id=='trade' then setText(A.TradeWindow.Lines())
        elseif id=='deaths' then setText(A.Deaths.Lines())
        elseif id=='stats' then
            if T.discord then
                setText(T.discord[T.discordIndex])
                T.statsNote:SetText(('Message %d/%d: Ctrl+A, Ctrl+C, paste, Next.'):format(T.discordIndex,#T.discord))
            else setText(A.Reports.SeasonText(d,T.statsDays));T.statsNote:SetText('') end
        elseif id=='audit' then setText(A.Reports.AuditText(d,T.auditDays))
        elseif id=='invite' then
            local s=A.Invites.Config()
            T.invToggle.caption:SetText(s.enabled and 'Whisper invites: ON' or 'Whisper invites: off')
            T.guildToggle.caption:SetText(s.guildOnly and 'Guild only' or 'Anyone')
            if not T.keywordEdit:HasFocus() then T.keywordEdit:SetText(s.keyword) end
            setText(A.Invites.Lines())
        end
    end)
    if not ok then setText('Error: '..tostring(err)) end
end
function T.ShowStats(days) T.statsDays=days;T.discord=nil;T.Select('stats') end
function T.ShowAudit(days) T.auditDays=days;T.Select('audit') end
function T.Build(f,L,U)
    local W=U.W;T.W=W;local S=A.Skin
    local width=L.width-L.contentX-22;local height=L.contentHeight
    local page=S.CreateSection(f,'Officer Tools',L.contentX,L.contentY,width,height,W.label);T.page=page
    -- Keep tool controls together in their own coordinate space under the full-size heading.
    local scale=1.65
    local body=CreateFrame('Frame',nil,page);body:SetScale(scale);body:SetPoint('TOPLEFT')
    width=width/scale;height=height/scale;body:SetSize(width,height)
    T.tabs={};T.panels={}
    local tw=math.floor((width-12-(#TABS-1)*4)/#TABS)
    for i,t in ipairs(TABS) do
        T.tabs[t[1]]=W.button(body,t[2],6+(i-1)*(tw+4),28,tw,22,function() T.discord=nil;T.Select(t[1]) end,false,11)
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
    local function btn(p,text,x,y,w,fn,accent) return W.button(p,text,x,y,w,22,function() A.Safe(fn) ;T.Refresh() end,accent,11) end
    -- Standby
    local p=T.panels.standby
    -- Row 1: names and list actions. Row 2: percent, automatic awards, manual award.
    T.standbyEdit=W.input(p,6,0,width-232,22,'')
    btn(p,'Add',width-220,0,60,function() local added,errors=A.Standby.Add(T.standbyEdit:GetText());T.standbyEdit:SetText('')
        for _,e in ipairs(errors) do A.Print('Standby: '..e) end;if #added>0 then A.Print('Standby: added '..table.concat(added,', ')..'.') end end,true)
    btn(p,'Remove',width-154,0,70,function() A.Print('Standby: removed '..A.Standby.Remove(T.standbyEdit:GetText())..'.');T.standbyEdit:SetText('') end)
    btn(p,'Clear list',width-78,0,72,function() A.Standby.Clear() end)
    W.label(p,'% of raid EP:',8,32,80,11,W.C.text)
    T.pctEdit=W.input(p,90,28,44,22,'100')
    T.pctEdit:SetScript('OnEnterPressed',function(self) self:ClearFocus();A.Safe(function() A.Print(A.Standby.SetPercent(self:GetText())) end);T.Refresh() end)
    btn(p,'Set',138,28,40,function() A.Print(A.Standby.SetPercent(T.pctEdit:GetText())) end)
    T.autoButton=btn(p,'Automatic: on',184,28,130,function() A.Print(A.Standby.SetAuto(not A.Standby.Config().auto)) end)
    btn(p,'Award now...',320,28,110,function()
        U.Dialog('Standby EP',{{'EP for every Main on the standby list','5'},{'Reason','Standby'}},function(v)
            A.Print(A.Standby.AwardManual(A.Data(),tonumber(v[1]),v[2]))
        end,'Mains who are in the raid are skipped. Each award is an ordinary manual EP entry.',2,'Award')
    end)
    W.label(p,'Names separated by commas.',436,32,width-442,10,W.C.muted)
    -- Readiness
    p=T.panels.ready
    W.label(p,'Asks every raider with addon 0.9.4+ for durability, free bag slots and consumables.',8,0,width-16,10,W.C.muted)
    btn(p,'Run check',6,20,110,function() A.Readiness.Request() end,true)
    btn(p,'Announce problems',122,20,140,function() A.Readiness.Announce() end)
    btn(p,'Blizzard ready check',268,20,150,function() if not A.Readiness.BlizzardReadyCheck() then A.Print('Ready check needs raid leader or assistant.') end end)
    -- Trade timer
    p=T.panels.trade
    W.label(p,'Loot in your bags that can still be traded. Warnings at 30, 15 and 5 minutes for items that still need a trade.',8,0,width-16,10,W.C.muted)
    btn(p,'Scan bags',6,20,110,function() A.TradeWindow.Scan(true) end,true)
    btn(p,'Ignore listed items',122,20,150,function() A.Print('Trade timer: '..A.TradeWindow.IgnoreListed()..' items will not warn.') end)
    btn(p,'Reset ignored',278,20,120,function() A.TradeWindow.ResetIgnored() end)
    -- Deaths
    p=T.panels.deaths
    W.label(p,'Deaths from the pull to the kill pre-check "Death" in the Boss Kill assessment. Review before Confirm.',8,0,width-16,10,W.C.muted)
    btn(p,'Refresh',6,20,110,function() end)
    -- Season stats
    p=T.panels.stats
    W.label(p,'Attendance, kills, items and EP per Main from the local history.',8,0,width-16,10,W.C.muted)
    btn(p,'Whole season',6,20,110,function() T.statsDays=nil;T.discord=nil end,true)
    btn(p,'Last 28 days',122,20,110,function() T.statsDays=28;T.discord=nil end)
    btn(p,'Discord messages',238,20,130,function() T.discord=A.Reports.SeasonDiscord(A.Data(),T.statsDays);T.discordIndex=1 end)
    btn(p,'Next message',374,20,110,function()
        if not T.discord then T.discord=A.Reports.SeasonDiscord(A.Data(),T.statsDays);T.discordIndex=1
        else T.discordIndex=T.discordIndex%#T.discord+1 end
    end)
    T.statsNote=W.label(p,'',490,24,width-496,10,W.C.gold)
    -- Audit
    p=T.panels.audit
    W.label(p,'Manual EP/GP changes, standby awards, undone loot, decay and GP minimum corrections, newest first.',8,0,width-16,10,W.C.muted)
    btn(p,'Last 7 days',6,20,100,function() T.auditDays=7 end)
    btn(p,'Last 30 days',112,20,100,function() T.auditDays=30 end,true)
    btn(p,'Whole season',218,20,110,function() T.auditDays=nil end)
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
    -- Live views refresh every two seconds while visible (timers, answers, log).
    local elapsed=0
    page:SetScript('OnUpdate',function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=2 then elapsed=0
            if (T.tab=='trade' or T.tab=='ready' or T.tab=='invite') and not (T.output:HasFocus()) then T.Refresh() end
        end
    end)
    return page
end
