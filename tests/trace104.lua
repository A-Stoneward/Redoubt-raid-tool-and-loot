-- Two real addon instances. Fault injection is limited to transport.
return function(chars,make,names,main,ticks,clock)
 local function trial(mode,streams)
    local a,b=make(1),make(2)
    chars[1]=a;chars[2]=b;a.SyncRaid=nil;b.SyncRaid=nil
    local d=a.Data()
    local notes={};for i,name in ipairs(names) do notes[a.Compat.RosterNameKey(name)]={main=main[i]} end
    a.Sync.PublishNotes(d,notes);a.Model.SyncRaid(d,a.Roster(),a.GuildMembers(),names[1],clock(),true);a.Sync.Commit(d)
    ticks(14)
    local function add(i)
        local reason='Test'..i
        -- A single compact parent fits in one packet. Force a second part
        -- for the transport-loss test without manufacturing extra parents.
        if mode=='fragment' and i==100 then
            for n=1,3 do reason=reason..a.HistoryHash.Hash(reason):sub(1,60) end
        end
        a.Model.MainPoints(d,main[2],'gp',1,reason,names[1],clock())
        a.Sync.Commit(d)
    end
    for i=1,streams do
        a.Sync.own=nil;a.db.historyWriterStreams={};add(i);ticks(4)
    end
    ticks(6)
    assert(a.FullHistory.ReadyRoot() and a.FullHistory.ReadyRoot()==b.FullHistory.ReadyRoot())
    local saved=b.Model.Copy(b.db)
    saved.ui.syncDebug=true;saved.profiles.Guild.players[main[2]].gp=899
    local review=make(2,nil,saved)
    assert(review.SyncDebug.Text():find('GP 899 ->',1,true) and review.Data().players[main[2]].gp~=899)
    local old=b.Sync.Receive;b.Sync.Receive=function() end
    add(100);ticks(3);b.Sync.Receive=old
    local lost=a.Sync.lastEntry;assert(lost and not b.Sync.store.entries[lost.id])
    for _,c in ipairs(chars) do
        c.db.ui.syncDebug=mode~='off';c.db.ui.syncMeasurements=true
    end
    local dropped,serial=0,nil
    local send=a.HistorySync.io.packet
    a.HistorySync.io.packet=function(o,...)
        if o.k=='streamEnd' and (mode=='noEnd' or mode=='idle') then dropped=dropped+1;return end
        local j=send(o,...)
        if o.k=='batch' and mode=='fragment' and not serial then serial=j.serial end
        return j
    end
    local recv=b.Sync.Receive
    b.Sync.Receive=function(pre,m,...)
        if serial and m:find('|r|'..serial..'|2|',1,true) then dropped=dropped+1;return end
        return recv(pre,m,...)
    end
    local ack=b.HistorySync.io.packet
    b.HistorySync.io.packet=function(o,...)
        if o.k=='stored85' and mode=='ack' and dropped==0 then dropped=1;return end
        return ack(o,...)
    end
    b.HistorySync.Start(mode=='full' and 'full' or 'login')
    local r=b.HistorySync.run
    local waiting
    for _=1,320 do
        ticks(1)
        if mode=='fragment' and dropped>0 and not waiting then waiting=b.SyncDebug.Text() end
        if mode=='during' and r.applied and dropped==0 then
            add(101);dropped=1
        end
        if mode=='overlap' and r.applied and dropped==0 then
            b.Gossip.expect[b.Compat.RosterNameKey(names[1])]=b.env.GetTime()
            a.HistorySync.io.entry(lost,b.Compat.RosterNameKey(names[2]),1,nil,true)
            dropped=1
        end
        if not b.HistorySync.run then break end
    end
    local report=b.SyncDebug.Text()
    local function has(needle)assert(report:find(needle,1,true),needle..' missing: '..report) end
    assert(not b.HistorySync.run,report)
    if mode=='off' then assert(not r.trace and not report:find('Protocol',1,true));return end
    has('Fingerprint start/target/current');has('RX batch');has('Peak:')
    if mode=='noEnd' or mode=='idle' then
        assert(dropped>0);assert(b.HistorySync.last:find('partial',1,true))
        has('waiting for streamEnd');has('1/1 in store');has('(match)')
        assert(not report:find('local content check',1,true))
        if mode=='noEnd' then has('240 s (login)');has('own TX fragment');has('repeat=')
        else has('110 s') end
    else
        assert(not b.HistorySync.last:find('partial',1,true),report)
        if mode=='ack' then assert(dropped==1);has('RX batchStatus') end
        if mode=='fragment' then assert(waiting and waiting:find('1 missing',1,true),waiting) end
        if mode=='overlap' then has('duplicates 1');has('background=1');has('new 1');has('RX Background') end
        if mode=='during' then
            assert(dropped==1 and b.Sync.store.entries[a.Sync.lastEntry.id])
            has('local revisions since selection 2')
        end
        if mode=='normal' then
            has('ACK last received/submitted -/1')
            ticks(2)
            assert(a.SyncDebug.Text():find('TX streamEnd',1,true))
        end
    end
    assert(b.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot() and b.FullHistory.ReadyRoot())
    print('PASS',mode,b.HistorySync.last,('%.1fs'):format(b.env.GetTime()-r.start))
 end
 for _,case in ipairs({'normal','off','noEnd','idle','ack','fragment','overlap','during','full'}) do trial(case,case=='idle' and 1 or 9) end
end
