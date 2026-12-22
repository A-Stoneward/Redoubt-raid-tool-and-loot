-- texlua tests/raid20.lua release113
-- Optional RRT_PREVIOUS points to the extracted 1.0.12 RedoubtRaidTool folder.
return function(make,names,ranks,clock,advance,previous)
 local warr,bank,other=1,22,23
 local ai,old='New Guild','Redoubt'
 names[warr]='Test Warrior'
 names[bank],ranks[bank]='Test Bank','Officer Alt'
 local guild,realm,clients,wire={},{},{},{}
 local function scope(i)return guild[i] and guild[i]..'\031'..(realm[i] or '') end
 local function setup(e,i,unit)
    e.IsInGuild=function()return guild[i]~=nil end
    e.GetGuildInfo=function(u)local j=unit(u);if j and guild[j] then return guild[j],ranks[j] end end
    e.GetNormalizedRealmName=function()return realm[i] end
    e.GetRealmName=e.GetNormalizedRealmName
    local get=e.GetGuildRosterInfo
    local function rows()
        local a={}
        for j=1,#names do if scope(i) and scope(j)==scope(i) then a[#a+1]=j end end
        return a
    end
    e.GetNumGuildMembers=function()return #rows() end
    e.GetGuildRosterInfo=function(n)return get(rows()[n]) end
    e.IsInRaid=function()return false end;e.IsInGroup=e.IsInRaid
    e.GetNumGroupMembers=function()return 0 end
    e.SendAddonMessage=function(pre,msg,ch,to)
        wire[#wire+1]={i,pre,msg,ch,to,scope(i)}
        return true
    end
 end
 local function spawn(i,g,r,saved,dir)
    guild[i],realm[i]=g,r
    local c=make(i,dir,saved,setup)
    clients[i]=c;c.SyncRaid=nil
    return c
 end
 local function key(c,i)return c.Compat.RosterNameKey(names[i]) end
 local function step(filter)
    advance(.05)
    for _,c in pairs(clients) do
        c.Sync.frame:OnUpdate(.05)
        assert(not c.Sync.lastError,c.Sync.lastError)
    end
    local batch=wire;wire={}
    for _,p in ipairs(batch) do
        local i,pre,msg,ch,to,s=table.unpack(p,1,6)
        assert(s and #msg<=255,'guildless send or oversized message')
        assert(msg~='queued for previous guild','stale outbound packet')
        if not filter or filter(p) then
            for j,c in pairs(clients) do
                if i~=j and (ch=='GUILD' and s==scope(j) or ch=='WHISPER' and c.Compat.RosterNameKey(to)==key(c,j)) then
                    assert(scope(j)==s,'cross-guild whisper')
                    c.Sync.Receive(pre,msg,ch,names[i])
                end
            end
        end
    end
 end
 local function untilTrue(label,f,filter)
    for _=1,1200 do if f() then return end;step(filter) end
    error(label..' timed out')
 end
 local function bound(c,i)
    untilTrue('binding '..names[i]..' to '..guild[i]..' on '..(realm[i] or ''),function()
        return c.Sync.bound and c.Sync.d==c.Data() and c.Sync.scope==scope(i) and c.Sync.Bind()
    end)
    assert(c.Data().guildSync.guild==guild[i] and c.Data().guildSync.scope==scope(i))
 end
 local function change(c,i,g,r,rank)
    guild[i],realm[i],ranks[i]=g,r,rank or ranks[i]
    c.Sync.frame:OnEvent('PLAYER_GUILD_UPDATE','player')
    for _,v in pairs(clients) do v.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE') end
    if g then bound(c,i) end
 end
 local function seed(c,i,who,amount)
    local notes={}
    for j in pairs(guild) do if scope(i)==scope(j) then notes[key(c,j)]={main=who} end end
    local d=c.Data()
    c.Sync.PublishNotes(d,notes)
    c.Model.SyncRaid(d,c.Roster(),c.GuildMembers(),names[i],clock(),true)
    c.Sync.Commit(d)
    c.Model.MainPoints(d,who,'ep',amount,'seed',names[i],clock(),(c.GuildMembers()))
    c.Sync.Commit(d)
 end
 -- Reproduce the old saved binding. Both guilds use the empty realm returned
 -- by the live client. The lookups must not depend on the local profile label.
 local officer=spawn(warr,ai,'')
 bound(officer,warr)
 local db={schema=2,season=2,profile='Redoubt',profiles={Redoubt=officer.Model.New()},ui={}}
 local legacy=spawn(bank,old,'',db,previous and previous..'/')
 bound(legacy,bank)
 seed(legacy,bank,'OldMain',76)
 legacy.Model.MainPoints(legacy.Data(),'OldMain','gp',19,'original GP',names[bank],clock())
 legacy.Sync.Commit(legacy.Data())
 local rules=legacy.Rules.Defaults();rules.bidSeconds=28;legacy.Rules.Save(legacy.Data(),rules)
 local raid=legacy.Model.StartRaid(legacy.Data(),'UBRS',names[bank],clock())
 legacy.Model.EndRaid(legacy.Data(),names[bank],clock())
 legacy.Sync.frame:OnEvent('PLAYER_LOGOUT')
 local copy=legacy.Model.Copy
 local saved=copy(legacy.db);local original=copy(legacy.Data())
 local head=copy(legacy.Sync.lastEntry)
 assert(original.guildSync.guild==old and original.players.OldMain.ep==76 and original.players.OldMain.gp==69)
 clients[bank]=nil;guild[bank]=ai;wire={}
 officer.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE')
 seed(officer,warr,'TestMain',17)
 -- Let the publication leave the wire before the alt connects. Catch-up must
 -- use the new guild's directory and history, not the live publication.
 for _=1,100 do step() end
 local c=spawn(bank,ai,'',saved)
 c.HistorySync.World(true,false)
 bound(c,bank)
 local function synced()
    local d=c.Data();local dir=c.Sync.Directory(d)
    if not dir or not d.players.TestMain or d.players.TestMain.ep~=17 then return false end
    for _,i in ipairs({bank,warr}) do
        if not dir[key(c,i)] or dir[key(c,i)].value.main~='TestMain' then return false end
    end
    return not c.HistorySync.run and c.FullHistory.ReadyRoot() and c.FullHistory.ReadyRoot()==officer.FullHistory.ReadyRoot()
 end
 untilTrue('login catch-up',synced)
 assert(c.db.profile~='Redoubt' and not c.Data().players.OldMain and not c.Data().raids[raid])
 assert(c.Model.AuthorMain(c.Data(),c.Compat.Actor())=='TestMain')
 assert(c.Journal.Equal(c.db.profiles.Redoubt.guildSync.entries,original.guildSync.entries))
 assert(c.Access.CanEdit(c.Data()) and not officer.Data().players.OldMain)
 -- Zoning can temporarily hide both guild name and membership on Forever.
 local h=c.HistorySync
 local starts={}
 local start=h.Start
 h.Start=function(mode,...)
    local result=start(mode,...)
    if mode=='login' and h.run then starts[#starts+1]=h.run.trigger end
    return result
 end
 h.World(false,false)
 change(c,bank,nil,'')
 assert(not c.Sync.bound and not c.Access.CanEdit(c.Data()))
 for _=1,40 do step() end
 change(c,bank,ai,'','Officer Alt')
 for _=1,160 do step() end
 assert(#starts==0 and h.reviewed and h.loginConsumed and synced(),'zoning restarted login comparison')
 print('PASS: missing guild during zoning, same guild recovered without login sync')
 local aiProfile=c.db.profile
 c.Sync.RefreshHistory()
 local run=assert(c.HistorySync.run)
 untilTrue('full sync',function()return not c.HistorySync.run end)
 assert(run.completed==1 and synced())
 print('PASS: '..legacy.version..' Redoubt to New Guild, blank realm, Officer Alt login, full sync and Main links')

 -- A guild switch interrupts a pending transfer, revokes old permissions and
 -- discards both late replies and an outgoing packet queued before the switch.
 c.Sync.RefreshHistory();c.Sync.RefreshMains()
 local active=assert(c.HistorySync.run)
 local directory=assert(c.MainDirectory.rx)
 local held={}
 -- Losing the initial broadcast reply forces an actual fingerprint request
 -- to the known peer, even if the journals were already equal.
 untilTrue('delayed history and directory replies',function()return held['HF2!'] and held['M9!'] end,function(p)
    local code=p[3]:match('^([^|]+)|')
    if p[1]==warr and (code=='FV!' or code=='HF2!' or code=='M9!') then held[code]=p;return false end
    return true
 end)
 assert(active.active==key(c,warr))
 c.HistorySync.io.raw('queued for previous guild')
 change(c,bank,old,'','Member')
 assert(c.HistorySync.run~=active and c.MainDirectory.rx~=directory and not c.Sync.GuildPeer(names[warr]))
 for _,p in pairs(held) do c.Sync.Receive(p[2],p[3],p[4],names[warr]) end
 for _=1,80 do step() end
 local d=c.Data()
 assert(c.db.profile=='Redoubt' and d.players.OldMain.ep==76 and d.rules.bidSeconds==28 and d.raids[raid].finish)
 assert(d.players.OldMain.gp==69 and c.Model.AuthorMain(d,c.Compat.Actor())=='OldMain')
 assert(not d.players.TestMain and not c.Access.CanEdit(d))
 assert(not pcall(c.Model.MainPoints,d,'OldMain','ep',1,'denied',names[bank],clock()))
 assert(c.Journal.Equal(d.guildSync.entries,original.guildSync.entries))
 change(c,bank,ai,'','Officer Alt')
 assert(c.db.profile==aiProfile and c.Access.CanEdit(c.Data()))
 assert(not pcall(c.Model.MainPoints,d,'OldMain','ep',1,'stale form',names[bank],clock()))
 untilTrue('return to new guild',synced)
 assert(starts[#starts]=='guild or guild profile changed','missing guild-switch trigger')
 print('PASS: return during transfer, delayed reply, original journal, raids, settings and live rank')

 -- Reload with an empty realm throughout. No second profile or partner
 -- response is needed to recover the active character's Main.
 c.Sync.frame:OnEvent('PLAYER_LOGOUT');saved=copy(c.db)
 clients={};wire={}
 c=spawn(bank,ai,'',saved)
 c.HistorySync.World(false,true);bound(c,bank)
 assert(c.db.profile==aiProfile and c.Model.AuthorMain(c.Data(),c.Compat.Actor())=='TestMain')
 assert(c.Data().players.TestMain.ep==17 and c.Access.CanEdit(c.Data()))

 -- A different character on this account should get the same local data,
 -- even before a network reply. A character on a different realm must not.
 c.Sync.frame:OnEvent('PLAYER_LOGOUT');saved=copy(c.db)
 clients={};wire={};guild[bank]=nil
 c=spawn(other,ai,'',saved)
 c.HistorySync.World(true,false);bound(c,other)
 assert(c.db.profile==aiProfile and c.Data().players.TestMain.ep==17 and not c.Access.CanEdit(c.Data()))
 change(c,other,ai,'North','Officer')
 assert(c.db.profile~=aiProfile and not next(c.Data().ledger))
 seed(c,other,'NorthMain',31)
 local north=c.db.profile
 change(c,other,ai,'South')
 assert(c.db.profile~=north and not next(c.Data().ledger))
 seed(c,other,'SouthMain',47)
 c.Sync.frame:OnEvent('PLAYER_LOGOUT');saved=copy(c.db)
 clients={};wire={}
 c=spawn(other,ai,nil,saved)
 for _=1,8 do step(function()error('traffic before realm became available')end) end
 assert(not c.Access.CanEdit(c.Data()) and not next(c.Data().ledger))
 assert(c.Sync.HistoryStatus():find('waiting for realm',1,true))
 change(c,other,ai,'North')
 assert(c.db.profile==north and c.Data().players.NorthMain.ep==31 and not c.Data().players.SouthMain)
 change(c,other,ai,'South')
 assert(c.Data().players.SouthMain.ep==47 and not c.Data().players.NorthMain)
 print('PASS: two characters, shared guild profile, same name on different realms, late realm')

 -- Membership may already be true while GetGuildInfo still returns nil.
 -- Automatic retry must work even when no further event is delivered.
 local info=c.env.GetGuildInfo
 c.env.GetGuildInfo=function()end
 c.Sync.frame:OnEvent('GUILD_ROSTER_UPDATE')
 for _=1,20 do step(function()error('traffic before guild became available')end) end
 assert(c.env.IsInGuild() and not c.Access.CanEdit(c.Data()) and not next(c.Data().ledger))
 c.env.GetGuildInfo=info
 bound(c,other)
 assert(c.Data().players.SouthMain.ep==47 and c.Access.CanEdit(c.Data()))
 change(c,other,nil,nil)
 for _=1,100 do step() end
 assert(not c.Sync.Bind() and not c.Access.CanEdit(c.Data()) and not next(c.Data().ledger))
 assert(c.Sync.MainStatus():find('waiting for guild',1,true))
 c=spawn(other,nil,nil,copy(c.db))
 c.HistorySync.World(true,false)
 for _=1,100 do step() end
 assert(not c.Sync.Bind() and not next(c.Data().ledger))
 assert(not pcall(c.Model.MainPoints,c.Data(),'SouthMain','ep',1,'guildless',names[other],clock()))
 change(c,other,ai,'South')
 assert(c.Data().players.SouthMain.ep==47)
 print('PASS: guildless pause, no outbound messages, no stale balances or write permissions, rejoin')

 -- A local key happens to be the *next* guild's name. Logging in without
 -- membership, then joining that guild, must leave the original binding alone.
 saved=copy(legacy.db)
 saved.profile=ai;saved.profiles[ai]=saved.profiles.Redoubt;saved.profiles.Redoubt=nil
 clients={};wire={};guild[other]=nil
 c=spawn(bank,nil,'',saved)
 c.HistorySync.World(true,false)
 for _=1,60 do step() end
 assert(not next(c.Data().ledger))
 clients[warr]=officer
 change(c,bank,ai,'')
 untilTrue('joining a new guild after guildless login',synced)
 assert(c.db.profile~=ai and c.Journal.Equal(c.db.profiles[ai].guildSync.entries,original.guildSync.entries))
 change(c,bank,old,'')
 d=c.Data()
 assert(c.db.profile==ai and d.players.OldMain.ep==76 and d.players.OldMain.gp==69)
 assert(c.Journal.Equal(d.guildSync.entries,original.guildSync.entries) and c.Access.CanEdit(d))
 c.Model.MainPoints(d,'OldMain','gp',12,'continue',names[bank],clock())
 c.Sync.Commit(d)
 local body=c.Sync.lastEntry.body
 assert(body.g==head.body.g and body.pk~=head.body.pk and body.seq==1 and body.deps[head.body.pk]==head.id)
 assert(d.players.OldMain.gp==81 and not d.players.TestMain)
 print('PASS: delayed membership, new guild login, existing key collision and fresh writer linked to original head')

 -- Conflicting metadata is different from missing login data. Never attach
 -- a journal whose immutable records contradict the saved binding.
 clients={};wire={}
 saved=copy(legacy.db)
 local store=saved.profiles.Redoubt.guildSync
 store.guild=ai;store.scope=ai..'\031'
 c=spawn(bank,ai,'',saved)
 for _=1,80 do step(function()error('traffic with conflicting journal')end) end
 assert(not c.Sync.Bind() and c.Sync.HistoryStatus():find('another guild or realm',1,true))
 assert(not c.Access.CanEdit(c.Data()) and not next(c.Data().ledger) and not c.Data().players.OldMain)
 assert(c.Journal.Equal(store.entries,original.guildSync.entries))
 change(c,bank,'Third guild','')
 assert(c.Access.CanEdit(c.Data()) and not next(c.Data().ledger))
 print('PASS: conflicting history diagnosed separately from waiting for guild or realm')
end
