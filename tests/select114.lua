-- texlua tests/raid20.lua select114
-- Vary only the arrival of discovery replies. Every successful transfer
-- still uses the real fingerprint, original records and final confirmation.
return function(make,names,main,ranks,clock,advance,link,previous)
 local source=make(1)
 local M,S=source.Model,source.Sync
 local who=main[2]
 local function ready(c)
    for i=1,1000 do
       if c.FullHistory.ReadyRoot() then return c.FullHistory.ReadyRoot() end
       c.HistoryFingerprint.Work()
    end
    error('local fingerprint missing')
 end
 local function save()
    S.Commit(source.Data());ready(source)
    S.frame:OnEvent('PLAYER_LOGOUT')
    return M.Copy(source.db)
 end
 M.AddPlayer(source.Data(),names[2],who,0,50,names[1],clock(),'Member','WARRIOR')
 S.Commit(source.Data())
 local function grant(n)
    M.MainPoints(source.Data(),who,'ep',n,'award',names[1],clock())
    return save()
 end
 local short,localDB,complete=grant(3),grant(5),grant(7)
 local expected=ready(source)
 local function probe(label,peers,saved,opts)
    opts=opts or {}
    local clients,wire={},{}
    local first,waiting,r
    local function join(i,db)
       local c=make(i,i~=22 and previous and previous..'/' or nil,db and M.Copy(db))
       ready(c)
       clients[i]=c;c.SyncRaid=nil;c.MainDirectory.asked=true;c.Gossip.next=math.huge
       c.env.SendAddonMessage=function(pre,msg,ch,to)
          assert(#msg<=255)
          local delivery=c.env.GetTime()
          if msg:sub(1,4)=='FV!|' then
             local info=peers[i]
             delivery=math.max(delivery,r.broadcastAt+info[2])
             if info[3]=='unready' then msg=msg:gsub('%x+$','-')
             elseif info[3]=='stale' then msg=msg:gsub(r.id:gsub('%-','%%-'),'1-2-3') end
          end
          -- Delay the actual first request. A mismatching peer may send
          -- a full summary directly, without a separate HF2! response.
          if opts.hold and i==22 and msg:sub(1,4)=='HF2?' then delivery=math.max(delivery,r.broadcastAt+opts.hold) end
          if opts.timeout and i==22 and msg:sub(1,4)=='HF2?' and
             c.Compat.RosterNameKey(to)==c.Compat.RosterNameKey(names[1]) then return true end
          wire[#wire+1]={i,pre,msg,ch,to,delivery};return true
       end
       return c
    end
    local b=join(22,saved)
    for i,info in pairs(peers) do join(i,info[1]) end
    local H=b.HistorySync
    local key=function(i)return b.Compat.RosterNameKey(names[i]) end
    H.Start('login');r=H.run
    local frame=opts.frame or .05
    for _=1,math.ceil((opts.timeout and 300 or 90)/frame) do
       advance(frame)
       for _,c in pairs(clients) do
          c.Sync.frame:OnUpdate(frame)
          assert(not c.Sync.lastError,c.Sync.lastError)
       end
       local q=wire;wire={}
       for _,p in ipairs(q) do
          local i,pre,msg,ch,to,at=table.unpack(p)
          if at>b.env.GetTime() then wire[#wire+1]=p
          else
             for j,c in pairs(clients) do
                if i~=j and (ch=='GUILD' or ch=='WHISPER' and c.Compat.RosterNameKey(to)==key(j)) then
                   c.Sync.Receive(pre,msg,ch,names[i])
                end
             end
          end
       end
       if r.selectedAt and not first then first=r.selectedAt-r.broadcastAt end
       waiting=waiting or r.waitingResult
       if not H.run then break end
    end
    local elapsed=b.env.GetTime()-r.broadcastAt
    print(('LOGIN %s | first %.2fs | end %.2fs | %s'):format(label,first or -1,elapsed,r.finalResult or 'timeout'))
    assert(not H.run and r.tx==0,H.last)
    if opts.none then
       assert(not first and elapsed>=10 and elapsed<11 and not next(r.peers))
       assert(r.finalResult=='no compatible reply')
       return
    end
    assert(first>=opts.from and first<=opts.to,label..' selected at '..first)
    if opts.subset then
       assert(waiting=='subset' and elapsed>=10 and r.finalResult=='subset')
       assert(b.Data().players[who].ep==8 and not r.discoveryMatch)
       return
    end
    assert(r.selected[key(opts.who or 1)] and r.finalResult=='matched',H.last)
    assert(b.FullHistory.ReadyRoot()==expected and b.Data().players[who].ep==15)
    assert(b.Journal.Equal(b.Sync.store.entries,S.store.entries))
    if opts.fast then assert(r.discoveryMatch) end
    if opts.verify then assert(not r.discoveryMatch and r.selected[key(opts.who)].firstSend) end
    if opts.retry then assert(waiting=='subset' and r.retryPeer and r.tried[key(1)]) end
    if opts.timeout then assert(elapsed<60 and r.retryPeer and r.tried[key(1)] and r.peers[key(21)]) end
    if opts.hold then assert(elapsed>=opts.hold and r.peers[key(21)] and not r.discoveryMatch) end
 end
 local slow={from=1,to=2,frame=.2}
 probe('officer, 5 FPS',{[1]={complete,.85}},localDB,slow)
 probe('member',{[23]={complete,.1}},localDB,{from=1.6,to=2.1,who=23})
 probe('member before officer',{[23]={short,.1},[1]={complete,1.3}},nil,{from=1.3,to=2})
 probe('empty officer before source',{[21]={nil,.1},[1]={complete,3}},nil,{from=3,to=4})
 probe('unready officer',{[1]={complete,.1,'unready'}},localDB,{from=10,to=11})
 probe('late ready officer',{[1]={complete,6}},localDB,{from=6,to=7})
 probe('exact match',{[1]={complete,.2}},complete,{from=.2,to=.8,fast=true})
 probe('equal member requires confirmation',{[23]={complete,.2}},complete,{from=1.6,to=2.1,who=23,verify=true})
 probe('late matching officer during pull',{[1]={complete,.1},[21]={localDB,2}},localDB,{from=1,to=2,hold=4})
 probe('slow replacement after subset',{[1]={short,.1},[21]={complete,8.5}},localDB,{from=1,to=2,retry=true,who=21})
 probe('late offer retained through timeout',{[1]={complete,.1},[21]={complete,8.5}},localDB,{from=1,to=2,timeout=true,who=21,frame=.2})
 probe('subset alone',{[1]={short,.1}},localDB,{from=1,to=2,subset=true})
 probe('stale matching challenge',{[1]={localDB,.1,'stale'}},localDB,{none=true})
 probe('third donor after two subsets',{[1]={short,.1},[21]={short,2},[23]={complete,7}},localDB,{from=1,to=2,who=23,retry=true})
 probe('solo',{},nil,{none=true})
 print('PASS: early selection, late alternatives, exact confirmation and original no-peer deadline')
end
