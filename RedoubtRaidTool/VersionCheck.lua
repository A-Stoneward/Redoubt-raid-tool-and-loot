local _,A=...
local V={historyMin='1.0.0'};A.Versions=V
local C=A.Compat
local function parts(v)
    if type(v)~='string' or #v>24 then return end
    local a,b,c=v:match('^(%d+)%.(%d+)%.(%d+)$');if not a then a,b=v:match('^(%d+)%.(%d+)$');c='0' end
    if a and #a<=5 and #b<=5 and #c<=5 then return tonumber(a),tonumber(b),tonumber(c) end
end
local function newer(x,y)
    local a,b,c=parts(x);local d,e,f=parts(y)
    return a>d or (a==d and (b>e or (b==e and c>f)))
end
function V.Reset(scope)
    if V.scope==scope and V.seen then return end
    V.scope=scope;V.seen={};V.peers={};V.sessions={};V.heard={};V.challenge=nil;V.refresh=nil;V.refreshAt=nil;V.best=A.version;V.announced=nil;V.capSent=nil;V.repaint=nil;V.replied={} end
-- The J10 + season message prefix identifies this wire protocol. Display state
-- is last seen; history eligibility requires a report from the current session.
function V.Peer(name)
    local k=C.RosterNameKey(name)
    return k and V.peers and V.peers[k]
end
function V.Allows(name)
    local p=V.Peer(name);return p and not newer(V.historyMin,p.version) and A.Sync.GuildPeer(name)~=nil or false
end
function V.MinorBids(name)
    local p=V.Peer(name);return p and newer(p.version,'1.1.5')
end
-- A named raid award is broadcast to the guild. Use the compact form only
-- with a complete roster and confirmed support from every online receiver.
function V.CompactRaidAwards()
    local rows=A.Sync.members
    if not A.guildComplete or not rows or #rows==0 then return false end
    local me=C.RosterNameKey(C.Actor())
    for _,row in ipairs(rows) do
        if row.online~=false and C.RosterNameKey(row.name)~=me then
            local peer=V.Peer(row.name)
            if not peer or not newer(peer.version,'1.1.5') then return false end
        end
    end
    return true
end
function V.CompactClose(name)
    local p=V.Peer(name);return p and not newer('1.0.7',p.version)
end
function V.ElementalStone(name)
    local p=V.Peer(name);return p and not newer('0.9.8',p.version)
end
function V.Sequential(name)
    local p=V.Peer(name);return p and not newer('0.7.15',p.version)
end
function V.HandshakeTrace(name)
    local p=V.Peer(name);return p and not newer('0.7.16',p.version)
end
function V.Blocks(name)
    local p=V.Peer(name);return p and not newer('0.8.0',p.version)
end
function V.VerifiedCheckpoint(name)
    local p=V.Peer(name);return p and not newer('0.9.5',p.version)
end
function V.Scoped(name)
    local p=V.Peer(name);return p and not newer('0.8.1',p.version)
end
-- Compact wire formats exist in the other branch's 0.8.4 and 0.8.5 and in ours
-- from 0.9.1 on. 0.8.3 and 0.9.0 were released twice with different protocols
-- (compact vs. background sync), so they only get the legacy formats.
local function compactVersion(v)
    return v=='0.8.4' or v=='0.8.5' or (parts(v) and not newer('0.9.1',v))
end
V.CompactVersion=compactVersion
function V.Compact(name)
    local p=V.Peer(name);return p and compactVersion(p.version) or false
end
-- Section transfers and bulk batches (b85): the other branch's 0.8.5, and ours from 0.9.3.
local function events85Version(v)
    return v=='0.8.5' or (parts(v) and not newer('0.9.3',v))
end
function V.Events85(name)
    local p=V.Peer(name);return p and events85Version(p.version) or false
end
V.Events84=V.Compact
-- Use the legacy broadcast in a mixed guild. A subsequently discovered older
-- client can still request these same v3 records using its regular history sync.
function V.Live84()
    return V.LiveRoute()
end
function V.All85()
    for k in pairs(V.peers or {}) do if not V.Events85(k) then return false end end
    return true
