local _, A = ...
-- Stable history generation, independent of addon/transport releases. Nil is pre-season.
A.season=2
local M={MIN_GP=50}; A.Model=M
local function text(v)
    assert(type(v)=='string' and v:match('%S') and #v<=200 and not v:find('[\r\n|\t]'),'Neplatny text nebo oddelovac v textu.')
    return v:match('^%s*(.-)%s*$')
end
local function number(v)
    local n=tonumber(v)
    assert(n and n==n and n~=math.huge and n~=-math.huge and math.abs(n)<=100000000,'Neplatny pocet bodu.')
    return n
end
function M.Copy(v,step)
    if type(v)~='table' then return v end
    local t={};if step then step() end;for k,x in pairs(v) do t[k]=M.Copy(x,step) end;return t
end
function M.New()
    return {schema=2,season=A.season,players={},characters={},classes={},ranks={},ledger={},nextID=1,raids={}}
end
-- Before any pane, journal or raid listener starts, migrate the active AND inactive
-- profiles. Carry only identity/configuration; never copy an old row or journal.
local function portableSetup(old,recovery)
    local d=M.New()
    for k,p in pairs(old.players or {}) do d.players[k]={name=p.name or k,rank=p.rank,ep=0,gp=M.MIN_GP} end
    for _,k in ipairs({'characters','classes','ranks','rules','guildSnapshot'}) do
        if old[k] then d[k]=M.Copy(old[k]) end
    end
    if not d.rules and recovery and recovery.season==old.season then d.rules=M.Copy(recovery.rules) end
    -- Offline readers keep this neutral setup until an officer publishes it.
    -- It is not a history snapshot and never contains a balance or event.
    d.pendingSetup={players={},characters=M.Copy(d.characters),classes=M.Copy(d.classes),ranks=M.Copy(d.ranks),rules=M.Copy(d.rules)}
    for k,p in pairs(d.players)do d.pendingSetup.players[k]={name=p.name,rank=p.rank} end
    local g=old.guildSync
    if g and g.guild then
        d.guildSync={v=3,season=A.season,guild=g.guild,scope=g.scope,entries={}}
        if g.season==1 and old.season==1 and g.scope and A.MainDirectory then
            d.guildSync.mainLabels=A.MainDirectory.SeasonLabels(g)
        end
    end
    return d
end
function M.OpenSeason(db)
    local function supported(id)
        assert(id==nil or (type(id)=='number' and id>=0 and id%1==0 and id<=A.season),
            'Saved data requires a newer addon. It has not been reset.')
    end
    supported(db.season)
    local renew={};local changed=db.season~=A.season
    for name,p in pairs(db.profiles) do
        supported(p.season);if p.guildSync then supported(p.guildSync.season) end
        if p.season~=A.season or (p.guildSync and p.guildSync.season~=A.season) then
            renew[name]=portableSetup(p,db.localHistoryRecovery and db.localHistoryRecovery[name]);changed=true
        end
    end
    -- Retire local tool state in every profile, even without a season change.
    -- Historical awards are ordinary ledger entries and must stay untouched.
    local tools=db.officerTools
    if type(tools)=='table' then
        tools.deaths,tools.standby,tools.tradeIgnored=nil,nil,nil
        if type(tools.profiles)=='table' then
            for _,p in pairs(tools.profiles) do
                if type(p)=='table' then p.deaths,p.standby,p.tradeIgnored=nil,nil,nil end
            end
        end
    end
    if changed then
        for name,p in pairs(renew) do
            db.profiles[name]=p
            if db.localHistoryRecovery then db.localHistoryRecovery[name]=nil end
        end
        if db.season~=A.season then
            db.groupRuns=nil;db.localBreaks=nil;db.lootCountdown=nil;db.preImportBackup=nil
            db.historyWriterStreams=nil;db.discordPosted=nil;db.pendingLocalHistoryClear=nil
        end
        db.season=A.season
    end
end
-- Verified directory entries identify characters; roster snapshots supply membership.
function M.Directory(d)

    return A.Sync and A.Sync.Directory and A.Sync.Directory(d) or nil
end
function M.MemberMain(d,member,directory)
    if not member then return end

    local index=directory or M.Directory(d);local row=index and index[A.Compat.RosterNameKey(member.name)]
    if index and member.guid and A.Sync and A.Sync.DirectoryGUID then
        local byGUID=A.Sync.DirectoryGUID(index,member.guid)
        if byGUID and (not row or (row.value.guid and row.value.guid~=member.guid) or A.Journal.Compare(row.entry,byGUID.entry)) then row=byGUID end
    end
    if row then
        local v=row.value
        if not v.guid or not member.guid or v.guid==member.guid then return v.main or nil end
    end
end
function M.AuthorMain(d,actor,guild)
    local member=A.Compat.MatchMember(actor,guild or (A.GuildMembers and A.GuildMembers()) or {})
    return member and M.MemberMain(d,member)
end

local function record(d,kind,fields,actor,stamp,commit)
    -- Raid attribution is captured by the initiating operation, never inferred on replay.
    fields.id=A.Journal and A.Journal.ID(d,d.nextID) or d.nextID; d.nextID=fields.id+1
    if A.Journal and A.db and d==A.Data() then fields.syncExplicitScope=true end
    fields.season=d.season;fields.kind=kind; fields.actor=actor or 'local'; fields.time=stamp or 0
    fields.actorMain=M.AuthorMain(d,fields.actor)
    d.ledger[#d.ledger+1]=fields
    if commit then commit(fields) end -- Finalize balance and session before change notifications.
    if A.Sync then if A.Sync.Authored then A.Sync.Authored(d,fields) end;A.Sync.Dirty(d) end
    if A.Group then pcall(A.Group.OnRecord,d,fields) end
    if A.Chat then A.Chat.Author(d,fields) end
    return fields
end
function M.AddPlayer(d,character,player,ep,gp,actor,stamp,rank,class)
    character,player,ep,gp=text(character),text(player),number(ep),number(gp)
    rank=text(rank or 'Raider')
    assert(not d.characters[character],'Postava uz existuje.')
    assert(not (d.retired and d.retired[player]),'Profile retired.')
    assert(not d.players[player],'Hrac uz existuje; nova postava musi pouzit jeho sdileny ucet.')
    assert(ep>=0 and gp>=0,'EP a GP nesmi byt zaporne.')
    gp=math.max(M.MIN_GP,gp)
    d.players[player]={name=player,rank=rank,ep=ep,gp=gp}
    d.characters[character]=player; d.classes[character]=class
    if A.Sync then A.Sync.Dirty(d) end
end
function M.LinkCharacter(d,character,player,actor,stamp,class)
    character,player=text(character),text(player)
    assert(d.players[player] and not (d.retired and d.retired[player]),'Hrac neexistuje.')
    assert(not d.characters[character],'Postava uz existuje; prelinkovani by zmenilo historii.')
    d.characters[character]=player; d.classes[character]=class
    if A.Sync then A.Sync.Dirty(d) end
end
-- Membership is local raid evidence, not a persistent Main mapping. An old
-- character link must remain available for history, never for awarding a PUG.
local raidIdentities=setmetatable({},{__mode='k'})
local function currentAccount(d,name)
    local index=raidIdentities[d]
    if index then
        local m=index[A.Compat.FullNameKey(name)]
        if m then return m.main or false,m.pug end
    end
    if A.db and A.Data and d==A.Data() then
        local row=A.Compat.MatchMember(name,A.GuildMembers());local main=row and M.MemberMain(d,row)
        local key=d.characters[name];local player=key and d.players[key]
        return main and player and ((player.name or key):lower()==main:lower() or key:lower()==main:lower()) and key or false
    end
    return d.characters[name] or false
end
local function raidAccount(d,name)
    local main,pug=currentAccount(d,name)
    if d.retired and d.retired[main] then return false,pug end
    return main,pug
end
function M.RecordLoot(d,character,item,reason,actor,stamp,quote,session,expectedMain,delivered)
    if A.Access then A.Access.Require(d) end
    character,item,reason=text(character),text(item),text(reason)
    assert(item:match('^item:%d+$'),'Invalid loot item.')
    A.Rules.ValidateQuote(quote,quote.cost,item)
    local main=raidAccount(d,character)
    local player=main and d.players[main]
    assert(player and (not expectedMain or main==expectedMain),'Award not saved: the character no longer has the selected guild Main.')
    local before=number(player.gp);local after=before+quote.cost
    assert(after>=M.MIN_GP and after<=100000000,'GP balance out of range.')
    if session then
        assert(d.activeRaid==session.raid and (d.lootSessions or {})[session.id]==session and not session.eventID,'Award already recorded or session changed.')
        for _,e in ipairs(d.ledger) do assert(e.lootSession~=session.id,'This award already has a GP entry.') end
        for id,other in pairs(d.lootSessions) do
            assert(id==session.id or other.guid~=session.guid or not other.eventID or other.status=='undone','This physical item already has a confirmed GP award.')
        end
    end
    local entry={main=main,character=character,item=item,currency='gp',delta=quote.cost,reason=reason,
        before=before,after=after,pricing=M.Copy(quote),raid=session and session.raid,lootSession=session and session.id}
    return record(d,'loot',entry,actor,stamp,function(e)
        player.gp=after
        if session then
            -- Older readers validate every discounted receipt against osFactor.
            if quote.osFactor~=nil then session.originalOS=session.osFactor;session.osFactor=quote.osFactor end
            session.winner,session.main,session.quote,session.gp=character,main,quote,quote.cost
            session.transient=nil;session.choice=nil;session.eventID=e.id;session.status='awarded'
            if A.Sync and A.Sync.TouchLoot then A.Sync.TouchLoot(d,session.id) end
            if delivered then session.deliveredAt=session.deliveredAt or stamp end
        end
    end)
end
function M.MainPoints(d,main,currency,delta,reason,actor,stamp,guild,undo)
    if A.Access then A.Access.Require(d) end
    main,reason=text(main),text(reason);delta=number(delta)
    assert(currency=='ep' or currency=='gp','Pouzij ep nebo gp.')
    if undo then
        assert(d.lootSessions and d.lootSessions[undo.id]==undo and undo.status=='awarded' and undo.eventID
            and main==undo.main and currency=='gp' and delta==-undo.gp,'Loot reversal does not match the award.')
    else assert(delta~=0,'Zmena bodu nesmi byt nula.') end
    local key
    if undo then
        key=assert(d.players[undo.main] and undo.main,'Original loot account is missing.')
    else
        local candidates={}
        for candidate,p in pairs(d.players) do
            if not (d.retired and d.retired[candidate]) and (candidate:lower()==main:lower() or (p.name or candidate):lower()==main:lower()) then
                candidates[#candidates+1]=candidate
            end
        end
        key=candidates[1]
        if #candidates>1 then
            if guild==nil and A.Compat.GuildMembers then
                local roster,complete=A.Compat.GuildMembers();guild=complete and roster or {}
            end
            -- Only current confirmed links decide. Offline alts count, old character links do not.
            local links,active={},{}
            for _,r in ipairs(M.GuildRows(d,guild)) do
                if r.key and not r.pending then
                    local names={}
                    for _,char in ipairs(r.characters) do names[#names+1]=char.character end
                    links[r.key]=table.concat(names,', ')
                end
            end
            table.sort(candidates)
            local details={}
            for _,id in ipairs(candidates) do
                if links[id] then active[#active+1]=id end
                local p=d.players[id]
                details[#details+1]=id..' ('..(p.name or id)..'; '..p.ep..' EP / '..p.gp..' GP; '..(links[id] or 'unconfirmed')..')'
            end
            assert(#active==1,'Ambiguous Main: '..table.concat(details,'; ')..'. No EP/GP changed.')
            key=active[1]
        end
    end
    -- A manual command names the account, not the raid character. Check a
    -- historical guest link only if it could route this command to that guest;
    -- unrelated/offline guild accounts retain normal manual adjustments.
    if key and guild then
        local restricted=false
        for _,m in pairs(raidIdentities[d] or {}) do
            if not m.main and d.characters[m.character]==key then restricted=true;break end
        end
        if restricted then
            local member=false
            for _,r in ipairs(M.GuildRows(d,guild)) do
                if r.key==key and not r.pending then
                    for _,char in ipairs(r.characters) do
                        local seen=raidIdentities[d][A.Compat.FullNameKey(char.character)]
                        if not seen or seen.main==key then member=true;break end
                    end
                end
                if member then break end
            end
            assert(member,'No current guild Main for this raid guest. No EP/GP changed.')
        end
    end
    local registration
    if not key and guild then
        -- Guild overview can show verified accounts before their first raid.
        -- Resolve exactly that view, then stage only the requested account.
        local match
        for _,row in ipairs(M.GuildRows(d,guild)) do
            if not row.pending and row.main:lower()==main:lower() then
                assert(not match,'Nejednoznacny Main; existuje vice uctu se stejnym jmenem.')
                match=row
            end
        end
        if match then
            key=match.key or match.main
            if not d.players[key] then
                registration=M.New()
                for i,character in ipairs(match.characters) do
                    if i==1 then
                        M.AddPlayer(registration,character.character,key,0,M.MIN_GP,actor,stamp,character.rank,character.class)
                    else M.LinkCharacter(registration,character.character,key,actor,stamp,character.class) end
                end
            end
        end
    end
    assert(key,'Neznamy Main. Pouzij jmeno ze sloupce Main / Officer Note. Pokud se guild roster jeste nacita, zkus prikaz znovu.')
    local p=registration and registration.players[key] or d.players[key];local balance=p[currency]+delta
    if undo and undo.replaced then balance=math.max(M.MIN_GP,balance) end
    assert(balance>=(currency=='gp' and M.MIN_GP or 0) and balance<=100000000,'Vysledek bodu mimo rozsah: EP minimum 0, GP minimum 50.')
    -- Invalid commands never create accounts or partially link characters.
    if registration then
        d.players[key]=p
        for character,player in pairs(registration.characters) do
            d.characters[character]=player;d.classes[character]=registration.classes[character]
        end
    end
    p[currency]=balance
    return record(d,'points',{main=key,scope='main',currency=currency,delta=delta,reason=reason,
        manual=not undo and 1 or nil,manualRank=not undo and p.rank or nil,raid=undo and undo.raid or (not undo and d.activeRaid or nil),undoLoot=undo and undo.id},actor,stamp,undo and function(e)
            undo.status='undone';undo.undoEvent=e.id;if A.Sync and A.Sync.TouchLoot then A.Sync.TouchLoot(d,undo.id) end
        end)
end
function M.EnsureMinimumGP(d,actor,stamp)
    local keys={}
    for main,p in pairs(d.players) do
        assert(number(p.gp)>=0,'Neplatne GP.')
        if p.gp<M.MIN_GP then keys[#keys+1]=main end
    end
    table.sort(keys)
    for _,main in ipairs(keys) do
        local before=d.players[main].gp;d.players[main].gp=M.MIN_GP
        record(d,'points',{main=main,scope='main',currency='gp',delta=M.MIN_GP-before,before=before,after=M.MIN_GP,reason='Minimum GP 50'},actor,stamp)
    end
    return #keys
end
function M.Decay(d,actor,stamp)
    if A.Access then A.Access.Require(d) end
    -- Decay records a fixed list of accounts. A replay can correct the order
    -- of earlier point awards, but cannot add accounts the author never saw.
    if A.db and A.Sync and d==A.Data() then
        local s,h=A.Sync,A.HistorySync
        local fp=A.HistoryFingerprint and A.HistoryFingerprint.p
        assert(not (h.run or h.loginWanted or s.store.openReceipts or s.store.inbox
            or s.projectJob or s.held or next(s.staged) or next(s.verifying)
            or A.Gossip.PendingComparison() or (fp and (fp.audit or fp.invalidKey or next(fp.unknown)))
            or s.HistoryBlocked()),
            'Decay requires complete guild history. Wait for synchronization to finish.')
    end
    for _,r in pairs(d.raids) do assert(r.finish or r.pendingStart,'Decay is only available between raids.') end
    assert(not d.activeRaid and not (A.db and d==A.Data() and A.Access and A.Access.RaidInProgress(d)),'Decay is only available between raids.')
    local changes={}
    -- Validate the entire batch first; no account is changed on a later error.
    for main,p in pairs(d.players) do
        local ep,gp=number(p.ep),number(p.gp)
        assert(ep>=0 and gp>=0,'Neplatny zustatek hrace.')
        if not (d.retired and d.retired[main]) then
            changes[#changes+1]={main=main,ep=ep,gp=gp,newEP=ep*.8,newGP=math.max(M.MIN_GP,gp*.8)}
        end
    end
    assert(#changes>0,'Zadni evidovani hraci pro decay.')
    table.sort(changes,function(a,b) return a.main<b.main end)
    -- Preserve the realm week even when the realm's UTC offset changes later.
    local week=A.DecayReminder and A.db and d==A.Data() and A.DecayReminder.Week() or nil
    if week and (not stamp or not A.DecayReminder.ValidWeek(week,stamp)) then week=nil end
    local e=record(d,'decay',{decayWeek=week,chatVersion=1,rate=.2,minimumGP=M.MIN_GP,playerCount=#changes,label='Decay 20% / '..#changes..' players',reason='Decay 20%'},actor,stamp)
    for _,change in ipairs(changes) do
        local p=d.players[change.main];p.ep=change.newEP;p.gp=change.newGP
        for _,currency in ipairs({'ep','gp'}) do
            local before=change[currency];local after=p[currency]
            record(d,'points',{main=change.main,scope='main',currency=currency,delta=after-before,before=before,after=after,decay=e.id,reason='Decay 20% (#'..e.id..')'},actor,stamp)
        end
    end
    return e
end
function M.StartRaid(d,name,actor,stamp)
    if A.Access then A.Access.RequireRaidControl(d) end
    assert(not d.activeRaid,'Raid uz bezi; nejdriv End Raid.')
    name=text(name)
    local grouped=A.Group and A.Group.HasParty and A.Group.HasParty() or nil
    local recorder=grouped and A.Drops and A.Drops.Master() or nil
    local e=record(d,'raidStart',{chatVersion=1,name=name,startedGrouped=grouped,lootRecorder=recorder},actor,stamp)
    d.activeRaid=e.id; d.lastRaid=e.id
    d.raids[e.id]={name=name,start=e.time,owner=e.actor,startedGrouped=grouped,lootRecorder=recorder,checkpoints={},bosses={}}
    if A.Group and A.Group.Started then A.Group.Started(d,e.id,d.raids[e.id]) end
    if A.Sync and A.Sync.Commit then A.Sync.Commit(d) end
    return e.id
end
function M.Checkpoint(d,label,names,actor,stamp)
    if A.Access then A.Access.RequireRaidControl(d) end
    assert(d.activeRaid,'Nejdriv Start Raid.')
    label=text(label); assert(#names>0,'Prazdny roster.')
    local snapshot,seen={},{}
    for _,name in ipairs(names) do
        name=text(name); assert(not seen[name],'Duplicitni identita v rosteru.'); seen[name]=true
        local main,pug=raidAccount(d,name);snapshot[#snapshot+1]={character=name,main=main,pug=pug}
    end
    local e=record(d,'checkpoint',{raid=d.activeRaid,label=label,roster=snapshot},actor,stamp)
    local raid=d.raids[d.activeRaid]; raid.checkpoints[#raid.checkpoints+1]=e.id
    raid.latestSnapshot=e.roster; raid.snapshotTime=e.time
end
-- Freeze the participants at command time. Refresh the actual raid, not the
-- initial attendance, an instance census, or another group's shared history.
function M.Progress(d,amount,actor,stamp,command)
    A.Access.RequireRaidControl(d)
    local rid=d.activeRaid
    assert(rid and d.raids[rid] and not d.raids[rid].finish,'Start a raid before awarding raid EP.')
    if command~=nil then
        local award=assert(A.Rules.RaidAwardByCommand[command],'Unknown raid award.')
        amount=A.Rules.RaidAwardEP(A.Rules.Get(d),award)
    end
    amount=number(amount);assert(amount>0,'Progress EP must be positive.')
    local members=A.SyncRaid(false,false,true)
    assert(rid==d.activeRaid and #members>0 and #members<=40 and #members==GetNumGroupMembers(),
        'Raid roster changed or incomplete. Try again.')
    local awards,seen={},{}
    for _,member in ipairs(members) do
        local main=member.main
        if main and not member.pug and not seen[main] then
            local player=assert(d.players[main],'Missing raid account.')
            local total=number(player.ep)+amount
            assert(total>player.ep and total<=100000000,'Raid EP out of range for '..main..'.')
            awards[#awards+1]={main=main,character=member.character,total=total}
            seen[main]=true
        end
    end
    assert(#awards>0,'No confirmed guild players in this raid.')
    -- Keep this award in one transaction, independent of pending loot or roster changes.
    if A.Sync.dirty then A.Sync.Flush() end
    assert(not A.Sync.dirty and d.activeRaid==rid,'Previous guild update pending. Try again.')
    for _,v in ipairs(awards) do
        d.players[v.main].ep=v.total
        record(d,'points',{raid=rid,character=v.character,main=v.main,progress=true,raidAward=command,
            currency='ep',delta=amount,reason='Progress'},actor,stamp)
    end
end
function M.Attendance(d,rows,actor,stamp)
    if A.Access then A.Access.RequireRaidControl(d) end
    assert(d.activeRaid,'Nejdriv Start Raid.')
    if A.Sync and A.Sync.dirty and A.Sync.d==d then A.Sync.Flush() end
    local raid=d.raids[d.activeRaid]
    assert(not raid.attendance,'Attendance uz byla potvrzena; EP nelze pripsat podruhe.')
    local ep=A.Rules.AttendanceEP(d)
    assert(A.Rules.ValidAttendanceEP(ep),'Invalid attendance reward.')
    assert(type(rows)=='table' and #rows>0 and #rows<=40,'Neplatna tabulka attendance.')
    local checks,roster,awards,seen,players={},{},{},{},{}
    local pending=0
    -- Validate the complete transaction before changing any balance or ledger entry.
    for _,row in ipairs(rows) do
        assert(type(row)=='table' and type(row.present)=='boolean','Neplatne zaskrtavaci pole attendance.')
        local character=text(row.character);assert(not seen[character],'Duplicitni postava v attendance.');seen[character]=true
        local main,pug=raidAccount(d,character)
        checks[#checks+1]={character=character,main=main,pug=pug,present=row.present}
        if row.present then
            roster[#roster+1]={character=character,main=main,pug=pug}
            if main then
                local player=d.players[main];assert(player,'Chybi hracsky ucet.')
                assert(number(player.ep)+ep<=100000000,'Vysledek bodu mimo rozsah.')
                if not players[main] then awards[#awards+1]={main=main,character=character};players[main]=true end
            else pending=pending+1 end
        end
    end
    assert(#roster>0,'Zaskrtni alespon jednu pritomnou postavu.')
    local e=record(d,'attendance',{raid=d.activeRaid,label='On-time attendance',raidName=raid.name,roster=roster,attendanceChecks=checks,epPerMain=ep,awardedMains=#awards,pendingCharacters=pending},actor,stamp)
    raid.attendance=e
    raid.latestSnapshot=e.roster;raid.snapshotTime=e.time
    for _,award in ipairs(awards) do
        d.players[award.main].ep=d.players[award.main].ep+ep
        record(d,'points',{raid=d.activeRaid,attendance=e.id,character=award.character,main=award.main,currency='ep',delta=ep,reason='On-time attendance'},actor,stamp)
    end
    return e
end
M.BossFlags=A.Rules.BossFlags
M.BossEP=A.Rules.DefaultBossEP
M.BossLabels={bossKill='Boss kill',topDamage='Top damage',death='Death',majorFuckup='Major fuckup',specialAssignment1='Special assignment +1',specialAssignment2='Special assignment +2',specialAssignment3='Special assignment +3'}
local function bossAmounts(flags,rates)
    local delta,pos,neg,reasons=0,false,false,{}
    for _,k in ipairs(M.BossFlags) do if flags[k] then
        local n=rates[k];delta=delta+n
        if n>0 then pos=true elseif n<0 then neg=true end
        reasons[#reasons+1]=M.BossLabels[k]..' ('..(n>0 and '+' or '')..n..')'
    end end
    return delta,pos and neg,reasons
end
M.BossAmounts=bossAmounts
local function bossReason(name,reasons)
    local suffix=table.concat(reasons,', ')
    -- Keep all reasons; only shorten the redundant boss name to fit a ledger reason.
    return (#name+#suffix+2<=200 and name or name:sub(1,math.max(0,195-#suffix))..'...')..': '..suffix
end
M.BossReason=bossReason
function M.Boss(d,name,actor,stamp,assessments,notify)
    if A.Access then A.Access.RequireRaidControl(d) end
    -- Close a prior local action before signing the kill and its EP rows as one unit.
    if A.Sync and A.Sync.dirty and A.Sync.d==d then A.Sync.Flush() end
    assert(d.activeRaid,'Nejdriv Start Raid.'); name=text(name)
    assert(not d.raids[d.activeRaid].bosses[name],'Boss uz je v tomto raidu zaznamenan.')
    local epValues=A.Rules.Get(d).bossEP
    local checked;local accounts,awards={},{}
    if assessments~=nil then
        assert(type(assessments)=='table' and #assessments<=40,'Neplatna tabulka raidu.')
        checked={};local seen={}
        for _,row in ipairs(assessments) do
            assert(type(row)=='table','Neplatny radek hodnoceni.')
            local character=text(row.character);assert(not seen[character],'Duplicitni postava v hodnoceni.');seen[character]=true
            local main,pug=raidAccount(d,character)
            local entry={character=character,main=main,pug=pug}
            for _,key in ipairs(M.BossFlags) do
                assert(row[key]==nil or type(row[key])=='boolean','Neplatne zaskrtavaci pole.')
                entry[key]=row[key]==true
            end
            checked[#checked+1]=entry
            if entry.main then
                local flags=accounts[entry.main] or {};accounts[entry.main]=flags
                -- Shared Main accounts receive each checked category once per boss.
                for _,key in ipairs(M.BossFlags) do if entry[key] then flags[key]=true end end
            end
        end
    end
    -- Validate every resulting balance before recording the boss or changing any EP.
    local changed=0
    for main,flags in pairs(accounts) do
        local delta,mixed,reasons=bossAmounts(flags,epValues)
        if delta~=0 or mixed then
            if delta~=0 then changed=changed+1 end
            local before=number(d.players[main].ep);local after=before+delta
            assert(after>=0 and after<=100000000,'EP mimo rozsah pro '..main..': minimum 0. Uprav hodnoceni.')
            local reason=bossReason(name,reasons)
            awards[#awards+1]={main=main,delta=delta,before=before,after=after,reason=text(reason)}
        end
    end
    table.sort(awards,function(a,b) return a.main<b.main end)
    local raid=d.raids[d.activeRaid]
    -- Descriptive context only; it cannot start a session on the receiver.
    local e=record(d,'boss',{raid=d.activeRaid,raidName=raid.name,name=name,assessments=checked,bossAccounting=2,epValues=M.Copy(epValues),bossNotice=notify and 1 or nil},actor,stamp)
    d.raids[d.activeRaid].bosses[name]=e.id
    for _,award in ipairs(awards) do
        d.players[award.main].ep=award.after
        award.scope='main';award.currency='ep';award.raid=d.activeRaid;award.boss=e.id
        record(d,'points',award,actor,stamp)
    end
    if A.Sync and A.Sync.Commit then A.Sync.Commit(d) end
    return e,changed
end
function M.Break(d,minutes,actor,stamp)
    if A.Access then A.Access.RequireRaidControl(d) end
    assert(d.activeRaid,'Nejdriv Start Raid.')
    minutes=number(minutes); assert(minutes>=1 and minutes<=60 and minutes%1==0,'Pauza: 1 az 60 minut.')
    local e=record(d,'break',{raid=d.activeRaid,delta=minutes,reason='Break Time'},actor,stamp)
    d.raids[d.activeRaid].breakUntil=e.time+minutes*60
end
local function finishRaid(d,actor,stamp,id,departed,reason)
    id=id or d.activeRaid;assert(id,'Zadny aktivni raid.')
    local raid=d.raids[id]
    assert(raid and not raid.finish,'Raid already ended.')
    local e=record(d,'raidEnd',{chatVersion=1,raid=id,departed=departed},actor,math.max(stamp or A.Compat.Now(),raid.start),function(e)
        for sid,s in pairs(d.lootSessions or {}) do if s.raid==id and s.transient then d.lootSessions[sid]=nil end end
        raid.finish=e.time;raid.breakUntil=nil;d.lastRaid=id;if d.activeRaid==id then d.activeRaid=nil end
    end)
    if A.Sync and A.Sync.Commit then A.Sync.Commit(d) end
    A.SyncDebug.RaidChange(id,'ended',reason or 'manual End Raid')
    return e
end
function M.CloseGuildRaid(d,id)
    A.Access.Require(d)
    local raid=d.raids[id]
    assert(raid and not raid.pendingStart and not raid.finish,'Raid is not open.')
    local outside=A.Group.BoundRaid(d)~=id
    return finishRaid(d,A.Compat.Actor(),A.Compat.Now(),id,outside or nil,'officer raidclose')
end
function M.EndRaid(d,actor,stamp)
    if A.Access then A.Access.RequireRaidControl(d) end
    finishRaid(d,actor,stamp)
end
function M.EndDepartedRaid(d,m,stamp)
    local leave=A.Group.departure
    assert((not A.Group.HasParty(m.category) or leave and leave.scope==m.scope) and m==A.Group.RunMemory(m.scope) and m.controller and m.grouped and not m.left and d.raids[m.id] and d.raids[m.id].start==m.start,'Raid membership changed.')
    A.Access.Require(d);finishRaid(d,A.Compat.Actor(),stamp or A.Compat.Now(),m.id,true,'confirmed group disband')
end
function M.Priority(ep,gp)
    return ep/math.max(M.MIN_GP,gp)
end
-- Presentation only. Never change an account key or an event for a spelling change.
local mainLabels=setmetatable({},{__mode='k'})
function M.DisplayMain(d,key)
    local p=key and d.players[key]
    return (mainLabels[d] and mainLabels[d][key]) or (p and p.name) or key
end
function M.Standings(d,names,live)
    local rows={}
    if not names then names={}; for name in pairs(d.characters) do names[#names+1]=name end end
    local seen={}
    for _,name in ipairs(names) do
        local member=live and live[name]
        local key=member and member.main or d.characters[name];local p=key and d.players[key]
        -- Show a confirmed first-time raider without creating a saved account.
        if member and member.main and not p then p={ep=0,gp=M.MIN_GP,rank=member.rank or 'Raider'} end
        if p and not (d.retired and d.retired[key]) and not seen[name] then
            seen[name]=true
            rows[#rows+1]={character=name,player=M.DisplayMain(d,key),key=key,rank=p.rank,priority=d.ranks[p.rank] or 0,ep=p.ep,gp=p.gp,pr=M.Priority(p.ep,p.gp),class=member and member.class or d.classes[name]}
        end
    end
    table.sort(rows,function(a,b)
        if a.priority~=b.priority then return a.priority>b.priority end
        if a.pr~=b.pr then return a.pr>b.pr end
        return a.character<b.character
    end)
    return rows
end
-- Public history is a read-only projection; full raid state remains restorable.
function M.ActivityHistory(d)
    local rows,raidFor,active={},{},nil
    local position={}
    local changedRaids={}
    -- Old manual EP/GP entries did not store a raid ID. Reconstruct association
    -- from ledger order (not timestamps, which can overlap), without rewriting it.
    for i,e in ipairs(d.ledger) do
        position[e.id]=i
        if e.kind=='raidStart' then active=e.id end
        raidFor[e.id]=e.raid or (not e.syncExplicitScope and active)
        if e.kind=='decay' then raidFor[e.id]=nil end
        if raidFor[e.id] and (e.kind=='loot' or (e.kind=='points' and (e.delta~=0 or e.manual==1 or e.boss))) then changedRaids[raidFor[e.id]]=true end
        if e.kind=='raidEnd' then active=nil end
    end
    -- Old clients signed the checkboxes, not a row when they cancelled.
    -- Recover those rows for display without rewriting the original records.
    local epAfter,recorded={},{}
    for i=#d.ledger,1,-1 do
        local e=d.ledger[i]
        if (e.kind=='loot' or (e.kind=='points' and (e.delta~=0 or e.manual==1 or e.boss))) and not e.decay then rows[#rows+1]={kind='points',event=e,raidID=raidFor[e.id]}
        elseif e.kind=='decay' then rows[#rows+1]={kind='decay',event=e,raidID=raidFor[e.id]} end
        if e.kind=='points' and e.currency=='ep' and d.players[e.main] then
            epAfter[e.main]=e.before or ((epAfter[e.main] or d.players[e.main].ep)-e.delta)
            if e.boss then
                local t=recorded[e.boss] or {};recorded[e.boss]=t;t[e.main]=true
            end
        elseif e.kind=='boss' then
            if not e.bossAccounting and e.assessments and e.epValues then
                local flags={}
                for _,r in ipairs(e.assessments) do if r.main and d.players[r.main] and not (recorded[e.id] and recorded[e.id][r.main]) then
                    local t=flags[r.main] or {};flags[r.main]=t
                    for _,k in ipairs(M.BossFlags) do if r[k] then t[k]=true end end
                end end
                local mains={};for main in pairs(flags) do mains[#mains+1]=main end;table.sort(mains)
                for j=#mains,1,-1 do
                    local main=mains[j];local delta,mixed,reasons=bossAmounts(flags[main],e.epValues)
                    if delta==0 and mixed then
                        local ep=epAfter[main] or d.players[main].ep
                        local row={kind='points',scope='main',boss=e.id,raid=e.raid,time=e.time,actor=e.actor,actorMain=e.actorMain,
                            main=main,currency='ep',delta=0,before=ep,after=ep,reason=bossReason(e.name,reasons)}
                        rows[#rows+1]={kind='points',event=row,raidID=e.raid};changedRaids[e.raid]=true
                    end
                end
            end
            recorded[e.id]=nil
        end
    end
    -- Only a raid displayed in History separates outside activity. Closed
    -- raids without point activity and standalone decays are not boundaries.
    local gap='outside:0'
    local cursor=1
    for i=#rows,1,-1 do
        local row=rows[i]
        row.order=position[row.event.id or row.event.boss]
        while cursor<=row.order do
            local event=d.ledger[cursor];local raid=d.raids[event.id]
            if raid and (changedRaids[event.id] or not raid.finish) then gap='outside:'..event.id end
            cursor=cursor+1
        end
        row.gapID=gap
    end
    return rows,changedRaids,position
end
-- Rebuild legacy materialized end times only from actual recorded raidEnd events.
function M.RepairRaidEnds(d,step)
    for _,e in ipairs(d.ledger or {}) do if step then step() end;if e.kind=='raidEnd' then
        local r=d.raids[e.raid]
        if r then r.finish=r.finish or e.time;if d.activeRaid==e.raid then d.activeRaid=nil;d.lastRaid=e.raid end end
    end end
end
function M.HistoryFolders(d)
    local folders,byID={},{}
    local activity,changedRaids,position=M.ActivityHistory(d)
    local ends={};for _,e in ipairs(d.ledger) do if e.kind=='raidEnd' and e.raid then ends[e.raid]=ends[e.raid] or e.time end end
    for id,raid in pairs(d.raids) do
        local folder={id=id,name=raid.name,pendingStart=raid.pendingStart,time=raid.start,finish=ends[id] or raid.finish,owner=raid.owner,ongoing=not raid.pendingStart and not raid.finish,order=position[id] or 0,rows={},hasPointChanges=changedRaids[id] or false}
        byID[id]=folder;folders[#folders+1]=folder
    end
    for _,row in ipairs(activity) do
        local folder=byID[row.raidID]
        if not folder then
            local id=row.gapID
            folder=byID[id]
            if not folder then
                folder={id=id,outside=true,name='Outside raids',time=row.event.time,finish=row.event.time,order=row.order,rows={}}
                byID[id]=folder;folders[#folders+1]=folder
            else
                folder.time=math.min(folder.time,row.event.time);folder.finish=math.max(folder.finish,row.event.time)
            end
        end
        folder.rows[#folder.rows+1]=row
    end
    -- Replay position, not the writer-specific ID, also orders equal timestamps.
    table.sort(folders,function(a,b) return a.order>b.order end)
    return folders,byID
end
-- Non-player destinations are session outcomes, never character or account names.
M.LootDestinations={disenchanted='Disenchant',banked='Guild Bank'}
-- Automatic raid registration. Unconfirmed Mains stay as visible pending
-- rows, never as fabricated player accounts. Repeated scans are idempotent.
local function playerKey(value)
    return type(value)=='string' and value:match('^%s*(.-)%s*$'):lower() or nil
end
-- Build both exact and space/hyphen alias indexes once per scan. An alias
-- shared by multiple characters is unresolved, never proof of a guild guest.
local function addIdentity(index,name,value)
    local function add(t,key) if key then if t[key]~=nil then t[key]=false else t[key]=value end end end
    add(index.exact,A.Compat.NameKey(name));add(index.full,A.Compat.RosterNameKey(name))
end
local function lookupIdentity(index,name)
    local v=index.exact[A.Compat.NameKey(name)]
    if v==nil then v=index.full[A.Compat.RosterNameKey(name)] end
    return v or nil,v==false
end
-- Both rosters use the same verified identity. Historical event recipients and
-- the balances of the previous account do not follow a character that moves.
local function playerIndex(d)
    local index={}
    for id,p in pairs(d.players) do
        local name=playerKey(p.name or id)
        if not (d.retired and d.retired[id]) then
            if index[name]==nil then index[name]=id else index[name]=false end
        end
    end
    -- A returning main with changed capitalization must not create a second account.
    for id in pairs(d.retired or {}) do
        local name=playerKey(d.players[id] and d.players[id].name or id)
        if index[name]==nil then index[name]=id end
    end
    return index
end
local function noteAccount(d,byPlayer,member,directory)
    local note=M.MemberMain(d,member,directory)
    if not note then return nil,'Waiting for officer-confirmed Main' end
    local account=d.players[note] and note or byPlayer[playerKey(note)]
    if account==false then return nil,'Conflicting player names' end
    if d.retired and d.retired[account or note] then return nil,'Profile archived' end
    return account or note
end
local function refreshLabels(d,guild,byPlayer,directory)
    local labels={}
    for _,member in ipairs(guild or {}) do
        local note=M.MemberMain(d,member,directory)
        local id=note and (d.players[note] and note or byPlayer[playerKey(note)])
        if id and d.players[id] and not (d.retired and d.retired[id]) and playerKey(d.players[id].name or id)==playerKey(note) then
            if labels[id]==nil then labels[id]=note
            elseif labels[id]~=note then labels[id]=false end
        end
    end
    mainLabels[d]=labels
end
-- A waiting loot bid can become resolvable between roster events. Register
-- that one authenticated member without saving changes for unrelated raiders.
function M.RegisterRaider(d,name)
    local index=raidIdentities[d]
    local member=index and index[A.Compat.FullNameKey(name)]
    if not member or not member.main or member.pug then return end
    local main,character=member.main,member.character
    if d.retired and d.retired[main] then return end
    if not d.players[main] then
        d.players[main]={name=main,rank=member.rank or 'Raider',ep=0,gp=M.MIN_GP}
    end
    local class=A.Compat.ValidClass(member.class) and member.class or d.classes[character]
    if d.characters[character]~=main or d.classes[character]~=class then
        d.characters[character]=main;d.classes[character]=class
        if A.Sync then A.Sync.Dirty(d) end
    end
end
-- Passive refreshes update only the live identity lookup. The historical
-- links, accounts and classes are materialized by raid and loot operations.
function M.SyncRaid(d,roster,guild,actor,stamp,complete,readOnly)
    local available=M.Directory(d);local directory=available or {}
    local byPlayer,stored,liveGuild,byGUID=playerIndex(d),{exact={},full={}},{exact={},full={}},{}
    for name in pairs(d.characters) do addIdentity(stored,name,name) end
    for _,g in ipairs(guild) do
        addIdentity(liveGuild,g.name,g)
        if g.guid then if byGUID[g.guid]==nil then byGUID[g.guid]=g else byGUID[g.guid]=false end end
    end
    if complete==nil then complete=#guild>0 end
    refreshLabels(d,guild,byPlayer,directory)
    local members,seen,index={},{},{}
    raidIdentities[d]=index
    for _,entry in ipairs(roster) do
        local key=A.Compat.FullNameKey(entry.name)
        if key and not seen[key] then
            seen[key]=true
            local guildEntry,ambiguous=lookupIdentity(liveGuild,entry.name)
            if entry.guid then
                local matched=byGUID[entry.guid]
                if matched then guildEntry,ambiguous=matched,false
                elseif matched==false or (guildEntry and guildEntry.guid and guildEntry.guid~=entry.guid) then guildEntry,ambiguous=nil,true end
            end
            local pug=entry.otherGuild or (not guildEntry and complete and not ambiguous) or nil
            local class=entry.class or (guildEntry and guildEntry.class)
            local character,conflict=lookupIdentity(stored,entry.name)
            if not character and not conflict and guildEntry then character,conflict=lookupIdentity(stored,guildEntry.name) end
            local reason,main
            if pug then reason='Not a guild member'
            elseif not guildEntry then reason='Waiting for guild roster'
            elseif conflict then reason='Conflicting character records'
            else
                main,reason=noteAccount(d,byPlayer,guildEntry,directory)
                if main then
                    if not d.players[main] then byPlayer[playerKey(main)]=main end
                    if not character then character=guildEntry.name;addIdentity(stored,character,character) end
                end
            end
            local m={character=character or entry.name,liveName=entry.name,class=class,rank=guildEntry and guildEntry.rank,main=main or false,pug=pug,
                pending=not main,reason=reason,online=entry.online}
            members[#members+1]=m;index[A.Compat.FullNameKey(m.character)]=m;index[key]=m
            if not readOnly and main then M.RegisterRaider(d,entry.name) end
        end
    end
    if not readOnly and d.activeRaid then
        local raid=d.raids[d.activeRaid]; raid.members={}; raid.participants=raid.participants or {}
        for _,member in ipairs(members) do
            raid.members[#raid.members+1]=member.character
            local p=raid.participants[member.character]
            if not p then p={joined=stamp}; raid.participants[member.character]=p end
            p.player=member.main;p.pug=member.pug
        end
    end
    return members
end
-- Guild display order is independent of the frozen bid codes. Old clients
-- accept only 0..7. The role distinguishes main/0 from the existing alt/0.
-- Codes 1 and 5 are read only when displaying historical auctions.
local mainRanks={}
local bidRankNames={[1]='Newbie',[5]='Carry'}
for index,rank in ipairs({
    {name='Guild Master',code=7},
    {name='Officer',code=6},
    {name='Core Raider',code=4},
    {name='Raider',code=3},
    {name='Casual Raider',code=0},
    {name='Member',code=2},
}) do
    rank.index=index
    mainRanks[rank.name:lower()]=rank
    bidRankNames[rank.code]=rank.name
end
local altRanks={alt=true,['officer alt']=true}
function M.GuildRole(rank)
    local key=type(rank)=='string' and rank:match('^%s*(.-)%s*$'):lower() or ''
    local main=mainRanks[key]
    if main then return 'main',main.code,main.index end
    if altRanks[key] then return 'alt',0 end
    return 'unknown'
end
function M.BidRankName(role,code)
    if role=='alt' then return 'Alt' end
    if role=='main' then return bidRankNames[code] end
end
-- A read-only guild view; viewing guild members never registers accounts or awards points.
function M.GuildRows(d,guild,displayOnly)
    local directory=(displayOnly and A.Sync and A.Sync.DisplayDirectory(d)) or M.Directory(d) or {}
    local byCharacter,byPlayer={exact={},full={}},playerIndex(d)
    for character in pairs(d.characters) do
        addIdentity(byCharacter,character,character)
    end
    refreshLabels(d,guild,byPlayer,directory)
    local groups,seen={},{}
    for _,member in ipairs(guild or {}) do
        local identity=A.Compat.NameKey(member.name)
        if identity and not seen[identity] then
            seen[identity]=true
            local character,conflict=lookupIdentity(byCharacter,member.name)
            local account=not conflict and noteAccount(d,byPlayer,member,directory)
            local key=account and d.players[account] and account
            local main=key and M.DisplayMain(d,key) or account
            local groupKey=key and ('player:'..key) or (main and ('note:'..playerKey(main)))
            local pending=not groupKey
            groupKey=groupKey or ('pending:'..identity)
            local row=groups[groupKey]
            if not row then
                local player=key and d.players[key]
                row={key=key,main=main or 'Waiting for Main',pending=pending,characters={},ep=player and player.ep or 0,gp=player and player.gp or M.MIN_GP}
                row.pr=M.Priority(row.ep,row.gp);groups[groupKey]=row
            end
            row.characters[#row.characters+1]={character=character or member.name,class=member.class or (character and d.classes[character]),rank=member.rank or 'Unknown',rankIndex=member.rankIndex or math.huge,online=member.online}
        end
    end
    local rows={}
    for _,row in pairs(groups) do
        table.sort(row.characters,function(a,b)
            local ar,br=M.GuildRole(a.rank)=='main',M.GuildRole(b.rank)=='main'
            if ar~=br then return ar end
            if not ar then
                local ac,bc=a.class or 'ZZZZ',b.class or 'ZZZZ'
                if ac~=bc then return ac<bc end
                return a.character:lower()<b.character:lower()
            end
            local function matches(c)
                return playerKey(c.character)==playerKey(row.main) or playerKey(c.character:match('^[^-]+'))==playerKey(row.main)
            end
            local am,bm=matches(a),matches(b)
            if am~=bm then return am end
            if a.rankIndex~=b.rankIndex then return a.rankIndex<b.rankIndex end
            return a.character<b.character
        end)
        row.primary=row.characters[1]
        local role,_,order=M.GuildRole(row.primary.rank)
        row.mainCharacter=role=='main' and row.primary or nil
        row.rank=row.mainCharacter and row.mainCharacter.rank or 'Main unavailable';row.rankIndex=order or math.huge;row.alts={}
        for _,character in ipairs(row.characters) do if M.GuildRole(character.rank)=='alt' then row.alts[#row.alts+1]=character end end
        rows[#rows+1]=row
    end
    table.sort(rows,function(a,b)
        if a.rankIndex~=b.rankIndex then return a.rankIndex<b.rankIndex end
        if a.pr~=b.pr then return a.pr>b.pr end
        if a.main~=b.main then return a.main<b.main end
        return a.primary.character<b.primary.character
    end)
    return rows
end
-- Extend only the Guild page's copy of the roster. A missing link is not proof of departure.
function M.AccountRows(d,guild,mode,query,ready)
    local rows=M.GuildRows(d,guild,true)
    if mode=='all' or mode=='unlinked' then
        local linked,history,counts={},{},{}
        for _,row in ipairs(rows) do if row.key then linked[row.key]=true end end
        for char,key in pairs(d.characters) do
            local list=history[key] or {};history[key]=list;list[#list+1]=char
        end
        for key,p in pairs(d.players) do
            local name=playerKey(p.name or key);counts[name]=(counts[name] or 0)+1
            local archived=d.retired and d.retired[key]
            if not linked[key] and (not archived or (mode=='unlinked' and A.Access.CanEdit(d))) then
                rows[#rows+1]={key=key,main=M.DisplayMain(d,key),unlinked=true,archived=archived,
                    rank=not ready and 'Unverified' or archived and 'Archived' or 'No guild link',rankIndex=math.huge,
                    characters={},alts={},primary={character=key},ep=p.ep,gp=p.gp,pr=M.Priority(p.ep,p.gp)}
            end
        end
        if mode=='unlinked' and d.retired and A.Access.CanEdit(d) then
            local returning={}
            for _,member in ipairs(guild) do
                local note=M.MemberMain(d,member)
                if note then returning[playerKey(note)]=true end
            end
            for key,v in pairs(d.retired) do
                if not d.players[key] and returning[playerKey(key)] then
                    rows[#rows+1]={key=key,main=key,unlinked=true,archived=v,
                        rank=ready and 'Removed' or 'Unverified',rankIndex=math.huge,
                        characters={},alts={},primary={character=key},ep=0,gp=M.MIN_GP,pr=0}
                end
            end
        end
        for _,row in ipairs(rows) do
            if row.key then
                row.duplicate=(counts[playerKey(row.main)] or 0)>1
                row.previous=history[row.key];if row.previous then table.sort(row.previous) end
            elseif not row.pending then row.noteOnly=true end
        end
    end
    query=(query or ''):lower()
    local filtered={}
    for _,row in ipairs(rows) do
        if mode~='unlinked' or row.unlinked then
            local match=query=='' or row.main:lower():find(query,1,true) or (row.key or ''):lower():find(query,1,true)
            if not match then for _,c in ipairs(row.characters) do if c.character:lower():find(query,1,true) then match=true;break end end end
            if not match then for _,c in ipairs(row.previous or {}) do if c:lower():find(query,1,true) then match=true;break end end end
            if match then filtered[#filtered+1]=row end
        end
    end
    return filtered
end
function M.RaidRows(d,members)
    local names,rows,live={},{},{}
    for _,m in ipairs(members or {}) do
        if not m.pending then names[#names+1]=m.character;live[m.character]=m
        else rows[#rows+1]={character=m.character,player=m.pug and 'PUG' or m.reason=='Waiting for guild roster' and m.reason or 'Waiting for Main',key=nil,rank=m.pug and 'PUG' or 'Pending',
            priority=-1,ep=0,gp=m.pug and 0 or M.MIN_GP,pr=0,class=m.class,pending=true,pug=m.pug,reason=m.reason} end
    end
    for _,r in ipairs(M.Standings(d,names,live)) do rows[#rows+1]=r end
    return rows
end
