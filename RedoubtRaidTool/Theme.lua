local _,A=...
local S={}; A.Skin=S
-- Atlas coordinates are source pixels on a padded 1024 x 512 TGA.
S.theme={borderSize=12,cornerSize=32,cornerHeight=20,sectionGap=10,sidebarIconSize=56,sidebarFontSize=22}
S.layout={width=1664,height=1000,sidebarWidth=244,contentX=264,contentY=132,contentWidth=944,utilityX=1226,utilityWidth=416,contentHeight=850,
    navigation={{id='Raid',title='Raid management',caption='Raid'},{id='Guild',title='Guild overview',caption='Guild'},{id='Loot',title='Award history',caption='Loot'},{id='History',title='History'},{id='Consumables',title='Consumables',caption='Consumes'},{id='Export',title='Export'},{id='Import',title='Import'},{id='Settings',title='Settings'}},
    sections={{id='control',height=288},{id='bosses',height=400},{id='attendance',height=130}}}
local atlas='Interface\\AddOns\\RedoubtRaidTool\\Media\\UIAtlas.tga'
local function rect(t,parent,a,x,y,b,xx,yy)
    t:SetPoint(a,parent,a,x,y); t:SetPoint(b,parent,b,xx,yy)
end
-- Paint the center only. Frame edges, icons and interactive controls stay independent.
-- Reuse each file across panels; apply brightness and cropping only at creation time.
local surfacePath='Interface\\AddOns\\RedoubtRaidTool\\Media\\Surfaces\\'
local light={Shell=.88,Standings=.84,Control=1,Progress=1,Guild=.76,Loot=.86,History=.75,Consumes=.61,Study=.91,Walnut=1}
function S.SetSurface(t,name,top,bottom)
    local v=light[name]
    t:SetTexture(surfacePath..name..'.tga')
    t:SetTexCoord(0,1,top or 0,bottom or 1)
    t:SetVertexColor(v,v,v,1)
    return t
end
local function surface(parent,name,top,bottom)
    return S.SetSurface(parent:CreateTexture(nil,'BACKGROUND'),name,top,bottom)
end
local function headerTexture(parent,r,layer,flipY,flipX)
    local t=parent:CreateTexture(nil,layer or 'BACKGROUND')
    t:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\HeaderReference.tga')
    t:SetTexCoord((flipX and r[3] or r[1])/2048,(flipX and r[1] or r[3])/2048,(flipY and r[4] or r[2])/256,(flipY and r[2] or r[4])/256)
    t:SetVertexColor(.96,.86,.70,1)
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
    local parts=S.CreateHeaderBorder(parent)
    parts.center=surface(parent,'Walnut',.39,.46);rect(parts.center,parent,'TOPLEFT',12,-10,'BOTTOMRIGHT',-12,10)
    parent.headerSkin=parts;return parts
end
function S.CreateHeaderClose(parent,onClick)
    local b=CreateFrame('Button',nil,parent);b:SetSize(32,32);b:SetPoint('TOPRIGHT',-14,-14)
    b.caption=b:CreateFontString(nil,'OVERLAY');b.caption:SetFont('Fonts\\FRIZQT__.TTF',20,'OUTLINE')
    b.caption:SetSize(26,26);b.caption:SetJustifyH('CENTER');b.caption:SetPoint('CENTER',0,0);b.caption:SetText('×')
    S.CreateControl(b,'close')
    b:SetScript('OnClick',onClick)
    return b
end
function S.CreateHeaderDivider(parent,x,y)
    local t=headerTexture(parent,{908,61,916,93},'ARTWORK');t:SetSize(3,32);t:SetPoint('TOPLEFT',x,-y);return t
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
function S.CreateContentPanel(parent,art)
    local parts=S.CreateHeaderBorder(parent,6,16,12)
    local bg=parent:CreateTexture(nil,'BACKGROUND')
    if art then S.SetSurface(bg,art) else
        bg:SetTexture(atlas);bg:SetTexCoord(4/1024,418/1024,4/512,435/512)
        bg:SetVertexColor(.40,.27,.165,1)
    end
    rect(bg,parent,'TOPLEFT',5,-5,'BOTTOMRIGHT',-5,5)
    parts.center=bg;parent.contentSkin=parts;return parts
