local _,A=...
local S={}; A.Skin=S
-- Atlas coordinates are source pixels on a padded 1024 x 512 TGA.
-- Compact layout: the window is about half the old 1664 x 1000 full-screen shell.
S.theme={borderSize=6,cornerSize=16,sectionGap=6,sidebarIconSize=22,sidebarFontSize=12}
S.layout={width=864,height=540,sidebarWidth=110,contentX=116,contentY=40,contentWidth=516,utilityX=638,utilityWidth=218,contentHeight=462,commandBar={inset=8,bottom=8,height=24},
    navigation={{id='Raid',title='Raid management',caption='Raid'},{id='Guild',title='Guild overview',caption='Guild'},{id='Loot',title='Award history',caption='Loot'},{id='History',title='History'},{id='Consumables',title='Consumables',caption='Consumes'},{id='Export',title='Export'},{id='Import',title='Import'},{id='Settings',title='Settings'}},
    sections={{id='control',height=90},{id='bosses',height=290},{id='attendance',height=70}}}
local atlas='Interface\\AddOns\\RedoubtRaidTool\\Media\\UIAtlas.tga'
local regions={
    center={4,4,418,435},
    tab={426,4,631,65},activeTab={426,78,631,138},
    red={426,152,648,220}}
local function texture(parent,region,layer)
    local t=parent:CreateTexture(nil,layer or 'BACKGROUND'); t:SetTexture(atlas)
    local r=regions[region]; t:SetTexCoord(r[1]/1024,r[3]/1024,r[2]/512,r[4]/512)
    t:SetVertexColor(.72,.72,.72,1); return t
end
local function rect(t,parent,a,x,y,b,xx,yy)
    t:SetPoint(a,parent,a,x,y); t:SetPoint(b,parent,b,xx,yy)
end
local function headerTexture(parent,r,layer,flipY,flipX)
    local t=parent:CreateTexture(nil,layer or 'BACKGROUND')
    t:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\HeaderReference.tga')
    t:SetTexCoord((flipX and r[3] or r[1])/2048,(flipX and r[1] or r[3])/2048,(flipY and r[4] or r[2])/256,(flipY and r[2] or r[4])/256)
    return t
end
-- The approved header provides every frame edge. Bottom edges mirror the top;
-- independent slices keep their thickness and corners when a frame is resized.
function S.CreateHeaderBorder(parent,edge,cornerWidth,cornerHeight)
    local parts={};local e,cw,ch=edge or 12,cornerWidth or 32,cornerHeight or 20
    local top={620,28,890,44};local side={9,48,40,104};local corner={9,28,43,49}
    parts.top=headerTexture(parent,top,'BORDER');rect(parts.top,parent,'TOPLEFT',cw,0,'TOPRIGHT',-cw,0);parts.top:SetHeight(e)
    parts.bottom=headerTexture(parent,top,'BORDER',true);rect(parts.bottom,parent,'BOTTOMLEFT',cw,0,'BOTTOMRIGHT',-cw,0);parts.bottom:SetHeight(e)
    parts.left=headerTexture(parent,side,'BORDER');rect(parts.left,parent,'TOPLEFT',0,-ch,'BOTTOMLEFT',0,ch);parts.left:SetWidth(e)
    parts.right=headerTexture(parent,side,'BORDER',false,true);rect(parts.right,parent,'TOPRIGHT',0,-ch,'BOTTOMRIGHT',0,ch);parts.right:SetWidth(e)
    local corners={{'TOPLEFT',false,false},{'TOPRIGHT',false,true},{'BOTTOMLEFT',true,false},{'BOTTOMRIGHT',true,true}}
    for i,v in ipairs(corners) do
        local t=headerTexture(parent,corner,'BORDER',v[2],v[3]);t:SetSize(cw,ch);t:SetPoint(v[1],parent,v[1],0,0);parts[i]=t
    end
    return parts
