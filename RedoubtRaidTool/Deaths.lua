local _,A=...
-- Who died during a successful boss attempt. Used only to pre-check "Death" in
-- the Boss Kill assessment; the raid leader still reviews and confirms it.
-- Polls UnitIsDeadOrGhost between ENCOUNTER_START and ENCOUNTER_END. Feign
-- Death is not death. Players already dead at the pull are not counted unless
-- they are resurrected and die again. A value the client hides is skipped.
local D={};A.Deaths=D
local C,O=A.Compat,A.OfficerTools
local KEEP=2*3600
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function call(fn,...) if not fn then return end;local ok,v=pcall(fn,...);if ok then return readable(v) end end
local function norm(n) return type(n)=='string' and n:lower():gsub('[^%w]','') or nil end
local function store()
    local s=O.Profile();if type(s.deaths)~='table' then s.deaths={} end
    local now=C.Now()
    for k,v in pairs(s.deaths) do if type(v)~='table' or not v.at or now-v.at>KEEP then s.deaths[k]=nil end end
    return s.deaths
end
local function units() return A.Monitor and A.Monitor.Units() or {} end
function D.Poll()
    local a=D.attempt;if not a then return end
    for _,unit in ipairs(units()) do
        local name=C.Identity(unit);local key=name and C.FullNameKey(name)
        if key then
            local dead=call(UnitIsDeadOrGhost,unit)
            if dead==true then
                if a.state[key]==nil then a.state[key]='pre' elseif a.state[key]=='alive' then a.state[key]='dead';a.names[key]=name end
            elseif dead==false then
                if a.state[key]~='dead' then a.state[key]='alive' end
            end
        end
    end
end
function D.Start(name)
    local id=A.Data().activeRaid;if not id then D.attempt=nil;return end
    D.attempt={raid=id,name=C.Text(name),state={},names={},started=C.Now()}
    D.Poll()
    -- Characters already dead at the first poll stay 'pre' until they are alive again.
end
function D.End(name,success)
    D.Poll()
    local a=D.attempt;D.attempt=nil
    if not a or not success or a.raid~=A.Data().activeRaid then return end
    name=C.Text(name) or a.name;local k=norm(name);if not k or k=='' then return end
    local dead={};local n=0
    for key,state in pairs(a.state) do if state=='dead' then dead[key]=a.names[key] or key;n=n+1 end end
    store()[('%.0f:'):format(a.raid)..k]={raid=a.raid,name=name,dead=dead,count=n,at=C.Now()}
    if n>0 and A.Access and A.Access.CanControlRaid(A.Data()) then A.Print(('%s: %d %s during the kill. Death is pre-checked in the Boss Kill assessment.'):format(name,n,n==1 and 'death' or 'deaths')) end
end
-- The kill record for a boss of the assessment list. Encounter names usually
-- equal boss names; otherwise the most recent kill (15 min) is used if no
-- other boss of the raid claims it.
function D.For(boss,bossList)
    local s=store();local k=norm(boss)
    local id=A.Data().activeRaid;if not id then return end
    k=k and ('%.0f:'):format(id)..k;if k and s[k] then return s[k] end
    local latest
    for _,v in pairs(s) do if v.raid==id and (not latest or v.at>latest.at) then latest=v end end
    if not latest or C.Now()-latest.at>900 then return end
    local lk=norm(latest.name)
    for _,other in ipairs(bossList or {}) do if norm(other)==lk then return end end
    return latest
end
function D.Died(boss,member,bossList)
    local k=D.For(boss,bossList);if not k then return nil end
    for _,n in ipairs({member.liveName,member.character}) do
        local key=n and C.FullNameKey(n)
        if key and k.dead[key] then return true end
    end
    return nil
end
function D.Lines()
    local s=store();local list={}
    for _,v in pairs(s) do list[#list+1]=v end
    table.sort(list,function(a,b) return a.at>b.at end)
    local lines={'Deaths in boss kills of the last two hours (pre-checked in Boss Kill):'}
    if #list==0 then lines[2]='  No boss kill recorded yet. Deaths are tracked from the pull to the kill.' end
    for _,v in ipairs(list) do
        local names={};for _,n in pairs(v.dead) do names[#names+1]=C.CharacterLabel(n) end;table.sort(names)
        lines[#lines+1]=('  %s  %s: %s'):format(O.Clock(v.at),v.name,#names>0 and table.concat(names,', ') or 'nobody died')
    end
    if D.attempt then lines[#lines+1]='';lines[#lines+1]='Encounter in progress: '..tostring(D.attempt.name) end
    return lines
end
function D.Init()
    if D.frame then return end
    local f=CreateFrame('Frame');D.frame=f
    pcall(f.RegisterEvent,f,'ENCOUNTER_START');pcall(f.RegisterEvent,f,'ENCOUNTER_END')
    f:SetScript('OnEvent',function(_,event,_,name,_,_,success)
        if not A.db then return end
        local ok,err=pcall(function()
            if event=='ENCOUNTER_START' then D.Start(name)
            else D.End(name,readable(success)==1) end
        end)
        if not ok then A.Print('Deaths: '..tostring(err)) end
    end)
    local elapsed=0
    f:SetScript('OnUpdate',function(_,dt)
        if not D.attempt then return end
        elapsed=elapsed+dt
        if elapsed>=.5 then elapsed=0;pcall(D.Poll) end
    end)
end
