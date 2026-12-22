local _,A=...
-- Anti-entropy for the guild journal. A live broadcast is delivered at most
-- once and only to clients that are listening at that moment; this periodic
-- comparison is what makes all online clients converge on the same history.
-- Advertise contiguous writer heads. Large histories use a recent sample
-- and the same digest of all heads. A missing head can be requested directly.
-- Display and balances still come only from verified journal records.
local G={};A.Gossip=G
local C=A.Compat
local PERIOD=60        -- seconds between beacons of one history state
local FRESH=200        -- how long an advertisement stays usable
local BUSY=40          -- queued transfers above which requests are declined
local function now() return GetTime and GetTime() or A.Sync.clock end
local function H() return A.HistorySync end
-- Session counters for Settings > Client info; never transmitted.
G.stats={sent=0,differing=0,requests=0,served=0}
function G.Reset()
    G.seen={};G.next=nil;G.want={};G.expect={};G.sent={};G.told={};G.asked={};G.prefixes=nil;G.prefixCount=nil
    G.healAt=nil;G.healWait=nil;G.tickAt=nil;G.cleanAt=nil;G.token=nil;G.tokenAt=nil
    G.compared={}
    if A.Checkpoint then A.Checkpoint.Reset() end
end
G.Reset()
-- Ten hex characters identify a writer stream on the wire.
local function streams()
    local s=A.Sync;local n=0;for _ in pairs(s.streams) do n=n+1 end
    if G.prefixes and G.prefixCount==n then return G.prefixes end
    local map={};for pk in pairs(s.streams) do local k=pk:sub(1,10);map[k]=map[k]==nil and pk or false end
    G.prefixes=map;G.prefixCount=n;return map
end
local function ready()
    local s=A.Sync
    return s.bound and s.registered and s.firstRoster and not s.inactive and s.store and not s.store.damaged
end
local function busy()
    local n=0;for _ in pairs(A.Sync.jobs) do n=n+1;if n>BUSY then return true end end
    return false
