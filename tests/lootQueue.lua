return function(a,chars,names,main,chat,clock,ticks,wait,all,link,history,inject)
    local g=a.Group
    local original=a.env.SendAddonMessage
    local rejected,untilOpen,repair,duplicate,missing=0,0,0,0,0
    local repairAllowed
    local acceptedAt,firstLoss,awards={}, {}, {}
    local budget,last=10,0
    local chunkID,lostPart
    local db=a.Data()
    local rules=a.Rules.Defaults()
    rules.minorFactor=nil
    assert(a.Rules.BidFactor(rules,'minor')==.2,'Legacy settings must use 20% for Minor Upgrade')
    rules.minorFactor=1.1
    assert(not pcall(a.Rules.Save,db,rules),'Invalid minor factor accepted')
    -- Give player 8 better Prio than all the other bidders.
    a.Model.MainPoints(db,main[8],'ep',50,'Priority test',names[1],clock())
    a.Sync.Commit(db)
    wait('priority synchronized',function()
        return all(function(c)return c.Data().players[main[8]].ep==50 end)
    end)
    a.env.SendAddonMessage=function(pre,msg,ch,to)
        if pre==g.prefix then
            local t=a.env.GetTime()
            budget=math.min(10,budget+t-last);last=t
            if msg:match('^O7|') and t<untilOpen or budget<1 then rejected=rejected+1;return false end
            budget=budget-1
            local id=msg:match('^O7|[^|]+|(%d+)')
            if id then acceptedAt[id]=acceptedAt[id] or clock() end
            local stream,n,total=msg:match('^D|([^|]+)|(%d+)|(%d+)')
            if total and tonumber(total)>35 then chunkID=stream end
        end
        return original(pre,msg,ch,to)
    end
    inject(function(from,j,pre,msg)
        if pre==g.prefix then
            if from==1 and j==4 and msg:match('^O7|') then
                local id=msg:match('^O7|[^|]+|(%d+)')
                if not firstLoss[id] then firstLoss[id]=true;return true end
            elseif from==1 and j==3 and msg:match('^F7|') then
                if not repairAllowed then missing=missing+1;return true end
            elseif from==3 and j==1 and msg:match('^W7|') then
                repairAllowed=true;repair=repair+1
            elseif from==1 and j==5 and msg:match('^F7|') then
                chars[j].Group.Receive(pre,msg,'RAID',names[1]);duplicate=duplicate+1
            elseif from==1 and j==3 and pre~=nil and chunkID and not lostPart and msg:find('D|'..chunkID..'|3|',1,true)==1 then
                lostPart=true;return true
            end
        elseif j==3 and pre==a.Sync.prefix and not repairAllowed then
            return true
        end
    end)
    local big=false
    local accept=chars[3].Group.Accept
    chars[3].Group.Accept=function(p,...)
        if p.t=='test-page' and #p.value==8000 then big=true;return end
        return accept(p,...)
    end
    g.SendDropPacket({t='test-page',value=string.rep('x',8000)},'drop-stress-large')
    for n=1,75 do g.SendDropPacket({t='test',value=n},'drop-stress-'..n) end
    local totals={}
    local cases={
        {category='ms',factor=1,winner=3,lower='sit'},
        {category='sit',factor=.25,winner=4,lower='minor'},
        {category='minor',factor=.2,winner=8,lower='os'},
        {category='os',factor=.1,winner=3,lower='pvp'},
        {category='pvp',factor=.1,winner=4},
        {category='minor',factor=.4,winner=8,lower='os'},
    }
    for n,case in ipairs(cases) do
        repairAllowed=false
        local winner=case.winner
        a.env.C_Item.GetItemGUID=function() return 'Item-1-STRESS'..n end
        untilOpen=a.env.GetTime()+3
        local s=a.Loot.Start(link,0,1)
        assert(s.waitingOpen)
        local id=string.format('%.0f',s.id)
        wait('visible on all 20 clients',function()
            for i=1,20 do local o=chars[i].Group.ActiveOffer();if not o or o.sid~=s.id then return end end
            return true
        end,14)
        for i=1,20 do
            local o=chars[i].Group.ActiveOffer()
            if chars[i].Loot.BidKinds then
                assert(o.sitFactor==s.sitFactor and o.minorFactor==s.minorFactor and o.pvpFactor==s.pvpFactor,
                    'Missing price on first visible offer')
            end
        end
        assert(s.startedAt==acceptedAt[id] and s.endsAt==acceptedAt[id]+a.Rules.BidSeconds(a.Data()))
        local lower=winner==8 and 9 or 8
        if case.lower then a.Loot.Bid(case.lower,names[lower]) end
        if case.category=='minor' then
            assert(s.minorFactor==case.factor)
            g.SendBid(g.ActiveOffer(),'minor')
            assert(chat[#chat][2]=='minor' and chat[#chat][3]=='RAID')
            a.Loot.Bid('minor',names[2])
            assert(a.Loot.BidKinds(s)[names[2]]=='minor')
            a.Loot.Bid('os',names[2])
            assert(a.Loot.BidKind(s,names[2])==true)
            a.Loot.Bid('minor',names[2])
            a.Loot.Bid('ms',names[2])
            assert(s.bids[names[2]] and not a.Loot.BidKind(s,names[2]))
            a.Loot.Bid('minor',names[2])
            a.Loot.Bid('-',names[2])
            assert(not s.bids[names[2]])
            a.Loot.Bid(' MINOR ',names[2])
            if n==3 then
                -- The changed setting applies only to the next offer.
                rules.minorFactor=.4
                a.Rules.Save(db,rules)
            end
        end
        a.Loot.Bid(case.category,names[winner])
        a.Loot.Bid('+',names[winner])
        assert(a.Loot.Ranked(s)[1].character==names[winner])
        local base=(s.prices.ALL or s.prices.WARRIOR).cost
        local expected=math.floor(base*case.factor+.5)
        ticks(s.endsAt-clock()+.2)
        a.Loot.Finish(s)
        local selected,_,quote=a.Loot.Selection(s)
        assert(selected==names[winner] and quote.cost==expected)
        if case.lower then assert(not pcall(a.Loot.Assign,s,names[lower])) end
        if case.category=='minor' then
            wait('minor selection visible',function()
                for i=1,20 do
                    local offer=chars[i].Group.TabSessions()[1]
                    if not offer or offer.sid~=s.id or offer.s~='pending' or offer.selected~=selected then return end
                    if chars[i].Loot.BidKinds then
                        assert(offer.kinds[names[8]]=='minor' and offer.kinds[names[2]]=='minor')
                        assert(offer.pickGP==expected)
                    end
                end
                return true
            end,30)
        end
        repairAllowed=false
        a.Loot.Confirm(s)
        assert(not a.Loot.Confirm(s),'Duplicate confirmation accepted')
        assert(s.eventID and s.gp==expected and s.gp>0)
        awards[n]={s.id,s.eventID,winner,s.gp}
        totals[winner]=(totals[winner] or 50)+s.gp
        wait('recovered winner',function()
            for i=1,20 do
                local seen=false
                for _,v in ipairs(chars[i].Group.TabSessions()) do
                    if v.sid==s.id and v.s=='awarded' and v.w==names[winner] and v.gp==s.gp then seen=true end
                end
                if not seen then return end
            end
            return true
        end,40)
    end
    repairAllowed=true
    chars[3].Sync.RefreshHistory()
    wait('all 23 ledgers agree',function()
        return all(function(c)
            for _,x in ipairs(awards) do
                local s=(c.Data().lootSessions or {})[x[1]]
                if not s or s.eventID~=x[2] or s.winner~=names[x[3]] or s.gp~=x[4] or history(c,x[2])~=1 then return end
            end
            for i,value in pairs(totals) do if c.Data().players[main[i]].gp~=value then return end end
            return true
        end)
    end,220)
    wait('long transfer recovered',function()return big end,220)
    local raw=a.Backup.Create(a.Data(),{},'Guild',clock())
    local imported=a.Backup.Read(raw)
    for i,award in ipairs(awards) do
        local copy=imported.database.lootSessions[award[1]]
        assert(copy.gp==award[4] and copy.winner==names[award[3]])
        if cases[i].category=='minor' then
            assert(a.Loot.BidKinds(copy)[copy.winner]=='minor' and copy.minorFactor==cases[i].factor)
        end
    end
    -- Original OS receipts predate both the category map and Minor Upgrade.
    local legacy=imported.database.lootSessions[awards[4][1]]
    legacy.minorFactor=nil;legacy.bidKinds=nil
    assert(a.Backup.Read(a.Backup.Encode(imported)).database.lootSessions[legacy.id].gp==awards[4][4])
    imported.database.lootSessions[awards[3][1]].minorFactor=.4
    assert(not pcall(a.Backup.Read,a.Backup.Encode(imported)),'Tampered Minor Upgrade receipt accepted')
    assert(lostPart and repair>0 and duplicate>0 and missing>0 and rejected>0)
    print('PASS: 6 awards, 20 raid views, 23 ledgers; rejected, lost results, recovery requests, duplicates:',rejected,missing,repair,duplicate)
end
