-- Simulate frame creation, navigation and history rendering, not GPU rendering.
return function(A,rid)
 local E=A.env
 local methods={}
 local noop=function()end
 local mt={__index=function(_,k)
  if methods[k] then return methods[k] end
  if k:match('^Disable') or k:match('^Set') or k:match('^Register') or k:match('^Enable') or k:match('^Clear') or k:match('^Update') or k:match('^Highlight') then return noop end
 end}
 local function frame(kind,name,parent)
  local f=setmetatable({kind=kind,parent=parent,scripts={},w=0,h=0,txt='',scale=1},mt)
  if name then E[name]=f end;return f
 end
 function methods:CreateTexture()return frame('Texture',nil,self) end
 methods.CreateFontString=methods.CreateTexture
 function methods:GetParent()return self.parent end
 function methods:SetFont(face,size)self.fontSize=size;return true end
 function methods:SetSize(w,h)assert(w>0 and h>0);self.w=w;self.h=h end
 function methods:SetWidth(w)self.w=w end;function methods:SetHeight(h)self.h=h end
 function methods:GetWidth()return self.w end;function methods:GetHeight()return self.h end
 function methods:SetPoint(...)self.point={...} end;function methods:GetPoint()return table.unpack(self.point or {}) end
 function methods:SetText(s)self.txt=s or '' end;function methods:GetText()return self.txt end
 function methods:GetStringWidth()return #self.txt*(self.fontSize or 12)*.5 end
 function methods:SetFrameLevel(n)self.level=n end;function methods:GetFrameLevel()return self.level or 1 end
 function methods:SetScript(k,f)self.scripts[k]=f end;function methods:GetScript(k)return self.scripts[k] end
 function methods:SetScale(n)self.scale=n end;function methods:GetScale()return self.scale end
 function methods:GetEffectiveScale()return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
 function methods:Hide()self.hidden=true end;function methods:Show()self.hidden=false end
 function methods:SetShown(v)self.hidden=not v end;function methods:IsShown()return not self.hidden end
 function methods:IsVisible()return not self.hidden and (not self.parent or self.parent:IsVisible()) end
 function methods:GetVerticalScroll()return 0 end;function methods:HasFocus()return false end
 function methods:HasScript()return true end
 E.CreateFrame=frame;E.UIParent=frame('Frame');E.UIParent:SetSize(1920,1080)
 E.GameTooltip={IsOwned=function()return false end,Hide=noop};E.tinsert=table.insert;E.UISpecialFrames={};E.unpack=table.unpack;E.date=os.date
 A.db.ui.layout=2;A.db.ui.position={'TOPLEFT','BOTTOMLEFT',200,-800}
 A.Help='Test'
 A.Instances={{name='UBRS',size=10,bosses={'General Drakkisath'}}}
 for _,file in ipairs({'Theme','BuffAlert','ToolsUI','UI'}) do assert(loadfile('RedoubtRaidTool/'..file..'.lua','t',E))('RRT',A) end
 local U=A.UI;U.Create()
 assert(U.frame.w==1664 and U.frame.h==1000 and U.logo.w==136 and U.logo.h==136)
 assert(U.nav.Raid.w==224 and U.nav.Raid.h==68 and U.startButton.w==388 and U.startButton.h==50)
 assert(U.header.h==110 and A.db.ui.layout==3 and A.db.ui.position==nil)
 for _,tab in ipairs({'Raid','Guild','Loot','History','Consumables','Tools','Settings','Export','Import'}) do
  assert(U.pages[tab] and U.nav[tab],tab);U.Show(tab);assert(U.pages[tab]:IsVisible(),tab)
 end
 U.Show('Settings')
 local p=U.pointSettings
 assert(p.attendanceEP:GetText()=='10' and p.referenceGP:GetText()=='100')
 local bottom=0
 for _,edit in ipairs(p.fields) do
    local f=edit:GetParent();bottom=math.max(bottom,-f.point[#f.point]+f.h)
 end
 assert(bottom < -p.status.point[#p.status.point],'settings overlap')
 U.Show('History');assert(U.historyGroupTotal==1 and U.historyEventTotal==18)
 U.ToggleHistoryGroup(rid);assert(U.historyTotal==19)
 U.historySearch:SetText('On-time attendance');U.RefreshHistory();assert(U.historyEventTotal==18)
 local row=U.dropRows[1]
 local function x(f)return assert(f.point[#f.point-1]) end
 assert(row.startLoot.caption:GetText()=='Start bidding' and row.bank.caption:GetText()=='Guild Bank' and row.disenchant.caption:GetText()=='Disenchant')
 assert(x(row.startLoot)+row.startLoot.w<=x(row.disenchant) and x(row.disenchant)+row.disenchant.w<=x(row.bank))
 assert(A.ToolsUI.panels.audit and A.ToolsUI.panels.invite and U.lootSlider)
 print('PASS: original shell, 9 pages including Tools; earned attendance EP visible, no summary')
end
