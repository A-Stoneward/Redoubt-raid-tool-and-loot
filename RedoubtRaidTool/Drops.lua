local _,A=...
local D={};A.Drops=D
local C=A.Compat
function D.ProfileChanged()
    D.open,D.pendingQuality,D.encounter,D.nythusChest=nil,nil,nil,nil
    D.database,D.raidID,D.scope=nil,nil,nil
    D.checkpoint,D.live,D.feed=nil,nil,nil
    D.bossGUIDs,D.killTimes={},{}
end
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function call(fn,...) if not fn then return end;local ok,a,b,c,d,e=pcall(fn,...);if ok then return readable(a),readable(b),readable(c),readable(d),readable(e) end end
local function key(name)return C.FullNameKey(name)end
local function active(db)
    if not A.Group then return db.activeRaid,nil end
    local scope=A.Group.CurrentScope()
    if scope then
        local peer=A.Group.remoteRaid
        if peer and peer.scope==scope and peer.db==db then return peer.id,scope,peer end
        return db.activeRaid,scope
    end
    return nil,nil
end
local function current()
    if not A.db then return end
    local db=A.Data();local id,scope,peer=active(db)
    local raid=id and db.raids[id]
    if peer and (not raid or raid.start~=peer.start or key(raid.owner)~=key(peer.owner)) then raid=peer end
    if D.database~=db or D.raidID~=id or D.scope~=scope then
        D.database=db;D.raidID=id;D.scope=scope;D.bossGUIDs={};D.killTimes={};D.nythusChest=nil;D.encounter=nil;D.pendingQuality=nil
    end
    return db,id,raid
end
function D.Owner(db,id)
    local raid=db.raids[id];if not raid then return end
    if raid.owner then return raid.owner end
    for _,e in ipairs(db.ledger) do if e.id==id and e.kind=='raidStart' then return e.actor end end
end
local function isOwner(db,id)return key(D.Owner(db,id))==key(C.Actor())end
-- A missing/unresolved ML never delegates capture to the other raiders.
function D.Master()
    local unit=A.Loot.MasterUnit()
    if not unit then return end
    local name=C.Identity(unit)
    if not name and unit:match('^raid%d+$') then name=C.Text(call(GetRaidRosterInfo,tonumber(unit:sub(5)))) end
    return name
end
local function recording() local ml=D.Master();return ml and key(ml)==key(C.Actor()) end
local function notify()
    if A.UI and A.UI.RefreshDrop then A.UI.RefreshDrop() end
    if A.UI and A.UI.view=='Loot' and A.UI.frame and A.UI.frame:IsShown() then A.UI.RefreshLoot() end
end
local function quality(link)
    local _,_,q=C.ItemDetails(link);q=readable(q)
    if type(q)=='number' then return q end
    local color=link:match('|c[fF][fF](%x%x%x%x%x%x)')
    return color and ({['0070dd']=3,a335ee=4,ff8000=5})[color:lower()]
end
function D.Eligible(q)return q==4 or q==5 end
local function goodSource(guid)
    return type(guid)=='string' and #guid<120 and guid:match('^[%w%-]+$') and ({Creature=true,GameObject=true,Vehicle=true})[guid:match('^(%a+)%-')]
end
-- Identify the actual source of each slot, even without a selected target.
local ubrsNPC={
    [9816]='Pyroguard Emberseer',[10264]='Solakar Flamewreath',[10509]='Jed Runewatcher',
    [10899]='Goraluk Anvilcrack',[10429]='Warchief Rend Blackhand',[10339]='Gyth',
    [10430]='The Beast',[16042]='Lord Valthalak',[10363]='General Drakkisath',
}
local generic={['Unknown']=true,['Loot window']=true,['Raid loot']=true,['Raid loot window']=true}
local function corpseBoss(raid,guid)
    if not raid or type(guid)~='string' then return end
    local kind,npc=guid:match('^(%a+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-')
    if kind=='Creature' or kind=='Vehicle' then
        if raid.name=='UBRS' then return ubrsNPC[tonumber(npc)] end
        if raid.name=="Onyxia's Lair" and npc=='10184' then return 'Onyxia' end
    end
end
-- Forever can give different looters different corpse GUIDs for the same
-- named boss. A boss loot window reports a total, not a delta per witness.
local BOSS_WINDOW=90
local catalog={}
local function bossOf(raid,e)
    local boss=corpseBoss(raid,e.sourceGUID)
    if boss then return boss end
    if not raid or not e.source or generic[e.source] then return end
    if not catalog[raid.name] then
        local names={};for _,inst in ipairs(A.Instances or {}) do if inst.name==raid.name then
            for _,n in ipairs(inst.bosses) do names[n]=true end
        end end
        if raid.name=='UBRS' then for _,n in pairs(ubrsNPC) do names[n]=true end end
        if raid.name=='Barrow Deeps' then names['Deepscar Matriarch']=true end
        catalog[raid.name]=names
    end
    return catalog[raid.name][e.source] and e.source
