-- Two clients running Loot.lua, with independent inventories and event ordering.
local function check(mode)
    local tm=1000
    local link='|Hitem:16868:0|h[Armor]|h'
    local wire,results={},{}
    local function client(name,other,officer)
        local bags,slots,target={},{},{}
        local d={lootSessions={}}
        local C={Now=function()return tm end,NameKey=string.lower,FullNameKey=string.lower,
            Text=function(v)return type(v)=='string' and v end,IsForever=function()return false end,
            Identity=function()return other end,Actor=function()return name end,Item=function()return 'item:16868' end}
        local A={db=d,Compat=C,Data=function()return d end,Access={Require=function()end,CanEdit=function()return officer end},
            ItemPrice={Init=function()end},Print=error,Group={PublishDelivered=function(rows)
                local batch={};for _,s in ipairs(rows) do batch[#batch+1]=s.id end
                results[#results+1]=batch
            end}}
        local E=setmetatable({unpack=table.unpack or unpack,ERR_TRADE_COMPLETE='complete',ERR_TRADE_CANCELLED='cancel',
            C_Container={GetContainerNumSlots=function(b)return b==0 and 4 or 0 end,
                GetContainerItemInfo=function(_,i)if bags[i] then return {stackCount=1,hyperlink=link} end end},
            C_Item={GetItemGUID=function(i)return bags[i] end},ItemLocation={CreateFromBagAndSlot=function(_,_,i)return i end},
            GetTradePlayerItemLink=function(i)return slots[i] end,GetTradeTargetItemLink=function(i)return target[i] end,
            GetTradePlayerItemInfo=function()return 'Armor',1,1 end,
            SendAddonMessage=function(prefix,msg,ch,to)assert(prefix=='RRTrade1' and ch=='WHISPER' and to==other)
                wire[#wire+1]={from=name,msg=msg} end,
            CreateFrame=function()return {RegisterEvent=function()end,SetScript=function(t,k,v)t[k]=v end}end},{__index=_G})
        E._G=E;assert(loadfile('RedoubtRaidTool/Loot.lua','t',E))('RR',A)
        local L=A.Loot;L.Init()
        return {bags=bags,slots=slots,target=target,d=d,L=L,fire=function(event,...)L.frame:OnEvent(event,...)end}
    end
    local ml=client('Master','Winner',true)
    local rx=client('Winner','Master',false)
    local function award(i)
        local s={id=i,owner='Master',winner='Winner',guid='g'..i,eventID=i,status='awarded',item='item:16868',link=link}
        ml.d.lootSessions[i]=s;ml.bags[i]=s.guid;return s
    end
    local a,b=award(1),award(2)
    ml.fire('TRADE_SHOW');rx.fire('TRADE_SHOW')
    ml.slots[1]=link;rx.target[1]=link
    if mode=='batch' then ml.slots[2]=link;rx.target[2]=link end
    ml.fire('TRADE_ACCEPT_UPDATE',1,1);rx.fire('TRADE_ACCEPT_UPDATE',1,1)
    tm=tm+18;ml.fire('TRADE_CLOSED');rx.fire('TRADE_CLOSED')
    local result=mode=='cancel' and 'cancel' or 'complete'
    ml.fire('UI_INFO_MESSAGE',1,result);rx.fire('UI_INFO_MESSAGE',1,result)
    rx.bags[1]='g1';rx.fire('BAG_UPDATE_DELAYED')
    if mode=='receipt' then
        -- A second window opens before the sender sees its bag update.
        ml.fire('TRADE_SHOW');ml.bags[1]=nil;tm=tm+3;ml.fire('BAG_UPDATE_DELAYED')
        for _,pkt in ipairs(wire) do
            if pkt.from=='Master' then rx.fire('CHAT_MSG_ADDON','RRTrade1',pkt.msg,'WHISPER','Master') end
        end
        local reply=assert(wire[#wire].from=='Winner' and wire[#wire].msg)
        ml.fire('CHAT_MSG_ADDON','RRTrade1',reply,'WHISPER','Other');assert(not a.deliveredAt)
        ml.fire('CHAT_MSG_ADDON','RRTrade1',reply,'WHISPER','Winner')
        ml.fire('CHAT_MSG_ADDON','RRTrade1',reply,'WHISPER','Winner')
    else
        if mode=='batch' then ml.bags[2]=nil end
        tm=tm+15;ml.bags[1]=nil;ml.fire('BAG_UPDATE_DELAYED')
    end
    assert((a.deliveredAt~=nil)==(mode~='cancel'),mode)
    assert((b.deliveredAt~=nil)==(mode=='batch'),mode)
    assert(#results==(mode=='cancel' and 0 or 1),mode)
    if mode=='batch' then assert(#results[1]==2) end
end
for _,mode in ipairs({'manual','batch','cancel','receipt'}) do check(mode);print('PASS '..mode) end
