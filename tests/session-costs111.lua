-- texlua tests/session-costs111.lua
local a={}
for _,file in ipairs({'Compat','Rules','ItemPrice'}) do assert(loadfile('RedoubtRaidTool/'..file..'.lua'))('RRT',a) end
local cls='HUNTER'
function UnitClass(unit) return 'Localized',cls end
local R,T=a.Rules,a.ItemPrice
local db={lootSessions={},rules=a.Rules.Defaults()}
a.Data=function()return db end
a.season=2;assert(loadfile("RedoubtRaidTool/Loot.lua"))("RRT",a);assert(loadfile("RedoubtRaidTool/Group.lua"))("RRT",a)
local function check(o,ms,os,c)
 local a,b=T.SessionCosts(o,c)
 assert(a==ms and b==os,table.concat({o.price or '-',o.i,c or '-',tostring(a),tostring(b),'expected',tostring(ms),tostring(os)},' '))
end
local s={id=1,item='item:200',guid='item123',endsAt=54,prices=R.OfferPrices(db,{item='item:200',quality=4,itemLevel=100,equipLoc='INVTYPE_RANGED'}),osFactor=.25}
local offer={sid=s.id,i=s.item,e=s.endsAt,guid=s.guid,price=R.PriceText(s.prices,.25),gp=17}
check(offer,200,50)
check(offer,20,5,'ROGUE')
check(offer,nil,nil,'UNKNOWN')
db.lootSessions[1]=s
offer.price='5 GP MS / 1 GP OS'
db.rules.osFactor=.8;db.rules.referenceGP=190
check(offer,200,50)
check(offer,20,5,'ROGUE')
offer.guid='different'
check(offer,5,1)
offer.guid=s.guid;s.osFactor=0
check(offer,200,0)
s.osFactor=nil
check(offer,200,nil)
for _,group in ipairs({279024,279028,279031,279034,279037,279040}) do
 for v=0,2 do
    local item='item:'..(group+v)
    local quotes=R.OfferPrices(db,{item=item,quality=4,itemLevel=65,equipLoc=''})
    local o={i=item,price=R.PriceText(quotes,.25)}
    for _,class in ipairs(a.Compat.Classes) do
        local q=quotes[class]
        check(o,q and q.cost,q and R.BidQuote(q,.25).cost,class)
    end
 end
end
local o={i='item:201',price='Mage/Hunter: 5 GP MS / 0 GP OS; Warrior/Druid: 2 GP MS / 1 GP OS'}
check(o,5,0)
check(o,2,1,'DRUID')
check(o,nil,nil,'ROGUE')
for _,v in ipairs({'','invalid','-8 GP','10 GP MS / 15 GP OS','100000001 GP','10 GP OS'}) do o.price=v;check(o,nil,nil) end
o.price='0 GP MS / 0 GP OS';check(o,0,0)
o.price='0 GP';check(o,0,nil)
o.price='Hunter: 80 GP; Others: 50 GP';check(o,80,nil);check(o,50,nil,'ROGUE')
print('PASS: personal GP from immutable data and wire announcements, 18 T1 tokens x 9 classes, old/no-OS and zero prices, malformed offers, stale IDs')
