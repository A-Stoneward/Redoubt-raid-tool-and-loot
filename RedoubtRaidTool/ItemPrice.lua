local _,A=...
local T={};A.ItemPrice=T
local C,R=A.Compat,A.Rules
local seen=setmetatable({},{__mode='k'})
local custom=setmetatable({},{__mode='k'})
local function playerClass()
    local name,token,id=UnitClass('player')
    return C.ClassToken(token,name,id)
end
-- The viewer's two prices stay fixed even after an award to another class.
-- Never use the winner's GP or today's rules as a personal quote.
function T.SessionCosts(offer,class)
    if class==nil then class=playerClass() end
    if not offer or not C.ValidClass(class) then return end
    local s=A.Group.SessionForOffer(offer)
    if s and s.prices then
        local q=s.prices.ALL or s.prices[class]
        if q then return q.cost,s.osFactor~=nil and R.BidQuote(q,s.originalOS or s.osFactor).cost or nil end
        return
    end
    return R.AnnouncedCosts(offer.i,class,offer.price)
end
local function preview(link,offer)
    local class=playerClass()
    if not class then return end
    local ms,os
    if offer then
        if offer.gp~=nil then return 'Redoubt: '..offer.gp..' GP' end
        if not offer.i then offer={sid=offer.sid,i=C.Item(link),price=offer.price} end
        ms,os=T.SessionCosts(offer,class)
    else
        local info=C.GPItem(link)
        if not info then return end
        local d=A.Data()
        local quote=R.Quote(d,info,class)
        if quote.rule=='unpriced' then return end
        ms,os=quote.cost,R.BidQuote(quote,R.OSFactor(R.Get(d))).cost
    end
    if ms then return 'Redoubt: MS '..ms..' GP'..(os and ' / OS '..os..' GP' or '') end
end
local function append(tip,line)
    if not line then return end
    tip:AddLine(line,1,.82,.3,true)
    seen[tip]=tip.NumLines and tip:NumLines() or true
end
local function read(tip)
    if not A.db or custom[tip] or seen[tip] or not tip.GetItem then return end
    local _,link=tip:GetItem()
    if C.Text(link) then append(tip,preview(link)) end
end
local function post(tip)
    if tip==GameTooltip or tip==ItemRefTooltip then pcall(read,tip) end
end
-- Explicit loot UI: never mix a current estimate with an actual historic award.
function T.Hyperlink(tip,link,offer)
    custom[tip]=true
    local ok=pcall(tip.SetHyperlink,tip,link)
    custom[tip]=nil
    if not ok then return end
    seen[tip]=true
    if offer then
        local valid,line=pcall(preview,link,offer)
        if valid then append(tip,line) end
    end
    return true
end
-- Private hover tooltips do not receive the game's item post-call. Opt in
-- only for current items, never for a historical award or a spell link.
function T.PreviewHyperlink(tip,link)
    if not T.Hyperlink(tip,link) then return end
    if tip:NumLines()>0 and C.Item(link) then
        local ok,line=pcall(preview,link)
        if ok then append(tip,line) end
    end
    return true
end
function T.Pending(tip,s)
    local line='Redoubt: '..C.CharacterLabel(s.winner)..' / '..s.gp..' GP / pending trade'
    local n=seen[tip]
    local label=type(n)=='number' and tip.GetName and tip:GetName() and _G[tip:GetName()..'TextLeft'..n]
    if label and label.SetText then label:SetText(line) else append(tip,line) end
    tip:Show()
end
function T.Init()
    local modern=TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    local registered=modern and pcall(TooltipDataProcessor.AddTooltipPostCall,Enum.TooltipDataType.Item,post)
    for _,tip in pairs({GameTooltip,ItemRefTooltip}) do
        if tip.HookScript then
            pcall(tip.HookScript,tip,'OnTooltipCleared',function(t) seen[t]=nil end)
            if not registered then pcall(tip.HookScript,tip,'OnTooltipSetItem',post) end
        end
    end
end
