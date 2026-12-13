local _,A=...
local R={};A.Rules=R
R.BossFlags={'bossKill','topDamage','death','majorFuckup','specialAssignment1','specialAssignment2','specialAssignment3'}
R.DefaultBossEP={bossKill=5,topDamage=1,death=-1,majorFuckup=-5,specialAssignment1=1,specialAssignment2=2,specialAssignment3=3}
R.DefaultWipeEP=-10
R.DefaultAttendanceEP=10
R.DefaultReferenceGP=100
R.DefaultBidSeconds=15;R.MinBidSeconds=5;R.MaxBidSeconds=300
R.Slots={
    {'twoHand','2H weapons',2.4},{'rangedHunter','Ranged / Hunter',2},
    {'oneHand','1H weapons',1.2},{'head','Head',1},
    {'chest','Chest',1},{'legs','Legs',1},{'shield','Shield',1},
    {'shoulders','Shoulders',.75},{'hands','Hands',.75},
    {'waist','Belt',.6},{'feet','Boots',.6},{'finger','Rings',.6},
    {'neck','Neck',.4},{'back','Back',.4},{'wrist','Wrists',.4},
    {'rangedOther','Ranged / non-Hunter',.2},{'wand','Wand',.2},
    {'libram','Libram',.2},{'totem','Totem',.2},{'trinket','Trinkets',1.2},{'offHand','Off-Hand',.6},
}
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
    local rules={bossEP={},gpFactors={},qualityFactors={},referenceIlvl=100,referenceGP=R.DefaultReferenceGP,attendanceEP=R.DefaultAttendanceEP,bidSeconds=R.DefaultBidSeconds,wipeEP=R.DefaultWipeEP}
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
local function referenceGP(value)
    if value==nil then return R.DefaultReferenceGP end -- legacy rules and frozen prices
    assert(finite(value,0,100000000) and value%1==0,'GP at reference item level: enter a whole number from 0 to 100000000.')
    return value
end
function R.Validate(rules)
    assert(type(rules)=='table' and type(rules.bossEP)=='table' and type(rules.gpFactors)=='table','Neplatne nastaveni EP / GP.')
    assert(finite(rules.referenceIlvl,1,1000) and rules.referenceIlvl%1==0,'Reference item level: cele cislo 1-1000.')
    assert(rules.attendanceEP==nil or R.ValidAttendanceEP(rules.attendanceEP),'Attendance EP: enter a whole number from 0 to 10000.')
    referenceGP(rules.referenceGP)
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
    result.referenceGP=referenceGP(rules.referenceGP)
    for _,key in ipairs(R.BossFlags) do result.bossEP[key]=rules.bossEP[key] end
    for _,slot in ipairs(R.Slots) do result.gpFactors[slot[1]]=R.SlotFactor(rules,slot[1]) end
    for k,v in pairs(rules.qualityFactors or defaultQuality) do if defaultQuality[k] then result.qualityFactors[k]=v end end
    database.rules=result
    if A.Sync then A.Sync.Commit(database) end
end
local equipSlots={INVTYPE_2HWEAPON='twoHand',INVTYPE_WEAPON='oneHand',INVTYPE_WEAPONMAINHAND='oneHand',INVTYPE_WEAPONOFFHAND='offHand',INVTYPE_HOLDABLE='offHand',
    INVTYPE_HEAD='head',INVTYPE_CHEST='chest',INVTYPE_ROBE='chest',INVTYPE_LEGS='legs',INVTYPE_SHIELD='shield',INVTYPE_SHOULDER='shoulders',
    INVTYPE_HAND='hands',INVTYPE_WAIST='waist',INVTYPE_FEET='feet',INVTYPE_FINGER='finger',INVTYPE_NECK='neck',INVTYPE_CLOAK='back',INVTYPE_WRIST='wrist',INVTYPE_TRINKET='trinket'}
function R.Slot(info,class)
    if equipSlots[info.equipLoc] then return equipSlots[info.equipLoc] end
    if info.equipLoc=='INVTYPE_RANGED' or info.equipLoc=='INVTYPE_RANGEDRIGHT' or info.equipLoc=='INVTYPE_THROWN' then
        if info.subclassID==19 then return 'wand' end
        if class=='HUNTER' then return 'rangedHunter' end
        if A.Compat.ValidClass(class) then return 'rangedOther' end
        return nil,'Pro ranged zbran je potreba class prijemce; wand potrebuje nactena item data.'
    end
    if info.equipLoc=='INVTYPE_RELIC' then
        if class=='PALADIN' then return 'libram' end
        if class=='SHAMAN' then return 'totem' end
    end
    return nil,'Pro tento typ itemu neni dohodnuty GP faktor. Zadej GP rucne.'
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
    assert(type(info)=='table' and qualityGroup[info.quality],'Chybi podporovana kvalita itemu.')
    local rules=R.Get(database);local slot,err=R.Slot(info,class)
    local qualityFactor=R.QualityFactor(rules,info.quality)
    if not slot and qualityFactor~=0 then error(err) end
    slot=slot or 'none'
    local factor=R.SlotFactor(rules,slot) or 0
    local baseGP=referenceGP(rules.referenceGP)
    local cost=R.Calculate(info.itemLevel,rules.referenceIlvl,factor,info.quality,qualityFactor,baseGP)
    return {mode='formula',itemLevel=info.itemLevel,referenceIlvl=rules.referenceIlvl,referenceGP=baseGP,slot=slot,slotFactor=factor,
        quality=info.quality,qualityFactor=qualityFactor,cost=cost}
end
function R.ValidateQuote(quote,cost)
    assert(type(quote)=='table' and quote.mode=='formula','Neplatny vypocet GP v historii.')
    local valid=quote.slot=='none' and quote.qualityFactor==0 and quote.slotFactor==0
    for _,slot in ipairs(R.Slots) do if quote.slot==slot[1] then valid=true end end
    assert(valid and qualityGroup[quote.quality] and finite(quote.qualityFactor,0,100),'Neplatny GP faktor v historii.')
    assert(quote.cost==cost and R.Calculate(quote.itemLevel,quote.referenceIlvl,quote.slotFactor,quote.quality,quote.qualityFactor,quote.referenceGP)==cost,'Nesouhlasi vypocet GP v historii.')
end

-- Freeze the quote when bidding opens. A ranged item can cost a hunter and a warrior different GP.
function R.OfferPrices(db,info)
    if equipSlots[info.equipLoc] or ((info.equipLoc=='INVTYPE_RANGEDRIGHT' or info.equipLoc=='INVTYPE_RANGED' or info.equipLoc=='INVTYPE_THROWN') and info.subclassID==19) then return {ALL=R.Quote(db,info)} end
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
function R.PriceText(quotes)
    if not quotes then return end
    if quotes.ALL then return quotes.ALL.cost..' GP' end
    local groups,order={},{}
    for _,c in ipairs(A.Compat.Classes) do
        local q=quotes[c]
        if q then
            if not groups[q.cost] then groups[q.cost]={};order[#order+1]=q.cost end
            table.insert(groups[q.cost],c:sub(1,1)..c:sub(2):lower())
        end
    end
    local parts={};for _,gp in ipairs(order) do parts[#parts+1]=table.concat(groups[gp],'/')..': '..gp..' GP' end
    if #order==1 then return order[1]..' GP' end
    return table.concat(parts,'; ')
end
