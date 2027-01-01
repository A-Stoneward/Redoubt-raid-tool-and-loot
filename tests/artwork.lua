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

    ui.Show('Raid')
    surface(ui.frame.skin.center,'Shell')
    surface(ui.header.headerSkin.center,'Walnut')
    surface(ui.tablePanel.contentSkin.center,'Standings')
    for section,name in pairs({control='Control',bosses='Progress',attendance='Walnut'}) do
        surface(ui.utilitySections[section].contentSkin.center,name)
    end
    click(ui.buffTab)
    surface(ui.buffPanel.contentSkin.center,'Consumes')
    click(ui.dropTab)
    surface(ui.dropPanel.contentSkin.center,'Loot')
    click(ui.lootTab)
    surface(ui.lootTabPanel.bg,'Loot')
    assert(not ui.bossPanel:IsVisible() and not ui.tablePanel:IsVisible())
    click(ui.standingsTab)
    assert(ui.bossPanel:IsVisible() and ui.tablePanel:IsVisible())

    local names={Guild='Guild',Loot='Loot',History='History',Tools='Study',Export='Study',Import='Study',Settings='Walnut'}
    for _,id in ipairs({'Guild','Loot','History','Consumables','Tools','Export','Import','Settings','Raid'}) do
        click(ui.nav[id])
        assert(ui.view==id and ui.nav[id].active and ui.pages[id]:IsVisible(),id)
        for other,page in pairs(ui.pages) do assert(page:IsVisible()==(other==id),other) end
        local page=ui.pages[id]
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
            print('PASS: ten artwork files, nine pages, raid tabs, utility panels and version footer')
            return
        end
    end
    error('Missing sidebar version '..version)
end
