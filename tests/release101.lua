-- texlua tests/raid20.lua release101; optionally point RRT_PREVIOUS at 1.0.0.
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make)
 local e,d,R=a.env,a.Data(),a.Rules
 local groups={{'HUNTER','MAGE','DRUID'},{'PALADIN','ROGUE','PRIEST'},{'WARRIOR','SHAMAN','WARLOCK'}}
 for _,def in ipairs({{279024,'chest',36},{279028,'shoulders',27},{279031,'head',36},
                      {279034,'hands',27},{279037,'legs',36},{279040,'feet',21}}) do
    for j,classes in ipairs(groups) do
        local key='item:'..(def[1]+j-1)
        local quotes=R.OfferPrices(d,{item=key,quality=3,itemLevel=1,equipLoc=''})
        local count=0;for _ in pairs(quotes) do count=count+1 end;assert(count==3)
        for _,class in ipairs(classes) do
            local q=quotes[class]
            assert(q and q.cost==def[3] and q.slot==def[2] and q.itemLevel==65 and q.quality==4,key)
            R.ValidateQuote(q,q.cost,key,class)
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
    if change then R.Save(d,cfg) end
    a.Loot.Bid('+',names[2]);ticks(math.max(0,s.endsAt-clock()+.2))
    a.Loot.Finish(s);a.Loot.Assign(s,names[2]);a.Loot.Confirm(s)
    assert(s.eventID and s.gp==gp and s.quote.rule==rule and not a.Loot.Confirm(s))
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
 local zero=award(999900,0,'unpriced',true)
 award(999901,0,'unpriced')
 local token=award(279030,27,'tier1')
 local first=award(18422,30,'onyxia',false,true)
 local second=award(18423,45,'onyxia')
 a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d)
 wait('same guild fingerprint',function()
    local root=a.FullHistory.ReadyRoot()
    return root and all(function(c)return c.FullHistory.ReadyRoot()==root and c.Data().rules.onyxiaGP==45 end)
 end,140)
 local function check(db)
    local s=db.lootSessions
    assert(s[zero].gp==0 and s[token].gp==27 and s[first].gp==30 and s[second].gp==45)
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
