-- Run from the repository root with texlua tests/reviewTolerance.lua.
-- Exercise the comparison used during startup, including deferred corrections.
local addon={}
for _,file in ipairs({'Compat','Rules','Model','Journal','SyncTrace','Sync'}) do
    if file=='SyncTrace' then addon.SyncDebug={Enabled=function() return true end} end
    if file=='Sync' then
        addon.season=2;addon.FullHistory={};addon.HistorySync={};addon.GuildProfiles={}
    end
    assert(loadfile('RedoubtRaidTool/'..file..'.lua'))('RedoubtRaidTool',addon)
end
local seen={}
local function find(fn)
    if seen[fn] then return end
    seen[fn]=true
    for i=1,100 do
        local name,value=debug.getupvalue(fn,i)
        if not name then break end
        if name=='mismatch' then return value end
        if name~='_ENV' and type(value)=='function' then
            local match=find(value)
            if match then return match end
        end
    end
end
local mismatch=assert(find(addon.Sync.Bind))
local saved={id=12609530812824,kind='points',before=253.19999999999999,after=258.2000000000001,delta=5,main='Test'}
local exact=addon.Model.Copy(saved)
exact.before=253.20000000000002;exact.after=258.20000000000005
local function check(change,review)
    local disk={ledger={},players={}}
    local journal={ledger={},players={}}
    for i=1,1955 do
        local row={id=i};disk.ledger[i]=row;journal.ledger[i]=row
    end
    local actual=addon.Model.Copy(saved);disk.ledger[1956]=actual
    journal.ledger[1956]=addon.Model.Copy(exact)
    change(actual,journal.ledger[1956])
    local original=addon.Model.Copy(actual)
    assert(mismatch(disk,journal)==review)
    assert(addon.Journal.Equal(actual,review and original or journal.ledger[1956]))
end
check(function() end,false)
for _,field in ipairs({'before','after'}) do
    for _,sign in ipairs({-1,1}) do
        for _,value in ipairs({0,0.28,253.2,258.2,100000000}) do
            for _,amount in ipairs({0.009,0.009999,0.01,0.010001}) do
                check(function(row,ref) ref[field]=value;row[field]=value+sign*amount end,amount>=.01)
            end
        end
    end
end
for _,pair in ipairs({{0.28,0.29},{0.103,0.113},{253.019,253.029}}) do
    check(function(row,ref) row.after=pair[1];ref.after=pair[2] end,true)
    check(function(row,ref) row.before=pair[2];ref.before=pair[1] end,true)
end
check(function(row) row.main='Other' end,true)
check(function(row) row.delta=4.999 end,true)
check(function(row,ref) row.kind='loot';ref.kind='loot' end,false)
print('PASS: row 1956, both balance fields in both directions, one-cent threshold, recipient, delta and original review evidence')
