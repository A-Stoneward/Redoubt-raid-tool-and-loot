-- texlua tests/raid20.lua guildranks
-- Set RRT_PREVIOUS to the 1.1.17 addon directory to include one older receiver.
return function(a,chars,names,main,ranks,clock,ticks,wait,all,link,history)
    local m,d=a.Model,a.Data()
    ranks[2],ranks[3],ranks[4]='Casual Raider','Raider','Member'
    ranks[5],ranks[6],ranks[7]='Alt','Carry','Newbie'
    ranks[18],ranks[19]='Casual Raider','Officer Alt' -- share one account
    ranks[21],ranks[22],ranks[23]='Officer','Casual Raider','Newbie'
    ticks(1)
    assert(m.GuildRole('  CASUAL raider ')=='main' and not chars[2].Access.CanEdit())
    assert(m.GuildRole('Officer Alt')=='alt' and chars[19].Access.CanEdit())
    assert(a.Access.CanEdit() and a.Compat.WriterRank('Guild Master'))
    for _,i in ipairs({6,7}) do
        assert(m.GuildRole(ranks[i])=='unknown' and not chars[i].Access.CanEdit())
        local candidate,err=a.Loot.Candidate(d,names[i])
        assert(not candidate and err=='Unknown guild rank: '..ranks[i])
    end
    local guild=a.GuildMembers()
    local rows=m.GuildRows(d,{guild[4],guild[2],guild[3]})
    for i,role in ipairs({'Raider','Casual Raider','Member'}) do
        assert(rows[i].rank==role and rows[i].mainCharacter.rank==role)
    end
    local account=m.GuildRows(d,{guild[19],guild[18]})
    assert(#account==1 and account[1].mainCharacter.character==names[18])
    assert(#account[1].alts==1 and account[1].alts[1].character==names[19])
    local invite=a.Invites.GuildRaiders()
    assert(#invite==2 and invite[1]==names[21] and invite[2]==names[22])
    ranks[23]='Carry'
    assert(#a.Invites.GuildRaiders()==2)

    -- Same category: a Casual Raider with higher Prio wins over a Raider.
    m.MainPoints(d,main[2],'ep',50,'Priority test',names[1],clock())
    a.Sync.Commit(d)
    wait('priority synchronized',function()
        return all(function(c) return c.Data().players[main[2]].ep==50 end)
    end)
    local s=a.Loot.Start(link,0,1)
    wait('auction opened',function() return not s.waitingOpen end)
    for _,i in ipairs({3,5,4,2}) do a.Loot.Bid('ms',names[i]);assert(s.bids[names[i]]) end
    ticks(s.endsAt-clock()+.2)
    a.Loot.Finish(s)
    assert(a.Loot.Selection(s)==names[2])
    local expected={[names[2]]='Casual Raider',[names[3]]='Raider',[names[4]]='Member',[names[5]]='Alt'}
    local function verify(bids)
        assert(#bids==4 and bids[1][1]==names[2])
        local seen={}
        for _,r in ipairs(bids) do
            assert(not seen[r[1]] and expected[r[1]] and m.BidRankName(r[4],r[5])==expected[r[1]])
            seen[r[1]]=true
        end
    end
    verify(s.finalBids)
    wait('bid rows on all raid clients',function()
        for i=1,20 do
            local o=chars[i].Group.TabSessions()[1]
            if not o or o.s~='pending' or o.sid~=s.id then return end
            verify(o.r)
        end
        return true
    end,30)
    a.Loot.Confirm(s)
    assert(s.gp>0 and s.winner==names[2] and not a.Loot.Confirm(s))
    wait('all 23 ledgers agree',function()
        return all(function(c)
            local db=c.Data()
            local copy=(db.lootSessions or {})[s.id]
            if not copy or copy.eventID~=s.eventID or history(c,s.eventID)~=1 then return end
            assert(db.players[main[2]].gp==50+s.gp)
            verify(copy.finalBids)
            return true
        end)
    end,90)
    local raw=a.Backup.Create(a.Data(),{},'Guild',clock())
    for _,c in ipairs({a,chars[20]}) do
        local db=c.Backup.Read(raw).database
        verify(db.lootSessions[s.id].finalBids)
    end
    print('PASS: guild ranks, alt grouping, invites, permissions, bids, GP, sync and backup')
end
