local _,A=...
local B={prefix='RRT_BUF1',profiles={},names={}};A.Buffs=B
local C,N=A.Compat,A.Monitor
-- Icons are Forever texture file IDs for the group spells, Well Fed, Brilliant Wizard Oil and Gift of Arthas.
-- Aura IDs below independently accept the appropriate individual and group buffs.
B.columns={
 {key='kings',short='Kings',title='Blessing / Greater Blessing of Kings',icon=135993,ids={20217,25898}},
 {key='mightWisdom',short='Might /\nWisdom',title='Blessing of Might OR Blessing of Wisdom (including Greater)',icon=135908,ids={19740,19834,19835,19836,19837,19838,25291,25782,25916,19742,19850,19852,19853,19854,25290,25894,25918}},
 {key='mark',short='Packa',title='Mark / Gift of the Wild',icon=136078,ids={1126,5232,6756,5234,8907,9884,9885,21849,21850}},
 {key='int',short='Intellect',title='Arcane Intellect / Arcane Brilliance',icon=135869,ids={1459,1460,1461,10156,10157,23028}},
 {key='fort',short='Stamina',title='Power Word: Fortitude / Prayer of Fortitude',icon=135941,ids={1243,1244,1245,2791,10937,10938,21562,21564}},
 {key='spirit',short='Spirit',title='Divine Spirit / Prayer of Spirit',icon=135946,ids={14752,14818,14819,27841,27681}},
 {key='shadow',short='Sh Resist',title='Shadow Protection / Prayer of Shadow Protection',icon=135945,ids={976,10957,10958,27683}},

 {key='flask',short='Flask',title='Flask',icon='Interface\\Icons\\INV_Potion_41'},
 {key='elixir',short='Elixir',title='Elixir',icon='Interface\\Icons\\INV_Potion_32'},
 {key='food',short='Food',title='Food',icon=133943},
 {key='weapon',short='Weapon',title='Weapon',icon=134727},
 {key='special',short='Special',title='Special',icon=134808},
}
local ids={}
for _,col in ipairs(B.columns) do
    for _,id in ipairs(col.ids or {}) do ids[id]=ids[id] or {};ids[id][col.key]=true end
