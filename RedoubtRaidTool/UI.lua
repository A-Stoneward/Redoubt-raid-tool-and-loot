local _,A=...
local U={view='Raid',offset=0,historyOffset=0,bossOffset=0,sort='prio',descending=true}; A.UI=U
local viewNames={}
for _,entry in ipairs(A.Skin.layout.navigation) do viewNames[entry.id]=entry.title end
local S=A.Skin; local L=S.layout
local WINDOW_HEIGHT=L.height
local WINDOW_WIDTH=L.width
local HISTORY_ROWS=18
local HISTORY_ROW_HEIGHT=34
local BOSS_COLUMNS,BOSS_ROWS,BOSS_SIZE=5,3,64
local BOSS_PAGE_SIZE=BOSS_COLUMNS*BOSS_ROWS
local BOSS_MATRIX_ROW_HEIGHT=28
local BOSS_MATRIX_VISIBLE_ROWS=20
local BOSS_MATRIX_VIEW_HEIGHT=BOSS_MATRIX_ROW_HEIGHT*BOSS_MATRIX_VISIBLE_ROWS
local PAGE_WIDTH=WINDOW_WIDTH-L.contentX-22
local C={bg={.092,.056,.034,1},panel={.135,.083,.051,1},row={.175,.108,.066,1},line={.34,.225,.135,1},red={.58,.19,.12,1},gold={.89,.70,.39,1},text={.96,.91,.81,1},muted={.77,.68,.55,1}}
C.heading={.97,.84,.64,1}
C.sorted={1,.75,.30,1}
local FONT='Fonts\\FRIZQT__.TTF'
local FONT_TITLE='Interface\\AddOns\\RedoubtRaidTool\\Media\\Fonts\\Cinzel-SemiBold.ttf'
local FONT_SECTION='Interface\\AddOns\\RedoubtRaidTool\\Media\\Fonts\\Cinzel-Medium.ttf'
local function typography(f,size,role)
    local face=(role=='title' and FONT_TITLE) or (role=='section' and FONT_SECTION) or FONT
    local flags=role=='title' and 'THICKOUTLINE' or (role=='helper' and '' or 'OUTLINE')
    if not f:SetFont(face,size,flags) then f:SetFont(FONT,size,flags) end
    f:SetShadowColor(0,0,0,.9); f:SetShadowOffset(role=='title' and 2 or 1,role=='title' and -2 or -1)
end
local function fill(parent,c)
    local t=parent:CreateTexture(nil,'BACKGROUND'); t:SetAllPoints()
    t:SetTexture('Interface\\Buttons\\WHITE8X8'); t:SetVertexColor(unpack(c)); return t
end
local function box(parent,x,y,w,h,color,art)
    local f=CreateFrame('Frame',nil,parent); f:SetSize(w,h); f:SetPoint('TOPLEFT',x,-y)
    if not color or color==C.panel then f.bg=S.CreateContentPanel(f,art).center
    else f.bg=fill(f,color) end
    return f
end
local function label(parent,text,x,y,w,size,color,role)
    local f=parent:CreateFontString(nil,'OVERLAY'); size=size or 14
    typography(f,size,role or (color==C.muted and 'helper' or 'body'))
    f:SetPoint('TOPLEFT',x,-y); f:SetWidth(w); f:SetHeight((size or 12)+8); f:SetJustifyH('LEFT'); f:SetWordWrap(false)
    f:SetTextColor(unpack(color or (role=='section' and C.gold or C.text))); f:SetText(text or ''); return f
end
function U.LootWarning(method)
    local f=U.lootWarning
    if not method then if f then f:Hide() end;return end
    if not f then
        f=CreateFrame('Frame',nil,UIParent);U.lootWarning=f
        f:SetFrameStrata('DIALOG');f:EnableMouse(false);f:SetSize(800,86);f:SetPoint('CENTER',0,125)
        if UIParent.GetWidth then f:SetScale(math.min(1,UIParent:GetWidth()/820)) end
        fill(f,{.12,0,0,.8})
        local warning=label(f,'WARNING: MASTER LOOTER IS NOT ENABLED!',0,6,800,29,{1,.15,.12,1})
        warning:SetJustifyH('CENTER')
        f.method=label(f,'',0,47,800,19);f.method:SetJustifyH('CENTER')
    end
    f.method:SetText('Current loot method: '..method);f:Show()
end
function U.MainWarning(names,stacked)
    local f=U.mainWarning
    if not names then if f then f:Hide() end;return end
    if not f then
        f=CreateFrame('Frame',nil,UIParent);U.mainWarning=f
        f:SetFrameStrata('DIALOG');f:EnableMouse(false);f:SetSize(800,86)
        if UIParent.GetWidth then f:SetScale(math.min(1,UIParent:GetWidth()/820)) end
        fill(f,{.12,0,0,.8})
        local title=label(f,'WARNING: MISSING MAIN!',0,6,800,29,{1,.15,.12,1})
        title:SetJustifyH('CENTER')
        f.names=label(f,'',14,47,772,19);f.names:SetJustifyH('CENTER')
        f.names:SetWordWrap(true);f.names:SetHeight(0)
    end
    f.names:SetText(names);f:SetHeight(61+math.max(25,f.names:GetStringHeight()))
    f:ClearAllPoints()
    if stacked and U.lootWarning then f:SetPoint('TOP',U.lootWarning,'BOTTOM',0,-6)
    else f:SetPoint('TOP',UIParent,'CENTER',0,168) end
    f:Show()
end
local function button(parent,text,x,y,w,h,fn,accent,size,raidTab)
    local b=CreateFrame('Button',nil,parent); b:SetSize(w,h or 30); b:SetPoint('TOPLEFT',x,-y)
    b.base=accent and C.red or C.row; b.bg=fill(b,b.base)
    local inset=w<50 and 2 or 10
    size=size or 16
    b.caption=label(b,text,inset,((h or 30)-size-8)/2,w-inset*2,size,{240/255,233/255,223/255,1})
    b.caption:SetJustifyH('CENTER'); b:SetScript('OnClick',fn)
    if raidTab then S.CreateRaidTab(b)
    elseif (h or 30)>=24 then S.CreateTab(b)
    else
        b:SetScript('OnEnter',function(self) self.bg:SetVertexColor(.31,.19,.115,1) end)
        b:SetScript('OnLeave',function(self) self.bg:SetVertexColor(unpack(self.active and C.red or self.base)) end)
    end
    return b
end
local function tableHeading(parent,x,y,w,h,columns)
    local head=CreateFrame('Frame',nil,parent)
    head:SetPoint('TOPLEFT',x,-y);head:SetSize(w,h)
    S.CreateRosterHeading(head,columns)
    return head
