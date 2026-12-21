local _,A=...
local F={};A.AwardDisplay=F
local C=A.Compat
local function int(n,lo,hi)return type(n)=='number' and n>=lo and n<=hi and n%1==0 end
local function plain(s,max)return type(s)=='string' and #s>0 and #s<=max and not s:find('[%c|]')end
local function whole(n)return ('%.0f'):format(n)end
local states={A='Awarded',T='Delivered',R='Reversed',G='Guild Bank',X='Disenchant'}
local priority={A=1,T=2,R=3,G=1,X=1}
local function rowKey(r)return whole(r.raid)..':'..whole(r.session)end
local function valid(r)
    return states[r.kind] and int(r.at,1,1e12) and int(r.raid,1,9007199254740991) and int(r.session,1,9007199254740991)
        and int(r.event,0,9007199254740991) and type(r.item)=='string' and #r.item<=32 and r.item:match('^item:%d+$')
        and plain(r.guid,200) and (r.copy=='' and r.unit==0 or plain(r.copy,420) and int(r.unit,1,100000))
        and plain(r.character,200) and plain(r.main,200) and plain(r.name,200) and plain(r.by,200)
        and plain(r.owner,200) and int(r.quality,0,8) and int(r.gp,0,100000000)
        and ((r.kind=='G' or r.kind=='X') and r.event==0 and r.gp==0 or r.kind~='G' and r.kind~='X' and r.event>0)
end
local function make(s,kind,at,by,name)
    local dest=A.Model.LootDestinations[s.status]
    local r={kind=kind,at=at,raid=s.raid,session=s.id,event=s.eventID or 0,item=s.item,
        guid=s.guid,copy=s.dropKey or '',unit=s.dropUnit or 0,character=s.winner or dest,main=s.main or dest,
        gp=s.gp or 0,quality=s.quote and s.quote.quality or 0,by=by,owner=C.RosterNameKey(s.owner),
        name=name or C.ItemDetails(s.link or s.item)}
    if valid(r) then return r end
