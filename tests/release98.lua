-- Invoke via texlua tests/raid20.lua release98. Mock only WoW APIs.
return function(a,clients,names,main,rid,clock,wait,all,chat,corpse,link)
 local e,d=a.env,a.Data()
 local stock=a.Consumables
 local function check(cls,spec,mh,oh)
  return stock.Check(cls,'DAMAGER',spec,{},true,'UBRS',{mh,oh})
 end
 assert(not check('PALADIN',70).missing.MP5 and not check('PALADIN',66).missing.MP5)
 assert(check('PALADIN',66).missing.HP5 and check('PALADIN',65).missing.MP5 and check('SHAMAN',263).missing.MP5)
 for _,cls in ipairs(stock.classes) do for i=2,#cls do
  local sp=cls[i];local rule=sp.rules.weapon[1];local dense,elemental=false,false
  for _,opt in ipairs(rule and rule.options or {}) do
   if opt.itemID==12404 or opt.itemID==12643 then dense=true end
   if opt.itemID==18262 then elemental=opt.id==2506 end
  end
  assert(dense==elemental)
  if dense then
   assert(stock.WeaponAlternatives(rule.weaponMask):find('Elemental Sharpening Stone',1,true))
   local _,supply=stock.BagReadiness(sp,'UBRS',false,function(id)return id==18262 and 10 or 0 end)
   assert(supply[4].status=='ready')
  end
 end end
 assert(check('WARRIOR',72,2506,1643).weapon=='Y' and check('HUNTER',254,0,0).weapon=='A')
 local hand=check('WARRIOR',72,2506,0)
 assert(hand.weapon=='N' and hand.weaponHands.OH and not hand.weaponHands.MH)
 assert(check('WARRIOR',72,0,2506).weaponHands.MH)
 local p=a.Versions.Peer(names[2]);assert(p)
 local row={name=names[2],states={weapon={code='N'}},weaponHands={MH=false,OH=true,mask='1100'}}
 assert(a.Buffs.MissingDetail(row,'weapon'):find('Elemental Sharpening Stone',1,true))
 local pv=p.version;p.version='0.9.7';assert(not a.Buffs.MissingDetail(row,'weapon'):find('Elemental',1,true));p.version=pv


 local slots={{id=16868,q=4},{id=16868,q=4},{id=7300,q=3},{id=7500},{id=7600}}
 local cache={};local asked={}
 local function num(v)return tonumber((tostring(v):match('item:(%d+)'))) end
 e.GetItemInfo=function(v)
  local id=num(v)
  for _,s in ipairs(slots) do if id==s.id then
   local q=s.q or cache[id];if q then return 'Drop '..id,'item:'..id,q,100,60,'Armor','Plate',1,'INVTYPE_SHOULDER',1,0,4,4 end
  end end
 end
 e.IsInInstance=function()return true,'raid' end
 e.GetNumLootItems=function()return #slots end
 e.GetLootSlotLink=function(n)return 'item:'..slots[n].id end
 e.GetLootSlotInfo=function(n)return 1,'drop',1,nil,slots[n].q end
 e.GetLootSourceInfo=function(n)return n<=3 and corpse or 'Creature-0-1-2-3-1122-00000001',1 end
 e.C_Item.RequestLoadItemDataByID=function(id)asked[id]=true end
 a.Drops.Init();local f=a.Drops.frame;f:OnEvent('LOOT_OPENED');f:OnEvent('LOOT_CLOSED')
 assert(asked[7500] and asked[7600] and #d.raids[rid].drops==1)
 cache[7500]=5;cache[7600]=3;f:OnEvent('GET_ITEM_INFO_RECEIVED',7500,true);f:OnEvent('GET_ITEM_INFO_RECEIVED',7600,true)
 local function rows(c)return c.Drops.AwardHistory(c.Data()) end
 wait('2 epic copies + legendary',function()return all(function(c)local v=rows(c);return #v==3 and #(c.Data().raids[rid].drops or {})==2 end)end)
 -- Prior Season 1 receipts still survive export/import and appear in Award History.
 local old=a.Journal.State(d);local oldRaid=old.raids[rid]
 local blue=a.Model.Copy(oldRaid.drops[1]);blue.item='item:7300';blue.quality=3;blue.quantity=1
 oldRaid.drops[#oldRaid.drops+1]=blue
 local legacy=a.Backup.Read(a.Backup.Create(old,{},'Guild',clock())).database
 local seenBlue=0;for _,r in ipairs(a.Drops.AwardHistory(legacy)) do if r.item==blue.item then seenBlue=seenBlue+1 end end
 assert(seenBlue==1)
 local ledgerN=#d.ledger;local said=#chat
 local free=a.Drops.List(d);local first,second,trash
 for _,r in ipairs(free) do if r.item=='item:7500' then trash=r elseif r.unit==1 then first=r else second=r end end
 assert(trash.source=='Trash' and first and second)
 assert(not pcall(clients[2].Loot.DisposeDrop,first,'banked'))
 assert(not pcall(clients[21].Loot.DisposeDrop,first,'banked'))
 a.bagEmpty=true
 local bank=a.Loot.DisposeDrop(first,'banked')
 assert(not pcall(a.Loot.DisposeDrop,first,'disenchanted'))
 local de=a.Loot.DisposeDrop(trash,'disenchanted')
 assert(not pcall(a.Loot.StartDrop,first))
 wait('guild destinations / no GP',function()return all(function(c)
  local db=c.Data();local list=rows(c);local n=0
  for _,r in ipairs(list) do if r.lootSession==bank.id or r.lootSession==de.id then
   local dest=r.lootSession==bank.id and 'Guild Bank' or 'Disenchant'
   assert(r.character==dest and r.main==dest and r.delta==nil);n=n+1
  end end
  return n==2 and #list==3 and (db.lootSessions or {})[de.id] and (db.lootSessions or {})[bank.id]
 end)end)
 for _,c in ipairs(clients) do
  local db=c.Data();assert(not c.Group.ActiveOffer() and #c.Group.TabSessions()==0 and #db.ledger==ledgerN)
  for _,p in pairs(db.players) do assert(p.gp==50) end
  local backup=c.Backup.Read(c.Backup.Create(db,{},'Guild',clock())).database
  assert(backup.lootSessions[bank.id].status=='banked' and backup.lootSessions[de.id].status=='disenchanted')
 end
 assert(#chat==said and not a.Loot.Active(d))
 a.bagEmpty=false
 local bid=a.Loot.StartDrop(second)
 assert(bid.status=='bidding' and bid.dropUnit==2 and bid.dropKey==bank.dropKey)
 assert(not pcall(a.Loot.DisposeDrop,second,'disenchanted'))
 wait('other copy still bids',function()return all(function(c,idx)
  local x=c.Data().lootSessions or {};return x[bid.id] and x[bid.id].status=='bidding' and (idx>20 or #c.Group.TabSessions()==1)
 end)end)
 print('PASS: rare excluded, late legendary preserved, specific-copy dispositions replicated to 23, no warning/GP, second copy bids, consumable rules')
end
