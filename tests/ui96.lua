-- Simulate frame creation, navigation and history rendering, not GPU rendering.
return function(A,rid,initOnly)
 local E=A.env
 local methods,frames={},{}
 local noop=function()end
 local mt={__index=function(_,k)
  if methods[k] then return methods[k] end
  if k:match('^Disable') or k:match('^Set') or k:match('^Register') or k:match('^Enable') or k:match('^Clear') or k:match('^Update') or k:match('^Highlight') then return noop end
 end}
 local function frame(kind,name,parent)
  local f=setmetatable({kind=kind,parent=parent,scripts={},w=0,h=0,txt='',scale=1},mt)
  frames[#frames+1]=f
  if name then E[name]=f end;return f
 end
 function methods:SetTexture(value)self.texture=value end
 function methods:Enable()self.disabled=false end
 function methods:Disable()self.disabled=true end
 function methods:IsEnabled()return not self.disabled end
 function methods:SetOwner(f,anchor)self.owner,self.ownerAnchor=f,anchor end
 function methods:IsOwned(f)return self.owner==f end
 function methods:ClearLines()self.link,self.lines,self.txt=nil,0,'' end
 function methods:SetHyperlink(link)
    self:ClearLines()
    self.link=link;self.lines=8;self:SetSize(295,255)
 end
 function methods:GetItem()if self.link and self.link:find('item:',1,true) then return 'Item',self.link end end
 function methods:NumLines()return self.lines or 0 end
 function methods:AddLine(text)
    self.lines=self:NumLines()+1
    self.txt=self.txt..(self.txt=='' and '' or '\n')..text
 end
 function methods:CreateTexture()return frame('Texture',nil,self) end
 methods.CreateFontString=methods.CreateTexture
 function methods:GetParent()return self.parent end
 function methods:SetFont(face,size)self.fontSize=size;return true end
 function methods:SetSize(w,h)assert(w>0 and h>0);self.w=w;self.h=h end
 function methods:SetWidth(w)self.w=w end;function methods:SetHeight(h)self.h=h end
 function methods:GetWidth()return self.w end
 function methods:GetHeight()
  -- Resolve panels stretched between the top and bottom of the same parent.
  local p=self.anchors
  if self.h>0 or not p or not self.parent then return self.h end
  local top,bottom=p.TOPLEFT or p.TOPRIGHT,p.BOTTOMLEFT or p.BOTTOMRIGHT
  if top and bottom and top[1]==self.parent and bottom[1]==self.parent
      and top[2]:match('^TOP') and bottom[2]:match('^BOTTOM') then
   return self.parent:GetHeight()+top[4]-bottom[4]
  end
  return self.h
 end
 function methods:SetPoint(point,...)
  self.point={point,...}
  local target,to,x,y=...
  if type(target)=='number' then x,y,target,to=target,to,nil,nil end
  self.anchors=self.anchors or {}
  self.anchors[point]={target or self.parent,to or point,x or 0,y or 0}
 end
 function methods:ClearAllPoints()self.anchors,self.point=nil,nil end
 function methods:GetPoint()return table.unpack(self.point or {}) end
 function methods:SetMovable(v)if v and self.parent==E.UIParent then E.lastMovable=self end end
 function methods:EnableMouse(v)self.mouse=v end
 function methods:StartMoving()assert(self.mouse);self.moving=true end
 function methods:StopMovingOrSizing()self.moving=false end
 function methods:GetLeft()return 480 end;function methods:GetTop()return 810 end
 function methods:SetFormattedText(fmt,...)self:SetText(string.format(fmt,...)) end
 function methods:SetValue(v)self.val=v end
 function methods:SetText(s)
    if self.kind=='GameTooltip' then self:ClearLines();self.lines=1 end
    self.txt=s or ''
 end
 function methods:GetText()return self.txt end
 function methods:UnregisterAllEvents()end
 function methods:GetStringHeight()return 25 end
 function methods:GetStringWidth()return #self.txt*(self.fontSize or 12)*.5 end
 function methods:SetFrameLevel(n)self.level=n end;function methods:GetFrameLevel()return self.level or 1 end
 function methods:SetScript(k,f)self.scripts[k]=f end;function methods:GetScript(k)return self.scripts[k] end
 function methods:HookScript(k,f)
    local old=self.scripts[k]
    self.scripts[k]=old and function(...)old(...);f(...) end or f
 end
 function methods:SetScale(n)self.scale=n end;function methods:GetScale()return self.scale end
 function methods:GetEffectiveScale()return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
 function methods:Hide()
    self.hidden=true
    if self.kind=='GameTooltip' then self.owner=nil;self:ClearLines() end
 end
 function methods:Show()self.hidden=false end
 function methods:SetShown(v)self.hidden=not v end;function methods:IsShown()return not self.hidden end
 function methods:IsVisible()return not self.hidden and (not self.parent or self.parent:IsVisible()) end
 function methods:GetVerticalScroll()return 0 end;function methods:HasFocus()return false end
 function methods:HasScript()return true end
 E.CreateFrame=frame;E.UIParent=frame('Frame');E.UIParent:SetSize(1920,1080)
 E.GameTooltip=frame('GameTooltip',nil,E.UIParent);E.tinsert=table.insert;E.UISpecialFrames={};E.unpack=table.unpack;E.date=os.date
 A.db.ui.layout=2;A.db.ui.position={'TOPLEFT','BOTTOMLEFT',200,-800}
 A.Help='Test'
 A.Instances={{name='UBRS',size=10,bosses={'General Drakkisath'}}}
 for _,file in ipairs({'Theme','BuffAlert','ToolsUI','UI'}) do assert(loadfile('RedoubtRaidTool/'..file..'.lua','t',E))('RRT',A) end
 local U=A.UI;U.Create()
 if initOnly then return frames end
 U.frame:Hide();U.LootWarning('Group Loot')
 local banner=U.lootWarning
 assert(banner:IsVisible() and banner.mouse==false and banner.method.txt:find('Group Loot'))
 U.LootWarning('Round Robin');assert(banner==U.lootWarning and banner.method.txt:find('Round Robin'))
 U.LootWarning(nil);assert(not banner:IsVisible());U.frame:Show()
 assert(U.frame.w==1664 and U.frame.h==1000 and U.logo.w==136 and U.logo.h==136)
 assert(U.nav.Raid.w==224 and U.nav.Raid.h==68 and U.startButton.w==388 and U.startButton.h==50)
 assert(U.header.h==110 and A.db.ui.layout==3 and A.db.ui.position==nil)
 for _,tab in ipairs({'Raid','Guild','Loot','History','Consumables','Tools','Settings','Export','Import'}) do
  assert(U.pages[tab] and U.nav[tab],tab);U.Show(tab);assert(U.pages[tab]:IsVisible(),tab)
 end
 local d=A.Data()
 local old=d.rules;local rules=A.Rules.Defaults()
 rules.gpFactors.libram=.25;rules.gpFactors.totem=.4
 U.RefreshPointSettings(true,rules)
 local p=U.pointSettings
 assert(p.gp.libram and not p.gp.totem and p.gp.libram:GetText()=='' and p.status:GetText():find('Totem 0.4',1,true))
 assert(not p.dirty and d.rules==old)
 rules.gpFactors.totem=.25;U.RefreshPointSettings(true,rules)
 assert(tonumber(p.gp.libram:GetText())==.25);U.RefreshPointSettings(true)
 d.players.Departed={name='Departed',ep=0,gp=50,rank='Member'}
 A.Sync.Dirty(d);A.Sync.Commit(d)
 A.guildComplete=true;A.Safe=function(fn)fn();return true end
 U.Show('Guild');U.accountView='unlinked';U.RefreshGuild()
 local first=U.guildRows[1]
 local dir=A.MainDirectory
 dir.rx={};U.RefreshGuild();assert(first.data.rank=='Unverified' and not first.manage:IsShown())
 dir.rx=nil;U.RefreshGuild();assert(first.manage:IsShown() and first.data.key=='Departed')
 first.manage.scripts.OnClick()
 assert(U.dialog.note.txt:find('Account ID: Departed') and U.dialog.confirm.caption.txt=='Remove')
 U.dialog.cancel.scripts.OnClick();assert(d.players.Departed)
 U.Show('Settings')
 local p=U.pointSettings
 assert(p.attendanceEP:GetText()=='10' and p.referenceGP:GetText()=='100')
 local bottom=0
 for _,edit in ipairs(p.fields) do
    local f=edit:GetParent();bottom=math.max(bottom,-f.point[#f.point]+f.h)
 end
 assert(bottom < -p.status.point[#p.status.point],'settings overlap')
 assert(p.onyxiaGP:GetText()=='30' and p.osFactor:GetText()=='0.25')
 U.Show('Consumables')
 local page=U.pages.Consumables
 local original=A.Buffs.Profile
 A.Buffs.Profile=function()return {spec=73,role='TANK'} end
 E.GetItemCount=function()return 0 end
 page.scripts.OnShow()
 assert(page.spec[1]=='Protection' and #page.plan.rows==13 and page.plan.missing==13)
 assert(loadfile('tests/consumes110.lua'))()(A,page,frames)
 E.GetItemCount=function()return 10 end
 page.scripts.OnEvent(nil,'BAG_UPDATE_DELAYED');page.scripts.OnUpdate()
 assert(page.plan.ready==13 and #page.plan.rows==13 and page.plan.missing==0)
 A.Buffs.Profile=original
 U.LootWarning('Group Loot');U.MainWarning('Two Names, Third Name',true)
 assert(U.mainWarning.point[2]==U.lootWarning and U.mainWarning.mouse==false)
 U.MainWarning(nil);U.LootWarning(nil)
 page.moveIcons.scripts.OnClick()
 local preview=E.lastMovable
 assert(preview.h==32 and preview.w==134 and preview.mouse)
 page.iconSize.scripts.OnValueChanged(nil,48)
 assert(preview.h==48 and preview.w==198)
 preview.scripts.OnDragStart(preview);preview.scripts.OnDragStop(preview)
 page.scripts.OnHide(page)
 assert(not preview.mouse and not preview:IsShown())
 A.BuffAlert.ShowMissing({{icon=1},{icon=2}})
 assert(preview.w==98 and preview.point[4]==480 and preview.point[5]==-270)
 page.resetIcons.scripts.OnClick()
 assert(preview.w==66 and preview.point[4]==0 and preview.point[5]==0)
 A.BuffAlert.Hide()
 local row={value=frame('FontString'),bar=frame('StatusBar')}
 E.UnitPower=function() return 4500 end;E.UnitPowerMax=function() return 6000 end
 assert(A.Monitor.PaintMana(row,{unit='raid2'})==75 and row.value.txt=='75%' and row.bar.val==75)
 local opaque={}
 E.issecretvalue=function(x)return x==opaque end
 E.UnitPower=function()return opaque end;E.CurveConstants={ScaleTo100={}}
 E.UnitPowerPercent=function(u,t,raw,curve)
    assert(u=='raid2' and t==0 and raw==false and curve==E.CurveConstants.ScaleTo100);return 60
 end
 A.Monitor.PaintMana(row,{unit='raid2'});assert(row.value.txt=='60%' and row.bar.val==60)
 E.UnitPowerPercent=nil;A.Monitor.PaintMana(row,{unit='raid2'});assert(row.value.txt=='—')
 A.Monitor.PaintMana(row,{dead=true});assert(row.value.txt=='Dead')
 print('PASS: icon size, preview, move, lock, reset and public/restricted mana')
 U.Show('History');assert(U.historyGroupTotal==1 and U.historyEventTotal==18)
 U.ToggleHistoryGroup(rid);assert(U.historyTotal==19)
 U.historySearch:SetText('On-time attendance');U.RefreshHistory();assert(U.historyEventTotal==18)
 local row=U.dropRows[1]
 local function x(f)return assert(f.point[#f.point-1]) end
 assert(row.startLoot.caption:GetText()=='Start bidding' and row.bank.caption:GetText()=='Guild Bank' and row.disenchant.caption:GetText()=='Disenchant')
 assert(x(row.startLoot)+row.startLoot.w<=x(row.disenchant) and x(row.disenchant)+row.disenchant.w<=x(row.bank))
 local card=U.lootTabPanel.card
 local offer={id='test',scope=A.Group.CurrentScope(),r={{'Alpha','A',1,'main',2},{'Beta','B',5,'main',2}},os={Beta=true},
    s='bidding',i='item:16868',w='',e=A.Compat.Now()+10,owner=A.Compat.Actor(),price='75 GP MS / 19 GP OS'}
 A.Group.offers.test=offer
 U.RefreshLootView(card,offer)
 assert(card.join:IsShown() and card.offspec:IsShown() and x(card.join)+card.join.w<=x(card.offspec))
 assert(card.join.caption.txt=='Main Spec (75 GP)' and card.offspec.caption.txt=='Offspec (19 GP)')
 for _,price in ipairs({0,100000000}) do
    offer.price=price..' GP MS / '..price..' GP OS'
    U.RefreshLootView(card,offer)
    assert(card.join:IsShown() and card.join.caption.txt=='Main Spec ('..price..' GP)')
    assert(card.offspec:IsShown() and card.offspec.caption.txt=='Offspec ('..price..' GP)')
    for _,button in ipairs({card.join,card.offspec}) do
        assert(button.caption:GetStringWidth()<=button.caption.w,'bid caption clipped')
    end
 end
 assert(x(card.cancel)+card.cancel.w<=x(card.withdraw) and x(card.withdraw)+card.withdraw.w<=x(card.join))
 offer.price='75 GP MS / 19 GP OS'
 local cells=card.rows[2].cells
 assert(#cells==4 and cells[1].txt=='Beta' and cells[2].txt=='B' and cells[4].txt=='5')
 assert(card.rows[1].cells[3].txt:find('Main Spec') and card.rows[2].cells[3].txt:find('Offspec'))
 assert(card.count.txt:find('1 MS  /  1 OS'))
 offer.s='awarded';offer.w='Beta';offer.gp=19
 U.RefreshLootView(card,offer)
 assert(not card.offspec:IsShown() and card.rows[2].winnerBadge:IsShown() and card.cost.txt=='19 GP' and card.bidType.txt=='Offspec')
 assert(cells[4].txt=='5' and x(cells[4])+cells[4].w<=x(card.rows[2].winnerBadge),'Winner overlaps Priority')
 assert(A.ToolsUI.panels.audit and A.ToolsUI.panels.invite and U.lootSlider)
 U.Show('Guild')
 local count=A.Model.AccountRows
 A.Model.AccountRows=function()error('scroll rebuilt guild accounts')end
 U.ScrollGuild(1)
 A.Model.AccountRows=count
 U.Show('Loot')
 local awards=A.Drops.AwardHistory
 A.Drops.AwardHistory=function()error('scroll rebuilt loot archive')end
 U.lootSlider.scripts.OnValueChanged(U.lootSlider,1)
 A.Drops.AwardHistory=awards
 print('PASS: original shell, 9 pages including Tools; earned attendance EP visible, no summary')
end