end
local insetEdges={{'TOPLEFT','TOPRIGHT',true},{'BOTTOMLEFT','BOTTOMRIGHT',true},{'TOPLEFT','BOTTOMLEFT',false},{'TOPRIGHT','BOTTOMRIGHT',false}}
function S.CreateInset(parent,thickness)
    thickness=thickness or 2
    -- Keep all four edges inside the frame and above its fill/selection art.
    local parts={}
    for i,edge in ipairs(insetEdges) do
        local t=parent:CreateTexture(nil,'OVERLAY');t:SetTexture('Interface\\Buttons\\WHITE8X8');t:SetVertexColor(.42,.285,.17,1)
        rect(t,parent,edge[1],0,0,edge[2],0,0)
        if edge[3] then t:SetHeight(thickness) else t:SetWidth(thickness) end
        parts[i]=t
    end
    return parts
end
-- Leave mouse handlers free for tooltips, dropdowns and clicks. WoW switches
-- HIGHLIGHT and pushed textures even when the pointer leaves during a press.
local white='Interface\\Buttons\\WHITE8X8'
local actionAtlas='Interface\\AddOns\\RedoubtRaidTool\\Media\\ActionAtlas.tga'
function S.CreateHighlight(b,target)
    local glow=b:CreateTexture(nil,'HIGHLIGHT')
    glow:SetTexture(white);glow:SetAllPoints(target or b)
    glow:SetVertexColor(1,.67,.26,.115)
    return glow
end
-- Tint the icon itself so no rectangular highlight covers transparent corners.
function S.CreateIconGlow(b,icon,path)
    local glow=b:CreateTexture(nil,'HIGHLIGHT');glow:SetAllPoints(icon)
    if path then glow:SetTexture(path) end
    glow:SetBlendMode('ADD');glow:SetVertexColor(1,.75,.38,1);glow:SetAlpha(.27)
    return glow
end
function S.CreateGrip(b,left)
    local t=b:CreateTexture(nil,'ARTWORK');t:SetAllPoints()
    t:SetTexture('Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up')
    if left then t:SetTexCoord(1,0,0,1) end
    t:SetDesaturated(true);t:SetVertexColor(1,.74,.38,1)
    return t
end
function S.CreateActionIcon(b,r)
    local w,h=r[3]-r[1],r[4]-r[2]
    local scale=30/math.max(w,h)
    b.icon=b:CreateTexture(nil,'ARTWORK');b.icon:SetTexture(actionAtlas)
    b.icon:SetTexCoord(r[1]/2048,r[3]/2048,r[2]/1024,r[4]/1024)
    b.icon:SetDesaturated(true);b.icon:SetVertexColor(1,.81,.47,1)
    b.icon:SetSize(w*scale,h*scale);b.icon:SetPoint('CENTER',b,'LEFT',29,0)
    solid(b,54,7,1,b:GetHeight()-14,{.08,.035,.01,.9})
    solid(b,55,7,1,b:GetHeight()-14,{.90,.64,.31,.52})
end
local selectedEdge={1,.75,.30}
local controls={
    normal={art='Standings',face={.92,.88,.79},light={.62,.407,.205},shade={.34,.19,.085}},
    primary={art='History',face={1,.93,.74},light={.86,.58,.25},shade={.48,.27,.11}},
    selected={art='History',face={1,1,.84},light={.93,.64,.27},shade={.67,.39,.14}},
    close={art='History',face={.90,.57,.45},light={.74,.44,.21},shade={.39,.18,.08}},
    StartRaid={art='History',face={.58,.96,.58},light={.82,.67,.34},shade={.39,.28,.105}},
    BreakTime={art='History',face={1,.94,.74},light={.92,.64,.29},shade={.52,.29,.12}},
    RaidMonitor={art='Standings',face={.94,.97,.99},light={.79,.57,.32},shade={.42,.25,.12}},
    EndRaid={art='History',face={1,.46,.39},light={.88,.5,.25},shade={.48,.185,.09}},
}
local function paintControl(b,active)
    local skin=b.controlSkin
    local palette=active and controls.selected or skin.idle
    S.SetSurface(b.bg,palette.art,.37,.63)
    b.bg:SetVertexColor(unpack(palette.face))
    for i,edge in ipairs(skin.rim) do
        local tint=(i==1 or i==3) and palette.light or palette.shade
        if active and i==2 then tint=selectedEdge end
        edge:SetVertexColor(unpack(tint))
    end