end
function S.CreateHeader(parent)
    local parts=S.CreateHeaderBorder(parent,5,14,10)
    parts.center=headerTexture(parent,{620,44,890,106});rect(parts.center,parent,'TOPLEFT',5,-4,'BOTTOMRIGHT',-5,4)
    parent.headerSkin=parts;return parts
end
function S.CreateHeaderClose(parent,onClick)
    local b=CreateFrame('Button',nil,parent);b:SetSize(20,20);b:SetPoint('TOPRIGHT',-7,-7)
    b.headerSkin=S.CreateHeaderBorder(b,3,6,6)
    b.headerSkin.center=headerTexture(b,{620,44,890,106});rect(b.headerSkin.center,b,'TOPLEFT',3,-3,'BOTTOMRIGHT',-3,3)
    b.caption=b:CreateFontString(nil,'OVERLAY');b.caption:SetFont('Fonts\\FRIZQT__.TTF',14,'OUTLINE')
    b.caption:SetSize(18,18);b.caption:SetJustifyH('CENTER');b.caption:SetPoint('CENTER',0,0);b.caption:SetText('×');b.caption:SetTextColor(.81,.78,.73,1)
    b:SetScript('OnClick',onClick)
    b:SetScript('OnEnter',function(self) self.caption:SetTextColor(1,.85,.62,1) end)
    b:SetScript('OnLeave',function(self) self.caption:SetTextColor(.81,.78,.73,1) end)
    return b
end
function S.CreateHeaderDivider(parent,x,y)
    local t=headerTexture(parent,{908,61,916,93},'ARTWORK');t:SetSize(2,18);t:SetPoint('TOPLEFT',x,-y);return t
end
local function solid(parent,x,y,w,h,color)
    local t=parent:CreateTexture(nil,'BORDER'); t:SetTexture('Interface\\Buttons\\WHITE8X8')
    t:SetPoint('TOPLEFT',x,-y); t:SetSize(w,h); t:SetVertexColor(unpack(color)); return t
end
local function panelTexture(parent,r,layer)
    local t=parent:CreateTexture(nil,layer or 'BORDER')
    t:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\PanelReference.tga')
    t:SetTexCoord(r[1]/512,r[3]/512,r[2]/1024,r[4]/1024); return t
end
function S.CreateContentPanel(parent)
    local parts=S.CreateHeaderBorder(parent,5,12,9)
    local bg=texture(parent,'center','BACKGROUND')
    bg:SetVertexColor(.24,.235,.23,1);rect(bg,parent,'TOPLEFT',4,-4,'BOTTOMRIGHT',-4,4)
    parts.center=bg;parent.contentSkin=parts;return parts
end
function S.CreateInset(parent)
    local line={.24,.23,.19,1}
    -- Keep all four edges inside the frame and above its fill/selection art.
    -- One UI pixel: the compact window is shown at scale 1 by default.
    local edges={{'TOPLEFT','TOPRIGHT',true},{'BOTTOMLEFT','BOTTOMRIGHT',true},{'TOPLEFT','BOTTOMLEFT',false},{'TOPRIGHT','BOTTOMRIGHT',false}}
    local parts={}
    for i,edge in ipairs(edges) do
        local t=parent:CreateTexture(nil,'OVERLAY');t:SetTexture('Interface\\Buttons\\WHITE8X8');t:SetVertexColor(unpack(line))
        rect(t,parent,edge[1],0,0,edge[2],0,0)
        if edge[3] then t:SetHeight(1) else t:SetWidth(1) end
        parts[i]=t
    end
    return parts
end
function S.CreateRosterPanel(parent)
    return S.CreateContentPanel(parent)
end
function S.CreateRosterHeading(b)
    local bg=headerTexture(b,{620,44,890,106}); bg:SetAllPoints()
    solid(b,0,0,b:GetWidth(),1,{.52,.51,.48,1})
    solid(b,b:GetWidth()-1,0,1,b:GetHeight(),{.04,.04,.04,1})
    solid(b,0,b:GetHeight()-1,b:GetWidth(),1,{.15,.15,.16,1})
