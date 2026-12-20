local _,A=...
local C,B=A.Compat,A.Backup
local L={};A.LiveNotices=L
-- These are display receipts only. The history journal remains the only source
-- of balances, raid state and history. Boss kills have no display-only path.
local function fid(n)return type(n)=='number' and n>=1 and n<=9007199254740991 and n%1==0 end
local function plain(s,max)return type(s)=='string' and #s>0 and #s<=max and not s:find('[%c|]') end
local function dropKey(row)return row.sourceGUID and row.sourceGUID..':'..row.item end
function L.Build(op,meta,writer,d)
    local list={};local now=C.Now()
    local function add(r)if r[2]>=now-90 and r[2]<=now+5 then list[#list+1]=r end end
    for _,e in ipairs(op.events or {}) do
        if C.FullNameKey(e.actor)==writer then
            local by=e.actorMain or C.CharacterLabel(e.actor)
            if (e.kind=='raidStart' or e.kind=='raidEnd') and e.chatVersion==1 then
                add({e.kind=='raidStart' and 'S' or 'E',e.time,e.raid or e.id,e.id,by})
            elseif e.kind=='loot' and e.currency=='gp' and e.lootSession and e.raid then
                add({'A',e.time,e.raid,e.id,by,e.main,e.delta,e.reason})
            end
        end
    end
    for raid,snap in pairs(op.drops or {}) do
        local owner=d.raids[raid] and d.raids[raid].owner
        if C.FullNameKey(snap.master)==writer or C.FullNameKey(snap.witness)==writer
            or (not snap.master and owner and C.FullNameKey(owner)==writer) then
            local old={};local before=meta.drops[raid]
            for _,r in ipairs(before and before.rows or {}) do local k=dropKey(r);if k then old[k]=true end end
            for _,r in ipairs(snap.rows or {}) do
                local k=dropKey(r);if k and not old[k] and r.mlCapture and A.Drops.Eligible(r.quality) then
                    add({'D',r.time,raid,r.sourceGUID,r.source,r.item,r.quantity});old[k]=true
                end
            end
        end
    end
    return list
end
-- Each small burst carries up to two previous receipts, so a dropped or
-- reordered packet normally repairs itself with the next live action.
function L.Publish(sync,list,send)
    local tail=sync.liveTail or {};sync.liveTail=tail
    for first=1,#list,4 do
        local rows={};for _,r in ipairs(tail) do if r[2]>=C.Now()-90 then rows[#rows+1]=r end end
        for i=first,math.min(first+3,#list) do rows[#rows+1]=list[i] end
        send(rows)
        tail={};for i=math.max(1,#rows-1),#rows do tail[#tail+1]=rows[i] end;sync.liveTail=tail
    end
end
function L.Valid(r)
    if type(r)~='table' or not fid(r[2]) or not fid(r[3]) then return false end
    local k=r[1]
    if k=='D' then return #r==7 and plain(r[4],120) and r[4]:match('^[%w%-]+$') and plain(r[5],200) and
        plain(r[6],32) and r[6]:match('^item:%d+$') and fid(r[7]) and r[7]<=100000 end
    if not fid(r[4]) or not plain(r[5],200) then return false end
    if k=='S' or k=='E' then return #r==5 and (k~='S' or r[3]==r[4]) end
    -- A mixed-version bundle may also carry a valid start, end or loot notice.
    -- Ignore legacy boss rows completely, including their cosmetic display ACK.
    if k=='B' or k=='P' then return true end
    return k=='A' and #r==8 and plain(r[6],200) and type(r[7])=='number' and r[7]>=0 and r[7]<=100000000 and plain(r[8],200)
end
function L.Show(sync,rows)
    local d,H=sync.d,A.Chat;local at=C.Now()
    for _,r in ipairs(rows) do
        local k,stamp,raid,id,label=r[1],r[2],r[3],r[4],r[5]
        if stamp>=H.since and stamp>=at-90 and stamp<=at+5 then
            if k=='S' or k=='E' then
                local r=d.raids[raid]
                if r and not r.pendingStart and (k=='S' or r.finish) then
                    H.RaidNotice(d,id,k=='S' and 'raidStart' or 'raidEnd',label,raid)
                end
            elseif k=='A' then
                -- AwardDisplay or the ledger emits this only after a row exists.
            end -- Drop feed, physical receipt or journal handles its own insertion.
        end
    end
end
L.Domain=function(scope,pk,rows)return A.HistoryHash.Hash(B.Encode({'RRT live chat v1',A.season,scope,pk,rows})) end
