-- texlua tests/raid20.lua decayreminder
-- Optionally set RRT_PREVIOUS to an extracted 1.1.5 addon for one older client.
-- Server time is UTC+1. The officers' local clocks are in different zones.
return function(a,chars,names,main,ranks,clock,ticks,wait,all,make,setClock)
    local reset,week=1798603200,7*86400 -- Wednesday 30 December 2026, 05:00 server
    setClock(reset-600)
    local function calendar()
        local d=os.date('!*t',clock()+3600)
        return {year=d.year,month=d.month,monthDay=d.day,weekDay=d.wday,
            hour=d.hour,minute=d.min,second=d.sec}
    end
    local function setup(e,i)
        e.C_DateAndTime={GetCurrentCalendarTime=calendar}
        e.GetGameTime=function()local d=calendar();return d.hour,d.minute end
        e.date=function(format,stamp)
            if format:sub(1,1)=='!' then return os.date(format,stamp or clock()) end
            return os.date('!'..format,(stamp or clock())+(i==1 and -8 or 9)*3600)
        end
    end
    for i,c in ipairs(chars) do setup(c.env,i) end
    local function commands(c)
        local output,version=c.Print,c.version
        assert(loadfile('RedoubtRaidTool/Core.lua','t',c.env))('RRT',c)
        c.Print,c.version=output,version
    end
    local function status(c) return c.DecayReminder.Status(c.Data()) end
    local function skipped(c,i)
        local state,author=status(c)
        return state=='skipped' and c.Compat.FullNameKey(author)==c.Compat.FullNameKey(names[i])
    end
    local function command(c,cmd) assert(c.Command(cmd),c.msgs[#c.msgs] or cmd) end
    local function countDecay(c)
        local n=0
        for _,e in ipairs(c.Data().ledger) do if e.kind=='decay' then n=n+1 end end
        return n
    end
    local function sameJournal()
        local root=a.FullHistory.ReadyRoot()
        return root and all(function(c)return c.FullHistory.ReadyRoot()==root end)
    end
    local b,member=chars[21],chars[2]
    if os.getenv('RRT_PREVIOUS') then assert(chars[20].version=='1.1.5') end
    for _,c in ipairs({a,b,member}) do commands(c) end
    assert(not status(member))
    assert(not member.Command('decay skip'))
    assert(not a.Command('decay skip extra'))
    for _,c in ipairs({a,b}) do
        c.HistorySync.World(true,false)
        assert(status(c)=='checking','Do not warn until initial sync completes')
    end
    wait('initial comparison',function()return status(a)=='due' and status(b)=='due' end)
    a.Model.MainPoints(a.Data(),main[2],'ep',100,'Test award',names[1],clock())
    a.Sync.Commit(a.Data())
    a.Model.MainPoints(a.Data(),main[2],'gp',50,'Test award',names[1],clock())
    a.Sync.Commit(a.Data())
    wait('initial balances',function()return sameJournal() and all(function(c)
        local p=c.Data().players[main[2]]
        return p.ep==100 and p.gp==100
    end)end)
    local rid=a.Model.StartRaid(a.Data(),'Hyjal Summit',names[1],clock())
    wait('during raid',function()return status(a)=='raid' and status(b)=='raid' end)
    assert(not a.Command('decay') and countDecay(a)==0)
    a.Model.EndRaid(a.Data(),names[1],clock())
    wait('after raid',function()return status(a)=='due' and status(b)=='due' and sameJournal() end)
    local before=#a.Data().ledger
    local old=b.Model.Copy(b.db)
    command(a,'decay skip')
    local entry=a.Sync.lastEntry
    assert(entry.body.op.decaySkip and pcall(b.Sync.FullCheck,entry))
    -- Check semantics independently of the journal's normal content check.
    local function invalid(change)
        local copy=a.Model.Copy(entry)
        change(copy.body.op.decaySkip,copy.body.op)
        copy.id=a.HistoryHash.Hash(a.Backup.Encode(copy.body))
        local ok,err=pcall(b.Sync.FullCheck,copy)
        assert(not ok and tostring(err):find('Invalid decay reminder',1,true),tostring(err))
    end
    invalid(function(s)s.actor=names[21] end)
    invalid(function(s)s.week=s.week+1 end)
    invalid(function(s)s.week=s.week+week end)
    invalid(function(s)s.offset=15*3600 end)
    invalid(function(s)s.time=s.time-2*week end)
    invalid(function(_,op)op.events={} end)
    wait('skip + author to officer',function()return skipped(a,1) and skipped(b,1) and sameJournal() end)
    assert(not status(member))
    local root=assert(a.FullHistory.ReadyRoot())
    b.Command('decay skip')
    ticks(2)
    assert(root==a.FullHistory.ReadyRoot() and sameJournal() and skipped(a,1) and skipped(b,1),
        'A duplicate skip must not replace the first officer or create another revision')
    -- Log in from an older local copy that did not receive the live decision.
    b=make(21,nil,old,setup);chars[21]=b;commands(b)
    b.HistorySync.World(true,false)
    assert(status(b)=='checking')
    wait('catch up missed skip',function()return skipped(b,1) and sameJournal() end)
    b=make(21,nil,b.Model.Copy(b.db),setup);chars[21]=b;commands(b)
    b.HistorySync.World(false,true)
    wait('reload preserves skip',function()return skipped(b,1) and sameJournal() end)
    assert(all(function(c)
        local p=c.Data().players[main[2]]
        return p.ep==100 and p.gp==100 and #c.Data().ledger==before and countDecay(c)==0
    end),'Skip must not create a decay event or change balances')
    setClock(reset-1)
    assert(skipped(a,1) and skipped(b,1))
    setClock(reset)
    assert(status(a)=='due' and status(b)=='due','Skip did not expire at Wednesday 05:00 server time')
    ranks[21]='Officer Alt'
    command(b,'decay skip')
    wait('Officer Alt skip',function()return skipped(a,21) and skipped(b,21) and sameJournal() end)
    ranks[1]='Guild Master'
    command(a,'decay')
    wait('manual decay after skip',function()
        return status(a)=='done' and status(b)=='done' and sameJournal()
    end)
    assert(all(function(c)
        local p=c.Data().players[main[2]]
        return p.ep==80 and p.gp==80 and countDecay(c)==1
    end))
    -- A real decay suppresses only the current week's reminder, even across New Year.
    setClock(reset+week-1)
    assert(status(a)=='done' and status(b)=='done')
    setClock(reset+week)
    assert(status(a)=='due' and status(b)=='due')
    -- Both officers dismiss before either has received the other's message.
    command(a,'decay skip')
    command(b,'decay skip')
    local first=names[1]<names[21] and 1 or 21
    wait('concurrent skips converge',function()return sameJournal() and skipped(a,first) and skipped(b,first) end)
    setClock(reset+3*week-1)
    command(a,'decay skip')
    assert(skipped(a,1))
    setClock(reset+3*week)
    ticks(3)
    wait('late skip ignored',function()return sameJournal() and status(a)=='due' and status(b)=='due' end)
    -- Exercise the real shell while different officers have different tabs open.
    for _,c in ipairs({a,b,member}) do
        assert(loadfile('tests/ui96.lua'))()(c,rid,true)
        local ui=c.UI
        local mark=ui.decayReminder
        assert(mark:GetParent()==ui.frame and mark.mouse==false)
        assert(mark.command:GetText()=='/rr decay skip' and mark.command.fontSize>=100)
        assert(mark.command:GetStringWidth()<mark.command:GetWidth())
        for _,item in ipairs(c.Skin.layout.navigation) do
            ui.Show(item.id)
            assert(mark:IsVisible()==(c~=member),item.id)
            assert(ui.decayFooter:IsVisible()==(c~=member and item.id=='Guild'))
        end
        ui.frame:Hide()
        assert(not mark:IsVisible())
        ui.Show(c==a and 'Raid' or 'Guild')
        if c~=member then assert(mark.caption:GetText()=='WEEKLY DECAY DUE') end
    end
    local wanted=b.HistorySync.loginWanted
    b.HistorySync.loginWanted=true
    b.UI.RefreshDecayReminder()
    assert(not b.UI.decayReminder:IsShown() and b.UI.decayFooter.state=='checking')
    b.HistorySync.loginWanted=wanted
    b.UI.RefreshDecayReminder()
    assert(b.UI.decayReminder:IsVisible())
    command(b,'decay skip')
    wait('dismiss across tabs',function()
        return sameJournal() and not a.UI.decayReminder:IsShown() and not b.UI.decayReminder:IsShown()
    end)
    setClock(reset+4*week)
    for _,c in ipairs({a,b,member}) do
        local parent=c.UI.frame
        parent.scripts.OnUpdate(parent,1)
        assert(c.UI.decayReminder:IsVisible()==(c~=member))
    end
    a.Model.StartRaid(a.Data(),'Hyjal Summit',names[1],clock())
    wait('in-raid wording',function()
        return status(a)=='raid' and status(b)=='raid' and sameJournal()
    end)
    for _,c in ipairs({a,b}) do
        c.UI.frame.scripts.OnUpdate(c.UI.frame,1)
        assert(c.UI.decayReminder:IsVisible() and c.UI.decayReminder.caption:GetText()=='DECAY AFTER RAID')
    end
    a.Model.EndRaid(a.Data(),names[1],clock())
    wait('after raid',function()return status(a)=='due' and status(b)=='due' and sameJournal() end)
    command(a,'decay')
    wait('decay clears both watermarks',function()
        return sameJournal() and status(a)=='done' and status(b)=='done'
            and not a.UI.decayReminder:IsShown() and not b.UI.decayReminder:IsShown()
    end)
    print('PASS: officer sync, login, reload, duplicate, concurrent skips, rank, malformed decision, raid, manual decay, weekly reset, late delivery and watermark across tabs')
end
