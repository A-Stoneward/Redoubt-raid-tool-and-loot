-- texlua tests/raid20.lua startup114
-- Set RRT_PREVIOUS to an extracted 1.0.13 addon directory to test an upgrade.
return function(make,names,main,clock,advance,link,previous)
 local source=make(1,previous and previous..'/')
 local M,S,L=source.Model,source.Sync,source.Loot
 local d=source.Data()
 local function ready(c)
    for _=1,10000 do
       local v=c.HistoryFingerprint.View()
       if v then return v end
       c.HistoryFingerprint.Work()
    end
    error('local fingerprint stalled')
 end
 local function save(c)
    c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    assert(c.Sync.store.startup,c.Sync.lastError or 'missing clean logout')
    return M.Copy(c.db)
 end
 local notes={}
 for i,name in ipairs(names) do notes[source.Compat.RosterNameKey(name)]={main=main[i]} end
 S.PublishNotes(d,notes);source.SyncRaid();S.Commit(d)
 -- High numeric item keys and non-terminating priority ratios exercise
 -- both forms of precision data written by 1.0.13.
 source.db.journalIDs=source.db.journalIDs or {}
 source.db.journalIDs[source.Compat.UnitGUID('player')]=1000
 M.MainPoints(d,main[2],'ep',3,'test',names[1],clock());S.Commit(d)
 M.MainPoints(d,main[2],'gp',3,'test',names[1],clock());S.Commit(d)
 M.StartRaid(d,'UBRS',names[1],clock());source.SyncRaid()
 for i=1,12 do
    source.env.C_Item.GetItemGUID=function()return 'Item-1-'..string.format('%08x',i) end
    local s=L.Start(link,0,1)
    L.Bid(L.BidKinds and 'ms' or '+',names[2]);advance(17)
    L.Finish(s);assert(L.Confirm(s))
    while source.Group.WaitResult() do source.Group.PumpResult() end
    S.Flush()
 end
 M.EndRaid(d,names[1],clock());S.Commit(d)
 M.Decay(d,names[1],clock());S.Commit(d)
 local root=assert(ready(source).root)
 local saved=save(source)
 local store=saved.profiles.Guild.guildSync
 local function rounded(t)
    for k,v in pairs(t) do
       if type(v)=='table' then rounded(v)
       elseif type(v)=='number' and v%1~=0 then t[k]=tonumber(('%.14g'):format(v)) end
    end
 end
 local rawID
 for id,entry in pairs(store.entries) do
    if entry.body.op.loot then
       if not previous then
          -- Exercise conversion even when a previous checkout is unavailable.
          local patch=source.Backup.Encode(entry.body)
          store.exactNumbers[id]=patch
          store.startup.precision[id]=source.Startup.PrecisionTag(patch)
       end
       local copy=M.Copy(entry);rounded(copy)
       if not source.Journal.Equal(copy,entry) then rawID=id end
    end
 end
 assert(rawID,'fixture lacks a truncated bid')
 local decayID=S.lastEntry.id
 assert(type(store.exactNumbers[rawID])=='string' and type(store.exactNumbers[decayID])=='table')
 local function start(db,reload)
    rounded(db)
    local checks={ready=0,guesses=0,hashes=0,full=0}
    local c=make(1,nil,db,function(_,_,_,a)
       local r,x=a.JournalStorage,a.HistoryHash
       local ready,test,hash=r.Ready,r.test,x.Hash
       if ready then r.Ready=function(...)
          checks.ready=checks.ready+1
          return ready(...)
       end end
       if test then r.test=function(...)
          checks.guesses=checks.guesses+1
          return test(...)
       end end
       local full=a.Sync.FullCheck
       a.Sync.FullCheck=function(e,...)
          if store.entries[e.id] then checks.full=checks.full+1 end
          return full(e,...)
       end
       x.Hash=function(v)
          local id=hash(v)
          if store.entries[id] then checks.hashes=checks.hashes+1 end
          return id
       end
    end)
    c.SyncRaid=nil
    c.Sync.frame:OnEvent('PLAYER_LOGIN')
    c.HistorySync.World(not reload,reload)
    -- Keep running to catch a local audit merely moved to background work.
    -- No peer replies are delivered. Login still attempts network sync.
    for _=1,120 do advance(.2);c.Sync.frame:OnUpdate(.2) end
    assert(not c.Sync.lastError,c.Sync.lastError)
    assert(not c.HistorySync.run and (c.HistorySync.loginConsumed==true)==(not reload))
    return c,checks
 end
 local function skipped(checks)
    assert(checks.ready==0 and checks.guesses==0 and checks.hashes==0 and checks.full==0,
       ('repeated validation: %d Ready calls, %d retries, %d entry hashes, %d full checks'):format(
       checks.ready,checks.guesses,checks.hashes,checks.full))
 end
 local function verify(c,checks)
    local v=ready(c)
    assert(v.root==root and not next(v.bad) and not c.Sync.store.damaged)
    local current,expected=c.Journal.State(c.Data()),source.Journal.State(d)
    for _,k in ipairs({'players','ledger','lootSessions','raids'}) do
       assert(c.Journal.Equal(current[k],expected[k]),'restored view differs in '..k)
    end
    assert(c.Journal.Equal(c.Sync.store.entries,store.entries),'journal content changed')
    skipped(checks)
    assert(c.Sync.HistoryStatus():find('startup checks: 0',1,true))
    assert(type(c.Sync.store.exactNumbers[rawID])=='table','old raw patch still needs decoding')
 end
 for _,clean in ipairs({true,false}) do
    local db=M.Copy(saved)
    if not clean then db.profiles.Guild.guildSync.startup=nil end
    local c,checks=start(db,false);verify(c,checks)
    local nextDB
    if clean then nextDB=save(c)
    else
       -- A real logout during a transfer skips the clean startup snapshot.
       c.HistorySync.Start('login')
       c.Sync.frame:OnEvent('PLAYER_LOGOUT')
       nextDB=M.Copy(c.db)
       local g=nextDB.profiles.Guild.guildSync
       assert(not g.startup and g.numberTags[rawID])
    end
    local reloaded,again=start(nextDB,true);verify(reloaded,again)
    print('PASS: '..(clean and 'clean login' or 'missing startup receipt')..', /reload, exact bids, EP/GP and root without repeated validation')
    -- Explicit verification still reads the original records and detects
    -- an edited row even though its previously saved ID is unchanged.
    local fp=reloaded.HistoryFingerprint
    fp.Audit()
    local good=ready(reloaded)
    assert(good.root==root and not next(good.bad) and again.hashes>=good.n)
    local e=reloaded.Sync.store.entries[decayID]
    e.body.clock=e.body.clock+1
    fp.Audit()
    assert(ready(reloaded).bad[decayID] and reloaded.Sync.store.damaged[decayID])
    local bad,counts=start(M.Copy(reloaded.db),true)
    assert(ready(bad).bad[decayID] and bad.Sync.store.damaged[decayID])
    skipped(counts)
 end
 print('PASS: explicit audit detects damage, subsequent reload leaves it quarantined')
 local legacy=M.Copy(saved)
 local old=legacy.profiles.Guild.guildSync
 old.precisionFormat=nil;old.startup=nil
 local migrated,first=start(legacy,false)
 assert(first.ready>0 and migrated.Sync.store.precisionFormat==1)
 verify(start(save(migrated),true))
 print('PASS: migration of pre-precision storage runs once')
 -- The old startup receipt identifies the specific missing or broken patch.
 -- Never publish a rounded priority under its unmodified transaction ID.
 for _,fault in ipairs({'missing','truncated','digits'}) do
    local db=M.Copy(saved)
    local g=db.profiles.Guild.guildSync
    local id=fault=='digits' and decayID or rawID
    assert(g.startup.precision[id])
    if fault=='missing' then g.exactNumbers[id]=nil
    elseif fault=='truncated' then g.exactNumbers[id]=g.exactNumbers[id]:sub(1,-2)
    else
       -- A changed decimal correction can match the rounded SavedVariables
       -- number while disagreeing with the clean logout receipt.
       local event=g.exactNumbers[id].op.events[1]
       local rate=tonumber(event.rate)
       event.rate=('%.17g'):format(rate+1e-16)
       assert(rate~=tonumber(event.rate) and ('%.14g'):format(rate)==('%.14g'):format(tonumber(event.rate)))
    end
    local c,checks=start(db,true)
    local v=ready(c)
    assert(checks.hashes<=1 and checks.full<=1,'revalidated unrelated history')
    if v.bad[id] then
       assert(c.Sync.store.damaged[id] and next(v.bad)==id and not next(v.bad,id))
    else
       assert(v.root==root and c.Journal.Equal(c.Sync.store.entries,store.entries),'incorrect repair of '..fault)
    end
 end
 print('PASS: a missing or damaged correction triggers only targeted recovery')
end
