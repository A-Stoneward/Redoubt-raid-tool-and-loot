-- texlua tests/raid20.lua release101; optionally point RRT_PREVIOUS at 1.0.0.
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make)
 local e,d,R=a.env,a.Data(),a.Rules
 local groups={{'HUNTER','MAGE','DRUID'},{'PALADIN','ROGUE','PRIEST'},{'WARRIOR','SHAMAN','WARLOCK'}}
 local guild={rules=a.Model.Copy(R.Get(d))}
 guild.rules.referenceIlvl,guild.rules.referenceGP=70,50
 local expected={head=50,shoulders=38,hands=38,feet=30,chest=53,legs=53}
 for _,def in ipairs({{279024,'chest',44},{279028,'shoulders',31},{279031,'head',41},
                      {279034,'hands',31},{279037,'legs',44},{279040,'feet',25}}) do
    for j,classes in ipairs(groups) do
        local key='item:'..(def[1]+j-1)
        local quotes=R.OfferPrices(d,{item=key,quality=3,itemLevel=1,equipLoc=''})
        local prices=R.OfferPrices(guild,{item=key,quality=4,itemLevel=65,equipLoc=''})
        local count=0;for _ in pairs(quotes) do count=count+1 end;assert(count==3)
        for _,class in ipairs(classes) do
            local gp=expected[def[2]]
            assert(prices[class].cost==gp,key..' at ilvl 70 / 50 GP')
            R.ValidateQuote(prices[class],gp,key,class)
            local q=quotes[class]
            assert(q and q.cost==def[3] and q.slot==def[2] and q.itemLevel==((q.slot=='legs' or q.slot=='chest') and 72 or 70) and q.quality==4,key)
            R.ValidateQuote(q,q.cost,key,class)
            local old=a.Model.Copy(q);old.tierReward=nil;old.rule='tier1';old.itemLevel=65
            old.cost=R.Calculate(65,old.referenceIlvl,old.slotFactor,old.quality,old.qualityFactor,old.referenceGP)
            R.ValidateQuote(old,old.cost,key,class)
            if def[2]=='shoulders' then assert(old.cost==27 and q.cost==31) end
            local tampered=a.Model.Copy(q);tampered.itemLevel=71
            tampered.cost=R.Calculate(71,100,q.slotFactor,4)
            assert(not pcall(R.ValidateQuote,tampered,tampered.cost,key,class))
            local peer=chars[22].Rules
            if chars[22].version=='1.0.3' then
                local frozen=peer.Quote(chars[22].Data(),{item=key,quality=4,itemLevel=70},class)
                assert(frozen.cost==old.cost);R.ValidateQuote(frozen,frozen.cost,key,class)
                peer.ValidateQuote(q,q.cost,key,class)
                peer.ValidateQuote(prices[class],gp,key,class)
            end
        end
    end
 end
 local cfg=a.Model.Copy(R.Get(d))
 cfg.onyxiaGP=-1;assert(not pcall(R.Save,d,cfg))
 cfg.onyxiaGP=45;assert(not pcall(chars[2].Rules.Save,chars[2].Data(),cfg))
 local relic=R.OfferPrices(d,{item='item:100',quality=4,itemLevel=100,equipLoc='INVTYPE_RELIC'})
 assert(relic.PALADIN.cost==20 and not relic.WARRIOR and not relic.ALL)
 local ranged=R.OfferPrices(d,{item='item:200',quality=4,itemLevel=100,equipLoc='INVTYPE_RANGED'})
 assert(ranged.HUNTER.cost==200 and ranged.WARRIOR.cost==20)
 print('PASS: 18 T1 tokens, eligible classes, slot costs, ranged/relic prices, officer rights')
 local total=d.players[main[2]].gp
 local function award(id,gp,rule,drop,change)
    local key='item:'..id
    local link='|cffa335ee|Hitem:'..id..':0:0:0|h[Simulation '..id..']|h|r'
    e.C_Item.GetItemGUID=function()return 'Item-1-'..id end
    e.C_Container.GetContainerItemInfo=function(b,s)if b==0 and s==1 then return {stackCount=1,hyperlink=link,isLocked=false} end end
    e.GetItemInfo=function()end
    assert(not pcall(a.Loot.Start,link,0,1),'cold item data')
    e.GetItemInfo=function()return 'Simulation '..id,link,4,65,60,'Quest','',1,'',1,0,12,0 end
    local s
    if drop then
        e.GetLootSlotLink=function()return link end
        a.Drops.Scan()
        for _,row in ipairs(a.Drops.List(d)) do if row.item==key then s=a.Loot.StartDrop(row);break end end
    else s=a.Loot.Start(link,0,1) end
    assert(s and chat[#chat][2]:find(' / '..gp..' GP',1,true),'announcement '..key)
    local sid=s.id
    wait('open '..id..' / '..gp..' GP',function()return all(function(c,i)
        local v=(c.Data().lootSessions or {})[sid]
        return v and v.status=='bidding' and c.Rules.PriceText(v.prices)==gp..' GP' and
            ((i>20 and #c.Group.TabSessions()==0) or (i<=20 and (c.Group.TabSessions()[1] or {}).sid==sid))
    end)end)
    if id==279030 or id==279026 then
        local tip={lines={},callbacks={}}
        function tip:HookScript(k,f) self.callbacks[k]=f end
        function tip:AddLine(line) self.lines[#self.lines+1]=line end
        function tip:GetItem()return 'Simulation',link end
        e.GameTooltip=tip;a.ItemPrice.Init();tip.callbacks.OnTooltipSetItem(tip)
        assert(tip.lines[1]==(id==279030 and 'Redoubt: MS 38 GP / OS 10 GP' or 'Redoubt: MS 53 GP / OS 13 GP'))
    end
    if change then R.Save(d,cfg) end
    a.Loot.Bid('+',names[2]);ticks(math.max(0,s.endsAt-clock()+.2))
    a.Loot.Finish(s);a.Loot.Assign(s,names[2]);a.Loot.Confirm(s)
    assert(s.eventID and s.gp==gp and (s.quote.tierReward and 'tier1' or s.quote.rule)==rule and not a.Loot.Confirm(s))
    total=total+gp
    wait('award '..id..' / '..gp..' GP',function()return all(function(c)
        local db=c.Data();local v=db.lootSessions[sid]
        if not v or v.eventID~=s.eventID or db.players[main[2]].gp~=total then return end
        local n=0
        for _,r in ipairs(c.Drops.AwardHistory(db)) do
            if r.lootSession==sid and r.id==s.eventID and r.character==names[2] and r.delta==gp then n=n+1 end
        end
        return n==1
    end)end)
    return sid
 end
 -- Replay an actual old-format receipt alongside newly priced awards.
 local orig=R.Quote
 if chars[22].version=='1.0.3' then
    R.Quote=chars[22].Rules.Quote
    award(279036,27,'tier1')
    R.Quote=orig
 end
 local zero=award(999900,0,'unpriced',true)
 award(999901,0,'unpriced')
 R.Save(d,guild.rules)
 local token=award(279030,38,'tier1')
 local chest=award(279026,53,'tier1')
 local first=award(18422,30,'onyxia',false,true)
 local second=award(18423,45,'onyxia')
 a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d)
 wait('same guild fingerprint',function()
    local root=a.FullHistory.ReadyRoot()
    return root and all(function(c)return c.FullHistory.ReadyRoot()==root and c.Data().rules.onyxiaGP==45 end)
 end,140)
 local function check(db)
    local s=db.lootSessions
    assert(s[zero].gp==0 and s[token].gp==38 and s[chest].gp==53 and s[first].gp==30 and s[second].gp==45)
    assert(db.players[main[2]].gp==total and db.rules.onyxiaGP==45)
 end
 check(a.Backup.Read(a.Backup.Create(d,{},'Guild',clock())).database)
 local new=make(23);new.SyncRaid=nil;chars[23]=new;new.Sync.RefreshHistory()
 wait('new member full sync',function()
    return not new.HistorySync.run and new.FullHistory.ReadyRoot() and new.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot()
 end,240)
 check(new.Data())
 print('PASS: 20 raiders, 3 observers, 0 GP drop/bag awards, T1, both heads, frozen price, backup and full replay')
end
