return function(a,chars,names,wait,ticks,stale)
    local directory=a.MainDirectory
    local key=a.Compat.RosterNameKey
    local targets={key(names[2]),key(names[3])}
    local runs={'901-902-903','901-902-904'}
    local snapshots={}
    ticks(4)
    local function request(i,run)
        local peer=targets[i]
        directory.Raw('M9?|'..run..'|'..string.rep('0',32),peer,false,'GUILD')
        local q=assert(directory.requests[peer])
        while not q.pin do directory.Work(math.huge) end
        local n=chars[i+1].MainDirectory
        n.checked[key(names[1])]=nil;n.metrics.wait="receiving directory"
        n.rx={run=run,peer=key(names[1]),offer={hash=q.pin.hash,n=q.pin.n},start=a.env.GetTime(),at=a.env.GetTime(),
            empty=true,hashes={},data={},seen={},wanted={},remaining=0}
        snapshots[i]=q.pin.hash
        -- Request the same directory through the ordinary multipart response.
        directory.Handle({k='get',run=run,h=q.pin.hash,empty=true},peer,'WHISPER',false)
        while #directory.work>0 do directory.Work(math.huge) end
    end
    request(1,runs[1])
    local down,after,first=false,0,0
    local send=a.env.SendAddonMessage
    a.env.SendAddonMessage=function(pre,msg,ch,to)
        if ch=='WHISPER' and key(to)==targets[1] then
            if down then after=after+1 end
            if msg:find('M9D|'..runs[1]..'|',1,true)==1 then first=first+1 end
        end
        return send(pre,msg,ch,to)
    end
    wait('first directory fragment',function()return first==1 end)
    local fetch=a.env.GetGuildRosterInfo
    a.env.GetGuildRosterInfo=function(i)
        local v=table.pack(fetch(i))
        if i==2 and down and not stale then v[9]=false end
        return table.unpack(v,1,v.n)
    end
    request(2,runs[2])
    down=true
    local peerSend=chars[2].env.SendAddonMessage
    chars[2].env.SendAddonMessage=function()return true end
    local callbacks=0
    directory.io.raw('M9!|ignored',names[2],function(sent)assert(not sent);callbacks=callbacks+1 end)
    if stale then
        a.Sync.frame.OnEvent(a.Sync.frame,'CHAT_MSG_SYSTEM',"No player named '"..names[2].."' is currently playing.")
    else
        a.Sync.frame.OnEvent(a.Sync.frame,'GUILD_ROSTER_UPDATE')
    end
    wait('other directory verified',function()return chars[3].MainDirectory.checked[key(names[1])]==snapshots[2]
        and chars[3].MainDirectory.metrics.wait=='complete' end)
    ticks(3)
    assert(after==0 and callbacks==1 and not directory.requests[targets[1]])
    assert(chars[2].MainDirectory.rx,'partial directory should not be confirmed')
    down=false;chars[2].env.SendAddonMessage=peerSend
    a.Sync.frame.OnEvent(a.Sync.frame,'GUILD_ROSTER_UPDATE')
    chars[2].MainDirectory.io.raw('M9~|'..a.season..'|'..snapshots[1])
    ticks(1)
    request(1,'901-902-905')
    wait('returning peer verified',function()return chars[2].MainDirectory.checked[key(names[1])]==snapshots[1]
        and chars[2].MainDirectory.metrics.wait=='complete' end)
    print('PASS: offline after fragment 1, 0 further whispers, second peer verified, reconnect verified')
end
