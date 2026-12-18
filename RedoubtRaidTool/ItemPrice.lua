local _,A=...
local T={};A.ItemPrice=T
local C,R=A.Compat,A.Rules
local seen=setmetatable({},{__mode='k'})
local custom=setmetatable({},{__mode='k'})
local function preview(link,offer)
    local _,token=UnitClass('player')
    local class=C.Text(token)
    if not class or not C.ValidClass(class) then return end
    local d=A.Data()
    local quote,factor
    if offer then
        local s=offer.sid and (d.lootSessions or {})[offer.sid]
        if offer.gp~=nil then return 'Redoubt: '..offer.gp..' GP' end
        if not s or not s.prices or s.item~=C.Item(link) then
            -- The group announcement can precede the persistent session.
            local info=C.GPItem(link)
            if info then R.Quote(d,info,class) end -- reject incompatible tier tokens
            return offer.price and ('Redoubt: '..offer.price)
        end
        quote=s.prices.ALL or s.prices[class];factor=s.osFactor
    else
        local info=C.GPItem(link)
        if not info then return end
        quote=R.Quote(d,info,class)
        if quote.rule=='unpriced' then return end
        factor=R.OSFactor(R.Get(d))
    end
    if not quote then return end
    if factor==nil then return 'Redoubt: MS '..quote.cost..' GP' end
    return 'Redoubt: MS '..quote.cost..' GP / OS '..R.BidQuote(quote,factor).cost..' GP'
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
