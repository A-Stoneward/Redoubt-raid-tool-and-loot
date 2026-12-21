local _,A=...
local D={};A.Consumables=D
D.keys={'flask','elixir','food','weapon','special'}
-- Entries use aura/temporary-enchant IDs for detection, and item/spell IDs for tooltips.
local function entry(effect,id,name,item,kind)
 return {effect=effect,id=id,name=name,itemID=kind~='spell' and item or nil,link=(kind or 'item')..':'..item}
end
local E={
 titans=entry('Maximum Health',17626,'Flask of the Titans',13510),
 wisdom=entry('Maximum Mana',17627,'Flask of Distilled Wisdom',13511),
 supreme=entry('Spell Power',17628,'Flask of Supreme Power',13512),
 accuracy=entry('Stamina + Hit',1293740,'Flask of Natural Accuracy',274273),
 aggression=entry('Stamina + Crit',1293741,'Flask of Natural Aggression',274274),
 precision=entry('Stamina + Expertise',1293742,'Flask of Natural Precision',274275),
 swiftness=entry('Stamina + Haste',1293743,'Flask of Natural Swiftness',274276),
 strength=entry(nil,11405,'Elixir of Greater Strength',9206), jujuPower=entry(nil,16323,'Juju Power',12451),
 grizzly=entry(nil,1250986,'Elixir of the Grizzly',250351), agility=entry(nil,11334,'Elixir of Greater Agility',9187),
 cunning=entry(nil,1250918,'Elixir of Cunning',250328), mongoose=entry(nil,17538,'Elixir of the Mongoose',13452),
 owl=entry(nil,1250940,'Elixir of the Owl',250337), sages=entry(nil,1250941,'Elixir of Sages',250338),
 whale=entry(nil,1250981,'Elixir of the Whale',250348), jujuMight=entry(nil,16329,'Juju Might',12460),
 winterfall=entry(nil,17038,'Winterfall Firewater',12820), distilled=entry(nil,17038,'Distilled Firewater',246948),
 fortitude=entry(nil,1250931,'Elixir of Greater Fortitude',250335), phalanx=entry(nil,1250920,'Elixir of the Phalanx',250329),
 defense=entry(nil,11348,'Elixir of Greater Defense',13445), trolls=entry(nil,3223,"Troll's Blood Elixir",3826),
 arcane=entry(nil,17539,'Greater Arcane Elixir',13454), fire=entry(nil,7844,'Elixir of Fire Power',6373),
 frost=entry(nil,21920,'Elixir of Frost Power',17708), nature=entry(nil,1250972,'Elixir of Nature Power',250343),
 shadow=entry(nil,11474,'Elixir of Shadow Power',9264), holy=entry(nil,1310077,'Elixir of Holy Power',21546),
 mageblood=entry(nil,1250948,'Greater Mageblood Elixir',250341), cleric=entry(nil,1250926,"Greater Cleric's Elixir",250333),
 turtle=entry('Stamina',1248406,'Savory Turtle Stew',250068), clam=entry('Stamina',1248406,'Clam Linguine',250081),
 fishArmor=entry('Armor',1319310,'Plated Armorfish',286152), dumpling=entry('Strength',1248422,'Smoked Desert Dumplings',20452),
 stag=entry('Strength',1248422,'Steaming Stag Steak',250071), bear=entry('Strength',1248422,'Bear Bruscitti',250070),
 flank=entry('Agility',1248420,'Flank au Poivre',250069), swift=entry('Agility',1248420,'Swiftstrike Steak',250072),
 mightfish=entry('Attack Power',1249519,'Mightfish Steak',13934), poached=entry('Attack Power',1249519,'Poached Sunscale Salmon',13932),
 squid=entry('Crit',1249523,'Grilled Squid',13928), bass=entry('Crit',1249523,'Hot Smoked Bass',13929),
 salmon=entry('Spell Power',1249520,'Baked Salmon',13935), lobster=entry('Spell Power',1249520,'Lobster Stew',13933),
 tea=entry('Healing Power',1249927,"Sage's Tea",249870),
 sharp=entry('Weapon Damage',1643,'Dense Sharpening Stone',12404), weight=entry('Weapon Damage',1703,'Dense Weightstone',12643),
 elemental=entry('Melee Critical Strike',2506,'Elemental Sharpening Stone',18262),
 wizard=entry('Spell Damage & Healing',2627,'Wizard Oil',20750), mana=entry('Mana Regeneration',2625,'Lesser Mana Oil',20747),
 rum=entry('Stamina',25804,'Rumsey Rum Black Label',21151), warmed=entry('Stamina',460332,'Warmed Rumsey Rum with Cream',227286),
 arthas=entry('Enemy damage taken increase',11371,'Gift of Arthas',9088), force=entry('Physical Damage',1245249,'Elixir of Minor Force',247755),
 instant=entry('Instant Damage',625,'Instant Poison VI',8928), deadly=entry('Damage over Time',627,'Deadly Poison IV',8985),
 wound=entry('Healing Reduction',706,'Wound Poison IV',10922), cripple=entry('Movement Slow',603,'Crippling Poison II',3776),
 mind=entry('Casting Slow',643,'Mind-numbing Poison III',9186),
 catFamiliar=entry('Intellect',1302303,'Scroll of Cat Familiar',277493),
 magePrecision=entry('Crit',8718,'Scroll of Imbue Precision',277502), mageAccuracy=entry('Spell Hit',8711,'Scroll of Imbue Accuracy',277494),
 greaterFlame=entry('Fire Power',8716,'Scroll of Imbue Greater Flame',277500), greaterFrost=entry('Frost Power',8717,'Scroll of Imbue Greater Frost',277501),
 wf=entry('Extra Attacks',7569,'Windfury Weapon',16362,'spell'), ft=entry('Fire Damage',7567,'Flametongue Weapon',16342,'spell'),
}
-- Stable wire bits for accepted weapon-enchant alternatives (not four requirements).
local weaponChoices={E.sharp,E.weight,E.wizard,E.mana,E.elemental}
function D.WeaponAlternatives(mask)
 local names={}
 for i,v in ipairs(weaponChoices) do if mask and mask:sub(i,i)=='1' then names[#names+1]=v.name end end
 return table.concat(names,' / ')
end
local nat={accuracy=true,aggression=true,precision=true,swiftness=true}
local zones={['Hyjal Summit']=true,['Barrow Deeps']=true,['The Barrow Deeps']=true,['Mount Hyjal']=true}
local function clause(keys,detail,title,hand)
 local rule={options={},detail=detail,title=title,hand=hand}
 for k in keys:gmatch('%S+') do rule.options[#rule.options+1]=assert(E[k],k) end
 return rule
end
local elixirs={
 STR={'Strength','strength jujuPower grizzly'}, AGI={'Agility','agility cunning mongoose'}, Crit={'Crit','mongoose grizzly owl sages whale'},
 AP={'Attack Power','jujuMight winterfall distilled'}, RAP={'Ranged Attack Power','jujuMight'}, HP={'Maximum Health','fortitude phalanx'},
 Armor={'Armor','defense phalanx'}, HP5={'Health per 5 sec','trolls'}, SP={'Spell Power','arcane'}, Heal={'Healing Power','cleric'},
 Fire={'Fire Power','fire'}, Frost={'Frost Power','frost'}, Nature={'Nature Power','nature'}, Shadow={'Shadow Power','shadow'},
 Holy={'Holy Power','holy'}, MP5={'Mana per 5 sec','mageblood'},
}
local allNatural='precision accuracy aggression swiftness'
local tankFood='turtle clam fishArmor dumpling stag bear flank swift'
local physFood='dumpling stag bear flank swift mightfish poached squid bass'
-- Flask / simultaneous elixir effects / food / weapon (one option per equipped weapon).
local profiles={
 Tank={'titans precision','STR AGI Crit AP HP Armor HP5',tankFood,'sharp weight elemental'},
 TankPal={'titans supreme precision','STR AGI Crit AP HP Armor HP5 SP Holy',tankFood..' salmon lobster','sharp weight elemental wizard'},
 Physical={'titans '..allNatural,'STR AGI Crit AP HP',physFood,'sharp weight elemental'},
 Hunter={'titans wisdom '..allNatural,'AGI Crit RAP HP MP5','flank swift mightfish poached squid bass',''},
 Spell={'supreme','Crit HP SP MP5','squid bass salmon lobster','wizard'},
 Mixed={'supreme '..allNatural,'STR AGI Crit AP HP SP MP5',physFood..' salmon lobster','sharp weight elemental wizard'},
 Healer={'wisdom','Crit HP Heal MP5','squid bass tea','wizard mana'},
}
-- The selected talent spec is authoritative. Only Classic Feral shares a talent tree between roles.
D.classes={
 {'Druid',{'Balance',102,'Spell','Nature'},{'Feral (Tank)',103,'Tank'},{'Feral (DPS)',103,'Physical'},{'Restoration',105,'Healer'}},
 {'Hunter',{'Beast Mastery',253,'Hunter'},{'Marksmanship',254,'Hunter'},{'Survival',255,'Hunter'}},
 {'Mage',{'Arcane',62,'Spell'},{'Fire',63,'Spell','Fire'},{'Frost',64,'Spell','Frost'}},
 {'Paladin',{'Holy',65,'Healer'},{'Protection',66,'TankPal'},{'Retribution',70,'Mixed','Holy'}},
 {'Priest',{'Discipline',256,'Healer'},{'Holy',257,'Healer'},{'Shadow',258,'Spell','Shadow'}},
 {'Rogue',{'Assassination',259,'Physical'},{'Combat',260,'Physical'},{'Subtlety',261,'Physical'}},
 {'Shaman',{'Elemental',262,'Spell','Nature'},{'Enhancement',263,'Mixed','Nature'},{'Restoration',264,'Healer'}},
 {'Warlock',{'Affliction',265,'Spell','Fire Shadow'},{'Demonology',266,'Spell','Fire Shadow'},{'Destruction',267,'Spell','Fire Shadow'}},
 {'Warrior',{'Arms',71,'Physical'},{'Fury',72,'Physical'},{'Protection',73,'Tank'}},
}
local bySpec,byRole={},{}
local function makeRules(class,sp)
 local group=sp[3];local base=profiles[group]
 local rules={flask={clause(base[1])},elixir={},food={clause(base[3])},weapon={},special={}}
 for k in (base[2]..' '..(sp[4] or '')):gmatch('%S+') do
  if not (k=='MP5' and class=='PALADIN' and (sp[2]==66 or sp[2]==70)) then
   rules.elixir[#rules.elixir+1]=clause(elixirs[k][2],k,elixirs[k][1])
  end
 end
 if base[4]~='' then
  local rule=clause(base[4],nil,nil,'equipped');rules.weapon[1]=rule
  local bits={};for i,v in ipairs(weaponChoices) do
   bits[i]='0';for _,option in ipairs(rule.options) do if option==v then bits[i]='1';break end end
  end
  rule.weaponMask=table.concat(bits)
 end
 local s=rules.special
 if group=='Tank' or group=='TankPal' then
  s[#s+1]=clause('rum warmed','Alcohol');s[#s+1]=clause('arthas','Arthas')
 end
 if group=='Tank' or group=='TankPal' or group=='Physical' or group=='Mixed' then s[#s+1]=clause('force','Force') end
 if class=='ROGUE' then s[#s+1]=clause('instant deadly wound cripple mind','Poison',nil,'both')
 elseif class=='SHAMAN' and group=='Mixed' then s[#s+1]=clause('wf ft','Imbue',nil,'equipped')
 elseif class=='MAGE' then
  s[#s+1]=clause('catFamiliar','Familiar')
  local school=sp[2]==63 and 'greaterFlame ' or sp[2]==64 and 'greaterFrost ' or ''
  s[#s+1]=clause(school..'magePrecision mageAccuracy','StaffImbue',nil,'staff')
 end
 return rules
end
for _,cls in ipairs(D.classes) do
 local class=cls[1]:upper();bySpec[class]={};byRole[class]={}
 for i=2,#cls do
  local sp=cls[i];sp.rules=makeRules(class,sp)
  local role=(sp[3]=='Tank' or sp[3]=='TankPal') and 'TANK' or sp[3]=='Healer' and 'HEALER' or 'DAMAGER'
  if sp[2]~=103 then bySpec[class][sp[2]]=sp.rules end
  if sp[2]==103 then if role=='TANK' then bySpec[class][104]=sp.rules;byRole[class].bear=sp.rules else byRole[class].cat=sp.rules end end
  -- With no spec, allow a role only when all specs of that role share identical rules.
  local r=byRole[class][role];local signature=sp[3]..(sp[4] or '')
  if not r then byRole[class][role]={signature=signature,rules=sp.rules}
  elseif r.signature~=signature then r.rules=nil end
 end
end
local function resolve(class,role,spec)
 local specs,roles=bySpec[class],byRole[class];if not specs then return end
 if class=='DRUID' and spec==103 then
  if role=='TANK' then return roles.bear elseif role=='DAMAGER' then return roles.cat end
  return
 end
 if specs[spec] then return specs[spec] end
 if class=='ROGUE' or class=='HUNTER' or class=='WARLOCK' then return roles.DAMAGER.rules end
 return roles[role] and roles[role].rules
end
-- Even with unreadable talents, the familiar and two universal imbues are unambiguous.
local mageShared={clause('catFamiliar','Familiar'),clause('magePrecision mageAccuracy','StaffImbue',nil,'staff')}
for k in pairs(nat) do E[k].localFlask=true end
-- Local presentation only. Different items can share an aura (e.g. the
-- two Firewaters), so remember the item/spell link, never the buff ID.
local playerGUID
local function favourites(create)
 local ui=A.db and A.db.ui
 if not ui or not (create or ui.consumableFavourites) then return end
 playerGUID=playerGUID or A.Compat.UnitGUID('player')
 if not playerGUID then return end
 if create then
  ui.consumableFavourites=ui.consumableFavourites or {}
  ui.consumableFavourites[playerGUID]=ui.consumableFavourites[playerGUID] or {}
 end
 return ui.consumableFavourites[playerGUID]
end
local function requirement(key,detail)
 return key..':'..(detail or '')
end
function D.ToggleFavourite(row,item)
 for _,option in ipairs(row.items) do
  if option.item==item then
   local saved=favourites(true)
   if not saved then return end
   if saved[row.key]==item.link then saved[row.key]=nil else saved[row.key]=item.link end
   return true
  end
 end
end
local function allowed(v,zone)
 return not v.localFlask or zones[zone]
end
local function checkRule(rule,seen,complete,zone,hands)
 if rule.hand then
  if rule.hand=='staff' then
   if hands.staff==false then return 'Y' end
   if hands.staff~=true then return 'U' end
  end
  local result,mh,oh='Y',false,false
  for i=1,(rule.hand=='staff' and 1 or 2) do
   local value=hands[i]
   if value~=-1 or i==1 or rule.hand=='both' then
    local match=false
    for _,v in ipairs(rule.options) do if value==v.id or type(value)=='table' and value[v.id] then match=true;break end end
    if not match then
     if value==nil or value==-2 or (type(value)=='table' and value.unknown) or (rule.hand=='staff' and not hands.fullMain) then
      if result~='N' then result='U' end
     else
      result='N';if i==1 then mh=true else oh=true end
     end
    end
   end
  end
  return result,mh,oh
 end
 local uncertain=false
 for _,v in ipairs(rule.options) do
  if seen[v.id] then
   if allowed(v,zone) then return 'Y' end
   if not zone or zone=='' then uncertain=true end
  end
 end
 return complete and not uncertain and 'N' or 'U'
end
function D.Check(class,role,spec,seen,complete,zone,hands,alerts)
 local rules=resolve(class,role,spec)
 local prefs=alerts and favourites()
 local result={missing={}}
 for _,key in ipairs(D.keys) do
  local state='U'
  local sharedMage=not rules and class=='MAGE' and key=='special'
  local clauses=rules and rules[key] or sharedMage and mageShared
  if clauses then
   state=#clauses==0 and 'A' or 'Y'
   for _,rule in ipairs(clauses) do
    local status,mh,oh=checkRule(rule,seen,complete,zone,hands)
    if status=='N' and sharedMage and rule.hand=='staff' then
     local mh=hands[1]
     if mh==E.greaterFlame.id or mh==E.greaterFrost.id or (type(mh)=='table' and (mh[E.greaterFlame.id] or mh[E.greaterFrost.id])) then status='U' end
    end
    if status=='N' then
     state='N';if rule.detail then result.missing[rule.detail]=true end
     if key=='weapon' then result.weaponHands={MH=mh,OH=oh,mask=rule.weaponMask} end
     if alerts then
      local k=requirement(key,rule.detail)
      local wanted=prefs and prefs[k]
      local choice
      for _,v in ipairs(rule.options) do
       if allowed(v,zone) then
        choice=choice or v
        if not wanted or v.link==wanted then choice=v;break end
       end
      end
      if choice then
       alerts[#alerts+1]={key=k,spell=not rule.hand and choice.id or nil,link=choice.link,
                          preferItem=choice.link==wanted and choice.itemID~=nil}
      end
     end
    elseif status=='U' and state~='N' then state='U' end
   end
  end
  result[key]=state
 end
 return result
end
local headings={{'Flask','Choose one'},{'Elixirs & Juju','Cover every listed effect'},{'Food','Choose one'},{'Weapon Enchant','One per equipped weapon'},{'Special','Required in addition'}}
local supplySeverity={na=-1,ready=0,partial=1,unknown=2,missing=3}
local function worse(a,b) return supplySeverity[a]>=supplySeverity[b] and a or b end
local function supplyState(have,target,unknown)
 return have>=target and 'ready' or unknown and 'unknown' or have==0 and 'missing' or 'partial'
end
local alternativeTitles={Poison='Weapon poison',StaffImbue='Staff imbue'}
function D.BagReadiness(sp,zone,staff,countItem)
 local rows,overall={},'ready'
 -- Cache nil as false so even an unreadable item is queried just once per pass.
 local cache={}
 local function count(id)
  if cache[id]==nil then cache[id]=countItem(id) or false end
  return cache[id]
 end
 local function accumulate(row,n)
  if n==false then row.uncertain=true else row.have=row.have+n end
 end
 for i,key in ipairs(D.keys) do
  local target=key=='flask' and 2 or 10
  local separate=key=='elixir' or key=='special'
  local section={name=key=='elixir' and 'Elixirs' or headings[i][1],details={},have=0,target=target,
                 status='na',perRequirement=separate,met=0}
  local any=false;local pooled={}
  for _,rule in ipairs(sp.rules[key]) do
   if rule.hand~='staff' or staff~=false then
    local req={items={},detail=rule.detail,name=rule.title or alternativeTitles[rule.detail] or rule.options[1].effect,have=0}
    local seen,byEffect,parts={},{},{}
    for _,v in ipairs(rule.options) do
     local id=v.itemID
     if id and not seen[id] and allowed(v,zone) then
      any=true;seen[id]=true
      local n=count(id)
      local option={item=v,count=n}
      req.items[#req.items+1]=option
      section.items=section.items or {}
      if not pooled[id] then section.items[#section.items+1]=option end
      accumulate(req,n)
      if not pooled[id] then accumulate(section,n);pooled[id]=true end
      if key=='food' or alternativeTitles[rule.detail] then
       local name=v.effect
       local part=byEffect[name]
       if not part then part={name=name,have=0};byEffect[name]=part;parts[#parts+1]=part end
       accumulate(part,n)
      end
     end
    end
    if next(seen) then
     if separate then
      req.target=target;req.status=supplyState(req.have,target,req.uncertain)
      if rule.hand=='staff' and staff==nil and req.status~='ready' then req.status='unknown' end
      if #parts>0 then req.options=parts end
      section.details[#section.details+1]=req
      section.status=worse(section.status,req.status)
      if req.status=='ready' then section.met=section.met+1 end
     elseif key=='food' then section.details=parts end
    end
   end
  end
  if any and not separate then section.status=supplyState(section.have,target,section.uncertain) end
  rows[i]=section;overall=worse(overall,section.status)
 end
 return overall,rows
end
-- Use the readiness rules for both views. Never turn unknown stock into a
-- purchase recommendation. Spells (shaman imbues) have no bag requirement.
function D.Supplies(sp,zone,staff,count)
 local _,sections=D.BagReadiness(sp,zone,staff,count)
 local plan={rows={},needs={},shopping={},ready=0,partial=0,missing=0,unknown=0}
 local byID,choices={},{}
 local prefs=favourites()
 local function add(i,row)
  row.category=headings[i][1];row.index=#plan.rows+1
  row.key=requirement(D.keys[i],row.detail)
  plan.rows[row.index]=row
  if row.status~='na' then plan[row.status]=plan[row.status]+1 end
  if row.status=='partial' or row.status=='missing' then
   row.need=row.target-row.have;row.left=row.need
   plan.needs[#plan.needs+1]=row
  end
  for _,o in ipairs(row.items) do
   if prefs and prefs[row.key]==o.item.link then row.favourite=o.item end
   local id=o.item.itemID
   if id then
    local x=byID[id]
    if not x then x={item=o.item,rows={}};choices[#choices+1]=x;byID[id]=x end
    x.rows[#x.rows+1]=row;o.covers=x.rows
   end
  end
 end
 for i,s in ipairs(sections) do
  if s.perRequirement then
   for _,r in ipairs(s.details) do add(i,r) end
   for _,rule in ipairs(sp.rules[D.keys[i]]) do
    if rule.detail=='Imbue' then
     local r={name='Weapon imbue',detail=rule.detail,items={},status='na'}
     for _,v in ipairs(rule.options) do r.items[#r.items+1]={item=v} end
     add(i,r)
    end
   end
  elseif s.status~='na' then
   s.name=i==3 and 'Choose one' or i==4 and 'Per weapon' or #s.items>1 and 'Choose one' or s.items[1].item.effect
   add(i,s)
  end
 end
 -- Re-evaluate coverage after each purchase. Buy enough to finish the
 -- smallest outstanding deficit first, then combine repeated suggestions.
 while true do
  local best,n,qty,preferred=nil,0,nil,0
  for _,x in ipairs(choices) do
   local score,min,votes=0,math.huge,0
   for _,r in ipairs(x.rows) do if r.left and r.left>0 then
    score=score+1;min=math.min(min,r.left)
    if r.favourite==x.item then votes=votes+1 end
   end end
   -- Favourites break ties only; a single purchase can still cover two effects.
   if score>n or score==n and (votes>preferred or votes==preferred and x.buy and not (best and best.buy)) then
    best,n,qty,preferred=x,score,min,votes
   end
  end
  if n==0 then break end
  if not best.buy then
   best.buy={item=best.item,count=0,rows={},names={}}
   plan.shopping[#plan.shopping+1]=best.buy
  end
  local b=best.buy;b.count=b.count+qty
  for _,r in ipairs(best.rows) do if r.left and r.left>0 then
   if not r.suggestion then
    r.suggestion=b;b.rows[#b.rows+1]=r
    b.names[#b.names+1]=r.name=='Choose one' and r.category or r.name
   end
   r.left=math.max(0,r.left-qty)
  end end
 end
 table.sort(plan.shopping,function(a,b)return a.rows[1].index<b.rows[1].index end)
 plan.total=plan.ready+plan.missing+plan.partial+plan.unknown
 plan.after=plan.ready+#plan.needs
 return plan
end
