-- texlua tests/raid20.lua release100. Exercise the real slash handler and network.
return function(chars,names,main,switched,notes,aid,bid,clock,ticks,wait,all,link,make)
 local a,b=chars[1],chars[11];local d=a.Data()
 for _,i in ipairs({1,2,11,12,21}) do
    local c=chars[i];local print=c.Print
    assert(loadfile('RedoubtRaidTool/Core.lua','t',c.env))('RRT',c)
    c.Print=print;c.SyncRaid(false)
 end
 local R=a.Rules;local rules=R.Defaults();rules.referenceGP=200;rules.attendanceEP=16
 assert(not pcall(chars[2].Rules.Save,chars[2].Data(),rules))
 assert(not chars[2].Command('progress 50') and not chars[12].Command('progress 50') and not chars[21].Command('progress 50'))
 for _,k in ipairs({'attendanceEP','referenceGP'}) do
    for _,v in ipairs({-1,2.1,math.huge}) do
        local bad=a.Model.Copy(rules);bad[k]=v;assert(not pcall(R.Save,d,bad))
    end
 end
 R.Save(d,rules)
 wait('settings replicated',function()return all(function(c)local v=c.Data().rules;return v and v.attendanceEP==16 and v.referenceGP==200 end)end)
 local ar={};for i=1,10 do ar[i]={character=names[i],present=i~=9} end
 a.Standby.SetAuto(false);assert(not a.Standby.Config().auto)
 a.Standby.SetAuto(true);a.Standby.SetPercent(50);a.Standby.Config().list={main[21]}
 assert(a.Standby.Config().pct==50 and a.Standby.Config().auto)
 local att=a.Model.Attendance(d,ar,names[1],clock());a.Sync.Commit(d)
 wait('attendance and standby',function()return all(function(c)
    local p=c.Data().players
    return p[main[1]].ep==16 and p[main[9]].ep==0 and p[main[21]] and p[main[21]].ep==8
 end)end)
 assert(att.epPerMain==16 and not pcall(a.Model.Attendance,d,ar,names[1],clock()))
 local prior=#d.ledger
 for _,cmd in ipairs({'progress','progress 0','progress -2','progress 2x','progress 100000000'}) do
    assert(not a.Command(cmd) and #d.ledger==prior and d.players[main[1]].ep==16)
 end
 -- Player 10 leaves for B, 20 joins A late. 18 and 19 in B share one account.
 switched[10]=2;switched[20]=1
 assert(a.Command('progress 50'),a.msgs[#a.msgs])
 local envelope=a.Sync.lastEntry;local rows=envelope.body.op.events
 assert(a.Journal.ProgressBatch(rows) and #rows==10 and a.Compact84.Live(envelope))
 local check=a.Model.Copy(rows);check[2].main=check[1].main
 assert(not a.Journal.ProgressBatch(check))
 wait('late joiner and observer',function()return all(function(c)
    local p=c.Data().players
    return p[main[20]].ep==50 and p[main[9]].ep==50 and p[main[1]].ep==66
      and p[main[10]].ep==16 and p[main[11]].ep==0 and p[main[21]].ep==8
 end)end)
 for _,c in ipairs(chars) do
    local n=0;for _,line in ipairs(c.msgs) do if line:find('Progress: +50 EP for 10 players.',1,true) then n=n+1 end end
    assert(n==1,'wrong progress notice count on '..c.Compat.Actor()..': '..n)
    assert(not c.Sync.FullPut(envelope))
 end
 assert(b.Command('progess 3'),b.msgs[#b.msgs])
 wait('second raid progress',function()return all(function(c)
    local p=c.Data().players
    return p[main[18]].ep==3 and p[main[10]].ep==19 and p[main[20]].ep==50
 end)end)
 assert(a.Command('progress 2.5'))
 wait('repeat progress',function()return all(function(c)return c.Data().players[main[1]].ep==68.5 end)end)
 local n=0
 for _,row in ipairs(a.Model.ActivityHistory(d)) do
    local e=row.event
    if e.progress then assert(e.reason=='Progress' and e.character and e.raid==(e.delta==3 and bid or aid));n=n+1 end
 end
 assert(n==29)
 print('PASS: permissions, atomic progress, late join/leave, shared alts, both raids and 3 observers')
 -- A change made mid-auction must leave the announced 200 x 0.75 intact.
 local item=assert(a.Loot.Start(link,0,1));local sid=item.id
 assert(item.prices.ALL.cost==150 and item.prices.ALL.referenceGP==200)
 rules.attendanceEP=0;rules.referenceGP=300;rules.referenceIlvl=99;R.Save(d,rules)
 assert(R.Quote(d,{itemLevel=100,equipLoc='INVTYPE_SHOULDER',quality=4}).cost==232)
 a.Loot.Bid('+',names[2]);ticks(math.max(0,item.endsAt-clock()+.2))
 a.Loot.Finish(item);a.Loot.Assign(item,names[2]);a.Loot.Confirm(item)
 wait('frozen GP after change',function()return all(function(c)
    local p=c.Data();local s=p.lootSessions and p.lootSessions[sid]
    return s and s.gp==150 and p.players[main[2]].gp==200 and p.rules.referenceGP==300
 end)end)
 local br={};for i=11,19 do br[#br+1]={character=names[i],present=true} end
 local second=b.Model.Attendance(b.Data(),br,names[11],clock());b.Sync.Commit(b.Data())
 assert(second.epPerMain==0)
 wait('same guild fingerprint',function()
    local root=a.FullHistory.ReadyRoot()
    return root and all(function(c) local p=c.Data()
        return p.raids[bid].attendance and p.raids[bid].attendance.epPerMain==0 and
         p.raids[aid].attendance.epPerMain==16 and p.players[main[18]].ep==3 and c.FullHistory.ReadyRoot()==root
    end)
 end,140)
 local backup=a.Backup.Create(d,{},'Guild',clock());local db=a.Backup.Read(backup).database
 assert(db.lootSessions[sid].quote.referenceGP==200 and db.rules.referenceGP==300)
 db.lootSessions[sid].quote.referenceGP=300
 assert(not pcall(a.Backup.Create,db,{},'Guild',clock()))
 local new=make(23);new.SyncRaid=nil;chars[23]=new;new.Sync.RefreshHistory()
 wait('new member full sync',function()
    return not new.HistorySync.run and new.FullHistory.ReadyRoot() and new.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot()
 end,240)
 local p=new.Data()
 assert(p.players[main[1]].ep==68.5 and p.players[main[2]].gp==200 and p.raids[aid].attendance.epPerMain==16)
 print('PASS: variable attendance + standby, pricing, confirmation, backup and full history replay')
end
