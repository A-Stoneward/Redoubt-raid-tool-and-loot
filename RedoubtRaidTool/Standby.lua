local _,A=...
-- Standby (bench) EP. The list lives only on this client. Awards are ordinary
-- manual EP entries ("Standby: ..."), so every addon version accepts them and
-- History, Discord and Audit show who awarded them.
local S={};A.Standby=S
local C,M,O=A.Compat,A.Model,A.OfficerTools
local function cfg()
    local p=O.Profile()
    local s=p.standby
    if type(s)~='table' then s={};p.standby=s end
    if type(s.list)~='table' then s.list={} end
    if type(s.awarded)~='table' then s.awarded={} end
    if type(s.pct)~='number' then s.pct=100 end
    if s.auto==nil then s.auto=true end
    local db=A.Data();local id=db and db.activeRaid
    if id then
        s.byRaid=s.byRaid or {};local k=('%.0f'):format(id)
        if not s.byRaid[k] then s.byRaid[k]={list=s.list,awarded={},pct=s.pct,auto=s.auto};s.list={} end
        local own=s.byRaid[k];own.auto=s.auto;own.pct=s.pct;return own
    end
    return s
end
S.Config=cfg
local function same(a,b) return type(a)=='string' and type(b)=='string' and a:lower()==b:lower() end
local function rosterKey(n) return C.RosterNameKey(n) end
-- A typed Main name or any character name resolves to the shared Main account.
function S.Resolve(d,name)
    name=O.Trim(C.Text(name) or '');if name=='' then return nil,'Empty name.' end
    for key,p in pairs(d.players) do if not (d.retired and d.retired[key]) and (same(key,name) or same(p.name or key,name)) then return p.name or key end end
    local wanted=rosterKey(name)
    -- A roster refresh can relink or clear an alt without changing the saved
    -- character used in past awards. Resolve the current link first.
    local guild=A.GuildMembers()
    for _,row in ipairs(M.GuildRows(d,guild)) do
        if not row.pending and same(row.main,name) then return row.main end
        for _,c in ipairs(row.characters) do
            if same(c.character,name) or (wanted and rosterKey(c.character)==wanted) then
                if row.pending then return nil,'No confirmed Main for '..name end
                return row.main
            end
        end
    end
    for character,main in pairs(d.characters) do
        if same(character,name) or (wanted and rosterKey(character)==wanted) then
            if d.retired and d.retired[main] then return nil,'Profile archived.' end
            local p=d.players[main];return p and (p.name or main) or main
        end
    end
    return nil,'Unknown Main or character: '..name