end
function S.CreateRosterRow(b,columns)
    for _,col in ipairs(columns) do
        local t=solid(b,col[2]+col[3]-1,0,1,1,{.11,.115,.12,1})
        t:SetPoint('BOTTOMLEFT',b,'BOTTOMLEFT',col[2]+col[3]-1,0)
    end
    local line=solid(b,0,0,b:GetWidth(),1,{.1,.105,.11,1})
    line:ClearAllPoints(); line:SetPoint('BOTTOMLEFT',0,0)
end
function S.CreateNineSlicePanel(parent)
    local e=S.theme.borderSize
    local f=S.CreateHeaderBorder(parent,e,S.theme.cornerSize,10)
    f.center=texture(parent,'center');f.center:SetVertexColor(.32,.31,.30,1)
    rect(f.center,parent,'TOPLEFT',e,-e,'BOTTOMRIGHT',-e,e)
    parent.skin=f;return f
end
-- Three-slice strip keeps end decorations at a fixed width when its host resizes.
function S.CreateStrip(parent,region,cap)
    local r=regions[region]; cap=cap or 12; local sourceCap=24
    local pieces={}
    for i=1,3 do
        local t=texture(parent,region,'BORDER'); pieces[i]=t
        local x1=i==1 and r[1] or (i==2 and r[1]+sourceCap or r[3]-sourceCap)
        local x2=i==1 and r[1]+sourceCap or (i==2 and r[3]-sourceCap or r[3])
        t:SetTexCoord(x1/1024,x2/1024,r[2]/512,r[4]/512)
        if i==1 then rect(t,parent,'TOPLEFT',0,0,'BOTTOMLEFT',0,0); t:SetWidth(cap)
        elseif i==3 then rect(t,parent,'TOPRIGHT',0,0,'BOTTOMRIGHT',0,0); t:SetWidth(cap)
        else rect(t,parent,'TOPLEFT',cap,0,'BOTTOMRIGHT',-cap,0) end
    end
    return pieces
end
function S.SetButtonState(b,active,hover)
    b.active=active
    if b.quietSkin then
        b.bg:SetVertexColor(unpack(active and {.16,.12,.055,1} or (hover and {.11,.11,.12,1} or {.065,.066,.07,1})))
        b.quietSkin:SetShown(active); return
    end
    if b.skinNormal then for _,t in ipairs(b.skinNormal) do t:SetShown(not active) end end
    if b.skinActive then for _,t in ipairs(b.skinActive) do t:SetShown(active) end end
    for _,group in ipairs({b.skinNormal or {},b.skinActive or {}}) do for _,t in ipairs(group) do local v=hover and 1 or .78; local c=t.skinColor; if c then t:SetVertexColor(c[1]*v,c[2]*v,c[3]*v,1) else t:SetVertexColor(v,v,v,1) end end end
    if b.sidebarIcon then
        b.sidebarIcon:SetVertexColor(active and 1 or .86,active and 1 or .86,active and 1 or .86,1)
        b.caption:SetTextColor(active and .96 or .82,active and .89 or .81,active and .70 or .77,1)
    end
end
function S.CreateTab(b)
    b.insetSkin=S.CreateInset(b)
    b.quietSkin=solid(b,1,b:GetHeight()-2,b:GetWidth()-2,2,{.78,.55,.14,1})
    S.SetButtonState(b,false,false)
    b:SetScript('OnEnter',function(self) S.SetButtonState(self,self.active,true) end)
    b:SetScript('OnLeave',function(self) S.SetButtonState(self,self.active,false) end)
    return b
end
local sidebarFile='Interface\\AddOns\\RedoubtRaidTool\\Media\\SidebarShell.tga'
local sidebarIcons={Raid=true,Guild=true,Loot=true,History=true,Consumables=true,Export=true,Import=true,Settings=true}
local function sidebarTexture(parent,r,layer)
    local t=parent:CreateTexture(nil,layer or 'BACKGROUND'); t:SetTexture(sidebarFile)
    t:SetTexCoord(r[1]/64,r[3]/64,r[2]/512,r[4]/512); return t