end
function S.CreateControl(b,style)
    local idle=controls[style] or controls.normal
    local w,h=b:GetWidth(),b:GetHeight()
    b.bg=b:CreateTexture(nil,'BACKGROUND');b.bg:SetAllPoints()
    b.controlSkin={idle=idle,rim=S.CreateInset(b,h<26 and 1 or 2)}
    b.active=false;paintControl(b,false)
    if b.caption then b.caption:SetTextColor(1,.89,.70,1) end
    if h>=26 then
        solid(b,2,2,w-4,1,{1,.74,.37,.23})
        solid(b,2,h-4,w-4,2,{.055,.019,.004,.64})
    end
    S.CreateHighlight(b)
    local pressed=b:CreateTexture(nil,'ARTWORK')
    pressed:SetTexture(white);pressed:SetAllPoints()
    pressed:SetVertexColor(.065,.022,.005,.48)
    b:SetPushedTexture(pressed)
    return b
end
-- The confirmation button is reused across unrelated actions.
function S.SetConfirmStyle(b,destructive)
    b.controlSkin.idle=destructive and controls.EndRaid or controls.primary
    paintControl(b,false)
end

-- A single gold inlay from the action atlas moves with the native slider.
-- The thumb's size, drag area, value and step are owned by the caller.
local function gild(t)
    t:SetTexture(actionAtlas);t:SetTexCoord(303/2048,407/2048,235/1024,497/1024)
    t:SetDesaturated(true);t:SetVertexColor(.95,.68,.33,1)
    return t
end
local function thumbEnter(s) s.sliderSkin.thumb:SetVertexColor(1,.86,.54,1) end
local function thumbLeave(s) s.sliderSkin.thumb:SetVertexColor(.95,.68,.33,1) end
function S.CreateSlider(s,width,height,horizontal)
    local track=surface(s,'Walnut',.15,.85);track:SetAllPoints()
    track:SetVertexColor(.58,.52,.45,1)
    S.CreateInset(s,1)
    local rail=s:CreateTexture(nil,'BORDER')
    rail:SetTexture(white);rail:SetVertexColor(.45,.27,.13,.7)
    if horizontal then
        rect(rail,s,'LEFT',2,0,'RIGHT',-2,0);rail:SetHeight(2)
    else
        rect(rail,s,'TOP',0,-2,'BOTTOM',0,2);rail:SetWidth(2)
    end
    local thumb=gild(s:CreateTexture(nil,'OVERLAY'))
    thumb:SetSize(width,height);s:SetThumbTexture(thumb)
    s.sliderSkin={track=track,thumb=thumb}
    s:SetScript('OnEnter',thumbEnter);s:SetScript('OnLeave',thumbLeave);s:SetScript('OnHide',thumbLeave)
end
function S.CreateScrollArrow(parent,up,fn)
    local b=CreateFrame('Button',nil,parent);b:SetSize(18,18)
    b:SetPoint(up and 'TOPRIGHT' or 'BOTTOMRIGHT',-9,up and -10 or 10)
    S.CreateControl(b)
    for i=0,3 do
        local width=8-2*i
        solid(b,5+i,up and 10-i or 7+i,width,1,{1,.8,.46,1})
    end
    b:SetScript('OnClick',fn)
    return b
end
function S.CreatePageIndicator(f)
    local track=surface(f,'Walnut');track:SetVertexColor(.52,.46,.38)
    local thumb=gild(f:CreateTexture(nil,'OVERLAY'))
    return function(start,height,offset,n,limit)
        local visible=n>limit
        track:SetShown(visible);thumb:SetShown(visible)
        if not visible then return end
        track:ClearAllPoints();track:SetPoint('TOPRIGHT',-5,-start);track:SetSize(6,height)
        thumb:ClearAllPoints();thumb:SetPoint('TOPRIGHT',-5,-start-height*offset/n);thumb:SetSize(6,height*limit/n)
    end
