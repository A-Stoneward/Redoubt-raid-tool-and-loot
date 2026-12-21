local _,A=...
-- A checkpoint compares verified content, never the heads used to discover gaps.
-- GUILD gossip remains independent. Each group request carries its own token so
-- overlapping requests and late replies cannot satisfy another comparison.
local K={};A.Checkpoint=K
local C=A.Compat
local function clock()return GetTime and GetTime() or A.Sync.clock end
local function tokenOK(id)return #id<=40 and id:match('^%d+%-%d+%-%d+$') end
local function hashOK(s)return s=='-' or A.HistoryHash.ValidHex(s,64) end
local function fingerprint()
    local s=A.Sync
    if not s.bound or not s.store or A.LocalHistory.Recovery(s.d) then return '-' end
    return A.FullHistory.ReadyRoot() or '-'
end
local function roster()
    local m={};local me=C.RosterNameKey(C.Actor())
    for _,r in ipairs(C.Roster()) do
        local k=C.RosterNameKey(r.name)
        if k and k~=me and r.online~=false and A.Sync.GroupPeer(r) then
            m[k]=C.CharacterLabel(r.name)
        end
    end
    return m
end
function K.Reset()
    K.run=nil;K.responses={};K.received=nil;K.headOfferAt=nil
end
K.Reset()
local function send(msg)
    local f=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    local ch=A.Sync.GroupTransport(A.Gossip.GroupChannel())
    if not ch or not f then return false end
    local ok,res,code=pcall(f,A.Sync.prefix..'R',msg,ch)
    if ok and not (issecretvalue and issecretvalue(code)) and type(code)=='number' then res=code end
    return ok and not (issecretvalue and issecretvalue(res)) and (res==nil or res==true or res==0)
end
local function heads()return A.HistorySync.io.digest():sub(1,12) end
local function offerHeads(t)
    if not K.headOfferAt or t-K.headOfferAt>=5 then
        K.headOfferAt=t;A.Gossip.ShareGroupHeads()
    end
end
local function ask(c)return send('Q5|'..c.id..'|'..c.root..'|'..c.heads) end
function K.Start()
    local s=A.Sync;local ch=A.Gossip.GroupChannel()
    if not s.bound or not s.registered or not s.firstRoster or s.inactive then return 'Raid checkpoint: guild roster is not ready yet.' end
    if not ch then return 'Raid checkpoint: you are not in a raid or party.' end
    local t=clock()
    if K.run and not K.run.summary and t-K.run.at<35 then return 'Raid checkpoint already running.' end
    s.serial=s.serial+1
    K.run={id=s.nonce..'-'..s.serial,at=t,channel=ch}
    return 'Raid checkpoint: comparing verified history fingerprints; the result follows in chat.'
end
function K.Raw(m,peer,ch)
    local op=m:sub(1,3)
    if op~='Q5|' and op~='A5|' then return false end
    if (ch~='RAID' and ch~='PARTY') or ch~=A.Gossip.GroupChannel() then return true end
    local id,root,h=m:match('^..|([%d%-]+)|([a-f0-9%-]+)|([%da-f]+)$')
    if not id or not tokenOK(id) or not hashOK(root) or #h~=12 then return true end
    local t=clock()
    if op=='Q5|' then
        if not roster()[peer] then return true end
        local old=K.responses[peer]
        if old and old.id==id and (old.due or t-old.last<4) then return true end
        K.responses[peer]={id=id,root=root,heads=h,channel=ch,due=t+1+math.random()*2,expires=t+18}
    else
        local c=K.run
        if not c or c.summary or c.id~=id or c.channel~=ch or not c.members or not c.members[peer] or t-c.started>18 then return true end
        c.answers[peer]=root
        if h~=c.heads then offerHeads(t) end
    end
    return true
end
local function summarize(c)
    local root=fingerprint()
    local valid=c.root~='-' and c.root==root
    local same,different,unverified,silent=0,{},{},{}
    for k,label in pairs(c.members) do
        local r=c.answers[k]
        if not r then
            if c.legacy[k] then unverified[#unverified+1]=label..' (older addon)'
            else silent[#silent+1]=label end
        elseif not valid or r=='-' then unverified[#unverified+1]=label
        elseif r==root then same=same+1
        else different[#different+1]=label end
    end
    table.sort(different);table.sort(unverified);table.sort(silent)
    local parts={same..' verified matches'}
    if not valid then parts[#parts+1]='your fingerprint is pending or changed; run /rr checkpoint again' end
    if #different>0 then parts[#parts+1]='different history: '..table.concat(different,', ') end
    if #unverified>0 then parts[#parts+1]='not verified: '..table.concat(unverified,', ') end
    if #silent>0 then parts[#parts+1]='no reply: '..table.concat(silent,', ') end
    return table.concat(parts,'; ')..'.'
end
function K.Tick(t)
    local c=K.run;local ch=A.Gossip.GroupChannel()
    if c and not c.summary then
        if ch~=c.channel then c.summary='Group changed; run /rr checkpoint again.'
        elseif not c.started then
            local sending=false
            for _,j in pairs(A.Sync.jobs) do if j.entryID and not j.target and not j.background then sending=true;break end end
            if not sending or t-c.at>=20 then
                c.started=t;c.root=fingerprint();c.heads=heads();c.members=roster();c.answers={};c.legacy={}
                for k in pairs(c.members) do local p=A.Versions.Peer(k)
                    if p and not A.Versions.VerifiedCheckpoint(k) then c.legacy[k]=true end
                end
                if not ask(c) then c.summary='Could not send the checkpoint; try again.' end
            end
        elseif t-c.started>=14 then c.summary=summarize(c)
        elseif not c.retry and t-c.started>=6 then
            c.retry=true
            for k in pairs(c.members) do if not c.legacy[k] and (not c.answers[k] or c.answers[k]=='-') then ask(c);break end end
        end
        if c.summary then A.Print('Raid checkpoint: '..c.summary) end
    end
    for peer,r in pairs(K.responses) do
        if ch~=r.channel or t>=r.expires then K.responses[peer]=nil
        elseif r.due and t>=r.due then
            local root=fingerprint();local h=heads()
            if send('A5|'..r.id..'|'..root..'|'..h) then
                K.received={peer=peer,status=(root=='-' or r.root=='-') and 'not verified' or root==r.root and 'verified match' or 'different history'}
                r.due=nil;r.last=t
                if h~=r.heads then offerHeads(t) end
            else r.due=t+1 end
        end
    end
end
function K.Status()
    if K.run then return '\nRaid checkpoint: '..(K.run.summary or 'in progress') end
    local r=K.received;return r and ('\nLast checkpoint from '..r.peer..': '..r.status) or ''
end
