local _,A=...
-- On-demand timing of sync callbacks: /rr perf start, then /rr perf stop.
-- While idle a call costs one table lookup. Nested labels overlap.
local P={};A.Perf=P
local function finish(label,started,...)
    local s=P.session
    if s then
        local elapsed=s.clock()-started
        -- Another addon may reset the shared profiling timer mid-callback.
        if elapsed>=0 then
            local x=s.samples[label]
            if not x then x={calls=0,total=0,peak=0,slow=0};s.samples[label]=x end
            x.calls=x.calls+1;x.total=x.total+elapsed
            if elapsed>x.peak then x.peak=elapsed end
            if elapsed>=8 then x.slow=x.slow+1 end
        end
    end
    return ...
end
function P.Run(label,fn,...)
    local s=P.session
    if not s then return fn(...) end
    return finish(label,s.clock(),fn(...))
end
function P.Start()
    if P.session then return 'Timing is already running. /rr perf stop prints the results.' end
    if type(debugprofilestop)~='function' then return 'This client has no high-resolution timer.' end
    P.session={clock=debugprofilestop,samples={},started=GetTime and GetTime() or 0}
    return 'Sync timing started. /rr perf stop prints the results.'
end
function P.Stop()
    local s=P.session
    if not s then return 'Timing is not running. Start it with /rr perf start.' end
    P.session=nil
    local labels={};for label in pairs(s.samples) do labels[#labels+1]=label end
    table.sort(labels)
    local seconds=GetTime and math.floor(GetTime()-s.started+.5) or 0
    local lines={('Sync timing over %d s (ms; slow = 8 ms or more):'):format(seconds)}
    for _,label in ipairs(labels) do
        local x=s.samples[label]
        lines[#lines+1]=('%s: %d calls, max %.2f, mean %.2f, slow %d'):format(label,x.calls,x.peak,x.total/x.calls,x.slow)
    end
    if #labels==0 then lines[#lines+1]='No sync callbacks ran.' end
    return table.concat(lines,'\n')
end
function P.Command(rest)
    rest=(rest or ''):lower()
    if rest=='start' then return P.Start() elseif rest=='stop' then return P.Stop() end
    return 'Use /rr perf start, then /rr perf stop.'
end

-- CPU samples are elapsed profiler time inside callbacks, never wait between frames.
local function ms()return A.HistorySync.CPU() end
local function wall()return GetTime and GetTime() or 0 end
function P.BeginLogin()
    P.login={start=wall(),phases={},peak=0,over=0,cpu=0,frames=0}
end
function P.Sample(label,from)
    local s=P.login;if not s or s.done then return end
    local dt=math.max(0,ms()-from)
    local v=s.phases[label] or {cpu=0,peak=0}
    v.cpu=v.cpu+dt;v.peak=math.max(dt,v.peak);s.phases[label]=v
end
function P.Frame(from,budget)
    local s=P.login;if not s or s.done then return end
    local dt=math.max(0,ms()-from)
    s.frames=s.frames+1;s.cpu=s.cpu+dt;s.peak=math.max(dt,s.peak)
    if dt>budget then s.over=s.over+1 end
    if s.finished or (wall()-s.start>60 and not A.HistorySync.run) then s.done=wall() end
end
function P.LoginText()
    local s=P.login;if not s then return 'Login: not sampled' end
    local lines={}
    for k,v in pairs(s.phases) do lines[#lines+1]=('%s %.2f/%.2f'):format(k,v.cpu,v.peak) end
    table.sort(lines)
    return ('Login: %s | elapsed %.2fs; sync CPU %.2f ms; peak sync frame %.2f ms; %d/%d over budget; first partner reply %s\nPhase CPU/peak step ms: %s'):format(
        A.Sync.startupMode or 'loading',(s.done or wall())-s.start,s.cpu,s.peak,s.over,s.frames,
        s.reply and ('%.0f ms'):format(s.reply*1000) or '-',table.concat(lines,', '))
end