end
-- The same leather strip works for a single sortable cell or a whole table.
-- Reuse an existing fill so that a second background cannot cover the grain.
function S.CreateRosterHeading(b,columns)
    local w,h=b:GetWidth(),b:GetHeight()
    local bg=b.bg or b:CreateTexture(nil,'BACKGROUND')
    S.SetSurface(bg,'Standings')
    bg:SetTexCoord(.10,.90,.38,.62)
    bg:SetAllPoints();b.headingSkin=bg
    solid(b,0,0,w,1,{.62,.40,.19,1})
    solid(b,0,h-1,w,1,{.46,.28,.12,1})
    local divider={.36,.21,.10,1}
    if columns then
        for i=2,#columns do
            local top=columns[i].dividerTop or 1
            solid(b,columns[i][2]-1,top,1,h-top-1,divider)
        end
    end
    solid(b,w-1,1,1,h-2,divider)
end
function S.CreateSortHighlight(b)
    local t=b:CreateTexture(nil,'HIGHLIGHT')
    t:SetTexture('Interface\\Buttons\\WHITE8X8')
    rect(t,b,'TOPLEFT',0,-1,'BOTTOMRIGHT',-1,1)
    t:SetVertexColor(1,.68,.26,.12)
end
-- Rows are recycled while scrolling. Keep the texture and lines on the frame
-- and change only their appearance when a different state occupies that slot.
local rowStyles={
    odd={art='Walnut',tint={.96,.97,1,.76}},
    even={art='Walnut',tint={.53,.61,.72,.80}},
    selected={art='History',tint={.83,.81,.72,.96},accent={1,.74,.29}},
    winner={art='History',tint={.54,.92,.45,.96},accent={.55,.91,.42}},
    related={art='Standings',tint={.85,.89,.86,.76}},
    folder={art='Standings',tint={.81,.90,.94,.82}},
    folderEven={art='Standings',tint={.63,.70,.79,.84}},
    month={art='History',tint={.92,.94,.90,.92}},
}
local seam={.43,.27,.14,.56}
local monthEdge={.76,.50,.23,.84}
function S.SetRowState(b,index,state)
    local skin=b.rowSkin
    state=state or (index%2==1 and 'odd' or 'even')
    local style=state=='folder' and index%2==0 and rowStyles.folderEven or rowStyles[state]
    if skin.style==style then return end
    if skin.art~=style.art then
        b.bg:SetTexture(surfacePath..style.art..'.tga')
        b.bg:SetTexCoord(.065,.935,skin.top,skin.top+.072)
        skin.art=style.art
    end
    if skin.state=='winner' or state=='winner' then b.bg:SetDesaturated(state=='winner') end
    b.bg:SetVertexColor(unpack(style.tint))
    local accent=style.accent
    if skin.mark then
        skin.mark:SetShown(accent~=nil);skin.cap:SetShown(accent~=nil)
        if accent then
            skin.mark:SetVertexColor(unpack(accent))
            skin.cap:SetVertexColor(accent[1],accent[2],accent[3],.72)
        end
    end
    if accent then skin.edge:SetVertexColor(accent[1],accent[2],accent[3],.62)
    else skin.edge:SetVertexColor(unpack(state=='month' and monthEdge or seam)) end
    skin.state,skin.style=state,style
end
function S.CreateRosterRow(b,index,columns,selectable)
    -- Sample a different strip of grain per visible slot instead of stretching
    -- the whole panel into every row. Anchor edges to the scaled row height.
    b.bg=b:CreateTexture(nil,'BACKGROUND');b.bg:SetAllPoints()
    local skin={top=.20+((index-1)%8)*.07}
    b.rowSkin=skin
    if columns then
        for _,col in ipairs(columns) do
            local x=col[2]+col[3]-1
            local t=b:CreateTexture(nil,'BORDER');t:SetTexture(white);t:SetWidth(1)
            rect(t,b,'TOPLEFT',x,0,'BOTTOMLEFT',x,1)
            t:SetVertexColor(.41,.25,.12,.48)
        end
    end
    skin.edge=b:CreateTexture(nil,'BORDER');skin.edge:SetTexture(white)
    rect(skin.edge,b,'BOTTOMLEFT',0,0,'BOTTOMRIGHT',0,0);skin.edge:SetHeight(1)
    if selectable then
        skin.cap=b:CreateTexture(nil,'BORDER');skin.cap:SetTexture(white)
        rect(skin.cap,b,'TOPLEFT',0,0,'TOPRIGHT',0,0);skin.cap:SetHeight(1)
        skin.mark=b:CreateTexture(nil,'ARTWORK');skin.mark:SetTexture(white)
        rect(skin.mark,b,'TOPLEFT',0,0,'BOTTOMLEFT',0,0);skin.mark:SetWidth(4)
    end
    S.SetRowState(b,index)
