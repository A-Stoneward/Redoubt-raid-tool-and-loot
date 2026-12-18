-- Run via texlua tests/raid20.lua release103. 20 raiders and 3 out-of-raid readers.
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link)
 local d,R,M,S,C,E=a.Data(),a.Rules,a.Model,a.Sync,a.Compat,a.env
 for loc,cost in pairs({WEAPON=120,WEAPONMAINHAND=120,WEAPONOFFHAND=60,CASE=0,['2HWEAPON']=240}) do
    local q=R.OfferPrices(d,{item='item:200',quality=4,itemLevel=100,equipLoc='INVTYPE_'..loc})
    if loc=='CASE' then assert(q.ALL.cost==0) else
        assert(q.HUNTER.cost==20 and R.BidQuote(q.HUNTER,.25).cost==5 and q.WARRIOR.cost==cost)
        assert(R.PriceText(q,.25):find('Hunter: 20 GP MS / 5 GP OS',1,true))
    end
 end
 local held=R.OfferPrices(d,{item='item:200',quality=4,itemLevel=100,equipLoc='INVTYPE_HOLDABLE'})
 assert(held.ALL.cost==60)
 local getClass,getItem=E.UnitClass,E.GetItemInfo
 E.UnitClass=function(u) if u=='raid2' then return 'Hunter','HUNTER',3 end;return getClass(u) end
 E.GetItemInfo=function()return 'Test weapon',link,4,100,60,'Weapon','Axe',1,'INVTYPE_2HWEAPON',1,0,2,1 end
 local L=a.Loot;local s=L.Start(link,0,1)
 L.Bid('os',names[2]);ticks(16);s=d.lootSessions[s.id];L.Finish(s)
 assert(s.choice and s.choice.quote.cost==5 and L.Confirm(s))
 wait('Hunter OS from Warrior ML',function()return all(function(c)
    local x=c.Data();return x.players[main[2]].gp==55 and x.lootSessions and x.lootSessions[s.id] and x.lootSessions[s.id].gp==5
 end)end)
 E.UnitClass=getClass;E.GetItemInfo=getItem
 local tip={lines={},callbacks={}}
 function tip:HookScript(k,f) self.callbacks[k]=f end
 function tip:AddLine(s) self.lines[#self.lines+1]=s end
 function tip:GetItem()return 'Test',link end
 function tip:SetHyperlink() self.callbacks.OnTooltipCleared(self);self.callbacks.OnTooltipSetItem(self) end
 E.GameTooltip=tip;a.ItemPrice.Init()
 tip:SetHyperlink();tip.callbacks.OnTooltipSetItem(tip)
 assert(#tip.lines==1 and tip.lines[1]=='Redoubt: MS 75 GP / OS 19 GP')
 E.UnitClass=function()return 'Hunter','HUNTER' end
 a.ItemPrice.Hyperlink(tip,link,{sid=s.id})
 assert(#tip.lines==2 and tip.lines[2]=='Redoubt: MS 20 GP / OS 5 GP')
 E.GetItemInfo=function()end;tip:SetHyperlink();assert(#tip.lines==2)
 E.UnitClass=getClass;E.GetItemInfo=getItem
 local function note(i,name)
    S.PublishNotes(d,{[C.RosterNameKey(names[i])]={main=name}})
 end
 local function adjust(player,delta,reason)
    local e=M.MainPoints(d,player,'ep',delta,reason,names[1],clock(),(a.GuildMembers()))
    S.Commit(d);return e
 end
 -- A database inherited from an older client can contain two exact IDs.
 d.players.rolland={name='rolland',rank='Member',ep=0,gp=50}
 d.players.Rolland={name='Rolland',rank='Member',ep=0,gp=50}
 note(3,'Rolland');note(4,'Rolland');note(5,'rolland');note(6,'ctweris')
 a.SyncRaid();S.Commit(d)
 note(5,main[5]);note(6,'Ctweris');a.SyncRaid();S.Commit(d)
 adjust('Rolland',64,'init');local before=#d.ledger
 local e=adjust('ROLLAND',5,'case test')
 assert(#d.ledger==before+1 and e.main=='Rolland')
 assert(d.players.ctweris and not d.players.Ctweris and M.DisplayMain(d,'ctweris')=='Ctweris')
 local guild=a.GuildMembers()
 local rows=M.AccountRows(d,guild,'all','rolland',true)
 assert(#rows==2 and rows[1].duplicate and rows[2].duplicate)
 rows=M.AccountRows(d,guild,'unlinked','rolland',true);assert(#rows==1 and rows[1].key=='rolland')
 wait('Rolland / rolland',function()return all(function(c)
    local p=c.Data().players
    return p.Rolland and p.Rolland.ep==69 and p.Rolland.gp==50 and p.rolland and p.rolland.ep==0 and p.rolland.gp==50
 end)end)
 note(5,'rolland');a.SyncRaid();S.Commit(d)
 local ok,err=pcall(adjust,'Rolland',1,'must fail');assert(not ok and err:find('Ambiguous Main') and #d.ledger==before+1)
 M.EndRaid(d,names[1],clock());S.Commit(d)
 adjust(main[7],20,'Ageca');adjust(main[8],15,'Dejv');adjust(main[9],35,'Nofear')
 M.Decay(d,names[1],clock());S.Commit(d)
 adjust(main[10],52,'Teonel')
 local folders=M.HistoryFolders(d)
 assert(#folders==4 and #folders[1].rows==1 and folders[1].rows[1].event.reason=='Teonel')
 assert(folders[2].rows[1].kind=='decay' and #folders[3].rows==3 and folders[4].id==rid)
 M.Decay(d,names[1],clock());S.Commit(d);M.Decay(d,names[1],clock());S.Commit(d)
 assert(#M.HistoryFolders(d)==6)
 wait('three decay milestones',function()return all(function(c)
    return c.FullHistory.ReadyRoot() and c.FullHistory.ReadyRoot()==a.FullHistory.ReadyRoot()
 end)end,150)
 local projected=a.Journal.Project(S.store.entries)
 assert(projected.players.Rolland.ep==d.players.Rolland.ep and projected.players.rolland.ep==0)
 ticks(2)
 for _,idx in ipairs({1,3,23}) do
    local c=chars[idx];c.Sync.frame:OnEvent('PLAYER_LOGOUT')
    local db=M.Copy(c.db);local fresh=make(idx,nil,db)
    assert(fresh.Sync.startupMode=='cached','cache missed client '..idx)
    assert(fresh.Journal.Equal(fresh.Data().players,c.Data().players))
 end
 -- A missed transaction predating Decay is applied at the original position, once.
 local partial=M.Copy(a.db);local g=partial.profiles.Guild.guildSync
 local removed
 for id,env in pairs(g.entries) do
    local x=env.body.op.events
    if x and x[1].reason=='Nofear' then removed=env;g.entries[id]=nil;break end
 end
 local c=make(23,nil,partial)
 assert(removed and c.Sync.startupMode=='replay' and c.Data().players[main[9]].ep==0)
 c.Sync.FullCheck(removed);assert(c.Sync.FullPut(removed)=='add')
 c.Sync.FullRebuild()
 while c.Sync.projectJob do c.Sync.StepProjection(math.huge) end
 assert(not c.Sync.store.needsProjection and c.Data().players[main[9]].ep==d.players[main[9]].ep)
 assert(not c.Sync.FullPut(removed))
 local rounded=M.Copy(a.db)
 local p=rounded.profiles.Guild.players.Rolland;p.ep=tonumber(('%.14g'):format(p.ep))
 local reload=make(1,nil,rounded)
 assert(reload.Sync.startupMode=='cached' and reload.Data().players.Rolland.ep==d.players.Rolland.ep)
 reload.HistorySync.World(false,true);assert(not reload.HistorySync.loginWanted)
 reload.HistorySync.World(true,false);assert(reload.HistorySync.loginWanted)
 reload.Data().players.Rolland.ep=123
 reload.HistoryFingerprint.Audit()
 while not reload.HistoryFingerprint.View() do reload.HistoryFingerprint.Work() end
 assert(reload.Sync.store.needsProjection)
 reload.Sync.FullRebuild()
 while reload.Sync.projectJob do reload.Sync.StepProjection(math.huge) end
 assert(reload.Data().players.Rolland.ep==d.players.Rolland.ep)
 print('PASS: Hunter GP, tooltip, links, duplicate accounts, case-only change, decay, 23-client sync and reload')
end