end
-- Keep the two blessings separately for class/spec-aware validation of the shared column.
for _,id in ipairs({19740,19834,19835,19836,19837,19838,25291,25782,25916}) do ids[id]._might=true end
for _,id in ipairs({19742,19850,19852,19853,19854,25290,25894,25918}) do ids[id]._wisdom=true end
local function public(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function call(fn,...) if not fn then return nil end;local ok,v=pcall(fn,...);if ok then return public(v) end end
local function state(code,detail) return {code=code,detail=detail} end
local function unknown() local s={};for _,col in ipairs(B.columns) do s[col.key]=state('U','Unavailable / hidden / out of range') end;s._might=state('U');s._wisdom=state('U');return s end
function B.ResolveNames()
    local fn=C_Spell and C_Spell.GetSpellName or GetSpellInfo
    if not fn then return end
    B.resolved=B.resolved or {}
    for id,keys in pairs(ids) do
        if not B.resolved[id] then
            local name=C.Text(call(fn,id))
            if name then
                B.names[name]=B.names[name] or {}
                for key in pairs(keys) do B.names[name][key]=true end
                B.resolved[id]=true
            end
        end
    end
end
function B.Auras(unit)
    local result=unknown();result.seen={}
    if call(UnitIsConnected,unit)~=true or call(UnitIsVisible,unit)~=true then return result end
    local modern=C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    local legacy=UnitBuff
    if not modern and not legacy then return result end
    local complete,restricted=false,false
    for i=1,128 do
        local ok,present,name,id=pcall(function()
            if modern then
                local aura=modern(unit,i,'HELPFUL')
                if issecretvalue and issecretvalue(aura) then return true,nil,nil end
                if aura==nil then return false end
                return true,C.Text(aura.name),public(aura.spellId)
            end
            local n,_,_,_,_,_,_,_,_,spell=legacy(unit,i,'HELPFUL')
            if issecretvalue and issecretvalue(n) then return true,nil,nil end
            if n==nil then return false end
            return true,C.Text(n),public(spell)
        end)
        if not ok then restricted=true;break end
        if not present then complete=true;break end
        if not name and type(id)~='number' then restricted=true
        else
            if type(id)=='number' then result.seen[id]=true else restricted=true end
            local keys=(type(id)=='number' and ids[id]) or (name and B.names[name])
            if keys then for key in pairs(keys) do result[key]=state('Y',name or ('Spell '..id)) end end
        end
    end
    result.complete=complete and not restricted
    if result.complete then
        for _,key in ipairs({'_might','_wisdom'}) do if result[key].code~='Y' then result[key]=state('N','No matching active aura') end end
        for _,col in ipairs(B.columns) do if col.ids and result[col.key].code~='Y' then result[col.key]=state('N','No matching active aura') end end
    end
    return result
end
-- Roles describe the current assignment; talent/spec data supplies the hybrid's play style.
local specs={
 [71]={'DAMAGER','PHYSICAL'},[72]={'DAMAGER','PHYSICAL'},[73]={'TANK','PHYSICAL'},
 [65]={'HEALER','HEALER'},[66]={'TANK','HYBRID'},[70]={'DAMAGER','HYBRID'},
 [253]={'DAMAGER','HYBRID'},[254]={'DAMAGER','HYBRID'},[255]={'DAMAGER','HYBRID'},
 [259]={'DAMAGER','PHYSICAL'},[260]={'DAMAGER','PHYSICAL'},[261]={'DAMAGER','PHYSICAL'},
 [256]={'HEALER','HEALER'},[257]={'HEALER','HEALER'},[258]={'DAMAGER','CASTER'},
 [102]={'DAMAGER','CASTER'},[103]={'DAMAGER','PHYSICAL'},[104]={'TANK','PHYSICAL'},[105]={'HEALER','HEALER'},
 [262]={'DAMAGER','CASTER'},[263]={'DAMAGER','HYBRID'},[264]={'HEALER','HEALER'},
 [62]={'DAMAGER','CASTER'},[63]={'DAMAGER','CASTER'},[64]={'DAMAGER','CASTER'},
 [265]={'DAMAGER','CASTER'},[266]={'DAMAGER','CASTER'},[267]={'DAMAGER','CASTER'},
}
local talentSpecs={WARRIOR={71,72,73},PALADIN={65,66,70},HUNTER={253,254,255},ROGUE={259,260,261},PRIEST={256,257,258},DRUID={102,103,105},SHAMAN={262,263,264},MAGE={62,63,64},WARLOCK={265,266,267}}
local function validRole(role) return role=='TANK' or role=='HEALER' or role=='DAMAGER' end
-- Camelot exposes one specialization ID for the entire class. Its talent
-- window instead shows three ordered groups inside the active combat config.
local function foreverSpec(class)
    local trees=talentSpecs[class]
    local t,s=C_Traits,C_SpecializationInfo
    if not trees or not t then return end
    local group=call(s and s.GetActiveSpecGroup or GetActiveSpecGroup)
    local cfg=group and call(s and s.GetCombatConfigIDForSpecGroup,group)
    if not cfg then cfg=call(C_ClassTalents and C_ClassTalents.GetActiveConfigID) end
    if not cfg then return end
    local info=call(t.GetConfigInfo,cfg)
    local tree=info and info.treeIDs and info.treeIDs[1]
    local groups=tree and call(t.GetGroupDisplayInfoByTreeID,tree)
    if not groups or #groups~=3 then return end
    local order,ids,slot={},{},{}
    for i,g in ipairs(groups) do
        if type(g.groupID)~='number' or type(g.orderIndex)~='number' then return end
        order[i]=g
    end
    table.sort(order,function(a,b) return a.orderIndex<b.orderIndex end)
    for i,g in ipairs(order) do
        if slot[g.groupID] or (i>1 and order[i-1].orderIndex==g.orderIndex) then return end
        ids[i]=g.groupID;slot[g.groupID]=i
    end
    local points={}
    for _,row in ipairs(call(t.GetGroupCurrencyInfo,cfg,ids) or {}) do
        local i=slot[row.traitNodeGroupID]
        local currency=row.currencyInfos and row.currencyInfos[1]
        local n=currency and (currency.spent or currency.spentInTree)
        if i and type(n)=='number' and n>=0 then points[i]=n end
    end
    -- If totals are missing or identical (for example during login), try
    -- purchased ranks. Never turn a partially readable tree into a guess.
    if not (points[1] and points[2] and points[3]) or (points[1]==points[2] and points[2]==points[3]) then
        local nodes=call(t.GetTreeNodes,tree)
        if not nodes or #nodes==0 then return end
        local present={};points={0,0,0}
        for _,id in ipairs(nodes) do
            local node=call(t.GetNodeInfo,cfg,id)
            if not node or type(node.groupIDs)~='table' then return end
            local i
            for _,gid in ipairs(node.groupIDs) do
                if slot[gid] then
                    if i and i~=slot[gid] then return end
                    i=slot[gid]
                end
            end
            if i then
                if type(node.ranksPurchased)~='number' or node.ranksPurchased<0 then return end
                present[i]=true;points[i]=points[i]+node.ranksPurchased
            elseif type(node.ranksPurchased)~='number' or node.ranksPurchased>0 then return end
        end
        if not (present[1] and present[2] and present[3]) then return end
    end
    local highest=math.max(points[1],points[2],points[3])
    local winner
    for i=1,3 do
        if points[i]==highest then
            if winner then return end
            winner=trees[i]
        end
    end
    return winner
end
local function localSpec(class)
    if C.IsForever() then return call(foreverSpec,class) end
    -- Classic talent tabs: only inspect our own active talents, never another player's cached tabs.
    if GetTalentTabInfo and talentSpecs[class] then
        local best,points,tied,read=nil,0,false,0
        for i=1,3 do
            local ok,_,_,third,_,fifth=pcall(GetTalentTabInfo,i,false,false)
            third,fifth=public(third),public(fifth)
            local spent=type(fifth)=='number' and fifth or third
            if ok and type(spent)=='number' and spent>=0 and spent<=100 then
                read=read+1
                if spent>points then best,points,tied=i,spent,false elseif spent==points then tied=true end
            end
        end
        if read==3 then
            if best and not tied then return talentSpecs[class][best] end
            return nil
        end
    end
    local api=C_SpecializationInfo
    local index=call(api and api.GetSpecialization or GetSpecialization)
    if type(index)=='number' then
        local id=call(api and api.GetSpecializationInfo or GetSpecializationInfo,index)
        if specs[id] then return id end
    end
end
function B.Profile(unit,class)
    local role=C.Text(call(UnitGroupRolesAssigned,unit));if not validRole(role) then role=nil end
    if not role and GetRaidRosterInfo then
        local index=tonumber(unit:match('^raid(%d+)$'))
        if index then
            local ok,_,_,_,_,_,_,_,_,_,assignment,_,combatRole=pcall(GetRaidRosterInfo,index)
            assignment,combatRole=C.Text(assignment),C.Text(combatRole)
            if ok then role=validRole(combatRole) and combatRole or assignment=='MAINTANK' and 'TANK' or nil end
        end
    end
    local assignedRole=role
    local key=N.Key(C.Identity(unit))
    local own=unit=='player' or (key and key==N.Key(C.Identity('player')))
    local id
    if own then id=localSpec(class)
    else id=call(C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization or GetInspectSpecialization,unit) end
    local spec=type(id)=='number' and specs[id] or nil
    local style=spec and spec[2]
    -- A feral talent tree alone does not distinguish cat from bear in Classic.
    if own and C.IsForever() then
        -- Only a known Feral tree needs the raid role to select bear or cat.
        -- An LFG selection is not evidence of talents while data is loading.
        if class=='DRUID' and id==103 then
            if role~='TANK' and role~='DAMAGER' then role=nil end
        else role=spec and spec[1] end
    elseif not role and spec and not (C.IsForever() and class=='DRUID' and id==103) then role=spec[1] end
    if not own then
        local peer=B.profiles[N.Key(C.Identity(unit))]
        if peer then
            role=(peer.role~='UNKNOWN' and peer.role) or assignedRole or role
            style=peer.style~='UNKNOWN' and peer.style or style
        end
    end
    if role=='HEALER' then style='HEALER' end
    if class=='WARRIOR' or class=='ROGUE' then style='PHYSICAL'
    elseif class=='MAGE' or class=='WARLOCK' or class=='PRIEST' then style=style or 'CASTER'
    elseif class=='HUNTER' then style='HYBRID'
    elseif class=='PALADIN' and (role=='TANK' or role=='DAMAGER') then style='HYBRID'
    elseif class=='DRUID' and role=='TANK' then style='PHYSICAL'
    elseif class=='DRUID' and not style then
        local power=call(UnitPowerType,unit)
        if power==1 or power==3 then style='PHYSICAL' end -- readable bear/cat form
    end
    return {role=role or 'UNKNOWN',style=style or 'UNKNOWN',spec=id}
end
function B.ApplyProfile(states,class,profile)
    local role,style=profile.role,profile.style
    local feral=class=='DRUID' and style=='PHYSICAL'
    local noMana=class=='WARRIOR' or class=='ROGUE' or feral
    if noMana then states.int=state('A','Not required for this class / specialization') end
    if noMana or class=='HUNTER' or style=='HYBRID' then states.spirit=state('A','Not required for this class / specialization') end
    local blessing=noMana and '_might' or (style=='CASTER' or style=='HEALER') and '_wisdom'
    if blessing and states[blessing] then states.mightWisdom=states[blessing] end
    return states
end
-- Presence, not the list of peers running Redoubt, determines the setup.
local function providers()
    local counts={}
    for _,unit in ipairs(N.Units()) do
        if B.Presence(unit) then
            local ok,name,class,id=pcall(UnitClass,unit)
            local key=ok and C.ClassToken(class,name,id)
            if key then counts[key]=(counts[key] or 0)+1 end
        end
    end
    return counts
end
local needs={mark='DRUID',int='MAGE',fort='PRIEST',spirit='PRIEST',shadow='PRIEST',kings='PALADIN',mightWisdom='PALADIN'}
function B.ForSetup(raw,counts)
    -- Reports stay unfiltered on the wire and in the local cache. Re-evaluate
    -- the alternative blessing even if no aura changed when someone left.
    local t={}
    for k,v in pairs(raw) do t[k]=v end
    for k,class in pairs(needs) do
        if not counts[class] then t[k]=state('A','No '..class:lower()..' in instance') end
    end
    if counts.PALADIN==1 then
        local k,m=t.kings.code,t.mightWisdom.code
        local skip=m=='Y' or (k=='N' and m=='U')
        t[skip and 'kings' or 'mightWisdom']=state('A','One paladin: one suitable blessing is enough')
        if k=='N' and m=='N' then t.oneBlessing=true end
    end
    return t
end
local function weaponSlot(slot,has,expiration)
    has=public(has);expiration=public(expiration)
    if has==true or has==1 then
        if type(expiration)=='number' and expiration>0 then return 'Y',math.min(86400,math.floor(expiration/1000)) end
        return 'U',0
    end
    if not GetInventoryItemID then return 'U',0 end
    local ok,item=pcall(GetInventoryItemID,'player',slot)
    if not ok or (issecretvalue and issecretvalue(item)) then return 'U',0 end
    if not item then return 'A',0 end
    local fn=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not fn then return 'U',0 end
    local good,_,_,_,location=pcall(fn,item);location=good and C.Text(location)
    if not location then return 'U',0 end
    if location=='INVTYPE_SHIELD' or location=='INVTYPE_HOLDABLE' then return 'A',0 end
    if has==false or has==nil then return 'N',0 end
    return 'U',0
end
local detailKeys={'STR','AGI','Crit','AP','RAP','HP','Armor','HP5','SP','Fire','Frost','Nature','Shadow','Holy','MP5','Heal','Alcohol','Arthas','Force','Poison','Imbue','Familiar','StaffImbue'}
local specialLabels={Alcohol='Stamina alcohol',Arthas='Gift of Arthas',Force='Elixir of Minor Force',Poison='Weapon poison',Imbue='Weapon imbue',Familiar='Cat Familiar',StaffImbue='Mage staff imbue'}
local reports={}
function B.ProfileChanged()
    reports,B.profiles,B.replies={},{},{}
    B.awake,B.channel,B.lastState,B.own,B.sending,B.ask,B.force=nil,nil,nil,nil,nil,nil,nil
    if A.BuffAlert then A.BuffAlert.Session(nil);A.BuffAlert.Hide() end
end
function B.MissingDetail(row,key)
    if row.excluded or row.states[key].code~='N' then return end
    local labels={}
    if key=='weapon' then
        local hand=row.weaponHands
        if hand and hand.MH then labels[#labels+1]='Main hand enchant (MH)' end
        if hand and hand.OH then labels[#labels+1]='Off-hand enchant (OH)' end
        local mask=hand and hand.mask
        -- Older clients use exactly four bits. Stone profiles always allow
        -- Elemental alongside Dense in 0.9.8; look up the sender when rendering.
        if mask and #mask==4 and mask:sub(1,2)~='00' and A.Versions.ElementalStone(row.name) then mask=mask..'1' end
        local options=mask and A.Consumables.WeaponAlternatives(mask)
        if #labels>0 and options and options~='' then labels[#labels+1]='Accepted: '..options end
    elseif key=='elixir' or key=='special' then
        for _,k in ipairs(detailKeys) do
            if row.missing and row.missing[k] and (key=='special')==(specialLabels[k]~=nil) then
                labels[#labels+1]=specialLabels[k] or k
            end
        end
    else return end
    return #labels>0 and table.concat(labels,'\n') or 'This player has not reported the missing subcategories.'
end
local function localCheck(class,profile,auras,alerts)
    local hands={-2,-2}
    if GetWeaponEnchantInfo then
        local ok,m,mt,_,mi,o,ot,_,oi=pcall(GetWeaponEnchantInfo)
        if ok then
            local function hand(slot,active,t,id)
                if issecretvalue and (issecretvalue(active) or issecretvalue(id)) then return -2 end
                local code=weaponSlot(slot,active,t)
                return code=='Y' and (tonumber(id) or -2) or code=='A' and -1 or code=='N' and 0 or -2
            end
            hands={hand(16,m,mt,mi),hand(17,o,ot,oi)}
        end
    end
    if C_Item and C_Item.GetWeaponEnchantInfo then
        for i=1,2 do
            local shape=weaponSlot(15+i,false,0)
            if shape=='A' then hands[i]=-1
            else
                local ok,list=pcall(function()
                    local enchants=public(C_Item.GetWeaponEnchantInfo(i-1))
                    if type(enchants)~='table' then return end
                    local set={unknown=shape=='U'}
                    for _,v in ipairs(enchants) do
                        v=public(v)
                        if not v or (issecretvalue and issecretvalue(v.hasEnchant)) then set.unknown=true
                        elseif v.hasEnchant~=false then
                            local id=public(v.enchantID)
                            if type(id)=='number' and id>0 then set[id]=true else set.unknown=true end
                        end
                    end
                    return set
                end)
                if ok and list then hands[i]=list;if i==1 then hands.fullMain=true end end
            end
        end
    end
    if class=='MAGE' then hands.staff=C.PlayerHasStaff() end
    local zone=C.Text(call(GetInstanceInfo)) or C.Text(call(GetRealZoneText))
    return A.Consumables.Check(class,profile.role,profile.spec,auras.seen or {},auras.complete,zone,hands,alerts)
end
local function raidInstance()
    if not IsInInstance then return false end
    local ok,inside,kind=pcall(IsInInstance)
    return ok and public(inside)==true and public(kind)=='raid'
end
function B.InInstance() return not B.inCombat and not call(InCombatLockdown) and raidInstance() end
local function sendBuff(payload,channel)
    local f=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not B.registered or not f or not channel then return end
    local ok,r=pcall(f,B.prefix,payload,channel);return ok and (r==nil or r==true or r==0)
end
function B.Receive(prefix,message,channel,sender)
    if C.Text(prefix)~=B.prefix then return end
    message,channel,sender=C.Text(message),C.Text(channel),C.Text(sender)
    if not B.InInstance() or not channel or channel~=N.Channel() or not message or not sender then return end
    if not A.Sync.GuildPeer(sender) then return end
    if message:sub(1,2)=='S;' then
        if channel=='RAID' and A.BuffAlert then A.BuffAlert.Receive(message,sender) end
        return
    end
    local member=A.Group and A.Group.RosterMember(sender)
    if not A.Group then
        local members={};for _,unit in ipairs(N.Units()) do local n=C.Identity(unit);if n then members[#members+1]={name=n} end end
        member=C.MatchMember(sender,members)
    end
    if not member then return end
    local key=N.Key(member.name)
    if key==N.Key(C.Identity('player')) then return end
    if message=='Q' then
        -- One response per group burst even when several clients zone in together.
        B.replies=B.replies or {};local t=N.Now()
        if not B.replies[key] or t-B.replies[key]>2 then B.replies[key]=t;B.force=true end
        if A.BuffAlert then A.BuffAlert.Resend() end
        return
    end
    local raid,codes,bits,mh,oh,options,role,style=message:match('^8;([YNUA]+);([YNUA]+);([01]+);([01])([01]);([01][01][01][01]);([A-Z]+);([A-Z]+)$')
    if not raid or #raid~=7 or #codes~=5 or #bits~=#detailKeys or not (validRole(role) or role=='UNKNOWN')
        or not ({PHYSICAL=true,HYBRID=true,CASTER=true,HEALER=true,UNKNOWN=true})[style] then return end
    reports[key]={raid=raid,codes=codes,mask=bits,weaponHands={MH=mh=='1',OH=oh=='1',mask=options}}
    B.profiles[key]={role=role,style=style}
end
function B.Share()
    if raidInstance() and (B.inCombat or call(InCombatLockdown)) then
        local alert=A.BuffAlert
        if alert and alert.IsEnabled() then
            local _,token,id=UnitClass('player')
            local class=C.ClassToken(token,nil,id)
            local missing={}
            localCheck(class,B.Profile('player',class),B.Auras('player'),missing)
            alert.ShowMissing(missing)
        elseif alert then alert.Hide() end
        return
    end
    if not B.InInstance() then
        if B.awake then reports={};B.profiles={};B.replies={};B.awake=nil;B.channel=nil;B.lastState=nil;B.own=nil
            if A.BuffAlert then A.BuffAlert.Session(nil);A.BuffAlert.Hide() end
        end
        return
    end
    local channel=N.Channel()
    if not B.awake or channel~=B.channel then
        B.awake=true;B.channel=channel;B.lastState=nil;B.ask=channel~=nil
    end
    if B.ask and sendBuff('Q',channel) then B.ask=nil end
    local alert=A.BuffAlert
    local alerts=alert and alert.IsEnabled() and B.Presence('player') and {} or nil
    if alert and not alerts then alert.Hide() end
    local _,token,id=UnitClass('player');local class=C.ClassToken(token,nil,id)
    local profile=B.Profile('player',class)
    local auras=B.Auras('player')
    local values=localCheck(class,profile,auras,alerts)
    B.ApplyProfile(auras,class,profile);B.own={auras=auras,values=values}
    if alerts then
        local auras=B.ForSetup(auras,providers())
        for _,col in ipairs(B.columns) do
            if col.ids and auras[col.key].code=='N' then
                local wisdom=col.key=='mightWisdom' and auras[col.key]==auras._wisdom
                alerts[#alerts+1]={key=wisdom and 'wisdom' or col.key,spell=wisdom and 25894 or nil,
                    icon=wisdom and 'Interface\\Icons\\Spell_Holy_GreaterBlessingofWisdom' or col.icon}
            end
        end
        alert.ShowMissing(alerts)
    end
    if not channel or not B.registered then return end
    local codes='';for _,k in ipairs(A.Consumables.keys) do codes=codes..values[k] end
    local bits={};for i,k in ipairs(detailKeys) do bits[i]=values.missing[k] and '1' or '0' end
    local hand=values.weaponHands or {}
    local packet=codes..';'..table.concat(bits)..';'..(hand.MH and '1' or '0')..(hand.OH and '1' or '0')..';'..(hand.mask or '0000'):sub(1,4)
    local raid={};for i=1,7 do raid[i]=auras[B.columns[i].key].code end
    packet='8;'..table.concat(raid)..';'..packet..';'..profile.role..';'..profile.style
    if B.lastState~=packet or B.force then
        if sendBuff(packet,channel) then B.lastState=packet;B.force=nil end
    end
end
local function unitMap(unit)
    if not UnitPosition then return nil end
    local ok,_,_,_,map=pcall(UnitPosition,unit)
    if ok then map=public(map);if type(map)=='number' then return map end end
end
function B.Presence(unit)
    local online=call(UnitIsConnected,unit)
    if online==false then return false,'Offline' end
    if online~=true then return false,'Connection unavailable' end
    local inside=call(IsInInstance)
    local target=inside==true and C.Text(call(GetInstanceInfo)) or nil
    if not target and A.db then
        local d=A.Data();local raid=d.activeRaid and d.raids[d.activeRaid]
        target=raid and raid.name
    end
    local index=tonumber(unit:match('^raid(%d+)$'))
    if index and GetRaidRosterInfo and target then
        local ok,name,_,_,_,_,_,zone=pcall(GetRaidRosterInfo,index)
        name=C.Text(name);zone=C.Text(zone)
        if ok and name and zone and zone~='' and zone~=UNKNOWN and zone~=UNKNOWNOBJECT and N.Key(name)==N.Key(C.Identity(unit)) then
            if zone==target then return true end
            return false,'Outside instance'
        end
    end
    if inside==true then
        local playerMap,memberMap=unitMap('player'),unitMap(unit)
        if playerMap and memberMap then return playerMap==memberMap,playerMap~=memberMap and 'Outside instance' or nil end
        if call(UnitIsVisible,unit)==true then return true end
    elseif inside==false and N.Key(C.Identity(unit))==N.Key(C.Identity('player')) then
        return false,'Outside instance'
    end
    -- Hidden/missing location data is never interpreted as proof of presence.
    return false,'Location unavailable'
end
function B.Snapshot()
    local rows={};if not B.InInstance() then return rows end;B.ResolveNames()
    local counts,units={},{};local current={};local own=N.Key(C.Identity('player'))
    for _,unit in ipairs(N.Units()) do
        local name=C.Identity(unit)
        if name then
            local key=N.Key(name);current[key]=true
            local _,token;local ok,localized,class,id=pcall(UnitClass,unit);if ok then token=C.ClassToken(class,localized,id) end
            local present,reason=B.Presence(unit)
            units[#units+1]={unit=unit,name=name,key=key,token=token,present=present,reason=reason}
            if present and token then counts[token]=(counts[token] or 0)+1 end
        end
    end
    for _,u in ipairs(units) do
        local unit,name,key,token,present,reason=u.unit,u.name,u.key,u.token,u.present,u.reason
        local peer=reports[key];local cached=present and key==own and B.own
        local row={name=name,class=token,states=cached and cached.auras or (present and not peer and B.Auras(unit)) or unknown(),excluded=not present,absence=reason}
        if present then
            local values=cached and cached.values
            if peer then for j=1,7 do row.states[B.columns[j].key]=state(peer.raid:sub(j,j)) end
            elseif not cached then local profile=B.Profile(unit,token);B.ApplyProfile(row.states,token,profile)
                if key==own then values=localCheck(token,profile,row.states) end
            end
            row.states=B.ForSetup(row.states,counts)
            row.missing=values and values.missing
            row.weaponHands=values and values.weaponHands or (not values and peer and peer.weaponHands)
            if not values and peer and peer.mask then
                row.missing={};for i,k in ipairs(detailKeys) do if peer.mask:sub(i,i)=='1' then row.missing[k]=true end end
            end
            for i,k in ipairs(A.Consumables.keys) do
                local code=values and values[k] or peer and peer.codes:sub(i,i) or 'U'
                if k=='special' and token=='MAGE' and code=='A' then code='U' end -- older peers did not check scrolls
                row.states[k]=state(code)
            end
        end
        rows[#rows+1]=row
    end
    for key in pairs(B.profiles) do if not current[key] then B.profiles[key]=nil end end
    table.sort(rows,function(a,b) return a.name:lower()<b.name:lower() end);return rows
end
function B.CanReport()
    return B.InInstance() and call(IsInRaid) and (call(UnitIsGroupLeader,'player') or call(UnitIsGroupAssistant,'player'))
end
function B.ReportLines(rows,scope)
    local byLabel,order,affected={},{},{}
    for _,col in ipairs(B.columns) do
        if not scope or scope==(col.ids and 'raid' or 'consumes') then
            for _,row in ipairs(rows) do
                if not row.excluded and row.states[col.key].code=='N' then
                    local name=row.name
                    if C.IsForever() then name=name:gsub('%s*%-%s*',' ') end
                    local function add(label)
                        if not byLabel[label] then byLabel[label]={};order[#order+1]=label end
                        byLabel[label][#byLabel[label]+1]=name;affected[row.name]=true
                    end
                    local detailed=false
                    if row.missing and (col.key=='elixir' or col.key=='special') then
                        for _,k in ipairs(detailKeys) do
                            if row.missing[k] and (col.key=='special')==(specialLabels[k]~=nil) then
                                add(specialLabels[k] or ('Elixir: '..k));detailed=true
                            end
                        end
                    end
                    if not detailed then add(col.key=="kings" and row.states.oneBlessing and "Kings or Might/Wisdom" or (col.short:gsub('%s+',' '))) end
                end
            end
        end
    end
    local n=0;for _ in pairs(affected) do n=n+1 end
    local lines={}
    for _,label in ipairs(order) do
        local names=byLabel[label];local prefix=label..' ('..#names..'): ';local line=prefix
        for _,name in ipairs(names) do
            if line~=prefix and #line+2+#name>250 then lines[#lines+1]=line;line=prefix end
            line=line..(line==prefix and '' or ', ')..name
        end
        lines[#lines+1]=line
    end
    return n,lines
end
function B.Announce(scope)
    if not B.CanReport() or B.sending then return end
    local send=C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    if not send then return end
    local n,lines=B.ReportLines(B.Snapshot(),scope)
    local title=scope=='raid' and 'Missing raid buffs' or scope=='consumes' and 'Missing consumables' or 'Missing buffs'
    send(title..' ('..n..')','RAID_WARNING')
    local i,d=1,A.Data()
    local function nextLine()
        if B.sending~=lines then return end
        if A.Data()~=d or not B.CanReport() or not lines[i] then B.sending=nil;return end
        send(lines[i],'RAID');i=i+1
        if lines[i] then C_Timer.After(0.8,nextLine) else B.sending=nil end
    end
    if #lines>0 then B.sending=lines;C_Timer.After(0.3,nextLine) end
end
function B.Init()
    if B.frame then return end
    local register=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then local ok,r=pcall(register,B.prefix);r=public(r);B.registered=ok and (r==nil or r==true or r==0) end
    local f=CreateFrame('Frame');B.frame=f
    f:RegisterEvent('CHAT_MSG_ADDON');f:RegisterEvent('GROUP_ROSTER_UPDATE');f:RegisterEvent('PLAYER_ENTERING_WORLD');f:RegisterEvent('ZONE_CHANGED_NEW_AREA')
    local elapsed=0
    local function tick(_,dt)
        elapsed=elapsed+dt;if elapsed<1 or not A.db then return end;elapsed=0;local was=B.awake;local h=A.HistorySync;local start=h and h.Enabled() and h.CPU();B.Share()
        if start and B.awake then local cost=h.CPU()-start;h.buffSamples=(h.buffSamples or 0)+1;h.buffCPU=(h.buffCPU or 0)+cost;h.buffPeak=math.max(h.buffPeak or 0,cost) end
        if not B.awake and not was then return end
        if A.UI and A.UI.buffPanel and A.UI.buffPanel:IsVisible() then A.UI.RefreshBuffs() end
    end
    local function activity()
        B.ProfileChanged()
        elapsed=0
        f:SetScript('OnUpdate',raidInstance() and tick or nil)
        if A.UI and A.UI.buffPanel and A.UI.buffPanel:IsVisible() then A.UI.RefreshBuffs() end
    end
    f:RegisterEvent('PLAYER_REGEN_DISABLED');f:RegisterEvent('PLAYER_REGEN_ENABLED')
    f:SetScript('OnEvent',function(_,event,...)
        if event=='PLAYER_REGEN_DISABLED' then B.inCombat=true;activity()
        elseif event=='PLAYER_REGEN_ENABLED' then B.inCombat=false;activity()
        elseif event=='CHAT_MSG_ADDON' then B.Receive(...)
        elseif event=='GROUP_ROSTER_UPDATE' and B.awake then
            local current={};for _,u in ipairs(N.Units()) do if call(UnitIsConnected,u)~=false then
                local k=N.Key(C.Identity(u));if k then current[k]=true end
            end end
            for k in pairs(reports) do if not current[k] then reports[k]=nil;B.profiles[k]=nil end end
        elseif event~='GROUP_ROSTER_UPDATE' then
            activity()
        end
    end)
    B.inCombat=call(InCombatLockdown)
    activity()
end