end
function S.CreateNineSlicePanel(parent,art)
    local e=S.theme.borderSize
    local f=S.CreateHeaderBorder(parent,e,S.theme.cornerSize,S.theme.cornerHeight)
    f.center=surface(parent,art or 'Shell')
    -- Keep the warm grain visible in the narrow margins around the pages.
    if art=='Walnut' then f.center:SetTexCoord(.10,.90,.17,.83) end
    rect(f.center,parent,'TOPLEFT',e,-e,'BOTTOMRIGHT',-e,e)
    parent.skin=f;return f
end

-- Dialog trim is anchored to the panel, including forms whose height changes
-- with the number of fields, wrapped notes or the live roster.
local function trim(parent,point,offset,tint)
    local line=parent:CreateTexture(nil,'ARTWORK')
    line:SetTexture(white);line:SetHeight(1)
    rect(line,parent,point..'LEFT',0,offset,point..'RIGHT',0,offset)
    line:SetVertexColor(unpack(tint))
end
local bronze={.70,.43,.19,1}
local shadow={.09,.035,.01,1}
function S.SetDialogIcon(header,icon)
    header.icon:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\'..icon..'.tga')
end
function S.CreateDialogHeader(panel,inset,height,icon)
    local header=CreateFrame('Frame',nil,panel)
    rect(header,panel,'TOPLEFT',inset,-inset,'TOPRIGHT',-inset,-inset)
    header:SetHeight(height)
    header.bg=surface(header,'Standings',.38,.62);header.bg:SetAllPoints()
    trim(header,'TOP',0,shadow);trim(header,'BOTTOM',0,bronze)
    header.icon=header:CreateTexture(nil,'ARTWORK')
    header.icon:SetSize(40,40);header.icon:SetPoint('LEFT',8,0)
    S.SetDialogIcon(header,icon)
    return header
end
function S.CreateDialogPanel(panel,title,icon,close,footerHeight,label)
    local skin=S.CreateNineSlicePanel(panel,'Walnut')
    panel.dialogSkin=skin;skin.kind='dialog'
    local edge=S.theme.borderSize
    local header=S.CreateDialogHeader(panel,edge,44,icon)
    skin.header=header
    skin.title=label(header,title,54,7,panel:GetWidth()-2*edge-108,22,{1,.82,.50,1},'section')
    skin.title:SetJustifyH('CENTER')
    skin.close=S.CreateHeaderClose(header,close)
    skin.close:ClearAllPoints();skin.close:SetPoint('RIGHT',-8,0)
    if footerHeight then
        -- Put the trim on the panel itself, below the clickable buttons.
        local footer=surface(panel,'Standings',.62,.76)
        footer:SetDrawLayer('BORDER')
        rect(footer,panel,'BOTTOMLEFT',edge,edge,'BOTTOMRIGHT',-edge,edge)
        footer:SetHeight(footerHeight);footer:SetVertexColor(.66,.66,.68,1)
        local line=panel:CreateTexture(nil,'ARTWORK');line:SetTexture(white)
        rect(line,footer,'TOPLEFT',0,0,'TOPRIGHT',0,0)
        line:SetHeight(1);line:SetVertexColor(unpack(bronze))
        skin.footer=footer
    end
    return skin
end
function S.CreateMenu(menu)
    -- Keep the original hit area. The trim sits outside the first and last
    -- rows so that full-width choices don't cover it or move off their anchor.
    local rim=menu:CreateTexture(nil,'BACKGROUND',nil,-1)
    rim:SetTexture(white);rim:SetVertexColor(.57,.36,.15,1)
    rect(rim,menu,'TOPLEFT',-2,2,'BOTTOMRIGHT',2,-2)
    local bg=surface(menu,'Walnut',.18,.82)
    rect(bg,menu,'TOPLEFT',-1,1,'BOTTOMRIGHT',1,-1)
    menu.dialogSkin={kind='menu',center=bg}
end
function S.CreateWarning(f)
    -- Warnings must remain click-through, even over the title and frame.
    local skin=S.CreateContentPanel(f,'History')
    skin.center:SetTexCoord(.07,.93,.35,.65)
    skin.center:SetVertexColor(.82,.33,.28,.96)
    skin.kind='warning';f.dialogSkin=skin
