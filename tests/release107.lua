-- texlua tests/raid20.lua release107
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link)
    local d,L=a.Data(),a.Loot
    local function scanner(c)
        local e,t=c.env,c.TradeWindow
        local n={bags=0,tips=0}
        local slots=e.C_Container.GetContainerNumSlots
        e.C_Container.GetContainerNumSlots=function(b)n.bags=n.bags+1;return slots(b)end
        e.C_TooltipInfo={GetBagItem=function()
            n.tips=n.tips+1
            return {lines={{leftText='You may trade this item with players that were also eligible to loot this item for the next 14 min.'}}}
        end}
        t.Init()
        n.run=function()
            t.frame:OnEvent('BAG_UPDATE_DELAYED')
            t.frame:OnUpdate(61)
            for i=1,10 do t.frame:OnUpdate(.05) end
        end
        n.run()
        return n
    end
    local observer=scanner(chars[21])
    assert(observer.bags==0 and observer.tips==0)
    local ml=scanner(a)
    assert(ml.bags==5 and ml.tips==1 and #a.TradeWindow.items==1 and next(a.TradeWindow.warned))
    local ep=chars[15].Data().players[main[5]]
    ep.ep=900
    for _,c in ipairs(chars) do c.Loot.Init() end
    local s=L.Start(link,0,1)
    wait('open',function()return all(function(c,i)return i>20 or c.Group.ActiveOffer() end)end)
    local before=d.players[main[4]].gp
    local function bid(msg,n,skip)
        for i=1,20 do
            local c=chars[i]
            if i~=skip then
                local previous=#c.Group.queue
                c.Loot.frame:OnEvent(n==1 and 'CHAT_MSG_RAID_LEADER' or 'CHAT_MSG_RAID',msg,names[n])
                assert(#c.Group.queue==previous,'bid generated a new packet')
            end
        end
    end
    bid('os',4);bid('+',4);bid('+',1);bid('+',3,16);bid('os',2);bid('+',5);bid('-',1,17)
    assert(#a.Group.ActiveOffer().r==4 and not s.osBids[names[4]])
    assert(#chars[16].Group.ActiveOffer().r==3)
    assert(#chars[17].Group.ActiveOffer().r==5)
    assert(chars[15].Group.ActiveOffer().r[1][1]==names[5])
    ep.ep=d.players[main[5]].ep
    ticks(2)
    assert(#chars[16].Group.ActiveOffer().r==3,'baseline or bid update overwrote preview')
    local db=a.Model.Copy(chars[20].db)
    chars[20]=make(20,nil,db);chars[20].Loot.Init()
    wait('reload',function()return chars[20].Group.ActiveOffer() end,8)
    ticks(math.max(0,s.endsAt-clock()+.2));s=d.lootSessions[s.id]
    bid('+',6);assert(not s.bids[names[6]])
    L.Finish(s)
    local packed
    for _,q in ipairs(a.Group.queue) do if q.raw:sub(1,3)=='L7|' then packed=#q.raw end end
    assert(packed,'close should use packed format')
    print('close bytes',packed)
    wait('all ranks corrected',function()return all(function(c,i)
        local tab=c.Group.TabSessions()
        if i>20 then return #tab==0 end
        local o=tab[1]
        return o and o.s=='pending' and c.Journal.Equal(o.r,s.finalBids) and o.os and o.os[names[2]] and o.w==''
    end)end,10)
    assert(all(function(c)return c.Data().players[main[4]].gp==before end))
    assert(s.choice.character~=names[4])
    L.Assign(s,names[4]);assert(L.Confirm(s) and not L.Confirm(s))
    wait('single manual award',function()return all(function(c)
        local v=(c.Data().lootSessions or {})[s.id]
        local count=0
        for _,e in ipairs(c.Data().ledger) do if e.id==s.eventID then count=count+1 end end
        return count==1 and v and v.winner==names[4] and c.Data().players[main[4]].gp==before+s.gp
    end)end)
    a.Model.EndRaid(d,names[1],clock());a.Sync.Commit(d)
    local scans=ml.bags;ml.run();assert(ml.bags==scans and ml.tips==1)
    print('PASS: trade scope, chat, missed switch/withdrawal, stale PR, reload, authoritative close, GP once')
end
