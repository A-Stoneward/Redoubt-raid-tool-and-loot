-- texlua tests/raid20.lua auto114
-- RRT_PREVIOUS optionally points to the donor's released addon directory.
-- Login, reload, ordinary background traffic and the standard Full sync.
return function(make,names,main,ranks,clock,advance,link)
 local previous=os.getenv('RRT_PREVIOUS')
 local donorDir=previous and previous..'/'
 local legacyNotes,resumeWriter=assert(loadfile('tests/legacyNotes.lua'))()
 names[1],names[21],names[22]='Journal Writer','Guild Officer','Officer Bank'
 names[23]='First Officer'
 ranks[22],ranks[23]='Officer Alt','Officer'
 local linkedCase=arg[1]=='linkedNote'
 if linkedCase then names[1],names[4],names[21],names[22]='Boostróll Nuborn','Ageca Mvai','Stoneward Warr','Boostróll Bank' end
 local seed=make(1)
 local M,S,L=seed.Model,seed.Sync,seed.Loot
 local copy,equal=M.Copy,seed.Journal.Equal
 local function save(c)
    c.Sync.Flush()
    for i=1,10000 do if c.HistoryFingerprint.View() then break end;c.HistoryFingerprint.Work() end
    c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    assert(c.Sync.store.startup,c.Sync.lastError or 'missing startup cache')
    return copy(c.db)
 end
 local function grant(c,amount,player)
    advance(1)
    local event=c.Model.MainPoints(c.Data(),main[player or 2],'ep',amount,'sync test',c.Compat.Actor(),clock())
    c.Sync.Commit(c.Data());c.Sync.Flush()
    local e=c.Sync.lastEntry
    assert(e.body.op.events[1].id==event.id)
    return e
 end
 local function note(c,i,value,clockOffset)
    local k=c.Compat.RosterNameKey(names[i])
    local e=legacyNotes(c,{[k]={main=value}},clockOffset)
    assert(e.body.v==5 and e.body.op.mainNotes[k].main==value)
    return e
 end
 local d=seed.Data()
 local notes={}
 for i,name in ipairs(names) do notes[seed.Compat.RosterNameKey(name)]={main=main[i]} end
 legacyNotes(seed,notes);seed.SyncRaid();S.Commit(d)
 grant(seed,3)
 M.MainPoints(d,main[2],'gp',30,'test',names[1],clock());S.Commit(d)
 local previousGP=d.players[main[2]].gp
 M.StartRaid(d,'UBRS',names[1],clock());seed.SyncRaid()
 local session=L.Start(link,0,1)
 L.Bid('ms',names[2]);advance(17);L.Finish(session);assert(L.Confirm(session))
 while seed.Group.WaitResult() do seed.Group.PumpResult() end
 S.Flush();M.EndRaid(d,names[1],clock());S.Commit(d)
 assert(next(d.lootSessions) and d.players[main[2]].gp>previousGP)
 for i=S.lastEntry.body.seq+1,49 do grant(seed,1) end
 local base=save(seed)
 local key=seed.Compat.RosterNameKey(names[4])

 -- #51 is missing from the bank. Its position before the decay matters.
 local source=make(1,nil,copy(base))
 local correct=linkedCase and 'Ageca' or 'Correct'
 local function offset(c,target) return target-math.max(c.Sync.maxClock,c.Sync.noteClock or 0)-1 end
 local want=note(source,4,correct,linkedCase and offset(source,226) or nil)
 local award=grant(source,6)
 local anchor=note(source,5,'Another')
 local tail=note(source,6,'Later')
 advance(1)
 source.Model.Decay(source.Data(),names[1],clock())
 source.Sync.Commit(source.Data());source.Sync.Flush()
 local decay=source.Sync.lastEntry
 local pk=want.body.pk
 assert(want.body.seq==50 and award.body.seq==51 and award.body.deps[pk]==want.id)
 assert(anchor.body.seq==52 and anchor.body.deps[pk]==award.id and tail.body.seq==53)
 assert(decay.body.seq==54 and decay.body.op.events[1].kind=='decay')
 grant(source,11,3) -- another record to retrieve beyond the known gap
 local donor=save(source)
 local expected=source.Journal.State(source.Data())
 local root=assert(source.FullHistory.ReadyRoot())
 assert(expected.players[main[2]].ep==(d.players[main[2]].ep+6)*.8)
 assert(expected.players[main[2]].gp==d.players[main[2]].gp*.8)

 -- The old note has a later clock than the correct one. A stale directory
 -- revision would otherwise win even if all journal IDs converge.
 local fork=make(1,nil,copy(base))
 local old=note(fork,4,linkedCase and 'Ageca' or 'Obsolete',linkedCase and offset(fork,220) or 10)
 assert(old.id~=want.id and old.body.pk==pk and old.body.seq==50 and equal(old.body.deps,want.body.deps))
 local stale=save(fork)
 local isolated=copy(stale)
 local other=make(21,nil,copy(isolated))
 local linked=grant(other,8)
 assert(linked.body.pk~=pk and linked.body.deps[pk]==old.id)
 local dependent=save(other)
 local money=make(1,nil,copy(base))
 resumeWriter(money,seed.Sync.lastEntry)
 local ownEP=grant(money,27)
 local competing=save(money)
 local rival=make(1,nil,copy(base))
 resumeWriter(rival,seed.Sync.lastEntry)
 local altEP=grant(rival,33)
 local altDB=save(rival)
 local altRoot=assert(rival.FullHistory.ReadyRoot())
 assert(ownEP.body.pk==pk and altEP.body.pk==pk and ownEP.body.seq==50 and altEP.body.seq==50 and ownEP.id~=altEP.id)
 for _,db in ipairs({isolated,dependent}) do
    local g=db.profiles[db.profile].guildSync
    g.mainLabels=fork.MainDirectory.Keep(g,g.season)
    g.directoryLinks={[key]=copy(g.mainLabels.rows[key])}
    assert(g.directoryLinks[key].entry.id==old.id)
    for _,e in ipairs(linkedCase and {award,anchor,tail,decay} or {anchor,tail,decay}) do
       g.entries[e.id]=copy(e)
       fork.JournalStorage.Remember(g,e)
    end
 end

 local function test(label,initial,mode)
    ranks[22]=mode=='member' and 'Member' or 'Officer Alt'
    local business=mode=='business' or mode=='equalCounts'
    local blocked=mode=='blocked' or mode=='lateDependency' or business
    local root=business and altRoot or root
    local donor=business and altDB or donor
    local background=mode=='background' or mode=='late'
    local full=mode=='full'
    local officers=mode=='officers' or mode=='retry'
    local net,wire={},{}
    local replies={}
    local order={23,21,22,20}
    local function join(i,db,reload)
       local c=make(i,i~=22 and donorDir or nil,db and copy(db))
       net[i]=c
       c.SyncRaid=nil
       c.env.SendAddonMessage=function(pre,m,ch,to)
          assert(#m<=255)
          -- Exclude beacons in the two-officer test: a successful background
          -- pull must not conceal a failed login partner selection.
          if officers and m:sub(1,3)=='HB|' then return true end
          wire[#wire+1]={i,pre,m,ch,to};return true
       end
       c.Sync.frame:OnEvent('PLAYER_LOGIN')
       c.HistorySync.World(not reload,reload)
       return c
    end
    local function step()
       advance(.05)
       for _,i in ipairs(order) do
          local c=net[i]
          if c then
             c.Sync.frame:OnUpdate(.05)
             assert(not c.Sync.lastError,c.Sync.lastError)
          end
       end
       local q=wire;wire={}
       for _,p in ipairs(q) do
          local from,pre,m,ch,to=table.unpack(p)
          for j,c in pairs(net) do
             local normalize=c.Compat.RosterNameKey
             if j~=from and (ch=='GUILD' or ch=='WHISPER' and normalize(to)==normalize(names[j])) then
                if j==22 and m:sub(1,4)=='FV!|' then replies[#replies+1]=from end
                c.Sync.Receive(pre,m,ch,names[from])
             end
          end
       end
    end
    local peer
    if mode~='late' then
       if mode=='retry' then
          -- An officer and an ordinary member advertise the same complete
          -- but shorter prefix through #49. It wins the first selection.
          join(23,base,true);join(20,base,true)
       elseif officers then join(23,isolated,true) end
       peer=join(21,donor,true)
       for i=1,150 do step() end
       assert(peer.FullHistory.ReadyRoot()==root)
       if mode=='officers' then assert(not net[23].FullHistory.ReadyRoot()) end
    end
    local bank=join(22,initial,background or full or mode=='equalCounts')
    if mode=='equalCounts' then
       peer.Gossip.next=peer.env.GetTime()+1
       bank.Gossip.next=math.huge
    end
    if business then
       assert(equal(bank.Sync.store.entries[ownEP.id],ownEP))
    elseif initial then
       local entries=bank.Sync.store.entries
       assert(entries[old.id])
       if initial==stale then assert(not entries[anchor.id])
       else assert(entries[anchor.id] and entries[tail.id] and entries[decay.id]) end
       assert((entries[award.id]~=nil)==linkedCase and not entries[want.id])
       if not linkedCase then assert(bank.Data().players[main[2]].ep~=expected.players[main[2]].ep) end
    else
       assert(not next(bank.Sync.store.entries))
    end
    local h=bank.HistorySync
    local injected=false
    if mode=='lateDependency' then
       local s=bank.Sync
       local original=s.StepNoteRepair
       s.StepNoteRepair=function()
          local q=s.noteForks[pk]
          if q and q.plan and not injected then
             -- Another writer used the old ID after validation but before commit.
             local e=copy(linked)
             s.FullCheck(e)
             assert(s.FullPut(e)=='add')
             injected=true
          end
          return original()
       end
    end
    if mode=='late' then
       for i=1,800 do step() end
       assert(not h.run and not h.last and not bank.db.noteRepairArchive)
       peer=join(21,donor,true)
    end
    if full then bank.Sync.RefreshHistory() end
    local run
    for i=1,6000 do
       step()
       run=run or h.run
       if (background or h.last) and not h.run and (blocked or bank.FullHistory.ReadyRoot()==root) then break end
    end
    if background then
       assert(not run and not h.last and not h.loginConsumed and bank.Gossip.stats.requests>0,bank.Sync.HistoryStatus())
    else
       assert(run and run.mode==(full and 'full' or 'login') and h.loginConsumed and not h.run,bank.Sync.HistoryStatus())
       assert(run.tx==0,'Bank sent a record to the healthy officer')
    end
    if officers then
       assert(replies[1]==23 and replies[2]==21,'incomplete officer must reply first')
       if mode=='retry' then assert(run.tried and run.tried[bank.Compat.RosterNameKey(names[23])]) end
       assert(run.selected[bank.Compat.RosterNameKey(names[21])])
       assert(run.finalResult=='matched',bank.Sync.HistoryStatus())
    end
    assert(peer.FullHistory.ReadyRoot()==root)
    assert(equal(peer.Sync.store.entries,(business and rival or source).Sync.store.entries))
    if blocked then
       local entries=bank.Sync.store.entries
       if mode=='lateDependency' then assert(injected,'did not exercise a stale repair plan') end
       if mode=='equalCounts' then assert(run.background) end
       assert(run.finalResult=='partial' and not bank.FullHistory.ReadyRoot())
       assert(bank.Sync.HistoryBlocked() and not pcall(bank.Model.Decay,bank.Data(),names[22],clock()))
       if business then
          assert(equal(entries[ownEP.id],ownEP) and not entries[altEP.id])
          assert(equal(bank.Journal.State(bank.Data()),money.Journal.State(money.Data())))
          assert(not next(bank.db.noteRepairArchive or {}))
          print('PASS: conflicting EP retained, no false match or decay')
          return
       end
       assert(equal(entries[old.id],old) and equal(entries[linked.id],linked))
       assert(not entries[want.id] and not next(bank.db.noteRepairArchive or {}))
       assert(bank.FullHistory.ReadyRoot()~=root)
       print('PASS: auto sync preserves the note and another writer’s dependent EP')
       return
    end
    local function check(c)
       assert(c.FullHistory.ReadyRoot()==root,c.Sync.HistoryStatus())
       assert(equal(c.Sync.store.entries,source.Sync.store.entries))
       local state=c.Journal.State(c.Data())
       for k,v in pairs(expected) do assert(equal(v,state[k]),'different projection: '..k) end
       assert(equal(state,expected))
       assert(c.Sync.notes[key].entry.id==want.id and c.Sync.DisplayDirectory(c.Data())[key].value.main==correct)
       if initial then
          local archive=assert(c.db.noteRepairArchive)
          local rec=assert(archive[old.id])
          assert(equal(rec.entry,old) and rec.replacement==want.id)
          for id in pairs(archive) do assert(id==old.id) end
          assert(not c.Sync.store.noteProofs[old.id])
       else
          assert(not next(c.db.noteRepairArchive or {}))
       end
    end
    check(bank)
    local saved=save(bank)
    local reload=join(22,saved,true)
    for i=1,150 do step() end
    assert(reload.Sync.startupMode=='cached' and not reload.HistorySync.run)
    assert(equal(reload.db.noteRepairArchive,saved.noteRepairArchive))
    check(reload)
    print('PASS: '..label..', exact history and balances after decay, saved loot and cached reload')
 end
 if linkedCase then
    assert(want.body.clock==226 and old.body.clock==220 and equal(want.body.op,old.body.op))
    test('Warr / Boostróll: stored #51 refers to the other #50',isolated,'full')
    test('EP depends on discarded #50',dependent,'blocked')
    test('concurrent EP depends on discarded #50',isolated,'lateDependency')
    test('financial conflict at #50',competing,'business')
    local changed=copy(isolated)
    local g=changed.profiles[changed.profile].guildSync
    local different=copy(old)
    different.body.op.mainNotes[key].main='Different player'
    different.id=seed.HistoryHash.Hash(seed.Backup.Encode(different.body))
    g.entries[old.id]=nil;g.entries[different.id]=different
    g.historyFingerprint=nil;g.startup=nil
    local client=make(22,nil,changed)
    local sync=client.Sync
    client.Versions.Allows=function() return true end
    sync.FullCheck(want)
    assert(not sync.ResolveNote(want,names[21]))
    assert(select(2,sync.FullPut(want))=='conflict')
    assert(sync.store.entries[different.id] and not sync.store.entries[want.id])
    assert(not next(client.db.noteRepairArchive or {}))
    print('PASS: differing Player link remains a conflict')
    return
 end
 local failures={}
 for _,case in ipairs({
    {'empty client'},
    {'new regular member',false,'member'},
    {'conflicting EP',competing,'business'},
    {'equal-length EP conflict after reload',competing,'equalCounts'},
    {'dependent note',dependent,'blocked'},
    {'dependent EP arrives before repair commit',isolated,'lateDependency'},
    {'automatic login repair',isolated},
    {'login with no local #52',stale},
    {'reload with background sync',isolated,'background'},
    {'officer joins after reload',isolated,'late'},
    {'manual Full sync',isolated,'full'},
    {'incomplete officer replies first',isolated,'officers'},
    {'retry after the first officer supplies only a subset',isolated,'retry'},
 }) do
    local ok,err=pcall(test,table.unpack(case))
    if not ok then failures[#failures+1]=case[1]..' / '..tostring(err) end
 end
 assert(#failures==0,table.concat(failures,'\n'))
end