end

-- Only Redoubt's own GameTooltipTemplate frames use this skin. Suppress the
-- template's border without changing its text layout, item colors or padding.
local function muteTooltipBackdrop(tip)
    if tip.NineSlice then tip.NineSlice:SetAlpha(0) end
    if tip.Bg then tip.Bg:SetAlpha(0) end
    if tip.SetBackdropColor and (not tip.GetBackdrop or tip:GetBackdrop()) then
        tip:SetBackdropColor(0,0,0,0)
        if tip.SetBackdropBorderColor then tip:SetBackdropBorderColor(0,0,0,0) end
    end
end
function S.StyleTooltip(tip)
    if tip.cozySkin then return tip.cozySkin end
    muteTooltipBackdrop(tip)
    if tip.HookScript then tip:HookScript('OnShow',muteTooltipBackdrop) end
    local skin=S.CreateHeaderBorder(tip,6,14,9)
    skin.center=surface(tip,'Walnut',.19,.81)
    skin.center:SetTexCoord(.09,.91,.19,.81)
    skin.center:SetVertexColor(.80,.76,.72,1)
    rect(skin.center,tip,'TOPLEFT',4,-4,'BOTTOMRIGHT',-4,4)
    -- Thin leather inlay inside the metal corners. Nothing extends outside
    -- the native bounds, even for the scaled item in an archived auction.
    local band=surface(tip,'History',.42,.51)
    rect(band,tip,'TOPLEFT',6,-5,'TOPRIGHT',-6,-5);band:SetHeight(3)
    band:SetVertexColor(1,.94,.78,1)
    local edge=tip:CreateTexture(nil,'BORDER')
    edge:SetTexture(white);edge:SetVertexColor(.88,.58,.24,.8)
    rect(edge,tip,'TOPLEFT',12,-5,'TOPRIGHT',-12,-5);edge:SetHeight(1)
    tip.cozySkin=skin
    return skin
end
-- Selection belongs to the raid view. Hover is independent so a data refresh
-- while pointing at a tab does not cancel its highlight.
local tabIdle={rim={.46,.28,.12},text={.92,.83,.68}}
local tabHover={rim={.83,.56,.25},text={1,.93,.78}}
local tabSelected={rim={.87,.57,.22},text={1,.88,.57}}
local function paintRaidTab(b)
    local skin=b.tabSkin
    local colors=skin.hover and tabHover or b.active and tabSelected or tabIdle
    for _,edge in ipairs(skin.rim) do edge:SetVertexColor(unpack(colors.rim)) end
    b.caption:SetTextColor(unpack(colors.text))
    skin.glow:SetShown(skin.hover)
end
function S.CreateRaidTab(b)
    local w,h=b:GetWidth(),b:GetHeight()
    S.SetSurface(b.bg,'Walnut',.38,.62)
    local skin={rim=S.CreateInset(b),hover=false}
    b.tabSkin=skin
    skin.selected=surface(b,'History',.35,.65)
    skin.selected:SetVertexColor(1,.94,.78,1);skin.selected:SetAllPoints()
    skin.glow=solid(b,2,2,w-4,h-4,{1,.63,.24,.10})
    solid(b,2,2,w-4,1,{1,.73,.35,.32})
    solid(b,2,h-4,w-4,2,{.04,.02,.01,.85})
    skin.line=solid(b,2,h-4,w-4,2,{1,.74,.30,1})
    local function leave(self) self.tabSkin.hover=false;paintRaidTab(self) end
    b:SetScript('OnEnter',function(self) self.tabSkin.hover=true;paintRaidTab(self) end)
    b:SetScript('OnLeave',leave);b:SetScript('OnHide',leave)
    S.SetButtonState(b,false)
