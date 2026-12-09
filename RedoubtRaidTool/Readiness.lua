local _,A=...
-- Pre-raid readiness: anyone in the group asks, every client with 0.9.4+
-- answers with its own durability, free bag slots and consumable supply.
-- Display only: answers are never saved or used for EP/GP.
local R={prefix='RRT_RDY1',results={}};A.Readiness=R
local C,O=A.Compat,A.OfficerTools
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end;return v end
local function call(fn,...) if not fn then return end;local ok,a,b,c=pcall(fn,...);if ok then return readable(a),readable(b),readable(c) end end
local function channel()
    if call(IsInRaid) then return 'RAID' end
    if call(IsInGroup) then return 'PARTY' end
end
local function send(message)
    local ch=channel();if not ch or not R.registered then return false end
    local fn=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    return fn and pcall(fn,R.prefix,message,ch) or false
end
local function durability()
    local low,broken,known=100,0,false
    for slot=1,18 do
        local cur,max=call(GetInventoryItemDurability,slot)
        if type(cur)=='number' and type(max)=='number' and max>0 then
            known=true;local p=math.floor(cur/max*100)
            if p<low then low=p end;if cur==0 then broken=broken+1 end
        end
    end
    return known and low or -1,broken
end
local function freeSlots()
    local free=0
    local num=C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    for bag=0,(NUM_BAG_SLOTS or 4) do
        local n,family=call(num,bag)
        if type(n)=='number' and (family==nil or family==0) then free=free+n end
    end
    return free
end
-- This character's consumable rules from the Consumables page, by talent spec.
local function ownSpec()
    local D=A.Consumables;if not D or not D.classes then return end
    local _,token=call(UnitClass,'player');token=C.Text(token);if not token then return end
    local api=C_SpecializationInfo
    local index=call(api and api.GetSpecialization or GetSpecialization)
    local id=index and call(api and api.GetSpecializationInfo or GetSpecializationInfo,index)
    local role=C.Text(call(UnitGroupRolesAssigned,'player'))
    for _,cls in ipairs(D.classes) do
        if cls[1]:upper()==token then
            if type(id)=='number' then
                local matches={}
                for i=2,#cls do if cls[i][2]==id then matches[#matches+1]=cls[i] end end
                if #matches==1 then return matches[1] end
                if #matches>1 then for _,sp in ipairs(matches) do
                    local tank=sp[3]=='Tank' or sp[3]=='TankPal'
                    if (role=='TANK')==tank then return sp end
                end end
            end
            if #cls==2 then return cls[2] end
            return
        end
    end
end
-- 'ready' / 'partial' / 'missing' / 'unknown', plus flask and food counts.
local function supply()
    local D=A.Consumables;local sp=ownSpec()
    if not D or not sp then return 'unknown',-1,-1 end
    local zone=C.Text(call(GetRealZoneText))
    local staff;if sp and A.Compat.PlayerHasStaff then local _,t=call(UnitClass,'player');if t=='MAGE' then staff=C.PlayerHasStaff() end end
    local ok,state,rows=pcall(D.BagReadiness,sp,zone,staff,C.BagCount)
    if not ok then return 'unknown',-1,-1 end
    local flask,food=-1,-1
    for i,key in ipairs(D.keys) do
        local r=rows and rows[i]
        if r and key=='flask' then flask=r.have end
        if r and key=='food' then food=r.have end
    end
    return state or 'unknown',flask,food
end
function R.Own()
    local low,broken=durability()
    local state,flask,food=supply()
    return {version=A.version,durability=low,broken=broken,free=freeSlots(),supply=state,flask=flask,food=food}
end
local function encode(nonce,r)
    return ('A;%s;%s;%d;%d;%d;%s;%d;%d'):format(nonce,r.version,r.durability,r.broken,r.free,r.supply,r.flask,r.food)
end
function R.Request()
    R.nonce=tostring(math.random(100000,999999));R.results={};R.askedAt=C.Now()
    R.results[C.FullNameKey(C.Actor())]=R.Own();R.results[C.FullNameKey(C.Actor())].name=C.Actor()
    if not send('Q;'..R.nonce) then A.Print('Readiness: join a group first. Showing only your own character.') end
    return R.nonce