end
function D.ReportBoss(raid,name) return raid and bossOf(raid,{source=name}) end
-- Identity comes from the actual source of this loot slot, not the last encounter.
local function creature(guid)
    return goodSource(guid) and (guid:match('^Creature%-') or guid:match('^Vehicle%-'))
end
local function npcName(v)
    v=C.Text(v)
    if v and v~=UNKNOWN and v~=UNKNOWNOBJECT and v~='Unknown' and #v<=192 and not v:find('[%c|]') then return v end
end
local function trashLabel(s)
    return type(s)=='string' and (s=='Trash' or (s:sub(1,8)=='Trash - ' and npcName(s:sub(9))))
end
function D.ValidSource(r,guid,s)
    return type(s)=='string' and goodSource(guid) and (D.ReportBoss(r,s) or creature(guid) and trashLabel(s))
end
local instanceAliases={['Mount Hyjal']='Hyjal Summit',['The Barrow Deeps']='Barrow Deeps',['Upper Blackrock Spire']='UBRS',['Blackrock Spire']='UBRS'}
local function inRun(r)
    local inside,kind=call(IsInInstance)
    if inside~=true or (kind~='party' and kind~='raid') then return false end
    local zone=C.Text(call(GetInstanceInfo))
    if not zone then return false end
    return zone==r.name or instanceAliases[zone]==r.name
end
local function sourceName(guid)
    local unit=C.Text(call(UnitTokenFromGUID,guid))
    for _,token in ipairs({unit or '', 'target','mouseover','softinteract'}) do
        if token~='' and C.UnitGUID(token)==guid then
            local name=npcName(call(UnitName,token));if name then return name end
        end
    end
    local tip=call(C_TooltipInfo and C_TooltipInfo.GetHyperlink,'unit:'..guid)
    local first=type(tip)=='table' and tip.lines and tip.lines[1]
    return first and npcName(readable(first.leftText))
end
-- The Hyjal reward comes from a game object, not the dead unit. Remember
-- its actual GUID for reopens. Never relabel trash or other bosses' corpses.
local nythus='Nythus the Dreambound'
local function chestBoss(db,r,guid,name)
    if r.name~='Hyjal Summit' or not guid:match('^GameObject%-') or not inRun(r) then return end
    if not D.nythusChest then
        for _,row in ipairs(r.drops or {}) do
            if row.source==nythus and row.sourceGUID and row.sourceGUID:match('^GameObject%-') then
                D.nythusChest=row.sourceGUID;break
            end
        end
    end
    if D.nythusChest then return D.nythusChest==guid and nythus or nil end
    local stamp=D.killTimes[nythus]
    if not stamp and r.bosses and r.bosses[nythus] then
        for i=#db.ledger,1,-1 do
            local e=db.ledger[i]
            if e.id==r.bosses[nythus] then stamp=e.time;break end
        end
    end
    if not (name and name:lower():find('nythus',1,true)) then
        if not stamp or C.Now()<stamp or C.Now()-stamp>180 then return end
        for boss,at in pairs(D.killTimes) do if boss~=nythus and at>stamp then return end end
        if name and not name:lower():find('chest') and not name:lower():find('cache') and not name:lower():find('treasure') then return end
    end
    D.nythusChest=guid;return nythus
end
local function sameKill(a,b)
    return math.abs(a.time-b.time)<=BOSS_WINDOW and (not a.killAt or not b.killAt or a.killAt==b.killAt)
end
local function alias(dest,guid)
    if not guid or guid==dest.sourceGUID then return end
    dest.sourceAliases=dest.sourceAliases or {};dest.sourceAliases[guid]=true
end
local function changeMark(raid)
    raid.dropRevision=(raid.dropRevision or 0)+1
    if A.Sync and A.db then A.Sync.Dirty(A.Data()) end
