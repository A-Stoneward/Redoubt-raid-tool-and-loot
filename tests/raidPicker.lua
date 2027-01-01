-- texlua tests/raid20.lua raidpicker
return function(a,member,leader,clock,wait)
    local function mount(c)
        local output=c.Print
        assert(loadfile('RedoubtRaidTool/Core.lua','t',c.env))('RRT',c)
        c.Print=output
        local presets=c.Instances
        assert(loadfile('tests/ui96.lua'))()(c,nil,true)
        c.Instances=presets -- discard the legacy test fixture's UBRS preset
        c.UI.Show('Raid')
        return c.UI
    end
    local function click(button)
        button.scripts.OnClick(button,'LeftButton')
    end
    local ui,other=mount(a),mount(member)
    local d=a.Data()
    local before=#d.ledger
    assert(not ui.search and not ui.searchHint and not ui.instanceButton)
    assert(ui.guildSearch and ui.historySearch and ui.lootSearch)
    assert(ui.tablePanel:IsVisible() and ui.startButton:IsEnabled())
    local _,_,top=ui.tablePanel:GetPoint()
    assert(-top==ui.rosterTabs:GetHeight()+8)
    local _,_,first=ui.rows[1]:GetPoint()
    local _,_,footer=ui.rowFooter:GetPoint()
    local visible=math.floor((first-footer)/ui.rows[1]:GetHeight())
    assert(visible>0 and visible<20 and #ui.rows==visible and ui.pageSize==visible)
    local _,_,last=ui.rows[visible]:GetPoint()
    assert(-last+ui.rows[visible]:GetHeight()<=-footer and -footer<ui.tablePanel:GetHeight())
    assert(not other.startButton:IsEnabled())
    click(other.startButton)
    assert(not other.instancePicker or not other.instancePicker:IsShown())
    assert(not member.Data().activeRaid)

    click(ui.startButton)
    local picker=assert(ui.instancePicker)
    assert(picker:IsVisible() and #picker.choices==2 and not d.activeRaid and #d.ledger==before)
    local files={'RaidHyjalSummit.tga','RaidOnyxiasLair.tga'}
    for i,button in ipairs(picker.choices) do
        assert(button:IsVisible() and button:IsEnabled())
        assert(button.caption:GetText()==a.Instances[i].name)
        assert(button.icon:GetWidth()==button.icon:GetHeight() and button.icon:GetWidth()<=button:GetWidth())
        local path=button.icon.texture
        assert(path:find('Interface\\AddOns\\RedoubtRaidTool\\Media\\',1,true)==1 and
            path:sub(-#files[i])==files[i],path)
    end
    click(picker)
    assert(not picker:IsShown())
    click(picker.choices[1]) -- delayed click after cancellation
    assert(not d.activeRaid and #d.ledger==before)

    click(ui.startButton)
    click(picker.close)
    assert(not picker:IsShown() and not d.activeRaid and #d.ledger==before)

    click(ui.startButton)
    ui.Show('Guild')
    assert(not picker:IsShown())
    click(picker.choices[2])
    assert(not d.activeRaid and #d.ledger==before)
    ui.Show('Raid')
    -- Removing the first search field must not truncate profile cleanup.
    click(ui.startButton)
    local searches={ui.guildSearch,ui.lootSearch,ui.historySearch}
    for _,edit in ipairs(searches) do edit:SetText('previous guild') end
    ui.ProfileChanged()
    assert(not picker:IsShown())
    for _,edit in ipairs(searches) do assert(edit:GetText()=='') end
    click(picker.choices[1])
    assert(not d.activeRaid and #d.ledger==before)
    ui.Show('Raid')
    click(ui.startButton)
    local wasLeader=a.env.UnitIsGroupLeader
    a.env.UnitIsGroupLeader=function()return false end
    click(picker.choices[1])
    assert(not d.activeRaid and #d.ledger==before,'leadership lost during selection')
    a.env.UnitIsGroupLeader=wasLeader
    ui.Refresh()

    local function start(index,name)
        click(ui.startButton)
        assert(picker:IsVisible() and not d.activeRaid)
        click(picker.choices[index])
        local id=assert(d.activeRaid,a.msgs[#a.msgs] or 'missing raid')
        local raid=d.raids[id]
        assert(not picker:IsShown() and not ui.startButton:IsEnabled())
        assert(raid.name==name and raid.owner==leader and #raid.checkpoints==1)
        assert(#raid.latestSnapshot==20 and ui.rowCount==20)
        assert(ui.rows[visible]:IsVisible() and ui.rows[visible].row)
        ui.tablePanel.scripts.OnMouseWheel(ui.tablePanel,-20)
        assert(ui.offset==20-visible and ui.rowFooter:GetText()==(21-visible)..'-20 / 20 characters')
        ui.tablePanel.scripts.OnMouseWheel(ui.tablePanel,20)
        assert(ui.offset==0 and ui.rowFooter:GetText()=='1-'..visible..' / 20 characters')
        local after=#d.ledger
        click(picker.choices[3-index])
        click(ui.startButton)
        assert(not picker:IsShown() and id==d.activeRaid and after==#d.ledger)
        wait(name..' synchronized',function()
            local peer=member.Data()
            return peer.activeRaid==id and peer.raids[id] and #peer.raids[id].checkpoints==1
        end)
        assert(member.Data().raids[id].name==name)
        for _,c in ipairs({a,member}) do
            local bosses=c.Instances[index].bosses
            for i,b in ipairs(c.UI.bossRows) do
                assert(b:IsVisible()==(i<=#bosses) and b.boss==bosses[i],name)
            end
        end
        return id
    end
    local hyjal=start(1,'Hyjal Summit')
    assert(a.Safe(function()a.Model.EndRaid(d,leader,clock())end))
    wait('Hyjal closed',function()return not member.Data().activeRaid end)
    local onyxia=start(2,"Onyxia's Lair")
    assert(onyxia~=hyjal and d.raids[hyjal].finish)
    print('PASS: Standings, raid icons, cancellation, stale clicks, permissions, two starts, snapshots, boss grids and sync')
end
