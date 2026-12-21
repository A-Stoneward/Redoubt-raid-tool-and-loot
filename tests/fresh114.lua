-- Real login events on an officer with an out-of-date profile. In particular
-- never publish an observation captured before discovery or during a gap.
return function(make,names,main,ranks,clock,advance)
 local source=make(21)
 source.SyncRaid=nil
 local d=source.Data()
 source.Model.AddPlayer(d,names[2],main[2],0,50,names[21],clock(),'Member','WARRIOR')
 source.Sync.Commit(d)
 source.Model.MainPoints(d,main[2],'ep',31,'Missing award',names[21],clock())
 source.Sync.Commit(d)
 local last=source.Sync.lastEntry
 source.Sync.jobs={};source.Sync.queue={}
 local key=source.Compat.RosterNameKey(names[2])
 local wire,published={},{}
 local c,s,h
 local function capture(i,b)
    b.env.SendAddonMessage=function(pre,msg,ch,to)
        wire[#wire+1]={i,pre,msg,ch,to}
        return true
    end
 end
 local function login(saved,reload)
    c=make(1,nil,saved);s=c.Sync;h=c.HistorySync;capture(1,c)
    local output=c.Print
    assert(loadfile('RedoubtRaidTool/Core.lua','t',c.env))('RRT',c)
    c.Print=output
    local publish=c.MainDirectory.Publish
    c.MainDirectory.Publish=function(rows)
        assert(h.reviewed and not h.run and not s.HistoryBlocked() and s.store.entries[last.id])
        assert(c.FullHistory.ReadyRoot()==source.FullHistory.ReadyRoot())
        if rows[key] then published[#published+1]=rows[key].main end
        publish(rows)
    end
    s.frame:OnEvent('PLAYER_LOGIN')
    h.World(not reload,reload)
    c.SyncRaid(false,true)
 end
 local function step()
    advance(.05)
    for _,b in ipairs({c,source}) do
        b.Sync.frame:OnUpdate(.05)
        assert(not b.Sync.lastError,b.Sync.lastError)
    end
    local q=wire;wire={}
    for _,p in ipairs(q) do
        local i,pre,msg,ch,to=table.unpack(p)
        local j=i==1 and 21 or 1
        local b=j==1 and c or source
        if ch=='GUILD' or ch=='WHISPER' and b.Compat.RosterNameKey(to)==b.Compat.RosterNameKey(names[j]) then
            b.Sync.Receive(pre,msg,ch,names[i])
        end
    end
 end
 local function wait(condition)
    for i=1,1800 do if condition() then return end;step() end
    error(c.MainDirectory.Debug()..' / '..s.HistoryStatus())
 end
 local function saved()
    s.frame:OnEvent('PLAYER_LOGOUT');return c.Model.Copy(c.db)
 end
 capture(21,source)
 main[2]='Before discovery'
 login(nil,false)
 assert(not s.notes[key] and c.Model.AuthorMain(c.Data(),names[2])==main[2])
 assert(s.MainStatus():find('links from Officer Notes',1,true) and s.MainStatus():find('waiting for history before sharing',1,true))
 for i=1,25 do step() end
 assert(h.run and not next(published) and not s.notes[key])
 main[2]='After discovery'
 wait(function()return s.notes[key] end)
 assert(#published==1 and published[1]==main[2] and s.notes[key].value.main==main[2])
 assert(s.MainStatus():find('confirmed character links',1,true) and not s.MainStatus():find('waiting for history',1,true))
 assert(not s.own and not c.MainDirectory.pending and c.Data().players.AccountB.ep==31)
 print('PASS: stale officer waits for missing EP, then reads the server roster again')
 for i=1,100 do step() end
 login(saved(),true)
 for i=1,100 do step() end
 assert(not h.login and not h.run and #published==1 and not s.own)
 print('PASS: unchanged reload performs no extra history request or directory write')
 main[2]='Changed during reload'
 login(saved(),true)
 assert(not h.reviewed and #published==1)
 wait(function()return #published==2 end)
 assert(published[2]==main[2] and not s.own)
 local root=c.FullHistory.ReadyRoot()
 s.store.conflict=true
 main[2]='Never send this'
 s.frame:OnEvent('GUILD_ROSTER_UPDATE');c.SyncRaid(false,true)
 for i=1,80 do step() end
 assert(#published==2 and s.notes[key].value.main==published[2] and c.MainDirectory.pending)
 main[2]='Fresh after repair'
 s.store.conflict=nil
 wait(function()return #published==3 end)
 assert(published[3]==main[2] and not s.own and c.FullHistory.ReadyRoot()==root)
 assert(c.Journal.Equal(s.store.entries,source.Sync.store.entries))
 print('PASS: changed reload verifies the current root and a conflict never publishes a stale observation')
end