end
local function member(sender)
    local rows={}
    for _,unit in ipairs(A.Monitor.Units()) do rows[#rows+1]={name=C.Identity(unit),unit=unit} end
    return C.ChatMember(sender,rows) or C.MatchMember(sender,rows)
end
function R.Receive(prefix,message,ch,sender)
    prefix,message,ch,sender=C.Text(prefix),C.Text(message),C.Text(ch),C.Text(sender)
    if prefix~=R.prefix or not message or #message>200 or not sender or ch~=channel() then return end
    local who=member(sender);if not who or not who.name then return end
    local key=C.FullNameKey(who.name)
    local q=message:match('^Q;(%d+)$')
    if q then
        if key==C.FullNameKey(C.Actor()) then return end
        -- Spread forty answers over three seconds.
        O.After(math.random()*3,function() send(encode(q,R.Own())) end)
        return
    end
    local nonce,version,dur,broken,free,state,flask,food=message:match('^A;(%d+);([%w%.%-]+);(%-?%d+);(%d+);(%d+);(%a+);(%-?%d+);(%-?%d+)$')
    if not nonce or nonce~=R.nonce then return end
    R.results[key]={name=who.name,version=version,durability=tonumber(dur),broken=tonumber(broken),free=tonumber(free),
        supply=state,flask=tonumber(flask),food=tonumber(food)}
    if A.ToolsUI and A.ToolsUI.tab=='ready' then A.ToolsUI.Refresh() end
end
-- One row per group member, answered or not.
function R.Rows()
    local rows={}
    for _,unit in ipairs(A.Monitor.Units()) do
        local name=C.Identity(unit)
        if name then
            local key=C.FullNameKey(name);local r=R.results[key]
            local online=call(UnitIsConnected,unit)
            local peer=A.Versions and A.Versions.Peer and A.Versions.Peer(name)
            rows[#rows+1]={name=name,result=r,online=online~=false,known=peer and peer.version}
        end
    end
    table.sort(rows,function(a,b) return a.name<b.name end)
    return rows
end
local function issues(r)
    local list={}
    -- Short labels: the whole row must fit the output box (about 104 characters).
    if r.durability>=0 and r.durability<30 then list[#list+1]='repair '..r.durability..'%' end
    if r.broken>0 then list[#list+1]=r.broken..' broken' end
    if r.free<3 then list[#list+1]='bags '..r.free..' free' end
    if r.supply=='missing' then list[#list+1]='no cons.' elseif r.supply=='partial' then list[#list+1]='low cons.' end
    return list
end
function R.Lines()
    local lines={}
    if not R.nonce and not next(R.results) then return {'Press Run check (or /rr ready). Every raider with addon 0.9.4+ answers within a few seconds.'} end
    lines[1]=('Readiness check %s  /  answers from addon 0.9.4+'):format(R.askedAt and O.Clock(R.askedAt) or '')
    lines[2]=O.Pad('Character',22)..O.Pad('Addon',7)..O.LPad('Dur.',5)..O.LPad('Bags',5)..'  '..O.Pad('Cons.',9)..O.LPad('Flask',6)..O.LPad('Food',5)..'  Issues'
    local answered,total=0,0
    for _,row in ipairs(R.Rows()) do
        total=total+1;local r=row.result
        local label=O.Pad(C.CharacterLabel(row.name),22)
        if r then
            answered=answered+1
            local is=issues(r)
            lines[#lines+1]=label..O.Pad(r.version,7)..O.LPad(r.durability>=0 and (r.durability..'%') or '?',5)..O.LPad(r.free,5)..'  '..O.Pad(r.supply,9)
                ..O.LPad(r.flask>=0 and r.flask or '?',6)..O.LPad(r.food>=0 and r.food or '?',5)..'  '..(#is>0 and table.concat(is,', ') or 'OK')
        else
            lines[#lines+1]=label..(not row.online and 'offline' or row.known and ('no answer (addon '..row.known..')') or 'no answer (no addon or older than 0.9.4)')
        end
    end
    table.insert(lines,2,('Answered: %d of %d'):format(answered,total))
    lines[#lines+1]='';lines[#lines+1]='Dur. = lowest durability of equipped items. Cons. = supply for the spec on the Consumables page.'
    return lines
end
-- Short raid-chat summary of the problems found.
function R.Announce()
    local repair,bags,cons,none={},{},{},{}
    for _,row in ipairs(R.Rows()) do
        local r=row.result;local n=C.CharacterLabel(row.name)
        if r then
            if (r.durability>=0 and r.durability<30) or r.broken>0 then repair[#repair+1]=n end
            if r.free<3 then bags[#bags+1]=n end
            if r.supply=='missing' or r.supply=='partial' then cons[#cons+1]=n end
        elseif row.online then none[#none+1]=n end
    end
    local lines={}
    if #repair>0 then lines[#lines+1]='Repair needed: '..table.concat(repair,', ') end
    if #bags>0 then lines[#lines+1]='Free bag space needed: '..table.concat(bags,', ') end
    if #cons>0 then lines[#lines+1]='Low on consumables: '..table.concat(cons,', ') end
    if #none>0 then lines[#lines+1]='No answer (install / update Redoubt Raid Tool): '..table.concat(none,', ') end
    if #lines==0 then lines[1]='Readiness check: everyone who answered is ready.' end
    O.SayGroup(lines)
end
function R.BlizzardReadyCheck()
    if DoReadyCheck then local ok=pcall(DoReadyCheck);return ok end
    return false
end
function R.Init()
    if R.frame then return end
    local register=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if register then local ok,res=pcall(register,R.prefix);R.registered=ok and not (issecretvalue and issecretvalue(res)) and (res==nil or res==true or res==0) end
    local f=CreateFrame('Frame');R.frame=f
    f:RegisterEvent('CHAT_MSG_ADDON')
    f:SetScript('OnEvent',function(_,_,...) if A.db then pcall(R.Receive,...) end end)
end
