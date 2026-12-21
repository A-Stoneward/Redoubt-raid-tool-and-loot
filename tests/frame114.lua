-- Simulate frame and CPU clocks independently, using the real OnUpdate and
-- send queue. A verifier may finish or enqueue another stage in one frame.
return function(make,names,main,ranks,clock,advance)
 local c=make(22)
 local s,h,env=c.Sync,c.HistorySync,c.env
 c.SyncRaid=nil
 s.UseRoster(c.Compat.GuildMembers())
 c.MainDirectory.asked=true
 c.Gossip.next=math.huge
 local function frame(dt) advance(dt);s.frame:OnUpdate(dt) end
 for i=1,20 do frame(.2) end
 assert(s.bound and not s.loadingJob and not h.run and not h.login and not s.verifyQueue[1])
 s.jobs={};s.queue={};s.outPending=false
 local cpu,combat,serial,done=0,false,0,0
 env.debugprofilestop=function()return cpu end
 env.InCombatLockdown=function()return combat end
 local function enqueue(n,cost)
    for i=1,n do
       serial=serial+1
       assert(h.io.verify('test:'..serial,function()cpu=cpu+cost end,
         function()done=done+1 end,error))
    end
 end
 enqueue(25,.25)
 frame(.2)
 assert(done==19 and cpu==4.75,'slow frame: '..done..' / '..cpu)
 frame(.2)
 assert(done==25 and cpu==6.25)
 combat=true
 enqueue(12,.25)
 frame(.2)
 assert(done==30 and cpu==7.5,'combat frame: '..done..' / '..cpu)
 combat=false
 frame(.016)
 assert(done==35 and cpu==8.75,'fast frame: '..done..' / '..cpu)
 frame(.016)
 assert(done==37 and not s.verifyQueue[1])
 enqueue(40,0)
 frame(.2)
 assert(done==69 and #s.verifyQueue==8,'frozen profiler: '..done)
 frame(.2)
 assert(done==77 and not next(s.verifying))
 local tx={}
 env.SendAddonMessage=function(pre,msg)
    tx[#tx+1]={m=msg,t=env.GetTime()}
    if #tx==2 then return 3 end
    return true
 end
 assert(h.io.verify('produce',function()cpu=cpu+.25 end,function()
   h.io.raw('probe1');h.io.raw('probe2')
 end,error))
 frame(.2)
 assert(#tx==1 and tx[1].m=='probe1' and s.outPending)
 frame(.05)
 assert(#tx==1)
 frame(.051)
 assert(#tx==2 and tx[2].m=='probe2' and s.outPending)
 frame(.96)
 assert(#tx==2)
 frame(.05)
 assert(#tx==3 and tx[3].m=='probe2' and tx[3].t-tx[2].t>=1 and not s.outPending)
 print('PASS: shared frame budget, combat, stalled clock, same-frame send, pacing and exact retry')
end
