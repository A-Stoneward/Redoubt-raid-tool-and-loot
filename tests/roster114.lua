-- texlua tests/raid20.lua roster114
-- Exercise real Core roster events, including the loot timer between awards.
return function(make,names,main,ranks,clock,advance,link)
    local a=make(1)
    local output=a.Print
    assert(loadfile('RedoubtRaidTool/Core.lua','t',a.env))('RRT',a)
    a.Print=output
    local d,s,m,j,l=a.Data(),a.Sync,a.Model,a.Journal,a.Loot
    local function refresh()
        advance(2)
        s.frame:OnEvent('GUILD_ROSTER_UPDATE')
        a.eventFrame:OnEvent('GUILD_ROSTER_UPDATE')
        a.eventFrame:OnUpdate(.4)
        s.Flush()
        assert(not j.Delta(d,s.meta,s.count))
    end
    local function row(i)
        for _,r in ipairs(m.RaidRows(d,a.currentRaidMembers)) do
            if r.character==names[i] then return r end
        end
        error('Missing live raider '..names[i])
    end
    refresh()
    assert(not next(d.players) and not next(s.store.entries))
    assert(row(2).player==main[2] and row(2).ep==0 and row(2).gp==m.MIN_GP)
    assert(a.Safe(function() a.StartRaid('UBRS') end))
    local old=main[2]
    m.MainPoints(d,old,'ep',31,'old account',names[1],clock());s.Commit(d)
    main[5]=''
    refresh()
    local item=l.Start(link,0,1)
    l.Bid('minor',names[5])
    assert(item.waitingBids[names[5]])
    local base,last=j.State(d),s.lastEntry
    main[2]='Changed Main'
    refresh();l.Tick();s.Flush()
    assert(j.Equal(base,j.State(d)) and last==s.lastEntry)
    assert(row(2).player==main[2] and row(2).ep==0 and not d.players[main[2]])
    assert(a.Standby.Resolve(d,names[2])==main[2])
    main[2]=''
    refresh()
    assert(row(2).pending and not a.Standby.Resolve(d,names[2]))
    assert(j.Equal(base,j.State(d)) and last==s.lastEntry)
    main[2],main[5]='Changed Main','New Bidder'
    refresh();l.Tick();s.Flush()
    assert(item.bids[names[5]] and not item.waitingBids)
    assert(l.BidKind(item,names[5])=='minor')
    assert(d.characters[names[5]]==main[5] and d.players[main[5]])
    assert(d.characters[names[2]]==old and not d.players[main[2]])
    advance(17);l.Finish(item);assert(l.Confirm(item))
    assert(d.players[main[5]].gp>m.MIN_GP and d.players[old].gp==m.MIN_GP)
    main[2]='Progress Recipient'
    refresh()
    assert(a.Command('progress 7'))
    assert(d.players[main[2]].ep==7 and d.players[old].ep==31)
    main[2]='Boss Recipient'
    refresh()
    assert(a.Command('boss Warder'))
    assert(d.players[main[2]].ep>0 and d.players[old].ep==31)
    assert(a.Backup.Read(a.Backup.Create(d,{},'Guild',clock())))
    print('PASS: passive roster, standby, delayed bidder, loot, progress and boss after Main changes')
end
