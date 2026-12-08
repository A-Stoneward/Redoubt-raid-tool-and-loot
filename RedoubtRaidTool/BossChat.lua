local _,A=...
local C,M=A.Compat,A.Model
local N={};A.BossChat=N
local seen=setmetatable({},{__mode='k'})
local function once(db,raid,id,message)
    local t=seen[db] or {};seen[db]=t
    local k=string.format('%.0f:%.0f',raid,id)
    if t[k] then return end
    t[k]=true;A.Print(message)
    return true
end
local function amount(n)return (('%.10f'):format(n):gsub('0+$',''):gsub('%.$',''))end
local function signed(n)return (n>0 and '+' or '')..amount(n)end
function N.Confirm(d,name,actor,at,assessments)
    M.Boss(d,name,actor,at,assessments,true)

end
function N.Confirmed(d,e,count)
    once(d,e.raid,e.id,('%s kill confirmed. EP updated for %d %s.'):format(e.name,count,count==1 and 'player' or 'players'))
end
-- Called only for a locally committed, journal transaction. Keep the leader's
-- summary independent of whether their own character earned, lost or netted zero.
function N.Authored(d,env)
    local events=env.body.op.events
    for _,kill in ipairs(events) do if kill.kind=='boss' and kill.bossNotice==1 then
        local n=0
        for _,e in ipairs(events) do if e.boss==kill.id and e.kind=='points' and e.delta~=0 then n=n+1 end end
        N.Confirmed(d,kill,n)
        if A.Group and A.Group.SendBossGuests then
            local guests={};for _,r in ipairs(kill.assessments or {}) do if r.pug and not r.main then guests[#guests+1]=r.character end end
            if #guests>0 then A.Group.SendBossGuests(kill,guests,env) end
        end
    end end
end
function N.Guest(raid,id,name) once(A.Data(),raid,id,name..' killed. No EP change.') end
-- Pre-0.7.5 net-zero kills had no points row. Use the verified balance at THIS
-- event, including when several transactions are applied in the same batch.
local function balanceAt(db,position,main)
    local balance=db.players[main].ep
    for i=#db.ledger,position+1,-1 do
        local e=db.ledger[i]
        if e.main==main and e.currency=='ep' and e.kind=='points' then
            balance=e.before or (balance-e.delta)
        end
    end
    return balance
end
function N.Announce(db,kill,awards,position)
    local raid=db.raids[kill.raid]
    if not raid or kill.bossNotice~=1 or raid.bosses[kill.name]~=kill.id then return end
    local who=C.RosterNameKey(C.Actor());if not who then return end
    local rows=kill.assessments or {};local member
    for _,r in ipairs(rows) do if C.RosterNameKey(r.character)==who then member=r;break end end
    local label=kill.name..' killed'
    if not member then return once(db,kill.raid,kill.id,label..'.') end
    local noPoints=label..'. No EP change.'
    if not member.main or not db.players[member.main] then return once(db,kill.raid,kill.id,noPoints) end
    local flags={}
    for _,r in ipairs(rows) do if r.main==member.main then
        for _,k in ipairs(M.BossFlags) do if r[k] then flags[k]=true end end
    end end
    local parts,pos,neg,sum={},false,false,0
    for _,k in ipairs(M.BossFlags) do if flags[k] then
        local rate=kill.epValues[k];local text=M.BossLabels[k]
        if rate>0 then pos=true elseif rate<0 then neg=true end
        sum=sum+rate
        if k:match('^specialAssignment') then
            if rate~=tonumber(k:match('(%d+)$')) then text=text..': '..signed(rate) end
        else text=text..' '..signed(rate) end
        parts[#parts+1]=text
    end end
    local points=awards[member.main]
    if not points and not (pos and neg and sum==0) then return once(db,kill.raid,kill.id,noPoints) end
    local delta=points and points.delta or 0
    local total=points and points.after or balanceAt(db,position,member.main)
    return once(db,kill.raid,kill.id,label..': '..signed(delta)..' EP ('..table.concat(parts,', ')..'). Total: '..amount(total)..' EP.')
end
