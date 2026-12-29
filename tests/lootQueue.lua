return function(a,chars,names,main,rid,clock,ticks,wait,all,link,history,inject)
    local g=a.Group
    local original=a.env.SendAddonMessage
    local rejected,untilOpen,repair,duplicate,missing=0,0,0,0,0
    local repairAllowed
    local acceptedAt,firstLoss,awards={}, {}, {}
    local budget,last=10,0
    local chunkID,lostPart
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
    for n=1,5 do
        repairAllowed=false
        local winner=2+n%3
        a.env.C_Item.GetItemGUID=function() return 'Item-1-STRESS'..n end
        untilOpen=a.env.GetTime()+3
        local s=a.Loot.Start(link,0,1)
        assert(s.waitingOpen)
        local id=string.format('%.0f',s.id)
        wait('visible on all 20 clients',function()
            for i=1,20 do local o=chars[i].Group.ActiveOffer();if not o or o.sid~=s.id then return end end
            return true
        end,14)
        assert(s.startedAt==acceptedAt[id] and s.endsAt==acceptedAt[id]+a.Rules.BidSeconds(a.Data()))
        local category=({'+','sit','os','pvp','sit'})[n]
        if n<4 then a.Loot.Bid('pvp',names[8]) end
        if n<=2 then a.Loot.Bid('os',names[9]) end
        if n==1 then a.Loot.Bid('sit',names[10]) end
        a.Loot.Bid(category,names[winner])
        assert(a.Loot.Ranked(s)[1].character==names[winner])
        local base=(s.prices.ALL or s.prices.WARRIOR).cost
        local factor=({['+']=1,sit=.25,os=.1,pvp=.1})[category]
        local expected=math.floor(base*factor+.5)
        ticks(s.endsAt-clock()+.2)
        a.Loot.Finish(s);a.Loot.Assign(s,names[winner]);a.Loot.Confirm(s)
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
    assert(lostPart and repair>0 and duplicate>0 and missing>0 and rejected>0)
    print('PASS: 5 awards, 20 raid views, 23 ledgers; rejected, lost results, recovery requests, duplicates:',rejected,missing,repair,duplicate)
end
