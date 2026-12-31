local _,A=...
local B={MAX_BYTES=8*1024*1024};A.Backup=B
-- Data-only, deterministic format. Never evaluate imported Lua or execute text.
local function checksum(s,step)
    local a,b=1,0
    for i=1,#s do if step and i%1024==0 then step() end;a=(a+s:byte(i))%65521;b=(b+a)%65521 end
    return string.format('%.0f',b*65536+a)
end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function escape(s) return (s:gsub('[%%%z\1-\31\127]',function(c) return string.format('%%%02X',c:byte()) end)) end
function B.Encode(value,step)
    if type(step)~='function' then step=nil end
    local out,visiting,nodes,bytes={}, {},0,0
    local function emit(s) bytes=bytes+#s+1;assert(bytes<=B.MAX_BYTES-100,'Backup exceeds 8 MB.');out[#out+1]=s end
    local function write(v,depth)
        nodes=nodes+1;if step and nodes%64==0 then step() end;assert(nodes<=400000 and depth<=40,'Backup is too complex.')
        local t=type(v)
        if t=='string' then emit('S'..escape(v))
        elseif t=='number' then assert(finite(v),'Invalid backup number.');emit('N'..string.format('%.17g',v))
        elseif t=='boolean' then emit(v and 'B1' or 'B0')
        elseif t=='table' then
            assert(not visiting[v],'Cyclic backup data.');visiting[v]=true
            local keys={};for k in pairs(v) do assert(type(k)=='string' or finite(k),'Invalid backup key.');keys[#keys+1]=k end
            table.sort(keys,function(a,b) if type(a)~=type(b) then return type(a)<type(b) end;return a<b end)
            emit('T'..#keys);for _,k in ipairs(keys) do write(k,depth+1);write(v[k],depth+1) end
            visiting[v]=nil
        else error('Unsupported backup value: '..t) end
    end
    write(value,0)
    local body=table.concat(out,'\n')
    return 'RRTBACKUP 1\nCHECKSUM '..checksum(body,step)..'\n'..body
end
local function decode(raw,step)
    assert(type(raw)=='string' and #raw<=B.MAX_BYTES,'Backup is empty or exceeds 8 MB.')
    raw=raw:gsub('^\239\187\191',''):gsub('\r\n','\n'):gsub('\n+$','')
    local expected,body=raw:match('^RRTBACKUP 1\nCHECKSUM (%d+)\n(.*)$')
    assert(expected,'Use a full RRTBACKUP 1 file, not the old audit export.')
    assert(checksum(body,step)==expected,'Backup checksum failed. Copy the complete, unmodified text.')
    local pos,nodes=1,0
    local function read(depth)
        nodes=nodes+1;if step and nodes%64==0 then step() end;assert(nodes<=400000 and depth<=40,'Backup is too complex.')
        assert(pos<=#body,'Truncated backup.')
        local finish=body:find('\n',pos,true) or (#body+1)
        local line=body:sub(pos,finish-1);pos=finish+1
        local tag,payload=line:sub(1,1),line:sub(2)
        if tag=='S' then
            assert(not payload:gsub('%%%x%x',''):find('%%'),'Invalid text escape.')
            return (payload:gsub('%%(%x%x)',function(h) return string.char(tonumber(h,16)) end))
        elseif tag=='N' then local n=tonumber(payload);assert(finite(n),'Invalid backup number.');return n
        elseif tag=='B' then assert(payload=='0' or payload=='1','Invalid boolean.');return payload=='1'
        elseif tag=='T' then
            local size=tonumber(payload);assert(payload:match('^%d+$') and size<=100000,'Invalid table size.')
            local t={}
            for _=1,size do
                local k=read(depth+1);assert(type(k)=='string' or finite(k),'Invalid backup key.')
                assert(t[k]==nil,'Duplicate backup key.');t[k]=read(depth+1)
            end
            return t
        end
        error('Unknown backup token.')
    end
    local result=read(0);assert(pos>#body,'Unexpected data after backup.');return result
end
-- Data-only decoder also used by the bounded guild sync protocol.
B.Decode=function(raw)return decode(raw)end
B.DecodeSliced=decode
B.Checksum=checksum
local function tab(v) assert(type(v)=='table','Missing or invalid backup table.');return v end
local function str(v) assert(type(v)=='string' and #v>0 and #v<=200 and not v:find('[%z\r\n\t]'),'Invalid name or text in backup.');return v end
local function num(v,min,max) assert(finite(v) and v>=(min or 0) and v<=(max or 1000000000000),'Invalid number in backup.');return v end
local function integer(v,min) num(v,min,9007199254740991);assert(v%1==0,'Expected integer in backup.');return v end
local function array(v,step)
    tab(v);local n=0;for k in pairs(v) do integer(k,1);n=n+1;if step and n%32==0 then step() end end
    assert(n==#v,'Sparse array in backup.');for i=1,n do if step and i%32==0 then step() end;assert(v[i]~=nil,'Sparse array in backup.') end;return v
end
local function optional(v,fn) if v~=nil then fn(v) end end
local function boolean(v) assert(type(v)=='boolean','Invalid checkbox in backup.') end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
function B.ValidateBidders(d,s)
    if s.osFactor~=nil then A.Rules.OSFactor(s) end
    if s.minorFactor~=nil then num(s.minorFactor,0,1) end
    if s.bidKinds then
        for name,kind in pairs(tab(s.bidKinds)) do
            assert(s.osBids and s.osBids[name] and (kind==true or kind=='sit' or kind=='pvp'),'Invalid bid category.')
            if type(kind)=='string' then
                local factor=s[kind..'Factor']
                assert(type(factor)=='number' and factor>=0 and factor<=1,'Invalid category price.')
            end
        end
    end
    if s.minorBids~=nil then
        for name,flag in pairs(tab(s.minorBids)) do
            assert(flag==true and s.minorFactor~=nil and s.bidKinds and s.bidKinds[name]==true,'Invalid Minor Upgrade bid.')
        end
    end
    if s.osBids then
        assert(s.osFactor~=nil and s.prices,'Offspec bids require an announced price.')
        for name,flag in pairs(tab(s.osBids)) do
            assert(flag==true and (s.bids[name] or s.waitingBids and s.waitingBids[name]),'Invalid offspec bidder.')
        end
    end
    for character,bid in pairs(s.bids) do str(character);assert(d.characters[character] and bid==true,'Invalid loot bid.') end
    if s.waitingBids then
        for name,guid in pairs(tab(s.waitingBids)) do
            str(name);assert(not name:find('[%c|]'),'Invalid pending bidder.')
            if guid~=true then str(guid) end
        end
    end
    for _,field in ipairs({'finalBids','bidSnapshot'}) do if s[field] then
        local ranked=array(s[field]);assert(#ranked<=40,'Too many loot bidders.')
        local seen={}
        for _,r in ipairs(ranked) do
            assert(#array(r)==5,'Invalid frozen bid.');str(r[1]);str(r[2]);num(r[3]);integer(r[5],0)
            assert(s.bids[r[1]] and not seen[r[1]] and (r[4]=='main' or r[4]=='alt') and r[5]<=7,'Invalid frozen bidder.')
            seen[r[1]]=true
        end
    end end
end
-- A frozen OS award must match an original class price, even after a
-- character has left the guild or the guild has edited its GP settings.
local function checkBidPrice(s,who,q)
    local os=s.osBids and s.osBids[who]
    if not os then assert(q.osFactor==nil,'Unexpected offspec discount.');return end
    local kind=A.Loot.BidKind(s,who)
    local factor=type(kind)=='string' and s[kind..'Factor'] or s.osFactor
    assert(s.bids[who] and q.osFactor==factor,'Offspec factor changed.')
    for _,price in pairs(s.prices) do
        if A.Journal.Equal(A.Rules.BidQuote(price,factor),q) then return end
    end
    error('Offspec GP does not match the announced price.')
end
function B.Validate(bundle,allowPendingStart,step)
    tab(bundle);assert(bundle.format=='RedoubtRaidTool','Unsupported backup format.')
    assert(bundle.season==A.season and type(bundle.database)=='table' and bundle.database.season==A.season,'This backup belongs to a different history and cannot be restored.')
    assert(bundle.version==2,'Unsupported backup version.')
    num(bundle.createdAt);str(bundle.profile);str(bundle.addonVersion)
    assert(bundle.profile~="DEMO","This is a retired demo backup, not a guild backup.")
    local d=tab(bundle.database);assert(d.schema==2,'Unsupported database schema.')
    if d.rules then A.Rules.Validate(d.rules) end
    for _,key in ipairs({'players','characters','classes','ranks','ledger','raids'}) do tab(d[key]) end
    for key,p in pairs(d.players) do if step then step() end; str(key);tab(p);str(p.name);str(p.rank);num(p.ep,0,100000000);num(p.gp,0,100000000) end
    if d.retired then
        for key,v in pairs(tab(d.retired)) do
            A.Profiles.Validate(v)
            assert(key==v.key and (v.action=='remove' or v.action=='archive' and d.players[key]),'Invalid archived profile.')
        end
    end
    for char,main in pairs(d.characters) do if step then step() end; str(char);str(main);assert(d.players[main],'Character refers to an unknown Main.') end
    for char,class in pairs(d.classes) do str(char);assert(A.Compat.ValidClass(class),'Invalid class in backup.') end
    for rank,priority in pairs(d.ranks) do str(rank);integer(priority,0) end
    local function roster(rows,flags)
        local seen={}
        for _,r in ipairs(array(rows)) do
            tab(r);str(r.character);assert(not seen[r.character],'Duplicate roster character.');seen[r.character]=true
            assert(r.main==false or (type(r.main)=='string' and d.players[r.main]),'Invalid roster Main.')
            if r.pug~=nil then boolean(r.pug);assert(not r.pug or r.main==false,'PUG cannot have an awarded Main.') end
            if flags then for _,flag in ipairs(flags) do boolean(r[flag]) end end
        end
    end
    local kinds={player=true,character=true,class=true,rank=true,playerRank=true,points=true,loot=true,decay=true,raidStart=true,checkpoint=true,attendance=true,boss=true,['break']=true,raidEnd=true}
    local events,last={},0
    for _,e in ipairs(array(d.ledger,step)) do if step then step() end;
        tab(e);assert(e.season==A.season,'Backup contains entries from a different history.');integer(e.id,1);assert(not events[e.id] and (d.journalOrder==1 or e.id>last),'Duplicate or unordered history ID.');last=math.max(last,e.id);events[e.id]=e
        assert(kinds[e.kind],'Unknown history event.');str(e.actor);num(e.time)
        if e.decayWeek~=nil then
            assert(e.kind=='decay' and A.DecayReminder.ValidWeek(e.decayWeek,e.time),'Invalid decay period.')
        end
        if e.raidAward~=nil then
            assert(e.progress==true and A.Rules.RaidAwardByCommand[e.raidAward] and A.Rules.ValidRaidAwardEP(e.delta),
                'Invalid raid EP award.')
        end
        if e.progress~=nil then
            assert(e.progress==true and e.kind=='points' and e.raid and e.character and e.currency=='ep'
                and e.reason=='Progress' and not (e.manual or e.attendance or e.boss or e.decay or e.undoLoot or e.lootSession),
                'Invalid progress award.')
        end
        for _,key in ipairs({'name','main','actorMain','character','currency','reason','item','rank','label'}) do optional(e[key],str) end
        for _,key in ipairs({'ep','gp','priority','epPerMain','awardedMains','pendingCharacters'}) do optional(e[key],num) end
        optional(e.delta,function(n) num(n,-100000000,100000000) end)
        optional(e.raid,function(id) integer(id,1);assert(d.raids[id],'Missing raid for history event.') end)
        if e.kind=='player' then str(e.main);str(e.character);str(e.rank);num(e.ep,0,100000000);num(e.gp,0,100000000)
        elseif e.kind=='character' then str(e.main);str(e.character)
        elseif e.kind=='class' then str(e.character);assert(A.Compat.ValidClass(e.name),'Invalid historical class.')
        elseif e.kind=='rank' then str(e.rank);integer(e.priority,0)
        elseif e.kind=='playerRank' then str(e.main);str(e.rank)
        elseif e.kind=='points' or e.kind=='loot' then
            if e.scope=='main' then assert(e.kind=='points' and e.character==nil,'Invalid Main points event.') else str(e.character) end
            str(e.main);assert(d.players[e.main],'Unknown points recipient.')
            assert(e.currency=='ep' or e.currency=='gp','Invalid points currency.');num(e.delta,-100000000,100000000);str(e.reason)
            if e.kind=='loot' then
                assert(type(e.item)=='string' and e.item:match('^item:%d+$') and e.currency=='gp' and e.delta>=0,'Invalid loot history.')
                if e.pricing then A.Rules.ValidateQuote(e.pricing,e.delta,e.item) end
            end
        elseif e.kind=='decay' then
            assert(e.rate==.2 and e.minimumGP==50,'Invalid decay rule.');integer(e.playerCount,1);str(e.label);str(e.reason)
        elseif e.kind=='raidStart' then str(e.name);optional(e.startedGrouped,boolean);optional(e.lootRecorder,str);assert(d.raids[e.id],'Missing started raid.')
        else
            integer(e.raid,1)
            if e.kind=='checkpoint' or e.kind=='attendance' then str(e.label);roster(e.roster) end
            if e.kind=='attendance' then
                roster(e.attendanceChecks,{'present'});assert(#e.attendanceChecks<=40 and #e.roster>0,'Invalid attendance.')
                assert(A.Rules.ValidAttendanceEP(e.epPerMain),'Invalid attendance reward.');integer(e.awardedMains,0);integer(e.pendingCharacters,0)
            elseif e.kind=='boss' then
                str(e.name);if e.assessments then roster(e.assessments,A.Model.BossFlags);assert(#e.assessments<=40,'Invalid boss roster.') end
                if e.epValues then local rules=A.Rules.Defaults();rules.bossEP=e.epValues;A.Rules.Validate(rules) end
            elseif e.kind=='break' then integer(e.delta,1);assert(e.delta<=60,'Invalid break length.') end
        end
    end
    integer(d.nextID,1);assert(d.nextID>last,'Invalid next history ID.')
    for id,raid in pairs(d.raids) do if step then step() end;
        integer(id,1);tab(raid);str(raid.name);num(raid.start)
        if raid.pendingStart then
            assert(allowPendingStart and raid.pendingStart==true and not events[id] and d.activeRaid~=id and d.lastRaid~=id
                and (next(raid.bosses) or raid.attendance) and not raid.finish and not raid.drops and not next(raid.checkpoints),
                'Raid start missing; wait for history repair before exporting or restoring.')
        else assert(events[id] and events[id].kind=='raidStart','Missing raid start event.') end
        optional(raid.owner,str);optional(raid.startedGrouped,boolean);optional(raid.lootRecorder,str);optional(raid.dropWitness,str);optional(raid.dropMaster,str);optional(raid.dropRevision,function(n) integer(n,0) end)
        if raid.drops then
            local seenDrops,seenGUIDs={},{}
            for _,drop in ipairs(array(raid.drops,step)) do
                tab(drop);str(drop.item);assert(drop.item:match('^item:%d+$'),'Invalid drop item.')
                assert(drop.quality==3 or drop.quality==4 or drop.quality==5,'Invalid drop rarity.')
                integer(drop.quantity,1);assert(drop.quantity<=100000,'Invalid drop quantity.');num(drop.time)
                str(drop.source);optional(drop.recipient,str);optional(drop.receiptAt,num);optional(drop.killAt,num)
                if drop.sourceAliases then for guid,flag in pairs(tab(drop.sourceAliases)) do str(guid);assert(flag==true,'Invalid corpse alias.') end end
                optional(drop.mlCapture,boolean)
                optional(drop.receiptID,function(v) assert(type(v)=='string' and #v>0 and #v<=400 and not v:find('[%c|]')) end)
                if drop.itemGUIDs then
                    for unit,guid in pairs(tab(drop.itemGUIDs)) do
                        integer(unit,1);assert(unit<=drop.quantity,'Invalid drop copy.');str(guid)
                        assert(not seenGUIDs[guid],'Duplicate physical drop item.');seenGUIDs[guid]=true
                    end
                end
                optional(drop.looted,function(n) integer(n,0);assert(n<=drop.quantity,'Invalid looted drop count.') end)
                if drop.sourceGUID then
                    str(drop.sourceGUID);local key=drop.sourceGUID..':'..drop.item
                    assert(not seenDrops[key],'Duplicate drop source.');seenDrops[key]=true
                end
            end
        end
        optional(raid.finish,num);optional(raid.breakUntil,num);optional(raid.snapshotTime,num)
        for _,eventID in ipairs(array(raid.checkpoints,step)) do assert(events[eventID] and events[eventID].kind=='checkpoint' and events[eventID].raid==id,'Invalid checkpoint reference.') end
        for name,eventID in pairs(tab(raid.bosses)) do str(name);assert(events[eventID] and events[eventID].kind=='boss' and events[eventID].raid==id and events[eventID].name==name,'Invalid boss reference.') end
        if raid.latestSnapshot then roster(raid.latestSnapshot) end
        if raid.members then for _,char in ipairs(array(raid.members)) do str(char) end end
        if raid.participants then for char,p in pairs(tab(raid.participants)) do str(char);tab(p);optional(p.joined,num);assert(p.player==false or (type(p.player)=='string' and d.players[p.player]),'Invalid raid participant.') end end
        if raid.attendance then
            tab(raid.attendance);local e=events[raid.attendance.id]
            assert(e and e.kind=='attendance' and e.raid==id and B.Encode(e)==B.Encode(raid.attendance),'Invalid attendance reference.')
            raid.attendance=e -- Restore the shared ledger reference, without awarding EP again.
        end
    end
    local decayCounts,bossAwards={},{}
    for _,e in ipairs(d.ledger) do if step then step() end;
        if e.attendance then
            local parent=events[e.attendance]
            assert(parent and parent.kind=='attendance' and parent.raid==e.raid and e.kind=='points' and e.currency=='ep'
                and e.delta==parent.epPerMain,'Invalid attendance award reference or amount.')
        end
        optional(e.before,function(n) num(n,0,100000000) end);optional(e.after,function(n) num(n,0,100000000) end)
        if e.boss then
            local parent=events[e.boss]
            assert(parent and parent.kind=='boss' and parent.id<e.id and parent.raid==e.raid and e.kind=='points' and e.scope=='main' and e.currency=='ep','Invalid boss award reference.')
            num(e.before,0,100000000);num(e.after,0,100000000)
            assert(math.abs(e.after-e.before-e.delta)<.0000001,'Invalid boss EP balance.')
            local mains=bossAwards[e.boss] or {};bossAwards[e.boss]=mains
            assert(not mains[e.main],'Duplicate boss award.');mains[e.main]=true
        end
        if e.decay then
            local parent=events[e.decay]
            assert(parent and parent.kind=='decay' and parent.id<e.id and e.kind=='points' and e.scope=='main','Invalid decay reference.')
            num(e.before,0,100000000);num(e.after,0,100000000)
            local expected=e.currency=='gp' and math.max(50,e.before*.8) or e.before*.8
            assert(e.after==expected and math.abs(e.delta-(e.after-e.before))<.0000001,'Invalid decay balance.')
            local accounts=decayCounts[e.decay] or {};decayCounts[e.decay]=accounts
            local currencies=accounts[e.main] or {};accounts[e.main]=currencies
            assert(not currencies[e.currency],'Duplicate decay award.');currencies[e.currency]=true
        end
    end
    for _,e in ipairs(d.ledger) do if step then step() end; if e.kind=='decay' then
        local accounts=decayCounts[e.id] or {};assert(count(accounts)==e.playerCount,'Incomplete decay history.')
        for _,currencies in pairs(accounts) do assert(currencies.ep and currencies.gp,'Incomplete decay balances.') end
    end end
    optional(d.activeRaid,function(id) assert(d.raids[id] and not d.raids[id].finish,'Invalid active raid.') end)
    optional(d.lastRaid,function(id) assert(d.raids[id],'Invalid last raid.') end)
    local function guild(rows)
        local seen={}
        for _,r in ipairs(array(rows)) do
            tab(r);str(r.name);assert(not seen[r.name],'Duplicate guild character.');seen[r.name]=true
            optional(r.rank,str);optional(r.rankIndex,function(n) integer(n,0) end)
            optional(r.class,function(c) assert(A.Compat.ValidClass(c),'Invalid guild class.') end)
            optional(r.publicNote,function(v) assert(type(v)=='string' and #v<=1000,'Invalid public note.') end)
            -- Legacy note fields are accepted for file compatibility, never as live Main evidence.
            optional(r.officerNote,function(v) assert(type(v)=='string' and #v<=1000,'Invalid officer note.') end)
            optional(r.noteStatus,str)
        end
    end
    if d.lootSessions then
        tab(d.lootSessions);local greatest=0
        local states={bidding=true,pending=true,review=true,cancelled=true,delivered=true,awarded=true,undone=true}
        for id,s in pairs(d.lootSessions) do if step then step() end;
            integer(id,1);tab(s);assert(s.id==id,'Invalid loot session ID.');greatest=math.max(greatest,id)
            str(s.owner);str(s.guid);str(s.item);assert(s.item:match('^item:%d+$'),'Invalid loot item.')
            assert(type(s.link)=='string' and #s.link<=2048 and A.Compat.Item(s.link)==s.item,'Invalid loot link.')
            integer(s.raid,1);assert(d.raids[s.raid],'Loot raid missing.');num(s.startedAt);num(s.endsAt);local span=s.endsAt-s.startedAt;assert(span%1==0 and span>=A.Rules.MinBidSeconds and span<=A.Rules.MaxBidSeconds,'Invalid bidding deadline.')
            local destination=A.Model.LootDestinations[s.status]
            assert(states[s.status] or destination,'Invalid loot session state.');tab(s.bids)
            if destination then
                num(s.resolvedAt,s.endsAt)
                assert(not (s.winner or s.main or s.choice or s.eventID or s.undoEvent or s.quote or s.gp or s.deliveredAt)
                    and not next(s.bids) and not next(s.waitingBids or {}) and not next(s.finalBids or {}),'Invalid no-bid loot outcome.')
            else assert(s.resolvedAt==nil,'Unexpected loot resolution time.') end
            if s.dropKey~=nil or s.dropUnit~=nil then
                assert(type(s.dropKey)=='string' and #s.dropKey>0 and #s.dropKey<=420 and not s.dropKey:find('[%c|]'),'Invalid drop key.')
                integer(s.dropUnit,1);assert(s.dropUnit<=100000,'Invalid drop copy.')
            end
            B.ValidateBidders(d,s)
            if s.prices then
                tab(s.prices);assert(next(s.prices),'Empty announced prices.')
                for class,q in pairs(s.prices) do
                    assert(class=='ALL' or (not s.prices.ALL and A.Compat.ValidClass(class)),'Invalid price class.')
                    tab(q);A.Rules.ValidateQuote(q,q.cost,s.item,class)
                end
            end
            optional(s.error,function(v) assert(type(v)=='string' and #v<=4096,'Invalid loot error.') end)
            if s.choice then
                local c=tab(s.choice);str(c.character);str(c.main)
                assert(s.status=='pending' and not s.eventID and not s.winner and d.characters[c.character] and d.players[c.main],'Invalid proposed recipient.')
                tab(c.quote);A.Rules.ValidateQuote(c.quote,c.quote.cost,s.item)
                checkBidPrice(s,c.character,c.quote)
            end
            if s.winner then
                str(s.winner);str(s.main);assert(d.characters[s.winner] and d.players[s.main],'Invalid loot winner Main.')
                num(s.gp,0,100000000);A.Rules.ValidateQuote(s.quote,s.gp,s.item)
                checkBidPrice(s,s.winner,s.quote)
            end
            if (s.status=='pending' and not s.choice) or s.status=='delivered' or s.status=='awarded' or s.status=='undone' then assert(s.winner,'Loot winner missing.') end
            optional(s.deliveredAt,num)
            if s.eventID then
                local e=events[s.eventID]
                assert(e and e.kind=='loot' and e.lootSession==id and e.main==s.main and e.character==s.winner and e.item==s.item and e.delta==s.gp and e.raid==s.raid,'Loot commit does not match its event.')
                if s.quote.osFactor~=nil or (e.pricing and e.pricing.osFactor~=nil) then
                    assert(A.Journal.Equal(e.pricing,s.quote),'Offspec receipt does not match its event.')
                end
                assert(s.status=='awarded' or s.status=='undone','Committed loot has invalid state.')
            elseif s.status=='awarded' or s.status=='undone' then error('Committed loot event missing.') end
            optional(s.undoEvent,function(eventID)
                local e=events[eventID];assert(s.status=='undone' and e and e.kind=='points' and e.main==s.main and e.currency=='gp' and (e.delta==-s.gp or (e.after==50 and e.before and e.before-s.gp<=50 and e.delta==50-e.before)),'Invalid loot undo.')
            end)
        end
        integer(d.nextLootID,1);assert(d.nextLootID>greatest,'Invalid next loot ID.')
    end
    for _,e in ipairs(d.ledger) do if step then step() end;
        if e.lootSession then
            local session=d.lootSessions and d.lootSessions[e.lootSession]
            assert(session and session.eventID==e.id,'Orphaned or duplicate loot commit.')
        end
    end
    guild(bundle.guild);if d.guildSnapshot then guild(d.guildSnapshot) end
    return {players=count(d.players),characters=count(d.characters),guildCharacters=#bundle.guild,events=#d.ledger,raids=count(d.raids),createdAt=bundle.createdAt}
end
-- Wire envelopes duplicate the materialized history. A portable TXT contains
-- all business data and frozen authors; local trust/transport caches stay local.
function B.Profile(database)
    local result={};for k,v in pairs(database)do if k~='guildSync' and k~='pendingSetup' and k~='activeRaid' then result[k]=v end end
    if result.lootSessions then
        local saved={}
        for id,s in pairs(result.lootSessions) do if not s.transient then saved[id]=s end end
        result.lootSessions=saved
    end
    return result
end
function B.ProfileToken(database)return B.Encode(B.Profile(database))end
function B.Create(database,guild,profile,stamp)
    local bundle={format='RedoubtRaidTool',version=2,season=A.season,addonVersion=A.version or 'unknown',createdAt=stamp,profile=profile,database=A.Model.Copy(B.Profile(database)),guild=A.Model.Copy(guild or {})}
    bundle.database.guildSnapshot=A.Model.Copy(bundle.guild)
    local summary=B.Validate(bundle)
    return B.Encode(bundle),summary
end
function B.Read(raw)
    local bundle=decode(raw);local summary=B.Validate(bundle);return bundle,summary
end
