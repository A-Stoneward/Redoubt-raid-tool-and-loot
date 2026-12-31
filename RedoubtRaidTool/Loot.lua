local _,A=...
local L={};A.Loot=L
local C=A.Compat
local function call(fn,...) if not fn then return end;local ok,a,b,c,d=pcall(fn,...);if ok then return a,b,c,d end end
local function public(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function now() return C.Now() end
local function same(a,b)
    if not a or not b then return false end
    if C.NameKey(a)==C.NameKey(b) then return true end
    if C.IsForever() then
        local rows=L.Roster();local first=C.MatchMember(a,rows);local second=C.MatchMember(b,rows)
        return first~=nil and first==second
    end
    return false
end
local function payload(link) return C.Text(link) and link:match('(item:[^|]+)') end
local function container(name) return C_Container and C_Container[name] or _G[name] end
local function notify(session)
    if session and A.Sync and A.Sync.TouchLoot then A.Sync.TouchLoot(A.Data(),session.id) end
    if A.DropWire then A.DropWire.Invalidate() end
    if A.Sync and A.db then (A.Sync.Commit or A.Sync.Dirty)(A.Data()) end
    if A.UI and A.UI.RefreshDrop then A.UI.RefreshDrop() end
    if session and A.UI and A.UI.view=='Loot' and A.UI.frame and A.UI.frame:IsShown() then A.UI.RefreshLoot() end
end
function L.Sessions(d) return d.lootSessions or {} end
function L.List(d)
    local rows={};for _,s in pairs(L.Sessions(d)) do rows[#rows+1]=s end
    table.sort(rows,function(a,b)return a.id>b.id end);return rows
end
function L.BagItem(bag,slot)
    local raw=call(container('GetContainerItemInfo'),bag,slot);local count,locked,link
    if type(raw)=='table' then count,locked,link=public(raw.stackCount),public(raw.isLocked),C.Text(raw.hyperlink)
    else local _,n,l=call(container('GetContainerItemInfo'),bag,slot);count,locked=public(n),public(l) end
    link=link or C.Text(call(container('GetContainerItemLink'),bag,slot))
    if not link then return nil,raw~=nil end
    local loc=ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(bag,slot)
    local guid=loc and C.Text(call(C_Item and C_Item.GetItemGUID,loc))
    return {bag=bag,slot=slot,count=count,locked=locked,link=link,item=C.Item(link),guid=guid}
end
function L.Bags()
    local rows={};local complete=true
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local n=public(call(container('GetContainerNumSlots'),bag))
        if type(n)=='number' then for slot=1,n do local item,unreadable=L.BagItem(bag,slot);if unreadable then complete=false end;if item then rows[#rows+1]=item;if not item.guid then complete=false end end end else complete=false end
    end
    return rows,complete
end
function L.FindGUID(guid)
    if not guid then return end
    local bags,complete=L.Bags()
    for _,item in ipairs(bags) do if item.guid==guid then return item,complete end end
    return nil,complete
end
function L.ResolveBag(link,bag,slot)
    if bag~=nil and slot then
        local item=L.BagItem(bag,slot);assert(item and item.item==C.Item(link),'Item changed in the selected bag slot.');return item
    end
    local found
    for _,item in ipairs(L.Bags()) do if item.item==C.Item(link) then assert(not found,'Multiple copies: Ctrl+Shift+Left Click the exact bag item.');found=item end end
    assert(found,'Loot the item into your bags before starting distribution.');return found
end
local function guildRosterData()

    return C.GuildMembers()
end
function L.Roster() return IsInRaid and IsInRaid() and A.RaidRoster() or A.Roster() end
function L.Announce(message)

    assert((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()),'Join a party or raid first.')
    local channel=IsInRaid and IsInRaid() and ((public(call(UnitIsGroupLeader,'player')) or public(call(UnitIsGroupAssistant,'player'))) and 'RAID_WARNING' or 'RAID') or 'PARTY'
    local send=(C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    assert(send,'Raid chat API unavailable.')
    local ok,result=pcall(send,message,channel);assert(ok and public(result)~=false,'Raid announcement failed.');return true
end
-- Rebuild once after load, profile switch, session creation or journal projection.
-- Keep even an expired local bid from a just-ended raid so its owner can close it.
local index,empty=nil,{}
local function working(d)
    if not index or index.db~=d or index.src~=d.lootSessions or index.nextID~=d.nextLootID or index.raid~=d.activeRaid then
        index={db=d,src=d.lootSessions,nextID=d.nextLootID,raid=d.activeRaid,current={},open={}}
        for id,s in pairs(d.lootSessions or empty) do
            if d.activeRaid and s.raid==d.activeRaid then index.current[id]=s end
            if s.status=='bidding' then index.open[id]=s end
        end
    end
    return index
end
function L.CurrentSessions(d) return d.activeRaid and working(d).current or empty end
function L.Active(d)
    for id,s in pairs(working(d).open) do
        if s.status~='bidding' then index.open[id]=nil
        elseif s.raid==d.activeRaid and same(s.owner,C.Actor()) then return s end
    end
end
-- An own auction which has not been awarded or closed yet.
function L.Pending(d)
    for _,s in pairs(L.CurrentSessions(d)) do
        if (s.status=='bidding' or s.status=='review' or s.status=='pending') and same(s.owner,C.Actor()) then return s end
    end
end
function L.Require(s)
    local d=A.Data();A.Access.Require(d)
    assert(L.Sessions(d)[s.id]==s,'Loot profile changed.')
    assert(same(s.owner,C.Actor()),'This loot session belongs to another officer.')
    return d
end
-- Some Forever groups distribute from the officer's bags without master-loot mode.
-- When the client identifies a designated ML, only that character can host/confirm.
function L.LootMethod()
    local method,party,raid=call(C_PartyInfo and C_PartyInfo.GetLootMethod)
    if public(method)==nil then method,party,raid=call(GetLootMethod) end
    return public(method),public(party),public(raid)
end
local function master(method)
    return method=='master' or method==((Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter) or 2)
end
local methods={[0]='Free for All',[1]='Round Robin',[3]='Group Loot',[4]='Need Before Greed',[5]='Personal Loot',
    freeforall='Free for All',roundrobin='Round Robin',group='Group Loot',needbeforegreed='Need Before Greed',
    personalloot='Personal Loot',personal='Personal Loot'}
function L.OtherLootMethod()
    local method=L.LootMethod()
    if not master(method) then return methods[method] end
end
function L.MasterUnit()
    local method,party,raid=L.LootMethod()
    if method==nil and public(call(IsInRaid)) and GetRaidRosterInfo then
        for i=1,math.min(40,public(call(GetNumGroupMembers)) or 0) do
            local ok,_,_,_,_,_,_,_,_,_,_,ml=pcall(GetRaidRosterInfo,i)
            if ok and public(ml) then return 'raid'..i end
        end
    end
    if not master(method) then return end
    if type(raid)=='number' and raid>0 then return 'raid'..raid end
    if party==0 then return 'player' end
    if type(party)=='number' and party>0 then return 'party'..party end
    return false
end
function L.IsML()
    local unit=L.MasterUnit()
    return unit==nil or (unit and (unit=='player' or public(call(UnitIsUnit,unit,'player')) or same(C.Identity(unit),C.Actor())))
end
-- A proposal is not an award. Keep the publicly displayed winner empty until GP is committed.
function L.Selection(s)
    if not s or s.eventID then return end
    if s.choice then return s.choice.character,s.choice.main,s.choice.quote end
    if s.status=='pending' or s.status=='delivered' then return s.winner,s.main,s.quote end -- pre-0.5.13
end
function L.CanConfirm(s)
    return s and (s.status=='pending' or s.status=='delivered') and L.Selection(s)
        and s.raid==A.Data().activeRaid and same(s.owner,C.Actor()) and L.IsML() and L.Sessions(A.Data())[s.id]==s and A.Access.CanEdit(A.Data())
end
local function warn(s,phase)
    local text=L.WarningText(phase,s.link,A.Rules.PriceText(s.prices,s.osFactor),s.winner,s.gp,s.endsAt-s.startedAt)
    local relay=IsInRaid and IsInRaid() and not (public(call(UnitIsGroupLeader,'player')) or public(call(UnitIsGroupAssistant,'player')))
    if relay and A.Group and A.Group.registered then A.Group.RequestLootWarning(s,phase,text) else L.Announce(text) end
end
function L.WarningText(phase,link,price,winner,gp,duration,legacyOwner)
    if phase=='open' then
        local hint=price:find(' GP OS',1,true) and 'Bid: ms, sit, minor, os, pvp.' or 'Type ms to bid.'
        -- Only when relaying an auction hosted by a pre-Minor client.
        if legacyOwner then hint=price:find(' GP OS',1,true) and 'Bid: + (MS), sit, os, pvp.' or 'Type + to bid.' end
        local tail=' / '..price..' — '..(duration or A.Rules.DefaultBidSeconds)..' seconds. '..hint
        local msg='Loot: '..link..tail
        if #msg>255 then msg='Loot: '..(link:match('%[(.-)%]') or 'Item')..tail end
        if #msg>255 then msg='Loot: '..(C.Item(link) or 'Item')..tail end
        if #msg>255 then msg='Loot: Item'..tail end
        return msg
    end
    if phase=='close' then return 'Bidding closed: '..link end
    assert(phase=='win' and winner and gp,'Confirmed award required.')
    return 'Winner: '..C.CharacterLabel(winner)..' — '..link..' / '..gp..' GP'
end
local function awaitingTrade(s)
    return s.status=='awarded' and s.eventID and not s.deliveredAt
end
function L.Invalidate()
    index=nil
    if A.Group then A.Group.tabIndex=nil end
end
function L.ProfileChanged()
    L.tradeRequest,L.trade,L.delivery,L.retryAt,L.closed=nil,nil,nil,nil,nil
    L.receipts=nil
    L.Invalidate()
end
-- The bag shortcut identifies one physical copy. Never infer a replacement
-- from the item link, drop row, slot number, or a previous auction's name.
local function replace(d,old)
    assert(not L.trade and not L.delivery,'Finish the trade first.')
    if not old.transient then
        assert(not (A.Group and A.Group.WaitResult()),'Wait for the previous result to be sent.')
        A.Sync.Flush()
        local saved=A.Sync.canonical and (A.Sync.canonical.lootSessions or {})[old.id]
        assert(saved and saved.guid==old.guid and not A.Sync.dirty,'Wait for the last award to finish syncing.')
        old.replaced=true
        if old.status=='awarded' then
            local ok,err=pcall(A.Model.MainPoints,d,old.main,'gp',-old.gp,'Loot reassigned',C.Actor(),now(),nil,old)
            if not ok then old.replaced=nil;error(err) end
        elseif old.status~='undone' then old.status='cancelled';old.choice=nil;old.resolvedAt=nil end
        A.Sync.TouchLoot(d,old.id);A.Sync.Commit(d)
        assert(not (d.lootSessions or {})[old.id],'Replacement pending guild sync.')
    else d.lootSessions[old.id]=nil end
    if L.tradeRequest and L.tradeRequest.id==old.id then L.tradeRequest=nil end
    local db=A.Group.LocalStore()
    if db.lootCountdown and db.lootCountdown.profile==db.profile and db.lootCountdown.id==old.id then db.lootCountdown=nil end
    if A.Group and A.Group.repeatOpen and A.Group.repeatOpen.session.id==old.id then A.Group.repeatOpen=nil end
    L.preview=nil;L.Invalidate()
end
function L.Start(link,bag,slot,drop,fromBag)
    local d=A.Data();A.Access.Require(d);assert(L.IsML(),'Only the Master Looter can start bidding.');assert(d.activeRaid,'Start a raid first.')
    local item=L.ResolveBag(link,bag,slot)
    assert(item.guid,'Item GUID is unavailable; automatic distribution cannot identify this item safely.')
    assert(item.count==1 and not item.locked,'Split stacked items first and wait until the item is unlocked.')
    local previous
    for _,v in pairs(L.Sessions(d)) do
        if v.guid==item.guid and (not previous or v.id>previous.id) then previous=v end
    end
    if previous then
        assert(fromBag and bag~=nil and slot and not drop,'Use Shift + Ctrl + left click on this item in your bags.')
        assert(previous.raid==d.activeRaid and previous.item==item.item and not previous.directDrop
            and same(previous.owner,C.Actor()),'This item belongs to a different raid or Master Looter.')
    end
    local active=L.Active(d);local offer=A.Group and A.Group.ActiveOffer()
    assert(not active or active==previous,'Finish the current loot session first.')
    assert(not offer or previous and offer.sid==previous.id,'A loot competition is already open in this group.')
    local info,err=C.GPItem(item.link);assert(info,err)
    if drop then A.Drops.CheckSelection(d,drop,item.guid) end
    L.SyncRoster(d)
    local id=A.Journal.ID(d,d.nextLootID or 1)
    local started=now()
    local s={id=id,transient=true,owner=C.Actor(),raid=d.activeRaid,item=item.item,link=item.link,guid=item.guid,startedAt=started,endsAt=started+A.Rules.BidSeconds(d),status='bidding',bids={}}
    s.prices=A.Rules.OfferPrices(d,info)
    local rules=A.Rules.Get(d)
    s.osFactor=A.Rules.OSFactor(rules)
    s.sitFactor=A.Rules.BidFactor(rules,'sit')
    s.minorFactor=A.Rules.BidFactor(rules,'minor')
    s.pvpFactor=A.Rules.BidFactor(rules,'pvp')
    assert((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()),'Join a party or raid first.')
    if previous then
        s.dropKey,s.dropUnit=previous.dropKey,previous.dropUnit
        replace(d,previous)
    end
    d.lootSessions=d.lootSessions or {};d.nextLootID=id+1;d.lootSessions[id]=s
    if A.Group and A.Group.TrackCopy then A.Group.TrackCopy(A.Group.CurrentScope(),s.guid,id) end
    if A.Sync then A.Sync.TouchLoot(d,id) end
    if A.Drops and not s.dropKey then A.Drops.BindSession(d,s,drop) end
    local function opened()
        if A.Group then A.Group.Publish(s) end
        local sent,err=pcall(warn,s,'open')
        if not sent then s.status='cancelled';if A.Group then A.Group.Publish(s,true) end;notify(s);error(err) end
    end
    if not (A.Group and A.Group.FastOpen and A.Group.FastOpen(d,s,opened)) then opened() end
    if A.UI then A.UI.browseLoot=nil end;notify(s);return s
end
function L.StartDrop(row)
    local d=A.Data();A.Access.Require(d)
    A.Drops.CheckSelection(d,row)
    local chosen
    local guid=row.record.itemGUIDs and row.record.itemGUIDs[row.unit]
    if guid then chosen=L.FindGUID(guid) end
    if not chosen then
        for _,item in ipairs(L.Bags()) do
            if item.item==row.item and item.count==1 and not item.locked and item.guid then
                local ok=pcall(A.Drops.CheckSelection,d,row,item.guid)
                for _,s in pairs(L.Sessions(d))do if s.guid==item.guid and s.status~='cancelled' and s.status~='undone' then ok=false end end
                if ok then chosen=item;break end
            end
        end
    end
    assert(chosen,'Loot this item into your bags first; another copy may already be reserved.')
    return L.Start(chosen.link,chosen.bag,chosen.slot,row)
end
-- Record a final destination for this exact corpse copy. No auction, bag
-- requirement, warning, countdown, winner, trade or GP transaction.
function L.DisposeDrop(row,outcome)
    local d=A.Data()
    assert(A.Model.LootDestinations[outcome],'Unknown loot destination.')
    A.Access.Require(d)
    local id=A.Group.BoundRaid(d)
    assert(row and id and row.raidID==id and A.Group.Channel() and
        C.FullNameKey(A.Drops.Master())==C.FullNameKey(C.Actor()) and L.IsML(),'Only the Master Looter of this active raid can resolve a drop.')
    A.Drops.CheckSelection(d,row)
    -- Re-read ephemeral as well as committed state: e.g. after changing ML.
    local available,free=false,0
    for _,r in ipairs(A.Drops.List(d)) do
        if r.item==row.item and not r.competition and r.awardedTo=='' then free=free+1 end
        if r.record==row.record and r.unit==row.unit and r.raidID==id then
            available=not r.readOnly and not r.competition and r.awardedTo==''
        end
    end
    assert(available,'This drop is no longer available.')
    local key=A.Drops.RowKey(row.record,row.order)
    local sid=A.Journal.ID(d,d.nextLootID or 1)
    local at=now();local guid=row.record.itemGUIDs and row.record.itemGUIDs[row.unit]
    if not guid and free==1 then
        local used={};for _,prior in pairs(L.Sessions(d)) do
            if prior.status~='cancelled' and prior.status~='undone' then used[prior.guid]=true end
        end
        local candidate;local bags,complete=L.Bags()
        if complete then for _,bag in ipairs(bags) do
            if bag.item==row.item and bag.count==1 and not bag.locked and not used[bag.guid]
                and pcall(A.Drops.CheckSelection,d,row,bag.guid) then
                if candidate then candidate=nil;break end
                candidate=bag.guid
            end
        end end
        guid=candidate
    end
    local _,link=C.ItemDetails(row.item)
    -- 0.9.7 readers require a finite deadline interval even for terminal
    -- records. Only resolvedAt denotes the decision; no bidding state is created.
    local s={id=sid,raid=id,owner=C.Actor(),item=row.item,link=link,guid=guid or ('drop:'..('%.0f'):format(sid)),
        dropKey=key,dropUnit=row.unit,bids={},status=outcome,directDrop=true,
        startedAt=at-A.Rules.MinBidSeconds,endsAt=at,resolvedAt=at}
    d.lootSessions=d.lootSessions or {};d.lootSessions[sid]=s;d.nextLootID=sid+1
    notify(s)
    return s
end
local function storedCharacter(d,member,index)
    local chars=index and index.chars[C.RosterNameKey(member.name)] or {}
    if not index then for name in pairs(d.characters)do chars[#chars+1]={name=name} end end
    local row,err=C.MatchMember(member.name,chars)
    return row and row.name,err
end
function L.SyncRoster(d,readOnly)
    local guild,complete=guildRosterData()
    A.Model.SyncRaid(d,L.Roster(),guild,C.Actor(),now(),complete,readOnly)
end
local function matchOffline(name,rows,guid)
    local row,why=C.MatchMember(name,rows,guid)
    if row or not guid then return row,why end
    local exact=C.MatchMember(name,rows)
    if exact and not exact.guid and exact.online==false and C.FullNameKey(exact.name)==C.FullNameKey(name) then return exact end
    return nil,why
end
function L.Candidate(d,name,raidRoster,guildRoster,guid,index)
    local roster,err=matchOffline(name,raidRoster or L.Roster(),guid)
    if not roster then return nil,err end
    if roster.otherGuild then return nil,'PUG: not a guild member' end
    local members=guildRoster or guildRosterData()
    if index then members=index.members[C.RosterNameKey(roster.name)] or {} end
    local member,reason=C.MatchMember(roster.name,members)
    if roster.guid and (not member or member.guid) then member,reason=C.MatchMember(roster.name,members,roster.guid) end
    if not member then return nil,reason or 'Guild roster unavailable' end
    local character,why=storedCharacter(d,member,index)
    if not character and why~='Ambiguous identity' then character,why=storedCharacter(d,roster,index) end
    if not character then return nil,why=='Ambiguous identity' and why or 'Main is missing; check the Officer Note or wait for Main sync' end
    local role=A.Model.GuildRole(member.rank);if role=='unknown' then return nil,'Unknown guild rank: '..tostring(member.rank) end
    local main=d.characters[character];local p=d.players[main]
    if d.retired and d.retired[main] then return nil,'Profile archived.' end
    local note=A.Model.MemberMain(d,member)
    if not p or not note or ((p.name or main):lower()~=note:lower() and main:lower()~=note:lower()) then return nil,'Main changed or is unavailable; check the Officer Note or wait for Main sync' end
    local ranks={['guild master']=7,officer=6,carry=5,['core raider']=4,raider=3,member=2,newbie=1}
    return {character=character,main=main,guid=roster.guid or member.guid,class=roster.class or member.class or d.classes[character],role=role,rank=role=='alt' and 0 or (ranks[member.rank:match('^%s*(.-)%s*$'):lower()] or 0),pr=A.Model.Priority(p.ep,p.gp)}
end
local function priced(s,c)
    return c and C.ValidClass(c.class) and (not s.prices or s.prices.ALL or s.prices[c.class])
end
-- 1.1.5 rejects unknown strings in bidKinds. Store Minor as a discounted
-- bid plus a separate flag so older readers can replay the same GP receipt.
function L.BidKind(s,name)
    if s.minorBids and s.minorBids[name] then return 'minor' end
    return s.bidKinds and s.bidKinds[name] or s.osBids and s.osBids[name]
end
function L.BidKinds(s)
    local kinds=s.bidKinds or s.osBids
    if not s.minorBids then return kinds end
    local decoded=A.Model.Copy(kinds or {})
    for name in pairs(s.minorBids) do decoded[name]='minor' end
    return decoded
end
local function markOS(s,name,on)
    if on=='minor' then
        s.minorBids=s.minorBids or {};s.minorBids[name]=true
        on=true
    elseif s.minorBids then
        s.minorBids[name]=nil
        if not next(s.minorBids) then s.minorBids=nil end
    end
    if on then
        s.bidKinds=s.bidKinds or A.Model.Copy(s.osBids or {})
        s.bidKinds[name]=on
    elseif s.bidKinds then s.bidKinds[name]=nil end
    if on then
        s.osBids=s.osBids or {};s.osBids[name]=true
    elseif s.osBids then
        s.osBids[name]=nil
        if not next(s.osBids) then s.osBids=nil end
    end
end
local function remember(s,name,guid,os)
    markOS(s,name,os)
    s.waitingBids=s.waitingBids or {}
    s.waitingBids[name]=C.Text(guid) or true
end
local function forget(s,name,main,guid)
    local k=C.FullNameKey(name)
    for x,g in pairs(s.waitingBids or {}) do
        if C.FullNameKey(x)==k or (guid and g==guid) then s.waitingBids[x]=nil;markOS(s,x,false) end
    end
    for x in pairs(s.bids) do
        if C.FullNameKey(x)==k or (main and A.Data().characters[x]==main) then s.bids[x]=nil;markOS(s,x,false) end
    end
end
function L.WaitingNames(s)
    local list={};for n in pairs(s.waitingBids or {}) do list[#list+1]=n end
    table.sort(list);return list
end
local ranks={sit=2,minor=3,[true]=4,pvp=5}
local function byPriority(os,x,y,xPr,yPr)
    local a,b=ranks[os and os[x]] or 1,ranks[os and os[y]] or 1
    if a~=b then return a<b end
    if xPr~=yPr then return xPr>yPr end
    if x:lower()==y:lower() then return x<y end
    return x:lower()<y:lower()
end
local function sortBids(rows,os)
    table.sort(rows,function(x,y)
        return byPriority(os,x[1],y[1],x[3] or -1,y[3] or -1)
    end)
    return rows
end
function L.DisplayBids(offer)
    -- Preserve the wire row indices, including for sessions opened by older hosts.
    local rows={};for i,r in ipairs(offer.r) do rows[i]=r end
    return sortBids(rows,offer.kinds or offer.os)
end
-- Promote only after the current group, guild note, rank, class and announced price agree.
-- An unresolved character is never a Main and never contributes a made-up priority.
function L.ResolveBids(s,registerWaiting)
    if not next(s.waitingBids or {}) then return end
    local changed=false;local roster,guild=L.Roster(),guildRosterData()
    for _,n in ipairs(L.WaitingNames(s)) do
        local g=s.waitingBids[n]
        if g then
            local guid=type(g)=='string' and g or nil
            local row=C.MatchMember(n,roster,guid) or (not guid and C.ChatMember(n,roster))
            if registerWaiting and row and not row.otherGuild then A.Model.RegisterRaider(A.Data(),row.name) end
            local c=row and L.Candidate(A.Data(),row.name,roster,guild,guid)
            if (row and row.otherGuild) or (c and C.ValidClass(c.class) and not priced(s,c)) then
                -- A confirmed, ineligible class will never resolve to a valid bid.
                s.waitingBids[n]=nil;markOS(s,n,false);changed=true
            elseif priced(s,c) then
                local os=L.BidKind(s,n)
                s.waitingBids[n]=nil;markOS(s,n,false)
                forget(s,c.character,c.main,guid)
                markOS(s,c.character,os)
                s.bids[c.character]=true;changed=true
                if s.finalBids then
                    for i=#s.finalBids,1,-1 do local r=s.finalBids[i];if r[2]==c.main or not s.bids[r[1]] then table.remove(s.finalBids,i) end end
                    s.finalBids[#s.finalBids+1]={c.character,c.main,c.pr,c.role,c.rank}
                end
            end
        end
    end
    if not next(s.waitingBids) then s.waitingBids=nil end
    if changed and s.finalBids then sortBids(s.finalBids,L.BidKinds(s)) end
    return changed
end
function L.Ranked(s)
    local d=A.Data();local rows={};local seen={}
    local raidRoster,guildRoster=L.Roster(),guildRosterData()
    for name in pairs(s.bids) do
        local c=L.Candidate(d,name,raidRoster,guildRoster)
        if priced(s,c) and not seen[c.main] then rows[#rows+1]=c;seen[c.main]=true end
    end
    local kinds=L.BidKinds(s)
    table.sort(rows,function(a,b)
        return byPriority(kinds,a.character,b.character,a.pr,b.pr)
    end);return rows
end
-- Freeze the displayed priority before GP is charged, even after bidders leave the group.
function L.BidRows(s,ranked)
    if s.finalBids then return s.finalBids end
    local rows={};for _,r in ipairs(ranked or L.Ranked(s)) do rows[#rows+1]={r.character,r.main,r.pr,r.role,r.rank} end
    return rows
end
-- Never serialize this lookup index. Local chat is a preview; Finish and
-- Confirm independently resolve eligibility against fresh server rosters.
local function addRow(map,row)
    local k=C.RosterNameKey(row.name);if not k then return end
    local bucket=map[k] or {};map[k]=bucket;bucket[#bucket+1]=row
end
local function reflect(o,s,rows)
    o.kinds=L.BidKinds(s);o.r=rows;o.os=A.Model.Copy(s.osBids);o.waiting=L.WaitingNames(s)
end
function L.BeginBids(o,owned)
    local d=A.Data();local v=L.preview
    if not v or v.id~=o.id or v.scope~=o.scope or v.db~=d then
        local guild=C.SharedGuildMembers()
        v={db=d,id=o.id,scope=o.scope,roster=L.Roster(),guild=guild,chars={},members={},candidates={},localBids={bids={}}}
        for _,r in ipairs(guild) do addRow(v.members,r) end
        for n in pairs(d.characters) do addRow(v.chars,{name=n}) end
        for _,row in ipairs(v.roster) do
            local c=L.Candidate(d,row.name,{row},guild,row.guid,v)
            if c then v.candidates[row.name]=c end
        end
        L.preview=v
    end
    local s=owned or v.localBids
    if s.bidSnapshot then reflect(o,s,s.bidSnapshot) end
    return v
end
function L.Bid(message,sender,guid)
    message=C.Text(message);sender=C.Text(sender);if not message or not sender or not A.db then return end
    message=message:match('^%s*(.-)%s*$'):lower()
    local os=message=='os' or (message=='sit' or message=='minor' or message=='pvp') and message
    if not os and message~='ms' and message~='-' and message~='−' then return end
    if #sender>200 or sender:find('[%c|]') then return end
    local d=A.Data();local owned=L.Active(d)
    local g=A.Group;local offered=g and g.ActiveOffer()
    if owned then
        if owned.waitingOpen or now()>=owned.endsAt or d.activeRaid~=owned.raid or not L.IsML() or not A.Access.CanEdit(d) then return end
        if offered and (offered.sid~=owned.id or not same(offered.owner,C.Actor())) then return end
        if not offered then offered={id=owned.id,scope=owned.raid} end
        if os and owned.osFactor==nil or type(os)=='string' and owned[os..'Factor']==nil then return end
    elseif not offered or same(offered.owner,C.Actor()) or (os and not g.SupportsOS(offered)) then return end
    local v=L.BeginBids(offered,owned)
    local s=owned or v.localBids
    guid=C.Text(guid)
    local row=C.MatchMember(sender,v.roster,guid) or (not guid and C.ChatMember(sender,v.roster))
    if not row then
        v.roster=L.Roster()
        row=C.MatchMember(sender,v.roster,guid) or (not guid and C.ChatMember(sender,v.roster))
    end
    if row and row.otherGuild then return end
    local who=row and row.name or sender
    local c=row and v.candidates[who]
    -- ML rechecks the one resolved account against current local data. The
    -- guild lookup is a small per-character bucket, not a new roster scan.
    if row and (owned or not c or (guid and c.guid and c.guid~=guid)) then
        c=L.Candidate(d,who,{row},v.guild,guid,v);v.candidates[who]=c
    end
    forget(s,sender,c and c.main,guid)
    if who~=sender then forget(s,who,c and c.main,guid) end
    local rows={}
    for _,r in ipairs(s.bidSnapshot or {}) do if s.bids[r[1]] then rows[#rows+1]=r end end
    if message=='ms' or os then
        if priced(s,c) then
            s.bids[c.character]=true;markOS(s,c.character,os)
            rows[#rows+1]={c.character,c.main,c.pr,c.role,c.rank}
        elseif c and C.ValidClass(c.class) then
            if owned then A.Print('No GP price for '..C.CharacterLabel(who).."'s class.") end
        else remember(s,who,guid,os) end
    end
    s.bidSnapshot=sortBids(rows,L.BidKinds(s))
    reflect(offered,s,s.bidSnapshot)
    if A.UI and A.UI.lootTabShown then A.UI.RefreshLootTab() end
end
-- Check actual eligibility, not just row position: a player may have left
-- the raid. An offline raider still in the roster remains eligible.
local function selectedPrice(s,c,price)
    if not (s.osBids and s.osBids[c.character]) then return price end
    assert(s.bids[c.character] and s.osFactor~=nil,'Offspec bid not confirmed.')
    local os=L.BidKinds(s)
    local rank=ranks[os[c.character]]
    for name in pairs(s.waitingBids or {}) do
        assert((ranks[os[name]] or 1)>=rank,'Waiting for a higher category bid to resolve.')
    end
    local roster,guild
    for name in pairs(s.bids) do
        if (ranks[os[name]] or 1)<rank then
            if not roster then roster,guild=L.Roster(),guildRosterData() end
            local other=L.Candidate(A.Data(),name,roster,guild)
            assert(not priced(s,other),'A higher-priority bid category is still eligible.')
        end
    end
    return A.Rules.BidQuote(price,A.Rules.BidFactor(s,os[c.character]))
end
function L.Assign(s,character)
    local d=L.Require(s);assert(d.activeRaid==s.raid,'This raid has ended.');assert(L.IsML(),'Only the Master Looter can select the winner.')
    assert(not s.eventID and (s.status=='pending' or s.status=='review'),'This award can no longer be reassigned.')
    L.SyncRoster(d)
    L.ResolveBids(s)
    local c,reason=L.Candidate(d,character);assert(c,reason or 'Recipient must be a registered guild raider.')
    assert(C.ValidClass(c.class),'Recipient class is unavailable; check the raid roster.')
    local quote
    if s.prices then quote=s.prices.ALL or s.prices[c.class];assert(quote,'No announced price for this class.')
    else local info,err=C.GPItem(s.link);assert(info,err);quote=A.Rules.Quote(d,info,c.class) end
    quote=selectedPrice(s,c,quote)
    s.winner,s.main,s.quote,s.gp=nil,nil,nil,nil
    s.choice={character=c.character,main=c.main,guid=c.guid,quote=quote};s.status='pending';s.error=nil
    notify(s)
end
function L.Finish(s)
    local d=L.Require(s);assert(s.status=='bidding','Bidding is closed.')
    if d.activeRaid~=s.raid then s.status='cancelled';s.error='Raid ended';notify(s);return end
    assert(not s.waitingOpen and now()>=s.endsAt,'Bidding is still open.')
    L.SyncRoster(d);L.ResolveBids(s)
    local ranked=L.Ranked(s);s.finalBids=L.BidRows(s,ranked)
    local names={};for _,r in ipairs(s.finalBids) do names[r[1]]=true end
    for _,r in ipairs(s.bidSnapshot or {}) do
        if s.bids[r[1]] and not names[r[1]] then s.finalBids[#s.finalBids+1]=r end
    end
    if #s.finalBids>#ranked then sortBids(s.finalBids,L.BidKinds(s)) end
    s.bidSnapshot=nil
    s.status='review'
    if ranked[1] and not next(s.waitingBids or {}) then
        local ok,err=pcall(L.Assign,s,ranked[1].character)
        if not ok then s.error=tostring(err);A.Print(err) end
    end
    if A.Group then A.Group.Publish(s,true) end
    local ok,err=pcall(warn,s,'close');if not ok then A.Print(err) end
    notify(s)
end
function L.CanDispose(s)
    local d=A.Data()
    return s and (s.status=='review' or s.status=='pending') and s.raid==d.activeRaid and L.Sessions(d)[s.id]==s
        and not s.eventID and not s.winner and not s.deliveredAt and now()>=s.endsAt
        and same(s.owner,C.Actor()) and L.IsML() and A.Access.CanEdit(d)
        and (not A.Group or A.Group.CurrentScope()~=nil)
end
function L.Dispose(s,outcome)
    L.Require(s)
    assert(A.Model.LootDestinations[outcome],'Unknown loot destination.')
    if s.status==outcome then return false end
    assert(L.CanDispose(s),'Only the Master Looter may record this outcome after bidding closes and before the award is confirmed.')
    -- Keep the terminal session compatible with existing journal and group readers.
    s.bids={};s.choice=nil;s.osBids=nil;s.bidKinds=nil;s.minorBids=nil;s.waitingBids=nil;s.finalBids=nil;s.bidSnapshot=nil
    s.transient=nil;s.status=outcome;s.resolvedAt=now();s.error=nil
    notify(s)
    if A.Group then A.Group.Publish(s,true) end
    return true
end
function L.Claim(id)
    local d=A.Data();A.Access.Require(d)
    local rid=A.Group.BoundRaid(d)
    local live
    if rid then
        for _,o in ipairs(A.Group.TabSessions()) do
            if (not id or o.sid==id) and (o.s=='bidding' or o.s=='pending' or o.s=='review') then
                assert(not live,'Multiple unfinished sessions; use /rr lootclaim ID.');live=o
            end
        end
    end
    id=id or live and live.sid
    local s=id and L.Sessions(d)[id]
    -- Only a new, designated ML materializes the group-only offer on takeover.
    local selected
    if not s and live and live.guid and live.duration and L.MasterUnit() and L.IsML() and not same(C.Actor(),live.owner) then
        local info,err=C.GPItem(live.i);assert(info,err)
        local prices=A.Rules.OfferPrices(d,info)
        local factor=A.Rules.OSFactor(A.Rules.Get(d))
        assert(A.Rules.PriceText(prices,factor)==live.price,'Announced price differs; check your GP settings.')
        s={id=id,transient=true,owner=live.owner,raid=rid,item=live.i,link=live.ref or live.i,guid=live.guid,prices=prices,osFactor=factor,
            startedAt=live.e-live.duration,endsAt=live.e,status=live.s=='bidding' and 'bidding' or 'review',bids={},
            dropKey=live.dk,dropUnit=live.du,sitFactor=live.sitFactor,minorFactor=live.minorFactor,pvpFactor=live.pvpFactor}
        if s.status=='review' then
            s.finalBids=A.Model.Copy(live.r)
            local kinds=live.kinds or live.os or {}
            for _,r in ipairs(live.r) do s.bids[r[1]]=true;markOS(s,r[1],kinds[r[1]]) end
            for _,n in ipairs(live.waiting or {}) do remember(s,n,nil,kinds[n]) end
            selected=live.selected
        end
        d.lootSessions=d.lootSessions or {};d.lootSessions[id]=s;d.nextLootID=math.max(d.nextLootID or 1,id+1);L.Invalidate()
    end
    assert(rid and s and s.raid==rid and not s.eventID and (s.status=='bidding' or s.status=='pending' or s.status=='review'),'No open session in your group with that ID.')
    assert(L.MasterUnit() and L.IsML() and not same(C.Actor(),s.owner),'Only the new designated master looter can take over.')
    if s.status=='bidding' then
        for _,offer in ipairs(A.Group.TabSessions()) do
            if offer.sid==s.id and same(offer.owner,s.owner) and offer.s=='bidding' then
                -- The previous ML publishes bids to the group before closing.
                -- Revalidate every candidate locally. Displayed PR never authorizes GP.
                if offer.r then
                    s.bids={};s.waitingBids=nil;s.osBids=nil;s.bidKinds=nil;s.minorBids=nil
                    for _,r in ipairs(offer.r) do
                        s.bids[r[1]]=true;markOS(s,r[1],s.osFactor and (offer.kinds or offer.os) and (offer.kinds or offer.os)[r[1]])
                    end
                end
                for _,name in ipairs(offer.waiting or {}) do remember(s,name,nil,s.osFactor and (offer.kinds or offer.os) and (offer.kinds or offer.os)[name]) end
                L.ResolveBids(s);s.bidSnapshot=L.BidRows(s);break
            end
        end
    end
    s.originalOwner=s.originalOwner or s.owner;s.previousOwner=s.owner;s.owner=C.Actor();s.handoff=(s.handoff or 0)+1
    if selected then L.Assign(s,selected) end
    A.Sync.TouchLoot(d,id);A.Sync.Commit(d);A.Group.Publish(s,true)
    A.Print(('Loot session %.0f transferred; bids and original item retained.'):format(id))
end
function L.Cancel(s)
    L.Require(s);assert(not L.trade,'Close the trade first.')
    assert(s.status=='pending' or s.status=='review' or s.status=='bidding','This session is already finalized.')
    assert(s.raid==A.Group.BoundRaid(A.Data()) and L.IsML(),'Only the current Master Looter of this raid may cancel.')
    if s.status=='bidding' then s.finalBids=L.BidRows(s) end
    L.Announce(s.link..': loot session cancelled.');s.status='cancelled';s.choice=nil;notify(s)
end
function L.Confirm(s)
    local d=L.Require(s)
    if s.eventID then return false end
    assert(L.CanConfirm(s),'Only the Master Looter responsible for this session may confirm its winner.')
    local winner,main,quote=L.Selection(s)
    L.SyncRoster(d);L.ResolveBids(s)
    local guid=s.choice and s.choice.guid
    local roster=L.Roster();local guild=guildRosterData()
    local current,why=L.Candidate(d,winner,roster,guild,guid)
    assert(current and current.main==main and priced(s,current),why or 'Recipient or price changed; review the award.')
    local price=s.prices and (s.prices.ALL or s.prices[current.class])
    assert(not price or A.Journal.Equal(selectedPrice(s,current,price),quote),'Recipient price changed; select the winner again.')
    local raider=matchOffline(winner,roster,guid)
    local member=C.MatchMember(winner,guild,(raider and raider.guid) or guid)
    if not member then
        -- Rows with temporarily missing guild GUIDs can still match the exact
        -- full character name. Never use a mismatching nonempty GUID.
        local named=C.MatchMember((raider and raider.name) or winner,guild)
        if named and not named.guid then member=named end
    end
    local note=A.Model.MemberMain(d,member)
    local account=d.players[main]
    assert(note and account and not (raider and raider.otherGuild) and d.characters[winner]==main and
        (main:lower()==note:lower() or (account.name or main):lower()==note:lower()),'Recipient Main or guild membership changed; review the award.')
    local own=(guid and guid==C.UnitGUID('player')) or same(winner,C.Actor())
    if own and not s.deliveredAt then
        local copy=L.FindGUID(s.guid)
        assert(copy and copy.item==s.item and copy.count==1 and not copy.locked,'Your winning item must be in your bags.')
    end
    local name=C.ItemDetails(s.link or s.item)
    local e=A.Model.RecordLoot(d,winner,s.item,'Loot award: '..name,C.Actor(),now(),quote,s,main,own)
    if A.Group then local ok,err=pcall(A.Group.SendResult,s);if not ok then A.Print(err) end end
    A.Chat.Award(d,e)
    if A.Sync and A.Sync.Flush then
        local ok,err=pcall(A.Sync.Flush)
        if not ok then A.Print('GP saved locally; guild sync pending: '..tostring(err)) end
    end
    local ok,err=pcall(warn,s,'win');if not ok then A.Print(err) end
    if not own and raider and raider.online~=false and awaitingTrade(s) then
        pcall(L.TryAwardTrade,s,raider and raider.guid)
    end
    notify(s);return true
end
function L.Undo(s,reason)
    local d=L.Require(s);assert(s.status=='awarded','Only committed GP can be undone.')
    assert(type(reason)=='string' and reason:match('%S'),'Enter a reason.')
    local e=A.Model.MainPoints(d,s.main,'gp',-s.gp,('Undo loot #%.0f: %s'):format(s.id,reason),C.Actor(),now(),nil,s)
    A.Chat.Award(d,e);notify(s)
end
function L.TradePartner() return C.Identity('NPC') end
-- Called in the Confirm click. Never change target or accept a trade on behalf
-- of either player. Use a fresh group unit and the exact physical item.
function L.TryAwardTrade(s,winnerGUID)
    local d=A.Data()
    if not awaitingTrade(s) or L.Sessions(d)[s.id]~=s then return end
    local item=L.FindGUID(s.guid)
    if not item or item.item~=s.item or item.locked or item.count~=1 or public(call(InCombatLockdown)) then return end
    local units={}
    for _,unit in ipairs(A.Monitor.Units()) do
        units[#units+1]={unit=unit,name=C.Identity(unit),guid=C.UnitGUID(unit)}
    end
    local target=C.MatchMember(s.winner,units,winnerGUID)
    if not target or (winnerGUID and target.guid~=winnerGUID) or not same(target.name,s.winner)
        or public(call(UnitIsUnit,target.unit,'player')) or public(call(UnitIsConnected,target.unit))==false then return end
    if L.trade then
        if L.trade.database~=d or not same(L.TradePartner(),s.winner) or not same(L.trade.partner,s.winner)
            or (target.guid and C.UnitGUID('NPC') and C.UnitGUID('NPC')~=target.guid) then return end
        L.trade.firstAward=s.id;L.trade.autofill=true;L.FillTrade();return true
    end
    if TradeFrame and TradeFrame:IsShown() then return end
    if not InitiateTrade or public(call(CheckInteractDistance,target.unit,2))==false then return end
    if L.tradeRequest and now()<=L.tradeRequest.untilTime then
        return L.tradeRequest.database==d and same(L.tradeRequest.winner,s.winner)
    end
    local request={database=d,id=s.id,winner=s.winner,guid=target.guid,untilTime=now()+15}
    L.tradeRequest=request
    local ok,result=pcall(InitiateTrade,target.unit)
    if not ok or public(result)==false then
        if L.tradeRequest==request then L.tradeRequest=nil end
        return
    end
    return true
end
function L.TradeShow()
    local request=L.tradeRequest;L.tradeRequest=nil
    -- Seal outstanding inventory comparisons before another exchange changes the bags.
    local uncertainOut,uncertainIn={},{}
    if L.delivery then
        L.CheckDelivery()
        for _,previous in ipairs(L.delivery or {}) do
            previous.sealed=true
            for k in pairs(previous.offers) do uncertainOut[k]=true end
            for k in pairs(previous.incoming) do uncertainIn[k]=true end
        end
    end
    L.trade=nil
    local name=L.TradePartner()
    local t={partner=name,database=A.Data(),slots={},accepted=false,uncertainOut=uncertainOut,uncertainIn=uncertainIn}
    L.trade=t
    local bags,complete=L.Bags()
    t.before={};t.copies={}
    for _,item in ipairs(bags) do
        local k=payload(item.link)
        if item.guid and k then
            t.before[item.guid]=true
            local copies=t.copies[k] or {};t.copies[k]=copies
            copies[#copies+1]=item.guid
        end
    end
    t.complete=complete
    if not A.Access.CanEdit(t.database) then return end
    if request and request.database==t.database and now()<=request.untilTime then
        local guid=C.UnitGUID('NPC')
        if (name and not same(request.winner,name)) or (request.guid and guid and request.guid~=guid) then return end
        t.firstAward=request.id
    end
    t.autofill=true
    L.FillTrade()
end
function L.FillTrade()
    local t=L.trade;if not t or t.database~=A.Data() or not same(t.partner,L.TradePartner()) then return end
    A.Access.Require(t.database)
    if public(call(InCombatLockdown)) or call(GetCursorInfo) then return end
    local pickup=container('PickupContainerItem');if not pickup or not ClickTradeButton then return end
    local used={};for _,v in pairs(t.slots) do used[v.id]=true end
    local empty
    for slot=1,6 do if not call(GetTradePlayerItemLink,slot) and not t.slots[slot] then empty=slot;break end end
    if not empty then t.autofill=false;return end
    for slot,v in pairs(t.slots) do if payload(call(GetTradePlayerItemLink,slot))~=payload(v.link) then return end end
    local awards=L.List(t.database)
    if t.firstAward then
        for i,s in ipairs(awards) do if s.id==t.firstAward then table.remove(awards,i);table.insert(awards,1,s);break end end
    end
    for _,s in ipairs(awards) do
        if awaitingTrade(s) and same(s.owner,C.Actor()) and same(s.winner,t.partner) and not used[s.id] then
            local item=L.FindGUID(s.guid)
            if item and item.item==s.item and item.count==1 and not item.locked then
                -- Reserve before calling APIs: trade item events can fire synchronously.
                t.slots[empty]={id=s.id,guid=s.guid,link=item.link};t.accepted=false
                t.placing=true
                local ok=pcall(function() pickup(item.bag,item.slot);if not call(GetCursorInfo) then error('Pickup was blocked') end;ClickTradeButton(empty) end)
                t.placing=false
                if not ok or call(GetCursorInfo) then
                    if ClearCursor then ClearCursor() end;t.slots[empty]=nil
                    t.blocked=true;t.autofill=false;return
                end
                return -- Wait for the slot event before filling another item.
            end
        end
    end
    t.autofill=false
end
local function offered(t)
    local offers,incoming={},{}
    local pending={}
    if A.Access.CanEdit(t.database) then
        for _,s in pairs(L.Sessions(t.database)) do
            if awaitingTrade(s) and same(s.owner,C.Actor()) and same(s.winner,t.partner) and s.guid then pending[s.guid]=s end
        end
    end
    for i=1,6 do
        local k=payload(call(GetTradePlayerItemLink,i))
        local _,_,count=call(GetTradePlayerItemInfo,i)
        if k and public(count)==1 then
            local v=t.slots[i]
            local candidates={}
            if v and payload(v.link)==k and pending[v.guid] then
                candidates[v.guid]=v.id
            else
                for guid,s in pairs(pending) do
                    if payload(s.link)==k and (t.before[guid] or not t.complete) then candidates[guid]=s.id end
                end
            end
            if next(candidates) then
                local group=offers[k] or {ids={},count=0};offers[k]=group
                group.count=group.count+1
                for guid,id in pairs(candidates) do group.ids[guid]=id end
            end
        end
        local target=payload(call(GetTradeTargetItemLink,i))
        if target then incoming[target]=(incoming[target] or 0)+1 end
    end
    return offers,incoming
end
function L.TradeChanged(slot)
    local t=L.trade;if not t or t.placing then return end
    if not slot then
        -- A change on the receiver's side cannot substitute an outgoing copy.
        t.incoming={};t.accepted=t.accepted and next(t.offers or {})~=nil
        return
    end
    t.accepted=false
    -- A manual replacement can have the same item link as the original.
    if slot and t.slots[slot] then
        local v=t.slots[slot]
        if v.observed or payload(call(GetTradePlayerItemLink,slot))~=payload(v.link) then
            t.slots[slot]=nil;t.autofill=false
        else v.observed=true end
    end
end
function L.TradeAccept(player,target)
    local t=L.trade;if not t then return end
    local partner=L.TradePartner()
    t.accepted=false
    if not partner or (t.partner and not same(t.partner,partner)) then return end
    t.partner=partner
    if public(player)==1 or public(target)==1 or public(player)==true or public(target)==true then
        t.offers,t.incoming=offered(t)
        t.accepted=next(t.offers)~=nil or next(t.incoming)~=nil
    end
end
function L.TradeClosed()
    local t=L.trade
    if t and not t.success then
        -- An untagged server result cannot identify two unresolved windows.
        if L.closed then L.closed.ambiguous=true end
        t.ambiguous=t.ambiguous or L.closed~=nil
        t.closedAt=now();L.closed=t
    end
    L.trade=nil
end
function L.TradeSuccess()
    if L.closed and L.trade then L.closed=nil;L.trade.ambiguous=true;return end
    local t=L.closed or L.trade
    L.closed=nil
    if not t then return end
    if t.ambiguous or t.success or not t.accepted or t.database~=A.Data() then t.success=true;return end
    t.success=true;t.successAt=now();t.stamp=call(GetServerTime) or now()
    L.delivery=L.delivery or {};table.insert(L.delivery,t)
    L.CheckDelivery()
end
local function serverTime() return call(GetServerTime) or now() end
local function receiptWhisper(kind,id,guid,partner,stamp)
    if A.Sync and not A.Sync.WhisperAvailable(partner,A.Sync.GuildPeer(partner)) then return end
    local send=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    if send then pcall(send,'RRTrade1',kind..'|'..('%.0f'):format(id)..'|'..guid..'|'..stamp,'WHISPER',partner) end
end
function L.ReceiptMessage(msg,sender)
    local kind,id,guid,stamp=msg:match('^([QA])|(%d+)|([%w%-]+)|(%d+)$')
    id,stamp=tonumber(id),tonumber(stamp);if not id or not stamp or math.abs(stamp-serverTime())>65 then return end
    if kind=='Q' then
        for _,r in ipairs(L.receipts or {}) do
            if r.guid==guid and C.FullNameKey(r.partner)==C.FullNameKey(sender) and math.abs(r.stamp-stamp)<=5 and now()-r.at<=60 then
                receiptWhisper('A',id,guid,sender,stamp);return
            end
        end
    else
        for _,t in ipairs(L.delivery or {}) do
            if t.stamp==stamp and C.FullNameKey(t.partner)==C.FullNameKey(sender) and t.asked and t.asked[guid]==id then
                t.proved=t.proved or {};t.proved[guid]=true;L.CheckDelivery();return
            end
        end
    end
end
local function recordIncoming(t,bags)
    if not t.complete or t.sealed then return end
    local gains={}
    for _,item in ipairs(bags) do
        local k=payload(item.link)
        if k and t.incoming[k] and item.guid and not t.before[item.guid] then
            local list=gains[k] or {};gains[k]=list;list[#list+1]=item.guid
        end
    end
    for k,list in pairs(gains) do
        if not t.uncertainIn[k] and #list==t.incoming[k] then
            L.receipts=L.receipts or {}
            for _,guid in ipairs(list) do
                table.insert(L.receipts,{partner=t.partner,guid=guid,at=t.successAt,stamp=t.stamp})
                if #L.receipts>48 then table.remove(L.receipts,1) end
            end
            t.incoming[k]=nil
        end
    end
end
local function reconcile(t,present,complete)
    local changed={}
    for k,group in pairs(t.offers) do
        local missing=0
        for _,guid in ipairs(t.copies[k] or {}) do if not present[guid] then missing=missing+1 end end
        local localProof=t.complete and complete and not t.sealed and not t.uncertainOut[k] and missing<=group.count
        local done=true
        for guid,id in pairs(group.ids) do
            local s=L.Sessions(t.database)[id]
            if s and s.guid==guid and awaitingTrade(s) and same(s.owner,C.Actor()) and same(s.winner,t.partner) then
                if not present[guid] and ((localProof and t.before[guid]) or (t.proved and t.proved[guid])) then
                    s.deliveredAt=t.successAt;s.error=nil;changed[#changed+1]=s
                    if A.Sync then A.Sync.TouchLoot(t.database,id) end
                elseif not (localProof and missing==group.count and present[guid]) then
                    done=false
                    if now()-t.successAt>=2 and (not t.nextQuery or now()>=t.nextQuery) then
                        t.asked=t.asked or {};t.asked[guid]=id;receiptWhisper('Q',id,guid,t.partner,t.stamp)
                    end
                end
            end
        end
        if done then t.offers[k]=nil end
    end
    if t.asked and (not t.nextQuery or now()>=t.nextQuery) then t.nextQuery=now()+10 end
    if #changed>0 then
        if A.Group then A.Group.PublishDelivered(changed) end
        if call(IsInRaid) then
            local names={}
            for _,s in ipairs(changed) do names[#names+1]=s.link or s.item end
            local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
            if send then pcall(send,'Loot delivered: '..table.concat(names,', ')..' to '..C.CharacterLabel(t.partner)..'.','RAID') end
        end
        notify()
    end
end
function L.CheckDelivery()
    local queue=L.delivery;if not queue then return end
    local bags,complete=L.Bags()
    local present={}
    for _,item in ipairs(bags) do if item.guid then present[item.guid]=true end end
    for i=#queue,1,-1 do
        local t=queue[i]
        if t.database==A.Data() then
            if complete then recordIncoming(t,bags) end
            reconcile(t,present,complete)
        end
        if t.database~=A.Data() or now()-t.successAt>=60 or not next(t.offers) and (not next(t.incoming) or t.sealed) then table.remove(queue,i) end
    end
    if #queue==0 then L.delivery=nil end
end
-- Only the session's local owner sends chat. The saved low-water mark avoids
-- repeating a second after /reload. A delayed frame skips elapsed numbers.
function L.Countdown(d,s)
    if not s or s.status~='bidding' or s.raid~=d.activeRaid or not same(s.owner,C.Actor()) then return end
    if s.waitingOpen then return end
    local left=math.ceil(s.endsAt-now())
    if left<1 or left>5 then return end
    local db=A.Group.LocalStore()
    local stamp=db.lootCountdown
    local who=C.FullNameKey(C.Actor())
    if stamp and stamp.profile==db.profile and stamp.owner==who and stamp.id==s.id and stamp.deadline==s.endsAt and left>=stamp.left then return end
    local ch=A.Group and A.Group.Channel()
    if not ch or not L.IsML() or not A.Group.CurrentScope() then return end
    local send=(C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then db.lootCountdown={profile=db.profile,id=s.id,deadline=s.endsAt,owner=who,left=left};pcall(send,tostring(left),ch) end
end
function L.Tick()
    if not A.db then return end
    local d=A.Data();local s=L.Active(d)
    L.Countdown(d,s)
    local request=L.tradeRequest
    if request and (request.database~=d or now()>request.untilTime) then
        L.tradeRequest=nil
    end
    if d.activeRaid and (not L.retryAt or now()>=L.retryAt) then
        L.retryAt=now()+2
        -- Bidder data can arrive after the timer. Refresh closed, unconfirmed
        -- offers as well; never replace the ML's manual choice.
        local refreshed=false
        for _,offer in pairs(L.CurrentSessions(d)) do
            if offer.raid==d.activeRaid and (offer.status=='bidding' or offer.status=='review' or offer.status=='pending')
                and next(offer.waitingBids or {}) and same(offer.owner,C.Actor()) and A.Access.CanEdit(d) then
                if not refreshed then L.SyncRoster(d,true);refreshed=true end
                if L.ResolveBids(offer,true) then
                    if offer.status=='bidding' then
                        offer.bidSnapshot=L.BidRows(offer)
                        local o=A.Group and A.Group.ActiveOffer()
                        if o and o.sid==offer.id then reflect(o,offer,offer.bidSnapshot) end
                        if A.UI and A.UI.lootTabShown then A.UI.RefreshLootTab() end
                    elseif not next(offer.waitingBids or {}) and offer.status=='review' then
                        local ranked=L.Ranked(offer);if ranked[1] then L.Assign(offer,ranked[1].character) end
                    end
                    if offer.status~='bidding' then
                        if A.Group then A.Group.Publish(offer,true) end;notify(offer)
                    end
                end
            end
        end
    end
    if s and (not s.waitingOpen and now()>=s.endsAt or d.activeRaid~=s.raid) then
        local ended=d.raids[s.raid] and d.raids[s.raid].finish
        if A.Access.CanEdit(d) and (ended or (s.raid==d.activeRaid and (not A.Group or A.Group.CurrentScope()) and L.IsML())) then
            local ok,err=pcall(L.Finish,s);if not ok then s.status='review';s.error=tostring(err);notify(s);A.Print(err) end end
    end
    if L.closed and now()-(L.closed.closedAt or 0)>10 then L.closed=nil end
    if L.delivery and now()~=(L.lastBagCheck or -1) then L.lastBagCheck=now();L.CheckDelivery() end
    if L.trade and L.trade.autofill then
        local ok,err=pcall(L.FillTrade);if not ok then L.trade.autofill=false;A.Print(err) end
    end
end
function L.TradeResult(...)
    for i=1,select('#',...) do
        local value=public(select(i,...))
        if type(value)=='number' and GetGameMessageInfo then
            local constant=C.Text(call(GetGameMessageInfo,value))
            if constant=='ERR_TRADE_COMPLETE' then return 'complete' end
            if constant=='ERR_TRADE_CANCELLED' then return 'cancelled' end
        elseif type(value)=='string' then
            if ERR_TRADE_COMPLETE and value==ERR_TRADE_COMPLETE then return 'complete' end
            if ERR_TRADE_CANCELLED and value==ERR_TRADE_CANCELLED then return 'cancelled' end
        end
    end
end
function L.Init()
    if L.frame then return end
    A.ItemPrice.Init()
    local register=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if register then pcall(register,'RRTrade1') end
    local f=CreateFrame('Frame');L.frame=f
    for _,event in ipairs({'CHAT_MSG_WHISPER','CHAT_MSG_ADDON','CHAT_MSG_RAID','CHAT_MSG_RAID_LEADER','CHAT_MSG_PARTY','CHAT_MSG_PARTY_LEADER','TRADE_SHOW','TRADE_PLAYER_ITEM_CHANGED','TRADE_TARGET_ITEM_CHANGED','TRADE_ACCEPT_UPDATE','TRADE_CLOSED','TRADE_REQUEST_CANCEL','UI_INFO_MESSAGE','BAG_UPDATE_DELAYED'}) do pcall(f.RegisterEvent,f,event) end
    f:SetScript('OnEvent',function(_,event,...)
        if event=='CHAT_MSG_ADDON' then
            local prefix,msg,channel,sender=...
            if C.Text(prefix)=='RRTrade1' and C.Text(channel)=='WHISPER' and C.Text(msg) and C.Text(sender) then L.ReceiptMessage(msg,sender) end
            return
        end
        local args={...};local ok,err=pcall(function()
            if not A.db then return end
            if event=='CHAT_MSG_WHISPER' and L.IsML() or event=='CHAT_MSG_RAID' or event=='CHAT_MSG_RAID_LEADER' or event=='CHAT_MSG_PARTY' or event=='CHAT_MSG_PARTY_LEADER' then L.Bid(args[1],args[2],args[12])
            elseif event=='TRADE_SHOW' then L.TradeShow()
            elseif event=='TRADE_PLAYER_ITEM_CHANGED' then L.TradeChanged(args[1])
            elseif event=='TRADE_TARGET_ITEM_CHANGED' then L.TradeChanged()
            elseif event=='TRADE_ACCEPT_UPDATE' then L.TradeAccept(args[1],args[2])
            elseif event=='TRADE_CLOSED' then L.TradeClosed()
            elseif event=='TRADE_REQUEST_CANCEL' then L.tradeRequest=nil;L.trade=nil;L.closed=nil
            elseif event=='UI_INFO_MESSAGE' then
                local result=L.TradeResult(unpack(args))
                if result=='complete' then L.TradeSuccess() elseif result=='cancelled' then L.tradeRequest=nil;L.trade=nil;L.closed=nil end
            elseif event=='BAG_UPDATE_DELAYED' then L.CheckDelivery();if A.UI and A.UI.dropShown then A.UI.RefreshDrop() end end
        end);if not ok then A.Print(err) end
    end)
    local elapsed=0;f:SetScript('OnUpdate',function(_,dt) elapsed=elapsed+dt;if elapsed>=.25 then elapsed=0;L.Tick() end end)
    if hooksecurefunc then
        local function bagClick(button,which)
            if which~='LeftButton' or not A.db or not IsControlKeyDown or not IsControlKeyDown() or not IsShiftKeyDown or not IsShiftKeyDown() or not A.Access.CanEdit(A.Data()) then return end
            local bag=button.GetBagID and button:GetBagID() or (button:GetParent() and button:GetParent():GetID())
            local slot=button:GetID();local item=bag and L.BagItem(bag,slot)
            if item then A.Safe(function() L.Start(item.link,bag,slot,nil,true);if DressUpFrame then DressUpFrame:Hide() end end) end
        end
        if ContainerFrameItemButtonMixin and ContainerFrameItemButtonMixin.OnModifiedClick then
            hooksecurefunc(ContainerFrameItemButtonMixin,'OnModifiedClick',bagClick)
        elseif ContainerFrameItemButton_OnModifiedClick then
            hooksecurefunc('ContainerFrameItemButton_OnModifiedClick',bagClick)
        elseif HandleModifiedItemClick and GetMouseButtonClicked then
            hooksecurefunc('HandleModifiedItemClick',function(link,location)
                if not A.db or not IsControlKeyDown or not IsControlKeyDown() or not IsShiftKeyDown or not IsShiftKeyDown() or GetMouseButtonClicked()~='LeftButton' or not A.Access.CanEdit(A.Data()) then return end
                local bag,slot
                if location and location.IsBagAndSlot and location:IsBagAndSlot() then bag,slot=location:GetBagAndSlot() end
                if bag~=nil and slot then A.Safe(function() L.Start(link,bag,slot,nil,true) end) end
            end)
        end
        if GameTooltip and GameTooltip.SetBagItem then hooksecurefunc(GameTooltip,'SetBagItem',function(tooltip,bag,slot)
            if not A.db then return end
            local item=L.BagItem(bag,slot);if not item or not item.guid then return end
            for _,s in ipairs(L.List(A.Data())) do if s.guid==item.guid and awaitingTrade(s) then A.ItemPrice.Pending(tooltip,s);break end end
        end) end
    end
end
