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
