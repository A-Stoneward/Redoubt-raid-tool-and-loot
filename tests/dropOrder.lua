-- texlua tests/raid20.lua droporder
return function(a,member,rid,clock)
    local cold,quotes=true,0
    local items={
        {200,'INVTYPE_RANGED'},     -- 200 Hunter, 20 Warrior
        {16868,'INVTYPE_SHOULDER',2},
        {202,'INVTYPE_HAND'},       -- same price as shoulders, newer
        {279024,''},                -- tier chest
        {18422,''},                 -- Head of Onyxia
        {205,''},                    -- unpriced
        {206,'INVTYPE_2HWEAPON'},   -- cold, then 240
    }
    local function mount(c)
        local d=c.Data()
        local raid=d.raids[rid]
        raid.drops={}
        for i,v in ipairs(items) do
            raid.drops[i]={item='item:'..v[1],quality=4,quantity=v[3] or 1,source='Trash',
                sourceGUID='Creature-0-1-2-3-12345-0000000'..i,time=clock()+i,mlCapture=true}
        end
        c.env.GetItemInfo=function(ref)
            local id=c.Compat.Item(ref)
            if cold and id=='item:206' then return end
            for _,v in ipairs(items) do
                if id=='item:'..v[1] then
                    return id,'|cffa335ee|H'..id..'|h[Test]|h|r',4,100,60,'','',1,v[2],1,0,2,2
                end
            end
        end
        local offer=c.Rules.OfferPrices
        c.Rules.OfferPrices=function(...) quotes=quotes+1;return offer(...) end
        assert(loadfile('tests/ui96.lua'))()(c,rid,true)
        c.Safe=function(fn)fn();return true end
        local u=c.UI
        u.Show('Raid')
        u.dropTab.scripts.OnClick()
        assert(u.dropCount.txt:find('highest MS GP first',1,true))
        return u
    end
    local function check(u,expected)
        assert(u.dropTotal==#expected)
        for i,id in ipairs(expected) do
            local e=u.dropRows[i].entry
            assert(e and e.item=='item:'..id,'unexpected drop at '..i..' '..tostring(e and e.item))
        end
    end
    local d=a.Data()
    local u=mount(a)
    check(u,{200,202,16868,16868,279024,18422,205,206})
    local before=quotes
    u.RefreshDrop()
    assert(quotes==before and before==6,'warm quotes recomputed')
    local function preview(tip,ms,os)
        local _,count=tip:GetText():gsub('Redoubt: MS ','')
        assert(count==1 and tip:GetText():find('Redoubt: MS '..ms..' GP / OS '..os..' GP',1,true),tip:GetText())
    end
    local first=u.dropRows[1]
    first.scripts.OnEnter(first)
    local tip=assert(u.hoverTip)
    assert(tip~=a.env.GameTooltip and tip:IsOwned(first) and tip.link=='item:200')
    preview(tip,20,2)
    -- If the client has not populated the tooltip yet, use the row's label
    -- rather than displaying a price with no item name.
    tip.SetHyperlink=function(self) self:ClearLines() end
    first.scripts.OnEnter(first)
    assert(tip:GetText():find(first.itemName or 'Loading…',1,true))
    assert(not tip:GetText():find('Redoubt: MS ',1,true))
    tip.SetHyperlink=nil
    cold=false
    u.RefreshDrop()
    local order={206,200,202,16868,16868,279024,18422,205}
    check(u,order)
    assert(tip.link=='item:206' and quotes==before+1)
    preview(tip,240,24)
    first.scripts.OnLeave(first);assert(not tip:IsShown())
    member.env.UnitClass=function()return 'Hunter','HUNTER',3 end
    local other=mount(member)
    check(other,order)
    assert(other.dropRows[1].entry.readOnly)
    local ranged=other.dropRows[2]
    ranged.scripts.OnEnter(ranged);preview(other.hoverTip,200,20)
    ranged.scripts.OnLeave(ranged)
    -- Sort the entire raid before taking the visible rows.
    local n=#other.dropRows
    member.Data().raids[rid].drops[7].quantity=n+1
    other.RefreshDrop()
    assert(other.dropTotal==n+8 and other.dropRows[n].entry.unit==n)
    other.dropSlider.scripts.OnValueChanged(other.dropSlider,8)
    assert(other.dropRows[n-7].entry.unit==n+1 and other.dropRows[n-6].entry.item=='item:200')
    assert(other.dropRows[n].entry.item=='item:205')
    local chronological=a.Drops.List(d)
    assert(chronological[1].item=='item:206' and chronological[2].item=='item:205')
    local rules=a.Rules.Defaults()
    rules.onyxiaGP=350
    d.rules=rules
    u.RefreshDrop()
    check(u,{18422,206,200,202,16868,16868,279024,205})
    local rows=u.dropRows
    local original=d.raids[rid].drops[2]
    for i=5,6 do
        local e=rows[i].entry
        assert(e.record==original and e.order==2 and e.unit==i-4)
        a.Drops.CheckSelection(d,e)
    end
    rows[6].bank.scripts.OnClick()
    assert(rows[6].entry.competition=='banked' and not rows[5].entry.competition)
    rows[4].disenchant.scripts.OnClick()
    assert(rows[4].entry.competition=='disenchanted' and rows[4].entry.item=='item:202')
    rows[5].startLoot.scripts.OnClick()
    local s=assert(a.Loot.Active(d))
    assert(s.item=='item:16868' and s.dropKey==a.Drops.RowKey(original,2) and s.dropUnit==1)
    print('PASS: descending MS GP, class prices, ties, cache, late data, settings, physical copies and actions')
end