end
local function sizeSidebarRow(parts,w,h)
    parts[1]:SetSize(w,h)
    parts[2]:SetSize(w,1); parts[3]:SetSize(w,1)
    parts[4]:SetSize(1,h); parts[5]:SetSize(1,h)
end
local function sidebarRow(b,active)
    -- A single uninterrupted fill covers the entire button; no opaque end caps.
    local parts={}; local color=active and {.72,.51,.20,1} or {.28,.29,.30,1}
    parts[1]=texture(b,active and 'activeTab' or 'tab','BACKGROUND');parts[1]:SetPoint('TOPLEFT',0,0)
    parts[1]:SetTexCoord(450/1024,607/1024,(active and 90 or 16)/512,(active and 126 or 53)/512)
    parts[2]=solid(b,0,0,1,1,color)
    parts[3]=solid(b,0,0,1,1,color);parts[3]:ClearAllPoints();parts[3]:SetPoint('BOTTOMLEFT',0,0)
    parts[4]=solid(b,0,0,1,1,color)
    parts[5]=solid(b,0,0,1,1,color);parts[5]:ClearAllPoints();parts[5]:SetPoint('TOPRIGHT',0,0)
    for i=2,5 do parts[i].skinColor=color end
    sizeSidebarRow(parts,b:GetWidth(),b:GetHeight());return parts
end
function S.CreateSidebarItem(b,id)
    -- Replace the generic tab skin with a flush row from the reference sidebar.
    for _,group in ipairs({b.skinNormal or {},b.skinActive or {}}) do for _,t in ipairs(group) do t:Hide() end end
    if b.quietSkin then b.quietSkin:Hide(); b.quietSkin=nil end
    for _,t in ipairs(b.insetSkin or {}) do t:Hide() end; b.insetSkin=nil
    b.bg:SetAlpha(0); b.skinNormal=sidebarRow(b,false); b.skinActive=sidebarRow(b,true)
    local r=sidebarIcons[id]
    if not r and S.sidebarIconPaths and S.sidebarIconPaths[id] then
        -- Pages added later use a game icon instead of the custom sidebar art.
        b.sidebarIcon=b:CreateTexture(nil,'ARTWORK');b.sidebarIcon:SetTexture(S.sidebarIconPaths[id]);b.sidebarIcon:SetTexCoord(.08,.92,.08,.92)
        b.sidebarIcon:SetSize(S.theme.sidebarIconSize-4,S.theme.sidebarIconSize-4);b.sidebarIcon:SetPoint('LEFT',7,0)
    elseif r then
        b.sidebarIcon=b:CreateTexture(nil,'ARTWORK');b.sidebarIcon:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\Sidebar'..id..'.tga')
        local iconSize=id=='Guild' and 28 or S.theme.sidebarIconSize
        b.sidebarIcon:SetSize(iconSize,iconSize);b.sidebarIcon:SetPoint('LEFT',5+(S.theme.sidebarIconSize-iconSize)/2,0)
    end
    b.caption:ClearAllPoints(); b.caption:SetPoint('LEFT',31,0); b.caption:SetWidth(b:GetWidth()-33); b.caption:SetJustifyH('LEFT')
    S.SetButtonState(b,false,false)
    b:SetScript('OnEnter',function(self) S.SetButtonState(self,self.active,true) end)
    b:SetScript('OnLeave',function(self) S.SetButtonState(self,self.active,false) end)
    b:SetScript('OnSizeChanged',function(self,w,h)
        for _,group in ipairs({self.skinNormal,self.skinActive}) do
            sizeSidebarRow(group,w,h)
        end
        self.caption:SetWidth(math.max(1,w-33))
    end)
    return b
