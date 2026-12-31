local _,A=...
-- Plain-text report for a Discord channel. The addon cannot post anything
-- itself: an officer copies these messages by hand. Read-only: building a
-- report never changes balances, history or the guild journal.
local D={};A.Discord=D
local C,M=A.Compat,A.Model
local LIMIT=1900 -- Discord accepts 2000 characters per message
local function key(id)return ('%.0f'):format(id) end
local function posted()
    local db=A.Group.LocalStore()
    local all=db.discordPosted or {};db.discordPosted=all
    local t=all[db.profile] or {};all[db.profile]=t;return t
end
local function amount(n)
    local s=('%+.2f'):format(n):gsub('%.?0+$','');return s
end
local function points(n)
    local s=('%.2f'):format(n):gsub('%.?0+$','');return s
end
local function who(d,e)return e.actorMain or M.AuthorMain(d,e.actor) or C.CharacterLabel(e.actor) or '?' end
local function clock(t)return date and date('%d.%m. %H:%M',t) or tostring(t) end
-- Discord formatting characters in names and reasons must stay literal.
local function plain(s)return (tostring(s):gsub('([%*_`~|>\\])','\\%1')) end
-- "+5 EP: 11 players" or, for a few recipients, their names.
local function grouped(rows)
    local by,order={},{}
    for _,e in ipairs(rows) do
        local k=amount(e.delta)..' '..e.currency:upper()
        if not by[k] then by[k]={};order[#order+1]=k end
        by[k][#by[k]+1]=plain(e.main)
    end
    local parts={}
    for _,k in ipairs(order) do local names=by[k];table.sort(names)
        parts[#parts+1]=k..': '..(#names<=4 and table.concat(names,', ') or (#names..' players'))
    end
    return table.concat(parts,'; ')
end
-- One line per ledger event that members care about; registrations are skipped.
local function describe(d,events)
    local lines,ids={},{}
    local children={}
    for _,e in ipairs(events) do
        local parent=e.boss or e.attendance or e.decay
        if parent and e.kind=='points' then children[parent]=children[parent] or {};table.insert(children[parent],e) end
    end
    for _,e in ipairs(events) do
        local k=e.kind;local line
        if k=='raidStart' then line='**Raid started: '..plain(e.name or 'Raid')..'** ('..clock(e.time)..', '..plain(who(d,e))..')'
        elseif k=='raidEnd' then local r=d.raids[e.raid];line='**Raid ended'..(r and r.name and (': '..plain(r.name)) or '')..'** ('..clock(e.time)..')'
        elseif k=='boss' then
            local rows=children[e.id]
            line='Boss **'..plain(e.name)..'**'..(rows and (' - '..grouped(rows)) or ' - no EP changes')
        elseif k=='attendance' then
            local rows=children[e.id]
            line='Attendance'..(rows and (' - '..grouped(rows)) or '')
        elseif k=='decay' then line='**Decay 20%** of EP and GP'..(e.playerCount and (' ('..e.playerCount..' players)') or '')..', GP minimum 50 ('..plain(who(d,e))..')'
        elseif k=='loot' then
            local name=e.reason and e.reason:match('^Loot award: (.+)$') or C.ItemDetails(e.item)
            line='Loot: '..plain(name)..' -> **'..plain(e.main)..'**'..(e.character and (' ('..plain(C.CharacterLabel(e.character))..')') or '')..' '..amount(e.delta)..' GP'
        elseif k=='points' and not e.boss and not e.attendance and not e.decay then
            line=plain(who(d,e))..': **'..plain(e.main)..'** '..amount(e.delta)..' '..e.currency:upper()
                ..(e.requestedDelta and e.requestedDelta~=e.delta and (' (requested '..amount(e.requestedDelta)..')') or '')
                ..(e.reason and e.reason~='' and (' - '..plain(A.Rules.EventReason(e))) or '')
        end
        if line then lines[#lines+1]=line end
        ids[#ids+1]=e.id
    end
    return lines,ids
end
local function standings(d)
    local rows={}
    for main,p in pairs(d.players) do if not (d.retired and d.retired[main]) then
        rows[#rows+1]={name=M.DisplayMain(d,main),ep=p.ep,gp=p.gp,pr=M.Priority(p.ep,p.gp)}
    end end
    table.sort(rows,function(a,b) if a.pr~=b.pr then return a.pr>b.pr end;return a.name<b.name end)
    local width=4;for _,r in ipairs(rows) do width=math.max(width,math.min(24,#r.name)) end
    local lines={('%-'..width..'s %8s %8s %6s'):format('Main','EP','GP','PR')}
    for _,r in ipairs(rows) do
        lines[#lines+1]=('%-'..width..'s %8s %8s %6.2f'):format(r.name:sub(1,24),points(r.ep),points(r.gp),r.pr)
    end
    return lines
end
-- Pack lines into messages below the Discord limit; tables stay in code blocks.
local function pack(messages,lines,code,header)
    local open,close=code and '```\n' or '',code and '\n```' or ''
    local current=header and {header} or {};local size=header and #header+1 or 0
    local function flush()
        if #current>(header and 1 or 0) then messages[#messages+1]=open..table.concat(current,'\n')..close end
        current=header and {header} or {};size=header and #header+1 or 0
    end
    for _,line in ipairs(lines) do
        if size+#line+1+#open+#close>LIMIT then flush() end
        current[#current+1]=line;size=size+#line+1
    end
    flush()
end
-- Events that are in the history now and were not marked as posted before.
function D.Pending(d)
    local done=posted();local list={}
    for _,e in ipairs(d.ledger) do if not done[key(e.id)] then list[#list+1]=e end end
    return list
end
function D.Build(d,includeAll)
    local events=includeAll and d.ledger or D.Pending(d)
    local lines,ids=describe(d,events)
    local messages={}
    local title='**Redoubt EP/GP** - '..clock(C.Now())..' - '..plain(C.CharacterLabel(C.Actor()))..' - addon '..tostring(A.version)
    if #lines==0 then pack(messages,{title,'No new changes since the last report.'})
    else table.insert(lines,1,title);pack(messages,lines) end
    local table_=standings(d)
    local header=table.remove(table_,1)
    pack(messages,table_,true,header)
    return {messages=messages,ids=ids,changes=#lines>0 and #lines-1 or 0}
end
-- Call only after the report really was pasted into the channel.
function D.Mark(report)
    local done=posted();local n=0
    for _,id in ipairs(report and report.ids or {}) do local k=key(id);if not done[k] then done[k]=true;n=n+1 end end
    return n
end
