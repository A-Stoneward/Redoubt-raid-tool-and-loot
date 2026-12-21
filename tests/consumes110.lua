-- Invoked by texlua tests/raid20.lua ui96 with the actual UI scripts.
return function(A,page,frames)
 local D,E=A.Consumables,A.env
 local function find(test)
  for _,f in ipairs(frames) do if test(f) then return f end end
  error('frame not found',2)
 end
 local function click(button)
  assert(button:IsVisible());button.scripts.OnClick(button,'LeftButton')
 end
 local function choose(n,caption,expected)
  local menu=page.menus[n]
  local from,button,to,x,y=menu:GetPoint()
  assert(from=='TOPLEFT' and to=='BOTTOMLEFT' and x==0 and y==-3)
  click(button)
  assert(menu:IsVisible())
  local count,selected=0,nil
  assert(button.w==216 and button.h==40 and menu.w==button.w)
  for _,f in ipairs(frames) do
   if f.parent==menu and f.caption and f:IsVisible() then
    local anchor,dx,dy=f:GetPoint()
    assert(anchor=='TOPLEFT' and dx==0 and dy==-count*button.h)
    assert(f.w==button.w and f.h==button.h and f.caption.fontSize==button.caption.fontSize)
    for _,field in ipairs({'caption','choiceIcon'}) do
     local a,b=f[field],button[field]
     assert(a.w==b.w and a.h==b.h and table.concat(a.point,' ')==table.concat(b.point,' '))
    end
    count=count+1
    if f.caption.txt==caption then selected=f end
   end
  end
  assert(count==(expected or (n==1 and 9 or 3)) and menu.h==count*button.h)
  click(assert(selected,caption))
  assert(not menu:IsShown() and button.caption.txt==caption)
 end
 local function row(plan,k)
  for _,r in ipairs(plan.rows) do if r.key==k then return r end end
  error('requirement not found: '..k)
 end
 local function detect(cls,spec,seen,zone)
  local t,alerts={},{}
  local result=D.Check(cls,'DAMAGER',spec,seen,true,zone or 'UBRS',{0,-1},t)
  for _,a in ipairs(t) do alerts[a.key]=a end
  return result,alerts
 end
 local function empty() return 0 end
 local n=0
 for i,cls in ipairs(D.classes) do
  choose(1,cls[1])
  for j=2,#cls do
   choose(2,cls[j][1],i==1 and 4 or 3)
   local unknown=cls[1]=='Mage' and 1 or 0 -- no main-hand data for the staff imbue
   assert(page.spec==cls[j] and page.plan.unknown==unknown and page.plan.missing+unknown==page.plan.total and page.offset==0,cls[1])
   n=n+1
  end
 end
 assert(n==28)
 choose(1,'Druid');choose(2,'Restoration',4)
 assert(not page.all and not page.restock)
 -- The longest list and its food alternatives must both scroll to the end.
 choose(1,'Paladin');choose(2,'Protection')
 local food=find(function(f)return f.r and f.r.key=='food:' and f:IsVisible() end)
 click(food)
 local opts=find(function(f)return f.note and f.item and f:IsVisible() end).parent
 opts.scripts.OnMouseWheel(opts,-20)
 local items=food.r.items
 assert(page.optOffset==#items-7 and page.optOffset>0)
 find(function(f)return f.note and f.item==items[#items].item and f:IsVisible() end)
 local reqs=food.parent
 reqs.scripts.OnMouseWheel(reqs,-20)
 assert(page.offset==#page.plan.rows-13 and page.offset>0)
 click(find(function(f)return f.r==page.plan.rows[#page.plan.rows] and f:IsVisible() end))
 assert(page.optOffset==0 and page.selected==#page.plan.rows)
 print('PASS: identical 216x40 picker buttons and rows for 9 classes, 28 specs, 4/3/4 rows and scrolling')
 local tank=D.classes[9][4]
 local hunter=D.classes[2]
 local function flasks(id) return id==13511 and 2 or 0 end
 choose(1,'Hunter')
 for i=2,#hunter do
  local sp=hunter[i]
  choose(2,sp[1]);assert(page.spec==sp)
  local fl=row(D.Supplies(sp,'UBRS',false,flasks),'flask:')
  assert(#fl.items==2 and fl.have==2 and fl.status=='ready')
  assert(detect('HUNTER',sp[2],{[17627]=true}).flask=='Y')
  assert(detect('HUNTER',sp[2],{[17626]=true}).flask=='Y')
  assert(detect('HUNTER',sp[2],{}).flask=='N')
 end
 assert(detect('WARRIOR',73,{[17627]=true}).flask=='N')
 local function stock(id)return id==20004 and 10 or 0 end
 for _,profile in ipairs({tank,D.classes[4][3],D.classes[1][3]}) do
  local hp=row(D.Supplies(profile,'UBRS',false,stock),'elixir:HP5')
  assert(#hp.items==1 and hp.items[1].item.itemID==3826 and hp.have==0)
 end
 local old,alerts=detect('WARRIOR',73,{[24361]=true})
 assert(old.missing.HP5 and alerts['elixir:HP5'].link=='item:3826')
 assert(not detect('WARRIOR',73,{[3223]=true}).missing.HP5)
 choose(1,'Warrior');choose(2,'Protection')
 local AP='elixir:AP'
 local left=find(function(f)return f.r and f.r.key==AP and f:IsVisible() end)
 click(left)
 local function pick(id)
  local opt=find(function(f)return f.note and f.item and f.item.itemID==id and f:IsVisible() end)
  click(opt)
  return opt
 end
 local oldDetails,oldSpell,oldIcon=A.Compat.ItemDetails,E.GetSpellTexture,E.GetItemIcon
 A.Compat.ItemDetails=function(link)return nil,nil,nil,tonumber(link:match('%d+')) end
 E.GetSpellTexture=function()return 777 end;E.GetItemIcon=function(id)return id end
 for _,id in ipairs({12460,12820,246948}) do
  local opt=pick(id)
  assert(opt.note.txt=='Favourite' and left.item==opt.item and left.title.txt==opt.item.name)
  assert(row(page.plan,AP).favourite==opt.item and left.stock.txt=='0 / 10' and left.add.txt=='+10')
  find(function(f)return f.parent==left and f.texture==id end)
  local _,missing=detect('WARRIOR',73,{})
  A.BuffAlert.ShowMissing({missing[AP]})
  find(function(f)return f.parent==E.lastMovable and f:IsVisible() and f.texture==id end)
  local state,active=detect('WARRIOR',73,{[id==12460 and 17038 or 16329]=true})
  assert(not state.missing.AP and not active[AP])
  A.BuffAlert.Hide()
 end
 local saved=A.Model.Copy(A.db.ui)
 local function reloadUI(guid)
  local other={db={ui=saved},Compat={UnitGUID=function()return guid end}}
  assert(loadfile('RedoubtRaidTool/Consumables.lua','t',E))('RRT',other)
  local c=other.Consumables
  return row(c.Supplies(c.classes[9][4],'UBRS',false,empty),AP).favourite
 end
 assert(reloadUI(E.UnitGUID('player')).itemID==246948 and not reloadUI(E.UnitGUID('raid2')))
 assert(pick(246948).note.txt=='' and left.item.itemID==12460)
 local function flask(zone) return row(D.Supplies(tank,zone,false,empty),'flask:') end
 local hyjal=flask('Hyjal Summit');local special=hyjal.items[2].item
 D.ToggleFavourite(hyjal,special)
 assert(not flask('UBRS').favourite and flask('Hyjal Summit').favourite==special)
 local _,invalid=detect('WARRIOR',73,{})
 assert(invalid['flask:'].link=='item:13510')
 D.ToggleFavourite(hyjal,special)
 A.Compat.ItemDetails,E.GetSpellTexture,E.GetItemIcon=oldDetails,oldSpell,oldIcon
 print('PASS: anchored pickers, favourite icons / shared aura / alternative / reload / alts / zone, HP5 and all Hunter specs')
end
