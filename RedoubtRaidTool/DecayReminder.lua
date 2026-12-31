local _,A=...
local R={};A.DecayReminder=R
local C=A.Compat
-- Wednesday 1970-01-07 at 05:00 in the realm's calendar. A week key is
-- a civil time, not a local Unix timestamp. Never consult the PC time zone.
local day,week,anchor=86400,7*86400,6*86400+5*3600
local function period(t) return t-(t-anchor)%week end
local function calendarDays(year,month,d)
    -- Count whole days from 1970-01-01. In a March-based year February
    -- is the last month, so leap days belong to the completed years.
    if month<=2 then year=year-1;month=month+12 end
    return 365*year+math.floor(year/4)-math.floor(year/100)+math.floor(year/400)
        +math.floor((153*(month-3)+2)/5)+d-719469
end
function R.Week()
    local now=GetServerTime and GetServerTime() or C.Now()
    if not now or now<=0 then return end
    local get=C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    local t
    if get then
        local ok,value=pcall(get)
        if ok then t=value end
    end
    local wall
    if type(t)=='table' and t.year and t.month and t.monthDay and t.hour and t.minute then
        wall=calendarDays(t.year,t.month,t.monthDay)*day+t.hour*3600+t.minute*60
    elseif GetGameTime then
        local ok,h,m=pcall(GetGameTime)
        if not ok or not h or not m then return end
        -- Older clients only provide realm hours and minutes.
        local minutes=math.floor(now/60)
        wall=(minutes+(h*60+m-minutes+720)%1440-720)*60
    else return end
    local offset=wall-(now-now%60)
    if math.abs(offset)>14*3600 then return end
    return period(wall),offset,now
end

-- Historical timestamps can span a daylight saving transition. Check that
-- a supplied period is plausible without assuming the viewer's UTC offset.
function R.ValidWeek(key,stamp)
    return type(key)=='number' and key==period(key)
        and stamp>=key-14*3600 and stamp<key+week+14*3600
end

-- A skip is a standalone guild journal decision. It is never a points
-- event or a settings replacement. Keep at most one decision per week.
function R.Valid(body)
    local op=body.op
    local v=op and op.decaySkip
    if body.v~=3 or type(v)~='table' or next(op)~='decaySkip' or next(op,'decaySkip') then return false end
    for k in pairs(v) do if k~='time' and k~='week' and k~='actor' and k~='offset' then return false end end
    return type(v.actor)=='string' and #v.actor>0 and #v.actor<=200 and not v.actor:find('[%c|]')
        and C.FullNameKey(v.actor)==body.by and type(v.time)=='number' and v.time>0 and v.time%1==0
        and type(v.offset)=='number' and math.abs(v.offset)<=14*3600 and v.offset%60==0
        and v.week==period(v.time+v.offset)
end
function R.Index(skips,body)
    if not R.Valid(body) then return end
    local v=body.op.decaySkip
    local old=skips[v.week]
    -- Simultaneous officer decisions must converge in any delivery order.
    if not old or v.time<old.time or (v.time==old.time and v.actor<old.actor) then skips[v.week]=v end
end

-- A replay replaces the ledger. Ordinary awards only append, so the Guild
-- tab can refresh without repeatedly scanning the full points history.
local cached=setmetatable({},{__mode='k'})
local function applied(rows,key,offset)
    local state=cached[rows]
    if not state or state.week~=key or state.count>#rows then
        state={week=key,count=0};cached[rows]=state
    end
    if not state.done then
        for i=#rows,state.count+1,-1 do
            local e=rows[i]
            if e.kind=='decay' and (e.decayWeek or period(e.time+offset))==key then state.done=true;break end
        end
        state.count=#rows
    end
    return state.done
end
function R.Status(d)
    if not A.Access.CanEdit(d) then return end
    local s,h=A.Sync,A.HistorySync
    local g=s.store
    -- The live notify phase runs after both the ledger and indexes are published.
    if not s.bound or s.d~=d or not g or g.damaged or g.openReceipts or g.needsProjection
        or (s.projectJob and s.projectJob.phase~='notify') or h.loginWanted or (h.run and not h.run.background)
        or A.LocalHistory.Recovery(d) or s.HistoryBlocked() then return 'checking' end
    local key,offset,now=R.Week()
    if not key then return 'checking' end
    if applied(d.ledger,key,offset) then return 'done' end
    local skipped=s.decaySkips and s.decaySkips[key]
    if skipped then return 'skipped',skipped.actor end
    local state='due'
    if d.activeRaid or A.Access.RaidInProgress(d) then state='raid'
    else
        for _,r in pairs(d.raids) do
            if not r.finish and not r.pendingStart then state='raid';break end
        end
    end
    return state,nil,key,now,offset
end