end
function S.SetButtonState(b,active,hover)
    if b.controlSkin then
        active=not not active
        if b.active~=active then b.active=active;paintControl(b,active) end
        return
    end
    if b.tabSkin then
        if b.active==active then return end
        b.active=active
        b.bg:SetShown(not active)
        b.tabSkin.selected:SetShown(active)
        b.tabSkin.line:SetShown(active)
        paintRaidTab(b)
        return
    end
    b.active=active
    if b.skinNormal then for _,t in ipairs(b.skinNormal) do t:SetShown(not active) end end
    if b.skinActive then for _,t in ipairs(b.skinActive) do t:SetShown(active) end end
    for _,group in ipairs({b.skinNormal or {},b.skinActive or {}}) do for _,t in ipairs(group) do local v=hover and 1 or .78; local c=t.skinColor; if c then t:SetVertexColor(c[1]*v,c[2]*v,c[3]*v,1) else t:SetVertexColor(v,v,v,1) end end end
    if b.sidebarIcon then
        b.sidebarIcon:SetVertexColor(active and 1 or .86,active and 1 or .86,active and 1 or .86,1)
        b.caption:SetTextColor(active and .96 or .82,active and .89 or .81,active and .70 or .77,1)
    end
end
function S.SetToggle(b,active,onText,offText)
    S.SetButtonState(b,active)
    b.caption:SetText(active and onText or offText)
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
    parts[4]:SetSize(parts.accentWidth,h); parts[5]:SetSize(1,h)
end
local function sidebarRow(b,active)
    -- The selected row gets a brighter amber insert and a wider gold edge.
    local parts={accentWidth=active and 3 or 1}
    local color=active and {.86,.55,.21,1} or {.35,.20,.095,1}
    parts[1]=surface(b,active and 'History' or 'Walnut',.35,.65)
    parts[1]:SetPoint('TOPLEFT',0,0)
    parts[1].skinColor=active and {1,.94,.78} or {1,.96,.90}
    parts[2]=solid(b,0,0,1,1,color)
    parts[3]=solid(b,0,0,1,1,color);parts[3]:ClearAllPoints();parts[3]:SetPoint('BOTTOMLEFT',0,0)
    parts[4]=solid(b,0,0,1,1,color)
    parts[5]=solid(b,0,0,1,1,color);parts[5]:ClearAllPoints();parts[5]:SetPoint('TOPRIGHT',0,0)
    for i=2,5 do parts[i].skinColor=color end
    if active then parts[4].skinColor={1,.77,.34} end
    sizeSidebarRow(parts,b:GetWidth(),b:GetHeight());return parts
end
function S.CreateSidebarItem(b,id)
    b.skinNormal=sidebarRow(b,false); b.skinActive=sidebarRow(b,true)
    local r=sidebarIcons[id]
    if not r and S.sidebarIconPaths and S.sidebarIconPaths[id] then
        b.sidebarIcon=b:CreateTexture(nil,'ARTWORK');b.sidebarIcon:SetTexture(S.sidebarIconPaths[id]);b.sidebarIcon:SetTexCoord(.08,.92,.08,.92)
        b.sidebarIcon:SetSize(S.theme.sidebarIconSize-8,S.theme.sidebarIconSize-8);b.sidebarIcon:SetPoint('LEFT',12,0)
    elseif r then
        b.sidebarIcon=b:CreateTexture(nil,'ARTWORK');b.sidebarIcon:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\Sidebar'..id..'.tga')
        local iconSize=id=='Guild' and 72 or S.theme.sidebarIconSize
        b.sidebarIcon:SetSize(iconSize,iconSize);b.sidebarIcon:SetPoint('LEFT',8+(S.theme.sidebarIconSize-iconSize)/2,0)
    end
    b.caption:ClearAllPoints(); b.caption:SetPoint('LEFT',74,0); b.caption:SetWidth(b:GetWidth()-84); b.caption:SetJustifyH('LEFT')
    S.SetButtonState(b,false,false)
    b:SetScript('OnEnter',function(self) S.SetButtonState(self,self.active,true) end)
    b:SetScript('OnLeave',function(self) S.SetButtonState(self,self.active,false) end)
    b:SetScript('OnSizeChanged',function(self,w,h)
        for _,group in ipairs({self.skinNormal,self.skinActive}) do
            sizeSidebarRow(group,w,h)
        end
        self.caption:SetWidth(math.max(1,w-84))
    end)
    return b
end

