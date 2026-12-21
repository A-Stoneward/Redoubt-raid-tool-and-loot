-- texlua tests/raid20.lua pipeline114
-- Empty recipient and a real three-section history including a decay.
-- Optional RRT_PREVIOUS exercises each direction with a released client.
return function(make,names,main,ranks,clock,advance,link,previous)
 local function ready(c)
    for i=1,10000 do
       if c.FullHistory.ReadyRoot() then return c.FullHistory.ReadyRoot() end
       c.HistoryFingerprint.Work()
    end
    error('local root not ready')
 end
 local function seed(n)
    local c=make(1)
    local m,s,d=c.Model,c.Sync,c.Data()
    m.AddPlayer(d,names[2],main[2],0,50,names[1],clock(),'Member','WARRIOR')
    s.Commit(d)
    for i=2,n-1 do
       if n==24 and (i==9 or i==17) then s.own=nil end
       m.MainPoints(d,main[2],i%3==0 and 'gp' or 'ep',1,'Attendance '..i,names[1],clock())
       s.Commit(d)
    end
    ready(c)
    m.Decay(d,names[1],clock());s.Commit(d);s.Flush()
    local root=ready(c)
    local count=0;for _ in pairs(s.store.entries) do count=count+1 end
    assert(count==n,'incorrect size '..count)
    s.frame:OnEvent('PLAYER_LOGOUT')
    return {db=c.db,root=root,copy=m.Copy,n=n,state=c.Journal.State(d)}
 end
 local function trial(data,mode)
    local prev=previous and previous..'/'
    local a=make(1,mode=='old sender' and prev or nil,data.copy(data.db))
    local b=make(22,mode=='old receiver' and prev or nil)
    local sender=b.Compat.RosterNameKey(names[1])
    local receiver=a.Compat.RosterNameKey(names[22])
    local wire,start={},a.env.GetTime()
    local serial,requests={},0
    local maxWindow,peak=0,0
    local ackLost,status,prepared,bad,receipt,corrupt
    for _,c in ipairs({a,b}) do
       c.SyncRaid=nil;c.MainDirectory.asked=true;c.Gossip.next=start+600
       c.env.SendAddonMessage=function(pre,msg,ch,to)
          assert(#msg<=255)
          wire[#wire+1]={c,pre,msg,ch,to,at=c.env.GetTime()+.2}
          return true
       end
       local packet=c.HistorySync.io.packet
       c.HistorySync.io.packet=function(o,...)
          if o.k=='sections85' and mode=='serial' then o.win85=nil end
          if o.k=='getSec85' and c==b then
             local n=1+#(o.more or {})
             assert(n<=3)
             maxWindow=math.max(maxWindow,n)
             if not serial[o.request] then requests=requests+1;serial[o.request]=true end
          end
          if o.k=='stored85' and c==b then
             local peer=assert(b.HistorySync.run.selected[sender])
             for _,token in ipairs(o.tokens) do
                assert(peer.batchDone[token] and not peer.batchRx[token])
             end
             receipt=true
             if mode=='lost receipt' and not ackLost then ackLost=true;return end
          end
          if o.k=='batchStatus' and c==a then status=true end
          if o.k=='batch' and c==a and mode=='malformed' and o.token==2 then
             -- The other flight is valid. Its ACK must not commit this one.
             corrupt=o.token;o.len=o.len+1
          end
          if corrupt and c==b and o.k=='stored85' then
             for _,token in ipairs(o.tokens) do assert(token~=corrupt) end
          end
          return packet(o,...)
       end
    end
    local handle=a.FullHistory.Handle
    a.FullHistory.Handle=function(o,p,...)
       if o.k=='getSec85' and o.more and mode=='malformed' and not bad then
          local reply=assert(a.FullHistory.watch[p])
          local invalid=data.copy(o);invalid.more[1].hash=string.rep('f',64)
          handle(invalid,p,...);assert(not reply.tx,'stale section hash started transfer')
          invalid=data.copy(o);invalid.more[1].key=o.key
          handle(invalid,p,...);assert(not reply.tx,'duplicate section started transfer')
          local peer=assert(b.HistorySync.run.selected[sender])
          local q=assert(peer.secWait)
          b.FullHistory.Handle({k='end85',run=o.run,side='r',key=o.key,request=o.request,root=o.root,extra={},count=1},sender)
          assert(peer.secWait==q,'single-section end closed a window')
          bad=true
       end
       return handle(o,p,...)
    end
    b.HistorySync.Start('login')
    local run=b.HistorySync.run
    for i=1,8000 do
       advance(.05)
       if i%4==0 then a.Sync.frame:OnUpdate(.2) end
       b.Sync.frame:OnUpdate(.05)
       assert(not a.Sync.lastError,a.Sync.lastError)
       assert(not b.Sync.lastError,b.Sync.lastError)
       local c=a.FullHistory.watch[receiver];local tx=c and c.tx
       if tx then
          local n=0;for _ in pairs(tx.flight) do n=n+1 end
          peak=math.max(peak,n)
          assert(n<=2,'unbounded active batches')
          if n==2 and tx.ready and #tx.ready>0 then prepared=true end
       end
       local q=wire;wire={}
       for _,e in ipairs(q) do
          if e.at>a.env.GetTime() then wire[#wire+1]=e
          else
             local from,pre,msg,ch,to=table.unpack(e)
             local dst=from==a and b or a
             if ch=='GUILD' or ch=='WHISPER' and dst.Compat.RosterNameKey(to)==(dst==a and sender or receiver) then
                dst.Sync.Receive(pre,msg,ch,from==a and names[1] or names[22])
             end
          end
       end
       if not b.HistorySync.run then break end
    end
    local elapsed=a.env.GetTime()-start
    if mode=='malformed' then
       assert(bad and corrupt and not b.HistorySync.run and run.finalResult=='partial')
       assert(b.FullHistory.ReadyRoot()~=data.root)
       print('PASS: stale hash, duplicate section, premature end and malformed second batch cannot confirm')
       return
    end
    assert(not b.HistorySync.run and run.finalResult=='matched',mode..': '..tostring(b.HistorySync.last))
    assert(receipt and b.FullHistory.ReadyRoot()==data.root and a.FullHistory.ReadyRoot()==data.root)
    assert(b.Journal.Equal(a.Sync.store.entries,b.Sync.store.entries),'different original IDs')
    assert(b.Journal.Equal(data.state,b.Journal.State(b.Data())),'different ledger or balances')
    assert(not b.Sync.store.openReceipts and not b.Sync.store.needsProjection)
    if mode=='old sender' or mode=='old receiver' or mode=='serial' then
       assert(maxWindow==1 and requests==3,'expected classic exchange')
    else
       assert(maxWindow==3 and requests==1 and peak==2,'window did not overlap')
       if mode=='lost receipt' then assert(ackLost and status,'receipt was not recovered') end
       if data.n>100 then assert(prepared,'next batch not prepared during outstanding receipts') end
    end
    print(('PASS: %s, %d records, requests %d, peak flights %d, %.2fs'):format(mode,data.n,requests,peak,elapsed))
    return elapsed
 end
 local small=seed(24)
 trial(small,'serial')
 trial(small,'window')
 trial(small,'malformed')
 trial(seed(135),'lost receipt')
 if previous then trial(small,'old sender');trial(small,'old receiver') end
end
