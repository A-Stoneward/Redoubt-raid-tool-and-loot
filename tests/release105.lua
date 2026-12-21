-- Run with texlua tests/raid20.lua release105
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link,ranks)
 local d,L,S,M=a.Data(),a.Loot,a.Sync,a.Model
 local function denied(fn,reason,...)
    local ok,err=pcall(fn,...)
    assert(not ok and tostring(err):find(reason,1,true),tostring(err or 'unexpected success'))
 end
 ranks[2]='Alt'
 for i,ep in ipairs({40,40,60,900}) do
    M.MainPoints(d,main[i],'ep',ep,'Prio',names[1],clock());S.Commit(d)
 end
 wait('prio synced',function()return all(function(c)return c.Data().players[main[4]].ep==900 end)end)
 for _,c in ipairs(chars) do c.Compat.InvalidateRoster() end
 local s=L.Start(link,0,1)
 wait('open',function()return all(function(c,i)return i>20 or c.Group.ActiveOffer() end)end)
 for _,i in ipairs({4,1,3,2}) do for j=1,20 do chars[j].Loot.Bid(i==4 and 'os' or '+',names[i]) end end
 local function ordered(rows)
    for n,i in ipairs({3,2,1,4}) do if not rows[n] or rows[n][1]~=names[i] then return false end end
    return rows[2][4]=='alt' and rows[1][3]>rows[2][3] and rows[2][3]==rows[3][3]
 end
 wait('MS, Prio, name, OS',function()return all(function(c,i)
    if i>20 then return #c.Group.TabSessions()==0 end
    local o=c.Group.ActiveOffer()
    return o and ordered(o.r)
 end)end,12)
 ticks(math.max(0,s.endsAt-clock()+.2));s=d.lootSessions[s.id];L.Finish(s)
 assert(ordered(s.finalBids) and s.choice.character==names[3])
 L.Assign(s,names[2]);assert(L.Confirm(s))
 wait('manual winner',function() return all(function(c)
    local row=(c.Data().lootSessions or {})[s.id]
    return row and row.winner==names[2] and row.eventID and ordered(row.finalBids)
 end)end)
 local function note(i,v)
    main[i]=v
    S.PublishNotes(d,{[a.Compat.RosterNameKey(names[i])]={main=v}})
 end
 local P=a.Profiles
 denied(P.Preview,'linked',main[2])
 local former=main[2];note(2,false)
 denied(P.Preview,'active raid',former)
 M.EndRaid(d,names[1],clock());S.Commit(d)
 denied(P.Preview,'outstanding loot',former)
 local function agree()
    local root=a.FullHistory.ReadyRoot()
    return root and all(function(c)return c.FullHistory.ReadyRoot()==root end)
 end
 wait('closed raid',agree,120)
 local key=main[3];note(3,false)
 local empty='Former';d.players[empty]={name=empty,rank='Member',ep=0,gp=50}
 S.Dirty(d);S.Commit(d)
 wait('profile setup',agree,120)
 local old=M.Copy(chars[22].db)
 local preview=P.Preview(key)
 assert(preview.action=='archive' and preview.ep==60 and preview.records>0 and preview.characters[1]==names[3])
 denied(chars[5].Sync.ChangeProfile,'require Guild',preview)
 ranks[1]='Member';denied(S.ChangeProfile,'require Guild',preview);ranks[1]='Officer'
 main[3]=key;denied(S.ChangeProfile,'Officer Notes',preview);main[3]=false
 local get=a.env.GetGuildRosterInfo
 a.env.GetGuildRosterInfo=function(i) if i~=5 then return get(i) end end
 denied(S.ChangeProfile,'complete guild roster',preview)
 a.env.GetGuildRosterInfo=get
 M.MainPoints(d,key,'ep',5,'changed after preview',names[1],clock());S.Commit(d)
 denied(S.ChangeProfile,'profile changed',preview)
 S.ChangeProfile(P.Preview(key))
 assert(P.Preview(empty).action=='remove');S.ChangeProfile(P.Preview(empty))
 local function retired(db)
    return db.retired and db.retired[key] and db.retired[empty] and not db.players[empty] and db.players[key].ep==65
 end
 wait('archive and purge',function()return agree() and all(function(c)return retired(c.Data())end)end,120)
 assert(retired(a.Backup.Read(a.Backup.Create(d,{},'Guild',clock())).database))
 assert(retired(a.Journal.Project(S.store.entries)))
 assert(#M.Standings(d,{names[3]})==0)
 assert(#M.AccountRows(d,a.GuildMembers(),'all',key,true)==0)
 assert(M.AccountRows(d,a.GuildMembers(),'unlinked',key,true)[1].archived)
 assert(not pcall(M.MainPoints,d,key,'ep',10,'blocked',names[1],clock()))
 -- A 1.0.4 client accepts and relays the decisions but cannot project them.
 local prior=os.getenv('RRT_PREVIOUS')
 if prior then
    local legacy=M.Copy(a.db);local db=legacy.profiles.Guild
    db.retired=nil;db.players[empty]=M.Copy(old.profiles.Guild.players[empty])
    local prev=make(22,prior..'/',legacy)
    prev.Sync.Flush()
    while not prev.HistoryFingerprint.View() do prev.HistoryFingerprint.Work() end
    prev.Sync.frame:OnEvent('PLAYER_LOGOUT')
    assert(prev.Sync.store.startup and not prev.Data().retired)
    local upgraded=make(22,nil,M.Copy(prev.db))
    assert(retired(upgraded.Data()),'pre-1.0.5 cache lost archive')
 end
 chars[5].Sync.frame:OnEvent('PLAYER_LOGOUT')
 local copy=make(5,nil,M.Copy(chars[5].db));copy.SyncRaid=nil;chars[5]=copy;assert(retired(copy.Data()) and copy.Sync.startupMode=='cached')
 for _,i in ipairs({22,23}) do
    local new=make(i,nil,i==22 and old or nil);new.SyncRaid=nil;chars[i]=new;new.Sync.RefreshHistory()
    wait('full recovery '..i,function()
        return not new.HistorySync.run and agree() and retired(new.Data())
    end,250)
 end
 M.Decay(d,names[1],clock());S.Commit(d)
 assert(d.players[key].ep==65)
 note(3,key);a.SyncRaid();assert(not L.Candidate(d,names[3]))
 S.ChangeProfile(P.Preview(key))
 wait('restore after rejoin',function()return agree() and all(function(c)
    local db=c.Data();return not db.retired[key] and db.players[key].ep==65 and not db.players[empty]
 end)end,180)
 assert(#M.Standings(d,{names[3]})==1 and a.Journal.Project(S.store.entries).players[key].ep==65)
 note(2,empty);a.SyncRaid()
 assert(not d.players[empty] and #M.AccountRows(d,a.GuildMembers(),'unlinked',empty,true)==1)
 S.ChangeProfile(P.Preview(empty))
 wait('return with removed ID',function()return agree() and all(function(c)
    local db=c.Data();return not db.retired and db.players[empty] and db.players[empty].gp==50 and db.players[empty].ep==0
 end)end,120)
 assert(a.Journal.Equal(a.Journal.Project(S.store.entries).players,d.players))
 print('PASS: spec / PR / character, manual winner, permissions, stale preview, reload, old and empty DB, archive, decay, restore')
end
