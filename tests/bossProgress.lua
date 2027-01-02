-- texlua tests/raid20.lua bossprogress
return function(a,member,leader,clock,wait)
    local function mount(c)
        local output=c.Print
        assert(loadfile('RedoubtRaidTool/Core.lua','t',c.env))('RRT',c)
        c.Print=output
        local instances=c.Instances
        assert(loadfile('tests/ui96.lua'))()(c,nil,true)
        c.Instances=instances -- restore the actual presets after the legacy UI fixture
        for _,b in ipairs(c.UI.bossRows) do
            function b.icon:SetVertexColor(r,g,blue) self.brightness=math.max(r,g,blue) end
            function b.icon:SetDesaturated(v) self.gray=v end
        end
        c.UI.Show('Raid')
        return c.UI
    end
    local function hover(c,b)
        b.scripts.OnEnter(b)
        local tip=assert(c.UI.hoverTip)
        assert(tip~=c.env.GameTooltip and tip:IsVisible() and tip:IsOwned(b) and tip.ownerAnchor=='ANCHOR_LEFT')
        local text=tip:GetText()
        assert(text:find(b.boss,1,true),text)
        b.scripts.OnLeave(b)
        assert(not tip:IsShown())
        return text
    end
    local ui,other=mount(a),mount(member)
    local preset=a.Instances[1]
    assert(preset.name=='Hyjal Summit' and #preset.bosses==13)
    local d=a.Data()
    local id=a.Model.StartRaid(d,preset.name,leader,clock())
    wait('Hyjal joined',function()return member.Data().activeRaid==id end)
    ui.Refresh();other.Refresh()
    local rows,panel=ui.bossRows,ui.bossPanel
    local positions={}
    local function checkGrid()
        local lastX,lastY
        for i,name in ipairs(preset.bosses) do
            local b=rows[i]
            assert(b:IsVisible() and b.boss==name and b.w==64 and b.h==64,name)
            local file='Boss'..name:gsub('[ %-]',''):lower()..'.tga'
            assert(b.icon.texture:lower():find(('Media\\Bosses\\'..file):lower(),1,true),name)
            local _,x,y=b:GetPoint()
            assert(x>=0 and x+64<=panel.w and -y>=36 and -y+64<=panel.h,name)
            if (i-1)%5==0 then
                assert(not lastY or lastY-y>=64,name)
            else assert(y==lastY and x-lastX>=64,name) end
            lastX,lastY=x,y
            positions[i]=positions[i] or {x,y}
            assert(positions[i][1]==x and positions[i][2]==y,name)
        end
        assert(not rows[14]:IsShown() and not rows[15]:IsShown())
        assert(positions[11][1]==positions[2][1] and positions[13][1]==positions[4][1])
        assert(panel.maxOffset==0)
    end
    checkGrid()
    local b=rows[1]
    assert(b:IsEnabled() and not b.check:IsShown() and hover(a,b)==b.boss)
    assert(not other.bossRows[1]:IsEnabled() and hover(member,other.bossRows[1])==b.boss)
    local before=#d.ledger
    b.scripts.OnClick(b,'LeftButton')
    assert(ui.bossPicker:IsVisible() and ui.bossPicker.selectedBoss==b.boss and #d.ledger==before)
    local stamp=clock()
    ui.ConfirmBoss()
    assert(not ui.bossPicker:IsVisible() and d.raids[id].bosses[b.boss])
    wait('boss synchronized',function()return member.Data().raids[id].bosses[b.boss] end)
    checkGrid()
    for _,c in ipairs({a,member}) do
        local first=c.UI.bossRows[1]
        assert(not first:IsEnabled() and first.check:IsVisible() and first.icon.gray and first.icon.brightness<.6)
        assert(first.outline:IsVisible() and first.check.texture:find('ReadyCheck-Ready',1,true))
        local anchor,_,offset=first.check:GetPoint()
        assert(anchor=='CENTER' and offset<0 and first.check.w>=36)
        assert(c.UI.bossPanel.title:GetText()=='Boss Progress (1/13)')
        local text=hover(c,first)
        assert(text==first.boss..'\n'..os.date('%H:%M',stamp),text)
        local second=c.UI.bossRows[2]
        assert(hover(c,second)==second.boss)
    end
    b.scripts.OnClick(b,'LeftButton')
    assert(not ui.bossPicker:IsVisible(),'defeated boss reopened the award form')
    assert(rows[2]:IsEnabled() and not rows[2].check:IsShown())
    -- Custom entries must remain accessible beyond the three visible rows.
    for i=1,3 do a.Model.Boss(d,'Custom '..i,leader,clock()) end
    ui.RefreshRaid()
    panel.scripts.OnMouseWheel(panel,-1)
    local found=false
    for _,cell in ipairs(rows) do
        if cell.boss=='Custom 3' and cell:IsShown() and cell.check:IsShown() then found=true end
    end
    assert(found,'missing sixteenth boss')
    a.Model.EndRaid(d,leader,clock())
    wait('Hyjal closed',function()return not member.Data().activeRaid end)
    a.Model.StartRaid(d,a.Instances[2].name,leader,clock())
    ui.Refresh()
    assert(b.boss=='Onyxia' and b:IsVisible() and b:IsEnabled() and b.icon.texture:find('BossOnyxia',1,true))
    assert(not b.icon.gray and b.icon.brightness==1 and not b.check:IsShown())
    assert(panel.title:GetText()=='Boss Progress (0/1)')
    local _,left,top=b:GetPoint()
    assert(left+32==panel.w/2 and math.abs((-top+32)-(panel.h+32)/2)<=1)
    assert(not b.outline:IsShown() and not b.killTime and ui.bossOffset==0)
    local text=hover(a,b)
    assert(text=='Onyxia',text)
    for i=2,#rows do assert(not rows[i]:IsShown()) end
    print('PASS: Hyjal 5+5+3, fixed portraits, officer confirmation, member sync, tooltips, overflow and Onyxia reset')
end