end
-- Older receivers discard advertisements above 128 parts. Keep the latest
-- seven heads in a single packet (even with 16-digit sequence numbers).
-- The marker cannot be a ten-digit writer prefix, so legacy receivers still
-- request the advertised rows while newer ones can detect omissions.
local function recent(s)
    local keys,clocks={},{}
    for pk,h in pairs(s.head) do
        local e=s.store.entries[h.id]
        local clock=e and e.body.clock or 0
        local i=1
        while keys[i] and (clocks[i]>clock or clocks[i]==clock and keys[i]<pk) do i=i+1 end
        if i<=7 then
            for j=7,i+1,-1 do keys[j]=keys[j-1];clocks[j]=clocks[j-1] end
            keys[i]=pk;clocks[i]=clock
        end
    end
    local list={'0=0'}
    for _,pk in ipairs(keys) do list[#list+1]=pk:sub(1,10)..'='..('%.0f'):format(s.head[pk].n) end
    return table.concat(list,',')
end
-- HB = heads beacon; HK = raid checkpoint (same body, asks the raid to answer).
local function lines(kind)
    local s=A.Sync;local list={}
    local head=kind..'|'..H().io.digest():sub(1,12)..'|'
    for pk,h in pairs(s.head) do
        if #list==128 then return {head..'1/1|'..recent(s)} end
        list[#list+1]=pk:sub(1,10)..'='..('%.0f'):format(h.n)
    end
    table.sort(list)
    local parts={};local line=''
    for _,item in ipairs(list) do
        if #line+#item+1>200 then parts[#parts+1]=line;line='' end
        line=line..(line=='' and '' or ',')..item
    end
    parts[#parts+1]=line
    local out={};for i,p in ipairs(parts) do out[i]=head..i..'/'..#parts..'|'..p end
    return out
end
local function beacon(t)
    for _,m in ipairs(lines('HB')) do H().io.raw(m) end
    G.stats.sent=G.stats.sent+1
    G.next=t+PERIOD*(.85+math.random()*.3)
end
-- Raid traffic uses its own prefix, so it does not take from the allowance
-- that guild history transfers need.
local function groupChannel()
    if IsInRaid and IsInRaid() then return 'RAID' end
    if IsInGroup and IsInGroup() then return 'PARTY' end
end
G.GroupChannel=groupChannel
local function raidBeacon(kind)
    local ch=A.Sync.GroupTransport(groupChannel());local fn=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not ch or not fn then return false end
    local all=true
    for _,m in ipairs(lines(kind)) do
        local ok,res,code=pcall(fn,A.Sync.prefix..'R',m,ch)
        if ok and not (issecretvalue and issecretvalue(code)) and type(code)=='number' then res=code end
        if not ok or (issecretvalue and issecretvalue(res)) or (res~=nil and res~=true and res~=0) then all=false end
    end
    return all
end
function G.ShareGroupHeads() return raidBeacon('HB') end
local function mine(pk10)
    local pk=streams()[pk10];local h=pk and A.Sync.head[pk]
    return h and h.n or 0
end
-- The sender logged in while this client was not listening, or was dropped
-- from the version cache. Ask once per minute; one token serves that minute
-- because a peer answers each token only once.
local function learn(peer,t)
    if G.asked[peer] and t-G.asked[peer]<60 then return end
    G.asked[peer]=t
    if not G.token or t-G.tokenAt>=60 then
        local s=A.Sync;s.serial=s.serial+1;G.token=s.nonce..'-'..s.serial;G.tokenAt=t
    end
    A.Versions.refresh=G.token
    H().io.raw('RV?|'..A.version..'|'..G.token,peer)
end
-- Raw messages: HB = heads beacon (GUILD or RAID), HK = raid checkpoint (RAID),
-- HG = get records (WHISPER).
function G.Raw(m,peer,ch)
    local op=m:sub(1,3)
    if op~='HB|' and op~='HG|' and op~='HK|' and op~='HS|' then return false end
    if not ready() then return true end
    local t=now()
    if not A.Versions.Peer(peer) then
        learn(peer,t);return true
    end
    if not A.Versions.Allows(peer) then return true end
    -- A legacy checkpoint carries writer heads, not a content fingerprint.
    -- Use its hints for gap repair, but never attest equality via HS.
    if op=='HS|' then return true end
    if op=='HB|' or op=='HK|' then
        local digest,part,parts,list=m:match('^H[BK]|(%x+)|(%d+)/(%d+)|([%x=,]*)$')
        if not digest or #digest~=12 then return true end
        if ch~='RAID' and ch~='PARTY' and not (op=='HB|' and ch=='GUILD') then return true end
        local own=H().io.digest():sub(1,12)
        part,parts=tonumber(part),tonumber(parts)
        if not part or not parts or part<1 or part>parts or parts>65535 then return true end
        if digest==own then
            G.seen[peer]=nil
            -- Someone already announced exactly this state: stay quiet for a period.
            if ch=='GUILD' then G.next=t+PERIOD*(.85+math.random()*.3) end
            return true
        end
        local v=G.seen[peer]
        if not v or v.digest~=digest or v.total~=parts or t-v.at>FRESH then
            v={digest=digest,total=parts,parts={},got=0};G.seen[peer]=v
        end
        v.at=t;G.stats.differingAt=t
        if parts>128 or list:sub(1,4)=='0=0,' then
            -- Also accept oversized legacy announcements without retaining
            -- every fragment. Give cheap HG repairs time to finish first.
            v.partial=true;v.checkAt=v.checkAt or t+25+math.random()*20
        else
            if not v.parts[part] then v.got=v.got+1 end
            v.parts[part]=list
            if v.got==parts then v.checkAt=v.checkAt or t+5 end
        end
        -- Requests are spread over a few seconds: a whole raid asking one
        -- leader at once would only queue behind the send allowance.
        local start=t+2+math.random()*8

        for pk10,n in list:gmatch('(%x+)=(%d+)') do
            n=tonumber(n)
            if #pk10==10 and n and n>=1 and n<=9007199254740991 then
                if n>mine(pk10) then
                    local w=G.want[pk10]
                    if not w then w={peers={},at=start,wait=15};G.want[pk10]=w end
                    w.peers[peer]={n=n,at=t}
                end
            end
        end
        return true
    end
    local pk10,a,z=m:match('^HG|(%x+)|(%d+)|(%d+)$');a,z=tonumber(a),tonumber(z)
    if ch~='WHISPER' or not pk10 or #pk10~=10 or not a or not z or a<1 or z<a or z-a>=8 or busy() or A.Sync.HistoryBlocked() then return true end
    local s=A.Sync;local pk=streams()[pk10];local stream=pk and s.streams[pk];if not stream then return true end
    local own=C.FullNameKey(C.Actor());local writer=A.Access.CanEdit(s.d)
    local head=s.head[pk] and s.head[pk].n or 0
    for seq=a,math.min(z,head) do
        local id=stream[seq];local e=id and s.store.entries[id]
        if not e then break end
        -- This peer is catching up. Wait for its next announcement before
        -- considering a pull in the opposite direction.
        local v=G.seen[peer];if v and v.partial then v.checkAt=nil end
        G.stats.served=G.stats.served+1
        if writer and e.body.by==own then
            -- The author's own rebroadcast repairs every listener at once. A peer
            -- that asks again did not receive it and gets a direct copy.
            local k=id..peer
            if G.told[k] and t-G.told[k]<300 then H().io.entry(e,peer,2,nil,true)
            else
                G.told[k]=t
                if not G.sent[id] or t-G.sent[id]>=30 then G.sent[id]=t;H().io.entry(e,nil,1,nil,true) end
            end
        else H().io.entry(e,peer,2,nil,true) end
    end
    return true
end
-- A whispered record is accepted only from a peer it was requested from.
function G.Expecting(peer)
    local at=G.expect[peer];return at~=nil and now()-at<120
end
-- /rr checkpoint, typically a raid leader's macro after a boss: everyone in
-- the group compares with this client's history and differing members answer.
function G.Checkpoint() return A.Checkpoint.Start() end
local function direction(v)
    if v.partial or v.got~=v.total or A.Sync.store.openReceipts or A.Sync.store.needsProjection then return 'unknown' end
    local map,remote=streams(),{}
    for _,line in ipairs(v.parts) do
        if line~='' then for pair in (line..','):gmatch('([^,]*),') do
            local k,n=pair:match('^(%x+)=(%d+)$');n=tonumber(n)
            if not k or #k~=10 or not n or n<1 or n>9007199254740991 or map[k]==false or remote[k] then return 'unknown' end
            remote[k]=n
        end end
    end
    local ahead,behind=false,false
    for pk,h in pairs(A.Sync.head) do
        local k=pk:sub(1,10);if map[k]==false then return 'unknown' end
        local n=remote[k] or 0
        if n>h.n then ahead=true elseif n<h.n then behind=true end
        remote[k]=nil
    end
    if next(remote) then ahead=true end
    if ahead and behind then return 'diverged' end
    if not ahead and not behind then return 'unknown',true end
    return ahead and 'newer' or 'older'
end
-- A complete officer announcement with the same counts but different IDs,
-- or a truncated one, may still hide a fork. Wait for the scheduled check.
function G.PendingComparison()
    if next(G.want) then return true end
    local t,own=now()
    for peer,v in pairs(G.seen) do
        if v.checkAt and t-v.at<FRESH then
            own=own or H().io.digest():sub(1,12)
            if v.digest~=own and not G.compared[own..v.digest] and A.Versions.Fingerprint(peer) then
                local row=A.Sync.GuildPeer(peer)
                if row and C.WriterRank(row.rank) then
                    if v.partial then return true end
                    local _,same=direction(v)
                    if same then return true end
                end
            end
        end
    end
    return false
end
local function summary()
    local rows,n={}, {newer=0,older=0,diverged=0,unknown=0}
    for peer,v in pairs(G.seen) do
        if now()-v.at>FRESH or v.digest==H().io.digest():sub(1,12) then G.seen[peer]=nil
        else
            local dir=direction(v);n[dir]=n[dir]+1
            rows[#rows+1]=peer..': '..dir
        end
    end
    table.sort(rows);G.stats.differing=#rows
    return rows,n
end
function G.Detail()
    local rows=summary()
    return 'Background sync (peer relative to me): '..(#rows==0 and 'no differences' or table.concat(rows,', '))
end
function G.Status()
    local s=G.stats;local rows,n=summary()
    local line=('Background sync: %d announcements sent | %d differing peers (newer %d, older %d, diverged %d, unknown %d) | %d repair requests sent | %d records served to others'):format(
        s.sent,#rows,n.newer,n.older,n.diverged,n.unknown,s.requests,s.served)
    return line..A.Checkpoint.Status()
end
-- A long section transfer may have stored hundreds of rows before the
-- published writer heads advance. Avoid asking for them again. Count data
-- progress on either side, not pings or an idle fingerprint watcher.
local function transferring(t)
    local function active(c)
        return c.bulkAt and t-c.bulkAt<45 and not (c.failed or c.retired or c.reported or c.same)
    end
    local run=H().run
    if run then
        if t-run.start<120 then return true end
        for _,c in pairs(run.selected) do if active(c) then return true end end
    end
    for _,c in pairs(A.FullHistory.watch) do if active(c) then return true end end
end
function G.Tick()
    local t=now()
    if t<(G.tickAt or 0) then return end;G.tickAt=t+1
    A.Checkpoint.Tick(t)
    if not ready() then G.next=nil;return end
    if not G.next then G.next=t+10+math.random()*20 end
    local s=A.Sync;local running=H().run~=nil
    -- A history transfer that ended early leaves stored records unindexed and
    -- the visible balances frozen until something else triggers a rebuild.
    -- Finish that work here, and retry records that are still staged.
    if t>=(G.healAt or 0) and not running and not next(s.verifying) then
        G.healWait=math.min((G.healWait or 5)*2,60);G.healAt=t+G.healWait
        if next(s.staged) then s.applyAt=s.applyAt or t
        elseif s.store.needsProjection then pcall(s.FullRebuild)
        else G.healWait=nil;G.healAt=t+10 end
    end
    if t>=G.next and not s.queue[8] and not s.HistoryBlocked() then beacon(t) end
    if not G.cleanAt or t>=G.cleanAt then G.cleanAt=t+60
        for k,at in pairs(G.expect) do if t-at>=120 then G.expect[k]=nil end end
        for k,at in pairs(G.sent) do if t-at>=30 then G.sent[k]=nil end end
        for k,at in pairs(G.told) do if t-at>=300 then G.told[k]=nil end end
        for k,at in pairs(G.asked) do if t-at>=60 then G.asked[k]=nil end end
        for k,at in pairs(G.compared) do if t-at>=300 then G.compared[k]=nil end end
    end
    if transferring(t) then return end
    -- Equal lengths can mask different originals. A sampled beacon can also
    -- omit a missing predecessor, leaving the tail staged and HG unresolved.
    -- Compare only with officers, once per pair of differing digests.
    if not running and next(G.seen) and A.HistoryFingerprint.View() then
        local own
        for peer,v in pairs(G.seen) do
            if t-v.at>=FRESH then G.seen[peer]=nil
            elseif v.checkAt and t>=v.checkAt and (v.partial or not next(G.want) and A.FullHistory.ReadyRoot()) then
                v.checkAt=nil
                own=own or H().io.digest():sub(1,12)
                local key=own..v.digest
                local row=s.GuildPeer(peer)
                local _,sameCounts=direction(v)
                if v.digest~=own and not G.compared[key] and (v.partial or sameCounts)
                    and row and C.WriterRank(row.rank) and A.Versions.Fingerprint(peer) then
                    G.compared[key]=t
                    H().Start('login',peer)
                    return
                end
            end
        end
    end
    for pk10,w in pairs(G.want) do
        local have=mine(pk10);local best,candidates=0,{}
        for peer,ad in pairs(w.peers) do
            if t-ad.at>FRESH or ad.n<=have or not A.Versions.Allows(peer) then w.peers[peer]=nil
            else
                local endSeq=math.min(ad.n,have+8)
                if endSeq>best then best=endSeq;candidates={} end
                if endSeq==best then candidates[#candidates+1]=peer end
            end
        end
        if #candidates==0 then G.want[pk10]=nil
        else
            -- Progress since the last request: continue at once with the next range.
            if w.have~=have then w.have=have;w.wait=15;if w.askedAt then w.at=t end end
            if t>=w.at then
                table.sort(candidates)
                local peer=candidates[math.random(#candidates)]
                G.stats.requests=G.stats.requests+1;G.expect[peer]=t;w.askedAt=t;w.at=t+w.wait*(.8+math.random()*.4);w.wait=math.min(w.wait*2,120)
                A.SyncTrace.Background(pk10,have+1,math.min(best,have+8))
                H().io.raw('HG|'..pk10..'|'..('%.0f'):format(have+1)..'|'..('%.0f'):format(math.min(best,have+8)),peer)
                break -- one request per second; the shared send budget is small
            end
        end
    end
end
