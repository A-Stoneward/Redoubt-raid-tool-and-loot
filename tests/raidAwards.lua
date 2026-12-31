-- texlua tests/raid20.lua raidawards
-- Optionally set RRT_PREVIOUS to the 1.1.5 addon directory for one older raider.
return function(a,chars,names,main,ranks,clock,wait,all)
    for _,c in ipairs({a,chars[2]}) do
        local output,version=c.Print,c.version
        assert(loadfile('RedoubtRaidTool/Core.lua','t',c.env))('RRT',c)
        c.Print,c.version=output,version
    end
    local db,r,j=a.Data(),a.Rules,a.Journal
    local raid=db.activeRaid
    local function rejected(c,cmd)
        local before=#c.Data().ledger
        assert(not c.Command(cmd) and #c.Data().ledger==before,cmd..' should be rejected')
    end
    ranks[2]='Officer'
    rejected(chars[2],'speed') -- officer but not leader
    ranks[2]='Member'
    ranks[1]='Member'
    rejected(a,'immortal') -- leader without guild write access
    ranks[1]='Officer'
    local roster=a.RaidRoster
    a.RaidRoster=function() local rows=roster();table.remove(rows);return rows end
    rejected(a,'oneshot') -- a partial roster must not award partial EP
    a.RaidRoster=roster
    local rules=r.Defaults()
    assert(rules.speedEP==20 and rules.oneshotEP==20 and rules.immortalEP==100)
    for _,cmd in ipairs({'speed','oneshot','immortal'}) do
        rejected(a,cmd..' 999')
        local key=cmd..'EP'
        for _,bad in ipairs({0,-1,1.5,10001,'10'}) do
            rules[key]=bad
            assert(not pcall(r.Save,db,rules),'Unexpected setting accepted for '..cmd)
        end
        rules[key]=nil
    end
    -- Profiles created before these commands have no corresponding fields.
    r.Validate(rules)
    db.rules=rules
    a.Sync.Commit(db)
    wait('legacy settings synced',function()return all(function(c)return c.Data().rules~=nil end)end)
    wait('all peer versions known',function()
        for i=2,23 do
            local p=a.Versions.Peer(names[i])
            if not p or p.version~=chars[i].version then return false end
        end
        return true
    end)
    local modern=chars[20].Rules.EventReason~=nil
    local peerKey=a.Compat.RosterNameKey(names[2])
    local saved=a.Versions.peers[peerKey]
    a.Versions.peers[peerKey]=nil
    assert(not a.Versions.CompactRaidAwards(),'Unconfirmed peer received compact-only awards')
    a.Versions.peers[peerKey]=saved
    local total=0
    local function check(d)
        for i=1,20 do
            local p=d.players[main[i]]
            if not p or p.ep~=total or p.gp~=50 then return false end
        end
        for i=21,23 do
            local p=d.players[main[i]]
            if p and p.ep~=0 then return false end
        end
        return true
    end
    local function award(cmd,amount,label)
        local start=#db.ledger
        local previous={}
        for _,c in ipairs(chars) do previous[c]=#c.msgs end
        assert(a.Command(cmd),a.msgs[#a.msgs])
        local rows=a.Sync.lastEntry.body.op.events
        assert(#db.ledger==start+19 and #rows==19 and j.ProgressBatch(rows))
        local seen={}
        for _,e in ipairs(rows) do
            assert(e.progress and e.reason=='Progress' and e.raid==raid and e.delta==amount and e.actor==names[1])
            assert(r.EventReason(e)==label and e.raidAward==(label~='Progress' and cmd:lower() or nil))
            assert(db.characters[e.character]==e.main and not seen[e.main])
            seen[e.main]=true
        end
        local invalid=a.Model.Copy(rows)
        invalid[2].raidAward='bad'
        assert(not j.ProgressBatch(invalid))
        invalid[2].raidAward=rows[1].raidAward=='speed' and 'oneshot' or 'speed'
        assert(not j.ProgressBatch(invalid))
        total=total+amount
        local job=assert(a.Sync.jobs['E:*:'..a.Sync.lastEntry.id])
        assert(a.Versions.CompactRaidAwards()==modern)
        assert((job.s:sub(1,2)=='~4')==(modern or label=='Progress'),'Wrong live award format')
        local send,packets,bytes=a.env.SendAddonMessage,0,0
        a.env.SendAddonMessage=function(pre,msg,ch,to)
            if pre==a.Sync.prefix and ch=='GUILD' and (job.direct==msg or msg:find('J2|'..job.id..'|',1,true)==1) then
                packets=packets+1;bytes=bytes+#msg
            end
            return send(pre,msg,ch,to)
        end
        wait(cmd..' +'..amount,function()return all(function(c)return check(c.Data()) end)end)
        a.env.SendAddonMessage=send
        assert(packets==job.n)
        print(('  %d packets / %d bytes'):format(packets,bytes))
        for _,c in ipairs(chars) do
            local kind=c.Rules.EventReason and label or 'Progress'
            local count=0
            for i=previous[c]+1,#c.msgs do
                if c.msgs[i]==kind..': +'..amount..' EP for 19 players.' then count=count+1 end
            end
            assert(count==1,'Expected one summary per command')
        end
    end
    award('speed',20,'Speed')
    award('oneshot',20,'One Shot')
    award('immortal',100,'Immortal')
    award('progress 7',7,'Progress')
    rules=a.Model.Copy(rules)
    rules.speedEP,rules.oneshotEP,rules.immortalEP=1,37,10000
    r.Save(db,rules)
    wait('settings synchronized',function()return all(function(c)
        local cfg=c.Data().rules
        return cfg and cfg.speedEP==1 and cfg.oneshotEP==37 and cfg.immortalEP==10000
    end)end)
    award('SPEED',1,'Speed')
    award('oneshot',37,'One Shot')
    award('immortal',10000,'Immortal')
    local discord=table.concat(a.Discord.Build(db,true).messages,' ')
    local audit=table.concat(a.Reports.AuditText(db),' ')
    for _,text in ipairs({'Speed','One Shot','Immortal','Progress'}) do
        assert(discord:find(text,1,true) and audit:find(text,1,true),text)
    end
    a.Model.EndRaid(db,names[1],clock())
    a.Sync.Commit(db)
    rejected(a,'oneshot')
    wait('identical journals',function()
        local root=a.FullHistory.ReadyRoot()
        return root and all(function(c)return c.Data().raids[raid].finish and c.FullHistory.ReadyRoot()==root end)
    end)
    for _,c in ipairs(chars) do
        local restored=c.Journal.Project(c.Sync.store.entries)
        assert(check(restored))
        local raw=c.Backup.Create(c.Data(),{},'Guild',clock())
        local bundle=c.Backup.Read(raw)
        local copy=bundle.database
        assert(check(copy) and copy.rules.oneshotEP==37)
        local counts={speed=0,oneshot=0,immortal=0}
        for _,e in ipairs(copy.ledger) do
            if e.raidAward then counts[e.raidAward]=counts[e.raidAward]+1 end
        end
        assert(counts.speed==38 and counts.oneshot==38 and counts.immortal==38)
        if c==a then
            local event=copy.ledger[#copy.ledger-1]
            assert(event.raidAward=='immortal')
            event.raidAward='invalid'
            assert(not pcall(c.Backup.Validate,bundle),'Unknown award in backup accepted')
        end
    end
    print('PASS: permissions, 19 distinct accounts, 7 atomic awards, 23 matching ledgers, replay and backups')
end