end
-- Compare total delivered wire bytes when both routes exist. A targeted
-- legacy-format message needs an explicit receiver capability; merely seeing
-- an older version does not imply it is safe to whisper it.
function V.LiveRoute(small,common)
    local targets,n={},1
    for k,p in pairs(V.peers or {}) do if V.Allows(k) then
        n=n+1
        if not V.Events84(k) then
            if not p.directLive then return false end
            targets[#targets+1]=p.address
        end
    end end
    if #targets==0 then return true,targets end
    if not small or not common then return true,targets end
    return n*small+#targets*common<n*common,targets
end
V.Deep=V.Allows
V.Fingerprint=V.Allows
function V.Discovery(peer,run)
    local k=C.RosterNameKey(peer);local session=run:match('^(%d+%-%d+)%-%d+$')
    if not k or not session then return end
    if V.sessions[k]~=session then V.peers[k]=nil end
    V.sessions[k]=session
end
-- The client's guild roster only changes after a server request, so a member
-- who logged in since the last reply is still listed offline. An addon message
-- that just arrived is better evidence of presence than that cache.
local heardGrace=120
local function clock()return GetTime and GetTime() or (A.Sync and A.Sync.clock) or 0 end
function V.Heard(name)
    local k=C.RosterNameKey(name);if k and V.heard then V.heard[k]=clock() end
end
function V.Roster(rows)
    if not V.peers then return end
    local t=clock()
    for _,r in ipairs(rows) do if r.online==false then
        local k=C.RosterNameKey(r.name)
        if k and V.peers[k] then V.peers[k].offline=true end
        if k and not (V.heard[k] and t-V.heard[k]<heardGrace) then V.peers[k]=nil;V.sessions[k]=nil;V.heard[k]=nil end
    end end
end
function V.Query(raw,token)
    V.challenge=token;raw('RV?|'..A.version..'|'..token)
end
local function remember(name,v,address)
    local k=C.RosterNameKey(name);if not k then return end
    V.seen[k]=v;if address then V.peers[k]={version=v,address=A.Sync.Address(address),label=name} end;if newer(v,V.best) then V.best=v end;V.repaint=true
end
function V.Tick(raw,ready)
    if ready and not V.announced then
        V.announced=true;remember(C.Actor(),A.version)
        raw('RV?|'..A.version..'|'..A.Sync.nonce)
    end
    if ready and not V.capSent and V.peers and next(V.peers) then
        V.capSent=true;raw('RVc|'..A.Sync.nonce..'|d')
    end
    if V.repaint then
        V.repaint=nil
        local u=A.UI;if u and u.pages and u.pages.Guild and u.pages.Guild:IsVisible() then u.RefreshGuild() end
    end
end
function V.Receive(message,ch,peer,row,raw)
    local cookie=message:match('^RVc|(%d+%-%d+)|d$')
    if cookie and (ch=='GUILD' or ch=='WHISPER') then
        local k=C.RosterNameKey(row.name);local known=V.Peer(row.name)
        if known and V.sessions[k]==cookie then known.directLive=true end
        return true
    end
    local op,v,nonce=message:match('^RV([?!])|([%d%.]+)|([%d%-]+)$')
    if not op or #nonce>40 or not nonce:match('^%d+%-%d+') or not parts(v) then return end
    if op=='?' and (ch=='GUILD' or ch=='WHISPER') then
        local k=C.RosterNameKey(row.name);if k then V.sessions[k]=nonce:match('^(%d+%-%d+)') end
        remember(row.name,v,peer)
        local slot=ch..':'..peer
        if V.replied[slot]~=nonce then V.replied[slot]=nonce;raw('RV!|'..A.version..'|'..nonce,peer) end
    elseif op=='!' and ch=='WHISPER' and (nonce==A.Sync.nonce or nonce==V.challenge or nonce==V.refresh) then
        remember(row.name,v,peer);return true,nonce
    end
    return true
end
function V.Status(row)
    if not V.seen then return 0 end
    local best=-1;local online,stale=false,false
    for _,char in ipairs(row.characters) do
        local v=V.seen[C.RosterNameKey(char.character)]
        if v then
            local result=newer(V.best,v) and -1 or 1
            if char.online~=false then online=true;if result<0 then stale=true end end
            best=math.max(best,result)
        end
    end
    if online then return stale and -1 or 1 end
    if best==1 then return 1 end
    for _,char in ipairs(row.characters) do if V.seen[C.RosterNameKey(char.character)] then return -1 end end
    return 0
end