end
-- Publish local ML decisions only, never a guess based on a bid or a winner selection.
function F.Collect(op,meta,d,writer)
    local awards={};for _,e in ipairs(op.events or {}) do if e.kind=='loot' then awards[e.lootSession or 0]=e end end
    local out={}
    for id,s in pairs(op.loot or {}) do if not s.replaced and C.FullNameKey(s.owner)==writer then
        local prev=meta.loot[id];local e=awards[id];local by=e and e.actorMain or A.Model.AuthorMain(d,s.owner) or C.CharacterLabel(s.owner)
        local r
        if e and s.eventID==e.id and s.item==e.item and s.winner==e.character and s.gp==e.delta then
            r=make(s,s.deliveredAt and 'T' or 'A',e.time,by,e.reason:match('^Loot award: (.+)$'))
        elseif s.status=='undone' and s.undoEvent and (not prev or prev.undoEvent~=s.undoEvent) then
            r=make(s,'R',C.Now(),by)
        elseif s.eventID and s.deliveredAt and (not prev or not prev.deliveredAt) then
            r=make(s,'T',s.deliveredAt,by)
        elseif s.resolvedAt and A.Model.LootDestinations[s.status] and (not prev or prev.status~=s.status) then
            r=make(s,s.status=='banked' and 'G' or 'X',s.resolvedAt,by)
        end
        if r then out[#out+1]=r end
    end end
    return out
end
-- Short, printable GUILD datagram. The WoW sender and current officer rank
-- are checked on receive. This transport cannot create history or assign GP.
local function enc(v)
    v=type(v)=='number' and whole(v) or v
    return (v:gsub('.',function(c)
        local b=c:byte();if b<32 or b>126 or c=='%' or c=='~' or c=='|' then return ('%%%02X'):format(b) end
        return c
    end))
end
local function dec(s)
    if s:gsub('%%%x%x',''):find('%',1,true) then return end
    return (s:gsub('%%(%x%x)',function(h)return string.char(tonumber(h,16))end))
end
function F.Encode(r)
    local a={r.kind,r.at,r.raid,r.session,r.event,r.item:sub(6),r.guid,r.copy,r.unit,r.character,r.main,r.gp,r.quality,r.name,r.by}
    for i,v in ipairs(a) do a[i]=enc(v) end
    return table.concat(a,'~')
end
function F.Decode(body,sender)
    if type(body)~='string' or #body>6000 then return end
    local a={};for v in (body..'~'):gmatch('([^~]*)~') do
        if #a>=15 then return end
        local w=dec(v);if w==nil then return end;a[#a+1]=w
    end
    if #a~=15 then return end
    local r={kind=a[1],at=tonumber(a[2]),raid=tonumber(a[3]),session=tonumber(a[4]),event=tonumber(a[5]),item='item:'..a[6],
        guid=a[7],copy=a[8],unit=tonumber(a[9]),character=a[10],main=a[11],gp=tonumber(a[12]),quality=tonumber(a[13]),name=a[14],by=a[15],owner=C.RosterNameKey(sender)}
    if valid(r) then return r end
end
local function current(d,r)
    if d.guildSync and d.guildSync.replacedReceipts and d.guildSync.replacedReceipts[r.session] then return true end
    local s=d.lootSessions and d.lootSessions[r.session]
    if not s then return false end
    if s.raid~=r.raid or s.item~=r.item or s.guid~=r.guid or C.RosterNameKey(s.owner)~=r.owner then return true end -- incompatible
    if s.status=='undone' or s.status=='cancelled' or A.Model.LootDestinations[s.status] then return true end
    if s.eventID then
        if s.eventID~=r.event or s.winner~=r.character or s.main~=r.main then return true end
        return r.kind=='A' or (r.kind=='T' and s.deliveredAt~=nil)
    end
    return false
end
function F.Accept(sync,r)
    local at=C.Now()
    if r.at<A.Chat.since or r.at<at-90 or r.at>at+5 or current(sync.d,r) then return end
    local cache=sync.store.awardDisplay or {};local k=rowKey(r);local old=cache[k]
    if old and (old.owner~=r.owner or old.guid~=r.guid or old.event~=r.event or priority[old.kind]>=priority[r.kind]) then return end
    if not old then
        local n,first,oldest=0,nil,math.huge
        for key,v in pairs(cache) do n=n+1;if v.at<oldest then first,oldest=key,v.at end end
        if n>=256 then cache[first]=nil end
    end
    cache[k]=r;sync.store.awardDisplay=cache
    if r.kind=='A' or r.kind=='T' then
        A.Chat.LootNotice(sync.d,{id=r.event,actorMain=r.by,main=r.main,currency='gp',delta=r.gp,reason='Loot award: '..r.name})
    end
    local u=A.UI
    if u and u.view=='Loot' and u.frame and u.frame:IsShown() then u.RefreshLoot() end
    return true
end
function F.Prune(d,op)
    if A.DropDisplay then A.DropDisplay.Prune(d,op) end
    local store=d.guildSync
    if store and op then
        for id,s in pairs(op.loot or {}) do if s.replaced then
            store.replacedReceipts=store.replacedReceipts or {};store.replacedReceipts[id]=C.Now()+100
        end end
        for id,untilTime in pairs(store.replacedReceipts or {}) do if untilTime<C.Now() then store.replacedReceipts[id]=nil end end
    end
    local cache=store and store.awardDisplay;if not cache then return end
    -- A journal restore supersedes all display-only receipts.
    if op and op.restore then store.awardDisplay=nil;return end
    for k,r in pairs(cache) do
        if (not op or (op.loot and op.loot[r.session])) and current(d,r) then cache[k]=nil end
    end
    if not next(cache) then store.awardDisplay=nil end
end
function F.Merge(d,rows)
    local cache=d.guildSync and d.guildSync.awardDisplay;if not cache then return end
    local byRaid={}
    for _,r in pairs(cache) do if not current(d,r) then
        local ix=byRaid[r.raid] or {sessions={},copies={},bags={}};byRaid[r.raid]=ix
        ix.sessions[r.session]=r;ix.bags[r.guid]=r
        if r.copy~='' then ix.copies[r.copy..'/'..r.unit]=r end
    end end
    local used={}
    local function fill(row,r)
        local awardTime=row.id==r.event and row.time
        row.id=r.event~=0 and r.event or nil;row.raid=r.raid;row.lootSession=r.session;row.item=r.item
        row.time=awardTime or r.at
        row.character=r.character;row.main=r.main;row.delta=r.event~=0 and r.gp or nil;row.quality=r.quality>0 and r.quality or row.quality
        row.displayName=r.name;row.state=states[r.kind];row.pendingSync=true;used[r]=true
    end
    for _,row in ipairs(rows) do local ix=byRaid[row.raid];if ix then
        local r=row.lootSession and ix.sessions[row.lootSession] or ix.copies[row.key..'/'..row.unit] or (row.bagGUID and ix.bags[row.bagGUID])
        if r and row.item==r.item and (not row.id or row.id==r.event) and (not row.lootSession or row.lootSession==r.session) then fill(row,r) end
    end end
    for _,ix in pairs(byRaid) do for _,r in pairs(ix.sessions) do if not used[r] then
        local row={raidName=d.raids[r.raid] and d.raids[r.raid].name,key=r.copy~='' and r.copy or r.guid,unit=r.unit>0 and r.unit or 1}
        fill(row,r);rows[#rows+1]=row
    end end end
end
