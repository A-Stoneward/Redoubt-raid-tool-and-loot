-- texlua tests/raid20.lua release109
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link)
 local d,L,E,D=a.Data(),a.Loot,a.env,a.Consumables
 local bags={[13510]=1,[12451]=10,[9187]=4,[250328]=2,[13452]=1,[250337]=6,[12460]=10,
     [250335]=10,[13445]=10,[3826]=10,[250068]=14,[12404]=10,[21151]=10,[247755]=10}
 local function count(id)return bags[id] or 0 end
 local sp=D.classes[9][4]
 local reads=0
 local p=D.Supplies(sp,'Molten Core',false,function(id)
    if id==13452 then reads=reads+1 end
    return count(id)
 end)
 assert(p.total==13 and #p.rows==13 and p.ready==9 and p.partial==3 and p.missing==1)
 local deficits={['flask:']=1,['elixir:AGI']=3,['elixir:Crit']=3,['special:Arthas']=10}
 for _,r in ipairs(p.rows) do
    assert(r.need==deficits[r.key],r.key)
    deficits[r.key]=nil
 end
 -- One stack of Mongoose counts toward both Agility and Crit.
 assert(not next(deficits) and reads==1)
 local incomplete=D.Supplies(sp,'Molten Core',false,function(id)
    if id~=13452 then return count(id) end
 end)
 assert(incomplete.unknown==2 and incomplete.partial==1)
 for _,r in ipairs(incomplete.rows) do
    if r.key=='elixir:AGI' or r.key=='elixir:Crit' then
        assert(r.status=='unknown' and r.have==6 and not r.need)
    end
 end
 bags[13510],bags[13452],bags[9088]=2,4,10
 assert(D.Supplies(sp,'Molten Core',false,count).ready==13)
 local specs=0
 for _,cls in ipairs(D.classes) do for i=2,#cls do
    specs=specs+1
    for _,zone in ipairs({'Molten Core','Hyjal Summit'}) do
        local unknown=D.Supplies(cls[i],zone,true,function()end)
        assert(unknown.total>0 and unknown.total==unknown.unknown)
        for _,r in ipairs(unknown.rows) do assert(not r.need) end
        bags={}
        local plan=D.Supplies(cls[i],zone,true,count)
        assert(plan.missing==plan.total and plan.total==unknown.total)
        for _,r in ipairs(plan.rows) do
            local id=r.items[1].item.itemID
            if id then
                assert(r.status=='missing' and r.have==0 and r.need==r.target)
                bags[id]=r.target
            else
                assert(r.status=='na' and not r.need)
            end
        end
        local full=D.Supplies(cls[i],zone,true,count)
        assert(full.ready==plan.total and #full.rows==#plan.rows,cls[1]..' '..cls[i][1])
        for _,r in ipairs(full.rows) do assert(not r.need) end
    end
 end end
 assert(#D.classes==9 and specs==28)
 print('PASS: supplies 9/13 -> 13/13, shared effects, unknown and empty bags, 28 specs in two raids')
 local warning
 a.UI={MainWarning=function(names)warning=names end,Refresh=function()end}
 local notes={}
 for i,name in ipairs(names) do notes[a.Compat.RosterNameKey(name)]={main=main[i]} end
 local second=a.Compat.RosterNameKey(names[2]);notes[second]={main=false}
 a.Sync.PublishNotes(d,notes);ticks(2.4)
 assert(warning==names[2],tostring(warning))
 local getRaid=a.Compat.RaidRoster
 a.Compat.RaidRoster=function()
    local rows=getRaid();rows[2].otherGuild=true
    rows[#rows+1]={name='Not Guilded',guid='Player-Unverified'}
    return rows
 end
 ticks(2.2);assert(not warning);a.Compat.RaidRoster=getRaid
 local leader=E.UnitIsGroupLeader;E.UnitIsGroupLeader=function()return false end
 ticks(2.2);assert(not warning);E.UnitIsGroupLeader=leader
 ticks(2.2);assert(warning==names[2])
 notes[second]={main=main[2]};a.Sync.PublishNotes(d,notes);ticks(2.3);assert(not warning);a.UI=nil
 print('PASS: RL warning, leadership and Officer Note changes')
 local bagClick,shift,ctrl=nil,true,true
 E.IsShiftKeyDown=function()return shift end;E.IsControlKeyDown=function()return ctrl end
 E.ContainerFrameItemButton_OnModifiedClick=function()end
 E.hooksecurefunc=function(k,f)if k=='ContainerFrameItemButton_OnModifiedClick' then bagClick=f end end
 E.C_Container.GetContainerNumSlots=function(b)return b==0 and 2 or 0 end
 E.C_Container.GetContainerItemInfo=function(b,s)if b==0 and s<=2 then return {stackCount=1,hyperlink=link,isLocked=false} end end
 E.ItemLocation.CreateFromBagAndSlot=function(_,b,s)return {slot=s} end
 E.C_Item.GetItemGUID=function(loc)return 'Item-1-Copy'..loc.slot end
 a.Safe=function(fn)fn()end
 L.Init()
 local function click(slot)
    bagClick({GetID=function()return slot end,GetBagID=function()return 0 end},'LeftButton')
    return L.Active(d)
 end
 a.Drops.Scan()
 wait('original drop',function()return all(function(c)local v=c.Data().raids[rid].drops;return v and #v==1 end)end)
 local s=L.Start(link,0,1,{order=1,unit=1,record=d.raids[rid].drops[1],item='item:16868'})
 local key=s.dropKey
 local function opened(s)
    assert(not next(s.bids) and not s.choice and s.endsAt==s.startedAt+a.Rules.BidSeconds(d))
    wait('clean auction',function()return all(function(c,i)
        local offer=c.Group.ActiveOffer()
        if i>20 then return not offer end
        return offer and offer.sid==s.id and #offer.r==0
    end)end)
 end
 local function close(s)
    ticks(math.max(0,s.endsAt-clock()+.2));s=d.lootSessions[s.id];L.Finish(s);ticks(.8);return s
 end
 opened(s)
 local stale=a.Group.repeatOpen.msg
 for i=1,20 do chars[i].Loot.Bid('+',names[2]) end
 ticks(2);ctrl=false;assert(click(1)==s);ctrl=true
 assert(not pcall(click,2) and L.Active(d)==s)
 local t=click(1);assert(t.id>s.id and not d.lootSessions[s.id] and t.dropKey==key and t.endsAt>s.endsAt)
 opened(t)
 for i=2,20 do local g=chars[i].Group;g.Receive(g.prefix,stale,'RAID',names[1]);assert(g.ActiveOffer().sid==t.id and #g.TabSessions()==1) end
 L.Bid('+',names[2]);t=close(t);assert(t.choice)
 local pending=a.Model.Copy(chars[2].Group.TabSessions()[1])
 local u=click(1);opened(u)
 pending.id=pending.id:match(':(loot%-.+)$');pending.t='L';pending.season=a.season;pending.at=clock()
 chars[2].Group.Accept(pending,names[1]);assert(#chars[2].Group.TabSessions()==1)
 for _,env in pairs(a.Sync.store.entries) do
    local op=env.body.op or {};assert(not op.loot and not op.bidChanges)
 end
 assert(not next(a.Backup.Profile(d).lootSessions or {}))
 L.Bid('+',names[2]);u=close(u);assert(L.Confirm(u))
 local gp=u.gp
 wait('original charge',function()return all(function(c)return c.Data().players[main[2]].gp==50+gp end)end)
 a.Model.MainPoints(d,main[2],'gp',4,'independent charge',names[1],clock());a.Sync.Commit(d)
 local x=click(2);opened(x);assert(x.guid~=u.guid and not x.dropKey)
 x=close(x);assert(L.Dispose(x,'banked'))
 local y=click(1);opened(y)
 assert(y.dropKey==key and d.lootSessions[x.id].status=='banked')
 wait('previous charge withdrawn',function()return all(function(c)
    local db=c.Data();return db.players[main[2]].gp==54 and not (db.lootSessions or {})[u.id]
 end)end,70)
 L.Bid('+',names[3]);y=close(y);assert(L.Confirm(y))
 local function final(db)
    if db.players[main[2]].gp~=54 or db.players[main[3]].gp~=50+gp then return false end
    local seen,n={},0
    for id in pairs(db.lootSessions or {}) do seen[id]=true;n=n+1 end
    if n~=2 or not seen[y.id] or not seen[x.id] then return false end
    for _,e in ipairs(db.ledger) do if e.undoLoot or e.lootSession and e.lootSession~=y.id then return false end end
    return true
 end
 wait('single final GP and copy',function()return all(function(c)return final(c.Data()) end)end)
 for _,c in ipairs(chars) do
    local rows=c.Drops.AwardHistory(c.Data());assert(#rows==2)
    for _,r in ipairs(rows) do if r.lootSession==y.id then assert(r.source=='General Drakkisath') end end
 end
 assert(final(a.Backup.Read(a.Backup.Create(d,{},'Guild',clock())).database))
 assert(final(a.Journal.Project(a.Sync.store.entries)))
 a.Model.EndRaid(d,names[1],clock());ticks(4)
 chars[22]=make(22,nil,a.Model.Copy(chars[22].db));assert(final(chars[22].Data()))
 chars[23]=make(23);local fresh=chars[23];fresh.Sync.RefreshHistory()
 wait('empty history recovery',function()return not fresh.HistorySync.run and fresh.FullHistory.ReadyRoot() and fresh.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot() end,220)
 assert(final(fresh.Data()))
 print('PASS: exact bag copy during bidding, pending, after award; late open/close; replay, export, reload, empty guild observer')
end
