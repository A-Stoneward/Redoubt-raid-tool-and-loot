-- RRT_PREVIOUS=../released101/RedoubtRaidTool texlua tests/raid20.lua release102
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link)
 local e,d,L,R=a.env,a.Data(),a.Loot,a.Rules
 local cfg=a.Model.Copy(R.Get(d))
 assert(R.OSFactor(cfg)==.25 and R.OSFactor({})==.25)
 for _,f in ipairs({-1,1.1,math.huge}) do cfg.osFactor=f;assert(not pcall(R.Save,d,cfg)) end
 cfg.osFactor=.5
 assert(not pcall(chars[2].Rules.Save,chars[2].Data(),cfg))
 local ranged=R.OfferPrices(d,{item='item:200',quality=4,itemLevel=100,equipLoc='INVTYPE_RANGED'})
 assert(R.BidQuote(ranged.HUNTER,.25).cost==50 and R.BidQuote(ranged.WARRIOR,.25).cost==5)
 for id,gp in pairs({[18422]=8,[279030]=8,[999901]=0}) do
    local item='item:'..id
    local q=R.Quote(d,{item=item,quality=4,itemLevel=1,equipLoc=''},'WARRIOR')
    local discounted=R.BidQuote(q,.25);R.ValidateQuote(discounted,gp,item)
    assert(discounted.msCost==q.cost)
 end
 a.Model.MainPoints(d,main[2],'ep',500,'priority test',names[1],clock());a.Sync.Commit(d)
 local function start(n,os)
    e.C_Item.GetItemGUID=function()return 'Item-1-ABC'..n end
    local s=L.Start(link,0,1)
    local warning=chat[#chat][2]
    assert(warning:find('75 GP MS / '..os..' GP OS',1,true) and warning:find('+ for MS, os for OS',1,true))
    wait('offer '..n,function()return all(function(c,i)
        if i>20 then return #c.Group.TabSessions()==0 end
        local o=c.Group.ActiveOffer()
        return o and o.sid==s.id and c.Group.SupportsOS(o)
    end)end,6)
    return s
 end
 local function close(s)
    ticks(math.max(0,s.endsAt-clock()+.2));s=d.lootSessions[s.id];L.Finish(s);return s
 end
 local function confirm(s,i,gp)
    assert(s.choice and s.choice.character==names[i] and s.choice.quote.cost==gp)
    local p=main[i];local before=d.players[p].gp
    assert(L.Confirm(s) and not L.Confirm(s));assert(s.gp==gp)
    wait('guild award '..gp..' GP',function()return all(function(c)
        local db=c.Data();local v=(db.lootSessions or {})[s.id]
        if not v or v.eventID~=s.eventID or db.players[p].gp~=before+gp or v.gp~=gp then return end
        local found=0
        for _,r in ipairs(c.Drops.AwardHistory(db)) do
            if r.lootSession==s.id and r.id==s.eventID and r.character==names[i] and r.delta==gp then found=found+1 end
        end
        return found==1 and v.quote.osFactor==s.quote.osFactor
    end)end)
 end
 wait('prio synced',function()return all(function(c)return c.Data().players[main[2]].ep==d.players[main[2]].ep end)end)
 local s=start(1,19)
 for _,os in ipairs({true,false}) do
    local c=chars[os and 2 or 3]
    c.Group.SendBid(c.Group.ActiveOffer(),os)
    local msg=chat[#chat];assert(msg[2]==(os and 'os' or '+') and msg[3]=='RAID')
    for j=1,20 do chars[j].Loot.Bid(msg[2],names[msg[1]]) end
 end
 wait('MS above higher PR OS',function()return all(function(c,i)
    if i>20 then return true end
    local o=c.Group.ActiveOffer()
    return o and o.os and o.os[names[2]] and #o.r==2 and o.r[1][1]==names[3] and o.r[1][3]<o.r[2][3]
 end)end,9)
 s=close(s)
 assert(s.choice.character==names[3] and not pcall(L.Assign,s,names[2]))
 local msChoice=s.choice
 s.choice={character=names[2],main=main[2],quote=R.BidQuote(s.prices.ALL,.25)}
 assert(not pcall(L.Confirm,s) and not s.eventID,'cannot confirm OS over MS')
 s.choice=msChoice
 confirm(s,3,75)
 s=start(2,19);local id=s.id
 L.Bid('os',names[2]);L.Bid('+',names[2]);assert(not s.osBids)
 L.Bid(' OS ',names[2]);L.Bid('+',names[3]);L.Bid('-',names[3])
 L.Bid('os',names[18]);L.Bid('+',names[19]);assert(not s.bids[names[18]] and not s.osBids[names[18]])
 L.Bid('-',names[19]);assert(not s.bids[names[19]])
 L.Bid('os',names[4]);assert(s.osBids[names[2]] and #s.bidSnapshot==2)
 R.Save(d,cfg)
 wait('guild factor 0.5',function()return all(function(c)
    local db=c.Data();return db.rules and db.rules.osFactor==.5
 end)end)
 s=close(s);assert(s.osFactor==.25 and s.choice.character==names[2])
 L.Assign(s,names[4]);assert(s.choice.quote.cost==19 and s.prices.ALL.cost==75)
 L.Assign(s,names[2]);confirm(s,2,19)
 local receipt=a.Backup.Read(a.Backup.Create(d,{},'Guild',clock())).database
 receipt.lootSessions[id].osFactor=.5;assert(not pcall(a.Backup.Create,receipt,{},'Guild',clock()))
 L.Undo(s,'offspec undo test')
 wait('OS undo',function()return all(function(c)
    local db=c.Data();return db.lootSessions[id].undoEvent and db.players[main[2]].gp==50
 end)end)
 s=start(3,38);local last=s.id
 local candidate=L.Candidate;local delayed=true
 L.Candidate=function(db,name,...)
    if delayed and name==names[2] then return nil end
    return candidate(db,name,...)
 end
 L.Bid('os',names[2]);assert(s.waitingBids[names[2]] and s.osBids[names[2]])
 s=close(s);assert(s.status=='review')
 delayed=false;assert(L.ResolveBids(s) and s.osBids[names[2]]);L.Candidate=candidate
 L.Assign(s,names[2]);confirm(s,2,38)
 cfg.osFactor=0;R.Save(d,cfg)
 s=start(4,0);L.Bid('os',names[4]);s=close(s);confirm(s,4,0)
 a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d)
 wait('guild fingerprints',function()
    local root=a.FullHistory.ReadyRoot()
    return root and all(function(c)return c.FullHistory.ReadyRoot()==root and c.Data().raids[rid].finish end)
 end,140)
 local new=make(23);new.SyncRaid=nil;chars[23]=new;new.Sync.RefreshHistory()
 wait('new member full sync',function()
    return not new.HistorySync.run and new.FullHistory.ReadyRoot() and new.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot()
 end,240)
 local p=new.Data()
 assert(p.lootSessions[last].quote.osFactor==.5 and p.players[main[2]].gp==88 and p.players[main[3]].gp==125)
 assert(p.lootSessions[id].status=='undone' and p.rules.osFactor==0 and p.players[main[4]].gp==50)
 print('PASS: spec priority, switching, withdrawal, shared alts, frozen charge, undo, zero, pending identities, replay')
end