end
-- Slice the supplied art: borders, icons and live text scale independently.
local actionArt={
    StartRaid={icon={4,217,280,549},blank={4,560,144,820}},
    BreakTime={icon={288,217,569,521},blank={152,560,242,820}},
    RaidMonitor={icon={577,217,879,459},blank={250,560,360,800}},
    EndRaid={icon={887,217,1159,485},blank={368,560,558,840}},
}
local actionEdges={
    [1]={1167,217,1267,317},
    [2]={4,4,1797,104},
    [3]={1275,217,1375,317},
    [4]={1383,217,1483,541},
    [6]={1491,217,1591,541},
    [7]={1599,217,1699,317},
    [8]={4,110,1797,210},
    [9]={1707,217,1807,317},
}
local function imageButton(parent,asset,title,y,fn)
    local b=CreateFrame('Button',nil,parent); b:SetSize(L.utilityWidth-28,50); b:SetPoint('TOPLEFT',14,-y)
    local source=actionArt[asset];local path='Interface\\AddOns\\RedoubtRaidTool\\Media\\ActionAtlas.tga'
    local function piece(r,layer)
        local t=b:CreateTexture(nil,layer or 'BORDER');t:SetTexture(path)
        t:SetTexCoord(r[1]/2048,r[3]/2048,r[2]/1024,r[4]/1024);t:SetVertexColor(1,1,1,1);return t
    end
    local borderTint=({StartRaid={.62,.72,.34,1},BreakTime={.86,.62,.28,1},RaidMonitor={.62,.68,.58,1},EndRaid={.78,.69,.52,1}})[asset]
    local edge=8;local w,h=b:GetWidth(),b:GetHeight()
    b.art=piece(source.blank,'BACKGROUND');b.art:SetAllPoints()
    b.border={}
    local dx={0,edge,w-edge,w};local dy={0,edge,h-edge,h}
    for row=1,3 do for col=1,3 do if row~=2 or col~=2 then
        -- One shared bevel gives every color exactly the same frame geometry.
        local t=piece(actionEdges[(row-1)*3+col],'BORDER')
        t:SetDesaturated(true);t:SetVertexColor(unpack(borderTint))
        t:SetPoint('TOPLEFT',dx[col],-dy[row]);t:SetSize(dx[col+1]-dx[col],dy[row+1]-dy[row])
        b.border[#b.border+1]=t
    end end end
    local r=source.icon;local iw,ih=r[3]-r[1],r[4]-r[2];local scale=32/math.max(iw,ih)
    b.icon=piece(r,'ARTWORK');b.icon:SetSize(iw*scale,ih*scale);b.icon:SetPoint('CENTER',b,'LEFT',34,0)
    if asset=='RaidMonitor' then b.icon:SetDesaturated(true);b.icon:SetVertexColor(.78,.68,.49,1) end
    b.caption=label(b,title,62,11,w-80,20,C.text);b.caption:SetJustifyH('LEFT');b.actionTitle=title
    -- Fine inner bevel and restrained hover/press feedback, shared by all actions.
    b.innerLight=b:CreateTexture(nil,'ARTWORK');b.innerLight:SetTexture('Interface\\Buttons\\WHITE8X8')
    b.innerLight:SetPoint('TOPLEFT',10,-9);b.innerLight:SetSize(w-20,1);b.innerLight:SetVertexColor(unpack(borderTint));b.innerLight:SetAlpha(.35)
    b.innerShadow=b:CreateTexture(nil,'ARTWORK');b.innerShadow:SetTexture('Interface\\Buttons\\WHITE8X8')
    b.innerShadow:SetPoint('BOTTOMLEFT',10,9);b.innerShadow:SetSize(w-20,1);b.innerShadow:SetVertexColor(0,0,0,.55)
    b.highlight=b:CreateTexture(nil,'ARTWORK');b.highlight:SetTexture('Interface\\Buttons\\WHITE8X8')
    b.highlight:SetPoint('TOPLEFT',9,-10);b.highlight:SetPoint('BOTTOMRIGHT',-9,10)
    b.highlight:SetVertexColor(borderTint[1],borderTint[2],borderTint[3],.10);b.highlight:Hide()
    local function release(self)
        self.art:SetVertexColor(1,1,1,1)
        self.caption:ClearAllPoints();self.caption:SetPoint('TOPLEFT',62,-11)
    end
    b:SetScript('OnEnter',function(self) self.highlight:Show();self.caption:SetTextColor(1,.96,.86,1) end)
    b:SetScript('OnLeave',function(self) self.highlight:Hide();self.caption:SetTextColor(unpack(C.text));release(self) end)
    b:SetScript('OnMouseDown',function(self) self.art:SetVertexColor(.7,.7,.7,1);self.caption:ClearAllPoints();self.caption:SetPoint('TOPLEFT',63,-12) end)
    b:SetScript('OnMouseUp',release)
    b:SetScript('OnHide',function(self) self.highlight:Hide();self.caption:SetTextColor(unpack(C.text));release(self) end)
    b:SetScript('OnClick',fn)
    return b
end
local function enabled(b,on)
    if on then b:Enable(); b:SetAlpha(1) else b:Disable(); b:SetAlpha(.35) end
end
local function input(parent,x,y,w,h,value,multi)
    local p=box(parent,x,y,w,h or 30,{.115,.07,.042,1})
    S.CreateInset(p)
    local e=CreateFrame('EditBox',nil,p); e:SetPoint('TOPLEFT',8,-5); e:SetPoint('BOTTOMRIGHT',-8,5)
    typography(e,14,'body'); e:SetAutoFocus(false); e:SetMaxLetters(200); e:SetMultiLine(multi or false)
    e:SetText(value or ''); e:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
    e:SetScript('OnEnterPressed',function(self) self:ClearFocus() end)
    return e,p
end
local function scrollText(parent,x,y,w,h)
    local p=box(parent,x,y,w,h,C.panel)
    p.bg:SetAlpha(.48)
    local s=CreateFrame('ScrollFrame',nil,p,'UIPanelScrollFrameTemplate'); s:SetPoint('TOPLEFT',12,-12); s:SetPoint('BOTTOMRIGHT',-30,12)
    local e=CreateFrame('EditBox',nil,s); e:SetMultiLine(true); e:SetAutoFocus(false); typography(e,14,'body')
    e:SetWidth(w-50); e:SetHeight(h-24); e:SetMaxLetters(0); e:SetScript('OnEscapePressed',function(self) self:ClearFocus() end)
    e:SetScript('OnTextChanged',function(self) s:UpdateScrollChildRect() end)
    e:SetScript('OnCursorChanged',function(_,_,cy,_,ch)
        local top=s:GetVerticalScroll(); local pos=-cy
        if pos<top then s:SetVerticalScroll(math.max(0,pos)) elseif pos+ch>top+s:GetHeight() then s:SetVerticalScroll(pos+ch-s:GetHeight()) end
    end)
    s:SetScrollChild(e); return e,p,s
end
-- Shared widgets for pages built outside this file (ToolsUI.lua).
U.W={label=label,button=button,input=input,scrollText=scrollText,box=box,C=C}
local function count(t) local n=0; for _ in pairs(t or {}) do n=n+1 end; return n end
local function fmt(n) if n==math.huge then return 'INF' end; return string.format('%.2f',n):gsub('%.00$','') end
local charLabel=A.Compat.CharacterLabel
local function dateText(t) return date and date('%d.%m. %H:%M',t or 0) or tostring(t or 0) end
local function currentRaid() local d=A.Data(); if A.Group and A.Group.Detached and A.Group.Detached(d) then return end;return d.raids[d.activeRaid] or (d.lastRaid and d.raids[d.lastRaid] and d.raids[d.lastRaid].finish and d.raids[d.lastRaid]) end
local function dataCall(fn)
    return A.Safe(function() fn(A.Data(),A.Compat.Actor(),A.Compat.Now()) end)
end
function U.Status(s)
    A.Print(s)
end
function U.ToggleMonitor()
    if not U.monitorFrame then U.CreateMonitor() end
    local f=U.monitorFrame
    if f:IsShown() then f:Hide() else f:Show();U.RefreshMonitor() end
    return f:IsShown()
end
local MANA_ART='Interface\\AddOns\\RedoubtRaidTool\\Media\\HealerMana.tga'
local FLAT='Interface\\Buttons\\WHITE8X8'
-- Raid Monitor looks. Every style uses the same row parts, so the look can be
-- switched while the monitor is shown: right-click a heading or use Settings.
--   redoubt: the addon's own art, name beside the bar
--   elvui:   flat bars with one-pixel borders on a translucent panel
--   forever: the client's own art - skill-bar frame, unit-frame fill, power colour and fonts
local monitorStyles={
    redoubt={label='Redoubt',width=320,pad=4,header=26,row=22,spacing=0,section=14,bottom=14,
        icon=18,nameWidth=120,barHeight=18,
        titleFont=FONT_SECTION,titleSize=16,titleColor=C.gold,summaryColor=C.gold,
        font=FONT,size=12,flags='OUTLINE',barTexture=MANA_ART,mana={1,1,1,1},ready={.35,.9,.48,1}},
    elvui={label='ElvUI',width=176,pad=4,header=16,row=16,spacing=1,section=5,bottom=12,inBar=true,
        border={0,0,0,1},barBg={.1,.1,.1,1},panel={.06,.06,.06,.8},panelBorder={0,0,0,1},
        titleSize=10,titleColor={.09,.52,.82,1},summaryColor={1,1,1,1},
        font=FONT,size=10,flags='OUTLINE',barTexture=FLAT,mana={.31,.45,.63,1},ready={.2,.55,.25,1}},
    forever={label='WoW Forever',width=190,pad=2,header=17,row=18,spacing=0,section=6,bottom=12,inBar=true,
        icon=14,iconOutside=true,track={0,0,0,.6},nameColor={1,1,1,1},
        -- Source pixels of the three-slice frame: the art sits inside a padded 256 x 32 texture.
        frame={texture='Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder',width=256,height=32,left=2,right=255,top=6,bottom=25,cap=12,inset=2.5},
        titleSize=11,titleColor={1,.82,0,1},summaryColor={1,1,1,1},
        font=FONT,size=10,flags='',barTexture='Interface\\TargetingFrame\\UI-StatusBar',mana='client',ready={.1,.8,.1,1}},
}
local monitorStyleOrder={'redoubt','elvui','forever'}
local function monitorStyle()
    local key=A.db.ui.monitorStyle
    if not monitorStyles[key] then key='redoubt' end
    return monitorStyles[key],key
end
-- With ElvUI loaded, borrow its font and bar texture so the monitor follows the user's profile.
local function monitorMedia(s)
    local face,texture=s.font,s.barTexture
    if s==monitorStyles.elvui then
        local ok,media=pcall(function() return ElvUI[1].media end)
        if ok and type(media)=='table' then
            if type(media.normFont)=='string' then face=media.normFont end
            if type(media.normTex)=='string' then texture=media.normTex end
        end
    end
    return face,texture
end
local function monitorFont(t,face,size,flags)
    if not t:SetFont(face,size,flags) then t:SetFont(FONT,size,flags) end
    t:SetShadowColor(0,0,0,1);t:SetShadowOffset(1,-1)
end
-- A font must be set before any text is assigned.
local function monitorText(parent,justify)
    local t=parent:CreateFontString(nil,'OVERLAY');monitorFont(t,FONT,10,'')
    t:SetJustifyH(justify);t:SetWordWrap(false);return t
end
local function monitorEdges(owner,target)
    local list={}
    for i=1,4 do local t=owner:CreateTexture(nil,'BORDER');t:SetTexture(FLAT);list[i]=t end
    list[1]:SetPoint('TOPLEFT',target,'TOPLEFT',0,0);list[1]:SetPoint('TOPRIGHT',target,'TOPRIGHT',0,0);list[1]:SetHeight(1)
    list[2]:SetPoint('BOTTOMLEFT',target,'BOTTOMLEFT',0,0);list[2]:SetPoint('BOTTOMRIGHT',target,'BOTTOMRIGHT',0,0);list[2]:SetHeight(1)
    list[3]:SetPoint('TOPLEFT',target,'TOPLEFT',0,0);list[3]:SetPoint('BOTTOMLEFT',target,'BOTTOMLEFT',0,0);list[3]:SetWidth(1)
    list[4]:SetPoint('TOPRIGHT',target,'TOPRIGHT',0,0);list[4]:SetPoint('BOTTOMRIGHT',target,'BOTTOMRIGHT',0,0);list[4]:SetWidth(1)
    return list
end
local function paintEdges(list,color)
    for _,t in ipairs(list) do
        t:SetShown(color~=nil)
        if color then t:SetVertexColor(unpack(color)) end
    end
end
-- Explicitly keep every monitor frame below normal addon windows. Ordinary
-- Frames avoid the separate rendering pass of a ScrollFrame/scroll child.
local function monitorFrame(kind,parent)
    local f=CreateFrame(kind,nil,parent);f:SetFrameStrata('BACKGROUND');f:SetFrameLevel(parent:GetFrameLevel()+1)
    return f
end
local function saveMonitorPosition()
    local f=U.monitorFrame;local point,_,relativePoint,x,y=f:GetPoint()
    A.db.ui.monitorPosition={point=point,relativePoint=relativePoint,x=x,y=y}
end
local function monitorFitScale(requested)
    local f=U.monitorFrame
    local fit=math.min((UIParent:GetWidth()-24)/f:GetWidth(),(UIParent:GetHeight()-24)/f:GetHeight(),2)
    return math.min(fit,math.max(.5,requested))
end
local function setMonitorScale(scale)
    local f=U.monitorFrame;local old=f:GetScale()
    if old==scale then return end
    local point,parent,relativePoint,x,y=f:GetPoint()
    f:SetScale(scale)
    if point then f:ClearAllPoints();f:SetPoint(point,parent,relativePoint,x*old/scale,y*old/scale) end
end
local function monitorRow(column,i)
    local row=monitorFrame('Frame',column.panel)
    row.bg=row:CreateTexture(nil,'BACKGROUND');row.bg:SetTexture(FLAT)
    row.edges=monitorEdges(row,row.bg)
    row.track=row:CreateTexture(nil,'BORDER');row.track:SetTexture(FLAT)
    row.bar=monitorFrame('StatusBar',row);row.bar:SetMinMaxValues(0,100);row.bar:SetValue(0)
    -- Icon and text sit on their own frame above the bar, so they stay visible
    -- over the fill and when a style hides the bar.
    row.over=monitorFrame('Frame',row);row.over:SetAllPoints(row);row.over:SetFrameLevel(row.bar:GetFrameLevel()+1)
    row.icon=row.over:CreateTexture(nil,'ARTWORK')
    row.frame={};for n=1,3 do row.frame[n]=row.over:CreateTexture(nil,'BORDER') end
    row.name=monitorText(row.over,'LEFT');row.value=monitorText(row.over,'RIGHT')
    column.rows[i]=row;return row
end
-- The client's own mana colour, so the bar matches the unit frames of this game version.
local function manaColor(s)
    if s.mana~='client' then return unpack(s.mana) end
    local c=PowerBarColor and PowerBarColor.MANA
    if type(c)=='table' and type(c.r)=='number' then return c.r,c.g,c.b,1 end
    return 0,0,1,1
end
local function styleMonitorRow(row,i,w,s,mana)
    local face,texture=monitorMedia(s)
    local icon=s.icon or 0
    local textX,barX
    if not s.inBar then textX=icon>0 and icon+4 or 0;barX=textX+s.nameWidth+4
    elseif s.iconOutside then barX=icon+3;textX=barX+6
    else barX=0;textX=icon>0 and icon+5 or 4 end
    local barH=s.inBar and s.row or s.barHeight
    local showBar=mana or s.inBar or false
    local art=s.frame
    -- Flat frame from the outside in: border line, track, fill. A textured frame overlaps the fill instead.
    local inset=art and art.inset or (s.border and 1 or 0)
    row:ClearAllPoints();row:SetPoint('TOPLEFT',0,-(s.header+(i-1)*(s.row+s.spacing)));row:SetSize(w,s.row)
    row.bg:ClearAllPoints();row.bg:SetPoint('LEFT',barX,0);row.bg:SetSize(w-barX,barH)
    row.bg:SetShown(showBar and s.barBg~=nil)
    if s.barBg then row.bg:SetVertexColor(unpack(s.barBg)) end
    paintEdges(row.edges,showBar and s.border or nil)
    row.track:ClearAllPoints();row.track:SetPoint('LEFT',barX+inset,0);row.track:SetSize(w-barX-2*inset,barH-2*inset)
    row.track:SetShown(showBar and s.track~=nil)
    if s.track then row.track:SetVertexColor(unpack(s.track)) end
    row.bar:ClearAllPoints();row.bar:SetPoint('LEFT',barX+inset,0);row.bar:SetSize(w-barX-2*inset,barH-2*inset)
    row.bar:SetStatusBarTexture(texture);row.bar:SetShown(showBar)
    if mana then row.bar:SetStatusBarColor(manaColor(s));row.value:SetTextColor(unpack(C.text)) end
    for _,slice in ipairs(row.frame) do slice:SetShown(showBar and art~=nil) end
    if art and showBar then
        -- End caps keep their proportions; only the middle slice stretches with the bar.
        local scale=barH/(art.bottom-art.top);local cap=art.cap*scale
        local u1,u2,u3,u4=art.left/art.width,(art.left+art.cap)/art.width,(art.right-art.cap)/art.width,art.right/art.width
        local v1,v2=art.top/art.height,art.bottom/art.height
        local left,middle,right=row.frame[1],row.frame[2],row.frame[3]
        for _,slice in ipairs(row.frame) do slice:SetTexture(art.texture);slice:ClearAllPoints() end
        left:SetPoint('LEFT',row,'LEFT',barX,0);left:SetSize(cap,barH);left:SetTexCoord(u1,u2,v1,v2)
        middle:SetPoint('LEFT',row,'LEFT',barX+cap,0);middle:SetSize(w-barX-2*cap,barH);middle:SetTexCoord(u2,u3,v1,v2)
        right:SetPoint('RIGHT',row,'RIGHT',0,0);right:SetSize(cap,barH);right:SetTexCoord(u3,u4,v1,v2)
    end
    row.icon:ClearAllPoints();row.icon:SetPoint('LEFT',(s.inBar and not s.iconOutside) and 2 or 0,0);row.icon:SetSize(math.max(1,icon),math.max(1,icon))
    monitorFont(row.name,face,s.size,s.flags);monitorFont(row.value,face,s.size,s.flags)
    row.name:ClearAllPoints();row.name:SetPoint('LEFT',textX,0);row.name:SetWidth(s.inBar and w-textX-68 or s.nameWidth)
    row.value:ClearAllPoints();row.value:SetWidth(64)
    if showBar then row.value:SetPoint('RIGHT',-6,0);row.value:SetJustifyH('RIGHT')
    else row.value:SetPoint('LEFT',barX,0);row.value:SetJustifyH('LEFT') end
    row.styled=s
end
local function styleMonitorColumn(c,w,s)
    local face=monitorMedia(s);local x=s.inBar and 2 or 0
    monitorFont(c.title,s.titleFont or face,s.titleSize,s.flags);monitorFont(c.summary,face,s.titleSize,s.flags)
    c.title:SetTextColor(unpack(s.titleColor));c.summary:SetTextColor(unpack(s.summaryColor))
    c.title:ClearAllPoints();c.title:SetPoint('TOPLEFT',x,-1);c.title:SetSize(w-52,s.header-2)
    c.summary:ClearAllPoints();c.summary:SetPoint('TOPRIGHT',-x,-1);c.summary:SetSize(48,s.header-2)
end
function U.LayoutMonitor()
    local f=U.monitorFrame;if not f or not f.healers then return end
    local s=monitorStyle();local w=s.width-2*s.pad
    local function height(c) local n=c.count or 0;return s.header+n*s.row+math.max(0,n-1)*s.spacing end
    local healerHeight,druidHeight=height(f.healers),height(f.druids)
    f:SetSize(s.width,s.pad+healerHeight+s.section+druidHeight+s.bottom)
    if f.styled~=s then
        f.styled=s
        f.bg:SetShown(s.panel~=nil)
        if s.panel then f.bg:SetVertexColor(unpack(s.panel)) end
        paintEdges(f.edges,s.panelBorder)
        styleMonitorColumn(f.healers,w,s);styleMonitorColumn(f.druids,w,s)
        f.drag:SetSize(s.width,s.pad+s.header);f.druidDrag:SetSize(w,s.header)
    end
    local function place(c,y,h)
        c.panel:ClearAllPoints();c.panel:SetPoint('TOPLEFT',f,'TOPLEFT',s.pad,-y);c.panel:SetSize(w,h)
        for i,row in ipairs(c.rows) do if row.styled~=s then styleMonitorRow(row,i,w,s,c.mana) end end
    end
    place(f.healers,s.pad,healerHeight);place(f.druids,s.pad+healerHeight+s.section,druidHeight)
    setMonitorScale(monitorFitScale(tonumber(A.db.ui.monitorScale) or 1))
end
function U.SetMonitorStyle(key)
    if not monitorStyles[key] then return end
    A.db.ui.monitorStyle=key
    if U.monitorStyleButton then U.monitorStyleButton.caption:SetText('Raid Monitor style: '..monitorStyles[key].label) end
    if U.monitorFrame then U.LayoutMonitor();U.RefreshMonitor() end
end
function U.CycleMonitorStyle()
    local _,key=monitorStyle()
    for i,k in ipairs(monitorStyleOrder) do
        if k==key then key=monitorStyleOrder[i%#monitorStyleOrder+1];break end
    end
    U.SetMonitorStyle(key);A.Print('Raid Monitor style: '..monitorStyles[key].label)
end
function U.StopMonitorResize()
    local f=U.monitorFrame;if not f then return end
    f.resizeState=nil;f.grip:SetScript('OnUpdate',nil)
end
function U.ResizeMonitorAtCursor()
    local f=U.monitorFrame;local state=f and f.resizeState;if not state then return end
    local x,y=GetCursorPosition();local unit=UIParent:GetEffectiveScale()
    local dx,dy=x/unit-state.x,y/unit-state.y
    -- Project bottom-left dragging onto a uniform scale, anchored at top-right.
    local delta=(-dx*state.width-dy*state.height)/(state.width^2+state.height^2)
    local scale=monitorFitScale(state.scale+delta)
    f:SetScale(scale);f:ClearAllPoints();f:SetPoint('TOPRIGHT',UIParent,'BOTTOMLEFT',state.right/scale,state.top/scale)
    A.db.ui.monitorScale=scale;saveMonitorPosition()
end
function U.CreateMonitor()
    local f=CreateFrame('Frame','RedoubtRaidToolMonitor',UIParent);U.monitorFrame=f
    f:SetSize(204,62);f:SetFrameStrata('BACKGROUND');f:SetFrameLevel(1);f:SetToplevel(false)
    f:SetClampedToScreen(true);f:EnableMouse(false);f:SetMovable(true)
    local saved=A.db.ui.monitorPosition
    if saved then f:SetPoint(saved.point,UIParent,saved.relativePoint,saved.x,saved.y) else f:SetPoint('CENTER',UIParent,'CENTER',0,0) end
    -- No title bar, logo or close button: only the two lists. A style may add a plain panel behind them.
    f.bg=f:CreateTexture(nil,'BACKGROUND');f.bg:SetTexture(FLAT);f.bg:SetAllPoints();f.bg:Hide()
    f.edges=monitorEdges(f,f)
    local function column(title,mana)
        local panel=monitorFrame('Frame',f)
        local titleText=monitorText(panel,'LEFT');titleText:SetText(title)
        return {panel=panel,title=titleText,summary=monitorText(panel,'RIGHT'),rows={},mana=mana,count=0}
    end
    f.healers=column('Healer Mana',true);f.druids=column('Druids / Rebirth',false)
    local function restyle(_,which) if which=='RightButton' then U.CycleMonitorStyle() end end
    local drag=monitorFrame('Frame',f);f.drag=drag;drag:SetPoint('TOPLEFT');drag:EnableMouse(true);drag:RegisterForDrag('LeftButton')
    drag:SetScript('OnDragStart',function() f:StartMoving() end)
    drag:SetScript('OnDragStop',function() f:StopMovingOrSizing();saveMonitorPosition() end)
    drag:SetScript('OnMouseUp',restyle)
    local druidDrag=monitorFrame('Frame',f.druids.panel);f.druidDrag=druidDrag
    druidDrag:SetPoint('TOPLEFT');druidDrag:EnableMouse(true);druidDrag:RegisterForDrag('LeftButton')
    druidDrag:SetScript('OnDragStart',drag:GetScript('OnDragStart'));druidDrag:SetScript('OnDragStop',drag:GetScript('OnDragStop'))
    druidDrag:SetScript('OnMouseUp',restyle)
    local grip=monitorFrame('Button',f);f.grip=grip;grip:SetSize(10,10);grip:SetPoint('BOTTOMLEFT')
    grip.art=grip:CreateTexture(nil,'ARTWORK');grip.art:SetAllPoints();grip.art:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up');grip.art:SetTexCoord(1,0,0,1);grip.art:SetVertexColor(unpack(C.gold));grip.art:SetAlpha(.5)
    grip:RegisterForDrag('LeftButton')
    grip:SetScript('OnDragStart',function()
        local x,y=GetCursorPosition();local scale=f:GetScale();local unit=UIParent:GetEffectiveScale()
        local right,top=f:GetRight()*scale,f:GetTop()*scale
        f:ClearAllPoints();f:SetPoint('TOPRIGHT',UIParent,'BOTTOMLEFT',right/scale,top/scale)
        f.resizeState={x=x/unit,y=y/unit,scale=scale,width=f:GetWidth(),height=f:GetHeight(),right=right,top=top}
        grip:SetScript('OnUpdate',U.ResizeMonitorAtCursor)
    end)
    local function stop() U.ResizeMonitorAtCursor();U.StopMonitorResize() end
    grip:SetScript('OnDragStop',stop);grip:SetScript('OnMouseUp',stop)
    grip:SetScript('OnEnter',function() grip.art:SetAlpha(1) end);grip:SetScript('OnLeave',function() grip.art:SetAlpha(.5) end)
    f:SetScript('OnHide',function() f:StopMovingOrSizing();U.StopMonitorResize() end)
    U.LayoutMonitor();f:Hide() -- Independent overlay: Escape must not close it.
end
function U.RefreshMonitor()
    local f=U.monitorFrame;if not f or not f:IsShown() then return end
    local s=monitorStyle();local w=s.width-2*s.pad
    local healers,druids=A.Monitor.Snapshot()
    local function rows(column,members)
        local mana=column.mana;local total,known,ready=0,0,0
        column.count=#members
        for i,member in ipairs(members) do
            local row=column.rows[i] or monitorRow(column,i)
            if row.styled~=s then styleMonitorRow(row,i,w,s,mana) end
            row:Show();row.name:SetText(member.name:match('^[^%s%-]+') or member.name)
            if s.nameColor then row.name:SetTextColor(unpack(s.nameColor)) else row.name:SetTextColor(A.Compat.ClassColor(member.class)) end
            A.Compat.ApplyClassIcon(row.icon,member.class);row.icon:SetShown((s.icon or 0)>0)
            if mana then
                local percent=A.Monitor.PaintMana(row,member)
                if percent~=nil then total=total+percent;known=known+1 end
            else
                -- With the name inside the bar, a full bar marks a ready Rebirth.
                local cd=member.cooldown;local value,color,fill='Unknown',C.muted,0
                if member.online==false then value='Offline'
                elseif member.dead then value='Dead'
                elseif cd and cd.state=='READY' then value='Ready';color=s.inBar and C.text or {.35,.9,.48,1};fill=100;ready=ready+1
                elseif cd and cd.state=='UNLEARNED' then value='Not learned'
                elseif cd and cd.state=='CD' then value=string.format('%d:%02d',math.floor(cd.remaining/60),cd.remaining%60);color=C.gold end
                row.value:SetText(value);row.value:SetTextColor(unpack(color))
                row.bar:SetMinMaxValues(0,100);row.bar:SetValue(fill);row.bar:SetStatusBarColor(unpack(s.ready))
            end
        end
        for i=#members+1,#column.rows do column.rows[i]:Hide() end
        if mana then column.summary:SetText(known>0 and known==#members and string.format('%.0f%%',total/known) or '—')
        else column.summary:SetText(ready..' / '..#members) end
    end
    rows(f.healers,healers);rows(f.druids,druids);U.LayoutMonitor()
end
function U.CreateMinimapButton()
    if U.minimapButton or not Minimap then return end
    local b=CreateFrame('Button','RedoubtRaidToolMinimapButton',Minimap);U.minimapButton=b
    b:SetSize(32,32);b:SetPoint('TOPLEFT',Minimap,'TOPLEFT',-8,8)
    b:SetFrameLevel(Minimap:GetFrameLevel()+8)
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetPoint('TOPLEFT',3,-3);b.icon:SetPoint('BOTTOMRIGHT',-3,3)
    b.icon:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\RedoubtEmblem.tga')
    b:SetScript('OnClick',function() U.Toggle() end)
    b:SetScript('OnEnter',function(self)
        GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText('Redoubt Raid Tool')
        GameTooltip:AddLine('Click to open / close.',1,1,1);GameTooltip:Show()
    end)
    b:SetScript('OnLeave',function() GameTooltip:Hide() end)
end
local function fitScale(requested)
    local fit=math.min((UIParent:GetWidth()-24)/WINDOW_WIDTH,(UIParent:GetHeight()-24)/WINDOW_HEIGHT,1.4)
    return math.max(.4,math.min(requested,fit))
end
function U.StopResize()
    U.resizeState=nil
    if U.resizeGrip then U.resizeGrip:SetScript('OnUpdate',nil) end
end
function U.ResizeAtCursor()
    local state=U.resizeState;if not state then return end
    local x,y=GetCursorPosition();local unit=UIParent:GetEffectiveScale()
    x,y=x/unit,y/unit
    local delta=((x-state.x)*WINDOW_WIDTH-(y-state.y)*WINDOW_HEIGHT)/(WINDOW_WIDTH^2+WINDOW_HEIGHT^2)
    local scale=fitScale(state.scale+delta)
    local f=U.frame;f:SetScale(scale);f:ClearAllPoints()
    f:SetPoint('TOPLEFT',UIParent,'BOTTOMLEFT',state.left/scale,state.top/scale)
    A.db.ui.scale=scale;A.db.ui.position={'TOPLEFT','BOTTOMLEFT',state.left/scale,state.top/scale}
end
function U.BeginResize()
    local f=U.frame;local x,y=GetCursorPosition();local unit=UIParent:GetEffectiveScale()
    local scale=f:GetScale()
    U.resizeState={x=x/unit,y=y/unit,scale=scale,left=(f:GetLeft() or 0)*scale,top=(f:GetTop() or 0)*scale}
    U.resizeGrip:SetScript('OnUpdate',function() U.ResizeAtCursor() end)
end
function U.CreateResizeGrip()
    local b=CreateFrame('Button',nil,U.frame);U.resizeGrip=b
    b:SetSize(24,24);b:SetPoint('BOTTOMRIGHT',-4,4);b:SetFrameLevel(U.frame:GetFrameLevel()+5)
    b.art=b:CreateTexture(nil,'ARTWORK');b.art:SetAllPoints()
    b.art:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
    b:RegisterForDrag('LeftButton');b:SetScript('OnDragStart',U.BeginResize)
    b:SetScript('OnDragStop',function() U.ResizeAtCursor();U.StopResize() end)
    b:SetScript('OnMouseUp',function() U.ResizeAtCursor();U.StopResize() end)
    b:SetScript('OnEnter',function(self)
        GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:SetText('Drag to resize');GameTooltip:Show()
    end)
    b:SetScript('OnLeave',function() GameTooltip:Hide() end)
end
function U.Dialog(title,fields,callback,note,noteLines,actionLabel)
    if U.attendancePicker then U.attendancePicker:Hide() end
    if U.bossPicker then U.bossPicker:Hide() end
    local overlay=U.dialog
    if not overlay then
        overlay=CreateFrame('Frame',nil,U.frame);U.dialog=overlay;overlay:SetAllPoints()
        overlay:SetFrameLevel(U.frame:GetFrameLevel()+70);fill(overlay,{0,0,0,.75});overlay:EnableMouse(true)
        local panel=box(overlay,0,0,500,180,C.panel);panel:ClearAllPoints();panel:SetPoint('CENTER')
        overlay.panel=panel;overlay.inputs={};overlay.labels={}
        overlay.title=label(panel,'',24,18,450,18,C.gold,'section')
        overlay.note=label(panel,'',24,87,452,12,C.muted);overlay.note:SetWordWrap(true)
        overlay.cancel=button(panel,'Cancel',246,142,108,28,function() overlay:Hide() end)
        overlay.confirm=button(panel,'Confirm',364,142,112,28,function()
            local fn=overlay.callback;if not fn then return end
            local values={};for i=1,overlay.count do values[i]=overlay.inputs[i]:GetText() end
            if A.Safe(function() fn(values) end) then overlay:Hide() end
        end,true)
        overlay:SetScript('OnHide',function()
            overlay.callback=nil;overlay.raidDatabase=nil;overlay.raidControlID=nil
            for _,e in ipairs(overlay.inputs) do e:ClearFocus();e:SetText('') end
        end)
    end
    overlay:Hide();local panel=overlay.panel
    overlay.callback=callback;overlay.count=#fields
    local extra=math.max(0,(noteLines or 2)-2)*16;local h=180+#fields*62+extra;panel:SetHeight(h)
    overlay.title:SetText(title);overlay.note:SetText(note or '');overlay.note:SetHeight(34+extra)
    local function position(obj,x,y)obj:ClearAllPoints();obj:SetPoint('TOPLEFT',x,-y) end
    position(overlay.note,24,h-93-extra);position(overlay.cancel,246,h-38);position(overlay.confirm,364,h-38)
    overlay.confirm.caption:SetText(actionLabel or 'Confirm')
    for i,v in ipairs(fields) do
        if not overlay.inputs[i] then
            overlay.labels[i]=label(panel,'',24,54+(i-1)*62,450,12,C.muted)
            overlay.inputs[i]=input(panel,24,76+(i-1)*62,452,28,'')
        end
        overlay.labels[i]:SetText(v[1]);overlay.inputs[i]:SetText(v[2] or '')
    end
    for i,e in ipairs(overlay.inputs) do overlay.labels[i]:SetShown(i<=#fields);e:GetParent():SetShown(i<=#fields) end
    overlay:Show();if fields[1] then overlay.inputs[1]:SetFocus() end
end
local function canStartRaid(d)
    return U.view=='Raid' and not U.lootTabShown and U.frame:IsVisible()
        and not A.Access.RaidInProgress(d) and A.Access.CanControlRaid(d) and not d.activeRaid
end
local function chooseRaid(b)
    local picker=U.instancePicker
    if not picker:IsVisible() then return end
    -- Close before starting. A delayed second click cannot start another raid.
    local db=picker.database
    picker:Hide()
    local instance=A.Instances[b.index]
    if db~=A.Data() or not canStartRaid(db) or instance~=b.instance then return end
    dataCall(function()
        A.StartRaid(instance.name)
        U.instance=b.index;U.bossOffset=0
    end)
end
local function buildRaidChoice(panel,index,instance,x,width)
    local b=CreateFrame('Button',nil,panel)
    b:SetPoint('TOPLEFT',x,-72);b:SetSize(width,384);b:RegisterForClicks('LeftButtonUp')
    b.index=index;b.instance=instance
    local path='Interface\\AddOns\\RedoubtRaidTool\\Media\\Raids\\'..instance.icon..'.tga'
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetTexture(path)
    b.icon:SetSize(304,304);b.icon:SetPoint('TOP',0,0)
    local glow=b:CreateTexture(nil,'HIGHLIGHT')
    glow:SetTexture(path);glow:SetAllPoints(b.icon);glow:SetBlendMode('ADD');glow:SetAlpha(.18)
    b.caption=label(b,instance.name,0,310,width,23,C.gold,'section')
    b.caption:SetJustifyH('CENTER')
    label(b,instance.size..' players',0,346,width,16,C.muted):SetJustifyH('CENTER')
    local function release(self) self.icon:SetVertexColor(1,1,1,1) end
    local function reset(self) release(self);self.caption:SetTextColor(unpack(C.gold)) end
    b:SetScript('OnEnter',function(self) self.caption:SetTextColor(1,.93,.68,1) end)
    b:SetScript('OnMouseDown',function(self) self.icon:SetVertexColor(.75,.75,.75,1) end)
    b:SetScript('OnMouseUp',release);b:SetScript('OnLeave',reset);b:SetScript('OnHide',reset)
    b:SetScript('OnClick',chooseRaid)
    return b
end
local function buildRaidPicker()
    local picker=CreateFrame('Button','RedoubtRaidToolInstancePicker',U.frame)
    picker:SetAllPoints();picker:SetFrameLevel(U.frame:GetFrameLevel()+30)
    fill(picker,{0,0,0,.75});picker:EnableMouseWheel(true)
    local function close() picker:Hide() end
    picker:SetScript('OnClick',close)
    picker:SetScript('OnHide',function(self) self.database=nil end)
    local w,gap,pad=348,16,24
    local width=2*pad+#A.Instances*w+(#A.Instances-1)*gap
    local panel=CreateFrame('Frame',nil,picker)
    panel:SetSize(width,480);panel:SetPoint('CENTER');panel:EnableMouse(true)
    S.CreateNineSlicePanel(panel)
    local header=CreateFrame('Frame',nil,panel)
    header:SetSize(width-8,58);header:SetPoint('TOP',0,-4);S.CreateHeader(header)
    label(header,'Start Raid',52,12,width-112,25,C.gold,'section'):SetJustifyH('CENTER')
    picker.close=S.CreateHeaderClose(header,close)
    picker.choices={}
    for i,instance in ipairs(A.Instances) do
        local x=pad+(i-1)*(w+gap)
        if i>1 then box(panel,x-gap/2-1,102,2,320,{.42,.34,.2,.55}) end
        picker.choices[i]=buildRaidChoice(panel,i,instance,x,w)
    end
    tinsert(UISpecialFrames,'RedoubtRaidToolInstancePicker')
    return picker
end
function U.Start()
    local d=A.Data()
    if not canStartRaid(d) then return end
    if not U.instancePicker then U.instancePicker=buildRaidPicker() end
    U.instancePicker.database=d
    U.instancePicker:Show()
end
local breakMinutes={1,2,3,5,7,10,15,20,25}
function U.ChooseBreak(minutes)
    local p=U.breakPicker
    if not p or not p:IsShown() then return end
    local valid=false; for _,v in ipairs(breakMinutes) do if v==minutes then valid=true; break end end
    local d=A.Data()
    if not valid or p.database~=d or p.raidID~=d.activeRaid then p:Hide(); return end
    -- Consume this click before refreshing UI or attempting any network call.
    p:Hide()
    if not dataCall(function(db,actor,stamp) A.Model.Break(db,minutes,actor,stamp) end) then return end
    local sent,reason=A.Compat.BreakWarning(minutes)
    if not sent then U.Status('Pauza bezi. Raid warning neodeslan: '..reason) end
end
function U.Break()
    if not A.Access.CanControlRaid(A.Data()) then return end
    if U.attendancePicker then U.attendancePicker:Hide() end
    if U.bossPicker then U.bossPicker:Hide() end
    if U.breakPicker and U.breakPicker:IsShown() then U.breakPicker:Hide(); return end
    if not A.Data().activeRaid then U.Status('Nejdriv Start Raid.',true); return end
    if not U.breakPicker then
        -- A transparent click catcher dismisses the popup without activating controls underneath.
        local dismiss=CreateFrame('Button','RedoubtRaidToolBreakPicker',U.frame)
        U.breakPicker=dismiss; dismiss:SetAllPoints(); dismiss:SetFrameLevel(U.frame:GetFrameLevel()+30)
        dismiss:SetScript('OnClick',function(self) self:Hide() end)
        local p=CreateFrame('Frame',nil,dismiss); U.breakGrid=p
        p:SetSize(184,124); p:SetPoint('BOTTOM',U.breakButton,'TOP',0,6)
        p:SetFrameLevel(dismiss:GetFrameLevel()+1); p:EnableMouse(true); fill(p,C.line)
        box(p,2,2,180,120,C.panel)
        U.breakChoices={}
        for i,v in ipairs(breakMinutes) do
            local minutes=v
            U.breakChoices[i]=button(p,tostring(minutes),8+((i-1)%3)*58,8+math.floor((i-1)/3)*38,52,32,function() U.ChooseBreak(minutes) end)
        end
        tinsert(UISpecialFrames,'RedoubtRaidToolBreakPicker')
    end
    U.breakPicker.database=A.Data(); U.breakPicker.raidID=A.Data().activeRaid
    GameTooltip:Hide(); U.breakPicker:Show()
end
local function availableBosses(d)
    local raid=d.activeRaid and d.raids[d.activeRaid]; local names={}
    if raid then
        for _,instance in ipairs(A.Instances) do
            if instance.name==raid.name then
                for _,name in ipairs(instance.bosses) do if not raid.bosses[name] then names[#names+1]=name end end
                return names,raid,true
            end
        end
    end
    return names,raid,false
end
local bossMatrixColumns={
    {'Character Name',264}, {'Boss kill',116,'bossKill'}, {'Top damage',116,'topDamage'},
    {'Death',116,'death'}, {'Major fuckup',116,'majorFuckup'},
    {'+1',116,'specialAssignment1'}, {'+2',116,'specialAssignment2'}, {'+3',116,'specialAssignment3'},
}
local function moveBossMatrix(p,delta)
    local rh=p.matrixRowHeight or BOSS_MATRIX_ROW_HEIGHT
    local view=p.matrixViewHeight or BOSS_MATRIX_VIEW_HEIGHT
    local target=math.max(0,math.min(math.max(0,p.matrixBody:GetHeight()-view),p.matrixScroll:GetVerticalScroll()+delta))
    p.matrixScroll:SetVerticalScroll(math.floor(target/rh+.5)*rh)
end
function U.RefreshBossMatrix()
    local p=U.bossPicker;if not p or not p:IsShown() then return end
    -- Every row occupies the same whole number of physical pixels at any UI scale.
    local scale=math.max(.01,p.matrixScroll:GetEffectiveScale())
    local rh=math.max(1,math.floor(BOSS_MATRIX_ROW_HEIGHT*scale+.000001))/scale
    p.matrixRowHeight=rh;p.matrixViewHeight=rh*BOSS_MATRIX_VISIBLE_ROWS
    p.matrix:SetHeight(48+p.matrixViewHeight);p.matrixScroll:SetHeight(p.matrixViewHeight)
    local members,seen={},{}
    for _,member in ipairs(A.currentRaidMembers or {}) do
        if not seen[member.character] then members[#members+1]=member;seen[member.character]=true end
    end
    table.sort(members,function(a,b) return a.character<b.character end)
    p.matrixMembers=members
    local draft={}
    if p.selectedBoss then
        p.drafts[p.selectedBoss]=p.drafts[p.selectedBoss] or {};draft=p.drafts[p.selectedBoss]
    end
    for i,member in ipairs(members) do
        if p.selectedBoss and not draft[member.character] then
            draft[member.character]={bossKill=true}
        end
        local row=p.matrixRows[i]
        if not row then
            row=box(p.matrixBody,0,(i-1)*BOSS_MATRIX_ROW_HEIGHT,1076,BOSS_MATRIX_ROW_HEIGHT,i%2==0 and {.043,.044,.048,1} or {.065,.067,.072,1})
            row.name=label(row,'',12,3,240,14,C.text,'helper');row.checks={}
            local x=0;local borders={}
            for _,col in ipairs(bossMatrixColumns) do
                borders[#borders+1]={'',x,col[2]}
                if col[3] then
                    local key=col[3]
                    local b=CreateFrame('Button',nil,row);b:SetSize(col[2],BOSS_MATRIX_ROW_HEIGHT);b:SetPoint('TOPLEFT',x,0)
                    b.box,b.check=S.CreateBossCheck(b)
                    b.box:ClearAllPoints();b.box:SetPoint('CENTER');b.box:SetSize(18,18)
                    b.check:ClearAllPoints();b.check:SetPoint('CENTER');b.check:SetSize(18,18)
                    b:SetScript('OnEnter',function(self)
                        local points=A.Rules.Get(A.Data()).bossEP[key]
                        GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(A.Model.BossLabels[key]..': '..(points>0 and '+' or '')..points..' EP');GameTooltip:Show()
                    end)
                    b:SetScript('OnLeave',function() GameTooltip:Hide() end)
                    b:SetScript('OnClick',function(self)
                        if not p:IsShown() or p.database~=A.Data() or p.raidID~=A.Data().activeRaid or not p.selectedBoss then return end
                        local values=p.drafts[p.selectedBoss];if not values then return end
                        values[row.character]=values[row.character] or {}
                        values[row.character][key]=not values[row.character][key]
                        self.check:SetShown(values[row.character][key])
                    end)
                    row.checks[key]=b
                end
                x=x+col[2]
            end
            S.CreateRosterRow(row,borders);p.matrixRows[i]=row
        end
        row:ClearAllPoints();row:SetPoint('TOPLEFT',0,-(i-1)*rh);row:SetHeight(rh)
        row.name:ClearAllPoints();row.name:SetPoint('LEFT',12,0)
        row.character=member.character;row.name:SetText(charLabel(member.character))
        row.name:SetTextColor(A.Compat.ClassColor(member.class));row:Show()
        for key,b in pairs(row.checks) do
            b:SetHeight(rh)
            b.check:SetShown(draft[member.character] and draft[member.character][key] or false)
            enabled(b,p.selectedBoss~=nil)
        end
    end
    for i=#members+1,#p.matrixRows do p.matrixRows[i]:Hide();p.matrixRows[i].character=nil end
    p.matrixBody:SetHeight(math.max(p.matrixViewHeight,#members*rh));moveBossMatrix(p,0)
    p.matrixCount:SetText(#members..' raid characters')
    p.matrixEmpty:SetShown(#members==0)
end
local function buildBossMatrix(p)
    p.matrix=box(p.panel,24,110,1076,48+BOSS_MATRIX_VIEW_HEIGHT,C.bg)
    local function heading(text,x,y,w,h,left)
        local head=tableHeading(p.matrix,x,y,w,h)
        head.caption=label(head,text,0,0,w-16,12,C.heading,'helper')
        head.caption:ClearAllPoints();head.caption:SetPoint(left and 'LEFT' or 'CENTER',left and 12 or 0,0)
        head.caption:SetHeight(20);head.caption:SetJustifyH(left and 'LEFT' or 'CENTER')
        return head
    end
    local x=0;p.matrixHeaders={}
    for i,col in ipairs(bossMatrixColumns) do
        if i==6 then p.assignmentHeader=heading('Special assignments',x,0,col[2]*3,24,false) end
        p.matrixHeaders[i]=heading(col[1],x,i>=6 and 24 or 0,col[2],i>=6 and 24 or 48,i==1)
        x=x+col[2]
    end
    p.matrixScroll=CreateFrame('ScrollFrame',nil,p.matrix);p.matrixScroll:SetPoint('TOPLEFT',0,-48);p.matrixScroll:SetSize(1076,BOSS_MATRIX_VIEW_HEIGHT)
    p.matrixBody=CreateFrame('Frame',nil,p.matrixScroll);p.matrixBody:SetSize(1076,BOSS_MATRIX_VIEW_HEIGHT);p.matrixScroll:SetScrollChild(p.matrixBody)
    p.matrixScroll:EnableMouseWheel(true);p.matrixScroll:SetScript('OnMouseWheel',function(_,delta) moveBossMatrix(p,-delta*(p.matrixRowHeight or BOSS_MATRIX_ROW_HEIGHT)*3) end)
    p.matrixEmpty=label(p.matrixBody,'No characters in the current raid.',20,60,1036,14,C.muted);p.matrixEmpty:SetJustifyH('CENTER')
    p.matrixCount=label(p.panel,'',24,0,500,12,C.muted);p.matrixCount:ClearAllPoints();p.matrixCount:SetPoint('BOTTOMLEFT',24,50)
    p.matrixRows={}
end
function U.ChooseBoss(name)
    local p=U.bossPicker; local d=A.Data()
    if not p or not p:IsShown() then return end
    if not A.Access.CanControlRaid(d) or p.database~=d or p.raidID~=d.activeRaid or U.view~='Raid' then p:Hide(); return end
    local names=availableBosses(d); local valid=false
    for _,boss in ipairs(names) do if boss==name then valid=true; break end end
    if not valid then U.RefreshBossPicker(); return end
    p.selectedBoss=name;p.expanded=false
    U.RefreshBossPicker()
end
function U.ConfirmBoss()
    local p=U.bossPicker;local d=A.Data()
    if not p or not p:IsShown() then return end
    if not A.Access.CanControlRaid(d) or p.database~=d or p.raidID~=d.activeRaid or U.view~='Raid' then p:Hide();return end
    local names=availableBosses(d);local name=p.selectedBoss;local valid=false
    for _,boss in ipairs(names) do if boss==name then valid=true;break end end
    if not valid then U.RefreshBossPicker();return end
    A.SyncRaid(false,false,true);U.RefreshBossMatrix()
    local assessments={};local draft=p.drafts[name] or {}
    for _,member in ipairs(p.matrixMembers) do
        local row={character=member.character};local values=draft[member.character] or {}
        for _,key in ipairs(A.Model.BossFlags) do row[key]=values[key]==true end
        assessments[#assessments+1]=row
    end
    -- Keep the draft open on validation errors; a successful boss cannot be awarded twice.
    if A.Safe(function() A.BossChat.Confirm(d,name,A.Compat.Actor(),A.Compat.Now(),assessments) end) then p:Hide() end
end
function U.RefreshBossPicker()
    local p=U.bossPicker; if not p or not p:IsShown() then return end
    local d=A.Data()
    if not A.Access.CanControlRaid(d) or p.database~=d or p.raidID~=d.activeRaid or not d.activeRaid or U.view~='Raid' then p:Hide(); return end
    local names,raid,known=availableBosses(d)
    local selectedValid=false
    for _,name in ipairs(names) do if name==p.selectedBoss then selectedValid=true;break end end
    if not selectedValid then
        if p.selectedBoss then p.expanded=true end
        p.selectedBoss=nil
    end
    p.selection:SetText(p.selectedBoss or 'Select a boss')
    enabled(p.confirm,selectedValid)
    local listHeight=math.max(68,math.min(#names,12)*34)
    p.scroll:SetHeight(listHeight);p.scroll:SetShown(p.expanded)
    p.body:SetHeight(math.max(listHeight,#names*34)); p.listHeight=listHeight
    p.scroll:SetVerticalScroll(math.min(p.scroll:GetVerticalScroll(),math.max(0,#names*34-listHeight)))
    p.title:SetText('Boss Kill - '..raid.name)
    p.count:SetText(#names..' remaining')
    p.empty:SetText(known and 'All bosses have been defeated.' or 'No boss list is available for this raid.')
    p.empty:SetShown(#names==0)
    for i,name in ipairs(names) do
        local b=p.choices[i]
        if not b then
            b=button(p.body,'',0,(i-1)*34,492,32,function(self) U.ChooseBoss(self.boss) end,false,14)
            b.caption:SetJustifyH('LEFT');p.choices[i]=b
        end
        b.boss=name;b.caption:SetText(name);b:Show();S.SetButtonState(b,name==p.selectedBoss,false)
    end
    for i=#names+1,#p.choices do p.choices[i].boss=nil;p.choices[i]:Hide() end
    U.RefreshBossMatrix()
end
function U.Boss(name)
    if not A.Access.CanControlRaid(A.Data()) then return end
    if not A.Data().activeRaid then U.Status('Nejdriv Start Raid.',true); return end
    if U.attendancePicker then U.attendancePicker:Hide() end
    if U.dialog then U.dialog:Hide() end
    if U.breakPicker then U.breakPicker:Hide() end
    if not U.bossPicker then
        local p=CreateFrame('Button','RedoubtRaidToolBossPicker',U.frame);U.bossPicker=p
        p:SetAllPoints();p:SetFrameLevel(U.frame:GetFrameLevel()+40);fill(p,{0,0,0,.75})
        p:SetScript('OnClick',function(self) self:Hide() end)
        p.panel=box(p,0,0,1124,800,C.panel);p.panel:ClearAllPoints();p.panel:SetPoint('CENTER');p.panel:EnableMouse(true)
        p.title=label(p.panel,'Boss Kill',22,18,1080,18,C.gold,'section')
        p.selectionPanel=box(p.panel,18,48,1088,46,C.panel)
        label(p.selectionPanel,'Boss:',12,12,48,14,C.muted)
        p.selector=button(p.selectionPanel,'',62,7,428,32,function()
            p.expanded=not p.expanded;U.RefreshBossPicker()
        end,false,14)
        p.selection=p.selector.caption;p.selection:SetJustifyH('LEFT');p.selection:SetWidth(386)
        label(p.selector,'v',404,7,14,12,C.gold)
        buildBossMatrix(p)
        p.scroll=CreateFrame('ScrollFrame',nil,p.panel);p.scroll:SetPoint('TOPLEFT',80,-90);p.scroll:SetWidth(492)
        p.scroll:SetFrameLevel(p.panel:GetFrameLevel()+10);fill(p.scroll,C.bg)
        p.body=CreateFrame('Frame',nil,p.scroll);p.body:SetWidth(492);p.scroll:SetScrollChild(p.body)
        p.scroll:EnableMouseWheel(true);p.scroll:SetScript('OnMouseWheel',function(self,delta)
            self:SetVerticalScroll(math.max(0,math.min(math.max(0,p.body:GetHeight()-p.listHeight),self:GetVerticalScroll()-delta*34)))
        end)
        p.empty=label(p.body,'',10,17,472,14,C.muted);p.empty:SetJustifyH('CENTER')
        p.count=label(p.selectionPanel,'',520,12,548,12,C.muted)
        p.close=button(p.panel,'Cancel',0,0,112,28,function() p:Hide() end);p.close:ClearAllPoints();p.close:SetPoint('BOTTOMRIGHT',-142,14)
        p.confirm=button(p.panel,'Confirm',0,0,112,28,U.ConfirmBoss);p.confirm:ClearAllPoints();p.confirm:SetPoint('BOTTOMRIGHT',-22,14)
        p.choices={};tinsert(UISpecialFrames,'RedoubtRaidToolBossPicker')
    end
    local p=U.bossPicker;p.database=A.Data();p.raidID=A.Data().activeRaid;p.selectedBoss=name;p.expanded=not name;p.drafts={}
    p.scroll:SetVerticalScroll(0);p.matrixScroll:SetVerticalScroll(0);GameTooltip:Hide();p:Show();U.RefreshBossPicker()
end
local function attendanceStatus(parent,x,y,w,h)
    local f=box(parent,x,y,w,h,C.bg)
    f.bg:SetAlpha(.46)
    f.cross=label(f,'X',12,8,30,26,{1,.22,.18,1});f.cross:SetJustifyH('CENTER')
    local base,check=S.CreateBossCheck(f);base:Hide();f.check=check
    check:ClearAllPoints();check:SetPoint('TOPLEFT',12,-10);check:SetSize(28,28)
    f.title=label(f,'',50,h<60 and 2 or 10,w-62,14,C.text,'helper')
    f.details=label(f,'',50,h<60 and 26 or 38,w-62,12,C.muted);f.details:SetHeight(math.max(20,h-40));f.details:SetWordWrap(true)
    return f
end
local function updateAttendanceStatus(f,done)
    f.cross:SetShown(not done);f.check:SetShown(done~=nil)
    f.title:SetText(done and 'Attendance confirmed' or 'Attendance not confirmed')
    f.title:SetTextColor(unpack(done and {.4,1,.4,1} or {1,.35,.3,1}))
    f.details:SetText(done and (date('%H:%M',done.time)..'  /  '..#done.roster..' characters present') or '')
end
function U.RefreshAttendance()
    local p=U.attendancePicker;if not p or not p:IsShown() then return end
    local d=A.Data()
    if not A.Access.CanControlRaid(d) or p.database~=d or p.raidID~=d.activeRaid or not d.activeRaid or U.view~='Raid' then p:Hide();return end
    local raid=d.raids[d.activeRaid];local done=raid.attendance
    local members,seen={},{}
    for _,member in ipairs(done and done.attendanceChecks or A.currentRaidMembers or {}) do
        if not seen[member.character] then members[#members+1]=member;seen[member.character]=true end
    end
    table.sort(members,function(a,b) return a.character<b.character end)
    p.members=members;p.completed=done~=nil
    updateAttendanceStatus(p.status,done)
    local scale=math.max(.01,p.body:GetEffectiveScale());local rh=math.max(1,math.floor(28*scale+.000001))/scale
    p.rowHeight=rh;p.body:SetHeight(rh*20)
    local ep=done and done.epPerMain or A.Rules.AttendanceEP(d)
    p.reward:SetText('On-time attendance: '..ep..' EP per Main.')
    local selected,pending=0,0;local reviewed={tostring(ep)}
    for i,member in ipairs(members) do
        local main=member.main
        if done then p.draft[member.character]=member.present elseif p.draft[member.character]==nil then p.draft[member.character]=true end
        if p.draft[member.character] then selected=selected+1;if not main then pending=pending+1 end end
        reviewed[#reviewed+1]=member.character..'|'..tostring(member.pug and 'PUG' or main or false)
        local row=p.rows[i]
        if not row then
            row=box(p.body,0,0,530,rh,i%2==0 and C.bg or C.row)
            row.name=label(row,'',10,3,250,13,C.text,'helper')
            row.main=label(row,'',280,3,164,13,C.muted,'helper')
            local b=CreateFrame('Button',nil,row);row.checkbox=b;b:SetSize(76,rh);b:SetPoint('TOPLEFT',454,0)
            b.box,b.check=S.CreateBossCheck(b)
            for _,t in ipairs({b.box,b.check}) do t:ClearAllPoints();t:SetPoint('CENTER');t:SetSize(18,18) end
            b:SetScript('OnClick',function()
                if not p:IsShown() or p.database~=A.Data() or p.raidID~=A.Data().activeRaid or p.completed then return end
                p.draft[row.character]=not p.draft[row.character];U.RefreshAttendance()
            end)
            S.CreateRosterRow(row,{{'',0,270},{'',270,184},{'',454,76}});p.rows[i]=row
        end
        row:ClearAllPoints();row:SetPoint('TOPLEFT',math.floor((i-1)/20)*546,-((i-1)%20)*rh);row:SetHeight(rh);row.checkbox:SetHeight(rh)
        row.character=member.character;row.name:SetText(charLabel(member.character));row.main:SetText(member.pug and 'PUG' or A.Model.DisplayMain(A.Data(),main) or 'No Main')
        row.name:SetTextColor(A.Compat.ClassColor(member.class or d.classes[member.character]));row:Show()
        row.checkbox.check:SetShown(p.draft[member.character]);enabled(row.checkbox,not done)
    end
    p.reviewed=table.concat(reviewed,'\n')
    for i=#members+1,#p.rows do p.rows[i]:Hide();p.rows[i].character=nil end
    p.summary:SetText(raid.name..'  /  '..selected..' of '..#members..' characters checked')
    p.empty:SetShown(#members==0)
    enabled(p.confirm,not done and selected>0)
    p.close.caption:SetText(done and 'Close' or 'Cancel')
    p.note:SetText(done and ('Saved: '..done.epPerMain..' EP / Main; '..done.awardedMains..' players rewarded; '..done.pendingCharacters..' characters without EP.') or
        (pending>0 and (pending..' characters without a guild Main: attendance will be saved without EP.') or 'Check on-time arrivals. Each Main receives '..ep..' EP once.'))
end
function U.ConfirmAttendance()
    local p=U.attendancePicker;local d=A.Data()
    if not p or not p:IsShown() then return end
    if not A.Access.CanControlRaid(d) or p.database~=d or p.raidID~=d.activeRaid or not d.activeRaid or U.view~='Raid' then p:Hide();return end
    if d.raids[d.activeRaid].attendance then U.RefreshAttendance();return end
    local reviewed=p.reviewed
    A.SyncRaid(false,false,true);U.RefreshAttendance()
    if reviewed~=p.reviewed then p.note:SetText('Roster, Main or EP changed. Review and confirm again.');return end
    local rows={};for _,member in ipairs(p.members) do rows[#rows+1]={character=member.character,present=p.draft[member.character]==true} end
    local ok=A.Safe(function()
        A.Model.Attendance(d,rows,A.Compat.Actor(),A.Compat.Now())
    end)
    if ok then U.Status('Attendance confirmed.')
    else p.note:SetText('Attendance was not saved. Check the selected characters and point limits.') end
end
function U.Attendance()
    if not A.Access.CanControlRaid(A.Data()) then return end
    if not A.Data().activeRaid then U.Status('Nejdriv Start Raid.',true);return end
    if U.dialog then U.dialog:Hide() end
    if U.breakPicker then U.breakPicker:Hide() end
    if U.bossPicker then U.bossPicker:Hide() end
    if not U.attendancePicker then
        local p=CreateFrame('Button','RedoubtRaidToolAttendancePicker',U.frame);U.attendancePicker=p
        p:SetAllPoints();p:SetFrameLevel(U.frame:GetFrameLevel()+40);fill(p,{0,0,0,.75})
        p:SetScript('OnClick',function(self) self:Hide() end)
        p.panel=box(p,0,0,1124,800,C.panel);p.panel:ClearAllPoints();p.panel:SetPoint('CENTER');p.panel:EnableMouse(true)
        label(p.panel,'On-time attendance',24,18,760,20,C.gold,'section')
        p.summary=label(p.panel,'',24,54,760,14,C.muted)
        p.status=attendanceStatus(p.panel,802,16,298,88)
        p.reward=label(p.panel,'',24,87,740,14,C.gold)
        for block=0,1 do
            local head=tableHeading(p.panel,24+block*546,126,530,28)
            label(head,'Character Name',10,4,250,13,C.heading)
            label(head,'Main',280,4,164,13,C.heading)
            local caption=label(head,'On time',454,4,76,13,C.heading);caption:SetJustifyH('CENTER')
        end
        p.body=CreateFrame('Frame',nil,p.panel);p.body:SetPoint('TOPLEFT',24,-154);p.body:SetSize(1076,560)
        p.empty=label(p.body,'No characters in the current raid.',12,30,1052,14,C.muted)
        p.note=label(p.panel,'',24,723,966,12,C.gold)
        p.close=button(p.panel,'Cancel',0,0,112,32,function() p:Hide() end);p.close:ClearAllPoints();p.close:SetPoint('BOTTOMRIGHT',-228,18)
        p.confirm=button(p.panel,'Confirm attendance',0,0,196,32,U.ConfirmAttendance,false,14);p.confirm:ClearAllPoints();p.confirm:SetPoint('BOTTOMRIGHT',-24,18)
        p.rows={};p:Hide()
        tinsert(UISpecialFrames,'RedoubtRaidToolAttendancePicker')
    end
    A.SyncRaid(false)
    local p=U.attendancePicker;p:Hide();p.database=A.Data();p.raidID=A.Data().activeRaid;p.draft={}
    GameTooltip:Hide();p:Show();U.RefreshAttendance()
end
local rosterWidth=L.contentWidth-24
local columns={{'Character Name',0,310},{'Player',310,202},{'EP',512,110},{'GP',622,110},{'Prio',732,rosterWidth-732}}
local prioBarWidth=columns[5][3]-72
local sortKeys={'character','player','ep','gp','prio'}
function U.BuildTable(parent)
    local top,rowHeight=46,38
    local height=L.contentHeight-top-14
    local p=box(parent,0,top,L.contentWidth,height,C.panel,'Standings'); U.tablePanel=p
    U.pageSize=math.floor((height-80-30)/rowHeight)
    U.rosterTitle=label(p,'Current Raid Roster',20,12,L.contentWidth-50,20,C.gold,'section')
    U.columnHeaders={}
    for i,v in ipairs(columns) do
        local col=i
        local b=CreateFrame('Button',nil,p); b:SetPoint('TOPLEFT',12+v[2],-48); b:SetSize(v[3],32)
        S.CreateRosterHeading(b);S.CreateSortHighlight(b)
        b.caption=label(b,v[1],i==1 and 42 or 12,5,v[3]-(i==1 and 62 or 30),15,C.heading,'helper')
        if i>=3 then b.caption:SetJustifyH('CENTER') end
        b.arrow=label(b,'',v[3]-18,6,12,12,C.sorted,'helper')
        U.columnHeaders[i]=b
        b:SetScript('OnClick',function()
            if U.sort==sortKeys[col] then U.descending=not U.descending else U.sort=sortKeys[col]; U.descending=col>=3 end
            U.offset=0; U.Refresh()
        end)
    end
    U.rows={}
    for i=1,U.pageSize do
        local b=CreateFrame('Button',nil,p); b:SetPoint('TOPLEFT',12,-(80+(i-1)*rowHeight)); b:SetSize(rosterWidth,rowHeight)
        b.bg=fill(b,C.row)
        S.CreateRosterRow(b,columns)
        b.icon=b:CreateTexture(nil,'ARTWORK'); b.icon:SetSize(30,30); b.icon:SetPoint('LEFT',5,0)
        b.cells={}
        for j,v in ipairs(columns) do
            b.cells[j]=label(b,'',v[2]+(j==1 and 42 or 12),8,v[3]-(j==1 and 48 or 24),16)
            if j>=3 then b.cells[j]:SetJustifyH('CENTER') end
        end
        b.cells[5]:SetWidth(48)
        b.prioTrack=b:CreateTexture(nil,'ARTWORK')
        b.prioTrack:SetSize(prioBarWidth,6);b.prioTrack:SetPoint('RIGHT',-8,0)
        b.prioTrack:SetColorTexture(.27,.17,.10,1)
        b.prioFill=b:CreateTexture(nil,'OVERLAY')
        b.prioFill:SetPoint('LEFT',b.prioTrack,'LEFT');b.prioFill:SetHeight(6)
        b.prioFill:SetColorTexture(unpack(C.gold))
        b:SetScript('OnClick',function(self) U.selected=self.row.character; U.Refresh() end)
        U.rows[i]=b
    end
    p:EnableMouseWheel(true); p:SetScript('OnMouseWheel',function(_,delta) U.offset=math.max(0,math.min(math.max(0,(U.rowCount or 0)-U.pageSize),U.offset-delta*3)); U.Refresh() end)
    U.empty=label(p,'',24,95,612,13,C.muted); U.empty:SetHeight(80); U.empty:SetWordWrap(true); U.empty:SetJustifyH('CENTER')
    U.rowFooter=label(p,'',20,height-30,480,12,C.muted)
end
function U.LayoutTable()
    local help,drop,loot=U.buffShown,U.dropShown,U.lootTabShown
    local standings=not help and not drop and not loot
    U.shared:SetWidth(loot and PAGE_WIDTH or L.contentWidth)
    U.lootTabPanel:SetShown(loot);S.SetButtonState(U.lootTab,loot,false)
    U.buffPanel:SetShown(help);U.dropPanel:SetShown(drop);U.tablePanel:SetShown(standings)
    S.SetButtonState(U.standingsTab,standings,false);S.SetButtonState(U.buffTab,help,false);S.SetButtonState(U.dropTab,drop,false)
end
function U.BuildPointSettings(parent,x,y,w,h)
    local p=box(parent,x,y,w,h,C.panel);U.pointSettings=p
    p.bg:SetAlpha(.42)
    p.ep={};p.gp={};p.quality={};p.fields={}
    local colWidth=math.floor((w-54)/2);local right=36+colWidth
    local y,rowHeight,rowStep=10,22,25
    local function heading(title)
        label(p,title,18,y,w-36,18,C.gold,'section');y=y+30
    end
    local function field(caption,index)
        local left=18+(index-1)%2*(colWidth+18);local top=y+math.floor((index-1)/2)*rowStep
        label(p,caption,left,top+3,colWidth-78,12,C.text)
        local edit=input(p,left+colWidth-72,top,72,rowHeight,'');edit:SetMaxLetters(12)
        edit:SetScript('OnTextChanged',function()
            if not p.loading and p.editable then p.dirty=true;p.status:SetText('Unsaved changes / click Save settings') end
        end)
        p.fields[#p.fields+1]=edit
        return edit
    end
    local function afterFields(n,gap) y=y+math.ceil(n/2)*rowStep+gap end
    heading('EP values')
    for i,key in ipairs(A.Model.BossFlags) do p.ep[key]=field(A.Model.BossLabels[key],i) end
    local epCount=#A.Model.BossFlags
    p.wipe=field('Wipe penalty',epCount+1)
    p.attendanceEP=field('On-time attendance',epCount+2)
    for i,award in ipairs(A.Rules.RaidAwards) do
        p[award.key]=field(award.label..' (/rr '..award.command..')',epCount+2+i)
    end
    afterFields(epCount+2+#A.Rules.RaidAwards,8)
    heading('GP / item factors')
    p.reference=field('Reference item level',1)
    p.referenceGP=field('GP at reference item level',2);afterFields(2,0)
    for i,q in ipairs(A.Rules.QualityGroups) do p.quality[q[1]]=field(q[2]..' multiplier',i) end
    p.onyxiaGP=field('Head of Onyxia (GP)',#A.Rules.QualityGroups+1)
    afterFields(#A.Rules.QualityGroups+1,0)
    label(p,'GP = round(reference GP x 1.03^(ilvl - reference ilvl) x slot x quality)',18,y,w-36,12,C.text);y=y+24
    for i,slot in ipairs(A.Rules.EditorSlots) do p.gp[slot[1]]=field(slot[2],i) end
    afterFields(#A.Rules.EditorSlots,8)
    p.bidSeconds=field('Loot bidding (5-300 sec)',1)
    p.sitFactor=field('Situational BiS (0-1)',2)
    p.minorFactor=field('Minor Upgrade (0-1)',3)
    p.osFactor=field('OS factor (0-1)',4)
    p.pvpFactor=field('PvP factor (0-1)',5)
    p.status=label(p,'',18,h-72,colWidth,12,C.muted)
    label(p,'Changes apply to future loot sessions and awards.',right,h-72,colWidth,11,C.muted)
    p.save=button(p,'Save settings',w-184,h-44,166,30,function()
        A.Safe(function()
            assert(p.database==A.Data(),'Databaze se zmenila; otevri Settings znovu.')
            assert(A.Access.CanEdit(p.database),'Guild settings are read-only for your rank.')
            local function value(edit) return tonumber((edit:GetText():gsub(',','.'))) end
            local rules={bossEP={},gpFactors={},qualityFactors={},referenceIlvl=value(p.reference),wipeEP=value(p.wipe),bidSeconds=assert(value(p.bidSeconds),'Enter a bidding duration in seconds.')}
            rules.attendanceEP=assert(value(p.attendanceEP),'Enter attendance EP.')
            for _,award in ipairs(A.Rules.RaidAwards) do
                rules[award.key]=assert(value(p[award.key]),'Enter EP for '..award.label..'.')
            end
            rules.referenceGP=assert(value(p.referenceGP),'Enter GP at reference item level.')
            rules.sitFactor=assert(value(p.sitFactor),'Enter a Sit factor.')
            rules.minorFactor=assert(value(p.minorFactor),'Enter a Minor Upgrade factor from 0 to 1.')
            rules.pvpFactor=assert(value(p.pvpFactor),'Enter a PvP factor.')
            rules.osFactor=assert(value(p.osFactor),'Enter an OS factor from 0 to 1.')
            rules.onyxiaGP=assert(value(p.onyxiaGP),'Enter GP for Head of Onyxia.')
            assert(rules.wipeEP~=nil,'Wipe penalty: zaporne cele cislo od -10000 do -1.')
            for key,edit in pairs(p.ep) do rules.bossEP[key]=value(edit) end
            assert(value(p.gp.libram),'Choose a common factor for Libram / Idol / Totem.')
            for key,edit in pairs(p.gp) do rules.gpFactors[key]=assert(value(edit),'Enter a valid GP factor: '..key) end
            rules.gpFactors.totem=rules.gpFactors.libram
            for key,edit in pairs(p.quality) do rules.qualityFactors[key]=value(edit) end
            A.Rules.Save(p.database,rules);p.dirty=false;U.RefreshPointSettings(true)
            U.Status('Guild settings saved.')
        end)
    end,true,14)
    p.reset=button(p,'Load defaults',18,h-44,160,30,function()
        if p.database~=A.Data() or not A.Access.CanEdit(p.database) then U.RefreshPointSettings(true);return end
        U.RefreshPointSettings(true,A.Rules.Defaults());p.dirty=true;p.status:SetText('Defaults loaded / click Save settings')
    end,false,14)
end
function U.RefreshPointSettings(force,defaults)
    local p=U.pointSettings;if not p then return end
    local db=A.Data()
    local editable=A.Access.CanEdit(db)
    if not force and p.database==db and p.rules==db.rules and p.editable==editable then return end
    if not force and editable and p.editable and p.dirty and p.database==db and A.Journal.Equal(p.rules,db.rules) then
        p.rules=db.rules;return -- an unrelated sync replaced the table, not these values
    end
    p.database=db;p.rules=db.rules;p.editable=editable;p.loading=true;p.dirty=false
    for _,edit in ipairs(p.fields) do
        if not editable then edit:ClearFocus() end
        if edit.SetEnabled then edit:SetEnabled(editable) end
        edit:EnableMouse(editable);edit:EnableKeyboard(editable)
        edit:GetParent():SetAlpha(editable and 1 or .82)
    end
    enabled(p.save,editable);enabled(p.reset,editable)
    local rules=defaults or A.Rules.Get(db)
    for key,edit in pairs(p.ep) do edit:SetText(tostring(rules.bossEP[key])) end
    for key,edit in pairs(p.gp) do edit:SetText(tostring(A.Rules.SlotFactor(rules,key))) end
    for _,q in ipairs(A.Rules.QualityGroups) do p.quality[q[1]]:SetText(tostring(rules.qualityFactors and rules.qualityFactors[q[1]] or q[3])) end
    p.bidSeconds:SetText(tostring(rules.bidSeconds or A.Rules.DefaultBidSeconds))
    p.wipe:SetText(tostring(rules.wipeEP or A.Rules.DefaultWipeEP))
    p.attendanceEP:SetText(tostring(rules.attendanceEP or A.Rules.DefaultAttendanceEP))
    for _,award in ipairs(A.Rules.RaidAwards) do
        p[award.key]:SetText(tostring(rules[award.key] or award.default))
    end
    p.referenceGP:SetText(tostring(rules.referenceGP or A.Rules.DefaultReferenceGP))
    p.osFactor:SetText(tostring(A.Rules.OSFactor(rules)))
    p.sitFactor:SetText(tostring(A.Rules.BidFactor(rules,'sit')))
    p.minorFactor:SetText(tostring(A.Rules.BidFactor(rules,'minor')))
    p.pvpFactor:SetText(tostring(A.Rules.BidFactor(rules,'pvp')))
    p.onyxiaGP:SetText(tostring(rules.onyxiaGP or A.Rules.DefaultOnyxiaGP))
    p.reference:SetText(tostring(rules.referenceIlvl))
    if editable and rules.gpFactors.libram~=rules.gpFactors.totem then
        p.gp.libram:SetText('')
        p.status:SetText(('Choose relic factor: Libram %s / Totem %s'):format(rules.gpFactors.libram,rules.gpFactors.totem))
    else
        p.status:SetText(editable and 'Guild settings / saved changes sync to the guild' or 'Guild settings / read only for your guild rank')
    end
    p.loading=false
end
local lootColumns={{'Date / time',0,170},{'Character Name',170,240},{'Main',410,190},{'Item',600,PAGE_WIDTH-736},{'GP',PAGE_WIDTH-136,100}}
-- Both live and archived sessions use one layout. Only a live session owned by
-- the current ML can enable award controls. All prices here are display data.
do
local msColor,osColor={1,.82,.46,1},{.55,.76,1,1}
local green={.52,.90,.58,1}
local bidOrder={'ms','sit','minor','os','pvp'}
local bidNames={ms='Main Spec',sit='Sit BiS',minor='Minor Upgrade',os='Offspec',pvp='PvP'}
local function bidKind(o,name,discounted)
    local kind=o.kinds and o.kinds[name]
    if bidNames[kind] then return kind end
    if discounted or kind==true or o.os and o.os[name] then return 'os' end
    return 'ms'
end
local function bidCost(o,kind,full,offspec)
    if kind=='ms' then return full end
    if kind=='os' then return offspec end
    local factor=o[kind..'Factor']
    if full~=nil and factor~=nil then return A.Rules.BidCost(full,factor) end
end
local function gpText(n) return n~=nil and (n..' GP') or '—' end
local function right(f) f:SetJustifyH('RIGHT');return f end
local function fitTooltip(tip,slot)
    local scale=math.min(slot.fillAvailable and math.huge or 1.35,slot:GetWidth()/math.max(1,tip:GetWidth()),slot:GetHeight()/math.max(1,tip:GetHeight()))
    if scale>0 and math.abs(tip:GetScale()-scale)>.0001 then tip:SetScale(scale) end
end
local function line(parent,x,y,w)
    local t=parent:CreateTexture(nil,'ARTWORK');t:SetTexture(FLAT);t:SetSize(w,1)
    t:SetPoint('TOPLEFT',x,-y);t:SetVertexColor(.42,.34,.21,.8);return t
end
local function buildItem(p,w,h)
    local left=box(p,0,46,w,h,C.panel);p.left=left
    left.bg:SetAlpha(.42)
    local rim=box(left,18,16,66,66,C.bg);S.CreateInset(rim)
    p.icon=rim:CreateTexture(nil,'ARTWORK');p.icon:SetSize(58,58);p.icon:SetPoint('CENTER')
    p.item=label(left,'',98,14,w-118,21);p.item:SetHeight(68);p.item:SetWordWrap(true)
    line(left,18,93,w-36)
    local slot=CreateFrame('Frame',nil,left);p.tipSlot=slot
    local header=103
    local priceY=h-174
    if p.archive then
        slot:SetPoint('TOPLEFT',16,-header);slot:SetSize(w-32,priceY-header-10)
    else
        -- Active session layout uses the exported margins inside the item panel.
        slot:SetPoint('TOPLEFT',left,'TOPLEFT',21,-105)
        slot:SetSize(w-44,h-126)
        slot.fillAvailable=true
    end
    p.loading=label(slot,'Loading item…',0,20,w-32,15,C.muted);p.loading:SetJustifyH('CENTER')
    -- The client's ordinary GameTooltip belongs to whatever is under the
    -- cursor. A named, separately owned tooltip retains the complete item.
    local name=p.archive and 'RedoubtArchivedItemTooltip' or 'RedoubtSessionItemTooltip'
    local tip=CreateFrame('GameTooltip',name,slot,'GameTooltipTemplate');p.itemTip=tip
    tip:EnableMouse(false);tip:Hide()
    if tip.HookScript then
        tip:HookScript('OnSizeChanged',function()
            if p.tipKey and tip:IsShown() then fitTooltip(tip,slot) end
        end)
    end
    p:SetScript('OnHide',function() tip:Hide();p.tipKey=nil end)
    if not p.archive then return end
    local width=(w-44)/2
    local function price(x,title,color)
        local panel=box(left,x,priceY,width,72,C.bg);S.CreateInset(panel)
        label(panel,title,12,7,width-24,14,color,'helper'):SetJustifyH('CENTER')
        local value=label(panel,'',8,30,width-16,22,C.text)
        value:SetJustifyH('CENTER');return value
    end
    p.msPrice=price(18,'Your Main Spec',msColor)
    p.osPrice=price(26+width,'Your Offspec',osColor)
    label(left,'Source',20,h-91,112,14,C.muted)
    label(left,'Announced by',20,h-65,112,14,C.muted)
    p.source=right(label(left,'',133,h-91,w-153,15,C.text))
    p.owner=right(label(left,'',133,h-65,w-153,15,C.text))
    p.stamp=right(label(left,'',20,h-39,w-40,13,C.muted))
end
local function showItem(p,o,s)
    local ref=s and s.link~=o.i and s.link or o.ref or o.i
    local name,link,quality,icon=A.Compat.ItemDetails(ref)
    p.icon:SetTexture(icon);p.item:SetText(name);p.item:SetTextColor(A.Compat.ItemQualityColor(o.q or quality))
    if p.archive then
        p.owner:SetText(charLabel(s and s.originalOwner or o.origin or o.owner))
        p.source:SetText(A.Group.OfferSource(o,s) or (o.dk and 'Raid drop' or o.v==0 and '…' or 'Bags'))
        p.stamp:SetText(date('%d.%m.%Y  %H:%M',o.e-(o.duration or A.Rules.DefaultBidSeconds)))
    end
    if quality==nil and p.requestedItem~=o.i then p.requestedItem=o.i;A.Compat.RequestItem(o.i) end
    local tip,slot=p.itemTip,p.tipSlot
    if ref==o.i and A.Compat.Item(link)==o.i then ref=link end
    if p.tipKey==ref and tip:IsShown() and p.tipQuality==quality then return end
    p.tipKey=nil
    tip:Hide();tip:SetOwner(slot,'ANCHOR_NONE');tip:SetScale(1);tip:ClearLines()
    tip:SetClampedToScreen(false);tip:SetFrameStrata('DIALOG');tip:SetFrameLevel(slot:GetFrameLevel()+1)
    local ok=pcall(tip.SetHyperlink,tip,ref)
    if not ok or tip:NumLines()==0 then
        p.tipKey=nil;tip:Hide();p.loading:Show();return
    end
    tip:Show()
    local anchor=p.archive and 'TOP' or 'CENTER'
    fitTooltip(tip,slot);tip:ClearAllPoints();tip:SetPoint(anchor,slot,anchor,0,0)
    p.tipKey,p.tipQuality=ref,quality;p.loading:Hide()
end
local function openRecipientPicker(card,session)
    local picker=U.recipientPicker
    if not picker then
        picker=CreateFrame('Button','RedoubtRaidToolRecipientPicker',U.frame);U.recipientPicker=picker
        picker:SetAllPoints();picker:SetFrameLevel(U.frame:GetFrameLevel()+40)
        picker:SetScript('OnClick',function(self) self:Hide() end)
        local panel=CreateFrame('Frame',nil,picker);picker.panel=panel
        panel:SetPoint('CENTER');panel:SetFrameLevel(picker:GetFrameLevel()+1);panel:EnableMouse(true)
        fill(panel,C.bg);S.CreateContentPanel(panel)
        label(panel,'Select raid character',14,10,360,18,C.gold,'section')
        button(panel,'Close',630,5,80,30,function() picker:Hide() end)
        picker.rows={}
        local function refresh()
            if not picker.card:IsVisible() or picker.card.manageSession()~=picker.session or not A.Loot.CanDispose(picker.session) then picker:Hide();return end
            local names={}
            for _,member in ipairs(A.Loot.Roster()) do names[#names+1]=member.name end
            table.sort(names)
            panel:SetSize(720,54+math.max(1,math.ceil(#names/3))*30)
            for i,name in ipairs(names) do
                local b=picker.rows[i]
                if not b then
                    b=button(panel,'',10+((i-1)%3)*234,40+math.floor((i-1)/3)*30,230,28,function(self)
                        A.Safe(function()
                            assert(picker.card.manageSession()==picker.session,'Loot session changed.')
                            A.Loot.Assign(picker.session,self.character)
                            picker:Hide();U.Refresh()
                        end)
                    end,false,14)
                    picker.rows[i]=b
                end
                b.character=name;b.caption:SetText(charLabel(name));b:Show()
            end
            for i=#names+1,#picker.rows do picker.rows[i]:Hide() end
        end
        picker.refresh=refresh;picker:SetScript('OnEvent',refresh)
        picker:SetScript('OnHide',function(self) self:UnregisterEvent('GROUP_ROSTER_UPDATE');self.card=nil;self.session=nil end)
        tinsert(UISpecialFrames,'RedoubtRaidToolRecipientPicker')
    end
    picker.card=card;picker.session=session;picker:RegisterEvent('GROUP_ROSTER_UPDATE')
    picker:Show();picker.refresh()
end
local function buildActions(p,parent,w,y,h)
    local footer=box(parent,16,y,w-32,h,C.bg);S.CreateInset(footer)
    local inner=w-64
    p.action=label(footer,'',16,10,inner-315,15,C.gold,'section')
    p.recipient=label(footer,'',16,36,inner-315,17,C.text)
    p.bidType=right(label(footer,'',inner-286,28,155,17,C.text))
    p.cost=right(label(footer,'',inner-128,23,144,22,C.gold))
    local top=h-56
    local function action(title,x,width,fn,primary)
        local b=button(footer,title,16+x,top,width,40,function() A.Safe(fn) end,primary,15)
        if primary then S.SetButtonState(b,true,false);b.caption:SetTextColor(unpack(msColor)) end
        return b
    end
    local function session()
        if not p.archive then return A.Group.ManagedSession(p.offer) end
    end
    p:HookScript('OnHide',function() if U.recipientPicker and U.recipientPicker.card==p then U.recipientPicker:Hide() end end)
    p.manageSession=session
    p.cancel=action('Cancel',0,106,function() A.Loot.Cancel(assert(session())) end)
    p.reassign=action('Other raider…',116,158,function()
        openRecipientPicker(p,assert(session()))
    end)
    p.withdraw=action('Withdraw bid',112,122,function() A.Group.WithdrawBid(p.offer) end)
    local bidX,gap=240,5
    local bidWidth=(inner-bidX-(#bidOrder-1)*gap)/#bidOrder
    p.bidButtons={}
    for i,kind in ipairs(bidOrder) do
        local x=bidX+(i-1)*(bidWidth+gap)
        local b=button(footer,bidNames[kind],16+x,top,bidWidth,40,function()
            A.Safe(function() A.Group.SendBid(p.offer,kind) end)
        end,false,13)
        b.caption:ClearAllPoints();b.caption:SetPoint('TOPLEFT',4,-1)
        b.caption:SetWidth(bidWidth-8)
        if kind=='ms' then b.caption:SetTextColor(unpack(msColor))
        elseif kind=='os' then b.caption:SetTextColor(unpack(osColor)) end
        b.price=label(b,'',4,18,bidWidth-8,13,C.muted)
        b.price:SetJustifyH('CENTER')
        p.bidButtons[kind]=b
    end
    p.confirm=action('Confirm award',inner-196,196,function()
        local s=not p.archive and A.Group.OwnSession(p.offer)
        A.Loot.Confirm(assert(s,'This award is no longer pending.'))
    end,true)
    p.bank=action('Guild Bank',inner-500,138,function() A.Loot.Dispose(assert(session()),'banked') end)
    p.disenchant=action('Disenchant',inner-352,146,function() A.Loot.Dispose(assert(session()),'disenchanted') end)
    p.undo=action('Undo GP',inner-142,142,function()
        local s=assert(session())
        U.Dialog('Undo loot GP',{{'Reason',''}},function(v) A.Loot.Undo(s,v[1]) end,
            'This reverses the GP charge. The item stays with its recipient.')
    end)
end
local function buildCompetition(p,width,height)
    local h=height-46
    local leftWidth=math.floor(width*.33)
    buildItem(p,leftWidth,h)
    local x=leftWidth+12;local w=width-x
    local panel=box(p,x,46,w,h,C.panel);p.right=panel
    panel.bg:SetAlpha(.42)
    p.status=label(panel,'',20,13,w-206,21,C.gold,'section')
    p.timer=right(label(panel,'',w-188,11,166,23,msColor))
    local track=box(panel,20,51,w-40,4,C.line)
    p.progress=track:CreateTexture(nil,'ARTWORK');p.progress:SetTexture(FLAT)
    p.progress:SetPoint('TOPLEFT');p.progress:SetVertexColor(unpack(C.gold));p.progress:SetHeight(4)
    label(panel,'Bidders',20,62,220,16,C.text,'section')
    p.count=right(label(panel,'',246,62,w-266,15,C.muted))
    local headerY,rowY,rowHeight=94,126,32
    local visibleRows=math.floor((h-144-rowY)/rowHeight)
    local tableWidth=w-54
    local columns={};local left=0
    local layout=p.archive
        and {{'Character',.25},{'Main',.21},{'Bid',.15},{'Priority',.13},{'Rank'}}
        or {{'Character',.30},{'Main',.25},{'Bid',.19},{'Priority'}}
    for i,def in ipairs(layout) do
        local colWidth=i==#layout and tableWidth-left or math.floor(tableWidth*def[2])
        columns[i]={def[1],left,colWidth};left=left+colWidth
    end
    local header=tableHeading(panel,16,headerY,tableWidth,32,columns)
    for _,c in ipairs(columns)do label(header,c[1],c[2]+10,4,c[3]-20,15,C.heading) end
    local badgeWidth=86
    p.rows={}
    for i=1,visibleRows do
        local row=box(panel,16,rowY+(i-1)*rowHeight,tableWidth,rowHeight,i%2==0 and C.bg or C.row)
        S.CreateRosterRow(row,columns);row.cells={}
        for j,c in ipairs(columns)do row.cells[j]=label(row,'',c[2]+10,4,c[3]-20,15,C.text,'helper') end
        row.winnerBadge=right(label(row,'|TInterface\\RaidFrame\\ReadyCheck-Ready:16:16|t Winner',tableWidth-badgeWidth,4,badgeWidth-8,14,green,'helper'))
        row.lastWidth=columns[#columns][3]-20
        row.mark=row:CreateTexture(nil,'ARTWORK');row.mark:SetTexture(FLAT)
        row.mark:SetSize(3,rowHeight-1);row.mark:SetPoint('TOPLEFT')
        row.pick=CreateFrame('Button',nil,row);row.pick:SetAllPoints(row)
        local hover=row.pick:CreateTexture(nil,'HIGHLIGHT');hover:SetAllPoints();hover:SetTexture(FLAT)
        hover:SetVertexColor(1,.83,.5,.1)
        row.pick:SetScript('OnClick',function()
            if row.character then A.Safe(function() A.Loot.Assign(assert(p.manageSession()),row.character) end) end
        end)
        p.rows[i]=row
    end
    p.noBids=label(panel,'',16,rowY+visibleRows*rowHeight/2-14,tableWidth,17,C.muted)
    p.noBids:SetJustifyH('CENTER')
    p.slider=CreateFrame('Slider',nil,panel);p.slider:SetSize(14,visibleRows*rowHeight)
    p.slider:SetPoint('TOPRIGHT',-16,-rowY);p.slider:SetOrientation('VERTICAL')
    fill(p.slider,C.bg);S.CreateInset(p.slider)
    local thumb=p.slider:CreateTexture(nil,'OVERLAY');thumb:SetSize(12,32)
    thumb:SetTexture(FLAT);thumb:SetVertexColor(.55,.47,.30,1);p.slider:SetThumbTexture(thumb)
    p.slider:SetMinMaxValues(0,0);p.slider:SetValueStep(1);p.slider:SetObeyStepOnDrag(true)
    p.slider:SetScript('OnValueChanged',function(_,v)
        if not p.updating then p.offset=math.floor(v+.5);U.RefreshLootView(p,p.offer) end
    end)
    panel:EnableMouseWheel(true);panel:SetScript('OnMouseWheel',function(_,delta)
        if p.offer then p.offset=math.max(0,(p.offset or 0)-delta*3);U.RefreshLootView(p,p.offer) end
    end)
    local y=rowY+visibleRows*rowHeight+12
    buildActions(p,panel,w,y,h-y-16)
end
local ranks={[7]='Guild Master',[6]='Officer',[5]='Carry',[4]='Core Raider',[3]='Raider',[2]='Member',[1]='Newbie',[0]='Alt'}
local function renderBids(p,o,who,main,confirmed,picking,bidding)
    local bids=A.Loot.DisplayBids(o)
    local me=A.Compat.RosterNameKey(A.Compat.Actor())
    local target=who and A.Compat.FullNameKey(who)
    local waiting=o.waiting or {}
    local mine,focus
    local counts={ms=0,sit=0,minor=0,os=0,pvp=0}
    for _,name in ipairs(waiting) do bids[#bids+1]={name,'—',nil,'waiting'} end
    for i,r in ipairs(bids) do
        if i<=#o.r then
            local kind=bidKind(o,r[1])
            counts[kind]=counts[kind]+1
        end
        if me and A.Compat.RosterNameKey(r[1])==me then mine=r end
        if target and A.Compat.FullNameKey(r[1])==target then
            focus=i;main=main or r[2]
        end
    end
    -- A manual choice can be outside the bid list. Its display row must never
    -- count as a bid, or change the ordering of the actual bids.
    if target and not focus then
        table.insert(bids,1,{who,main or '—',nil,'manual'});focus=1
    end
    if focus and (p.focus~=target or p.confirmed~=confirmed) then
        if focus<=p.offset or focus>p.offset+#p.rows then p.offset=focus-1 end
    end
    p.focus,p.confirmed=target,confirmed
    local maxOffset=math.max(0,#bids-#p.rows)
    p.offset=math.max(0,math.min(p.offset,maxOffset))
    for i,row in ipairs(p.rows) do
        local index=p.offset+i;local r=bids[index]
        local selected=focus==index
        local won=selected and confirmed
        row:SetShown(r~=nil);row.character=r and r[1]
        row.winnerBadge:SetShown(won)
        row.cells[#row.cells]:SetWidth(row.lastWidth-(won and row.winnerBadge:GetWidth()+6 or 0))
        row.pick:SetShown(not not (r and picking and r[4]~='waiting' and r[4]~='manual'))
        row.mark:SetShown(selected);row.mark:SetVertexColor(unpack(won and green or msColor))
        row.bg:SetVertexColor(unpack(won and {.16,.24,.12,1} or selected and {.27,.17,.065,1} or i%2==0 and C.bg or C.row))
        row.bg:SetAlpha((won or selected) and .95 or .60)
        if r then
            local kind=bidKind(o,r[1])
            local spec=bidNames[kind]
            if r[4]=='manual' then spec='—'
            elseif kind=='ms' then spec='|cffffd578Main Spec|r'
            elseif kind=='os' then spec='|cff81b7ffOffspec|r'
            elseif kind=='minor' and p.archive then spec='Minor' end
            row.cells[1]:SetText(charLabel(r[1]))
            row.cells[2]:SetText(A.Model.DisplayMain(A.Data(),r[2]))
            row.cells[3]:SetText(spec)
            row.cells[4]:SetText(r[3] and fmt(r[3]) or '—')
            if p.archive then
                row.cells[5]:SetText(r[4]=='waiting' and 'Pending' or r[4]=='alt' and 'Alt' or ranks[r[5]] or '—')
            end
        end
    end
    p.noBids:SetShown(#bids==0);p.noBids:SetText(bidding and 'Waiting for the first bid' or 'No bids')
    local summary=('%d MS  /  %d Sit  /  %d Minor  /  %d OS  /  %d PvP'):format(
        counts.ms,counts.sit,counts.minor,counts.os,counts.pvp)
    p.count:SetText(summary..(#waiting>0 and '  /  '..#waiting..' pending' or ''))
    p.updating=true;p.slider:SetMinMaxValues(0,maxOffset);p.slider:SetValue(p.offset);p.slider:SetShown(maxOffset>0);p.updating=false
    return mine,main
end
local statuses={pending='Awaiting confirmation',delivered='Delivered / awaiting confirmation',
    undone='GP reversed',review='Bidding closed',cancelled='Cancelled',bidding='Awaiting result'}
function U.RefreshLootView(p,o)
    if not o then return end
    if p.offerID~=o.id then p.offerID=o.id;p.offset=0;p.focus=nil;p.requestedItem=nil end
    p.offer=o
    local d=A.Data()
    local saved=A.Group.SessionForOffer(o)
    showItem(p,o,saved)
    local ms,os=A.ItemPrice.SessionCosts(o)
    if p.archive then
        p.msPrice:SetText(gpText(ms));p.osPrice:SetText(gpText(os))
    end
    local remaining=math.max(0,o.e-A.Compat.Now())
    local live=not p.archive and o.s=='bidding' and remaining>0 and A.Group.ActiveOffer()
    local bidding=live and live.id==o.id
    local managed=p.manageSession()
    local editable=managed and A.Access.CanEdit(d) and A.Loot.IsML()
    local picking=editable and (o.s=='pending' or o.s=='review')
    local confirmed=o.s=='awarded' or o.s=='undone'
    local who,main,cost,off
    if confirmed then
        who,main,cost=A.Compat.Text(o.w),o.main or (saved and saved.main),o.gp
        off=saved and saved.quote and saved.quote.osFactor~=nil
    elseif o.s=='pending' or o.s=='delivered' then
        if managed then
            local quote
            who,main,quote=A.Loot.Selection(managed)
            if quote then cost=quote.cost;off=quote.osFactor~=nil end
        else
            who,main,cost=o.selected,o.pickMain,o.pickGP
        end
    end
    if who then
        main=main or d.characters[who]
        off=off or o.os and o.os[who]
        if cost==nil and d.classes[who] then
            local full,discount=A.ItemPrice.SessionCosts(o,d.classes[who])
            cost=bidCost(o,bidKind(o,who,off),full,discount)
        end
    end
    local status=bidding and 'Bidding open' or o.s=='awarded' and (o.given==false and 'Awarded / awaiting trade' or 'Awarded / delivered')
        or A.Model.LootDestinations[o.s] or statuses[o.s] or o.s
    p.status:SetText(status)
    p.timer:SetText(bidding and string.format('%d:%02d',math.floor(remaining/60),remaining%60) or '')
    p.timer:SetTextColor(unpack(remaining<=5 and {1,.48,.35,1} or msColor))
    p.progress:SetShown(not not bidding)
    if bidding then
        local ratio=math.min(1,remaining/math.max(1,o.duration or A.Rules.DefaultBidSeconds))
        p.progress:SetWidth(math.max(1,(p.right:GetWidth()-40)*ratio))
    end
    local mine
    mine,main=renderBids(p,o,who,main,confirmed,picking,bidding)
    local canDispose=picking and A.Loot.CanDispose(managed)
    local own=not p.archive and A.Group.OwnSession(o)
    local action,detail
    if bidding then
        action='Your bid'
        if mine then
            cost=bidCost(o,bidKind(o,mine[1]),ms,os)
            detail=mine[4]=='waiting' and 'Waiting for character verification' or charLabel(mine[1])
        else
            detail=ms and 'No bid placed' or 'No price available for your class'
        end
    elseif who then
        action=confirmed and (o.s=='undone' and 'Award reversed' or 'Winner') or 'Selected recipient'
        detail=charLabel(who)..'   /   '..A.Model.DisplayMain(d,main or '—')
    elseif canDispose and #o.r==0 and not next(o.waiting or {}) then
        action='No bids';detail='Choose a destination or another raider.'
    elseif picking then
        action='Select a recipient';detail='Choose a bidder or another raider.'
    else
        action=A.Model.LootDestinations[o.s] or (o.s=='cancelled' and 'Session cancelled' or 'Awaiting the Master Looter')
        detail=''
    end
    p.action:SetText(action);p.recipient:SetText(detail)
    local bidder=who or bidding and mine and mine[1]
    local selected=bidder and bidKind(o,bidder,off)
    p.bidType:SetText(bidNames[selected] or '')
    p.bidType:SetTextColor(unpack(selected=='ms' and msColor or osColor))
    p.cost:SetText((who or bidding and mine) and gpText(cost) or '')
    local function visible(b,on) b:SetShown(not not on);enabled(b,on) end
    for kind,b in pairs(p.bidButtons) do
        local price=bidCost(o,kind,ms,os)
        b.price:SetText(gpText(price))
        visible(b,bidding and price~=nil and (kind~='os' or A.Group.SupportsOS(o)))
        S.SetButtonState(b,bidding and selected==kind,false)
    end
    visible(p.withdraw,bidding and mine)
    visible(p.confirm,own and who and cost~=nil)
    visible(p.bank,canDispose);visible(p.disenchant,canDispose)
    visible(p.cancel,editable and (o.s=='bidding' or picking))
    visible(p.reassign,picking);visible(p.undo,editable and o.s=='awarded')
end
function U.BuildLootTab(parent)
    local height=L.contentHeight-46
    local p=box(parent,0,46,PAGE_WIDTH,height,C.bg);U.lootTabPanel=p
    S.SetSurface(p.bg,'Loot')
    p.title=label(p,'Active Loot Session',20,16,PAGE_WIDTH-40,20,C.gold,'section')
    p.empty=label(p,'No loot competition has been announced yet.',20,82,PAGE_WIDTH-40,16,C.muted)
    local card=CreateFrame('Frame',nil,p);p.card=card
    card:SetAllPoints(p);buildCompetition(card,PAGE_WIDTH,height)
    local function navigate(step)
        local entry=p.list and p.list[(p.index or 1)+step]
        if entry then U.browseLoot=entry.id;U.RefreshLootTab() end
    end
    p.older=button(p,'Previous session',PAGE_WIDTH-300,10,148,26,function() navigate(1) end,false,12)
    p.newer=button(p,'More recent',PAGE_WIDTH-144,10,124,26,function() navigate(-1) end,false,12)
    p:Hide()
end
function U.LiveOffer(id)
    if not A.Access.CanEdit(A.Data()) then
        if U.lootTabShown and U.view=='Raid' and U.frame and U.frame:IsShown() then U.browseLoot=nil;U.RefreshLootTab() end
        return
    end
    U.browseLoot=nil
    U.Create();if U.dialog and U.dialog:IsShown() then return end
    U.view='Raid';U.offset=0;U.buffShown=false;U.dropShown=false;U.lootTabShown=true;U.frame:Show();U.Refresh()
end
function U.RefreshLootTab()
    local p=U.lootTabPanel
    if not p or not U.lootTabShown or U.view~='Raid' or not U.frame:IsShown() then return end
    local list,k=A.Group.TabSessions()
    if p.scope~=k then U.browseLoot=nil;p.scope=k;p.card.offerID=nil end
    local index=1
    if U.browseLoot then
        local found=false
        for i,o in ipairs(list) do if o.id==U.browseLoot then index=i;found=true;break end end
        if not found then U.browseLoot=nil end
    end
    local offer=list[index]
    p.list,p.index=list,index
    p.older:SetShown(index<#list);p.newer:SetShown(index>1)
    p.title:SetText(offer and ('Raid loot session  /  '..(#list-index+1)..' of '..#list) or 'Active Loot Session')
    p.empty:SetText(k and 'No loot sessions in this raid yet.' or 'No active raid session.')
    p.empty:SetShown(not offer);p.card:SetShown(offer~=nil)
    if offer then U.RefreshLootView(p.card,offer) else p.card.offer=nil end
end
local function awardSession(d,e)
    local s=e and e.lootSession and A.Loot.Sessions(d)[e.lootSession]
    if s and s.id==e.lootSession and s.item==e.item and s.raid==e.raid and (not e.id or s.eventID==e.id) then return s end
end
local function showArchive(p,s)
    if not p.detail then
        local overlay=box(p,4,4,PAGE_WIDTH-8,L.contentHeight-8,C.bg);p.detail=overlay
        S.SetSurface(overlay.bg,'Loot')
        overlay:SetFrameLevel(p:GetFrameLevel()+8);overlay:EnableMouse(true)
        overlay.title=label(overlay,'',18,12,PAGE_WIDTH-280,18,C.gold,'section')
        local card=CreateFrame('Frame',nil,overlay);overlay.card=card;card.archive=true;card:SetAllPoints(overlay)
        buildCompetition(card,PAGE_WIDTH-8,L.contentHeight-8)
        button(overlay,'Back to Award History',PAGE_WIDTH-220,9,190,28,function() overlay:Hide() end,false,13)
        overlay:SetScript('OnHide',function() card.offer=nil;overlay.session=nil;overlay.database=nil end)
    end
    local d=A.Data();local overlay=p.detail;local raid=d.raids[s.raid]
    overlay.database,overlay.session=d,s
    overlay.title:SetText('Archived loot session'..(raid and '  /  '..raid.name or ''))
    overlay:Show();U.RefreshLootView(overlay.card,A.Group.Snapshot(d,s))
end
function U.BuildLoot(parent)
    local p=S.CreateSection(parent,'Award History',L.contentX,L.contentY,PAGE_WIDTH,L.contentHeight,label,nil,'Loot')
    U.pages.Loot=p;U.lootOffset=0
    local sessionX=PAGE_WIDTH-18-188
    local searchWidth=sessionX-18-10
    U.lootSearch=input(p,18,48,searchWidth,30,'');U.lootSearch:SetMaxLetters(100)
    U.lootSearchHint=label(U.lootSearch:GetParent(),'Search character / Main / item',10,5,searchWidth-20,13,C.muted)
    U.lootSearch:SetScript('OnTextChanged',function() U.lootOffset=0;U.RefreshLoot() end)
    button(p,'Active Loot Session',sessionX,48,188,30,function() U.Show('Raid');U.lootTabShown=true;U.Refresh() end,false,14)
    local head=tableHeading(p,18,94,PAGE_WIDTH-58,32,lootColumns)
    for _,col in ipairs(lootColumns) do label(head,col[1],col[2]+10,6,col[3]-20,14,C.heading) end
    U.lootRows={}
    for i=1,15 do
        local row=CreateFrame('Button',nil,p);row:SetSize(PAGE_WIDTH-58,40);row:SetPoint('TOPLEFT',18,-(126+(i-1)*40))
        fill(row,i%2==0 and C.bg or C.row):SetAlpha(.66);S.CreateRosterRow(row,lootColumns)
        row.cells={}
        for j,col in ipairs(lootColumns) do
            local inset=j==4 and 44 or 10
            row.cells[j]=label(row,'',col[2]+inset,9,col[3]-inset-10,13,C.text,'helper')
        end
        row.icon=row:CreateTexture(nil,'ARTWORK');row.icon:SetSize(28,28);row.icon:SetPoint('TOPLEFT',608,-6)
        row:SetScript('OnClick',function(self)
            if self.database~=A.Data() then return end
            local s=awardSession(self.database,self.entry)
            if s then GameTooltip:Hide();showArchive(p,s) end
        end)
        row:SetScript('OnEnter',function(self)
            if not self.entry then return end
            GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
            if GameTooltip.SetHyperlink then A.ItemPrice.Hyperlink(GameTooltip,self.itemLink) else GameTooltip:SetText(self.itemName) end
            if self.entry.raidName then GameTooltip:AddLine(self.entry.raidName..(self.entry.source and (' / '..self.entry.source) or ''),1,.82,.3) end
            if self.entry.character then GameTooltip:AddLine(charLabel(self.entry.character)..(self.entry.main and (' / '..A.Model.DisplayMain(A.Data(),self.entry.main)) or ''),1,1,1) end
            if self.entry.state then GameTooltip:AddLine(self.entry.state,.85,.85,.85) end
            GameTooltip:AddLine(date('%d.%m.%Y %H:%M',self.entry.time)..(self.entry.delta and (' / '..fmt(self.entry.delta)..' GP') or ''),1,.82,.3)
            local price=self.entry.pricing
            if price and price.osFactor~=nil then
                local session=awardSession(self.database,self.entry)
                local kinds=session and A.Loot.BidKinds(session)
                local kind=kinds and kinds[session.winner]
                local title=bidNames[kind] or (session and bidNames.os or 'Discounted GP')
                GameTooltip:AddLine(title..' / '..price.msCost..' GP x '..price.osFactor..' = '..price.cost..' GP',.5,.75,1)
            elseif price and price.rule=='onyxia' then
                GameTooltip:AddLine('Head of Onyxia / fixed price: '..price.cost..' GP',.8,.8,.8)
            elseif price and price.rule=='unpriced' then
                GameTooltip:AddLine('No pricing rule / 0 GP',.8,.8,.8)
            elseif price then
                if price.tierReward or price.rule=='tier1' then GameTooltip:AddLine('Tier 1 reward / '..price.slot,.8,.8,.8) end
                GameTooltip:AddLine('Calculated GP / ilvl '..price.itemLevel..' / reference '..price.referenceIlvl..' / base '..(price.referenceGP or A.Rules.DefaultReferenceGP)..' GP',.8,.8,.8)
                GameTooltip:AddLine('Slot x'..price.slotFactor..' / quality x'..price.qualityFactor,.8,.8,.8)
            end
            if self.database==A.Data() and awardSession(self.database,self.entry) then
                GameTooltip:AddLine('Click to view this loot session.',.85,.78,.56)
            elseif self.entry.pendingSync then GameTooltip:AddLine('Full loot session is syncing.',.85,.78,.56)
            else GameTooltip:AddLine('No linked loot session.',.65,.65,.65) end
            GameTooltip:Show()
        end)
        row:SetScript('OnLeave',function() GameTooltip:Hide() end)
        U.lootRows[i]=row
    end
    U.lootEmpty=label(p,'',32,180,PAGE_WIDTH-64,15,C.muted);U.lootEmpty:SetJustifyH('CENTER')
    U.lootCount=label(p,'',20,L.contentHeight-44,PAGE_WIDTH-160,13,C.muted)
    p:SetScript('OnHide',function() if p.detail then p.detail:Hide() end end)
    local slider=CreateFrame('Slider',nil,p);U.lootSlider=slider
    slider:SetSize(18,15*40);slider:SetPoint('TOPRIGHT',-19,-126);slider:SetOrientation('VERTICAL')
    fill(slider,{.11,.067,.041,1});S.CreateInset(slider)
    local thumb=slider:CreateTexture(nil,'OVERLAY');thumb:SetSize(16,42)
    thumb:SetTexture('Interface\\Buttons\\WHITE8X8');thumb:SetVertexColor(.55,.47,.30,1);slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(0,0);slider:SetValueStep(1);slider:SetObeyStepOnDrag(true);slider:SetValue(0)
    slider:SetScript('OnValueChanged',function(_,value)
        if U.updatingLootSlider then return end
        U.lootOffset=math.floor(value+.5);U.PaintLoot()
    end)
    slider:EnableMouseWheel(true);slider:SetScript('OnMouseWheel',function(_,delta) slider:SetValue(U.lootOffset-delta*3) end)
    p:EnableMouseWheel(true);p:SetScript('OnMouseWheel',function(_,delta) if p.detail and p.detail:IsShown() then return end;U.lootOffset=math.max(0,math.min(math.max(0,(U.lootTotal or 0)-15),U.lootOffset-delta*3));U.PaintLoot() end)
end
end
function U.RefreshLoot()
    if not U.lootSearch or not A.db then return end
    local db=A.Data();local p=U.pages.Loot;local overlay=p.detail
    if overlay and overlay:IsShown() then
        local s=overlay.session
        local saved=s and A.Loot.Sessions(db)[s.id]
        if overlay.database~=db or not saved or s.raid~=saved.raid or s.item~=saved.item
            or s.guid~=saved.guid or s.startedAt~=saved.startedAt or s.owner~=saved.owner then overlay:Hide()
        else overlay.session=saved;U.RefreshLootView(overlay.card,A.Group.Snapshot(db,saved)) end
    end
    local query=U.lootSearch:GetText():lower();local list={}
    for _,entry in ipairs(A.Drops.AwardHistory(db)) do
        local name,link,quality,icon=A.Compat.ItemDetails(entry.item)
        if entry.displayName and name:match('^Item #%d+$') then name=entry.displayName end
        local when=date('%d.%m.%Y %H:%M',entry.time)
        local haystack=table.concat({charLabel(entry.character) or '',entry.character or '',entry.main or '',entry.item or '',name,when,entry.raidName or '',entry.source or '',entry.state or ''},' '):lower()
        if query=='' or haystack:find(query,1,true) then list[#list+1]={entry=entry,name=name,link=link,quality=quality,icon=icon,when=when} end
    end
    U.lootList=list
    U.PaintLoot()
end
function U.PaintLoot()
    local list=U.lootList;if not list then return end
    local db=A.Data();local query=U.lootSearch:GetText():lower()
    U.lootTotal=#list;U.lootOffset=math.max(0,math.min(U.lootOffset or 0,math.max(0,#list-15)))
    U.updatingLootSlider=true
    U.lootSlider:SetMinMaxValues(0,math.max(0,#list-15));U.lootSlider:SetValue(U.lootOffset)
    U.lootSlider:EnableMouse(#list>15);U.lootSlider:SetAlpha(#list>15 and 1 or .35);U.updatingLootSlider=nil
    for i,row in ipairs(U.lootRows) do
        local data=list[U.lootOffset+i]
        if data then
            local e=data.entry;row.database=db;row.entry=e;row.itemName=data.name;row.itemLink=data.link;row:Show()
            local values={data.when,charLabel(e.character),A.Model.DisplayMain(A.Data(),e.main) or '—',data.name,e.delta~=nil and fmt(e.delta) or '—'}
            for j,v in ipairs(values) do row.cells[j]:SetText(v) end
            row.icon:SetTexture(data.icon)
            local c=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.quality or data.quality]
            row.cells[4]:SetTextColor(unpack(c and {c.r,c.g,c.b,1} or C.text))
        else row.entry=nil;row:Hide() end
    end
    U.lootEmpty:SetText(#list==0 and (query~='' and 'No matching loot records.' or 'No loot recorded yet.') or '')
    U.lootCount:SetText(string.format('%d-%d / %d loot records  /  newest first',#list>0 and U.lootOffset+1 or 0,math.min(U.lootOffset+15,#list),#list))
    U.lootSearchHint:SetShown(query=='')
end
local bossIcons={
    ['Onyxia']='INV_Misc_Head_Dragon_01',
    ['Nythus the Dreambound']='INV_Misc_Head_Dragon_Green',
}
local DROP_ROWS=20
local dropColors={[3]={0,.44,.87,1},[4]={.64,.21,.93,1},[5]={1,.5,0,1}}
function U.BuildDrop(parent)
    local p=box(parent,0,86,L.contentWidth,704,C.panel,'Loot');U.dropPanel=p;U.dropOffset=0
    label(p,'Drop',20,10,160,20,C.gold,'section')
    U.dropSummary=label(p,'',190,14,L.contentWidth-220,13,C.muted);U.dropSummary:SetJustifyH('RIGHT')
    local w=L.contentWidth-52
    local columns={{'Drop time',0,86},{'',86,30},{'Source',116,180},{'',296,30},{'Item',326,w-704},{'Awarded to:',w-378,308},{'Given?',w-70,70}}
    local header=tableHeading(p,12,50,w,32,columns)
    for _,col in ipairs(columns)do label(header,col[1],col[2]+8,6,col[3]-16,13,C.heading)end
    U.dropRows={}
    for i=1,DROP_ROWS do
        local row=CreateFrame('Button',nil,p);row:SetPoint('TOPLEFT',12,-(82+(i-1)*28));row:SetSize(w,28)
        fill(row,i%2==0 and C.bg or C.row):SetAlpha(.66);S.CreateRosterRow(row,columns);row.cells={}
        for j,col in ipairs(columns)do row.cells[j]=label(row,'',col[2]+8,3,col[3]-16,12,C.text,'helper')end
        row.icon=row:CreateTexture(nil,'ARTWORK');row.icon:SetSize(22,22);row.icon:SetPoint('TOPLEFT',300,-3)
        row.bossIcon=row:CreateTexture(nil,'ARTWORK');row.bossIcon:SetSize(22,22);row.bossIcon:SetPoint('TOPLEFT',90,-3)
        row.givenMark=row:CreateTexture(nil,'ARTWORK');row.givenMark:SetSize(20,20);row.givenMark:SetPoint('TOPLEFT',w-45,-4)
        row.startLoot=button(row,'Start bidding',w-374,2,104,24,function()A.Safe(function()A.Loot.StartDrop(row.entry)end)end,false,12)
        row.disenchant=button(row,'Disenchant',w-268,2,96,24,function()A.Safe(function()A.Loot.DisposeDrop(row.entry,'disenchanted')end)end,false,12)
        row.bank=button(row,'Guild Bank',w-170,2,96,24,function()A.Safe(function()A.Loot.DisposeDrop(row.entry,'banked')end)end,false,12)
        row:SetScript('OnEnter',function(self)
            if not self.entry then return end
            GameTooltip:SetOwner(self,'ANCHOR_RIGHT')
            if GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(self.entry.item) else GameTooltip:SetText(self.itemName) end
            GameTooltip:AddLine(date('%d.%m.%Y %H:%M:%S',self.entry.time)..' / '..self.entry.quantity..'x',1,1,1)
            GameTooltip:AddLine(self.entry.source,.8,.8,.8)
            if self.entry.awardedTo~='' then GameTooltip:AddLine('Awarded to: '..self.entry.awardedTo,.8,.8,.8) end
            if not self.entry.destination then GameTooltip:AddLine(self.entry.given and 'Given' or 'Not given',self.entry.given and .35 or 1,self.entry.given and .9 or .35,.35) end
            GameTooltip:Show()
        end)
        row:SetScript('OnLeave',function()GameTooltip:Hide()end);U.dropRows[i]=row
    end
    U.dropEmpty=label(p,'',30,140,L.contentWidth-60,14,C.muted);U.dropEmpty:SetJustifyH('CENTER')
    U.dropCount=label(p,'',20,662,L.contentWidth-40,12,C.muted)
    local slider=CreateFrame('Slider',nil,p);U.dropSlider=slider;slider:SetSize(16,DROP_ROWS*28);slider:SetPoint('TOPRIGHT',-14,-82);slider:SetOrientation('VERTICAL')
    fill(slider,{.11,.067,.041,1});S.CreateInset(slider)
    local thumb=slider:CreateTexture(nil,'OVERLAY');thumb:SetSize(14,36);thumb:SetTexture('Interface\\Buttons\\WHITE8X8');thumb:SetVertexColor(.55,.47,.30,1);slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(0,0);slider:SetValueStep(1);slider:SetObeyStepOnDrag(true);slider:SetValue(0)
    slider:SetScript('OnValueChanged',function(_,value)if not U.updatingDropSlider then U.dropOffset=math.floor(value+.5);U.RefreshDrop()end end)
    local function scroll(_,delta)U.dropOffset=math.max(0,math.min(math.max(0,(U.dropTotal or 0)-DROP_ROWS),U.dropOffset-delta*3));U.RefreshDrop()end
    p:EnableMouseWheel(true);p:SetScript('OnMouseWheel',scroll);slider:EnableMouseWheel(true);slider:SetScript('OnMouseWheel',scroll)
end
function U.RefreshDrop()
    if not U.dropPanel or not A.db or U.view~='Raid' or not U.dropShown or not U.frame:IsShown() then return end
    local db=A.Data();local list,raidName,id=A.Drops.List(db,'gp')
    if U.dropDatabase~=db or U.dropRaid~=id then U.dropDatabase=db;U.dropRaid=id;U.dropOffset=0 end
    U.dropTotal=#list
    local canManage=#list>0 and A.Access.CanEdit(db) and A.Loot.IsML()
    local canBid=canManage and not A.Loot.Active(db)
    U.dropOffset=math.max(0,math.min(U.dropOffset or 0,math.max(0,#list-DROP_ROWS)))
    for i,row in ipairs(U.dropRows)do
        local e=list[U.dropOffset+i]
        local old=row.entry
        local refreshTip=old and GameTooltip:IsOwned(row) and (not e or old.item~=e.item
            or old.order~=e.order or old.unit~=e.unit or old.awardedTo~=e.awardedTo or old.given~=e.given)
        row.entry=e;row:SetShown(e~=nil)
        if e then
            local name,_,_,icon=A.Compat.ItemDetails(e.item)
            row.itemName=name;row.icon:SetTexture(icon)
            local boss=e.source
            if boss=='Loot window' or boss=='Raid loot' or boss=='Raid loot window' then boss='Unknown' end
            if row.bossIcon:SetTexture('Interface\\Icons\\'..(bossIcons[boss] or 'INV_Misc_Bone_Skull_02'))==false then row.bossIcon:SetTexture('Interface\\Icons\\INV_Misc_QuestionMark') end
            row.givenMark:SetShown(not e.destination);row.givenMark:SetTexture('Interface\\RaidFrame\\ReadyCheck-'..(e.given and 'Ready' or 'NotReady'))
            row.startLoot:SetShown(e.awardedTo=='')
            row.startLoot.caption:SetText(e.competition=='bidding' and 'Bidding…' or (e.competition=='pending' or e.competition=='review') and 'Awaiting ML' or (e.competition=='undone' and 'Award reversed') or ((e.readOnly or not canBid) and 'Not announced' or 'Start bidding'))
            enabled(row.startLoot,canBid and not e.readOnly and not e.competition)
            local free=e.awardedTo=='' and not e.competition
            row.disenchant:SetShown(free);row.bank:SetShown(free)
            enabled(row.disenchant,canManage and not e.readOnly);enabled(row.bank,canManage and not e.readOnly)
            local values={date('%H:%M:%S',e.time),'',boss,'',name,charLabel(e.awardedTo),e.destination and '—' or ''}
            for j,value in ipairs(values)do row.cells[j]:SetText(value);row.cells[j]:SetTextColor(unpack(j==5 and dropColors[e.quality] or C.text))end
            if refreshTip then row:GetScript('OnEnter')(row) end
        elseif refreshTip then
            GameTooltip:Hide()
        end
    end
    U.dropSummary:SetText(raidName and (raidName..' / Current raid session') or 'No active raid')
    U.dropEmpty:SetText(not raidName and 'Start a raid to record drops.' or (#list==0 and 'No epic or legendary drops recorded yet.' or ''))
    local total=0;for _,e in ipairs(list)do total=total+e.quantity end
    U.dropCount:SetText(string.format('%d-%d / %d records / %d items / highest MS GP first',#list>0 and U.dropOffset+1 or 0,math.min(#list,U.dropOffset+DROP_ROWS),#list,total))
    U.updatingDropSlider=true;U.dropSlider:SetMinMaxValues(0,math.max(0,#list-DROP_ROWS));U.dropSlider:SetValue(U.dropOffset);U.dropSlider:EnableMouse(#list>DROP_ROWS);U.dropSlider:SetAlpha(#list>DROP_ROWS and 1 or .35);U.updatingDropSlider=false
end

local BUFF_ROWS=20
local function buffTooltip(self)
    GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(self.tipTitle or '')
    if self.tipDetail then GameTooltip:AddLine(self.tipDetail,.85,.85,.8,true) end
    GameTooltip:Show()
end
local supplyStyles={
    ready={'Ready',.45,.90,.49,'Interface\\RaidFrame\\ReadyCheck-Ready'},
    missing={'Missing',1,.38,.35,'Interface\\RaidFrame\\ReadyCheck-NotReady'},
    partial={'Partial',1,.63,.18},unknown={'Unknown',.75,.75,.75},
    na={'Not required',.65,.65,.65},
}
local function preparationRaid()
    local db=A.Data()
    local raid=db.activeRaid and db.raids[db.activeRaid]
    return raid and raid.name or A.Instances[U.instance or 1].name
end
function U.BuildConsumables(parent)
    local p=CreateFrame('Frame',nil,parent);p:SetPoint('TOPLEFT',L.contentX,-L.contentY);p:SetSize(PAGE_WIDTH,L.contentHeight)
    -- One alchemy scene spans the page, including the gaps between its four panels.
    p.surface=S.SetSurface(p:CreateTexture(nil,'BACKGROUND'),'Consumes');p.surface:SetAllPoints()
    local top=box(p,0,0,PAGE_WIDTH,98)
    local footer=box(p,0,L.contentHeight-71,PAGE_WIDTH,71)
    top.bg:SetAlpha(.30);footer.bg:SetAlpha(.30)
    label(footer,'Raid alerts',23,22,166,19,C.gold,'section')
    local D=A.Consumables
    local ci,si=1,2
    local function picker(caption,x,max,onPick)
        local fontSize=15
        local menu=CreateFrame('Frame',nil,top)
        local btn=button(top,'',x,39,216,40,function()
            local was=menu:IsShown();for _,m in ipairs(p.menus) do m:Hide() end
            if not was then menu:Show() end
        end,false,fontSize)
        local w,h=btn:GetWidth(),btn:GetHeight()
        label(top,caption,x,11,w,14,C.muted)
        menu:SetSize(w,max*h);menu:SetFrameLevel(p:GetFrameLevel()+35)
        menu:EnableMouse(true);fill(menu,C.bg)
        menu:SetPoint('TOPLEFT',btn,'BOTTOMLEFT',0,-3)
        local options={}
        for i=1,max do
            local n=i
            options[i]=button(menu,'',0,(i-1)*h,w,h,function()menu:Hide();onPick(n)end,false,fontSize)
        end
        menu:Hide();table.insert(p.menus,menu);return btn,options,menu
    end
    local refresh;p.menus={}
    local classBtn,classes=picker('Class',22,#D.classes,function(n)ci=n;si=2;p.manual=true;refresh(true)end)
    local specBtn,specs,specMenu=picker('Specialization',254,4,function(n)si=n+1;p.manual=true;refresh(true)end)
    local toggle=CreateFrame('CheckButton',nil,footer)
    toggle:SetSize(280,51);toggle:SetPoint('TOPLEFT',201,-10)
    local square,tick=S.CreateBossCheck(toggle);square:SetSize(24,24);tick:SetSize(24,24);toggle:SetCheckedTexture(tick)
    local captionSize=19.125
    label(toggle,'Show missing buffs',34.5,(toggle:GetHeight()-captionSize-8)/2,240,captionSize,C.text,'helper')
    local function syncToggle() toggle:SetChecked(A.BuffAlert.IsEnabled()) end
    toggle:SetScript('OnShow',syncToggle);syncToggle()
    toggle:SetScript('OnClick',function(self) A.BuffAlert.SetEnabled(self:GetChecked()) end)
    local alerts=A.BuffAlert
    local caption=label(footer,'',524,24,177,14,C.muted)
    local slider=CreateFrame('Slider',nil,footer);p.iconSize=slider
    slider:SetSize(242,16);slider:SetPoint('TOPLEFT',697,-28);slider:SetOrientation('HORIZONTAL')
    fill(slider,C.bg);S.CreateInset(slider)
    local thumb=slider:CreateTexture(nil,'OVERLAY');thumb:SetSize(12,20)
    thumb:SetTexture('Interface\\Buttons\\WHITE8X8');thumb:SetVertexColor(.85,.72,.44,1)
    slider:SetThumbTexture(thumb);slider:SetMinMaxValues(alerts.MinIconSize,alerts.MaxIconSize)
    slider:SetValueStep(1);slider:SetObeyStepOnDrag(true)
    local function refreshSize()
        caption:SetText('Icon size: '..alerts.IconSize()..' px')
    end
    slider:SetValue(alerts.IconSize());refreshSize()
    slider:SetScript('OnValueChanged',function(_,v) alerts.SetIconSize(v);refreshSize() end)
    local hint=label(footer,'Drag icons',969,24,110,14,C.gold,'helper');hint:Hide()
    local function edit(on)
        alerts.SetEditing(on);hint:SetShown(on)
        p.moveIcons.caption:SetText(on and 'Lock icons' or 'Move icons')
    end
    p.moveIcons=button(footer,'Move icons',1080,16,150,39,function() edit(not alerts.Editing()) end,false,14)
    p.resetIcons=button(footer,'Reset',1242,16,113,39,function()
        alerts.ResetLayout();slider:SetValue(alerts.IconSize());refreshSize()
    end,false,14)
    local treeIcons={
        [102]='Spell_Nature_StarFall',[103]='Ability_Druid_CatForm',[105]='Spell_Nature_HealingTouch',
        [253]='Ability_Hunter_BeastTaming',[254]='Ability_Marksmanship',[255]='Ability_Hunter_SwiftStrike',
        [62]='Spell_Holy_MagicalSentry',[63]='Spell_Fire_FireBolt02',[64]='Spell_Frost_FrostBolt02',
        [65]='Spell_Holy_HolyBolt',[66]='Spell_Holy_DevotionAura',[70]='Spell_Holy_AuraOfLight',
        [256]='Spell_Holy_WordFortitude',[257]='Spell_Holy_GuardianSpirit',[258]='Spell_Shadow_ShadowWordPain',
        [259]='Ability_Rogue_Eviscerate',[260]='Ability_BackStab',[261]='Ability_Stealth',
        [262]='Spell_Nature_Lightning',[263]='Spell_Nature_LightningShield',[264]='Spell_Nature_MagicImmunity',
        [265]='Spell_Shadow_DeathCoil',[266]='Spell_Shadow_Metamorphosis',[267]='Spell_Shadow_RainOfFire',
        [71]='Ability_Warrior_SavageBlow',[72]='Ability_Warrior_InnerRage',[73]='INV_Shield_06'}
    local function choice(b,name,class,sp)
        if not b.choiceIcon then
            b.choiceIcon=b:CreateTexture(nil,'ARTWORK');b.choiceIcon:SetSize(21,21);b.choiceIcon:SetPoint('LEFT',9,0)
            b.caption:ClearAllPoints();b.caption:SetPoint('LEFT',37,0);b.caption:SetWidth(b:GetWidth()-45);b.caption:SetJustifyH('LEFT')
        end
        if class then A.Compat.ApplyClassIcon(b.choiceIcon,class:upper())
        else b.choiceIcon:SetTexture('Interface\\Icons\\'..(sp[3]=='Tank' and sp[2]==103 and 'Ability_Racial_BearForm' or treeIcons[sp[2]])) end
        b.caption:SetText(name)
    end
    for i,c in ipairs(D.classes) do choice(classes[i],c[1],c[1]) end
    local colors={ready={.53,.85,.52,1},partial={1,.8,.41,1},missing={1,.45,.43,1},unknown={.62,.63,.66,1},na=C.muted}
    local highlight={.25,.16,.075,1}
    local function text(frame,str,x,y,w,size,color,align,role)
        local f=label(frame,str,x,y,w,size,color,role)
        if align then f:SetJustifyH(align) end
        return f
    end
    local function strip(frame,x,y,w,h)
        local pool={}
        return function(n,total,color)
            local unit=w/math.max(1,total)
            for i=1,math.max(#pool,total) do
                local t=pool[i]
                if not t then
                    t=frame:CreateTexture(nil,'ARTWORK');pool[i]=t
                    t:SetTexture('Interface\\Buttons\\WHITE8X8')
                end
                t:SetShown(i<=total)
                if i<=total then
                    t:ClearAllPoints();t:SetPoint('TOPLEFT',x+(i-1)*unit,-y);t:SetSize(unit-3,h)
                    t:SetVertexColor(unpack(i<=n and color or {.29,.18,.105,1}))
                end
            end
        end
    end
    local function itemCell(f,x,y,size)
        local icon=f:CreateTexture(nil,'ARTWORK');icon:SetPoint('TOPLEFT',x,-y);icon:SetSize(size,size)
        icon:SetTexCoord(.055,.945,.055,.945)
        f:SetScript('OnEnter',function(self)
            if self.item then GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetHyperlink(self.item.link);GameTooltip:Show() end
        end)
        local function hide(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
        f:SetScript('OnLeave',hide);f:SetScript('OnHide',hide)
        return function(v)
            f.item=v
            local texture
            if v.itemID then
                texture=select(4,A.Compat.ItemDetails(v.link))
                if type(texture)=='string' and texture:find('QuestionMark') and not p.requested[v.itemID] then
                    p.requested[v.itemID]=true;A.Compat.RequestItem(v.link)
                end
            elseif C_Spell and C_Spell.GetSpellTexture then texture=C_Spell.GetSpellTexture(tonumber(v.link:match('%d+')))
            elseif GetSpellTexture then texture=GetSpellTexture(tonumber(v.link:match('%d+'))) end
            icon:SetTexture(texture or 'Interface\\Icons\\INV_Misc_QuestionMark')
        end
    end
    local function row(parent,x,y,w,h)
        local b=CreateFrame('Button',nil,parent);b:SetSize(w,h-1);b:SetPoint('TOPLEFT',x,-y);b.bg=fill(b,C.row)
        b.line=b:CreateTexture(nil,'ARTWORK');b.line:SetTexture('Interface\\Buttons\\WHITE8X8')
        b.line:SetVertexColor(unpack(C.gold));b.line:SetPoint('TOPLEFT',0,0);b.line:SetSize(3,h-1);b.line:Hide()
        return b
    end
    local function selectRow(b,selected,i)
        b.bg:SetVertexColor(unpack(selected and highlight or i%2==0 and C.panel or C.row))
        b.bg:SetAlpha(selected and .94 or .56)
        b.line:SetShown(selected)
    end
    local function quantity(r)
        if r.status=='na' then return 'Spell','-' end
        if r.status=='unknown' then return '? / '..r.target,'?' end
        return (r.uncertain and '>=' or '')..r.have..' / '..r.target,r.need and '+'..r.need or 'Ready'
    end
    local short={['Maximum Health']='Max. health',['Maximum Mana']='Max. mana',['Enemy damage taken increase']='Enemy debuff',
        ['Health per 5 sec']='Health / 5 sec',['Mana per 5 sec']='Mana / 5 sec',['Ranged Attack Power']='Ranged AP'}
    local function effect(r) return short[r.name] or r.name end
    p.requested={}
    text(top,'Your supplies',520,11,190,17,C.gold,nil,'section')
    local total=text(top,'',PAGE_WIDTH-172,11,150,17,C.text,'RIGHT')
    local supplies=strip(top,520,45,PAGE_WIDTH-542,10)
    local counts=text(top,'',520,62,PAGE_WIDTH-542,14,C.muted)
    local draw
    local left=box(p,0,112,874,608)
    local right=box(p,887,112,PAGE_WIDTH-887,608)
    left.bg:SetAlpha(.26);right.bg:SetAlpha(.26)
    local heads={{'Category',16,139},{'Requirement',163,152},{'Example item',322,260},{'Options',588,77},{'In bags',667,96},{'To add',764,89}}
    local requirements=tableHeading(left,8,6,858,34)
    for j,h in ipairs(heads) do text(requirements,h[1],h[2]-8,5,h[3],15,C.heading,j>=4 and 'CENTER' or 'LEFT') end
    local empty=text(left,'',22,83,824,19,C.muted,'CENTER')
    local canvas,options={},{}
    local function wheel(f,field)
        f:EnableMouseWheel(true);f:SetScript('OnMouseWheel',function(_,d)p[field]=(p[field] or 0)-d;draw()end)
    end
    wheel(left,'offset');wheel(right,'optOffset')
    local function choose(r) p.selected=r.index;p.optOffset=0;draw() end
    for i=1,13 do
        local b=row(left,8,43+(i-1)*43,858,43);canvas[i]=b
        b.cat=text(b,'',8,9,142,15,C.gold);b.effect=text(b,'',155,9,151,15)
        b.icon=itemCell(b,313,7,28);b.title=text(b,'',348,9,227,15)
        b.options=text(b,'',580,9,77,15,C.gold,'CENTER')
        b.stock=text(b,'',659,8,96,17,nil,'CENTER');b.add=text(b,'',756,8,89,16,nil,'CENTER')
        b:SetScript('OnClick',function()choose(b.r)end)
    end
    local function pager(f)
        local bar=f:CreateTexture(nil,'OVERLAY');bar:SetTexture('Interface\\Buttons\\WHITE8X8')
        bar:SetVertexColor(unpack(C.gold))
        return function(start,height,field,n,limit)
            local pos=math.max(0,math.min(p[field] or 0,n-limit));p[field]=pos
            bar:SetShown(n>limit)
            if n>limit then
                bar:ClearAllPoints();bar:SetPoint('TOPRIGHT',-6,-start-height*pos/n);bar:SetSize(4,height*limit/n)
            end
            return pos
        end
    end
    local pageRows,pageOpts=pager(left),pager(right)
    local big=CreateFrame('Frame',nil,right);big:SetPoint('TOPLEFT',18,-21);big:SetSize(54,54);big:EnableMouse(true)
    local setIcon=itemCell(big,0,0,54)
    local category=text(right,'',88,13,236,16,C.gold,nil,'section')
    local selected=text(right,'',88,41,260,22)
    local amount=text(right,'',337,27,132,22,nil,'RIGHT')
    local progress=strip(right,19,91,453,10)
    local callout=text(right,'',20,124,450,19,C.gold)
    local detail=text(right,'',20,156,450,15,C.muted)
    local accepted=tableHeading(right,14,195,459,39)
    text(accepted,'Accepted items',6,8,160,16,C.heading,nil,'section')
    text(accepted,'Click to toggle favourite',168,9,191,13,C.muted)
    text(accepted,'In bags',363,8,90,15,C.heading,'RIGHT')
    for i=1,7 do
        local b=row(right,14,237+(i-1)*49,459,49);options[i]=b
        b.icon=itemCell(b,6,6,36);b.title=text(b,'',54,11,330,16)
        b.note=text(b,'',54,23,330,13,C.gold);b.count=text(b,'',385,11,62,17,C.text,'RIGHT')
        b:SetScript('OnClick',function()
            local r=p.plan.rows[p.selected]
            if r and D.ToggleFavourite(r,b.item) then refresh() end
        end)
    end
    local function present(r)
        big:SetShown(r~=nil)
        if not r then
            category:SetText('Your supplies');selected:SetText('');amount:SetText('');progress(0,0,C.gold)
            callout:SetText('No requirements');detail:SetText('')
            for _,b in ipairs(options) do b:Hide() end
            pageOpts(237,49*#options,'optOffset',0,#options);return
        end
        local color=colors[r.status]
        category:SetText(r.category);selected:SetText(effect(r))
        setIcon(r.favourite or r.items[1].item);amount:SetText((quantity(r)));amount:SetTextColor(unpack(color))
        progress(r.status~='unknown' and r.have or 0,r.target or 0,color)
        callout:SetText(r.need and 'Add '..r.need..' more' or supplyStyles[r.status][1]);callout:SetTextColor(unpack(color))
        detail:SetText(r.status=='na' and 'Use one imbue per equipped weapon.' or r.status=='unknown' and 'Bag count or equipment not yet available.' or
            #r.items>1 and 'Any combination of these items counts.' or 'Only this item counts.')
        local start=pageOpts(237,49*#options,'optOffset',#r.items,#options)
        for i,b in ipairs(options) do
            local o=r.items[start+i];b:SetShown(o~=nil)
            if o then
                local links={}
                for _,other in ipairs(o.covers or {}) do if other~=r then links[#links+1]=effect(other) end end
                local fav=r.favourite==o.item
                local note=#links>0 and 'Also counts toward '..table.concat(links,', ') or ''
                if fav then note=note=='' and 'Favourite' or 'Favourite  /  '..note end
                b.icon(o.item);b.title:SetText(o.item.name);b.title:ClearAllPoints();b.title:SetPoint('TOPLEFT',54,note~='' and -1 or -11)
                b.note:SetText(note)
                b.count:SetText(o.item.itemID and (o.count or '?') or '-')
                b.line:SetShown(fav)
                b.bg:SetVertexColor(unpack(fav and highlight or #links>0 and {.25,.155,.075,1} or i%2==0 and C.panel or C.row))
                b.bg:SetAlpha(fav and .94 or .56)
            end
        end
    end
    draw=function()
        local plan=p.plan;if not plan then return end
        total:SetText(plan.ready..' / '..plan.total..' ready')
        supplies(plan.ready,plan.total,colors.ready)
        counts:SetText(('|cffffcf70%d partial|r     |cffff7970%d missing|r%s'):format(plan.partial,plan.missing,plan.unknown>0 and '     '..plan.unknown..' unknown' or ''))
        local list=plan.rows
        empty:SetText(#list==0 and 'No requirements for this specialization.' or '')
        local start=pageRows(43,#canvas*43,'offset',#list,#canvas)
        local chosen=list[p.selected or 0]
        if not chosen then chosen=list[1];p.selected=chosen and chosen.index;p.optOffset=0 end
        for i,b in ipairs(canvas) do
            local r=list[start+i];b.r=r;b:SetShown(r~=nil)
            if r then
                local v=r.favourite or r.items[1].item
                b.cat:SetText((i==1 or list[start+i-1].category~=r.category) and r.category or '')
                b.effect:SetText(effect(r));b.title:SetText(v.name);b.icon(v)
                b.options:SetText(#r.items>1 and #r.items..'  >' or '1')
                local have,need=quantity(r);b.stock:SetText(have);b.add:SetText(need)
                b.stock:SetTextColor(unpack(colors[r.status]));b.add:SetTextColor(unpack(colors[r.status]))
                selectRow(b,r==chosen,i)
            end
        end
        present(chosen)
    end
    local function auto()
        local _,class=UnitClass('player');class=A.Compat.Text(class)
        ci,si=1,2
        for i,c in ipairs(D.classes) do if c[1]:upper()==class then
            ci=i
            local prof=A.Buffs.Profile('player',class)
            for j=2,#c do
                local spec=c[j]
                if (spec[2]==prof.spec or prof.spec==104 and spec[2]==103) and
                   (spec[2]~=103 or (spec[3]=='Tank')==(prof.role=='TANK' or prof.spec==104)) then si=j;break end
            end
            break
        end end
    end
    refresh=function(reset)
        if reset then p.selected=nil;p.offset=0;p.optOffset=0 end
        local c=D.classes[ci];local sp=c[si]
        choice(classBtn,c[1],c[1]);choice(specBtn,sp[1],nil,sp)
        specMenu:SetHeight((#c-1)*specBtn:GetHeight())
        for i,b in ipairs(specs) do local entry=c[i+1];b:SetShown(entry~=nil);if entry then choice(b,entry[1],nil,entry) end end
        p.zone=preparationRaid()
        local staff
        if c[1]=='Mage' then staff=A.Compat.PlayerHasStaff() end
        p.plan=D.Supplies(sp,p.zone,staff,A.Compat.BagCount)
        p.spec=sp
        draw()
    end
    p.refresh=function()if p.zone~=preparationRaid() then refresh() end end
    p:SetScript('OnShow',function()
        auto();p.manual=false;refresh(true)
        for _,ev in ipairs({'BAG_UPDATE_DELAYED','PLAYER_EQUIPMENT_CHANGED','PLAYER_ENTERING_WORLD','PLAYER_TALENT_UPDATE','GET_ITEM_INFO_RECEIVED'}) do
            pcall(p.RegisterEvent,p,ev)
        end
    end)
    p:SetScript('OnEvent',function(_,event,id)
        if event=='GET_ITEM_INFO_RECEIVED' then
            if id and p.requested[id]==true then p.requested[id]='loaded';p.repaint=true end
        else
            if not p.manual and (event=='PLAYER_TALENT_UPDATE' or event=='PLAYER_ENTERING_WORLD') then auto() end
            p.dirty=true
        end
        if (p.repaint or p.dirty) and not p:GetScript('OnUpdate') then
            p:SetScript('OnUpdate',function()
                p:SetScript('OnUpdate',nil)
                if p.dirty then refresh() else draw() end
                p.dirty=nil;p.repaint=nil
            end)
        end
    end)
    p:SetScript('OnHide',function()
        p:UnregisterAllEvents();p:SetScript('OnUpdate',nil);p.dirty=nil;p.repaint=nil
        if alerts.Editing() then edit(false) end
        for _,m in ipairs(p.menus) do m:Hide() end
    end)
    return p
end
function U.BuildBuffCheck(parent)
    local p=box(parent,0,86,L.contentWidth,704,C.panel,'Consumes');U.buffPanel=p
    U.buffOffset=0;U.buffRows={};U.buffHeaders={}
    label(p,'Buff Check',20,10,210,20,C.gold,'section')
    U.buffAnnouncements={
        button(p,'Announce raid buffs',L.contentWidth-544,5,170,28,function() A.Buffs.Announce('raid') end,false,13),
        button(p,'Announce consumes',L.contentWidth-368,5,170,28,function() A.Buffs.Announce('consumes') end,false,13),
        button(p,'Announce missing',L.contentWidth-192,5,170,28,function() A.Buffs.Announce() end,false,13),
    }
    U.buffCount=label(p,'',174,13,L.contentWidth-734,13,C.muted);U.buffCount:SetJustifyH('RIGHT')
    local startX,cellWidth=244,(L.contentWidth-256)/#A.Buffs.columns
    local groups={{'Raid buffs',1,7},{'Consumables',8,12}}
    for _,group in ipairs(groups) do
        local width=(group[3]-group[2]+1)*cellWidth
        local head=tableHeading(p,startX+(group[2]-1)*cellWidth,37,width,23)
        local t=label(head,group[1],0,2,width,12,C.heading)
        t:SetJustifyH('CENTER')
    end
    local names=tableHeading(p,12,37,startX-12,87)
    label(names,'Character Name',10,32,startX-32,14,C.heading)
    for i,col in ipairs(A.Buffs.columns) do
        local b=CreateFrame('Button',nil,p);b:SetSize(cellWidth,64);b:SetPoint('TOPLEFT',startX+(i-1)*cellWidth,-60)
        S.CreateRosterHeading(b)
        b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetSize(20,20);b.icon:SetPoint('TOP',0,-2);b.icon:SetTexture(col.icon)
        local t=label(b,col.short,0,21,cellWidth,10,C.heading);t:SetHeight(26);t:SetJustifyH('CENTER')
        b.activeCount=label(b,'',0,46,cellWidth,11,C.gold);b.activeCount:SetHeight(17);b.activeCount:SetJustifyH('CENTER')
        b.tipTitle=col.title;b:SetScript('OnEnter',buffTooltip);b:SetScript('OnLeave',function() GameTooltip:Hide() end)
        U.buffHeaders[i]=b
    end
    for i=1,BUFF_ROWS do
        local row=box(p,12,126+(i-1)*26,L.contentWidth-24,26,i%2==0 and C.row or C.bg)
        row.bg:SetAlpha(.58)
        row.icon=row:CreateTexture(nil,'ARTWORK');row.icon:SetSize(20,20);row.icon:SetPoint('LEFT',4,0)
        row.name=label(row,'',30,3,startX-48,13,C.text);row.cells={}
        for j,col in ipairs(A.Buffs.columns) do
            local cell=CreateFrame('Frame',nil,row);cell:SetSize(cellWidth,26);cell:SetPoint('TOPLEFT',startX-12+(j-1)*cellWidth,0)
            cell.mark=label(cell,'',0,1,cellWidth,17,C.text);cell.mark:SetJustifyH('CENTER')
            if col.key=='elixir' or col.key=='weapon' or col.key=='special' then
                cell.hasDetail=true;cell:EnableMouse(false)
                cell:SetScript('OnEnter',buffTooltip)
                local function clearTip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
                cell:SetScript('OnLeave',clearTip);cell:SetScript('OnHide',clearTip)
            end
            row.cells[j]=cell
        end
        U.buffRows[i]=row
    end
    label(p,'Active / applicable: green = complete, red = missing. —: not needed; yellow —: offline / outside / unknown location.',20,660,L.contentWidth-40,11,C.muted)
    label(p,'Scroll for more raiders. Consumables are checked against the approved spec list. Poisons, class imbues and mage familiars appear under Special.',20,680,L.contentWidth-40,11,C.muted)
    p:EnableMouseWheel(true);p:SetScript('OnMouseWheel',function(_,delta)
        U.buffOffset=math.max(0,math.min(math.max(0,(U.buffTotal or 0)-BUFF_ROWS),U.buffOffset-delta*3));U.RefreshBuffs()
    end)
end
function U.RefreshBuffs()
    if not U.buffPanel or not U.buffPanel:IsVisible() or not A.db then return end
    local canAnnounce=A.Buffs.InInstance() and A.Buffs.CanReport() and not A.Buffs.sending
    for _,b in ipairs(U.buffAnnouncements) do enabled(b,canAnnounce) end
    local list=A.Buffs.Snapshot();U.buffTotal=#list
    U.buffOffset=math.max(0,math.min(U.buffOffset or 0,math.max(0,#list-BUFF_ROWS)))
    U.buffCount:SetText((#list>0 and U.buffOffset+1 or 0)..'-'..math.min(#list,U.buffOffset+BUFF_ROWS)..' / '..#list..' raiders')
    if not A.Buffs.InInstance() then
        U.buffCount:SetText(A.Buffs.inCombat and 'Paused during combat' or 'Available in raid instances')
    end
    -- Count the entire raid, including rows below the current scroll position.
    for j,col in ipairs(A.Buffs.columns) do
        local counts={Y=0,N=0,U=0,A=0,excluded=0}
        for _,entry in ipairs(list) do
            if entry.excluded then counts.excluded=counts.excluded+1
            else local code=entry.states[col.key].code;counts[code]=counts[code]+1 end
        end
        local total=#list-counts.excluded-counts.A;local head=U.buffHeaders[j]
        head.counts=counts;head.total=total
        head.activeCount:SetText(counts.Y..'/'..total)
        head.activeCount:SetTextColor(unpack(counts.Y==total and {.35,.9,.48,1} or {1,.35,.35,1}))
        head.tipDetail=string.format('Active: %d / %d\nMissing: %d\nUnavailable: %d\nNot applicable: %d\nExcluded: %d',counts.Y,total,counts.N,counts.U,counts.A,counts.excluded)
    end
    for i,row in ipairs(U.buffRows) do
        local entry=list[U.buffOffset+i]
        if entry then
            row:Show();row.name:SetText(charLabel(entry.name))
            if entry.excluded then row.name:SetTextColor(1,.82,.15,1) else row.name:SetTextColor(A.Compat.ClassColor(entry.class)) end
            A.Compat.ApplyClassIcon(row.icon,entry.class)
            for j,col in ipairs(A.Buffs.columns) do
                local status=entry.states[col.key];local cell=row.cells[j]
                local code=entry.excluded and 'X' or status.code;cell.mark:SetText(code=='X' and '—' or code=='Y' and '|TInterface\\RaidFrame\\ReadyCheck-Ready:17|t' or code=='N' and '|TInterface\\RaidFrame\\ReadyCheck-NotReady:17|t' or code=='A' and '—' or '?')
                cell.mark:SetTextColor(unpack(code=='X' and {1,.82,.15,1} or code=='U' and C.gold or C.muted));cell.status=code
                if cell.hasDetail then
                    local detail=code=='N' and A.Buffs.MissingDetail(entry,col.key) or nil
                    local title=detail and (charLabel(entry.name)..' / '..col.title)
                    local changed=cell.tipTitle~=title or cell.tipDetail~=detail
                    cell.tipTitle,cell.tipDetail=title,detail;cell:EnableMouse(detail~=nil)
                    if changed and GameTooltip:IsOwned(cell) then
                        if detail then buffTooltip(cell) else GameTooltip:Hide() end
                    end
                end
            end
        else row:Hide() end
    end
end
local GUILD_PAGE_SIZE=17
local guildWidth=PAGE_WIDTH-64
local guildColumns={{'Class',0,64},{'Player',64,280},{'Rank',344,200},{'Alts',544,guildWidth-874},{'EP',guildWidth-330,80},{'GP',guildWidth-250,80},{'Prio',guildWidth-170,84},{'Addon',guildWidth-86,86}}
local guildSortKeys={'class','main','rank','alts','ep','gp','pr','addon'}
local rosterRowColors={{.17,.105,.064,1},{.125,.075,.045,1}}
local function guildSortValue(row,key)
    if key=='class' then return row.mainCharacter and row.mainCharacter.class or 'ZZZZ'
    elseif key=='rank' then return row.rankIndex or 999
    elseif key=='alts' then return #row.alts
    elseif key=='main' then return row.main:lower()
    else return row[key] or 0 end
end
function U.ScrollGuild(delta)
    U.guildOffset=math.max(0,math.min(math.max(0,(U.guildTotal or 0)-GUILD_PAGE_SIZE),(U.guildOffset or 0)+delta));U.PaintGuild()
end
local decayLabels={checking='Checking decay history...',due='Weekly decay due',raid='Weekly decay due after the raid'}
local function decayTooltip(self)
    GameTooltip:SetOwner(self,'ANCHOR_TOP')
    GameTooltip:SetText(decayLabels[self.state])
    GameTooltip:AddLine('The week starts on Wednesday at 05:00 server time.',1,1,1,true)
    if self.state~='checking' then
        GameTooltip:AddLine('Use /rr decay between raids to apply the weekly decay.',1,.82,.3,true)
        GameTooltip:AddLine('Use /rr decay skip to dismiss this reminder for all officers this week without changing points.',.85,.85,.85,true)
    end
    GameTooltip:Show()
end
local function buildDecayWatermark(parent)
    -- Page backgrounds are opaque. Keep the lettering above their rows but
    -- below detail panels and dialogs, with all input going to the page.
    local mark=CreateFrame('Frame',nil,parent);U.decayReminder=mark
    mark:SetFrameLevel(parent:GetFrameLevel()+7)
    mark:SetSize(PAGE_WIDTH,L.contentHeight)
    mark:SetPoint('TOPLEFT',L.contentX,-L.contentY)
    mark:EnableMouse(false);mark:EnableMouseWheel(false)
    local function line(size,y,alpha)
        local text=mark:CreateFontString(nil,'BACKGROUND')
        if not text:SetFont(FONT_TITLE,size,'') then text:SetFont(FONT,size,'') end
        text:SetSize(PAGE_WIDTH-80,size*1.4);text:SetPoint('CENTER',0,y)
        text:SetJustifyH('CENTER');text:SetJustifyV('MIDDLE');text:SetWordWrap(false)
        text:SetTextColor(1,.9,.03,alpha)
        return text
    end
    mark.caption=line(72,70,.25)
    mark.command=line(120,-47,.30)
    mark.command:SetText('/rr decay skip')
    mark:Hide()
    -- A reset or login sync can complete while any tab is open.
    local elapsed=0
    parent:HookScript('OnUpdate',function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=1 then elapsed=0;U.RefreshDecayReminder() end
    end)
end
function U.RefreshDecayReminder()
    local mark,footer=U.decayReminder,U.decayFooter
    if not mark or not mark:GetParent():IsVisible() then return end
    local state=A.db and A.DecayReminder and A.DecayReminder.Status(A.Data())
    if mark.state==state then return end
    mark.state=state
    if state=='due' or state=='raid' then
        mark.caption:SetText(state=='raid' and 'DECAY AFTER RAID' or 'WEEKLY DECAY DUE')
        mark:Show()
    else mark:Hide() end
    footer.state=state
    if not decayLabels[state] then footer:Hide();return end
    footer.caption:SetText(decayLabels[state])
    footer.caption:SetTextColor(unpack(state=='checking' and C.muted or C.gold))
    footer:Show()
    if GameTooltip:IsOwned(footer) then decayTooltip(footer) end
end
local function guildCharacterTooltip(self)
    local entry=self.character;if not entry then return end
    GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(charLabel(entry.character))
    local class=entry.class and (entry.class:sub(1,1):upper()..entry.class:sub(2):lower()) or 'Unknown class'
    GameTooltip:AddLine(class..' / '..entry.rank,1,1,1);GameTooltip:Show()
end
local function manageProfile(row)
    if not row.data or not row.data.unlinked or U.accountView~='unlinked' then return end
    A.Safe(function()
        local info=A.Profiles.Preview(row.data.key)
        local restore=info.action=='restore'
        local action=restore and 'Restore' or info.empty and 'Remove' or 'Archive'
        local description=restore and 'Return this profile to active use with its original balances.'
            or info.empty and 'Remove this empty profile from the guild database.'
            or 'Archive this profile for the guild. History and balances are kept. You can restore it later.'
        local last=info.last>0 and date('%d.%m.%Y %H:%M',info.last) or 'None'
        local characters=#info.characters>0 and table.concat(info.characters,', ') or 'None'
        local note=table.concat({'Account ID: '..info.key,'Main: '..info.name,
            'EP: '..fmt(info.ep)..'     GP: '..fmt(info.gp),
            'History events: '..info.records..'     Last activity: '..last,
            'Characters: '..characters,'',description},'\n')
        U.Dialog(action..' profile?',{},function()
            A.Sync.ChangeProfile(info)
            A.Print(info.key..': profile '..(restore and 'restored.' or info.empty and 'removed.' or 'archived.'))
        end,note,math.min(24,9+math.ceil(#note/55)),action)
    end)
end
function U.BuildGuild(parent)
    local p=box(parent,L.contentX,L.contentY,PAGE_WIDTH,L.contentHeight,C.panel,'Guild');U.pages.Guild=p
    U.guildOffset=0;U.guildRows={};U.guildHeaders={};U.guildSort='rank';U.guildDescending=false
    local head=tableHeading(p,18,12,guildWidth,36,guildColumns)
    for i,col in ipairs(guildColumns) do
        local key=guildSortKeys[i]
        local b=CreateFrame('Button',nil,head);b:SetPoint('TOPLEFT',col[2],0);b:SetSize(col[3],36)
        S.CreateSortHighlight(b)
        local caption=label(b,col[1],10,7,col[3]-20,15,C.heading);b.caption=caption
        if i==1 or i>=5 then caption:SetJustifyH('CENTER') end
        b:SetScript('OnClick',function()
            if U.guildSort==key then U.guildDescending=not U.guildDescending
            else U.guildSort=key;U.guildDescending=key=='ep' or key=='gp' or key=='pr' or key=='alts' end
            U.guildOffset=0;U.RefreshGuild()
        end)
        U.guildHeaders[i]=b
    end
    for i=1,GUILD_PAGE_SIZE do
        local row=CreateFrame('Button',nil,p);row:SetPoint('TOPLEFT',18,-(48+(i-1)*42));row:SetSize(guildWidth,42)
        row.bg=fill(row,rosterRowColors[(i-1)%2+1]);row.bg:SetAlpha(.48);S.CreateRosterRow(row,guildColumns)
        row.cells={};row.altIcons={}
        for _,j in ipairs({2,3,5,6,7,8}) do
            local col=guildColumns[j];row.cells[j]=label(row,'',col[2]+10,10,col[3]-20,15,C.text,'helper')
            if j>=5 then row.cells[j]:SetJustifyH('CENTER') end
        end
        row.primary=CreateFrame('Button',nil,row);row.primary:SetSize(32,32);row.primary:SetPoint('LEFT',16,0)
        row.primary.icon=row.primary:CreateTexture(nil,'ARTWORK');row.primary.icon:SetAllPoints()
        row.primary:SetScript('OnEnter',guildCharacterTooltip);row.primary:SetScript('OnLeave',function() GameTooltip:Hide() end)
        row.manage=button(row,'Remove profile',guildColumns[4][2]+8,6,152,30,function() manageProfile(row) end,nil,13)
        row.manage:Hide()
        row.more=label(row,'',guildColumns[4][2]+guildColumns[4][3]-30,11,26,13,C.muted)
        row:SetScript('OnEnter',function(self)
            if not self.data then return end
            GameTooltip:SetOwner(self,'ANCHOR_RIGHT');GameTooltip:SetText(self.data.main)
            if self.data.key then GameTooltip:AddLine('Account ID: '..self.data.key,1,.82,.3) end
            if self.data.noteOnly then GameTooltip:AddLine('Officer Note only; no points account yet.',1,.82,.3) end
            if self.data.duplicate then GameTooltip:AddLine('Similar account names. Check the exact ID.',1,.5,.25) end
            if self.data.previous then GameTooltip:AddLine('Stored characters: '..table.concat(self.data.previous,', '),.8,.8,.8,true) end
            for _,character in ipairs(self.data.characters) do
                local class=character.class and (character.class:sub(1,1):upper()..character.class:sub(2):lower()) or '?'
                GameTooltip:AddLine(charLabel(character.character)..' / '..class..' / '..character.rank,1,1,1,true)
            end
            if self.data.pending then GameTooltip:AddLine('Main is unavailable; this character is not merged with another account.',1,.65,.3,true) end
            GameTooltip:Show()
        end)
        row:SetScript('OnLeave',function() GameTooltip:Hide() end)
        U.guildRows[i]=row
    end
    U.guildEmpty=label(p,'',32,90,PAGE_WIDTH-64,15,C.muted);U.guildEmpty:SetJustifyH('CENTER')
    local y=L.contentHeight-38
    local reminderX=PAGE_WIDTH-990
    U.guildCount=label(p,'',20,L.contentHeight-30,reminderX-36,13,C.muted)
    local reminder=box(p,reminderX,y,330,30,C.bg);U.decayFooter=reminder
    reminder.caption=label(reminder,'',8,4,314,14,C.gold)
    reminder.caption:SetJustifyH('CENTER')
    reminder:EnableMouse(true)
    reminder:SetScript('OnEnter',decayTooltip)
    local function hideTip(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end
    reminder:SetScript('OnLeave',hideTip);reminder:SetScript('OnHide',hideTip)
    reminder:Hide()
    label(p,'Search',PAGE_WIDTH-640,y+7,68,13,C.muted)
    U.guildSearch=input(p,PAGE_WIDTH-574,y,220,30,'')
    U.guildSearch:SetScript('OnTextChanged',function() U.guildOffset=0;U.RefreshGuild() end)
    U.guildAccounts=button(p,'Show all accounts',PAGE_WIDTH-346,y,174,30,function()
        U.accountView=not U.accountView and 'all' or nil;U.guildOffset=0;U.RefreshGuild()
    end,false,13)
    U.guildUnlinked=button(p,'Unlinked only',PAGE_WIDTH-164,y,144,30,function()
        U.accountView=U.accountView=='unlinked' and 'all' or 'unlinked';U.guildOffset=0;U.RefreshGuild()
    end,false,13)
    U.guildUnlinked:Hide()
    local slider=CreateFrame('Slider',nil,p);U.guildSlider=slider
    slider:SetSize(18,GUILD_PAGE_SIZE*42);slider:SetPoint('TOPRIGHT',-20,-48);slider:SetOrientation('VERTICAL')
    fill(slider,{.11,.067,.041,1});S.CreateInset(slider)
    local thumb=slider:CreateTexture(nil,'OVERLAY');thumb:SetSize(16,42)
    thumb:SetTexture('Interface\\Buttons\\WHITE8X8');thumb:SetVertexColor(.55,.47,.30,1);slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(0,0);slider:SetValueStep(1);slider:SetObeyStepOnDrag(true);slider:SetValue(0)
    slider:SetScript('OnValueChanged',function(_,value)
        if U.updatingGuildSlider then return end
        U.guildOffset=math.floor(value+.5);U.PaintGuild()
    end)
    slider:EnableMouseWheel(true);slider:SetScript('OnMouseWheel',function(_,delta) U.ScrollGuild(-delta*3) end)
    p:EnableMouseWheel(true);p:SetScript('OnMouseWheel',function(_,delta) U.ScrollGuild(-delta*3) end)
end
function U.RefreshGuild()
    if not U.guildRows or not A.db then return end
    local directory=A.MainDirectory
    local ready=A.guildComplete and A.Sync.bound and not directory.rx and
        (A.Sync.notesScanned or directory.observed or (directory.metrics and (directory.metrics.wait=='complete' or directory.metrics.wait=='same directory')))
    local rows=A.Model.AccountRows(A.Data(),A.GuildMembers(),U.accountView,U.guildSearch:GetText(),ready)
    local manage=U.accountView=='unlinked' and ready and A.Access.CanEdit(A.Data())
    U.guildAccounts.caption:SetText(U.accountView and 'Guild members' or 'Show all accounts')
    U.guildUnlinked:SetShown(U.accountView~=nil)
    U.guildUnlinked.caption:SetText(U.accountView=='unlinked' and 'All accounts' or 'Unlinked only')
    for _,row in ipairs(rows) do row.addon=A.Versions.Status(row) end
    table.sort(rows,function(a,b)
        local av,bv=guildSortValue(a,U.guildSort),guildSortValue(b,U.guildSort)
        if av~=bv then if U.guildDescending then return av>bv else return av<bv end end
        if a.main:lower()~=b.main:lower() then return a.main:lower()<b.main:lower() end
        return a.primary.character<b.primary.character
    end)
    for i,b in ipairs(U.guildHeaders) do b.caption:SetTextColor(unpack(U.guildSort==guildSortKeys[i] and C.sorted or C.heading)) end
    if U.view=='Guild' and U.frame and U.frame:IsVisible() then A.MainDirectory.Visible(rows) end
    U.guildList=rows;U.guildCanManage=manage
    U.PaintGuild()
end
function U.PaintGuild()
    local rows=U.guildList;if not rows then return end
    local manage=U.guildCanManage
    U.guildTotal=#rows;U.guildOffset=math.max(0,math.min(U.guildOffset or 0,math.max(0,#rows-GUILD_PAGE_SIZE)))
    for i,row in ipairs(U.guildRows) do
        local data=rows[U.guildOffset+i];row.data=data
        row.manage:SetShown(not not (manage and data and data.unlinked))
        if data and data.unlinked then row.manage.caption:SetText(data.archived and 'Restore profile' or 'Remove profile') end
        if data then
            row:Show();row.cells[2]:SetText((data.duplicate and '|cffff9040! |r' or '')..data.main)
            row.cells[3]:SetText(data.noteOnly and 'Note only' or data.rank)
            row.cells[5]:SetText(fmt(data.ep));row.cells[6]:SetText(fmt(data.gp));row.cells[7]:SetText(fmt(data.pr))
            row.cells[8]:SetText(data.addon==1 and '|TInterface\\RaidFrame\\ReadyCheck-Ready:18|t' or data.addon==-1 and '|TInterface\\RaidFrame\\ReadyCheck-NotReady:18|t' or '—')
            row.primary.character=data.mainCharacter;A.Compat.ApplyClassIcon(row.primary.icon,data.mainCharacter and data.mainCharacter.class)
            row.cells[2]:SetTextColor(A.Compat.ClassColor(data.primary.class))
            local maxAlts=math.floor((guildColumns[4][3]-44)/36)
            for j=1,math.min(maxAlts,#data.alts) do
                local b=row.altIcons[j]
                if not b then
                    b=CreateFrame('Button',nil,row);b:SetSize(32,32);b:SetPoint('TOPLEFT',guildColumns[4][2]+10+(j-1)*36,-5)
                    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints()
                    b:SetScript('OnEnter',guildCharacterTooltip);b:SetScript('OnLeave',function() GameTooltip:Hide() end)
                    row.altIcons[j]=b
                end
                b.character=data.alts[j];A.Compat.ApplyClassIcon(b.icon,b.character.class);b:Show()
            end
            for j=math.min(maxAlts,#data.alts)+1,#row.altIcons do row.altIcons[j]:Hide();row.altIcons[j].character=nil end
            row.more:SetText(#data.alts>maxAlts and ('+'..(#data.alts-maxAlts)) or '')
        else row:Hide() end
    end
    U.guildEmpty:SetText(#rows==0 and ((U.accountView or U.guildSearch:GetText()~='') and 'No matching accounts.' or 'Waiting for the guild roster.') or '')
    U.updatingGuildSlider=true
    U.guildSlider:SetMinMaxValues(0,math.max(0,#rows-GUILD_PAGE_SIZE));U.guildSlider:SetValue(U.guildOffset)
    U.guildSlider:EnableMouse(#rows>GUILD_PAGE_SIZE);U.guildSlider:SetAlpha(#rows>GUILD_PAGE_SIZE and 1 or .35)
    U.updatingGuildSlider=false
    local sortLabel=U.guildSort=='main' and 'Player' or U.guildSort=='pr' and 'Prio' or U.guildSort:sub(1,1):upper()..U.guildSort:sub(2)
    U.guildCount:SetText(string.format('%d-%d / %d  /  %s: %s',#rows>0 and U.guildOffset+1 or 0,math.min(U.guildOffset+GUILD_PAGE_SIZE,#rows),#rows,sortLabel,U.guildDescending and 'descending' or 'ascending'))
end
-- Full paths for the transparent portraits. Drop keeps its compact game icons.
local portraits={
    ['Bandalar']='Bandalar', ['Ancient of Decay']='AncientOfDecay',
    ['Time-Lost Battalion']='TimeLostBattalion', ['Sylvestris Dusksong']='SylvestrisDusksong',
    ['Old Gloomlurker']='OldGloomlurker', ['Gharalis the Abyssal']='GharalisTheAbyssal',
    ['Kathris the Haunted']='KathrisTheHaunted', ['Anara Chillwind']='AnaraChillwind',
    ['Elder Minderel']='ElderMinderel', ['Tracker Stillwind']='TrackerStillwind',
    ['Council of Thorns']='CouncilOfThorns', ['Nythus the Dreambound']='NythusTheDreambound',
    ['The Wild King']='TheWildKing', ['Onyxia']='Onyxia',
}
for boss,file in pairs(portraits) do
    portraits[boss]='Interface\\AddOns\\RedoubtRaidTool\\Media\\Bosses\\Boss'..file..'.tga'
end
local function bossTooltip(b)
    if not b.boss then return end
    GameTooltip:SetOwner(b,'ANCHOR_LEFT');GameTooltip:SetText(b.boss)
    if b.done then
        -- Only look up the timestamp when it is needed, never on every roster refresh.
        if not b.killTime then
            local ledger=A.Data().ledger
            for i=#ledger,1,-1 do
                local e=ledger[i]
                if e.id==b.killID and e.kind=='boss' and e.raid==b.raidID then b.killTime=e.time;break end
            end
        end
        if b.killTime then GameTooltip:AddLine(date('%H:%M',b.killTime),.9,.85,.7) end
    end
    GameTooltip:Show()
end
local function leaveBoss(b)
    if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
end
local function clickBoss(b)
    local d=A.Data()
    local raid=d.raids[d.activeRaid]
    if b:IsEnabled() and b.boss and raid and b.raidID==d.activeRaid and not raid.bosses[b.boss] then
        U.Boss(b.boss)
    end
end
local function buildBossProgress(parent,y,h)
    local tick='Interface\\RaidFrame\\ReadyCheck-Ready'
    local panel=S.CreateSection(parent,'Boss Progress',0,y,L.utilityWidth,h,label,'bosses')
    U.bossPanel=panel;U.bossRows={}
    for i=1,BOSS_PAGE_SIZE do
        local b=CreateFrame('Button',nil,panel)
        b:SetSize(BOSS_SIZE,BOSS_SIZE)
        b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetAllPoints()
        b.highlight=b:CreateTexture(nil,'HIGHLIGHT');b.highlight:SetAllPoints()
        b.highlight:SetBlendMode('ADD');b.highlight:SetAlpha(.2)
        -- Keep the outline and green tick independent of the darkened portrait.
        b.outline=b:CreateTexture(nil,'ARTWORK',nil,1);b.outline:SetTexture(tick)
        b.outline:SetSize(46,46);b.outline:SetPoint('CENTER',0,-14);b.outline:SetVertexColor(0,0,0,1)
        b.check=b:CreateTexture(nil,'OVERLAY');b.check:SetTexture(tick)
        b.check:SetSize(40,40);b.check:SetPoint('CENTER',0,-13)
        if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
        b:SetScript('OnEnter',bossTooltip);b:SetScript('OnLeave',leaveBoss);b:SetScript('OnHide',leaveBoss)
        b:SetScript('OnClick',clickBoss)
        b:Hide();U.bossRows[i]=b
    end
    -- Only non-standard rosters with extra manually recorded bosses need scrolling.
    panel:SetScript('OnMouseWheel',function(_,delta)
        local step=delta>0 and -BOSS_COLUMNS or BOSS_COLUMNS
        local new=math.max(0,math.min(panel.maxOffset or 0,U.bossOffset+step))
        if new~=U.bossOffset then U.bossOffset=new;U.RefreshRaid() end
    end)
    return panel
end

function U.Create()
    if U.frame then return end
    -- Only discard anchors from the compact shell, once; preserve other preferences.
    local ui=A.db.ui
    if ui.layout==2 then ui.scale=1;ui.position=nil end
    ui.layout=3
    local f=CreateFrame('Frame','RedoubtRaidToolFrame',UIParent); U.frame=f
    f:SetSize(WINDOW_WIDTH,WINDOW_HEIGHT); f:SetFrameStrata('DIALOG'); f:SetClampedToScreen(true); f:EnableMouse(true)
    S.CreateNineSlicePanel(f,'Walnut')
    local header=box(f,0,0,WINDOW_WIDTH,110,{.06,.06,.07,1}); U.header=header; header.bg:SetAlpha(0); S.CreateHeader(header); header:EnableMouse(true); f:SetMovable(true); header:RegisterForDrag('LeftButton')
    header:SetScript('OnDragStart',function() f:StartMoving() end)
    header:SetScript('OnDragStop',function()
        f:StopMovingOrSizing(); local point,_,relative,x,y=f:GetPoint(); A.db.ui.position={point,relative,x,y}
    end)
    U.logo=header:CreateTexture(nil,'ARTWORK'); U.logo:SetSize(136,136); U.logo:SetPoint('TOPLEFT',18,20)
    U.logo:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\RedoubtEmblem.tga'); U.logo:SetTexCoord((128-64/(.95*.90))/256,(128+64/(.95*.90))/256,(155-71/(.95*.90))/256,(155+71/(.95*.90))/256)
    U.logo:SetVertexColor(1,1,1,1); U.logo:SetAlpha(1)
    U.logoShield=header:CreateTexture(nil,'OVERLAY'); U.logoShield:SetSize(148,148); U.logoShield:SetPoint('TOPLEFT',12,26)
    U.logoShield:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\ShieldFrame.tga')
    if header.CreateMaskTexture and U.logo.AddMaskTexture then
        U.logoMask=header:CreateMaskTexture(nil,'ARTWORK')
        U.logoMask:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\ShieldSilhouette.tga','CLAMPTOBLACKADDITIVE','CLAMPTOBLACKADDITIVE')
        U.logoMask:SetAllPoints(U.logo)
        U.logo:AddMaskTexture(U.logoMask)
    end
    U.heading=label(header,'Redoubt Raid Tool',180,18,760,34,{228/255,192/255,120/255,1},'title')
    U.headerSubtitle=label(header,'Raid management',181,59,570,22,C.text,'helper')
    S.CreateHeaderDivider(header,L.utilityX-172,39)
    U.activeRaidLabel=label(header,'Active raid:',L.utilityX-145,44,100,16,C.text,'helper')
    U.activeRaidName=label(header,'None',L.utilityX-35,44,WINDOW_WIDTH-L.utilityX-22,16,{1,.65,.12,1},'body')
    local raids=CreateFrame('Button',nil,header);raids:SetPoint('LEFT',U.activeRaidLabel,'LEFT');raids:SetSize(216,28)
    raids:SetScript('OnEnter',function(self)
        GameTooltip:SetOwner(self,'ANCHOR_BOTTOM');GameTooltip:SetText('Open guild raids')
        local folders=A.Model.HistoryFolders(A.Data());local n=0
        for _,r in ipairs(folders) do if r.ongoing then n=n+1;GameTooltip:AddLine(r.name..' / '..charLabel(r.owner or '?')..' / '..date('%H:%M',r.time),1,.86,.54) end end
        if n==0 then GameTooltip:AddLine('None') end;GameTooltip:AddLine('Click for activity history.');GameTooltip:Show()
    end)
    raids:SetScript('OnLeave',function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
    raids:SetScript('OnClick',function() U.Show('History') end)
    U.headerClose=S.CreateHeaderClose(header,function() f:Hide() end)
    local sidebar=CreateFrame('Frame',nil,f);U.sidebar=sidebar
    sidebar:SetWidth(L.sidebarWidth)
    sidebar:SetPoint('TOPLEFT',f,'TOPLEFT',0,-header:GetHeight())
    sidebar:SetPoint('BOTTOMLEFT',f,'BOTTOMLEFT',0,S.theme.borderSize)
    U.nav,U.sidebarFooter=S.CreateSidebar(sidebar,L.navigation,button,function(view) U.Show(view) end)
    -- Keep labels on the same frame as the footer art, above its background.
    label(U.sidebarFooter,'Made by Stoneward',8,25,L.sidebarWidth-36,14,C.text,'helper')
    label(U.sidebarFooter,'Guild Artificial Intelligence',8,47,L.sidebarWidth-36,13,C.muted,'helper')
    label(U.sidebarFooter,'EU Horde-PvP',8,68,L.sidebarWidth-36,13,C.muted,'helper')
    label(U.sidebarFooter,(A.version:gsub('-alpha','')),8,101,190,12,C.muted)
    U.title=label(f,'Raid management',L.contentX,122,780,18,C.gold,'section'); U.subtitle=label(f,'',L.contentX+1,151,960,12,C.muted); U.title:Hide(); U.subtitle:Hide()
    U.pages={}
    -- Raid roster is independent from the loot history page.
    local shared=box(f,L.contentX,L.contentY,L.contentWidth,L.contentHeight,C.bg); U.shared=shared
    U.rosterTabs=box(shared,0,0,L.contentWidth,38,C.bg)
    shared.bg:Hide();U.rosterTabs.bg:Hide()
    U.standingsTab=button(U.rosterTabs,'Standings',0,0,150,38,function() U.buffShown=false;U.dropShown=false;U.lootTabShown=false; U.Refresh() end,nil,nil,true)
    U.buffTab=button(U.rosterTabs,'Buff Check',154,0,150,38,function() U.buffShown=true;U.dropShown=false;U.lootTabShown=false; U.Refresh() end,nil,nil,true)
    U.dropTab=button(U.rosterTabs,'Drop',308,0,150,38,function() U.buffShown=false;U.dropShown=true;U.lootTabShown=false;U.Refresh() end,nil,nil,true)
    U.lootTab=button(U.rosterTabs,'Active Loot Session',462,0,226,38,function() U.buffShown=false;U.dropShown=false;U.lootTabShown=true;U.Refresh() end,nil,nil,true)
    U.BuildLootTab(shared)
    U.BuildDrop(shared)
    U.BuildBuffCheck(shared)
    U.BuildTable(shared)
    U.pages.Raid=box(f,L.utilityX,L.contentY,L.utilityWidth,L.contentHeight,C.bg)
    local raid=U.pages.Raid
    raid.bg:Hide()
    U.instance=1
    U.utilitySections=S.StackSections(raid,L.sections,{
      control=function(parent,y,h)
        local control=S.CreateSection(parent,'Raid Control',0,y,L.utilityWidth,h,label,'control')
        U.startButton=imageButton(control,'StartRaid','Start Raid',42,U.Start)
        U.breakButton=imageButton(control,'BreakTime','Break Time',100,U.Break)
        U.monitorButton=imageButton(control,'RaidMonitor','Raid Monitor',158,function() if A.Access.RaidInProgress(A.Data()) then U.ToggleMonitor() end end)
        U.endButton=imageButton(control,'EndRaid','End Raid',216,function()
            local d=A.Data();local id=d.activeRaid
            if not id or not A.Access.CanControlRaid(d) then return end
            U.Dialog('End Raid',{},function()
                assert(A.Data()==d and d.activeRaid==id,'The active raid changed.')
                A.Model.EndRaid(d,A.Compat.Actor(),A.Compat.Now())
            end,'Uzavrit aktualni raid? Body a historie zustanou ulozene.')
            U.dialog.raidControlID=id;U.dialog.raidDatabase=d
        end)
        return control
      end,
      bosses=buildBossProgress,
      attendance=function(parent,y,h)
        local ap=S.CreateSection(parent,'Attendance Snapshot',0,y,L.utilityWidth,h,label,'attendance')
    U.attendancePanel=ap
    ap:EnableMouse(true);ap:SetScript('OnMouseUp',function(_,which) if which=='LeftButton' then U.Attendance() end end)
    U.attendanceStatus=attendanceStatus(ap,8,38,L.utilityWidth-16,48)
    U.snapshotButton=button(ap,'Attendance',L.utilityWidth-154,88,136,24,U.Attendance,false,13)
        return ap
      end,
    })
    U.BuildGuild(f)
    U.BuildLoot(f)
    -- History page: the same dark frame and alternating rows as Standings.
    local hist=S.CreateSection(f,'Activity History',L.contentX,L.contentY,PAGE_WIDTH,L.contentHeight,label,nil,'History'); U.pages.History=hist
    U.historySearch=input(hist,18,50,PAGE_WIDTH-244,32,''); U.historySearch:SetScript('OnTextChanged',function() U.historyOffset=0; U.historySearchCollapsed={}; U.RefreshHistory() end)
    button(hist,'Full history sync',PAGE_WIDTH-206,50,182,32,function() A.Print(A.Sync.RefreshHistory()) end)
    U.historyRows={};U.historyBands={}
    for i=1,HISTORY_ROWS do
        local row=CreateFrame('Button',nil,hist);row:SetPoint('TOPLEFT',18,-(98+(i-1)*HISTORY_ROW_HEIGHT));row:SetSize(PAGE_WIDTH-64,HISTORY_ROW_HEIGHT);row.bg=fill(row,C.bg);U.historyBands[i]=row
        row:SetScript('OnClick',function(self) if self.folderID then U.ToggleHistoryGroup(self.folderID) end end)
        row:SetScript('OnEnter',function(self)
            if self.item then GameTooltip:SetOwner(self,'ANCHOR_RIGHT');A.ItemPrice.Hyperlink(GameTooltip,self.item);GameTooltip:Show() end
        end)
        row:SetScript('OnLeave',function(self) if GameTooltip:IsOwned(self) then GameTooltip:Hide() end end)
        row.open=label(row,'+',PAGE_WIDTH-116,4,36,18,C.gold);row.open:SetJustifyH('RIGHT')
        S.CreateRosterRow(row,{{'',0,PAGE_WIDTH-64}})
        U.historyRows[i]=label(row,'',12,10,PAGE_WIDTH-156,12,C.text,'helper')
    end
    local slider=CreateFrame('Slider',nil,hist);U.historySlider=slider
    slider:SetSize(18,HISTORY_ROWS*HISTORY_ROW_HEIGHT);slider:SetPoint('TOPRIGHT',-20,-98);slider:SetOrientation('VERTICAL')
    fill(slider,{.11,.067,.041,1});S.CreateInset(slider)
    local thumb=slider:CreateTexture(nil,'OVERLAY');thumb:SetSize(16,42)
    thumb:SetTexture('Interface\\Buttons\\WHITE8X8');thumb:SetVertexColor(.55,.47,.30,1);slider:SetThumbTexture(thumb)
    slider:SetMinMaxValues(0,0);slider:SetValueStep(1);slider:SetObeyStepOnDrag(true);slider:SetValue(0)
    slider:SetScript('OnValueChanged',function(_,value)
        if U.updatingHistorySlider then return end
        U.historyOffset=math.floor(value+.5);U.PaintHistory()
    end)
    slider:EnableMouseWheel(true);slider:SetScript('OnMouseWheel',function(_,delta) U.ScrollHistory(-delta*3) end)
    U.historyCount=label(hist,'',20,L.contentHeight-34,PAGE_WIDTH-220,12,C.muted)
    hist:EnableMouseWheel(true); hist:SetScript('OnMouseWheel',function(_,delta) U.ScrollHistory(-delta*3) end)
    U.pages.Consumables=U.BuildConsumables(f)
    -- Import and Export remain separate editors so refresh never erases drafts.
    local exp=S.CreateSection(f,'Guild Backup / Export',L.contentX,L.contentY,PAGE_WIDTH,L.contentHeight,label,nil,'Study'); U.pages.Export=exp
    label(exp,'Full guild snapshot, Main / alt links, EP / GP, all raids, attendance, bosses and loot history.',20,48,PAGE_WIDTH-40,14,C.text)
    label(exp,'1. Generate backup   2. Select text + Ctrl+C   3. Open the included BackupTool.html, paste and Save TXT.',20,76,PAGE_WIDTH-40,13,C.muted)
    U.exportSummary=label(exp,'Generate a snapshot of the current profile. WoW uses copy / paste for file transfer.',20,108,PAGE_WIDTH-40,13,C.gold)
    U.exportEdit=scrollText(exp,18,140,PAGE_WIDTH-36,L.contentHeight-208)
    U.exportEdit:SetMaxLetters(A.Backup.MAX_BYTES)
    local review,prevPage,nextPage
    local function clearReview()
        exp:SetScript('OnUpdate',nil)
        review=nil;prevPage:Hide();nextPage:Hide()
    end
    U.ClearReview=clearReview
    local function showPage(index)
        local first=review.starts[index]
        local last=(review.starts[index+1] or (#review.raw+1))-1
        U.exportEdit:SetText(review.raw:sub(first,last));U.exportEdit:SetFocus();U.exportEdit:HighlightText()
        review.page=index
        U.exportSummary:SetText(('%s  /  Part %d of %d  /  Copy parts in order to TXT.'):format(review.title,index,#review.starts))
        enabled(prevPage,index>1);enabled(nextPage,index<#review.starts)
    end
    prevPage=button(exp,'Previous part',PAGE_WIDTH-280,99,124,30,function() if review and review.page and review.page>1 then showPage(review.page-1) end end)
    nextPage=button(exp,'Next part',PAGE_WIDTH-148,99,124,30,function() if review and review.page and review.page<#review.starts then showPage(review.page+1) end end)
    clearReview()
    exp:HookScript('OnHide',function()
        if review and not review.raw then clearReview();U.exportSummary:SetText('Review preparation cancelled.') end
    end)
    button(exp,'Review copy',20,L.contentHeight-52,140,32,function()
        A.Safe(function()
            local db=A.Data();local copies=db.guildSync and db.guildSync.reviewCopies
            assert(copies and #copies>0,'No local history was set aside for review.')
            clearReview();U.discord=nil
            local i=math.min(U.reviewCopyIndex or #copies,#copies)
            local copy=copies[i]
            review={title=('Local review %d/%d  /  %s'):format(i,#copies,dateText(copy.at)),starts={1}}
            U.exportEdit:SetText('');U.exportSummary:SetText(review.title..'  /  Preparing…')
            local deadline
            local function step() if A.HistorySync.CPU()>=deadline then coroutine.yield() end end
            local job=coroutine.create(function()
                local raw=A.Backup.Encode({format='Redoubt local review',createdAt=copy.at,reason=copy.reason,database=copy.data},step)
                local first=1
                while first+4096<=#raw do
                    local boundary=first+4096
                    while raw:byte(boundary)>=128 and raw:byte(boundary)<192 do boundary=boundary-1 end
                    review.starts[#review.starts+1]=boundary;first=boundary;step()
                end
                return raw
            end)
            exp:SetScript('OnUpdate',function()
                if db~=A.Data() then clearReview();return end
                deadline=A.HistorySync.CPU()+1
                local ok,raw=coroutine.resume(job)
                if not ok then clearReview();U.exportSummary:SetText('Review export failed.');A.Print(tostring(raw));return end
                if coroutine.status(job)=='dead' then
                    exp:SetScript('OnUpdate',nil);review.raw=raw
                    prevPage:Show();nextPage:Show();showPage(1)
                    U.reviewCopyIndex=i>1 and i-1 or #copies
                end
            end)
        end)
    end)
    button(exp,'Discord report',172,L.contentHeight-52,152,32,function() U.ShowDiscord() end)
    button(exp,'Next message',332,L.contentHeight-52,152,32,U.DiscordNext)
    button(exp,'Mark as posted',492,L.contentHeight-52,166,32,U.DiscordDone)
    button(exp,'Select text',PAGE_WIDTH-406,L.contentHeight-52,160,32,function() U.exportEdit:SetFocus();U.exportEdit:HighlightText() end)
    U.generateBackupButton=button(exp,'Generate backup',PAGE_WIDTH-238,L.contentHeight-52,220,32,function()
        A.Safe(function()
            clearReview()
            local profile=A.Group.LocalStore().profile
            local raw,summary=A.Backup.Create(A.Data(),A.GuildMembers(),profile,A.Compat.Now())
            U.exportEdit:SetText(raw);U.exportEdit:SetFocus();U.exportEdit:HighlightText()
            U.exportSummary:SetText(string.format('%s  /  %s  /  %d guild characters  /  %d player accounts  /  %d events  /  %d raids',profile,dateText(summary.createdAt),summary.guildCharacters,summary.players,summary.events,summary.raids))
        end)
    end,true)
    local imp=S.CreateSection(f,'Guild Backup / Import',L.contentX,L.contentY,PAGE_WIDTH,L.contentHeight,label,nil,'Study'); U.pages.Import=imp
    label(imp,'Restore the entire guild state and history from a Redoubt backup TXT file.',20,48,PAGE_WIDTH-40,14,C.text)
    label(imp,'1. Open TXT in BackupTool.html   2. Copy its text here   3. Review backup and confirm restoration.',20,76,PAGE_WIDTH-40,13,C.muted)
    label(imp,'Replaces the current profile after confirmation. GP below 50 is raised to 50 and recorded in history.',20,108,PAGE_WIDTH-40,13,C.gold)
    U.importEdit=scrollText(imp,18,140,PAGE_WIDTH-36,L.contentHeight-208);U.importEdit:SetMaxLetters(A.Backup.MAX_BYTES)
    U.reviewBackupButton=button(imp,'Review backup',PAGE_WIDTH-238,L.contentHeight-52,220,32,function()
        A.Safe(function()
            local bundle,summary=A.Backup.Read(U.importEdit:GetText());local d=A.Data();local state=A.Backup.ProfileToken(d);local committed=false
            U.Dialog('Restore guild backup',{},function()
                assert(not committed,'This backup was already restored.')
                A.RestoreBackup(bundle,d,state);committed=true
                U.Status('Guild state and complete history restored.')
            end,string.format('Source: %s / %s\n%d guild characters / %d player accounts\n%d history events / %d raids\nReplaces %s with this snapshot.',bundle.profile,date('%Y-%m-%d %H:%M',summary.createdAt),summary.guildCharacters,summary.players,summary.events,summary.raids,A.Group.LocalStore().profile),4)
        end)
    end,true)
    local page=S.CreateSection(f,'Display & Tools',L.contentX,L.contentY,PAGE_WIDTH,L.contentHeight,label,nil,'Walnut'); U.pages.Settings=page
    local debugWidth=math.floor(PAGE_WIDTH*.44)
    local settings=CreateFrame('Frame',nil,page);settings:SetSize(debugWidth,L.contentHeight);settings:SetPoint('TOPLEFT');U.debugPanel=settings
    local toolWidth=math.floor((debugWidth-46)/2)
    button(settings,'Reset position',18,48,toolWidth,32,function() A.db.ui.scale=1; A.db.ui.position=nil; U.Reset() end)
    button(settings,'Client info',28+toolWidth,48,toolWidth,32,function()
        A.Print(A.Compat.Build()..' | player: '..A.Compat.Actor()..' | '..A.version)
        if A.Sync then A.Print(A.Sync.MainStatus());A.Print(A.Sync.HistoryStatus());A.Print(A.Gossip.Status()) end
    end)
    U.measureButton=button(settings,'Measure sync: off',18,96,toolWidth,30,function()
        A.HistorySync.Toggle();U.measureButton.caption:SetText(A.HistorySync.Enabled() and 'Measure sync: on' or 'Measure sync: off')
    end)
    button(settings,'Sync measurements',28+toolWidth,96,toolWidth,30,function()
        local h=A.HistorySync
        local txt=h.Text();if txt=='' then txt='No completed measurements yet. Enable measurement, then use Full history sync in History.' end
        U.helpEdit:SetText(txt);U.helpEdit:SetFocus();U.helpEdit:HighlightText()
    end)
    U.syncDebug=button(settings,'Sync debug: off',18,134,toolWidth,30,function()
        A.SyncDebug.Toggle();U.syncDebug.caption:SetText(A.SyncDebug.Enabled() and 'Sync debug: on' or 'Sync debug: off')
    end)
    button(settings,'Copy debug report',28+toolWidth,134,toolWidth,30,function()
        U.helpEdit:SetText(A.SyncDebug.Text());U.helpEdit:SetFocus();U.helpEdit:HighlightText()
    end)
    button(settings,'Verify local history',28+toolWidth,171,toolWidth,28,function()
        A.Safe(A.HistoryFingerprint.Audit)
    end)
    button(settings,'Clear local history',18,171,toolWidth,28,function()
        local d=A.Data()
        U.Dialog('Clear local history',{{'Type DELETE to confirm',''}},function(values)
            A.LocalHistory.Request(d,values[1])
        end,'Clears EP/GP history and balances, raids, loot and the history journal for this local profile. Last known Main names stay available for display. Other guild members keep their copies. The UI will reload. A later sync can restore records that another guild member has.',5,'Clear & reload')
    end)
    U.monitorStyleButton=button(settings,'Raid Monitor style',18,208,2*toolWidth+10,30,U.CycleMonitorStyle)
    local _,monitorKey=monitorStyle();U.SetMonitorStyle(monitorKey)
    label(settings,'Report / Help',20,248,debugWidth-36,16,C.gold,'section')
    U.helpEdit=scrollText(settings,18,278,debugWidth-36,L.contentHeight-298);U.helpEdit:SetText(A.Help)
    U.BuildPointSettings(page,debugWidth+12,36,PAGE_WIDTH-debugWidth-22,L.contentHeight-44)
    -- Additional pages can be supplied by navigation entries without editing the shell.
    for _,item in ipairs(L.navigation) do if item.build and not U.pages[item.id] then U.pages[item.id]=item.build(f,L,U) end end
    buildDecayWatermark(f)
    U.CreateResizeGrip()
    f:SetScript('OnHide',function() U.StopResize(); if U.instancePicker then U.instancePicker:Hide() end; if U.dialog then U.dialog:Hide() end; if U.breakPicker then U.breakPicker:Hide() end; if U.bossPicker then U.bossPicker:Hide() end; if U.attendancePicker then U.attendancePicker:Hide() end; GameTooltip:Hide() end)
    tinsert(UISpecialFrames,'RedoubtRaidToolFrame'); U.ApplyPosition(); f:Hide()
end
function U.ApplyPosition()
    local f=U.frame; if not f then return end
    local cfg=A.db.ui or {}; local requested=tonumber(cfg.scale) or 1
    f:SetScale(fitScale(requested))
    f:ClearAllPoints()
    local p=cfg.position
    if p then f:SetPoint(p[1],UIParent,p[2],p[3],p[4]) else f:SetPoint('CENTER') end
end
function U.Reset() U.Create(); U.ApplyPosition(); U.frame:Show(); U.Refresh() end
-- Revoke confirmations and drafts now, before the next guild can reuse the
-- same player or raid IDs. The caller redraws after binding the new database.
function U.ProfileChanged()
    if U.ClearReview then U.ClearReview() end
    U.LootWarning(nil);U.MainWarning(nil)
    U.discord,U.reviewCopyIndex,U.selected,U.browseLoot=nil,nil,nil,nil
    U.guildList,U.lootList,U.historyList=nil,nil,nil
    U.historyDatabase,U.historySearchCollapsed,U.historyRequests,U.dropDatabase=nil,nil,nil,nil
    U.offset,U.guildOffset,U.lootOffset,U.historyOffset,U.dropOffset=0,0,0,0,0
    if U.dialog then U.dialog.callback=nil end
    for _,key in ipairs({'dialog','recipientPicker','instancePicker','breakPicker','attendancePicker','bossPicker'}) do
        local p=U[key]
        if p then p:Hide();p.database=nil end
    end
    if not U.frame then return end
    U.activeRaidName:SetText('None');U.shared:Hide()
    if U.view~='Consumables' and U.pages[U.view] then U.pages[U.view]:Hide() end
    local detail=U.pages.Loot.detail
    if detail then detail:Hide();detail.session=nil;detail.database=nil;detail.card.offer=nil end
    local p=U.lootTabPanel
    p.list,p.scope,p.card.offer,p.card.offerID=nil,nil,nil,nil
    p.card:Hide()
    U.pointSettings.database=nil;U.pointSettings.dirty=false
    for _,edit in ipairs(U.pointSettings.fields) do edit:ClearFocus() end
    for _,edit in ipairs({U.exportEdit,U.importEdit,U.helpEdit}) do edit:ClearFocus();edit:SetText('') end
    U.helpEdit:SetText(A.Help);U.exportSummary:SetText('Generate a snapshot of the current profile.')
    for _,edit in ipairs({U.guildSearch,U.lootSearch,U.historySearch}) do
        -- Search handlers rebuild views, so suppress them during detachment.
        local changed=edit:GetScript('OnTextChanged')
        edit:ClearFocus();edit:SetScript('OnTextChanged',nil);edit:SetText('');edit:SetScript('OnTextChanged',changed)
    end
end
-- Discord: the addon cannot post anything itself. It prepares messages below
-- Discord's length limit; an officer copies them into the channel by hand.
local function discordMessage()
    local r=U.discord.report;local i=U.discord.index
    U.exportEdit:SetText(r.messages[i]);U.exportEdit:SetFocus();U.exportEdit:HighlightText()
    U.exportSummary:SetText(string.format('Discord report  /  message %d of %d  /  %d changes  /  Ctrl+C, paste into the channel, then Mark as posted.',i,#r.messages,r.changes))
end
function U.ShowDiscord(all)
    U.Show('Export');U.ClearReview()
    A.Safe(function() U.discord={report=A.Discord.Build(A.Data(),all),index=1};discordMessage() end)
end
function U.DiscordNext()
    if not U.discord then return U.ShowDiscord() end
    U.discord.index=U.discord.index%#U.discord.report.messages+1;discordMessage()
end
function U.DiscordDone()
    if not U.discord then A.Print('Discord: build a report first (/rr discord).');return end
    local n=A.Discord.Mark(U.discord.report);U.discord=nil
    A.Print('Discord: '..n..' history events marked as posted.')
    if U.exportSummary then U.exportSummary:SetText('Discord: '..n..' history events marked as posted. The next report starts after them.') end
end
function U.Show(view)
    U.Create(); U.view=view or 'Raid'; U.offset=0; U.buffShown=false;U.dropShown=false;U.lootTabShown=false; U.frame:Show(); U.Refresh()
    if U.view=='Export' then U.exportEdit:SetFocus(); U.exportEdit:HighlightText() end
end
function U.Toggle()
    U.Create(); if U.frame:IsShown() then U.frame:Hide() else U.frame:Show(); U.Refresh() end
end
function U.RefreshTable()
    local d=A.Data(); local classes={}
    for _,member in ipairs(A.currentRaidMembers or {}) do
        local key=A.Compat.NameKey(member.character); if key then classes[key]=member.class end
    end
    local rows=A.Model.RaidRows(d,A.currentRaidMembers)
    U.rosterTitle:SetText('Current Raid Roster ('..#rows..'/40)')
    for i,b in ipairs(U.columnHeaders) do
        local sorted=U.sort==sortKeys[i]
        b.caption:SetTextColor(unpack(sorted and C.sorted or C.heading))
        b.arrow:SetText(sorted and (U.descending and 'v' or '^') or '')
    end
    local maxPr=0
    for _,r in ipairs(rows) do
        if not r.pug then maxPr=math.max(maxPr,r.pr or 0) end
    end
    local key=U.sort
    table.sort(rows,function(a,b)
        local av,bv
        if key=='prio' then
            if a.priority~=b.priority then if U.descending then return a.priority>b.priority else return a.priority<b.priority end end
            av,bv=a.pr,b.pr
        else av,bv=a[key],b[key] end
        if av==bv then return a.character<b.character end
        if U.descending then return av>bv else return av<bv end
    end)
    U.rowCount=#rows; U.offset=math.max(0,math.min(U.offset,math.max(0,#rows-U.pageSize)))
    for i,b in ipairs(U.rows) do
        local r=i<=U.pageSize and rows[U.offset+i] or nil; b.row=r
        if r then
            b:Show(); b.bg:SetVertexColor(unpack(r.character==U.selected and {.29,.18,.085,1} or rosterRowColors[(i-1)%2+1]))
            b.bg:SetAlpha(r.character==U.selected and .96 or .54)
            local class=classes[A.Compat.NameKey(r.character)] or r.class; r.class=class
            b.iconSource=A.Compat.ApplyClassIcon(b.icon,class)
            local vals={charLabel(r.character),r.player,r.pug and '—' or fmt(r.ep),r.pug and '—' or fmt(r.gp),r.pug and '—' or fmt(r.pr)}
            for j,cell in ipairs(b.cells) do cell:SetText(vals[j]); cell:SetTextColor(unpack(C.text)) end
            b.cells[1]:SetTextColor(A.Compat.ClassColor(class))
            b.prioTrack:SetShown(not r.pug)
            local fraction=maxPr>0 and math.max(0,r.pr or 0)/maxPr or 0
            b.prioFill:SetShown(not r.pug and fraction>0)
            if fraction>0 then b.prioFill:SetWidth(prioBarWidth*fraction) end
        else b:Hide() end
    end
    U.empty:SetText(#rows==0 and ('No characters in this view.\nJoin a raid: its members appear automatically.') or '')
    U.rowFooter:SetText(string.format('%d-%d / %d characters',#rows>0 and U.offset+1 or 0,math.min(U.offset+U.pageSize,#rows),#rows))

end


local function layoutBossGrid(panel,visible)
    local width,height=panel:GetWidth(),panel:GetHeight()
    if panel.visibleCells==visible and panel.gridWidth==width and panel.gridHeight==height then return end
    panel.visibleCells,panel.gridWidth,panel.gridHeight=visible,width,height
    -- Centre each row within 20 px side margins and the grid beneath the header.
    local rows=math.ceil(visible/BOSS_COLUMNS)
    local stepX=math.floor((width-40-BOSS_SIZE)/(BOSS_COLUMNS-1))
    local stepY=BOSS_SIZE+28
    local top=math.floor((height+32-BOSS_SIZE-(rows-1)*stepY)/2)
    for i=1,visible do
        local row=math.floor((i-1)/BOSS_COLUMNS)
        local columns=math.min(BOSS_COLUMNS,visible-row*BOSS_COLUMNS)
        local left=math.floor((width-BOSS_SIZE-(columns-1)*stepX)/2)
        local b=U.bossRows[i]
        b:ClearAllPoints()
        b:SetPoint('TOPLEFT',left+(i-1)%BOSS_COLUMNS*stepX,-top-row*stepY)
    end
end

local function updateBossPortrait(b,name,raidID,killID,canControl)
    if not name then
        if b.boss then b:Hide();b.boss,b.raidID,b.killID,b.killTime=nil,nil,nil,nil end
        return
    end
    local done=killID~=nil
    local canRecord=canControl and not done or false
    if b.boss==name and b.raidID==raidID and b.killID==killID and b.canRecord==canRecord then return end
    if b.boss~=name then
        local path=portraits[name] or 'Interface\\Icons\\INV_Misc_Bone_Skull_02'
        if b.icon:SetTexture(path)==false then
            path='Interface\\Icons\\INV_Misc_QuestionMark';b.icon:SetTexture(path)
        end
        b.highlight:SetTexture(path)
    end
    b.boss,b.raidID,b.killID,b.killTime=name,raidID,killID,nil
    b.done,b.canRecord=done,canRecord
    b.icon:SetDesaturated(done)
    local light=done and .31 or 1
    b.icon:SetVertexColor(light,light,light,1)
    b.outline:SetShown(done);b.check:SetShown(done)
    if canRecord then b:Enable() else b:Disable() end
    b.highlight:SetShown(canRecord)
    b:Show()
    if GameTooltip:IsOwned(b) then bossTooltip(b) end
end

local function refreshBossProgress(d,r,canControl)
    local bosses={}; local instance=r and r.name or A.Instances[U.instance or 1].name
    for _,v in ipairs(A.Instances) do if v.name==instance then for _,b in ipairs(v.bosses) do bosses[#bosses+1]=b end; break end end
    -- Include manually entered bosses not in the preset, without losing them.
    if r then
        local known={}; for _,b in ipairs(bosses) do known[b]=true end
        local extra={}; for b in pairs(r.bosses) do if not known[b] then extra[#extra+1]=b end end
        table.sort(extra); for _,b in ipairs(extra) do bosses[#bosses+1]=b end
    end
    local kills=r and count(r.bosses) or 0
    local panel=U.bossPanel
    local raidID=r and (d.activeRaid or d.lastRaid)
    if panel.raidID~=raidID or panel.instance~=instance then
        U.bossOffset=0;panel.raidID=raidID;panel.instance=instance
    end
    local maxOffset=math.max(0,math.ceil(#bosses/BOSS_COLUMNS)-BOSS_ROWS)*BOSS_COLUMNS
    if panel.maxOffset~=maxOffset then
        panel.maxOffset=maxOffset
        panel:EnableMouseWheel(maxOffset>0)
    end
    U.bossOffset=math.min(U.bossOffset,maxOffset)
    layoutBossGrid(panel,math.min(BOSS_PAGE_SIZE,#bosses-U.bossOffset))
    for i,b in ipairs(U.bossRows) do
        local name=bosses[U.bossOffset+i]
        updateBossPortrait(b,name,raidID,r and r.bosses[name] or nil,canControl)
    end
    panel.title:SetText('Boss Progress ('..kills..'/'..#bosses..')')
end

function U.RefreshRaid()
    local d=A.Data(); local r=currentRaid(); local active=r and d.activeRaid
    local running=A.Access.RaidInProgress(d);local control=A.Access.CanControlRaid(d)
    refreshBossProgress(d,r,active and control)
    local canStart=control and not running and not d.activeRaid
    if U.instancePicker and U.instancePicker:IsShown() and not canStart then U.instancePicker:Hide() end
    enabled(U.startButton,canStart); enabled(U.endButton,control and active)
    enabled(U.breakButton,control and active); enabled(U.snapshotButton,control and active); enabled(U.monitorButton,running)
    updateAttendanceStatus(U.attendanceStatus,r and r.attendance)
end
function U.ScrollHistory(delta)
    U.historyOffset=math.max(0,math.min(math.max(0,(U.historyTotal or 0)-HISTORY_ROWS),U.historyOffset+delta));U.PaintHistory()
end
local function historyFolderTitle(folder)
    if folder.outside then return folder.name end
    local prefix=date('%d.%m.%Y',folder.time)..'  '..folder.name..(folder.owner and (' · '..charLabel(folder.owner)) or '')..'  /  '
    local a=date('%H:%M',folder.time)
    local b=folder.finish and date(date('%Y%m%d',folder.time)==date('%Y%m%d',folder.finish) and '%H:%M' or '%d.%m.%Y %H:%M',folder.finish)
    if folder.pendingStart then return prefix..'Raid start pending' end
    return prefix..'Start '..a..'  /  End '..(b or (folder.ongoing~=false and 'in progress' or 'not recorded'))
end
function U.ToggleHistoryGroup(id)
    U.historyExpanded=U.historyExpanded or {}
    if U.historySearch:GetText()~='' then
        U.historySearchCollapsed=U.historySearchCollapsed or {}
        U.historySearchCollapsed[id]=not U.historySearchCollapsed[id]
    elseif type(id)=='string' and id:sub(1,6)=='month:' then
        local open=U.historyExpanded[id]
        if open==nil then open=id=='month:'..date('%Y-%m',A.Compat.Now()) end
        U.historyExpanded[id]=not open
    else U.historyExpanded[id]=not U.historyExpanded[id] end
    U.RefreshHistory()
end
local function historyEventText(row,authors,db,items)
    local link,search
    local e=row.event;local detail
    if row.kind=='decay' then detail='Decay - all EP and GP lowered by 20%'
    else
        local reason=A.Rules.EventReason(e)
        if e.kind=='loot' and e.item and (e.lootSession or reason:match('^Loot award #%d+$')) then
            local session=e.lootSession and A.Loot.Sessions(db)[e.lootSession]
            local ref=session and session.link or e.item
            local cached=items[ref]
            if not cached then
                local name,itemLink,quality,icon=A.Compat.ItemDetails(ref)
                if quality==nil then
                    name=ref:match('%[(.-)%]') or (reason:match('^Loot award: (.+)$')) or name
                    U.historyRequests=U.historyRequests or {}
                    if not U.historyRequests[e.item] then U.historyRequests[e.item]=true;A.Compat.RequestItem(e.item) end
                end
                local red,green,blue=A.Compat.ItemQualityColor(quality or (e.pricing and e.pricing.quality))
                local color=string.format('%02x%02x%02x',math.floor(red*255+.5),math.floor(green*255+.5),math.floor(blue*255+.5))
                cached={name=name,link=ref:find('|Hitem:',1,true) and ref or itemLink,art='|T'..icon..':15:15|t |cff'..color..name..'|r'};items[ref]=cached
            end
            reason='Loot award: '..cached.art;link=cached.link;search=cached.name..' '..e.item
        end
        detail=A.Model.DisplayMain(db,e.main)..' / '..e.currency:upper()..' '..((e.delta>0 or (e.delta==0 and not e.boss)) and '+' or '')..fmt(e.delta)..' / '..reason
        if e.before and e.after then detail=detail..' / '..fmt(e.before)..' -> '..fmt(e.after) end
    end
    return date('%d.%m.%Y %H:%M:%S',e.time)..'  |  '..(A.Model.DisplayMain(db,e.actorMain or authors[A.Compat.NameKey(e.actor)]) or charLabel(e.actor) or 'Unknown')..'  |  '..detail,link,search
end
function U.RefreshHistory()
    if not U.historySearch or not A.db then return end
    local d=A.Data()
    if U.historyDatabase~=d then
        U.historyDatabase=d;U.historyExpanded={};U.historyOffset=0
        if U.historySearch:GetText()~='' then U.historySearch:SetText('');return end
    end
    local folders=A.Model.HistoryFolders(d)
    local authors,items={},{}
    local guild
    local function formatRow(row)
        local e=row.event
        if not e.actorMain then
            local key=A.Compat.NameKey(e.actor)
            if key and authors[key]==nil then
                guild=guild or A.GuildMembers()
                authors[key]=A.Model.AuthorMain(d,e.actor,guild) or false
            end
        end
        return historyEventText(row,authors,d,items)
    end
    U.historyFormat=formatRow
    local blocks={};local query=U.historySearch:GetText():lower();local events=0;local groups=0
    for _,folder in ipairs(folders) do
        local title=historyFolderTitle(folder)
        local groupMatch=query=='' or title:lower():find(query,1,true)
        local matches={};local groupOrder=folder.outside and 0 or folder.order
        local count=0
        local groupTime=folder.time
        local expanded=U.historyExpanded[folder.id]
        if query~='' then expanded=not (U.historySearchCollapsed or {})[folder.id] end
        for _,row in ipairs(folder.rows) do
            local text,link,search
            if folder.outside and row.kind~='decay' then groupTime=math.max(groupTime,row.event.time) end
            if not groupMatch then text,link,search=formatRow(row) end
            if groupMatch or text:lower():find(query,1,true) or (search and search:lower():find(query,1,true)) then
                if row.kind=='decay' then
                    blocks[#blocks+1]={order=row.order,time=row.event.time,rows={{source=row,text=text,decay=true}}};events=events+1
                else
                    count=count+1
                    if expanded then matches[#matches+1]={source=row,text=text,item=link} end
                    if folder.outside then groupOrder=math.max(groupOrder,row.order) end
                end
            end
        end
        if (count>0 or (not folder.outside and (not folder.finish or folder.hasPointChanges))) and (groupMatch or count>0) then
            groups=groups+1;events=events+count
            local rows={{text=title..'  /  '..count..' events',folderID=folder.id,expanded=expanded}}
            if expanded then for _,row in ipairs(matches) do rows[#rows+1]=row end end
            blocks[#blocks+1]={order=groupOrder,time=groupTime,rows=rows}
        end
    end
    local months,byMonth={},{}
    local current=date('%Y-%m',A.Compat.Now())
    for _,block in ipairs(blocks) do
        local key=date('%Y-%m',block.time)
        local month=byMonth[key]
        if not month then
            local id='month:'..key
            local expanded=U.historyExpanded[id]
            if query~='' then expanded=not (U.historySearchCollapsed or {})[id]
            elseif expanded==nil then expanded=key==current end
            month={key=key,blocks={},header={text=date('%B %Y',block.time),folderID=id,expanded=expanded,month=true}}
            months[#months+1]=month;byMonth[key]=month
        end
        if month.header.expanded then month.blocks[#month.blocks+1]=block end
    end
    table.sort(months,function(a,b)return a.key>b.key end)
    local list={}
    for _,month in ipairs(months) do
        list[#list+1]=month.header
        table.sort(month.blocks,function(a,b)return a.order>b.order end)
        for _,block in ipairs(month.blocks) do
            for _,row in ipairs(block.rows) do list[#list+1]=row end
        end
    end
    U.historyTotal=#list;U.historyEventTotal=events;U.historyGroupTotal=groups
    U.historyCount:SetText(groups..' groups / '..events..' events / newest first'..(#list==0 and (query~='' and ' / No matches' or ' / No records yet') or ''))
    U.historyList=list
    U.PaintHistory()
end
function U.PaintHistory()
    local list=U.historyList
    if not list then return end
    U.historyOffset=math.max(0,math.min(U.historyOffset or 0,math.max(0,#list-HISTORY_ROWS)))
    for i,row in ipairs(U.historyRows) do
        local index=U.historyOffset+i;local entry=list[index];local band=U.historyBands[i]
        if entry and entry.source and not entry.text then entry.text,entry.item=U.historyFormat(entry.source) end
        local item=entry and entry.item
        if band.item~=item and GameTooltip:IsOwned(band) then
            if item then A.ItemPrice.Hyperlink(GameTooltip,item) else GameTooltip:Hide() end
        end
        band.item=item;row:SetText(entry and entry.text or '');band.folderID=entry and entry.folderID
        band:SetShown(entry~=nil);band.open:SetShown(band.folderID~=nil)
        band.open:SetText(entry and entry.expanded and '−' or '+')
        band.decay=entry and entry.decay or false
        local topLevel=band.folderID or band.decay
        row:ClearAllPoints();row:SetPoint('TOPLEFT',entry and entry.month and 12 or topLevel and 26 or 44,-5)
        row:SetWidth(PAGE_WIDTH-(entry and entry.month and 156 or topLevel and 170 or 188))
        typography(row,12,'helper')
        if band.decay then row:SetFont(FONT_TITLE,12,'OUTLINE') end
        row:SetTextColor(unpack(band.decay and {1,.22,.22,1} or (band.folderID and C.gold or C.text)))
        band.bg:SetVertexColor(unpack(band.folderID and {.23,.145,.085,1} or (index%2==0 and {.16,.098,.06,1} or {.115,.07,.042,1})))
        band.bg:SetAlpha(band.folderID and .72 or .52)
    end
    U.updatingHistorySlider=true
    U.historySlider:SetMinMaxValues(0,math.max(0,#list-HISTORY_ROWS));U.historySlider:SetValue(U.historyOffset)
    U.historySlider:EnableMouse(#list>HISTORY_ROWS);U.historySlider:SetAlpha(#list>HISTORY_ROWS and 1 or .35)
    U.updatingHistorySlider=false
end

function U.JournalChanged(op)
    if not U.frame or not U.frame:IsVisible() then return end
    if op.decaySkip or op.events or op.profile then U.RefreshDecayReminder() end
    if U.view=='History' then U.RefreshHistory()
    elseif U.view=='Loot' and (op.loot or op.drops) then U.RefreshLoot()
    elseif U.view=='Guild' and (op.events or op.profile) then U.RefreshGuild()
    elseif U.view=='Raid' then
        if U.lootTabShown then U.RefreshLootTab()
        elseif U.dropShown then U.RefreshDrop()
        elseif not U.buffShown then U.RefreshTable() end
        if op.events then U.RefreshRaid();U.RefreshAttendance();U.RefreshBossPicker() end
    end
end
function U.Refresh()
    if not U.frame or not U.frame:IsVisible() or not A.db then return end
    local d=A.Data(); local raid=currentRaid()
    U.RefreshDecayReminder()
    U.RefreshBossPicker()
    U.RefreshAttendance()
    if U.instancePicker and U.instancePicker:IsShown() and (U.view~='Raid' or U.instancePicker.database~=d or U.lootTabShown) then U.instancePicker:Hide() end
    if U.dialog and U.dialog.raidControlID and (U.dialog.raidDatabase~=d or U.dialog.raidControlID~=d.activeRaid or not A.Access.CanControlRaid(d)) then U.dialog:Hide() end
    if U.breakPicker and U.breakPicker:IsShown() and (not A.Access.CanControlRaid(d) or U.view~='Raid' or U.breakPicker.database~=d or U.breakPicker.raidID~=d.activeRaid or not d.activeRaid) then U.breakPicker:Hide() end
    for name,p in pairs(U.pages) do p:SetShown(name==U.view and not (name=='Raid' and U.lootTabShown)) end
    for name,b in pairs(U.nav) do b.active=name==U.view; S.SetButtonState(b,b.active,false) end
    local hasTable=U.view=='Raid'
    U.shared:SetShown(hasTable)
    if hasTable then U.LayoutTable() end
    U.title:SetText(viewNames[U.view] or U.view)
    U.subtitle:SetText(U.view=='Raid' and (raid and (raid.name..(d.activeRaid and '  /  raid active' or '  /  completed')) or 'Join a raid: members and officer-confirmed player accounts load automatically.') or ({Guild='Guild players and their shared balances.',Loot='Drops, recipients and GP / newest first.',Consumables='Approved raid consumables by class and specialization.',History='EP / GP history grouped by raid / local time.',Export='Back up the whole guild and its complete history.',Import='Restore guild state and complete history from a backup.',Settings='Display settings, commands and client diagnostics.',Tools='Standby EP, readiness, trade timers, season stats, audit and invites.'})[U.view] or '')
    U.headerSubtitle:SetText(viewNames[U.view] or U.view)
    local _,_,localRaid,remote=A.Drops.View(d)
    local activeRaid=localRaid or remote
    U.activeRaidName:SetText(activeRaid and activeRaid.name or 'None')
    U.measureButton.caption:SetText(A.HistorySync.Enabled() and 'Measure sync: on' or 'Measure sync: off')
    U.syncDebug.caption:SetText(A.SyncDebug.Enabled() and 'Sync debug: on' or 'Sync debug: off')
    if hasTable and U.tablePanel:IsShown() then U.RefreshTable() end
    if U.view=='Raid' then
        if U.lootTabShown then U.RefreshLootTab()
        else
            U.RefreshRaid()
            if U.buffShown then U.RefreshBuffs() end
            if U.dropShown then U.RefreshDrop() end
        end
    end
    if U.view=='Guild' then U.RefreshGuild() end
    if U.view=='Loot' then U.RefreshLoot() end
    if U.view=='History' then U.RefreshHistory() end
    if U.view=='Settings' then U.RefreshPointSettings() end
    local page=U.pages[U.view];if page and page.refresh then page.refresh() end
end