end
local function sortList(s) table.sort(s.list,function(a,b) return a:lower()<b:lower() end) end
function S.Add(text)
    local d=A.Data();local s=cfg();local added,errors={},{}
    for _,n in ipairs(O.Split(text)) do
        local main,err=S.Resolve(d,n)
        if main then
            local dup=false;for _,m in ipairs(s.list) do if same(m,main) then dup=true;break end end
            if dup then errors[#errors+1]=main..' is already on the list.' else s.list[#s.list+1]=main;added[#added+1]=main end
        else errors[#errors+1]=err end
    end
    sortList(s);return added,errors
end
function S.Remove(text)
    local d=A.Data();local s=cfg();local removed={}
    for _,n in ipairs(O.Split(text)) do
        local main=S.Resolve(d,n) or n
        for i=#s.list,1,-1 do if same(s.list[i],main) or same(s.list[i],n) then removed[#removed+1]=s.list[i];table.remove(s.list,i) end end
    end
    return #removed>0 and table.concat(removed,', ') or 'nobody'
end
function S.Clear() cfg().list={} end
function S.SetPercent(v)
    local n=tonumber(v);assert(n and n>=0 and n<=100,'Standby EP percent must be 0-100.')
    -- cfg() refreshes per-raid settings from the profile on every call.
    local s=cfg();s.pct=math.floor(n+.5);O.Profile().standby.pct=s.pct
    return 'Standby EP: '..s.pct..'% of the raid award.'
end
function S.SetAuto(on)
    local s=cfg();s.auto=on and true or false;O.Profile().standby.auto=s.auto
    return on and 'Standby EP is awarded automatically with attendance and every boss kill.' or 'Automatic standby EP is off. Use Award now.'
end
-- Mains of the current raid never receive standby EP for the same award.
local function inRaid()
    local set={}
    for _,m in ipairs(A.currentRaidMembers or {}) do if m.main then set[m.main:lower()]=true end end
    return set
end
function S.InRaid(main) return inRaid()[main:lower()] or false end
local function award(d,amount,reason)
    local s=cfg();local present=inRaid()
    local ok,skipped,failed={},{},{}
    local actor,stamp,guild=C.Actor(),C.Now(),A.GuildMembers()
    for _,main in ipairs(s.list) do
        if present[main:lower()] then skipped[#skipped+1]=main
        else
            local good,err=pcall(M.MainPoints,d,main,'ep',amount,reason,actor,stamp,guild)
            if good then ok[#ok+1]=main
            else failed[#failed+1]=main..' ('..tostring(err):gsub('^[^:]*:%d+: ','')..')' end
        end
    end
    local parts={('Standby %s EP: %s'):format(O.Signed(amount),#ok>0 and table.concat(ok,', ') or 'nobody')}
    if #skipped>0 then parts[#parts+1]='in the raid, skipped: '..table.concat(skipped,', ') end
    if #failed>0 then parts[#parts+1]='failed: '..table.concat(failed,', ') end
    return table.concat(parts,'; ')..'.',#ok,#failed
end
local function raidKey(d) return d.activeRaid and ('%.0f'):format(d.activeRaid) end
-- One automatic award per raid and label (attendance, each boss).
function S.Award(d,label,base)
    local s=cfg();local key=raidKey(d)
    if not key or #s.list==0 then return end
    local done=s.awarded[key]
    if type(done)~='table' then done={};s.awarded[key]=done end
    if done[label] then return 'Standby EP for '..label..' was already awarded.' end
    local amount=math.floor((base or 0)*s.pct+.5)/100
    if amount<=0 then return end
    local text,ok,failed=award(d,amount,'Standby: '..label)
    if ok>0 or failed==0 then done[label]=true end
    return text
end
function S.AwardManual(d,amount,reason)
    A.Access.Require(d)
    assert(type(amount)=='number' and amount>0 and amount<=1000,'Standby EP must be between 0 and 1000.')
    assert(#cfg().list>0,'The standby list is empty.')
    reason=O.Trim(reason);if reason=='' then reason='Standby' elseif not reason:lower():find('^standby') then reason='Standby: '..reason end
    local text=award(d,amount,reason:sub(1,200))
    return text
end
-- Runs after the caller has committed the attendance or boss batch: standby
-- entries must not join that batch, or older clients would not treat it as one.
local function after(d,label,base)
    if not A.db or d~=A.Data() or not cfg().auto or #cfg().list==0 then return end
    local raid=d.activeRaid;local tries=0
    local function run()
        tries=tries+1
        if not A.db or d~=A.Data() or d.activeRaid~=raid then return end
        if A.Sync and A.Sync.dirty and A.Sync.Commit then A.Sync.Commit(d) end
        if A.Sync and A.Sync.dirty and tries<15 then O.After(2,run);return end
        local ok,text=pcall(S.Award,d,label,base)
        if text then A.Print(ok and text or ('Standby: '..tostring(text))) end
        if A.Sync and A.Sync.dirty and A.Sync.Commit then A.Sync.Commit(d) end
        if A.UI then A.UI.Refresh() end
    end
    O.After(0,run)
end
local attendance=M.Attendance
function M.Attendance(d,rows,actor,stamp)
    local e=attendance(d,rows,actor,stamp)
    after(d,'On-time attendance',e.epPerMain)
    return e
end
local boss=M.Boss
function M.Boss(d,name,actor,stamp,assessments,notify)
    local e,changed=boss(d,name,actor,stamp,assessments,notify)
    local rates=A.Rules.Get(d).bossEP
    after(d,tostring(name)..' kill',rates and rates.bossKill or 0)
    return e,changed
end
-- A new raid needs a new bench: clear the list when the raid ends.
local function clearAfterEnd(d,id)
    if A.db and d==A.Data() and id then local st=O.Profile().standby
        if st and st.byRaid then st.byRaid[('%.0f'):format(id)]=nil end
    end
end
local endRaid=M.EndRaid
function M.EndRaid(d,actor,stamp)
    local id=d.activeRaid;local r=endRaid(d,actor,stamp);clearAfterEnd(d,id);return r
end
local closeGuildRaid=M.CloseGuildRaid
function M.CloseGuildRaid(d,id)
    local event=closeGuildRaid(d,id)
    clearAfterEnd(d,id)
    return event
end
local endDeparted=M.EndDepartedRaid
function M.EndDepartedRaid(d,m,stamp)
    local r=endDeparted(d,m,stamp);clearAfterEnd(d,m.id);return r
end
function S.Lines()
    local d=A.Data();local s=cfg();local lines={}
    lines[1]=('Standby list (%d)  /  %d%% of raid EP  /  automatic: %s'):format(#s.list,s.pct,s.auto and 'on' or 'off')
    if #s.list==0 then lines[#lines+1]='  (empty)' end
    for _,main in ipairs(s.list) do
        local key;for k,p in pairs(d.players) do if not (d.retired and d.retired[k]) and (same(p.name or k,main) or same(k,main)) then key=k;break end end
        local p=key and d.players[key]
        lines[#lines+1]=('  %s%s%s'):format(O.Pad(main,24),p and ('EP '..O.Num(p.ep)..'  GP '..O.Num(p.gp)) or 'no account yet',S.InRaid(main) and '   (in the raid now: skipped)' or '')
    end
    local key=raidKey(d);local done=key and s.awarded[key]
    if done and next(done) then
        local list={};for label in pairs(done) do list[#list+1]=label end;table.sort(list)
        lines[#lines+1]='';lines[#lines+1]='Awarded in this raid: '..table.concat(list,', ')
    end
    -- The last standby entries of this raid, straight from the history.
    if d.activeRaid then
        local rows={}
        for i=#d.ledger,1,-1 do
            local e=d.ledger[i]
            if e.raid==d.activeRaid and e.kind=='points' and e.manual==1 and type(e.reason)=='string' and e.reason:find('^Standby') then
                rows[#rows+1]=('  %s  %s %s EP  %s'):format(O.Clock(e.time),O.Pad(O.MainName(d,e.main),20),O.Signed(e.delta),e.reason)
                if #rows>=30 then break end
            end
            if e.kind=='raidStart' and e.id==d.activeRaid then break end
        end
        if #rows>0 then lines[#lines+1]='';lines[#lines+1]='Standby EP in this raid:';for _,r in ipairs(rows) do lines[#lines+1]=r end end
    end
    return lines
end
