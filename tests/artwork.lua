-- texlua tests/raid20.lua artwork
-- Exercise the real page switches with simulated WoW frames and packaged art.
return function(a)
    local output=a.Print
    assert(loadfile('RedoubtRaidTool/Core.lua','t',a.env))('RRT',a)
    a.Print=output
    local presets=a.Instances
    local frames=assert(loadfile('tests/ui96.lua'))()(a,nil,true)
    a.Instances=presets
    local ui=a.UI
    local function click(button)
        assert(button:IsVisible() and button:IsEnabled(),button.caption and button.caption:GetText() or 'Inactive button')
        button.scripts.OnClick(button,'LeftButton')
    end
    local function powerOfTwo(n)
        while n>1 and n%2==0 do n=n/2 end
        return n==1
    end
    local checked={}
    local function surface(texture,name)
        local path='RedoubtRaidTool/Media/Surfaces/'..name..'.tga'
        local expected='Interface\\AddOns\\'..path:gsub('/','\\')
        assert(texture:IsVisible() and texture.texture==expected,expected)
        if checked[name] then return end
        local file=assert(io.open(path,'rb'))
        local h=assert(file:read(18))
        local size=file:seek('end')
        file:close()
        local w,height=h:byte(13)+256*h:byte(14),h:byte(15)+256*h:byte(16)
        local bits=h:byte(17)
        assert(h:byte(2)==0 and h:byte(3)==2 and (bits==24 or bits==32),path)
        assert(powerOfTwo(w) and powerOfTwo(height) and size>=18+h:byte(1)+w*height*bits/8,path)
        checked[name]=true
    end

    local function anchor(frame,point,parent,x,y)
        local p=assert(frame.anchors[point],point)
        assert(p[1]==parent and p[2]==point and p[3]==x and p[4]==y,point)
    end
    local function headings(panel)
        local found=0
        for _,f in ipairs(frames) do
            if f.headingSkin and f:IsVisible() then
                local owner=f
                while owner and owner~=panel do owner=owner:GetParent() end
                if owner then surface(f.headingSkin,'Standings');found=found+1 end
            end
        end
        assert(found>0,'Missing themed table heading')
    end
    local function tabs(selected)
        for _,b in ipairs({ui.standingsTab,ui.buffTab,ui.dropTab,ui.lootTab}) do
            local active=b==selected
            local skin=assert(b.tabSkin,b.caption:GetText())
            b.scripts.OnEnter(b)
            ui.LayoutTable()
            assert(skin.glow:IsVisible() and b.active==active and skin.line:IsVisible()==active)
            b.scripts.OnLeave(b)
            assert(not skin.glow:IsVisible() and skin.selected:IsVisible()==active)
            assert(skin.line:IsVisible()==active and b.bg:IsVisible()~=active)
            if active then surface(skin.selected,'History') else surface(b.bg,'Walnut') end
        end
    end
    local function raidFrame(p,wide)
        local layout=a.Skin.layout
        assert(p:IsVisible() and p:GetParent()==ui.shared)
        anchor(p,'TOPLEFT',ui.shared,0,-46)
        assert(p:GetWidth()==(wide and layout.width-layout.contentX-22 or layout.contentWidth))
        assert(p:GetHeight()==layout.contentHeight-46-14 and p:GetHeight()==ui.tablePanel:GetHeight())
        local edges=assert(p.contentSkin)
        for _,id in ipairs({'top','bottom','left','right',1,2,3,4}) do assert(edges[id]:IsVisible()) end
        anchor(edges.center,'TOPLEFT',p,5,-5);anchor(edges.center,'BOTTOMRIGHT',p,-5,5)
    end
    local function buffLayout()
        local panel,buttons,rows=ui.buffPanel,ui.buffHeaders,ui.buffRows
        local head=buttons[1]:GetParent()
        assert(head.headingSkin and #buttons==12 and #rows==24)
        assert(ui.buffCount:GetText()=='')
        for i,b in ipairs(buttons) do
            assert(b:GetParent()==head and not b.headingSkin and b.icon:IsVisible())
            assert(b.anchors.TOPLEFT[3]==rows[1].cells[i].anchors.TOPLEFT[3])
        end
        local rules,titles=0,0
        for _,f in ipairs(frames) do
            if f:GetParent()==head then
                if f.kind=='Texture' and f:GetHeight()==1 then
                    local y=-f.anchors.TOPLEFT[4]
                    assert(y==0 or y==head:GetHeight()-1,'Rule between buff titles and icons')
                    rules=rules+1
                elseif f:GetText()=='Raid Buffs' or f:GetText()=='Consumables' then titles=titles+1 end
            elseif f:GetParent()==panel and f.kind=='FontString' then
                assert(f==ui.buffCount or f:GetText()=='Buff Check','Unexpected Buff Check explanation')
            end
        end
        assert(rules==2 and titles==2)
        -- Scrolling to the last member must retain full-raid totals.
        local B=a.Buffs
        local instance,snapshot,combat=B.InInstance,B.Snapshot,B.inCombat
        local list={}
        for i=1,40 do
            local states={}
            for _,col in ipairs(B.columns) do states[col.key]={code='Y'} end
            list[i]={name='Raider'..i,class='MAGE',states=states}
        end
        B.InInstance=function() return not B.inCombat end
        B.Snapshot=function() return B.inCombat and {} or list end
        B.inCombat=false;ui.RefreshBuffs()
        assert(rows[1].name:GetText()=='Raider1' and rows[#rows].name:GetText()=='Raider24')
        panel.scripts.OnMouseWheel(panel,-20)
        local last=rows[#rows]
        assert(last.name:GetText()=='Raider40' and buttons[12].activeCount:GetText()=='40/40')
        assert(-last.anchors.TOPLEFT[4]+last:GetHeight()<=panel:GetHeight()-12)
        B.inCombat=true;ui.RefreshBuffs()
        assert(ui.buffCount:GetText()=='Paused during combat' and not last:IsShown())
        B.InInstance,B.Snapshot,B.inCombat=instance,snapshot,combat
        ui.RefreshBuffs()
        assert(ui.buffCount:GetText()=='' and not rows[1]:IsShown())
    end
    local function control(b)
        assert(b.controlSkin and b.scripts.OnClick and b.bg.texture:find('Media\\Surfaces\\',1,true),
            'Missing themed action '..b.caption:GetText())
    end
    local function dialogPanel(picker,footer)
        local skin=assert(picker.panel.dialogSkin,'Missing Cozy dialog skin')
        surface(skin.center,'Walnut')
        surface(skin.header.bg,'Standings')
        assert(skin.title:IsVisible() and skin.title:GetText()~='')
        local icon=assert(skin.header.icon.texture):gsub('\\','/'):gsub('^Interface/AddOns/','')
        assert(io.open(icon,'rb')):close()
        if footer then surface(skin.footer,'Standings') end
        control(skin.close)
        return skin
    end
    local function confirmations()
        local calls=0
        local function submit(values)
            calls=calls+1
            assert(#values==2 and values[1]=='7' and values[2]=='Reserve')
        end
        local fields={{'EP','5'},{'Reason','Progress'}}
        ui.Dialog('Award EP',fields,submit)
        local d=ui.dialog
        -- The frame stub does not dispatch WoW's OnHide when a button closes its parent.
        local hide=d.Hide
        function d:Hide()
            local shown=self:IsShown()
            hide(self)
            if shown then self.scripts.OnHide(self) end
        end
        local skin=dialogPanel(d,true)
        local primary,icon=d.confirm.controlSkin.idle,skin.header.icon.texture
        assert(d.inputs[1]:IsVisible() and d.inputs[2]:IsVisible())
        surface(d.inputs[1]:GetParent().bg,'Walnut')
        d.inputs[1]:SetText('7');d.inputs[2]:SetText('Reserve')
        click(d.confirm)
        assert(not d:IsShown() and calls==1 and not d.callback)
        local regions=#frames
        local longNote=string.rep('Character listed\n',23)..'Archive this profile?'
        ui.Dialog('Archive profile?',{},submit,longNote,24,'Archive')
        assert(d.note:GetText()==longNote and d.confirm.caption:GetText()=='Archive')
        assert(skin.title:GetText()=='Archive profile?' and d.panel:GetHeight()<=ui.frame:GetHeight())
        local height=d.panel:GetHeight()
        for _,e in ipairs(d.inputs) do assert(not e:IsVisible() and e:GetText()=='') end
        click(skin.close)
        assert(not d:IsShown() and not d.callback)
        -- An unusually long profile must leave the footer within reach.
        function d.note:GetStringHeight() return 1250 end
        ui.Dialog('Archive profile?',{},submit,longNote,8,'Archive')
        local viewport=d.note:GetParent():GetParent()
        assert(viewport:GetHeight()<d.note:GetHeight() and d.panel:GetHeight()<ui.frame:GetHeight())
        local scroll
        function viewport:SetVerticalScroll(value) scroll=value end
        viewport.scripts.OnMouseWheel(viewport,-1);assert(scroll>0)
        click(d.cancel)
        -- Allow wrapped text to exceed the minimum requested line count.
        function d.note:GetStringHeight() return 145 end
        ui.Dialog('Clear local history',{{'Type DELETE to confirm',''}},submit,'Local profile',5,
            'Clear & reload',{icon='SidebarHistory',destructive=true})
        assert(scroll==0 and viewport:GetHeight()==d.note:GetHeight())
        viewport.SetVerticalScroll=nil
        assert(d.note:GetHeight()>=d.note:GetStringHeight())
        d.note.GetStringHeight=nil
        assert(d.confirm.controlSkin.idle~=primary and skin.header.icon.texture~=icon)
        assert(d.inputs[1]:IsVisible() and not d.inputs[2]:IsVisible() and d.panel:GetHeight()<height)
        assert(d.confirm.caption:GetText()=='Clear & reload' and d.confirm.caption:GetStringWidth()<=d.confirm.caption:GetWidth())
        d.inputs[1]:SetText('DELETE');click(d.cancel)
        assert(not d:IsShown() and not d.callback and d.inputs[1]:GetText()=='')
        d.confirm.scripts.OnClick(d.confirm) -- late click after cancellation
        ui.Dialog('Award EP',fields,submit)
        assert(d.confirm.caption:GetText()=='Confirm' and d.inputs[2]:GetText()=='Progress' and d.note:GetText()=='')
        assert(d.confirm.controlSkin.idle==primary and skin.header.icon.texture==icon and not d.note:IsVisible())
        click(d.cancel)
        assert(calls==1 and ui.dialog==d and #frames==regions,'Dialog callback or region leaked')
    end
    local function warnings()
        ui.LootWarning('Group Loot');ui.MainWarning('Two Names, Third Name',true)
        local loot,main=ui.lootWarning,ui.mainWarning
        for _,f in ipairs({loot,main}) do
            assert(f.dialogSkin.kind=='warning' and f:IsVisible() and f.mouse==false)
            surface(f.dialogSkin.center,'History')
        end
        local _,below=main:GetPoint()
        assert(below==loot)
        ui.LootWarning('Round Robin');ui.MainWarning('One Name',false)
        assert(loot==ui.lootWarning and loot.method:GetText():find('Round Robin',1,true))
        assert(main==ui.mainWarning and main.names:GetText()=='One Name' and main.point[2]~=loot)
        ui.LootWarning(nil);ui.MainWarning(nil)
        assert(not loot:IsShown() and not main:IsShown())
    end
    local function tooltipSkin(tip)
        local skin=assert(tip.cozySkin,'Missing Cozy tooltip')
        assert(tip:IsVisible() and tip.mouse==false and skin.top:IsVisible())
        surface(skin.center,'Walnut')
    end
    local function hoverTips()
        -- Another addon may own the standard tooltip even while Redoubt is open.
        local game=a.env.GameTooltip
        game:SetOwner(a.env.UIParent,'ANCHOR_RIGHT');game:SetText('Other addon');game:Show()
        local first,second=ui.buffHeaders[1],ui.buffHeaders[2]
        first.scripts.OnEnter(first)
        local tip=assert(ui.hoverTip)
        tooltipSkin(tip)
        assert(tip~=game and tip:IsOwned(first) and tip:GetText()==first.tipTitle..'\n'..first.tipDetail)
        local count=#frames
        second.scripts.OnEnter(second)
        first.scripts.OnLeave(first)
        assert(tip:IsVisible() and tip:IsOwned(second) and tip:GetText()==second.tipTitle..'\n'..second.tipDetail)
        second.scripts.OnLeave(second)
        assert(not tip:IsShown() and ui.GetHoverTip()==tip and #frames==count)
        a.env.Minimap=a.env.CreateFrame('Frame',nil,a.env.UIParent)
        ui.CreateMinimapButton()
        local minimap=ui.minimapButton
        ui.frame:Hide()
        minimap.scripts.OnEnter(minimap)
        assert(tip:IsVisible() and tip:IsOwned(minimap) and tip:GetText():find('Redoubt Raid Tool',1,true))
        minimap.scripts.OnLeave(minimap);ui.frame:Show()
        assert(not tip:IsShown())
        assert(game:IsVisible() and game:IsOwned(a.env.UIParent) and game:GetText()=='Other addon' and not game.cozySkin)
    end
    local function tooltipBackdrops()
        -- Newer templates redraw a NineSlice on show, older ones use backdrop colors.
        local modern=a.env.CreateFrame('GameTooltip',nil,a.env.UIParent)
        modern.NineSlice={SetAlpha=function(self,v) self.alpha=v end}
        modern.Bg={SetAlpha=modern.NineSlice.SetAlpha}
        a.Skin.StyleTooltip(modern)
        assert(modern.NineSlice.alpha==0 and modern.Bg.alpha==0)
        modern.NineSlice.alpha=1;modern.Bg.alpha=1
        modern.scripts.OnShow(modern)
        assert(modern.NineSlice.alpha==0 and modern.Bg.alpha==0)
        local legacy=a.env.CreateFrame('GameTooltip',nil,a.env.UIParent)
        function legacy:SetBackdropColor(r,g,b,alpha) self.fill=alpha end
        function legacy:SetBackdropBorderColor(r,g,b,alpha) self.rim=alpha end
        a.Skin.StyleTooltip(legacy)
        assert(legacy.fill==0 and legacy.rim==0)
        local n=#frames
        a.Skin.StyleTooltip(legacy)
        assert(#frames==n,'Duplicate skin on tooltip reuse')
    end
    local function itemTooltip(card)
        local tip=card.itemTip
        tooltipSkin(tip)
        assert(tip~=ui.hoverTip and tip:IsOwned(card.tipSlot) and tip.ownerAnchor=='ANCHOR_NONE')
        assert(tip:GetPoint()==(card.archive and 'TOP' or 'CENTER') and tip:NumLines()==8)
        local link=tip.link
        local grip=ui.resizeGrip
        grip.scripts.OnEnter(grip);grip.scripts.OnLeave(grip)
        assert(not ui.hoverTip:IsShown() and tip:IsVisible() and tip.link==link)
    end
    local function rowState(row,want)
        local skin=assert(row.rowSkin,'Missing table row skin')
        assert(row:IsVisible() and skin.state==want,'Expected '..want..', got '..tostring(skin.state))
        local marked=want=='selected' or want=='winner'
        if marked then assert(skin.mark:IsVisible() and skin.cap:IsVisible())
        elseif skin.mark then assert(not skin.mark:IsShown() and not skin.cap:IsShown(),'Stale row marker') end
        if want=='selected' then surface(row.bg,'History')
        elseif want=='odd' or want=='even' then surface(row.bg,'Walnut') end
    end
    local function standingsRows()
        local original,classColors=a.currentRaidMembers,a.env.RAID_CLASS_COLORS
        a.env.RAID_CLASS_COLORS={MAGE={r=.25,g=.78,b=.92}}
        a.currentRaidMembers={}
        for i=1,ui.pageSize+3 do
            local name=('Raider%02d'):format(i)
            a.currentRaidMembers[i]={character=name,main=name,class='MAGE'}
        end
        local second=ui.rows[2]
        local colors,cell=nil,second.cells[1]
        function cell:SetTextColor(...) colors={...} end
        click(ui.columnHeaders[1])
        rowState(ui.rows[1],'odd');rowState(second,'even')
        click(second);rowState(second,'selected')
        assert(ui.selected=='Raider02' and colors[1]==.25 and colors[2]==.78 and colors[3]==.92)
        cell.SetTextColor=nil
        -- Reversing the sort pushes the character off the first page. Their
        -- marker must follow them to the new slot, not stick to the old slot.
        click(ui.columnHeaders[1]);rowState(second,'even')
        ui.tablePanel.scripts.OnMouseWheel(ui.tablePanel,-1)
        local moved=ui.rows[ui.pageSize-1]
        assert(moved.row.character==ui.selected)
        rowState(moved,'selected')
        local regions=#frames
        ui.RefreshTable()
        assert(#frames==regions,'Repaint allocated new UI objects')
        ui.tablePanel.scripts.OnMouseWheel(ui.tablePanel,1)
        assert(not moved.rowSkin.mark:IsShown())
        a.currentRaidMembers=original;a.env.RAID_CLASS_COLORS=classColors;ui.selected=nil
    end
    local function controls()
        control(ui.headerClose);control(ui.instancePicker.close)
        control(ui.startButton);control(ui.breakButton);control(ui.monitorButton);control(ui.endButton)
        for _,f in ipairs(frames) do
            if f.kind=='Slider' then
                local thumb=assert(f.sliderSkin and f.sliderSkin.thumb,'Missing Cozy thumb')
                assert(thumb:GetParent()==f and thumb.texture and f.scripts.OnValueChanged)
                assert(thumb:GetWidth()>0 and thumb:GetHeight()>0)
                local value=f.val
                f.scripts.OnEnter(f);f.scripts.OnLeave(f)
                assert(f.val==value and f.sliderSkin.thumb==thumb)
            elseif f.kind=='Button' and f.caption and f.bg and not f.tabSkin and not f.skinNormal then
                -- Includes the small Tools commands, drop actions and inactive bid buttons.
                control(f)
            end
        end
    end
    local function textScroll(edit)
        local s=edit:GetParent()
        local bar=assert(s.cozyBar,'No scrollbar on text editor')
        assert(bar.kind=='Slider' and bar.sliderSkin and bar:IsVisible())
        local up,down
        for _,f in ipairs(frames) do
            if f.kind=='Button' and f:GetParent()==bar:GetParent() then
                if f:GetPoint()=='TOPRIGHT' then up=f end
                if f:GetPoint()=='BOTTOMRIGHT' then down=f end
            end
        end
        assert(up.controlSkin and down.controlSkin)
        -- Reproduce the two native event callbacks omitted by the generic stub.
        local pos=0
        function s:GetVerticalScroll() return pos end
        function s:SetVerticalScroll(y) pos=y;self.scripts.OnVerticalScroll(self,y) end
        function bar:SetValue(y) self.val=y;self.scripts.OnValueChanged(self,y) end
        s.scripts.OnScrollRangeChanged(s,0,180)
        assert(not up:IsEnabled() and down:IsEnabled())
        click(down);assert(pos>0 and pos==bar.val)
        click(up);assert(pos==0 and pos==bar.val)
        s.scripts.OnMouseWheel(s,-1);assert(pos>0 and pos==bar.val)
        bar:SetValue(100);assert(pos==100)
        edit.scripts.OnCursorChanged(edit,0,-20,1,14);assert(pos==20 and pos==bar.val)
        edit.scripts.OnCursorChanged(edit,0,-s:GetHeight()-100,1,14)
        assert(math.abs(pos-114)<.01 and pos==bar.val)
        s.scripts.OnScrollRangeChanged(s,0,30)
        assert(pos==30 and pos==bar.val and not down:IsEnabled())
        s.scripts.OnScrollRangeChanged(s,0,0)
        assert(pos==0 and bar.val==0 and not bar.mouse and not up:IsEnabled())
        s.GetVerticalScroll,s.SetVerticalScroll,bar.SetValue=nil,nil,nil
    end
    ui.Show('Raid')
    for _,rows in ipairs({ui.buffRows,ui.dropRows,ui.lootRows}) do
        assert(rows[1].rowSkin.state=='odd' and rows[2].rowSkin.state=='even')
    end
    surface(ui.frame.skin.center,'Walnut')
    surface(ui.header.headerSkin.center,'Walnut')
    local side,footer=ui.sidebar,ui.sidebarFooter
    local edge=ui.frame.skin.bottom:GetHeight()
    assert(edge==a.Skin.theme.borderSize and side:GetWidth()==a.Skin.layout.sidebarWidth)
    anchor(side,'TOPLEFT',ui.frame,0,-ui.header:GetHeight())
    anchor(side,'BOTTOMLEFT',ui.frame,0,edge)
    anchor(side.railRight,'TOPRIGHT',side,0,0)
    -- The bronze lip starts two thirds of the way through the frame's lower shadow.
    local overlap=edge*2/3
    anchor(side.railRight,'BOTTOMRIGHT',side,0,-overlap)
    assert(side.railRight:IsVisible() and side.railRight:GetHeight()==side:GetHeight()+overlap)
    assert(ui.header:GetHeight()+side:GetHeight()+edge==ui.frame:GetHeight())
    local scroll=ui.nav.Raid:GetParent():GetParent()
    assert(scroll:GetParent()==side and footer:GetParent()==side)
    anchor(footer,'BOTTOMLEFT',side,10,8)
    anchor(footer,'BOTTOMRIGHT',side,-10,8)
    assert(scroll.anchors.BOTTOMRIGHT[4]==footer.anchors.BOTTOMRIGHT[4]+footer:GetHeight()+16)
    assert(scroll:GetHeight()>=#a.Skin.layout.navigation*ui.nav.Raid:GetHeight())
    surface(side.surface,'Standings')
    surface(ui.nav.Guild.skinNormal[1],'Walnut')
    surface(ui.nav.Raid.skinActive[1],'History')
    click(ui.startButton)
    assert(dialogPanel(ui.instancePicker).close==ui.instancePicker.close)
    surface(ui.instancePicker.choices[1]:GetParent().skin.center,'Walnut')
    click(ui.instancePicker.close)
    confirmations();warnings()
    surface(ui.tablePanel.contentSkin.center,'Standings')
    raidFrame(ui.tablePanel)
    tabs(ui.standingsTab);headings(ui.tablePanel)
    standingsRows()
    click(ui.columnHeaders[3])
    assert(ui.sort=='ep' and ui.descending and ui.columnHeaders[3].arrow:GetText()=='v')
    click(ui.columnHeaders[3])
    assert(not ui.descending and ui.columnHeaders[3].arrow:GetText()=='^')
    for section,name in pairs({control='Control',bosses='Progress',attendance='Walnut'}) do
        surface(ui.utilitySections[section].contentSkin.center,name)
    end
    click(ui.buffTab)
    tabs(ui.buffTab);headings(ui.buffPanel)
    surface(ui.buffPanel.contentSkin.center,'Consumes')
    raidFrame(ui.buffPanel);buffLayout()
    hoverTips();tooltipBackdrops()
    click(ui.dropTab)
    tabs(ui.dropTab);headings(ui.dropPanel)
    surface(ui.dropPanel.contentSkin.center,'Loot')
    raidFrame(ui.dropPanel)
    local lastDrop=ui.dropRows[#ui.dropRows]
    assert(#ui.dropRows==24 and ui.dropSlider:GetHeight()==#ui.dropRows*lastDrop:GetHeight())
    assert(-lastDrop.anchors.TOPLEFT[4]+lastDrop:GetHeight() < -ui.dropCount.anchors.TOPLEFT[4])
    click(ui.lootTab)
    tabs(ui.lootTab)
    surface(ui.lootTabPanel.bg,'Loot')
    raidFrame(ui.lootTabPanel,true)
    assert(ui.lootTabPanel.empty:IsVisible())
    assert(not ui.bossPanel:IsVisible() and not ui.tablePanel:IsVisible())
    local card=ui.lootTabPanel.card
    card:Show();headings(card.right)
    raidFrame(ui.lootTabPanel,true)
    anchor(card,'TOPLEFT',ui.lootTabPanel,12,0)
    assert(card:GetWidth()+24==ui.lootTabPanel:GetWidth() and card:GetHeight()+12==ui.lootTabPanel:GetHeight())
    assert(card.right.anchors.TOPLEFT[3]+card.right:GetWidth()==card:GetWidth())
    assert(-card.left.anchors.TOPLEFT[4]+card.left:GetHeight()==card:GetHeight())
    -- Switch bids without sending anything. The current price and selection
    -- must survive refreshing the offer and repainting all five buttons.
    local me=a.Compat.Actor()
    local offer={id='artwork',scope=a.Group.CurrentScope(),r={{me,'Main',1,'main',2}},kinds={},
        s='bidding',i='item:16868',w='',e=a.Compat.Now()+10,owner=me,
        price='80 GP MS / 8 GP OS',sitFactor=.25,pvpFactor=.1,minorFactor=.2}
    -- This UI fixture has no active group. Supply the offer a group would select.
    local activeOffer=a.Group.ActiveOffer
    a.Group.ActiveOffer=function() return offer end
    for _,kind in ipairs({'ms','sit','minor','os','pvp'}) do
        offer.kinds[me]=kind
        ui.RefreshLootView(card,offer)
        for id,price in pairs({ms=80,sit=20,minor=16,os=8,pvp=8}) do
            local b=card.bidButtons[id]
            assert(b:IsVisible() and b.active==(id==kind) and b.price:GetText()==price..' GP',id)
            surface(b.bg,id==kind and 'History' or 'Standings')
        end
    end
    local bidder=card.rows[1]
    itemTooltip(card)
    function bidder.bg:SetDesaturated(enabled) self.desaturated=enabled end
    offer.s='pending';offer.selected=me;offer.pickGP=8
    ui.RefreshLootView(card,offer)
    rowState(bidder,'selected');assert(not bidder.winnerBadge:IsShown())
    do
        local managed,allowed,roster=a.Group.ManagedSession,a.Loot.CanDispose,a.Loot.Roster
        local session,characters={status='pending',endsAt=a.Compat.Now()-1,owner=me},{}
        -- A.Safe refreshes the tab after the click, so keep the test offer live.
        local tabSessions=a.Group.TabSessions
        a.Group.TabSessions=function() return {offer},offer.scope end
        a.Group.ManagedSession=function() return session end
        a.Loot.CanDispose=function() return true end
        a.Loot.Roster=function() return characters end
        for i=1,40 do characters[i]={name=('Raider%02d'):format(i)} end
        ui.RefreshLootView(card,offer)
        click(card.reassign)
        local picker=assert(ui.recipientPicker)
        local skin=dialogPanel(picker)
        assert(picker.rows[40]:IsVisible() and not picker.empty:IsShown())
        local h=picker.panel:GetHeight()
        characters={{name=me}};picker.refresh()
        assert(picker.rows[1].character==me and not picker.rows[2]:IsShown() and picker.panel:GetHeight()<h)
        characters={};picker.refresh()
        assert(picker.empty:IsVisible() and not picker.rows[1]:IsShown())
        click(skin.close);assert(not picker:IsShown())
        a.Group.ManagedSession,a.Loot.CanDispose,a.Loot.Roster=managed,allowed,roster
        a.Group.TabSessions=tabSessions
    end
    offer.s='awarded';offer.w=me;offer.gp=8
    ui.RefreshLootView(card,offer)
    rowState(bidder,'winner');assert(bidder.winnerBadge:IsVisible() and bidder.bg.desaturated)
    offer.id='next';offer.s='bidding';offer.selected=nil;offer.w=''
    ui.RefreshLootView(card,offer)
    rowState(bidder,'odd');assert(not bidder.winnerBadge:IsShown() and not bidder.bg.desaturated)
    bidder.bg.SetDesaturated=nil
    a.Group.ActiveOffer=activeOffer;card:Hide()
    click(ui.standingsTab)
    tabs(ui.standingsTab)
    assert(ui.bossPanel:IsVisible() and ui.tablePanel:IsVisible())

    local names={Guild='Guild',Loot='Loot',History='History',Tools='Study',Export='Study',Import='Study',Settings='Walnut'}
    local editors={Tools=a.ToolsUI.output,Export=ui.exportEdit,Import=ui.importEdit,Settings=ui.helpEdit}
    for _,id in ipairs({'Guild','Loot','History','Consumables','Tools','Export','Import','Settings','Raid'}) do
        click(ui.nav[id])
        assert(ui.view==id and ui.nav[id].active and ui.pages[id]:IsVisible(),id)
        for other,page in pairs(ui.pages) do assert(page:IsVisible()==(other==id),other) end
        local page=ui.pages[id]
        if editors[id] then textScroll(editors[id]) end
        if id=='Guild' or id=='Loot' or id=='Consumables' then headings(page) end
        if id=='Guild' then
            click(ui.guildHeaders[5]);assert(ui.guildSort=='ep' and ui.guildDescending)
            click(ui.guildHeaders[5]);assert(not ui.guildDescending)
            -- Force an overflow even when the simulated guild has no linked accounts.
            local bar,original=ui.guildSlider,ui.guildList
            ui.guildList={}
            for i=1,#ui.guildRows+2 do
                ui.guildList[i]={main='Player '..i,primary={},characters={},alts={},rank='Member',ep=1,gp=1,pr=1}
            end
            ui.PaintGuild()
            rowState(ui.guildRows[1],'odd');rowState(ui.guildRows[2],'even')
            local first=ui.guildRows[1]
            first.scripts.OnEnter(first)
            assert(ui.hoverTip:IsOwned(first) and ui.hoverTip:GetText()=='Player 1')
            bar.scripts.OnValueChanged(bar,1)
            assert(ui.guildOffset==1 and ui.guildRows[1].data==ui.guildList[2])
            assert(ui.hoverTip:GetText()=='Player 2')
            bar.scripts.OnMouseWheel(bar,1)
            assert(ui.guildOffset==0 and bar.val==0)
            assert(ui.hoverTip:GetText()=='Player 1')
            first.scripts.OnLeave(first)
            ui.guildList=original;ui.PaintGuild()
        elseif id=='Loot' then
            -- Show the recorded charge, without mixing in today's class quote.
            local row=ui.lootRows[1]
            row.database=a.Data();row.itemLink=offer.i;row:Show()
            row.entry={time=a.Compat.Now(),item=offer.i,delta=13,lootSession='old'}
            local sessions,snapshot=a.Loot.Sessions,a.Group.Snapshot
            a.Loot.Sessions=function() return {old={id='old',item=offer.i}} end
            a.Group.Snapshot=function() return offer end
            row.scripts.OnEnter(row)
            local text=ui.hoverTip:GetText()
            assert(text:find('13 GP',1,true) and not text:find('Redoubt: MS',1,true),text)
            click(row)
            assert(not ui.hoverTip:IsShown() and page.detail.card.itemTip~=card.itemTip)
            itemTooltip(page.detail.card)
            local archived=page.detail.card
            for _,case in ipairs({{'main',0,'Casual Raider'},{'alt',0,'Alt'},
                {'main',1,'Newbie'},{'main',5,'Carry'},{'main',2,'Member'}}) do
                offer.r[1][4],offer.r[1][5]=case[1],case[2]
                ui.RefreshLootView(archived,offer)
                assert(archived.rows[1].cells[5]:GetText()==case[3])
            end
            page.detail:Hide();row:Hide();row.entry=nil
            a.Loot.Sessions,a.Group.Snapshot=sessions,snapshot
        elseif id=='History' then
            local original=ui.historyList
            ui.historyList={{folderID='m',month=true},{folderID='r'},{text='EP'},{text='GP'}}
            ui.PaintHistory()
            rowState(ui.historyBands[1],'month');rowState(ui.historyBands[2],'folder')
            rowState(ui.historyBands[3],'odd');rowState(ui.historyBands[4],'even')
            local band=ui.historyBands[3]
            ui.historyList[3].item=offer.i;ui.PaintHistory()
            band.scripts.OnEnter(band)
            assert(ui.hoverTip.link==offer.i and ui.hoverTip:NumLines()==8)
            ui.historyList[3].item=nil;ui.PaintHistory()
            assert(not ui.hoverTip:IsShown())
            ui.historyList[1]={text='Event'}
            ui.PaintHistory();rowState(ui.historyBands[1],'odd')
            ui.historyList=original;ui.PaintHistory()
        elseif id=='Consumables' then
            local cell
            for _,f in ipairs(frames) do
                if f.item and f.item.link and f.scripts.OnEnter and f:IsVisible() then cell=f;break end
            end
            assert(cell,'No consumable for hover test')
            local original=cell.item
            cell.item={link='item:16868',itemID=16868}
            cell.scripts.OnEnter(cell)
            assert(ui.hoverTip:IsOwned(cell) and ui.hoverTip.link==cell.item.link)
            cell.item={link='spell:123'}
            cell.scripts.OnEnter(cell)
            assert(ui.hoverTip.link=='spell:123' and ui.hoverTip:NumLines()==8)
            cell.scripts.OnHide(cell);assert(not ui.hoverTip:IsShown())
            cell.item=original
            for _,menu in ipairs(page.menus) do
                assert(menu.dialogSkin.kind=='menu')
                local _,trigger=menu:GetPoint()
                click(trigger);assert(menu:IsVisible())
                surface(menu.dialogSkin.center,'Walnut')
                click(trigger);assert(not menu:IsShown())
            end
            local size=page.iconSize
            size.scripts.OnValueChanged(size,48)
            assert(a.BuffAlert.IconSize()==48)
            click(page.resetIcons)
            assert(size.val==a.BuffAlert.IconSize() and size.val~=48)
        elseif id=='Tools' then
            local t=a.ToolsUI
            click(t.tabs.ready)
            assert(t.tabs.ready.active and t.panels.ready:IsVisible())
            surface(t.tabs.ready.bg,'History');surface(t.tabs.invite.bg,'Standings')
            click(t.tabs.invite)
            assert(not t.tabs.ready.active and t.invToggle:IsVisible())
            surface(t.tabs.invite.bg,'History');surface(t.tabs.ready.bg,'Standings')
        end
        if id=='Raid' then surface(ui.tablePanel.contentSkin.center,'Standings')
        elseif id=='Consumables' then surface(page.surface,'Consumes')
        else surface(page.contentSkin.center,names[id]) end
    end
    click(ui.startButton);click(ui.instancePicker.choices[1])
    local d=a.Data()
    local id,before=assert(d.activeRaid),#d.ledger
    click(ui.breakButton)
    assert(ui.breakGrid.dialogSkin.kind=='menu' and ui.breakGrid:IsVisible())
    click(ui.breakPicker)
    click(ui.bossRows[1]);click(dialogPanel(ui.bossPicker,true).close)
    ui.Attendance();click(dialogPanel(ui.attendancePicker,true).close)
    click(ui.endButton);click(ui.dialog.cancel)
    assert(not ui.breakPicker:IsShown() and not ui.bossPicker:IsShown() and not ui.attendancePicker:IsShown())
    assert(d.activeRaid==id and #d.ledger==before,'Dismissing a raid dialog recorded an action')
    controls()

    local toc=assert(io.open('RedoubtRaidTool/RedoubtRaidTool.toc'))
    local version=toc:read('*a'):match('## Version: ([^%s]+)')
    toc:close()
    assert(version==a.version and ui.sidebarFooter:IsVisible())
    for _,f in ipairs(frames) do
        if f.parent==ui.sidebarFooter and f:IsVisible() and f:GetText()==version then
            local _,_,y=f:GetPoint()
            assert(y<=0 and -y+f:GetHeight()<=ui.sidebarFooter:GetHeight())
            print('PASS: Cozy artwork, private hover and embedded tooltips, dialogs, warnings, menus, raid pickers, tabs, row selection and reuse, winner reset, history, sorting, sidebar, buttons, sliders and text editors')
            return
        end
    end
    error('Missing sidebar version '..version)
end
