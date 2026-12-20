-- RRT_PREVIOUS=../redoubt-1.0.2/RedoubtRaidTool texlua tests/raid20.lua startup103
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link)
 local d,M,S=a.Data(),a.Model,a.Sync
 local session=a.Loot.Start(link,0,1)
 a.Loot.Bid('+',names[2]);ticks(16)
 session=d.lootSessions[session.id];a.Loot.Finish(session)
 assert(a.Loot.Confirm(session))
 M.EndRaid(d,names[1],clock());S.Commit(d);ticks(10)
 local count=tonumber(os.getenv('ROWS')) or 10000
 while #d.ledger<count do
    M.MainPoints(d,main[2],'ep',1,'benchmark',names[1],clock())
    S.Commit(d)
    if #d.ledger%100==0 then S.jobs={};S.queue={} end
 end
 local P=a.HistoryFingerprint
 while not P.View() do P.Work() end
 print('events',#d.ledger,'transactions',P.View().n)
 local function logout(c)
    c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    if not c.Sync.store.startup then
        local state=c.Journal.State(c.Data())
        for k,v in pairs(state) do if not c.Journal.Equal(v,c.Sync.canonical[k]) then print('mismatch',k) end end
        error('no clean receipt: '..tostring(c.msgs[#c.msgs]))
    end
 end
 logout(a)
 local copy=M.Copy(a.db)
 local previous=os.getenv('RRT_PREVIOUS')
 local function bench(label,mode,path)
    local times={}
    for i=1,3 do
        local db=M.Copy(copy)
        if mode=='replay' then db.profiles.Guild.guildSync.startup=nil end
        collectgarbage()
        local start=os.clock()
        local c=make(1,path,db)
        times[i]=(os.clock()-start)*1000
        assert(c.Sync.startupMode==mode,c.Sync.startupMode)
        assert(c.HistoryFingerprint.View().root==P.View().root)
        assert(c.Journal.Equal(c.Data().players,d.players))
        assert(c.Journal.Equal(c.Data().raids,d.raids))
        assert(c.Journal.Equal(c.Data().lootSessions,d.lootSessions))
        assert(c.Journal.Equal(c.Data().ledger,d.ledger))
        if mode=='cached' then logout(c) end
    end
    table.sort(times)
    print(('%s: median %.2f ms (%.2f - %.2f)'):format(label,times[2],times[1],times[3]))
 end
 if previous then bench('1.0.2',nil,previous..'/') end
 bench(a.version..' replay','replay');bench(a.version..' cached','cached')
 for _,change in ipairs({
    function(db)db.players[main[2]].ep=11 end,
    function(db)db.guildSync.needsProjection=true end,
    function(db)db.guildSync.startup.profile='other' end,
    function(db)db.guildSync.startup.root='bad' end,
    function(db)db.guildSync.startup.format=0 end,
 }) do
    local db=M.Copy(copy);change(db.profiles.Guild)
    local c=make(1,nil,db);assert(c.Sync.startupMode=='replay' and c.Data().players[main[2]].ep==d.players[main[2]].ep)
 end
 print('PASS startup, loot, raid, balances, fingerprint, interrupted projection and damaged receipts')
end
