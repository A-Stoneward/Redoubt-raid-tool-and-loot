local _,A=...
-- Season statistics and an audit of manual EP/GP changes. Read-only views of
-- the local history: building them never changes balances or the journal.
local R={};A.Reports=R
local C,M,O=A.Compat,A.Model,A.OfficerTools
local function since(days) return days and days>0 and (C.Now()-days*86400) or 0 end
local function account(d,stats,main)
    if not main or not d.players[main] then return end
    local s=stats[main]
    if not s then s={main=main,name=O.MainName(d,main),raids={},raidCount=0,bosses=0,items=0,gp=0,epPlus=0,epMinus=0,deaths=0,fuckups=0,standby=0};stats[main]=s end
    return s
end
-- Attendance = present in the attendance snapshot, any checkpoint or any boss assessment of the raid.
function R.Season(d,days)
    local from=since(days);local stats={};local raids={};local raidCount=0
    local undone={}
    for _,e in ipairs(d.ledger) do if e.kind=='points' and e.undoLoot then undone[e.undoLoot]=true end end
    for _,e in ipairs(d.ledger) do
        local t=e.time or 0
        if e.kind=='raidStart' and t>=from then raids[e.id]=true;raidCount=raidCount+1 end
        local inRaid=e.raid and raids[e.raid]
        local function present(rows)
            for _,r in ipairs(rows or {}) do
                local s=r.main and account(d,stats,r.main)
                if s and not s.raids[e.raid] then s.raids[e.raid]=true;s.raidCount=s.raidCount+1 end
            end
        end
        if inRaid and (e.kind=='attendance' or e.kind=='checkpoint') then present(e.roster) end
        if inRaid and e.progress then present({e}) end
        if inRaid and e.kind=='boss' then
            present(e.assessments)
            local seen={}
            for _,r in ipairs(e.assessments or {}) do
                local s=r.main and not seen[r.main] and account(d,stats,r.main)
                if s then
                    seen[r.main]=true
                    if r.bossKill then s.bosses=s.bosses+1 end
                    if r.death then s.deaths=s.deaths+1 end
                    if r.majorFuckup then s.fuckups=s.fuckups+1 end
                end
            end
        end
        if t>=from then
            if e.kind=='loot' and e.currency=='gp' and not (e.lootSession and undone[e.lootSession]) then
                local s=account(d,stats,e.main);if s then s.items=s.items+1;s.gp=s.gp+(e.delta or 0) end
            elseif e.kind=='points' and e.currency=='ep' and not e.decay and type(e.delta)=='number' then
                local s=account(d,stats,e.main)
                if s then
                    if e.delta>0 then s.epPlus=s.epPlus+e.delta else s.epMinus=s.epMinus+e.delta end
                    if e.manual==1 and type(e.reason)=='string' and e.reason:find('^Standby') then s.standby=s.standby+1 end
                end
            end
        end
    end
    local rows={}
    for main,s in pairs(stats) do
        local p=d.players[main]
        s.ep,s.gp_now=p.ep,p.gp;s.pr=M.Priority(p.ep,p.gp)
        s.pct=raidCount>0 and math.floor(s.raidCount/raidCount*100+.5) or 0
        rows[#rows+1]=s
    end
    table.sort(rows,function(a,b)
        if a.raidCount~=b.raidCount then return a.raidCount>b.raidCount end
        return a.name:lower()<b.name:lower()
    end)
    return rows,raidCount
end
function R.SeasonLines(d,days)
    local rows,raidCount=R.Season(d,days)
    local head=O.Pad('Main',20)..O.LPad('Raids',7)..O.LPad('%',5)..O.LPad('Boss',6)..O.LPad('Items',6)..O.LPad('GP',7)..O.LPad('EP+',7)..O.LPad('EP-',6)..O.LPad('Dead',5)..O.LPad('Bench',6)..O.LPad('PR',7)
    local lines={}
    for _,s in ipairs(rows) do
        lines[#lines+1]=O.Pad(s.name,20)..O.LPad(s.raidCount..'/'..raidCount,7)..O.LPad(s.pct,5)..O.LPad(s.bosses,6)..O.LPad(s.items,6)
            ..O.LPad(O.Num(math.floor(s.gp+.5)),7)..O.LPad(O.Num(math.floor(s.epPlus+.5)),7)..O.LPad(O.Num(math.floor(s.epMinus+.5)),6)
            ..O.LPad(s.deaths,5)..O.LPad(s.standby,6)..O.LPad(('%.2f'):format(s.pr),7)
    end
    local title=(days and days>0) and ('Last '..days..' days') or 'Whole season'
    return title,head,lines,raidCount
end
function R.SeasonText(d,days)
    local title,head,lines,raidCount=R.SeasonLines(d,days)
    local out={('Season statistics: %s  /  %d raids  /  %d Mains'):format(title,raidCount,#lines),'',head}
    for _,l in ipairs(lines) do out[#out+1]=l end
    if #lines==0 then out[#out+1]='  No raids in this period.' end
    out[#out+1]=''
    out[#out+1]='Raids: attended (attendance, checkpoint, progress or boss assessment). Boss: kills assessed. Items/GP: loot not undone.'
    out[#out+1]='EP+ / EP-: all EP gains and losses except decay. Bench: standby awards. PR: current EP/GP.'
    return out
end
function R.SeasonDiscord(d,days)
    local title,head,lines,raidCount=R.SeasonLines(d,days)
    local heading=('**Redoubt season statistics** - %s - %d raids - %s'):format(title,raidCount,O.Day(C.Now()))
    local messages=O.Pack(lines,head,true)
    -- Pack leaves 100 characters below Discord's limit; the heading joins the first table.
    if messages[1] and #heading+1+#messages[1]<=2000 then messages[1]=heading..'\n'..messages[1] else table.insert(messages,1,heading) end
    return messages
end
-- Manual changes, undone loot, decay and GP minimum corrections, newest first.
R.BIG_EP,R.BIG_GP=20,100
function R.Audit(d,days)
    local from=since(days);local rows={}
    for i=#d.ledger,1,-1 do
        local e=d.ledger[i]
        local kind
        if (e.time or 0)<from then kind=nil
        elseif e.kind=='points' and e.manual==1 then kind=type(e.reason)=='string' and e.reason:find('^Standby') and 'standby' or 'manual'
        elseif e.kind=='points' and e.progress then kind=e.raidAward or 'progress'
        elseif e.kind=='points' and e.undoLoot then kind='undo'
        elseif e.kind=='decay' then kind='decay'
        elseif e.kind=='points' and e.reason=='Minimum GP 50' then kind='minimum' end
        if kind then
            local author=e.actorMain or M.AuthorMain(d,e.actor) or C.CharacterLabel(e.actor)
            local flags={}
            if type(e.delta)=='number' and ((e.currency=='ep' and math.abs(e.delta)>=R.BIG_EP) or (e.currency=='gp' and math.abs(e.delta)>=R.BIG_GP)) then flags[#flags+1]='BIG' end
            if e.main and author and kind~='decay' and tostring(author):lower()==O.MainName(d,e.main):lower() then flags[#flags+1]='OWN ACCOUNT' end
            if kind=='manual' and not e.raid then flags[#flags+1]='outside raid' end
            rows[#rows+1]={e=e,kind=kind,author=author,flags=flags}
        end
    end
    return rows
end
function R.AuditText(d,days)
    local rows=R.Audit(d,days);local out={}
    local title=(days and days>0) and ('last '..days..' days') or 'whole season'
    out[1]=('Audit of manual EP/GP changes: %s  /  %d entries'):format(title,#rows)
    -- Summary per author.
    local by,order={},{}
    for _,r in ipairs(rows) do
        if r.kind~='decay' then
            local a=tostring(r.author);local s=by[a]
            if not s then s={n=0,ep=0,epm=0,gp=0,gpm=0,own=0};by[a]=s;order[#order+1]=a end
            s.n=s.n+1;local d_=r.e.delta or 0
            if r.e.currency=='ep' then if d_>0 then s.ep=s.ep+d_ else s.epm=s.epm+d_ end
            elseif r.e.currency=='gp' then if d_>0 then s.gp=s.gp+d_ else s.gpm=s.gpm+d_ end end
            for _,f in ipairs(r.flags) do if f=='OWN ACCOUNT' then s.own=s.own+1 end end
        end
    end
    table.sort(order,function(a,b) return by[a].n>by[b].n end)
    if #order>0 then
        out[#out+1]='';out[#out+1]=O.Pad('Officer',22)..O.LPad('Changes',8)..O.LPad('EP+',8)..O.LPad('EP-',8)..O.LPad('GP+',8)..O.LPad('GP-',8)..O.LPad('Own',5)
        for _,a in ipairs(order) do local s=by[a]
            out[#out+1]=O.Pad(a,22)..O.LPad(s.n,8)..O.LPad(O.Num(s.ep),8)..O.LPad(O.Num(s.epm),8)..O.LPad(O.Num(s.gp),8)..O.LPad(O.Num(s.gpm),8)..O.LPad(s.own,5)
        end
    end
    out[#out+1]='';out[#out+1]=O.Pad('Time',13)..O.Pad('Type',9)..O.Pad('Officer',18)..O.Pad('Main',18)..O.LPad('Change',9)..'  Reason'
    for _,r in ipairs(rows) do
        local e=r.e
        local change=e.kind=='decay' and ('-'..math.floor((e.rate or .2)*100)..'%') or (O.Signed(e.delta or 0)..' '..(e.currency or ''):upper())
        local main=e.kind=='decay' and ((e.playerCount or '?')..' players') or O.MainName(d,e.main)
        out[#out+1]=O.Pad(O.Clock(e.time),13)..O.Pad(r.kind,9)..O.Pad(r.author,18)..O.Pad(main,18)..O.LPad(change,9)..'  '..tostring(A.Rules.EventReason(e) or '')
            ..(#r.flags>0 and ('   ['..table.concat(r.flags,', ')..']') or '')
    end
    if #rows==0 then out[#out+1]='  No manual changes in this period.' end
    out[#out+1]='';out[#out+1]=('BIG = at least %d EP or %d GP. OWN ACCOUNT = the officer changed their own Main.'):format(R.BIG_EP,R.BIG_GP)
    return out
end
