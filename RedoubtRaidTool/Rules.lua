local _,A=...
local R={};A.Rules=R
R.BossFlags={'bossKill','topDamage','death','majorFuckup','specialAssignment1','specialAssignment2','specialAssignment3'}
R.DefaultBossEP={bossKill=5,topDamage=1,death=-1,majorFuckup=-5,specialAssignment1=1,specialAssignment2=2,specialAssignment3=3}
R.DefaultWipeEP=-10
R.DefaultAttendanceEP=10
R.RaidAwards={
    {command='speed',label='Speed',key='speedEP',default=20},
    {command='oneshot',label='One Shot',key='oneshotEP',default=20},
    {command='immortal',label='Immortal',key='immortalEP',default=100},
}
R.RaidAwardByCommand={}
for _,award in ipairs(R.RaidAwards) do R.RaidAwardByCommand[award.command]=award end
-- Keep the Progress reason required by older journal readers. The optional
-- command identifies the actual award even when two bonuses grant the same EP.
function R.EventReason(e)
    local award=e.raidAward and R.RaidAwardByCommand[e.raidAward]
    return award and award.label or e.reason
end
R.DefaultReferenceGP=100
R.DefaultOnyxiaGP=30
R.DefaultOSFactor=.1
R.DefaultSitFactor=.25
R.DefaultMinorFactor=.2
R.DefaultPvPFactor=.1
R.DefaultBidSeconds=15;R.MinBidSeconds=5;R.MaxBidSeconds=300
R.Slots={
    {'twoHand','2H weapons',2.4},{'rangedHunter','Ranged / Hunter',2},
    {'oneHand','1H weapons',1.2},{'head','Head',1},
    {'chest','Chest',1},{'legs','Legs',1},{'shield','Shield',1},
    {'shoulders','Shoulders',.75},{'hands','Hands',.75},
    {'waist','Belt',.6},{'feet','Boots',.6},{'finger','Rings',.6},
    {'neck','Neck',.4},{'back','Back',.4},{'wrist','Wrists',.4},
    {'rangedOther','Ranged / non-Hunter',.2},{'wand','Wand',.2},
    {'libram','Libram / Idol / Totem',.2},{'totem','Totem',.2},{'trinket','Trinkets',1.2},{'offHand','Off-Hand',.6},
}
-- Keep both keys for journal replay and old clients; edit and price as one.
R.EditorSlots={}
for _,slot in ipairs(R.Slots) do
    if slot[1]~='totem' then R.EditorSlots[#R.EditorSlots+1]=slot end
end
R.QualityGroups={{'low','Poor - Rare',0},{'epic','Epic',1},{'legendary','Legendary',3}}
local qualityGroup={[0]='low',[1]='low',[2]='low',[3]='low',[4]='epic',[5]='legendary'}
local defaultQuality={low=0,epic=1,legendary=3}
function R.QualityFactor(rules,quality)
    return (rules.qualityFactors or defaultQuality)[qualityGroup[quality]]
end
local function finite(value,min,max)
    return type(value)=='number' and value==value and value>=min and value<=max
end
function R.Defaults()
    local rules={bossEP={},gpFactors={},qualityFactors={},referenceIlvl=100,referenceGP=R.DefaultReferenceGP,onyxiaGP=R.DefaultOnyxiaGP,osFactor=R.DefaultOSFactor,minorFactor=R.DefaultMinorFactor,attendanceEP=R.DefaultAttendanceEP,bidSeconds=R.DefaultBidSeconds,wipeEP=R.DefaultWipeEP}
    for _,award in ipairs(R.RaidAwards) do rules[award.key]=award.default end
    for key,value in pairs(R.DefaultBossEP) do rules.bossEP[key]=value end
    for _,slot in ipairs(R.Slots) do rules.gpFactors[slot[1]]=slot[3] end
    for k,v in pairs(defaultQuality) do rules.qualityFactors[k]=v end
    return rules
end
-- Read old profiles/exports/journal history without rewriting the historical data.
function R.SlotFactor(rules,key)
    local f=rules.gpFactors[key]
    if f==nil and key=='offHand' then return .6 end
    return f
end
function R.ValidAttendanceEP(v)
    return finite(v,0,10000) and v%1==0
end
function R.ValidRaidAwardEP(value)
    return finite(value,1,10000) and value%1==0
end
function R.RaidAwardEP(rules,award)
    local value=rules[award.key]
    if value==nil then return award.default end
    assert(R.ValidRaidAwardEP(value),'Enter a whole number from 1 to 10000 for '..award.label..' EP.')
    return value
end
local function referenceGP(value)
    if value==nil then return R.DefaultReferenceGP end -- legacy rules and frozen prices
    assert(finite(value,0,100000000) and value%1==0,'GP at reference item level: enter a whole number from 0 to 100000000.')
    return value
end
local function onyxiaGP(value)
    if value==nil then return R.DefaultOnyxiaGP end
    assert(finite(value,0,100000000) and value%1==0,'Head of Onyxia: enter a whole number from 0 to 100000000.')
    return value
end
function R.OSFactor(rules)
    if rules.osFactor==nil then return R.DefaultOSFactor end
    assert(finite(rules.osFactor,0,1),'OS factor: enter a number from 0 to 1.')
    return rules.osFactor
end
function R.BidFactor(rules,kind)
    if kind=='sit' then return rules.sitFactor or R.DefaultSitFactor end
    if kind=='minor' then return rules.minorFactor==nil and R.DefaultMinorFactor or rules.minorFactor end
    if kind=='pvp' then return rules.pvpFactor or R.DefaultPvPFactor end
    return R.OSFactor(rules)
end
function R.Validate(rules)
    assert(type(rules)=='table' and type(rules.bossEP)=='table' and type(rules.gpFactors)=='table','Neplatne nastaveni EP / GP.')
    assert(finite(rules.referenceIlvl,1,1000) and rules.referenceIlvl%1==0,'Reference item level: cele cislo 1-1000.')
    assert(rules.attendanceEP==nil or R.ValidAttendanceEP(rules.attendanceEP),'Attendance EP: enter a whole number from 0 to 10000.')
    for _,award in ipairs(R.RaidAwards) do R.RaidAwardEP(rules,award) end
    referenceGP(rules.referenceGP)
    onyxiaGP(rules.onyxiaGP)
    R.OSFactor(rules)
    for _,kind in ipairs({'sit','minor','pvp'}) do
        assert(finite(R.BidFactor(rules,kind),0,1),'Bid factors must be between 0 and 1.')
    end
    local seconds=rules.bidSeconds
    assert(seconds==nil or (finite(seconds,R.MinBidSeconds,R.MaxBidSeconds) and seconds%1==0),'Bidding duration: enter 5-300 whole seconds.')
    local wipe=rules.wipeEP
    assert(wipe==nil or (finite(wipe,-10000,-1) and wipe%1==0),'Wipe penalty: zaporne cele cislo od -10000 do -1.')
    for _,key in ipairs(R.BossFlags) do
        local value=rules.bossEP[key]
        assert(finite(value,-10000,10000) and value%1==0,'Boss EP: cela cisla od -10000 do 10000.')
    end
    for _,slot in ipairs(R.Slots) do assert(finite(R.SlotFactor(rules,slot[1]),0,100),'GP faktor '..slot[2]..': cislo 0-100.') end
    if rules.qualityFactors~=nil then
        assert(type(rules.qualityFactors)=='table','Invalid GP quality factors.')
        for _,q in ipairs(R.QualityGroups) do assert(finite(rules.qualityFactors[q[1]],0,100),'GP factor '..q[2]..': 0-100.') end
    end
    return rules
end
local defaultRules=R.Defaults() -- read-only; editors build their own copy
function R.Get(database)
    local recovery=not database.rules and A.LocalHistory.Recovery(database)
    return database.rules or (recovery and recovery.rules) or defaultRules
end
function R.AttendanceEP(d)return R.Get(d).attendanceEP or R.DefaultAttendanceEP end
function R.BidSeconds(d)return R.Get(d).bidSeconds or R.DefaultBidSeconds end
function R.WipeEP(database) return R.Get(database).wipeEP or R.DefaultWipeEP end
function R.Save(database,rules)
    if A.Access then A.Access.Require(database) end
    R.Validate(rules)
    -- Copy only supported settings; validation precedes the single write.
    local result=R.Defaults();result.bidSeconds=rules.bidSeconds or R.DefaultBidSeconds;result.referenceIlvl=rules.referenceIlvl;result.wipeEP=rules.wipeEP or R.DefaultWipeEP
    result.attendanceEP=rules.attendanceEP or R.DefaultAttendanceEP
    for _,award in ipairs(R.RaidAwards) do result[award.key]=R.RaidAwardEP(rules,award) end
    result.referenceGP=referenceGP(rules.referenceGP)
    result.onyxiaGP=onyxiaGP(rules.onyxiaGP)
    result.osFactor=R.OSFactor(rules)
    result.sitFactor=R.BidFactor(rules,'sit')
    result.minorFactor=R.BidFactor(rules,'minor')
    result.pvpFactor=R.BidFactor(rules,'pvp')
    for _,key in ipairs(R.BossFlags) do result.bossEP[key]=rules.bossEP[key] end
    for _,slot in ipairs(R.Slots) do result.gpFactors[slot[1]]=R.SlotFactor(rules,slot[1]) end
    for k,v in pairs(rules.qualityFactors or defaultQuality) do if defaultQuality[k] then result.qualityFactors[k]=v end end
    result.gpFactors.totem=result.gpFactors.libram
    database.rules=result
    if A.Sync then A.Sync.Commit(database) end
end
local equipSlots={INVTYPE_RELIC='libram',INVTYPE_2HWEAPON='twoHand',INVTYPE_WEAPON='oneHand',INVTYPE_WEAPONMAINHAND='oneHand',INVTYPE_WEAPONOFFHAND='offHand',INVTYPE_HOLDABLE='offHand',
    INVTYPE_HEAD='head',INVTYPE_CHEST='chest',INVTYPE_ROBE='chest',INVTYPE_LEGS='legs',INVTYPE_SHIELD='shield',INVTYPE_SHOULDER='shoulders',
    INVTYPE_HAND='hands',INVTYPE_WAIST='waist',INVTYPE_FEET='feet',INVTYPE_FINGER='finger',INVTYPE_NECK='neck',INVTYPE_CLOAK='back',INVTYPE_WRIST='wrist',INVTYPE_TRINKET='trinket'}
-- Price the epic reward, not the token. All three class sets share these levels.
local rewardLevel={head=70,shoulders=70,hands=70,feet=70,chest=72,legs=72}
local tierSlots,tierClasses={},{}
local warden={HUNTER=true,MAGE=true,DRUID=true}
local sentinel={PALADIN=true,ROGUE=true,PRIEST=true}
local harbinger={WARRIOR=true,SHAMAN=true,WARLOCK=true}
local function tierSlot(slot,w,s,h)
    local a,b,c='item:'..w,'item:'..s,'item:'..h
    tierSlots[a],tierSlots[b],tierSlots[c]=slot,slot,slot
    tierClasses[a],tierClasses[b],tierClasses[c]=warden,sentinel,harbinger
end
tierSlot('chest',     279024,279025,279026)
tierSlot('shoulders', 279028,279029,279030)
tierSlot('head',      279031,279032,279033)
tierSlot('hands',     279034,279035,279036)
tierSlot('legs',      279037,279038,279039)
tierSlot('feet',      279040,279041,279042)
local function onyxia(item)
    return item=='item:18422' or item=='item:18423'
end
local function melee(loc)
    return loc=='INVTYPE_WEAPON' or loc=='INVTYPE_WEAPONMAINHAND' or loc=='INVTYPE_WEAPONOFFHAND' or loc=='INVTYPE_2HWEAPON'
end
local function classSlot(loc)
    return loc=='INVTYPE_RANGED' or loc=='INVTYPE_RANGEDRIGHT' or loc=='INVTYPE_THROWN'
end
function R.Slot(info,class)
    if tierSlots[info.item] then return tierSlots[info.item] end
    if equipSlots[info.equipLoc] then return equipSlots[info.equipLoc] end
    if info.equipLoc=='INVTYPE_RANGED' or info.equipLoc=='INVTYPE_RANGEDRIGHT' or info.equipLoc=='INVTYPE_THROWN' then
        if info.subclassID==19 then return 'wand' end
        if class=='HUNTER' then return 'rangedHunter' end
        if A.Compat.ValidClass(class) then return 'rangedOther' end
        return nil,'Pro ranged zbran je potreba class prijemce; wand potrebuje nactena item data.'
    end
    return nil,'No GP rule for this slot or class.'
end
function R.Calculate(itemLevel,referenceIlvl,factor,quality,qualityFactor,baseGP)
    if qualityFactor==nil then qualityFactor=defaultQuality[qualityGroup[quality]] end
    assert(finite(itemLevel,1,1000),'Chybi platny item level.')
    assert(finite(referenceIlvl,1,1000),'Neplatny referencni item level.')
    assert(finite(factor,0,100) and qualityGroup[quality] and finite(qualityFactor,0,100),'Neplatny faktor nebo kvalita itemu.')
    local cost=referenceGP(baseGP)*1.03^(itemLevel-referenceIlvl)*factor*qualityFactor
    assert(finite(cost,0,100000000),'Vypoctene GP je mimo povoleny rozsah.')
    return math.floor(cost+.5)
end
function R.Quote(database,info,class)
    assert(type(info)=='table' and finite(info.quality,0,8) and info.quality%1==0,'Item quality unavailable.')
    local rules=R.Get(database)
    -- Preserve the v1.0.0 frozen formula format for replay and mixed guilds.
    -- Equal reference and actual level, with unit factors, give a fixed cost.
    if onyxia(info.item) then
        local cost=onyxiaGP(rules.onyxiaGP)
        return {mode='formula',rule='onyxia',itemLevel=60,referenceIlvl=60,referenceGP=cost,
            slot='head',slotFactor=1,quality=4,qualityFactor=1,cost=cost}
    end
    local slot,err=R.Slot(info,class)
    local classes=tierClasses[info.item]
    local level,quality=info.itemLevel,info.quality
    if classes then
        assert(not class or classes[class],'This class cannot use this T1 token.')
        level,quality=rewardLevel[slot],4
    elseif classSlot(info.equipLoc) and not slot then error(err)
    elseif not slot or not qualityGroup[quality] then
        assert(type(info.equipLoc)=='string' and type(info.item)=='string' and info.item:match('^item:%d+$')
            and finite(level,0,1000),'Incomplete item data.')
        return {mode='formula',rule='unpriced',itemLevel=math.max(1,level),referenceIlvl=rules.referenceIlvl,
            referenceGP=0,slot='none',slotFactor=0,quality=qualityGroup[quality] and quality or 0,qualityFactor=0,cost=0}
    end
    local qualityFactor=R.QualityFactor(rules,quality)
    local factor=R.SlotFactor(rules,slot)
    if class=='HUNTER' and not classes and melee(info.equipLoc) then factor=.2 end
    local baseGP=referenceGP(rules.referenceGP)
    local cost=R.Calculate(level,rules.referenceIlvl,factor,quality,qualityFactor,baseGP)
    -- Pre-1.0.4 clients require exactly 65 for rule='tier1'. Use the standard
    -- formula with an optional marker so older peers replay the same receipt.
    return {mode='formula',tierReward=classes and true or nil,itemLevel=level,referenceIlvl=rules.referenceIlvl,referenceGP=baseGP,slot=slot,slotFactor=factor,
        quality=quality,qualityFactor=qualityFactor,cost=cost}
end
function R.BidCost(cost,factor)
    return math.floor(cost*factor+.5)
end
-- Keep the announced class quote immutable. Encode the final charge as a
-- fixed formula so 1.0.0/1.0.1 readers can validate and replay an OS win too.
function R.BidQuote(q,factor)
    if factor==nil then return q end
    local cost=R.BidCost(q.cost,factor)
    local f=q.slot=='none' and 0 or 1
    return {mode='formula',slot=q.slot,quality=q.quality,itemLevel=q.itemLevel,referenceIlvl=q.itemLevel,
        slotFactor=f,qualityFactor=f,referenceGP=cost,cost=cost,msCost=q.cost,osFactor=factor}
end
function R.ValidateQuote(quote,cost,item,class)
    assert(type(quote)=='table' and quote.mode=='formula','Neplatny vypocet GP v historii.')
    if quote.osFactor~=nil then
        local factor=R.OSFactor(quote)
        assert(not class and not quote.rule and finite(quote.msCost,0,100000000) and quote.msCost%1==0
            and cost==R.BidCost(quote.msCost,factor) and quote.referenceGP==cost,'Invalid offspec price.')
    else assert(quote.msCost==nil,'Missing offspec factor.') end
    if quote.tierReward~=nil then
        local slot=tierSlots[item]
        assert(quote.tierReward==true and not quote.rule and not quote.osFactor and slot and quote.slot==slot
            and (not class or tierClasses[item][class]) and quote.quality==4 and quote.itemLevel==rewardLevel[slot],
            'Invalid T1 reward price.')
    elseif quote.rule=='onyxia' then
        assert(onyxia(item) and quote.slot=='head' and quote.quality==4 and quote.qualityFactor==1 and quote.slotFactor==1
            and quote.itemLevel==60 and quote.referenceIlvl==60 and quote.referenceGP==cost,'Invalid Head of Onyxia price.')
    elseif quote.rule=='tier1' then
        assert(tierSlots[item] and (not class or tierClasses[item][class]) and quote.slot==tierSlots[item] and quote.quality==4 and quote.itemLevel==65,'Invalid T1 price.')
    elseif quote.rule=='unpriced' then
        assert(not tierSlots[item] and not onyxia(item) and quote.slot=='none' and quote.referenceGP==0 and cost==0,'Invalid free award.')
    else assert(quote.rule==nil,'Unknown loot price rule.') end
    local valid=quote.slot=='none' and quote.qualityFactor==0 and quote.slotFactor==0
    for _,slot in ipairs(R.Slots) do if quote.slot==slot[1] then valid=true end end
    assert(valid and qualityGroup[quote.quality] and finite(quote.qualityFactor,0,100),'Neplatny GP faktor v historii.')
    assert(quote.cost==cost and R.Calculate(quote.itemLevel,quote.referenceIlvl,quote.slotFactor,quote.quality,quote.qualityFactor,quote.referenceGP)==cost,'Nesouhlasi vypocet GP v historii.')
end

-- Freeze the quote when bidding opens. A ranged item can cost a hunter and a warrior different GP.
function R.OfferPrices(db,info)
    local allowed=tierClasses[info.item]
    if allowed then
        local price=R.Quote(db,info)
        local quotes={}
        for class in pairs(allowed) do quotes[class]=price end
        return quotes
    end
    if not melee(info.equipLoc) and (not classSlot(info.equipLoc) or info.subclassID==19) then
        return {ALL=R.Quote(db,info)}
    end
    local quotes,first,same={},nil,true
    for _,class in ipairs(A.Compat.Classes) do
        local ok,q=pcall(R.Quote,db,info,class)
        if ok then
            quotes[class]=q
            if first and (q.slot~=first.slot or q.cost~=first.cost) then same=false end
            first=first or q
        else same=false end
    end
    assert(first,'No GP price for this item type. Check GP settings or record it manually.')
    return same and {ALL=first} or quotes
end
function R.PriceText(quotes,factor)
    if not quotes then return end
    local function price(gp)
        if factor==nil then return gp..' GP' end
        return gp..' GP MS / '..R.BidCost(gp,factor)..' GP OS'
    end
    if quotes.ALL then return price(quotes.ALL.cost) end
    if quotes.HUNTER and quotes.WARRIOR then
        return 'Hunter: '..price(quotes.HUNTER.cost)..'; Others: '..price(quotes.WARRIOR.cost)
    end
    local groups,order={},{}
    for _,c in ipairs(A.Compat.Classes) do
        local q=quotes[c]
        if q then
            if not groups[q.cost] then groups[q.cost]={};order[#order+1]=q.cost end
            table.insert(groups[q.cost],c:sub(1,1)..c:sub(2):lower())
        end
    end
    local parts={};for _,gp in ipairs(order) do parts[#parts+1]=table.concat(groups[gp],'/')..': '..price(gp) end
    if #order==1 then return price(order[1]) end
    return table.concat(parts,'; ')
end
-- Group-only clients receive PriceText before (or without) the guild receipt.
-- Decode only announced amounts for display. A single price on T1 is still
-- restricted to that token's classes, even while the item cache is cold.
function R.AnnouncedCosts(item,class,text)
    if type(text)~='string' or (tierClasses[item] and not tierClasses[item][class]) then return end
    for part in text:gmatch('[^;]+') do
        local names,amount=part:match('^%s*([%a/]+): (.+)$')
        if not names or (names=='Others' and class~='HUNTER')
            or ('/'..names:upper()..'/'):find('/'..class..'/',1,true) then
            amount=amount or part
            local ms,os=amount:match('^(%d+) GP MS / (%d+) GP OS$')
            ms,os=tonumber(ms or amount:match('^(%d+) GP$')),tonumber(os)
            if ms and ms<=100000000 and (not os or os<=ms) then return ms,os end
            return
        end
    end
end
