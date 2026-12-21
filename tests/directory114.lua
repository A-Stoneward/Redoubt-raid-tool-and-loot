-- texlua tests/raid20.lua directory114
-- Set RRT_PREVIOUS to an extracted 1.0.13 addon for mixed-client coverage.
-- The author has Officer Notes. The second account is a regular guild member
-- who can learn Mains only over the wire, including after a missed clearance.
return function(make,names,main,ranks,clock,advance,link,previous)
 local seed=make(1)
 local copy,equal=seed.Model.Copy,seed.Journal.Equal
 local who,key=names[2],seed.Compat.RosterNameKey(names[2])
 local old=main[2]
 local net,wire={},{}
 local dropLive,counters=false,{}
 local delayedOffers,firstOffer
 local function save(c)
    c.Sync.Flush()
    c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    return copy(c.db)
 end
 local function roster(c)
    c.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE')
    c.SyncRaid(false,true)
 end
 local function join(i,saved,reload,dir)
    local c=make(i,dir,saved)
    net[i]=c
    c.env.SendAddonMessage=function(pre,m,ch,to)
       assert(#m<=255)
       local packet={i,pre,m,ch,to,0}
       if delayedOffers and m:sub(1,4)=='M9!|' and c.Compat.RosterNameKey(to)==c.Compat.RosterNameKey(names[22]) then
          -- Schedule the two replies together, independently of simulation CPU time.
          delayedOffers[i]=packet
          if delayedOffers[1] and delayedOffers[21] then
             delayedOffers[1][6]=10 -- ten frames at 20 FPS
             wire[#wire+1]=delayedOffers[21]
             wire[#wire+1]=delayedOffers[1]
             delayedOffers=nil
          end
       else wire[#wire+1]=packet end
       return true
    end
    -- Exercise Core's actual passive raid refresh on guild events.
    local output=c.Print
    assert(loadfile((dir or 'RedoubtRaidTool/')..'Core.lua','t',c.env))('RRT',c)
    c.Print=output
    c.Sync.frame:OnEvent('PLAYER_LOGIN')
    c.HistorySync.World(not reload,reload)
    roster(c)
    return c
 end
 local function step()
    advance(.05)
    for _,i in ipairs({1,21,22,23}) do
       local c=net[i]
       if c then
          c.Sync.frame:OnUpdate(.05)
          assert(not c.Sync.lastError,c.Sync.lastError)
          assert(not c.MainDirectory.metrics.error,c.MainDirectory.Debug())
       end
    end
    local q=wire;wire={}
    for _,p in ipairs(q) do
       local i,pre,m,ch,to,delay=table.unpack(p,1,6)
       if delay>0 then p[6]=delay-1;wire[#wire+1]=p
       else for j,c in pairs(net) do
          local normalize=c.Compat.RosterNameKey
          if j~=i and (ch=='GUILD' or ch=='WHISPER' and normalize(to)==normalize(names[j])) then
             local kind=m:sub(1,4)
             if j==22 and kind=='M9!|' then firstOffer=firstOffer or i end
             if i==1 and j==22 then counters[kind]=(counters[kind] or 0)+1 end
             if not (dropLive and i==1 and j==22 and kind=='M9L|') then
                c.Sync.Receive(pre,m,ch,names[i])
             end
          end
       end end
    end
 end
 local function wait(label,fn)
    for n=1,2400 do step();if fn() then return end end
    for i,c in pairs(net) do print(i,c.MainDirectory.Debug(),c.Sync.HistoryStatus()) end
    error(label..' timed out')
 end
 local function settled(c)
    return not c.MainDirectory.rx and not c.HistorySync.run and not c.HistorySync.loginWanted and c.FullHistory.ReadyRoot()
 end
 local function visible(c,expected)
    local row=(c.Sync.store.directoryLinks or {})[key]
    local shown=(c.Sync.DisplayDirectory(c.Data()) or {})[key]
    return row and row.value.main==expected and shown and shown.value.main==expected
       and (c.Model.AuthorMain(c.Data(),who) or false)==expected
 end
 local function history(c)
    local s=c.Sync
    return copy({entries=s.store.entries,high=s.high,head=s.head,clock=s.maxClock,
       root=assert(c.FullHistory.ReadyRoot()),state=c.Journal.State(c.Data())})
 end
 local function unchanged(c,before)
    c.Sync.Flush()
    assert(equal(before,history(c)),'directory observation changed the EP/GP history')
    for _,e in pairs(c.Sync.store.entries) do assert(e.body.v~=5 and not e.body.op.mainNotes) end
 end

 -- Seed a real roster and balance, then log in with no directory cache.
 local d=seed.Data()
 for i=1,20 do
    if d.players[main[i]] then seed.Model.LinkCharacter(d,names[i],main[i],names[1],clock(),'WARRIOR')
    else seed.Model.AddPlayer(d,names[i],main[i],0,50,names[1],clock(),ranks[i],'WARRIOR') end
 end
 seed.Model.MainPoints(d,old,'ep',55,'earned before relink',names[1],clock())
 seed.Model.MainPoints(d,old,'gp',25,'loot before relink',names[1],clock())
 seed.Sync.Commit(d)
 for n=1,1000 do if seed.FullHistory.ReadyRoot() then break end;seed.HistoryFingerprint.Work() end
 local initial=history(seed)
 local a=join(1,save(seed))
 wait('solo officer scan',function()return settled(a) and visible(a,old) end)
 unchanged(a,initial)
 local b=join(22)
 wait('new guild member',function()return settled(b)==initial.root and visible(b,old) end)
 unchanged(b,initial)
 print('PASS: solo officer and new member share Mains without creating a history record')

 local raid=a.Model.StartRaid(a.Data(),'UBRS',names[1],clock())
 a.SyncRaid(false)
 wait('active raid',function()return b.Data().raids[raid] and settled(a) and settled(b)==settled(a) end)
 local before=history(a)
 local received
 local handle=b.MainDirectory.Handle
 b.MainDirectory.Handle=function(o,...)
    if o.k=='live' then received=copy(o) end
    return handle(o,...)
 end
 local function change(value)
    main[2]=value or ''
    roster(a)
    wait('live change',function()return visible(a,value) and visible(b,value) end)
    for i=1,20 do step() end
    assert(a.currentRaidMembers[2].main==value)
    unchanged(a,before);unchanged(b,before)
 end
 change('Unregistered')
 assert(not a.Data().players.Unregistered)
 change(main[3])
 assert(received and received.rows[key].main==main[3])
 local live=received
 local revision=b.Sync.notes[key].entry.id
 roster(a)
 for n=1,20 do step() end
 assert(a.Sync.notes[key].entry.id==revision and b.Sync.notes[key].entry.id==revision)
 change(false)
 local function send(c,o,tag)
    local job=assert(c.MainDirectory.io.packet(o,nil,1,tag))
    job.mainLive=true
 end
 send(a,live,'stale')
 local fake=copy(live)
 fake.by=b.Compat.FullNameKey(names[22]);fake.clock=b.Sync.noteClock+1
 fake.rows[key].main='Untrusted'
 fake.id=b.HistoryHash.Hash(b.Backup.Encode({'Redoubt directory',fake.g,fake.season,fake.by,fake.clock,fake.rows}))
 send(b,fake,'unauthorized')
 local damaged=copy(live)
 damaged.clock=b.Sync.noteClock+1;damaged.rows[key].main='Damaged'
 send(a,damaged,'damaged')
 wait('negative cases',function()return not (a.Sync.jobs.stale or a.Sync.jobs.damaged or b.Sync.jobs.unauthorized) end)
 for n=1,40 do step() end
 assert(visible(a,false) and visible(b,false),'an old, damaged or unauthorized broadcast undid the clearance')
 unchanged(a,before);unchanged(b,before)
 print('PASS: live reassignment and clearance in raid, duplicates and unauthorized updates')

 local saved=save(b);net[22]=nil
 main[2]=main[4];roster(a)
 wait('officer update while member is offline',function()return visible(a,main[4]) end)
 for n=1,100 do step() end
 b=join(22,saved,true)
 assert(visible(b,false),'a cleared link was lost across reload')
 wait('automatic catch-up',function()return visible(b,main[4]) and settled(b) end)
 unchanged(b,before);unchanged(a,before)
 assert(b.MainDirectory.metrics.partner,'missing directory partner')
 if previous then
    local oldMember=join(23,nil,false,previous..'/')
    wait('legacy reader',function()return visible(oldMember,main[4]) end)
    net[23]=nil
 end
 print('PASS: persistent clearance and automatic directory catch-up after reload')

 -- The next real history change has no directory clock, ID or dependency.
 a.Model.MainPoints(a.Data(),old,'ep',5,'after relink',names[1],clock())
 a.Sync.Commit(a.Data())
 local body=a.Sync.lastEntry.body
 assert(body.clock==before.clock+1 and body.op.events[1].main==old)
 for _,id in pairs(body.deps) do assert(before.entries[id]) end
 wait('new points',function()return settled(a) and settled(a)==settled(b) and b.Data().players[old].ep==60 end)
 assert(b.Data().players[old].gp==75 and visible(b,main[4]))
 print('PASS: the next award depends only on the original journal and preserves historical balances')

 -- Lose every fragment, including retries. The directory announcement must
 -- recover the link without a login, history mismatch or manual command.
 before=history(a)
 dropLive=true;counters={}
 main[2]=main[5];roster(a)
 wait('lost broadcast',function()return counters['M9L|'] and visible(a,main[5]) end)
 assert(visible(b,main[4]))
 wait('digest after missed broadcast',function()return settled(b) and visible(b,main[5]) end)
 assert(counters['M9~|'] and counters['M9D|'])
 unchanged(a,before);unchanged(b,before)
 print('PASS: a missed live update heals automatically with identical EP/GP fingerprints')

 -- A large roster import is announced once and pulled as a compact snapshot.
 dropLive=false;counters={}
 for i=24,72 do
    names[i]='Recruit '..i;ranks[i]='Member';main[i]='Account '..i
 end
 roster(b);roster(a)
 local last=b.Compat.RosterNameKey(names[72])
 wait('large import',function()return settled(b) and b.Sync.notes[last] end)
 assert(not counters['M9L|'] and counters['M9~|'] and counters['M9D|'])
 for i=24,72 do
    local k=b.Compat.RosterNameKey(names[i])
    assert(b.Sync.notes[k].value.main==main[i] and b.Sync.notes[k].entry.id==a.Sync.notes[k].entry.id)
 end
 unchanged(a,before);unchanged(b,before)
 print('PASS: a roster import with 49 new Mains uses the directory, without journal writes')

 if previous then
    -- This 1.0.13 officer still sees the previous note. Its offer arrives
    -- first, half a second before the officer who sent the new fingerprint.
    local legacy=join(21,nil,true,previous..'/')
    local cached=table.pack(a.env.GetGuildRosterInfo(2))
    legacy.env.GetGuildRosterInfo=function(i)
       if i==2 then return table.unpack(cached,1,cached.n) end
       return a.env.GetGuildRosterInfo(i)
    end
    roster(legacy)
    wait('legacy officer',function()
       return settled(legacy) and legacy.Model.AuthorMain(legacy.Data(),who)==main[5]
          and settled(a) and settled(b) and visible(b,main[5])
    end)
    for n=1,100 do step() end
    dropLive=true;delayedOffers={};firstOffer=nil;counters={}
    main[2]=main[6];roster(a)
    wait('matching directory offer',function()return settled(b) and visible(b,main[6]) end)
    assert(counters['M9L|'] and counters['M9~|'] and counters['M9D|'])
    assert(firstOffer==21 and b.MainDirectory.metrics.partner==b.Compat.RosterNameKey(names[1]))
    assert(legacy.Model.AuthorMain(legacy.Data(),who)==main[5])
    print('PASS: the matching directory beats a faster stale officer after a missed live update')
 end
end
