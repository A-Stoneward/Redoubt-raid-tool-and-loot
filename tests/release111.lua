-- texlua tests/raid20.lua release111
-- Use real buttons on the Master Looter and on a Hunter. Simulate only the
-- game, including the raid-chat echo observed by every player in the group.
return function(a,chars,names,main,rid,clock,ticks,wait,all,chat,make,link)
 local d,L,hunter=a.Data(),a.Loot,chars[2]
 local function click(button)
    assert(button:IsVisible() and button:IsEnabled(),'inactive '..(button.caption and button.caption.txt or 'row'))
    button.scripts.OnClick(button,'LeftButton')
 end
 local function mount(c)
    local frames=assert(loadfile('tests/ui96.lua'))()(c,rid,true)
    c.Safe=function(fn)
        fn()
        if c.Sync.dirty then c.Sync.Commit(c.Data()) end
        c.UI.Refresh()
        return true
    end
    c.UI.Show('Raid')
    return c.UI.lootTabPanel.card,frames
 end
 local function hidden(...)
    for i=1,select('#',...) do
        local f=select(i,...)
        assert(not f:IsVisible(),(f.caption and f.caption.txt or f.kind)..' should be hidden')
    end
 end
 local function winnerCount(c)
    local n=0
    for _,row in ipairs(c.rows) do if row.winnerBadge:IsVisible() then n=n+1 end end
    return n
 end
 local function announcements()
    local n=0
    for _,msg in ipairs(chat) do if msg[2]:find('Winner:',1,true) then n=n+1 end end
    return n
 end
 local function awardLines(c)
    local n=0
    for _,msg in ipairs(c.msgs) do if msg:find('Loot award:',1,true) then n=n+1 end end
    return n
 end
 local function send(i,message,button)
    if button then
        local before=#chat
        click(button)
        local m=chat[#chat]
        assert(#chat==before+1 and m[1]==i and m[2]==message and m[3]=='RAID')
    end
    for j=1,20 do chars[j].Loot.Bid(message,names[i]) end
 end

 -- Same bow for everyone, different prices. Ensure the viewer and the
 -- prospective recipient are priced independently, including over the wire.
 local bow='|cffa335ee|Hitem:200:0:0:0|h[Simulation Bow]|h|r'
 local current=bow
 for _,c in ipairs(chars) do
    local e=c.env
    local armor=e.GetItemInfo
    e.GetItemInfo=function(ref)
        if c.Compat.Item(ref)=='item:200' then return 'Simulation Bow',bow,4,100,60,'Weapon','Bows',1,'INVTYPE_RANGED',9,0,2,2 end
        return armor(ref)
    end
    e.UnitClass=function(u)
        if e.UnitFullName(u)==names[2] then return 'Hunter','HUNTER',3 end
        return 'Warrior','WARRIOR',1
    end
 end
 a.env.C_Container.GetContainerItemInfo=function(b,slot)
    if b==0 and slot==1 then return {stackCount=1,hyperlink=current,isLocked=false} end
 end
 for i,ep in ipairs({10,20,40,800}) do
    a.Model.MainPoints(d,main[i],'ep',ep,'Priority',names[1],clock());a.Sync.Commit(d)
 end
 wait('priorities',function()return all(function(c)return c.Data().players[main[4]].ep==800 end)end)
 local ml,frames=mount(a)
 local member=mount(hunter)
 local U=a.UI
 local function start(n,drop)
    a.env.C_Item.GetItemGUID=function()return 'Item-1-ABC'..n end
    local s=L.Start(current,0,1,drop)
    wait('offer '..n,function()return all(function(c,i)
        local o=c.Group.ActiveOffer()
        if i>20 then return not o end
        return o and o.sid==s.id
    end)end,8)
    assert(ml:IsVisible() and member:IsVisible() and ml.cancel:IsVisible())
    hidden(member.cancel,member.reassign,member.confirm,member.bank,member.disenchant,member.undo)
    return s
 end
 local function close(s)
    ticks(math.max(0,s.endsAt-clock()+.2))
    s=d.lootSessions[s.id];L.Finish(s)
    wait('close '..s.status,function()
        local o=member.offer
        return o and o.sid==s.id and o.s==s.status
    end,10)
    hidden(member.join,member.offspec,member.withdraw,member.cancel,member.confirm,member.reassign,member.bank,member.disenchant,member.undo)
    return s
 end
 local s=start(1)
 hidden(U.startButton,U.bossPanel,U.attendancePanel)
 assert(U.lootTabPanel.w>a.Skin.layout.contentWidth)
 assert(ml.left.w+ml.right.w+12==U.lootTabPanel.w)
 for _,tab in ipairs({U.standingsTab,U.dropTab,U.buffTab}) do
    click(tab)
    assert(U.startButton:IsVisible() and U.bossPanel:IsVisible() and U.attendancePanel:IsVisible())
    click(U.lootTab)
    hidden(U.startButton,U.bossPanel,U.attendancePanel)
 end
 local function prices(p,ms,os)
    assert(p.join.caption.txt=='Main Spec ('..ms..' GP)' and p.offspec.caption.txt=='Offspec ('..os..' GP)',
        p.join.caption.txt..' / '..p.offspec.caption.txt)
 end
 assert(ml.join:IsVisible() and ml.offspec:IsVisible() and member.join:IsVisible() and member.offspec:IsVisible())
 prices(ml,20,5);prices(member,200,50)
 local tip=ml.itemTip
 assert(tip~=a.env.GameTooltip and tip:IsVisible() and a.Compat.Item(tip.link)=='item:200')
 wait('full item link',function()return member.offer.ref=='item:200:0:0:0' end,5)
 assert(member.itemTip.link:find('item:200:0:0:0',1,true))
 assert(ml.icon:IsVisible() and ml.item.txt=='Simulation Bow')
 -- Inspect actual labels too: orphaned static headings would survive a check of the card fields alone.
 local headings={}
 for _,f in ipairs(frames) do
    if f.txt~='' and f:IsVisible() then
        local parent=f.parent
        while parent and parent~=ml.left and parent~=ml.right do parent=parent.parent end
        if parent==ml.left then assert(f==ml.item,'unexpected item panel label: '..f.txt) end
        if parent==ml.right and (f.txt=='Character' or f.txt=='Main' or f.txt=='Bid' or f.txt=='Priority' or f.txt=='Rank') then
            local cell=ml.rows[1].cells[#headings+1]
            assert(cell and cell.point[2]==f.point[2] and cell.w==f.w,'header mismatch: '..f.txt)
            headings[#headings+1]=f.txt
        end
    end
 end
 assert(table.concat(headings,',')=='Character,Main,Bid,Priority')
 local remaining=ml.timer.txt
 ticks(1.4)
 assert(remaining~=ml.timer.txt and ml.progress:IsVisible())
 local function fits()
    local slot=ml.tipSlot
    assert(tip:IsVisible() and tip.owner==slot and tip:GetScale()>0)
    local function centered(f,parent)
        local from,to,anchor,x,y=f:GetPoint()
        assert(from=='CENTER' and (to or f.parent)==parent and (anchor or from)=='CENTER' and (x or 0)==0 and (y or 0)==0)
    end
    local from,parent,anchor,x,y=slot:GetPoint()
    assert(from=='TOPLEFT' and parent==ml.left and anchor=='TOPLEFT' and x==21 and y==-105)
    assert(slot.w==410 and slot.h==586)
    centered(tip,slot)
    assert(tip.w*tip:GetEffectiveScale()<=slot.w*slot:GetEffectiveScale()+.01)
    assert(tip.h*tip:GetEffectiveScale()<=slot.h*slot:GetEffectiveScale()+.01)
 end
 fits()
 -- Late item data can increase the height without changing the item link.
 for _,height in ipairs({900,255}) do
    tip:SetSize(295,height)
    tip.scripts.OnSizeChanged(tip,tip.w,tip.h)
    fits()
 end
 assert(tip:GetScale()>=1)
 send(2,'os',member.offspec)
 assert(member.withdraw:IsVisible() and member.bidType.txt=='Offspec' and member.cost.txt=='50 GP')
 assert(member.action.txt=='Your bid' and member.recipient.txt==names[2])
 send(2,'-',member.withdraw)
 assert(not s.bids[names[2]] and #member.offer.r==0)
 send(2,'+',member.join)
 send(3,'+');send(4,'os')
 assert(ml.count.txt:find('2 MS  /  1 OS',1,true) and member.cost.txt=='200 GP')
 for i,j in ipairs({3,2,4}) do
    assert(ml.rows[i].character==names[j] and member.rows[i].character==names[j])
    assert(#ml.rows[i].cells==4 and #member.rows[i].cells==4 and ml.rows[i].cells[1].txt==names[j])
 end
 -- Scroll an actual roster past the last visible row, then shrink it.
 for i=5,18 do send(i,'+') end
 ml.right.scripts.OnMouseWheel(ml.right,-10)
 assert(ml.offset>0 and ml.rows[#ml.rows].character==names[4])
 assert(tip:IsVisible() and a.Compat.Item(tip.link)=='item:200')
 for i=5,18 do send(i,'-') end
 assert(ml.offset==0)
 s=close(s)
 assert(s.choice.character==names[3] and ml.cost.txt=='20 GP')
 hidden(member.rows[1].pick);assert(ml.bank:IsVisible() and ml.disenchant:IsVisible())
 assert(not pcall(L.Assign,s,names[4]),'OS cannot override MS')
 click(ml.rows[2].pick)
 assert(s.choice.character==names[2] and ml.cost.txt=='200 GP' and ml.bidType.txt=='Main Spec')
 assert(ml.rows[2].mark:IsVisible() and not ml.rows[1].mark:IsVisible())
 assert(ml.recipient.txt:find(names[2],1,true) and ml.recipient.txt:find(main[2],1,true))
 wait('selection only',function()return member.offer.selected==names[2] end,5)
 assert(member.recipient.txt:find(names[2],1,true) and member.cost.txt=='200 GP')
 assert(not pcall(hunter.Group.WithdrawBid,member.offer),'withdrawal after close')
 prices(ml,20,5)
 assert(not s.eventID and not s.winner and not s.gp and announcements()==0)
 assert(winnerCount(ml)==0 and winnerCount(member)==0)
 assert(all(function(c)
    local db=c.Data()
    return db.players[main[2]].gp==50 and db.players[main[3]].gp==50 and #c.Drops.AwardHistory(db)==0 and awardLines(c)==0
 end))
 assert(ml.confirm.caption.txt=='Confirm award')
 click(ml.confirm)
 assert(s.eventID and s.gp==200 and not L.Confirm(s) and announcements()==1)
 wait('single award',function()return all(function(c)
    local db=c.Data();local receipt=(db.lootSessions or {})[s.id]
    return receipt and receipt.eventID==s.eventID and receipt.winner==names[2] and db.players[main[2]].gp==250
        and db.players[main[3]].gp==50 and #c.Drops.AwardHistory(db)==1 and awardLines(c)==1
 end)end)
 assert(winnerCount(ml)==1 and ml.rows[2].winnerBadge:IsVisible() and winnerCount(member)==1)
 assert(ml.itemTip==tip and tip:IsVisible() and ml.cost.txt=='200 GP')
 prices(ml,20,5);prices(member,200,50)
 U.Show('Loot');click(U.lootRows[1])
 local archive=U.pages.Loot.detail.card
 assert(archive:IsVisible() and archive.cost.txt=='200 GP' and winnerCount(archive)==1)
 assert(archive.source.txt=='Bags' and archive.owner.txt==names[1] and archive.stamp.txt==os.date('%d.%m.%Y  %H:%M',s.startedAt))
 assert(archive.msPrice.txt=='20 GP' and archive.osPrice.txt=='5 GP' and archive.rows[2].cells[5].txt=='Member')
 hidden(archive.undo,archive.confirm,archive.join,archive.withdraw,archive.cancel,archive.reassign)
 U.Show('Raid');click(U.lootTab)
 assert(ml.undo:IsVisible());hidden(ml.confirm,member.undo)
 assert(not pcall(L.Undo,s,' ') and d.players[main[2]].gp==250)
 click(ml.undo);U.dialog.inputs[1]:SetText('Wrong recipient');click(U.dialog.confirm)
 wait('recorded reversal',function()return all(function(c)
    local db=c.Data();local receipt=db.lootSessions[s.id]
    return receipt and receipt.undoEvent and db.players[main[2]].gp==50
 end)end)
 local reversal=false
 for _,e in ipairs(d.ledger) do if e.id==s.undoEvent and e.reason:find('Wrong recipient',1,true) then reversal=true end end
 assert(reversal and announcements()==1)
 hidden(ml.undo,ml.confirm)

 current=link
 a.Drops.Scan()
 wait('drop',function()return all(function(c)local v=c.Data().raids[rid].drops;return v and #v==1 end)end)
 local original=tip.SetHyperlink
 function tip:SetHyperlink(ref)
    original(self,ref)
    if a.Compat.Item(ref)=='item:16868' then
        self.lines=35;self:SetSize(356,640)
    end
 end
 s=start(2,{order=1,unit=1,record=d.raids[rid].drops[1],item='item:16868'})
 assert(not ml.source and not member.source and a.Compat.Item(tip.link)=='item:16868')
 assert(a.Group.OfferSource(ml.offer,s):find('General Drakkisath',1,true))
 wait('remote source',function()
    local source=hunter.Group.OfferSource(member.offer,hunter.Group.SessionForOffer(member.offer))
    return source and source:find('General Drakkisath',1,true)
 end,5)
 prices(ml,75,19);prices(member,75,19)
 fits()
 -- Trigger the real resize-grip handlers, with a second tooltip under the cursor.
 local x,y=1600,125
 a.env.GetCursorPosition=function()return x,y end
 a.env.GameTooltip=a.env.CreateFrame('GameTooltip',nil,a.env.UIParent)
 local grip=U.resizeGrip
 grip.scripts.OnEnter(grip);grip.scripts.OnDragStart(grip)
 assert(a.env.GameTooltip.txt=='Drag to resize' and tip:NumLines()==35 and tip.scale<1)
 local before=U.frame.scale
 x,y=1080,330;grip.scripts.OnUpdate(grip)
 assert(U.frame.scale<before and ml.join:IsVisible());fits()
 x,y=1600,125;grip.scripts.OnDragStop(grip);grip.scripts.OnLeave(grip)
 assert(U.frame.scale==before and not a.env.GameTooltip:IsVisible());fits()
 send(2,'os',member.offspec)
 s=close(s)
 assert(ml.cost.txt=='19 GP' and ml.bidType.txt=='Offspec')
 click(ml.confirm)
 assert(s.gp==19 and d.players[main[2]].gp==69 and announcements()==2)
 wait('OS award',function()return all(function(c)return c.Data().players[main[2]].gp==69 end)end)
 click(U.lootTabPanel.older)
 assert(ml.offer.s=='undone' and a.Compat.Item(tip.link)=='item:200')
 prices(ml,20,5)
 click(U.lootTabPanel.newer)
 assert(ml.offer.sid==s.id and ml.cost.txt=='19 GP' and a.Compat.Item(tip.link)=='item:16868')

 for i,destination in ipairs({'banked','disenchanted'}) do
    s=start(2+i);send(2,i==1 and '+' or 'os',i==1 and member.join or member.offspec);s=close(s);assert(s.choice)
    assert(L.CanDispose(s) and ml.bank:IsVisible() and ml.disenchant:IsVisible())
    click(i==1 and ml.bank or ml.disenchant)
    wait(destination,function()return all(function(c)
        local v=(c.Data().lootSessions or {})[s.id]
        return v and v.status==destination and not v.eventID and c.Data().players[main[2]].gp==69
    end)end)
 end
 s=close(start(5))
 click(ml.reassign);assert(#U.recipientPicker.rows==20)
 for _,b in ipairs(U.recipientPicker.rows) do if b.character==names[5] then click(b);break end end
 assert(s.choice.character==names[5] and ml.cost.txt=='75 GP' and ml.confirm:IsEnabled() and not s.eventID)
 assert(ml.bank:IsVisible() and ml.disenchant:IsVisible())
 click(ml.cancel)
 assert(s.status=='cancelled' and not s.eventID and announcements()==2 and d.players[main[5]].gp==50)
 print('PASS: ML and bidder UI, personal and recipient GP, withdrawal, priority, Confirm, Undo, dispositions and cancellation')
end