S.sectionIcons={control='RaidControlIcon',bosses='BossProgressIcon',attendance='AttendanceSnapshotIcon'}
local sectionArt={control='Control',bosses='Progress',attendance='Walnut'}
function S.CreateSection(parent,title,x,y,w,h,label,icon,art)
    local p=CreateFrame('Frame',nil,parent); p:SetSize(w,h); p:SetPoint('TOPLEFT',x,-y)
    local panel=S.CreateContentPanel(p,art or sectionArt[icon])
    -- In the narrow raid column, use the warmer center of the original artwork.
    if sectionArt[icon] then panel.center:SetTexCoord(.07,.93,.09,.91) end
    local head=CreateFrame('Frame',nil,p); head:SetPoint('TOPLEFT',4,-4); head:SetPoint('TOPRIGHT',-4,-4); head:SetHeight(32)
    local bg=surface(head,icon and 'Standings' or 'Walnut',.56,.64);bg:SetAllPoints()
    solid(head,0,31,w-8,1,icon and {.62,.39,.17,1} or {.40,.27,.13,1})
    if icon then
        p.headerIcon=head:CreateTexture(nil,'ARTWORK')
        p.headerIcon:SetTexture('Interface\\AddOns\\RedoubtRaidTool\\Media\\'..(S.sectionIcons[icon] or S.sectionIcons.control)..'.tga')
        p.headerIcon:SetSize(38,38);p.headerIcon:SetPoint('LEFT',6,0)
    end
    if title and label then p.title=label(head,title,icon and 50 or 12,4,w-(icon and 62 or 30),icon=='attendance' and 17 or 18,nil,'section') end
    p.header=head; return p
end
function S.CreateBossCheck(parent,passive)
    local t=panelTexture(parent,{26,450,46,470},'ARTWORK');t:SetSize(16,16);t:SetPoint('LEFT',0,0)
    t:SetVertexColor(1,.77,.44,1)
    local check=panelTexture(parent,{26,338,47,360},'OVERLAY');check:SetSize(16,16);check:SetPoint('LEFT',0,0)
    if not passive then S.CreateHighlight(parent,t) end
    return t,check
end
function S.CreateSidebar(parent,items,button,onSelect)
    local edge=S.theme.borderSize
    local inset,spacer,footerHeight=10,16,132
    -- The window already owns the left rail and its lower corner.
    local cornerPad=math.max(0,S.theme.cornerHeight-edge)
    local center=surface(parent,'Standings')
    center:SetTexCoord(.33,.67,0,1)
    rect(center,parent,'TOPLEFT',inset,0,'BOTTOMRIGHT',-inset,cornerPad)
    parent.surface=center
    -- Only the upper half of SidebarShell contains opaque metal. Follow the
    -- bottom frame through its inner shadow to the bronze lip in its outer third.
    local right=sidebarTexture(parent,{0,0,23,252},'BORDER')
    rect(right,parent,'TOPRIGHT',0,0,'BOTTOMRIGHT',0,-edge*2/3)
    right:SetWidth(inset);parent.railRight=right
    local footer=CreateFrame('Frame',nil,parent)
    rect(footer,parent,'BOTTOMLEFT',inset,cornerPad,'BOTTOMRIGHT',-inset,cornerPad)
    footer:SetHeight(footerHeight)
    footer.bg=surface(footer,'Walnut',.25,.84);footer.bg:SetAllPoints()
    local separator=footer:CreateTexture(nil,'BORDER');separator:SetTexture('Interface\\Buttons\\WHITE8X8')
    separator:SetPoint('TOPLEFT',0,0);separator:SetPoint('TOPRIGHT',0,0);separator:SetHeight(2);separator:SetVertexColor(.48,.32,.17,1)
    local bottom=footerHeight+cornerPad+spacer
    local available=math.max(1,parent:GetHeight()-bottom-spacer)
    local count=#items; local h=68
    local scroll=CreateFrame('ScrollFrame',nil,parent)
    rect(scroll,parent,'TOPLEFT',inset,-spacer,'BOTTOMRIGHT',-inset,bottom)
    local body=CreateFrame('Frame',nil,scroll); body:SetSize(parent:GetWidth()-2*inset,math.max(available,count*h))
    scroll:SetScrollChild(body); local out={}
    for i,item in ipairs(items) do local id=item.id; out[id]=S.CreateSidebarItem(button(body,item.caption or item.title,0,(i-1)*h,body:GetWidth(),h,function() onSelect(id) end,false,S.theme.sidebarFontSize,'sidebar'),id) end
    scroll:EnableMouseWheel(true); scroll:SetScript('OnMouseWheel',function(self,delta) self:SetVerticalScroll(math.max(0,math.min(math.max(0,body:GetHeight()-available),self:GetVerticalScroll()-delta*36))) end)
    return out,footer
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