end
function S.CreateActionButton(b,color)
    b.bg:SetAlpha(0)
    b.skinNormal=S.CreateStrip(b,color or 'red',10)
    S.SetButtonState(b,false,false)
    return b
end

S.sectionIcons={control='RaidControlIcon',bosses='BossProgressIcon',attendance='AttendanceSnapshotIcon'}
function S.CreateSection(parent,title,x,y,w,h,label,icon)
    local p=CreateFrame('Frame',nil,parent); p:SetSize(w,h); p:SetPoint('TOPLEFT',x,-y); S.CreateContentPanel(p)
    local head=CreateFrame('Frame',nil,p); head:SetPoint('TOPLEFT',4,-4); head:SetPoint('TOPRIGHT',-4,-4); head:SetHeight(22)
    local bg=headerTexture(head,{620,44,890,106});bg:SetAllPoints()
    local line=solid(head,0,21,w-8,1,{.3,.25,.16,1})
    if icon then
        p.headerIcon=head:CreateTexture(nil,'ARTWORK')
        p.headerIcon:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\'..(S.sectionIcons[icon] or S.sectionIcons.control)..'.tga')
        p.headerIcon:SetSize(20,20);p.headerIcon:SetPoint('LEFT',4,0)
    end
    if title and label then p.title=label(head,title,icon and 28 or 8,2,w-(icon and 36 or 16),12,nil,'section') end
    p.header=head; return p
end
function S.CreateBossCheck(parent)
    local t=panelTexture(parent,{26,450,46,470},'ARTWORK');t:SetSize(12,12);t:SetPoint('LEFT',3,0)
    local check=panelTexture(parent,{26,338,47,360},'OVERLAY');check:SetSize(12,12);check:SetPoint('LEFT',3,0)
    return t,check
end
function S.CreateSidebar(parent,items,button,onSelect)
    local center=sidebarTexture(parent,{24,0,48,46});rect(center,parent,'TOPLEFT',6,-3,'BOTTOMRIGHT',-6,3)
    local left=headerTexture(parent,{9,48,40,104},'BORDER');rect(left,parent,'TOPLEFT',0,0,'BOTTOMLEFT',0,0);left:SetWidth(6)
    local right=headerTexture(parent,{9,48,40,104},'BORDER',false,true);rect(right,parent,'TOPRIGHT',0,0,'BOTTOMRIGHT',0,0);right:SetWidth(6)
    local available=parent:GetHeight()-86
    local count=#items; local h=28
    local scroll=CreateFrame('ScrollFrame',nil,parent); scroll:SetPoint('TOPLEFT',6,-6); scroll:SetPoint('BOTTOMRIGHT',-6,80)
    local body=CreateFrame('Frame',nil,scroll); body:SetSize(parent:GetWidth()-12,math.max(available,count*h))
    scroll:SetScrollChild(body); local out={}
    for i,item in ipairs(items) do local id=item.id; out[id]=S.CreateSidebarItem(button(body,item.caption or item.title,0,(i-1)*h,body:GetWidth(),h,function() onSelect(id) end,false,S.theme.sidebarFontSize),id) end
    scroll:EnableMouseWheel(true); scroll:SetScript('OnMouseWheel',function(self,delta) self:SetVerticalScroll(math.max(0,math.min(math.max(0,body:GetHeight()-available),self:GetVerticalScroll()-delta*28))) end)
    return out
end
function S.StackSections(parent,spec,builders)
    local out={}; local y=0
    for _,section in ipairs(spec) do
        local build=section.build or builders[section.id]
        if build then
            out[section.id]=build(parent,y,section.height)
            if section.enabled==false then out[section.id]:Hide() else y=y+section.height+S.theme.sectionGap end
        end
    end
    -- Keep controllers available for hidden built-in sections without consuming layout space.
    for id,build in pairs(builders) do if not out[id] then out[id]=build(parent,0,320); out[id]:Hide() end end
    parent:SetHeight(math.max(0,y-S.theme.sectionGap)); return out
end
