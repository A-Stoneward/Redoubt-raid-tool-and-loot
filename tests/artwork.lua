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
        assert(button:IsVisible() and button:IsEnabled())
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
    ui.Show('Raid')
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
    surface(ui.instancePicker.choices[1]:GetParent().skin.center,'Shell')
    click(ui.instancePicker.close)
    surface(ui.tablePanel.contentSkin.center,'Standings')
    tabs(ui.standingsTab);headings(ui.tablePanel)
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
    click(ui.dropTab)
    tabs(ui.dropTab);headings(ui.dropPanel)
    surface(ui.dropPanel.contentSkin.center,'Loot')
    click(ui.lootTab)
    tabs(ui.lootTab)
    surface(ui.lootTabPanel.bg,'Loot')
    assert(not ui.bossPanel:IsVisible() and not ui.tablePanel:IsVisible())
    -- The empty-session fixture normally hides the bidder table.
    local card=ui.lootTabPanel.card
    card:Show();headings(card.right);card:Hide()
    click(ui.standingsTab)
    tabs(ui.standingsTab)
    assert(ui.bossPanel:IsVisible() and ui.tablePanel:IsVisible())

    local names={Guild='Guild',Loot='Loot',History='History',Tools='Study',Export='Study',Import='Study',Settings='Walnut'}
    for _,id in ipairs({'Guild','Loot','History','Consumables','Tools','Export','Import','Settings','Raid'}) do
        click(ui.nav[id])
        assert(ui.view==id and ui.nav[id].active and ui.pages[id]:IsVisible(),id)
        for other,page in pairs(ui.pages) do assert(page:IsVisible()==(other==id),other) end
        local page=ui.pages[id]
        if id=='Guild' or id=='Loot' or id=='Consumables' then headings(page) end
        if id=='Guild' then
            click(ui.guildHeaders[5]);assert(ui.guildSort=='ep' and ui.guildDescending)
            click(ui.guildHeaders[5]);assert(not ui.guildDescending)
        end
        if id=='Raid' then surface(ui.tablePanel.contentSkin.center,'Standings')
        elseif id=='Consumables' then surface(page.surface,'Consumes')
        else surface(page.contentSkin.center,names[id]) end
    end

    local toc=assert(io.open('RedoubtRaidTool/RedoubtRaidTool.toc'))
    local version=toc:read('*a'):match('## Version: ([^%s]+)')
    toc:close()
    assert(version==a.version and ui.sidebarFooter:IsVisible())
    for _,f in ipairs(frames) do
        if f.parent==ui.sidebarFooter and f:IsVisible() and f:GetText()==version then
            local _,_,y=f:GetPoint()
            assert(y<=0 and -y+f:GetHeight()<=ui.sidebarFooter:GetHeight())
            print('PASS: ten artwork files, raid tab selection and hover, table headings, sorting, sidebar rail and version footer')
            return
        end
    end
    error('Missing sidebar version '..version)
end