end
local normalized=setmetatable({},{__mode='k'})
function D.Normalize(db,id)
    local raid=db and db.raids[id]
    if not raid or not raid.drops or normalized[raid]==(raid.dropRevision or 0) then return end
    local groups,merged={},false
    -- Freeze old keys before compacting; legacy chat keys included array index.
    local ids={};for i,e in ipairs(raid.drops) do ids[e]=D.RowKey(e,i) end
    local out,orders={},{}
    for _,e in ipairs(raid.drops) do
        local boss=bossOf(raid,e)
        local k=boss and (boss..':'..e.item)
        local dest
        if k then
            local pool=groups[k] or {};groups[k]=pool
            for _,r in ipairs(pool) do
                if not (r.mlCapture and e.mlCapture and r.sourceGUID~=e.sourceGUID) and sameKill(r,e) and (not dest or math.abs(e.time-r.time)<math.abs(e.time-dest.time)) then dest=r end
            end
        end
        if dest then
            merged=true
            dest.quantity=math.max(dest.quantity,e.quantity)
            dest.looted=math.max(dest.looted or 0,e.looted or 0)
            if (e.receiptAt or 0)>(dest.receiptAt or 0) then dest.receiptAt=e.receiptAt;dest.recipient=e.recipient end
            if not dest.sourceGUID then dest.sourceGUID=e.sourceGUID end
            alias(dest,e.sourceGUID);for guid in pairs(e.sourceAliases or {}) do alias(dest,guid) end
            dest.source=boss;dest.killAt=dest.killAt or e.killAt
            -- Preserve all independently identified bag copies and their awards.
            dest.itemGUIDs=dest.itemGUIDs or {}
            local function bind(guid,unit)
                for n,g in pairs(dest.itemGUIDs) do if g==guid then return n end end
                if dest.itemGUIDs[unit] then unit=1;while dest.itemGUIDs[unit] do unit=unit+1 end end
                dest.itemGUIDs[unit]=guid;dest.quantity=math.max(dest.quantity,unit);return unit
            end
            for n,g in pairs(e.itemGUIDs or {}) do bind(g,n) end
            for _,s in pairs(db.lootSessions or {}) do
                if s.raid==id and (s.dropKey==ids[e] or s.dropKey==ids[dest]) then
                    s.dropUnit=bind(s.guid,s.dropUnit or 1)
                    s.dropKey=D.RowKey(dest,orders[dest]);if A.Sync then A.Sync.TouchLoot(db,s.id) end
                end
            end
        else
            out[#out+1]=e;orders[e]=#out
            if k then table.insert(groups[k],e) end
        end
    end
    if merged then
        raid.drops=out
        for i,e in ipairs(out) do
            local old,new=ids[e],D.RowKey(e,i)
            if old~=new then for _,s in pairs(db.lootSessions or {}) do if s.raid==id and s.dropKey==old then s.dropKey=new;if A.Sync then A.Sync.TouchLoot(db,s.id) end end end end
        end
        changeMark(raid)
    end
    if merged and D.checkpoint and D.live==raid then D.checkpoint.drops=raid.drops;D.checkpoint.dropRevision=raid.dropRevision end
    normalized[raid]=raid.dropRevision or 0
end
-- The ML's checkpoint lives outside the replicated guild projection. Replaying
-- a guild journal must never erase a corpse just opened by a non-officer ML.
function D.HostRaid(db,id,scope,r)
    if not r or not scope or not recording() then return end
    local m=A.Group.RunMemory(scope,r,id);if not m then return end
    local live=db.activeRaid==id and db.raids[id]
    if live and (live.start~=r.start or key(live.owner or D.Owner(db,id))~=key(r.owner)) then live=nil end
    local saved=m.capture
    if not saved then
        saved={name=r.name,start=r.start,owner=r.owner,drops={},dropRevision=0};m.capture=saved
    end
    if D.checkpoint~=saved or D.live~=live or D.feed~=m.feed or (live and live.drops~=saved.drops) then
        local indexed={}
        local function merge(rows)
            for i,e in ipairs(rows or {}) do
                local k=e.wireKey or D.RowKey(e,i);local old=indexed[k]
                if not old then
                    old=A.Model.Copy(e);old.wireKey=nil;indexed[k]=old;saved.drops[#saved.drops+1]=old
                else
                    old.quantity=math.max(old.quantity,e.quantity)
                    if e.itemGUIDs then old.itemGUIDs=old.itemGUIDs or {};for n,g in pairs(e.itemGUIDs) do old.itemGUIDs[n]=old.itemGUIDs[n] or g end end
                    if e.awards then old.awards=A.Model.Copy(e.awards) end
                end
            end
        end
        for i,e in ipairs(saved.drops) do indexed[D.RowKey(e,i)]=e end
        if live and live.drops~=saved.drops then merge(live.drops) end
        if m.feed and D.feed~=m.feed then
            local eligible={};for _,e in ipairs(m.feed.rows) do if D.Eligible(e.quality) then eligible[#eligible+1]=e end end
            merge(eligible)
        end
        saved.dropRevision=math.max(saved.dropRevision or 0,live and live.dropRevision or 0)
        if live then live.drops=saved.drops;live.dropRevision=saved.dropRevision;live.dropMaster=C.Actor();live.dropWitness=nil end
        D.checkpoint,D.live,D.feed=saved,live,m.feed
    end
    return live or saved
end
local function changed(raid)
    changeMark(raid)
    if D.checkpoint and (raid==D.live or raid==D.checkpoint) then
        D.checkpoint.drops=raid.drops;D.checkpoint.dropRevision=raid.dropRevision
    end
    if A.DropWire then A.DropWire.Invalidate() end
    if D.scanning then D.scanDirty=true
    elseif A.Sync and A.Sync.Commit and A.db then A.Sync.Commit(A.Data()) end
    notify()
end
local function observed(db,id,raid,e)
    if A.Group and A.Group.SendCorpse then A.Group.SendCorpse(db,id,raid,e) end
    changed(raid)
    if A.Sync and A.Sync.ObserveDrop then A.Sync.ObserveDrop(db,id,raid,e) end
    if A.Chat then A.Chat.Drop(db,id,e) end
end
function D.Observe(db,id,guid,item,q,quantity,stamp,source,cache)
    local raid=cache or db.raids[id]
    if not raid or raid.finish or not goodSource(guid) or not C.Item(item) or not D.Eligible(q) or not D.ValidSource(raid,guid,source)
        or type(quantity)~='number' or quantity<1 or quantity>100000 or quantity%1~=0 then return end
    raid.drops=raid.drops or {}
    local run=A.Group and A.Group.nonce;local kill=D.killTimes and D.killTimes[source]
    local remapped
    for _,e in ipairs(raid.drops) do
        if e.item==item then
            if e.sourceGUID==guid or e.sourceAliases and e.sourceAliases[guid] then
                local renamed=e.source=='Trash' and source~='Trash'
                if renamed then e.source=source end
                if renamed or quantity>e.quantity then e.quantity=math.max(quantity,e.quantity);observed(db,id,raid,e) end
                return e
            end
            -- Forever may remap spawn GUIDs after a login. Retain the old row
            -- key (including its award) unless a new kill was actually observed.
            if not trashLabel(source) and run and e.captureRun~=run and e.source==source and (not kill or kill<=((e.killAt or e.time)+5)) then remapped=e end
        end
    end
    if remapped then
        alias(remapped,guid);remapped.captureRun=run;remapped.quantity=math.max(quantity,remapped.quantity);observed(db,id,raid,remapped);return remapped
    end
    local row={captureRun=run,killAt=kill,sourceGUID=guid,item=item,quality=q,quantity=quantity,time=stamp,source=source,mlCapture=true}
    raid.drops[#raid.drops+1]=row;observed(db,id,raid,row)
end
local function remember(raid,unit,encounter)
    local guid=C.UnitGUID(unit);local name=C.Text(call(UnitName,unit))
    local boss=guid and (D.ReportBoss(raid,name) or encounter)
    if boss and goodSource(guid) then D.bossGUIDs[guid]=boss end
end
function D.Remember(encounter)
    local _,_,raid=current();if not raid then return end
    remember(raid,'target');remember(raid,'mouseover')
    for i=1,5 do remember(raid,'boss'..i,D.ReportBoss(raid,encounter)) end
end
-- Bind each physical bag GUID to one recorded copy. Identical unassigned copies
-- are allocated oldest first; cancellation releases a slot, delivery never does.
local function sessionsByGUID(db,id)
    local sessions={};if not id then return sessions end
    for _,s in pairs(id==db.activeRaid and A.Loot.CurrentSessions(db) or db.lootSessions or {}) do
        if s.raid==id and (not sessions[s.guid] or sessions[s.guid].id<s.id) then sessions[s.guid]=s end
    end
    return sessions
end
function D.RowKey(e,index)
    if e.sourceGUID then return 's:'..e.sourceGUID..':'..e.item end
    return e.receiptID and ('c:'..e.receiptID) or ('l:'..e.time..':'..index..':'..e.item)
end
function D.CheckSelection(db,row,guid)
    local raid=db.activeRaid and db.raids[db.activeRaid]
    assert(raid and not raid.finish and raid.drops and raid.drops[row.order]==row.record and row.record.item==row.item
        and (not row.raidID or row.raidID==db.activeRaid) and not row.readOnly
        and type(row.unit)=='number' and row.unit%1==0 and row.unit>=1 and row.unit<=row.record.quantity,'Drop selection changed; select it again.')
    local sessions=sessionsByGUID(db,db.activeRaid)
    local priorGUID=row.record.itemGUIDs and row.record.itemGUIDs[row.unit];local prior=priorGUID and sessions[priorGUID]
    local rowKey=D.RowKey(row.record,row.order)
    for _,s in pairs(sessions) do
        if s.dropKey==rowKey and s.dropUnit==row.unit and (not prior or s.id>prior.id) then prior=s end
    end
    local carried=row.record.awards and row.record.awards[row.unit]
    assert(not row.competition and (not prior or prior.status=='cancelled')
        and (not carried or prior and prior.id>=carried[1] or carried[2]=='cancelled'),'This drop already has a loot competition.')
    if guid then for _,e in ipairs(raid.drops)do for unit,other in pairs(e.itemGUIDs or {})do
        assert(other~=guid or (e==row.record and unit==row.unit),'This bag copy belongs to another drop.')
    end end end
end
function D.BindSession(db,s,selected)
    if selected then
        s.dropKey=D.RowKey(selected.record,selected.order);s.dropUnit=selected.unit
        selected.record.itemGUIDs=selected.record.itemGUIDs or {};selected.record.itemGUIDs[selected.unit]=s.guid
        changed(db.raids[s.raid]);return
    end
    local raid=db.raids[s.raid];if not raid then return end
    local sessions=sessionsByGUID(db,s.raid);local candidates,occupied={},{}
    for _,other in pairs(sessions) do
        if other.dropKey and other.dropUnit and other.status~='cancelled' then occupied[other.dropKey..'/'..other.dropUnit]=true end
    end
    for index,e in ipairs(raid.drops or {}) do
        if e.item==s.item then
            for unit,guid in pairs(e.itemGUIDs or {}) do if guid==s.guid then s.dropKey=D.RowKey(e,index);s.dropUnit=unit;return end end
            if e.time<=s.startedAt then candidates[#candidates+1]={entry=e,index=index} end
        end
    end
    table.sort(candidates,function(a,b)if a.entry.time~=b.entry.time then return a.entry.time<b.entry.time end;return a.index<b.index end)
    for _,candidate in ipairs(candidates) do
        local e=candidate.entry
        for unit=1,e.quantity do
            local guid=e.itemGUIDs and e.itemGUIDs[unit];local prior=guid and sessions[guid]
            local carried=e.awards and e.awards[unit]
            if not occupied[D.RowKey(e,candidate.index)..'/'..unit] and (not carried or carried[2]=='cancelled')
                and (not guid or (prior and prior.status=='cancelled' and not prior.deliveredAt)) then
                s.dropKey=D.RowKey(e,candidate.index);s.dropUnit=unit
                e.itemGUIDs=e.itemGUIDs or {};e.itemGUIDs[unit]=s.guid;changed(raid);return
            end
        end
    end
end
function D.View(db)
    local id,scope,peer=active(db)
    local raid=id and db.raids[id]
    if peer and (not raid or raid.start~=peer.start or key(raid.owner or D.Owner(db,id))~=key(peer.owner)) then raid=nil end
    return id,scope,raid,peer
end
-- Sort the raid view by the highest full MS quote, independent of the
-- viewer's class and of any discount the winner receives. Rules are
-- replaced on save/sync. Leave cold items uncached until item info arrives.
local priceCache={}
local function dropPrices(db,scope,records)
    local rules=A.Rules.Get(db)
    if priceCache.scope~=scope or priceCache.rules~=rules then
        priceCache={scope=scope,rules=rules,prices={}}
    end
    local prices=priceCache.prices
    for _,e in ipairs(records) do
        if not prices[e.item] then
            local info=C.GPItem(e.item)
            if info then
                local ok,quotes=pcall(A.Rules.OfferPrices,db,info)
                if ok then
                    local highest=0
                    for _,quote in pairs(quotes) do highest=math.max(highest,quote.cost) end
                    prices[e.item]=highest
                end
            end
        end
    end
    return prices
end
function D.List(db,sortBy)
    local id,scope,raid,peer=D.View(db);local rows={}
    local master=D.Master();local isRecorder=master and key(master)==key(C.Actor())
    if scope and isRecorder then raid=D.HostRaid(db,id,scope,raid or peer) or raid end
    if raid and db.activeRaid==id and (not A.Group and isOwner(db,id) or isRecorder) then D.Normalize(db,id) end
    local feed=not isRecorder and A.DropWire and A.DropWire.View(db,scope)
    local records=feed and feed.rows or raid and raid.drops or {}
    if feed and raid and raid.drops then
        local merged,seen={},{}
        for i,v in ipairs(records) do merged[i]=v;seen[v.wireKey or D.RowKey(v,i)]=true end
        for i,v in ipairs(raid.drops) do if not seen[D.RowKey(v,i)] then merged[#merged+1]=v end end
        records=merged
    end
    if A.DropDisplay and id then records=A.DropDisplay.Rows(db,id,records) end
    local localRows,states={},{}
    for i,e in ipairs(raid and raid.drops or {}) do localRows[D.RowKey(e,i)]={i,e} end
    if scope and A.Group then
        local masterKey=key(master)
        for _,s in pairs(A.Group.offers) do
            if s.scope==scope and s.dk and s.du and key(s.owner)==masterKey then
                local k=s.dk..'/'..s.du;local old=states[k]
                if not old or s.sid>old.sid or (s.sid==old.sid and s.e>old.e) then states[k]=s end
            end
        end
    end
    local sessions=sessionsByGUID(db,id)
    local byCopy={}
    for _,s in pairs(sessions) do if s.dropKey and s.dropUnit then
        local k=s.dropKey..'/'..s.dropUnit
        if not byCopy[k] or byCopy[k].id<s.id then byCopy[k]=s end
    end end
    for index,e in ipairs(records)do
        local dropKey=e.wireKey or D.RowKey(e,index)
        local mapped=localRows[dropKey]
        for unit=1,e.quantity do
            local row={};for k,v in pairs(e)do row[k]=v end
            row.source=corpseBoss(raid or peer,e.sourceGUID) or row.source
            row.raidID=id
            row.record=mapped and mapped[2] or e;row.quantity=1;row.order=mapped and mapped[1] or index;row.unit=unit;row.awardedTo='';row.given=false
            row.readOnly=not mapped or id~=db.activeRaid or not isRecorder;row.sortIndex=index
            local guid=row.record.itemGUIDs and row.record.itemGUIDs[unit];local s=byCopy[dropKey..'/'..unit] or (guid and sessions[guid])
            if s and s.item==e.item and s.status~='cancelled' then
                row.competition=s.status
                row.awardedTo=s.eventID and s.winner or '';row.given=s.deliveredAt~=nil
            end
            local carried=e.awards and e.awards[unit]
            local live=states[dropKey..'/'..unit]
            local seen=s and s.id or 0
            if carried and (carried[1]>seen or (carried[1]==seen and (not s or (not s.eventID or carried[4])))) then
                seen=carried[1];row.competition=carried[2]~='cancelled' and carried[2] or nil;row.awardedTo=carried[3];row.given=carried[4]
            end
            if live and live.sid>=seen and (live.sid>seen or not row.given and (row.awardedTo=='' or live.w~='' or live.s=='undone')) then
                row.competition=live.s~='cancelled' and live.s or nil;row.awardedTo=live.w or '';row.given=live.given==true
            end
            local final=(s and A.Model.LootDestinations[s.status] and s.id==seen and s.status) or
                (carried and A.Model.LootDestinations[carried[2]] and carried[1]==seen and carried[2]) or row.competition
            row.destination=A.Model.LootDestinations[final]
            if row.destination then row.competition=final;row.awardedTo=row.destination;row.given=false end
            rows[#rows+1]=row
        end
    end
    local prices=sortBy=='gp' and #rows>0 and dropPrices(db,scope or id,records)
    table.sort(rows,function(a,b)
        if prices then
            local x,y=prices[a.item] or -1,prices[b.item] or -1
            if x~=y then return x>y end
        end
        if a.time~=b.time then return a.time>b.time end
        if a.sortIndex~=b.sortIndex then return a.sortIndex>b.sortIndex end
        return a.unit<b.unit
    end)
    return rows,(feed and feed.name) or (raid and raid.name) or (peer and (peer.name or 'Raid')),scope or id
end
-- One display row per physical drop. Correlate by raid/copy or bag GUID,
-- never item ID: two identical shoulders can have different destinations.
-- The ledger remains authoritative for actual charges, including legacy awards.
function D.AwardHistory(db)
    local rows,byRaid,linked,events,used={},{},{},{},{}
    for _,e in ipairs(db.ledger) do if e.kind=='loot' then events[e.id]=e end end
    local function newer(a,b)
        return a and (not b or a.id>b.id) and a or b
    end
    for _,s in pairs(db.lootSessions or {}) do if not s.transient then
        local r=byRaid[s.raid] or {bags={},copies={}};byRaid[s.raid]=r
        r.bags[s.guid]=newer(s,r.bags[s.guid])
        if s.dropKey then
            local k=s.dropKey..'/'..s.dropUnit;r.copies[k]=newer(s,r.copies[k])
        end
    end end
    local function append(raid,id,e,unit,k,s,award)
        award=award or (s and s.eventID and events[s.eventID])
        if award then used[award.id]=true end
        local dest=s and A.Model.LootDestinations[s.status]
        local character=award and award.character or dest
        local main=award and award.main or dest
        rows[#rows+1]={id=award and award.id,raid=id,raidName=raid and raid.name,source=e and e.source,
            lootSession=s and s.id or award and award.lootSession,item=award and award.item or s and s.item or e.item,
            time=award and award.time or s and s.resolvedAt or e and e.time or s.startedAt,
            character=character or 'Unassigned',main=main,delta=award and award.delta,pricing=award and award.pricing,
            quality=e and e.quality,
            state=dest or (s and s.status=='undone' and 'Reversed') or (award and (s and s.deliveredAt and 'Delivered' or 'Awarded')) or
                (s and (s.status=='bidding' and 'Bidding' or s.status=='cancelled' and 'Cancelled' or 'Awaiting ML')) or 'Not announced',
            displayName=award and award.reason and award.reason:match('^Loot award: (.+)$'),
            bagGUID=(s and s.guid) or (e and e.itemGUIDs and e.itemGUIDs[unit or 1]),key=k,unit=unit or 1}
    end
    local groups=A.DropDisplay and A.DropDisplay.ByRaid(db)
    local archives={};for id,r in pairs(db.raids) do archives[id]=r end
    for id,group in pairs(groups or {}) do
        if not archives[id] then archives[id]={name=group[1].raidName} end
    end
    for id,r in pairs(archives) do
        local ix=byRaid[id]
        for i,e in ipairs(A.DropDisplay and A.DropDisplay.Rows(db,id,r.drops or {},groups) or r.drops or {}) do
            local k=D.RowKey(e,i)
            for unit=1,e.quantity do
                local bag=e.itemGUIDs and e.itemGUIDs[unit]
                local session=ix and newer(ix.copies[k..'/'..unit],bag and ix.bags[bag])
                if session and session.item~=e.item then session=nil end
                if session then linked[session.id]=true end
                append(r,id,e,unit,k,session)
            end
        end
    end
    for _,s in pairs(db.lootSessions or {}) do
        -- A bag competition need not have a recorded corpse. Suppress superseded
        -- attempts on that same physical item, but retain real historical awards.
        if not s.transient and not linked[s.id] and byRaid[s.raid].bags[s.guid]==s then
            append(db.raids[s.raid],s.raid,nil,nil,s.guid,s)
        end
    end
    for id,e in pairs(events) do if not used[id] then
        local session=e.lootSession and db.lootSessions and db.lootSessions[e.lootSession]
        append(db.raids[e.raid],e.raid,nil,nil,'event:'..id,session,e)
    end end
    if A.AwardDisplay then A.AwardDisplay.Merge(db,rows) end
    table.sort(rows,function(a,b)
        if a.time~=b.time then return a.time>b.time end
        if a.raid~=b.raid then return (a.raid or 0)>(b.raid or 0) end
        if a.key~=b.key then return a.key<b.key end
        return a.unit<b.unit
    end)
    return rows
end
function D.Scan()
    if not recording() then return end
    local db,id,raid=current();if not raid then return end
    raid=D.HostRaid(db,id,D.scope,raid);if not raid then return end
    D.Remember()
    local n=call(GetNumLootItems);if type(n)~='number' then return end
    local grouped={}
    for slot=1,math.min(n,200)do
        local link=C.Text(call(GetLootSlotLink,slot))
        if link then
            local item=C.Item(link);local q=quality(link)
            local _,_,slotCount,legacy,modern=call(GetLootSlotInfo,slot)
            if q==nil then
                if type(modern)=='number' then q=modern
                elseif type(modern)=='boolean' then q=legacy end -- legacy fifth field: locked
            end
            if item and (q==nil or D.Eligible(q)) then
                local source={pcall(GetLootSourceInfo,slot)}
                if not source[1] or not source[2] then
                    -- Older clients: use only the positively identified dead target.
                    local guid=C.UnitGUID('target')
                    local object=C.UnitGUID('softinteract') or C.UnitGUID('mouseover')
                    if object and goodSource(object) and object:match('^GameObject%-') then source={true,object,slotCount or 1}
                    elseif guid and D.bossGUIDs[guid] and call(UnitIsDeadOrGhost,'target') then source={true,guid,slotCount or 1} end
                end
                if source[1] then
                    local counts,order={},{}
                    for i=2,#source,2 do
                        local guid,amount=readable(source[i]),readable(source[i+1])
                        if goodSource(guid) and type(amount)=='number' and amount>=1 and amount%1==0 then
                            if not counts[guid] then order[#order+1]=guid end
                            counts[guid]=math.max(counts[guid] or 0,amount)
                        end
                    end
                    local left=type(slotCount)=='number' and slotCount>0 and slotCount
                    if not left then
                        local info=(C_Item and C_Item.GetItemInfo) or GetItemInfo
                        local ok,_,_,_,_,_,_,_,stack=pcall(info,link)
                        left=(ok and readable(stack)==1) and 1 or 100000
                    end
                    for _,guid in ipairs(order) do
                        local n=math.min(left,counts[guid]);if n<=0 then break end
                        local k=guid..':'..item;local g=grouped[k]
                        if not g then g={guid=guid,item=item,quality=q,quantity=0};grouped[k]=g end
                        g.quantity=g.quantity+n;left=left-n
                    end
                end
            end
        end
    end
    D.scanning=true;D.scanDirty=nil
    for _,g in pairs(grouped)do
        local boss=corpseBoss(raid,g.guid) or D.bossGUIDs[g.guid]
        if not boss then
            local name=sourceName(g.guid)
            boss=(name and D.ReportBoss(raid,name)) or (D.Eligible(g.quality) and chestBoss(db,raid,g.guid,name))
            if not boss and creature(g.guid) and inRun(raid) then boss=name and ('Trash - '..name) or 'Trash' end
        end
        if boss then
            local k=g.guid..':'..g.item
            if g.quality then
                if D.pendingQuality then D.pendingQuality[k]=nil end
                D.Observe(db,id,g.guid,g.item,g.quality,g.quantity,C.Now(),boss,raid)
            else
                D.pendingQuality=D.pendingQuality or {}
                local old=D.pendingQuality[k]
                g.source=boss;g.at=old and old.at or C.Now()
                g.quantity=math.max(g.quantity,old and old.quantity or 0)
                D.pendingQuality[k]=g
                if not old then C.RequestItem(g.item) end
            end
        end
    end
    D.scanning=nil
    if D.scanDirty and A.Sync and A.Sync.Commit then A.Sync.Commit(db) end
    D.scanDirty=nil
end
-- The loot window may close before the item cache replies. Keep only the
-- physical observations made by this ML in this run; never guess the quality.
function D.ResolveQuality(id,success)
    if not D.pendingQuality or type(id)~='number' then return end
    local db,rid,raid=current()
    if not raid or raid.finish or not recording() then D.pendingQuality=nil;return end
    local item=C.Item(tostring(id));local q=quality(item)
    if q==nil and success~=false then return end
    for k,g in pairs(D.pendingQuality or {}) do if g.item==item then
        D.pendingQuality[k]=nil
        if D.Eligible(q) then
            local host=D.HostRaid(db,rid,D.scope,raid)
            if host then D.Observe(db,rid,g.guid,item,q,g.quantity,g.at,g.source,host) end
        end
    end end
end
function D.Init()
    if D.frame then return end
    local f=CreateFrame('Frame');D.frame=f
    for _,ev in ipairs({'LOOT_READY','LOOT_OPENED','LOOT_SLOT_CHANGED','LOOT_CLOSED','GET_ITEM_INFO_RECEIVED','PLAYER_TARGET_CHANGED','UPDATE_MOUSEOVER_UNIT','INSTANCE_ENCOUNTER_ENGAGE_UNIT','ENCOUNTER_START','ENCOUNTER_END','BOSS_KILL','PARTY_LOOT_METHOD_CHANGED'}) do pcall(f.RegisterEvent,f,ev) end
    f:SetScript('OnEvent',function(_,event,first,name,_,_,success)
        if not A.db then return end
        local ok,err=pcall(function()
            if event=='LOOT_CLOSED' then D.open=nil
            elseif event=='LOOT_READY' or event=='LOOT_OPENED' then D.open=true;D.Scan()
            elseif event=='GET_ITEM_INFO_RECEIVED' then
                D.ResolveQuality(readable(first),readable(name))
                if D.open then D.Scan() end
            elseif event=='LOOT_SLOT_CHANGED' or event=='PARTY_LOOT_METHOD_CHANGED' then
                if D.open then D.Scan() end
            elseif recording() then
                local _,_,r=current()
                if event=='ENCOUNTER_START' then D.encounter=D.ReportBoss(r,C.Text(name)) end
                D.Remember(D.encounter or (event=='ENCOUNTER_END' and C.Text(name)) or nil)
                if event=='ENCOUNTER_END' then D.encounter=nil end
                if event=='BOSS_KILL' or event=='ENCOUNTER_END' and readable(success)==1 then
                    local boss=D.ReportBoss(r,C.Text(name))
                    if boss and (not D.killTimes[boss] or C.Now()-D.killTimes[boss]>5) then D.killTimes[boss]=C.Now() end
                end
            end
        end)
        if not ok then D.scanning=nil;A.Print('Drop: '..tostring(err)) end
    end)
end
