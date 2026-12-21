-- texlua tests/raid20.lua release108
return function(a,make,names,main,ranks,clock,advance)
 local function snapshot()
  a.Sync.frame:OnEvent('PLAYER_LOGOUT')
  return a.Model.Copy(a.db)
 end
 local seed=snapshot()
 local function grant(n)
  advance(1)
  a.Model.MainPoints(a.Data(),main[2],'ep',n,'test',names[1],clock())
  a.Sync.Commit(a.Data());a.Sync.Flush()
 end
 grant(1);local one=snapshot()
 grant(2);grant(3);grant(4);local four=snapshot()
 local net,wire={},{}
 local dt=.05
 local function spawn(i,db)
  local c=make(i,nil,a.Model.Copy(db));net[i]=c
  c.SyncRaid=nil;c.HistorySync.login=true;c.MainDirectory.asked=true;c.Gossip.next=math.huge
  c.env.SendAddonMessage=function(pre,m,ch,to)
   assert(#m<=255);wire[#wire+1]={i,pre,m,ch,to};return true
  end
  return c
 end
 local function step(filter)
  advance(dt)
  for i=1,23 do if net[i] then net[i].Sync.frame:OnUpdate(dt) end end
  local q=wire;wire={}
  for _,pkt in ipairs(q)do
   local from,pre,m,ch,to=table.unpack(pkt)
   if not filter or filter(from,pre,m,ch,to) then
    for j=1,23 do local c=net[j]
     if c and from~=j and (ch=='GUILD' or ch=='WHISPER' and c.Compat.RosterNameKey(to)==c.Compat.RosterNameKey(names[j])) then
      c.Sync.Receive(pre,m,ch,names[from])
     end
    end
   end
  end
 end
 local function settle()
  for i=1,60 do step(function()return false end) end
  for _,c in pairs(net)do assert(c.FullHistory.ReadyRoot(),table.concat(c.msgs,' | ')) end
 end
 local function key(i)return a.Compat.RosterNameKey(names[i])end
 local c=spawn(22,one);local empty=spawn(2,seed);local same=spawn(3,one);local last=spawn(21,four)
 settle()
 local before=c.FullHistory.ReadyRoot();local final=last.FullHistory.ReadyRoot()
 assert(before==same.FullHistory.ReadyRoot() and before~=final and before~=empty.FullHistory.ReadyRoot())
 local h=c.HistorySync
 c.Sync.RefreshHistory();local r=assert(h.run)
 local held,seen,push={},false,0
 for i=1,2200 do
  step(function(from,pre,m,ch,to)
   if (from==3 or from==21) and m:sub(1,4)=='FV!|' then held[from]=m;return false end
   if from==22 and m:match('^HF2%?') then
    if m:find('|F|',1,true) then
     assert(r.discoveryDone and c.FullHistory.ReadyRoot()==final);push=push+1
    else assert(m:find('|L|',1,true)) end
   end
   return true
  end)
  if not seen and r.active==key(2) and held[3] and held[21] then
   for _,j in ipairs({3,3,21})do c.Sync.Receive(c.Sync.prefix,held[j],'WHISPER',names[j]) end
   assert(r.active==key(2) and r.selected[key(3)].confirmedRoot==before and #r.order==3)
   seen=true
  end
  if not r.push then
   assert(r.tx==0 and same.FullHistory.ReadyRoot()==before and not empty.Sync.store.needsProjection)
  end
  if not h.run then break end
 end
 assert(seen and r.completed==3 and r.rx==3 and push>=2 and not h.run,table.concat(c.msgs,' | ')..' / '..c.SyncDebug.Live(r))
 for _,b in pairs(net) do assert(b.FullHistory.ReadyRoot()==final and b.Data().players[main[2]].ep==a.Data().players[main[2]].ep) end
 print('PASS: stale subset, duplicate reply during active transfer, last peer adds 3, then all four agree',r.rx,r.tx)
 net={};wire={}
 c=spawn(22,one);local member=spawn(3,one);settle()
 c.HistorySync.Start('login');local memberRun=c.HistorySync.run
 -- A member's FV! alone cannot complete login. Adaptive selection must
 -- still make a separate scoped fingerprint request to this peer.
 for i=1,15 do step() end
 assert(c.HistorySync.run==memberRun and memberRun.peers[key(3)]==false and not memberRun.chosen)
 for i=1,100 do step() end
 assert(not c.HistorySync.run and c.HistorySync.last=='login sync over, no updates')
 assert(not memberRun.discoveryMatch and memberRun.selected[key(3)].firstSend and memberRun.finalResult=='matched')
 for _,rank in ipairs({'Officer','Officer Alt','Guild Master'}) do
  ranks[21]=rank;c.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE')
  local officer=spawn(21,one);settle()
  c.HistorySync.Start('login');local run=c.HistorySync.run
  local msg='FV!|'..c.version..'|'..run.id..'|2|'..before
  c.Sync.Receive(c.Sync.prefix,msg,'WHISPER',names[3]);assert(c.HistorySync.run)
  c.Sync.Receive(c.Sync.prefix,msg:gsub(before,'-'),'WHISPER',names[21]);assert(c.HistorySync.run)
  c.Sync.Receive(c.Sync.prefix,msg:gsub(before,final),'WHISPER',names[21]);assert(c.HistorySync.run)
  local n=#c.msgs
  for i=1,2 do c.Sync.Receive(c.Sync.prefix,msg,'WHISPER',names[21]) end
  assert(not c.HistorySync.run and #c.msgs==n+1 and c.msgs[n+1]=='login sync over, no updates')
 end
 ranks[21]='Officer'
 print('PASS: member confirms separately, three privileged ranks fast-finish once, wrong or absent root cannot finish')
 -- Drop a reply from an already known compatible player. Require a fresh
 -- root, not another version whisper, and actually consume the missing rows.
 net={};wire={}
 c=spawn(22,one);last=spawn(21,four);settle()
 c.Versions.Receive('RV?|1.0.8|456-123','GUILD',key(21),{name=names[21]},function()end)
 c.Sync.RefreshHistory();r=assert(c.HistorySync.run)
 local whisper,fp=0,0
 for i=1,1300 do
  step(function(from,pre,msg,ch,to)
   if from==21 and msg:sub(1,4)=='FV!|' then return false end
   if from==22 and ch=='WHISPER' and c.Compat.RosterNameKey(to)==key(21) then
    if msg:sub(1,4)=='RV?|' then whisper=whisper+1 end
    if msg:sub(1,5)=='HF2?|' then fp=fp+1 end
   end
   return true
  end)
  if not c.HistorySync.run then break end
 end
 assert(whisper==0 and fp>=1 and r.completed==1 and r.rx==3 and c.FullHistory.ReadyRoot()==final,c.SyncDebug.Live(r))
 print('PASS: cached version, lost discovery, fresh comparison and 3 missing records')
 local R=a.Rules;local item={item='item:90001',itemLevel=100,quality=4,equipLoc='INVTYPE_RELIC'}
 local cfg=R.Defaults();assert(R.OfferPrices({rules=cfg},item).ALL.cost==20)
 local frozen=R.Quote({rules=cfg},item,'SHAMAN');frozen.slot='totem'
 cfg.gpFactors.libram=.35;R.Save(a.Data(),cfg)
 for _,class in ipairs({'PALADIN','DRUID','SHAMAN'}) do assert(R.Quote(a.Data(),item,class).cost==35) end
 assert(a.Data().rules.gpFactors.totem==.35);R.ValidateQuote(frozen,20,item.item,'SHAMAN')
 print('PASS: shared relic factor, Druid Idol, legacy Totem quote')
 -- Two guilds sharing one raid, a guest without a guild and two observers.
 net={};wire={}
 local guilds={[1]='A',[2]='A',[3]='B',[4]='B',[22]='A',[23]='B'}
 ranks[3]='Officer'
 local function roster(E,i,unit)
  E.GetGuildInfo=function(u)local j=unit(u);return guilds[j],ranks[j] end
  local function rows()
   local x={};for j=1,23 do if guilds[j]==guilds[i] then x[#x+1]=j end end;return x
  end
  E.GetNumGuildMembers=function()return #rows() end
  local raw=E.GetGuildRosterInfo
  E.GetGuildRosterInfo=function(n)return raw(rows()[n]) end
 end
 local emitted={}
 for _,i in ipairs({1,2,3,4,22,23}) do
  local v=make(i,nil,nil,roster);net[i]=v;v.SyncRaid=nil
  v.env.SendAddonMessage=function(pre,m,ch,to)
   if ch=='RAID' or ch=='PARTY' then error('unexpected group broadcast '..pre) end
   emitted[#emitted+1]={i,pre,m,ch,to}
   return true
  end
 end
 local function pump(n)
  for t=1,n do
   advance(dt)
   for _,v in pairs(net) do v.Sync.frame:OnUpdate(dt) end
   local batch=emitted;emitted={}
   for _,pkt in ipairs(batch) do
    local from,pre,m,ch,to=table.unpack(pkt)
    assert(ch=='GUILD' or ch=='WHISPER')
    local routed=false
    for j,v in pairs(net) do
     if from~=j and (ch=='GUILD' and guilds[j]==guilds[from] or to and key(j)==v.Compat.RosterNameKey(to)) then
      assert(guilds[j]==guilds[from]);routed=true
      v.Sync.Receive(pre,m,ch,names[from])
     end
    end
    assert(routed,'message addressed to a nonmember')
   end
  end
 end
 for _,i in ipairs({1,3}) do
  local v=net[i];local notes={}
  for j,g in pairs(guilds) do if g==guilds[i] then notes[key(j)]={main=main[j]} end end
  v.Sync.PublishNotes(v.Data(),notes);v.Model.SyncRaid(v.Data(),v.Roster(),v.GuildMembers(),names[i],clock(),true)
  v.Sync.Commit(v.Data())
 end
 pump(280)
 for _,i in ipairs({1,3}) do
  local v=net[i]
  assert(v.Sync.GroupTransport('RAID')=='GUILD')
  assert(v.Gossip.ShareGroupHeads())
  v.Model.MainPoints(v.Data(),main[i+1],'ep',5+i,'mixed guild',names[i],clock());v.Sync.Commit(v.Data())
 end
 pump(120)
 for _,i in ipairs({1,3}) do
  local v=net[i]
  for _,j in ipairs({i+1,i==1 and 22 or 23}) do
   assert(net[j].Data().players[main[i+1]].ep==5+i,table.concat(net[j].msgs,' | '))
   assert(net[j].FullHistory.ReadyRoot()==v.FullHistory.ReadyRoot())
  end
  v.Sync.RefreshHistory()
 end
 local scan=net[1].HistorySync.run
 pump(220)
 assert(scan.completed==2 and not scan.selected[key(3)] and not scan.selected[key(5)])
 assert(net[3].HistorySync.last=='full sync over, synced 2 databases')
 assert(net[1].FullHistory.ReadyRoot()~=net[3].FullHistory.ReadyRoot())
 local v=net[1];local s=v.Sync
 -- Keep discovery open while a selected member changes guild.
 guilds[4]='A';v.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE')
 v.Sync.RefreshHistory();local changed=v.HistorySync.run
 pump(20)
 assert(changed.selected[key(2)])
 local rejected
 v.HistorySync.io.raw('RV?|1.0.8|123-45-67',names[2],function(sent)rejected=not sent end)
 guilds[4]='B';guilds[2]='B';net[2]=nil
 for _,b in pairs(net) do b.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE') end
 for _,i in ipairs({2,3,5}) do
  assert(not s.GuildPeer(names[i]))
  s.Receive(s.prefix,'FV!|1.0.8|'..changed.id..'|2|'..v.FullHistory.ReadyRoot(),'WHISPER',names[i])
 end
 pump(210)
 assert(rejected and changed.completed==1 and changed.finalResult=='partial' and not changed.selected[key(3)])
 local raw=v.env.GetNumGuildMembers
 v.env.GetNumGuildMembers=function()return raw()+1 end
 s.frame:OnEvent('GUILD_ROSTER_UPDATE')
 assert(not s.GuildPeer(names[22]))
 print('PASS: two guilds, guildless guest, outside observers, queued whisper blocked on guild change, incomplete roster')

end
