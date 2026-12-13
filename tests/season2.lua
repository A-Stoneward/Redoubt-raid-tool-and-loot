-- Run via RRT_PREVIOUS=path/to/0.9.8/RedoubtRaidTool texlua tests/raid20.lua season2
return function(chars,make,names,main,notes,roster,wait,clock,history)
 local old=chars[1];local copy=old.Model.Copy;local d=old.Data()
 assert(old.season==1 and #d.ledger>0 and next(d.raids) and next(d.lootSessions))
 d.rules=old.Rules.Defaults();d.rules.bidSeconds=27;old.Sync.Commit(d)
 wait('old rules replicated',function()return chars[2].Rules.BidSeconds(chars[2].Data())==27 end)
 local backup=old.Backup.Create(d,{},'Guild',clock())
 local legacy=old.Sync.lastEntry;local saved=copy(old.db)
 saved.profiles.Inactive=copy(d);saved.profiles.Guild.guildSync.baseline97={root='stale'}
 saved.ui.scale=.85;saved.preImportBackup={database=copy(d)}
 saved.localHistoryRecovery={Inactive={season=1}};saved.groupRuns={old=true}
 saved.pendingLocalHistoryClear={profile='Guild',season=1}
 saved.officerTools={deaths={old=true},profiles={Guild={tradeIgnored={old=true},
   standby={list={'Previous'},auto=false,pct=61,awarded={old=true},byRaid={old=true}}}}}
 local function load(i,db)
    local c=make(i,nil,db);chars[i]=c;c.SyncRaid=nil
    assert(c.season==2 and c.Sync.prefix~=old.Sync.prefix and c.Group.prefix~=old.Group.prefix)
    return c
 end
 local a=load(1,saved);local b=load(2,copy(chars[2].db));local fresh=load(3)
 assert(not saved.preImportBackup and not (saved.groupRuns or {}).old and not saved.pendingLocalHistoryClear)
 assert(saved.ui.scale==.85 and not saved.localHistoryRecovery.Inactive)
 local st=saved.officerTools.profiles.Guild.standby
 assert(not st.auto and st.pct==61 and not st.byRaid and not st.list and not saved.officerTools.deaths)
 for _,p in ipairs({a.Data(),b.Data(),saved.profiles.Inactive}) do
    assert(p.season==2 and not p.activeRaid and not next(p.raids) and #p.ledger==0 and not next(p.lootSessions or {}))
    assert(not next(p.guildSync.entries) and not p.guildSync.baseline97 and p.guildSync.season==2)
    assert(p.rules.bidSeconds==27 and p.players[main[2]] and a.Journal.Equal(p.characters,d.characters))
    for _,v in pairs(p.players) do assert(v.ep==0 and v.gp==50) end
 end
 local function label(c,i)
    return c.Model.MemberMain(c.Data(),{name=names[i]},c.Sync.DisplayDirectory(c.Data()))
 end
 assert(label(b,2)==main[2] and label(b,20)==main[20] and not next(b.Sync.notes))
 assert(not next(fresh.Sync.store.entries) and not next(fresh.Data().players))
 assert(not pcall(a.Backup.Read,backup) and not a.Sync.FullPut(legacy) and not pcall(a.Sync.FullCheck,legacy))
 assert(not a.LocalHistory.Recovery(a.Data()) and not next(a.Sync.store.entries))
 local future=copy(saved);future.profiles.Inactive.season=3
 assert(not pcall(a.Model.OpenSeason,future) and future.profiles.Inactive.season==3)
 print('PASS: active + inactive profiles, clean install, settings, old backup and history isolation')
 local nd=a.Data();local updated=copy(notes)
 updated[a.Compat.RosterNameKey(names[20])].main=false
 updated[a.Compat.RosterNameKey(names[19])].main=main[17]
 a.Sync.PublishNotes(nd,updated);roster(a)
 a.Model.StartRaid(nd,'UBRS',names[1],clock());a.Sync.Commit(nd)
 local rid=assert(nd.activeRaid)
 wait('new raid and directory',function()
    return b.Data().raids[rid] and fresh.Data().raids[rid] and label(b,19)==main[17] and not label(b,20)
       and fresh.Model.MemberMain(fresh.Data(),{name=names[2]})==main[2]
 end)
 local e=a.Model.MainPoints(nd,main[2],'ep',7,'New season',names[1],clock());a.Sync.Commit(nd)
 a.Model.EndRaid(nd,names[1],clock());a.Sync.Commit(nd)
 local function valid(c)
    local p=c.Data();local v=p.players[main[2]]
    return v and v.ep==7 and v.gp==50 and p.rules and p.rules.bidSeconds==27 and history(c,e.id)==1
       and p.raids[rid] and p.raids[rid].finish and c.FullHistory.ReadyRoot()
       and c.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot()
 end
 wait('new history only',function()return valid(a) and valid(b) and valid(fresh) end,140)
 assert(not chars[23].Data().raids[rid] and history(chars[23],e.id)==0)
 for id,v in pairs(a.Sync.store.entries) do assert(v.body.season==2 and not old.Sync.store.entries[id]) end
 assert(a.Backup.Read(a.Backup.Create(nd,{},'Guild',clock())).database.players[main[2]].ep==7)
 local first=a.FullHistory.ReadyRoot()
 -- A later member receives only the compact directory before any history scan.
 local late=load(6)
 wait('directory without history',function()
    return late.MainDirectory.metrics and late.MainDirectory.metrics.applied>0
       and late.Model.MemberMain(late.Data(),{name=names[19]})==main[17]
 end)
 assert(not label(late,20) and not next(late.Sync.store.entries))
 for _,mode in ipairs({'login','full'}) do
    local c=load(mode=='login' and 4 or 5)
    if mode=='login' then c.HistorySync.World(true,false) else c.Sync.RefreshHistory() end
    wait('clean '..mode,function()return c.HistorySync.last and not c.HistorySync.run and valid(c) end,250)
    assert(not c.HistorySync.last:find('partial',1,true) and c.FullHistory.ReadyRoot()==first)
 end
 for _,reload in ipairs({true,false}) do
    a=load(1,copy(a.db));a.HistorySync.World(not reload,reload)
    assert(not reload or not a.HistorySync.loginWanted)
    wait(reload and 'reload' or 'relogin',function()
       return valid(a) and a.FullHistory.ReadyRoot()==first and (reload or a.HistorySync.last and not a.HistorySync.run)
    end,150)
 end
 print('PASS: Season 2 raid, main reassignment/removal, old client isolation, clean login/full sync, reload and relogin')
end
