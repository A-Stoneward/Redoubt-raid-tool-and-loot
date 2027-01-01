local addon,A=...
A.version='1.1.11'
-- Legacy schema marker; season changes are handled separately by OpenSeason.
A.dataResetId='fresh-start-0.3.1'
-- Forever launch tier. Names come from the beta Legacy Challenges.
A.Instances={
    {name='Hyjal Summit',size=20,icon='RaidHyjalSummit',bosses={'Bandalar','Ancient of Decay','Time-Lost Battalion','Sylvestris Dusksong','Old Gloomlurker','Gharalis the Abyssal','Kathris the Haunted','Anara Chillwind','Elder Minderel','Tracker Stillwind','Council of Thorns','Nythus the Dreambound','The Wild King'}},
    {name="Onyxia's Lair",size=40,icon='RaidOnyxiasLair',bosses={'Onyxia'}},
}

A.Help=[[REDOUBT RAID TOOL - FOREVER BETA BUILD
/rr                 open / close
/rr rm              toggle the independent Raid Monitor
/rr mains           compare Mains with one online guild member
/rr raids            list open guild raids; /rr raidresume ID or /rr raidclose [ID]
/rr lootclaim ID     take over an open auction as the current ML
/rr historysync     full history sync with online addon users
/rr historysync status / cancel     show progress / stop your full sync
/rr discord         prepare a report for Discord: changes since the last report and standings
/rr discord done    after pasting it into the channel: remember those changes as posted
/rr checkpoint      compare verified history fingerprints in your group; pending or older clients are not verified
/rr perf start / stop    measure how long sync work takes per frame; stop prints the results

OFFICER TOOLS (Tools page, /rr tools)
/rr standby add Name, Name   standby (bench) list; also remove Names / clear / list
/rr standby pct 50   standby gets 50% of the raid EP; /rr standby auto on|off
    Automatic: with attendance and every boss kill, as manual EP entries "Standby: ...".
    Mains in the raid are skipped. The list is cleared when the raid ends.
/rr standby award 5 Reason   award EP to the whole standby list now
/rr ready           readiness check (durability, bag space, consumables; needs 0.9.4+)
/rr ready announce  post the problems to raid chat
/rr trade           loot in your bags with its remaining trade time (warnings at 30/15/5 min)
/rr stats [days]    season statistics; /rr audit [days] manual EP/GP changes
/rr inv on|off      whisper "inv" for an invite; /rr inv keyword X; /rr inv guild on|off
/rr inv raiders     invite online guild members with a main rank; /rr inv Name, Name

/rr Main +20 ep Reason
/rr Main -10 gp Correction reason
/rr Main wiped      Wipe penalty (Settings) / wipnul celý raid
/rr decay           between raids: reduce every Main's EP and GP by 20%; GP minimum 50
/rr decay skip      dismiss this week's Guild reminder for all officers without changing points
The reminder resets on Wednesday at 05:00 server time. Decay is always manual.
/rr boss Bandalar
/rr progress 50     award 50 EP per participating player in your current raid (raid leader only)
/rr speed           Speed bonus (default 20 EP)
/rr oneshot         One Shot bonus (default 20 EP)
/rr immortal        Immortal bonus (default 100 EP)
These bonuses use the same roster and permissions as /rr progress. Set each amount under Settings > EP values.

Use the mouse wheel to scroll lists.
History groups expand in place; multiple raids can stay open. Search finds matching groups and events.
Outside-raid changes are grouped between raid sessions. History has a scrollbar and alternating rows.
Raid Monitor closes only with /rr rm or its Raid Control button; Escape leaves it open.
Raid Monitor: drag either heading to move; drag the bottom-left corner to scale; /rr rm works with the main window closed.
It shows healer mana as a percentage and every druid's Rebirth. Only raiders assigned the HEALER role are included in mana monitoring.
Remote Rebirth status needs Redoubt Raid Tool 0.3.35+ on each druid. Unknown is never assumed Ready.
Click a boss in Boss Progress to open the Boss Kill assessment; the Raid Control button is now Raid Monitor.
Drag the bottom-right corner to resize. Click the minimap icon to open / close.
Consumes: use Icon size and Move icons to drag the missing-buff strip, then Lock icons. These preferences are local.
Command bar: Enter or Run executes; arrow opens recent commands.
Use /rr, /redoubt, /redoubtraid, or enter the command without a prefix.

Raid members register automatically using officer-confirmed Main identities.
Officers read the entire Officer Note as the Main. All guild members can relay confirmed identities.
New players start at EP 0 / GP 50; GP cannot fall below 50.
Missing notes wait for guild data; no player is guessed.
All characters of a player share points. Guild groups each Main with their character class icons.
Main points command: /rr Main +/-number ep/gp reason (sign and reason required).
Default Boss EP on Confirm: kill +5, top damage +1, death -1, major fuckup -5.
Special assignments: +1 / +2 / +3 EP. Checked categories stack, once per Main per boss.
Settings: edit each Boss Kill EP value and item-slot GP factor, then Save settings.
GP = round(reference GP x 1.03^(item level - reference item level) x slot factor x quality factor).
Reference item level and reference GP both default to 100. Edit them independently in Settings. Poor through rare cost 0, epic x1, legendary x3.
T1 tokens use the epic reward's slot and item level. Head of Onyxia has a fixed price (default 30 GP in Settings).
Other items without a pricing rule can be bid on for 0 GP. A confirmed win still appears in Award History.
Award History shows each recorded drop and its outcome. After bidding closes, confirm the winner or record Disenchant / Guild Bank for an item without bidders.
The current guild selects its own profile automatically. Changing guilds keeps each history separate.
Settings affect new awards only. They are saved per profile and included in Export / Import.
/rr Main wiped: configurable in EP values (default -10 EP), with reason "wipnul celý raid". EP minimum remains 0.
Use the shared Main account name, not an alt's character name. Names may contain spaces.
Main lookup and EP/GP ignore letter case. Changes are recorded once for the shared account.
Guild rank comes from the current guild roster. Browsing Guild never changes balances.
Prio = EP / GP, with a minimum of 50 GP.
Decay applies once per shared account, including offline players. Fractional points are retained.
Within each bid type, higher Prio wins; ties use character name. Guild rank and Main/Alt do not break ties.
Officers can remove unused accounts or restore archived profiles under Guild > Show all accounts > Unlinked only.
Attendance EP is set in Settings (default 10), once per Main per raid. Only Guild Master, Officer and Officer Alt can change EP/GP.
Loot sessions: Ctrl+Shift+Left Click a bag item. Settings controls bidding time (5-300 seconds; default 15). The ML counts down the last 5 seconds in group chat. The announcement includes the GP price.
Raid / Active Loot Session shows competitions from this raid only. Bid in group chat or use the buttons. Type - to withdraw.
Bid order is ms (Main Spec) > sit (Situational BiS) > minor (Minor Upgrade) > os (Off Spec) > pvp (PvP). A new bid replaces your previous bid.
Default GP rates are 100%, 25%, 20%, 10% and 10% respectively. Prices are fixed when bidding opens and rounded to whole GP.
After End Raid, click an awarded item in Award History to see its session, bidders and winner.
The timer announces bidding closed. The ML can select a bidder or another eligible raider. Confirm announces the winner and charges GP once.
Cancel, Reassign and Undo GP are available to the session owner in the tab.
Break Time opens a minute picker and sends a raid warning when permitted.
Guild history merges at login, broadcasts each change and checks once per minute (0.5.20+).
All guild ranks can relay verified entries. Only Guild Master / Officer / Officer Alt can create changes.
Guild main ranks: Newbie, Member, Raider, Core Raider, Carry, Officer, Guild Master.
Alt and Officer Alt are always alternate characters.
Export generates a complete guild backup, including balances and all history.
Copy it into BackupTool.html to save a TXT file outside WoW.
Import: open TXT in BackupTool.html, copy into Import, then review and confirm.
Restore replaces the current profile; it never replays EP/GP awards.]]
function A.Print(s) DEFAULT_CHAT_FRAME:AddMessage('|cffff5555Redoubt:|r '..tostring(s)) end
function A.Data() return A.Sync.guest or A.db.profiles[A.db.profile] end
function A.GuildMembers() return A.currentGuildMembers or A.Data().guildSnapshot or {} end
function A.RestoreBackup(bundle,expectedDatabase,expectedState)
    if A.Access then A.Access.Require(expectedDatabase) end
    assert(A.Data()==expectedDatabase and A.Backup.ProfileToken(A.Data())==expectedState,'Data changed while confirming. Review the import again.')
    -- Validate a private copy completely before the single profile replacement.
    local stage=A.Model.Copy(bundle);A.Backup.Validate(stage)
    A.Model.EnsureMinimumGP(stage.database,A.Compat.Actor(),A.Compat.Now())
    stage.database.guildSnapshot=A.Model.Copy(stage.guild)
    -- Ignore transport metadata in imported files. Only an explicit live officer
    -- restore creates a new journal transaction; server-confirmed trust stays local.
    if A.Sync then A.Sync.PrepareRestore(expectedDatabase,stage.database)else stage.database.guildSync=nil end
    A.db.preImportBackup={profile=A.db.profile,database=A.Model.Copy(expectedDatabase),guild=A.Model.Copy(A.GuildMembers())}
    A.db.profiles[A.db.profile]=stage.database
    if A.Sync then A.Sync.Commit(stage.database) end
    A.currentGuildMembers=stage.guild;A.currentRaidMembers=nil
    if A.UI then
        A.UI.selected=nil;A.UI.offset=0;A.UI.guildOffset=0;A.UI.lootOffset=0;A.UI.historyOffset=0;A.UI.bossOffset=0
        if A.UI.exportEdit then A.UI.exportEdit:SetText('');A.UI.exportSummary:SetText('State restored. Generate a new backup to export the current data.') end
    end
end
function A.Roster()

    return A.Compat.Roster()
end
function A.RaidRoster()
    return A.Compat.RaidRoster()
end
-- The same roster is used by automatic guild updates and by raid commands.
-- Only an explicit raid operation needs to register accounts in the journal.
function A.SyncRaid(requestGuild,observeNotes,register)
    -- Roster callbacks can precede both PLAYER_GUILD_UPDATE and the next tick.
    A.Sync.SelectGuild()
    if requestGuild then A.Compat.RequestGuildRoster() end
    local guild,complete,observed,online=A.Compat.SharedGuildMembers(requestGuild or observeNotes)
    if complete and A.Sync then A.Sync.UseRoster(guild) end
    if observed and A.Sync then A.Sync.PublishNotes(A.Data(),observed,online)
    elseif requestGuild or observeNotes then
        A.MainDirectory.rosterStamp=nil
        if complete and A.MainDirectory.observed then A.MainDirectory.Observe(A.Data(),nil) end
    end
    if complete and not A.Journal.Equal(A.Data().guildSnapshot,guild) then A.Data().guildSnapshot=A.Model.Copy(guild) end
    A.guildComplete=complete
    A.currentGuildMembers=complete and guild or A.Data().guildSnapshot or guild
    local raidRoster=A.RaidRoster()
    A.currentRaidMembers=A.Model.SyncRaid(A.Data(),raidRoster,guild,A.Compat.Actor(),A.Compat.Now(),complete,not register)
    return A.currentRaidMembers,guild,raidRoster
end
function A.Names()
    local names={}; for _,r in ipairs(A.SyncRaid(false)) do names[#names+1]=r.character end; return names
end

function A.Safe(fn)
    local ok,err=pcall(fn)
    if not ok then
        A.Print(err)
        return false
    end
    if A.db and A.db.pendingLocalHistoryClear then return true end -- reload already requested
    if A.Sync and A.Sync.dirty then A.Sync.Commit(A.Data()) end
    if A.UI then A.UI.Refresh() end
    return true
end
function A.StartRaid(name)
    A.Access.RequireRaidControl(A.Data())
    A.SyncRaid(true,false,true)
    local names=A.Names() -- Resolve before mutating the model.
    local d=A.Data(); local actor,now=A.Compat.Actor(),A.Compat.Now()
    local seen={}; for _,n in ipairs(names) do assert(not seen[n],'Duplicitni identita.'); seen[n]=true end
    local rid=A.Model.StartRaid(d,name,actor,now)
    assert(d.activeRaid==rid,'Raid group changed during start.')
    A.SyncRaid(false,false,true)
    if #names>0 then A.Model.Checkpoint(d,'Start',names,actor,now) end
end
-- Current class labels live on the roster. Updating the saved character
-- metadata here would turn a passive roster event into a guild transaction.
function A.RefreshClasses(requestGuild)
    A.SyncRaid(requestGuild~=false,true)
end
local function commandGuild()

    -- Use current guild membership with the officer-maintained identity directory.
    A.Compat.RequestGuildRoster()
    local guild,complete=A.Compat.GuildMembers()
    return complete and guild or {}
end
function A.Command(raw)
    if not A.db then A.Print('Databaze neni inicializovana.'); return false end
    if not raw or not raw:match('%S') then A.UI.Toggle(); return end
    local cmd,rest=raw:match('^%s*(%S+)%s*(.-)%s*$'); cmd=cmd:lower()
    if cmd=='raids' or cmd=='raidresume' or cmd=='raidclose' or cmd=='lootclaim' then
        return A.Safe(function()
            if cmd=='raids' then A.Group.ListRuns()
            elseif cmd=='lootclaim' then A.Loot.Claim(tonumber(rest))
            else
                assert(rest=='' or rest:match('^%d+$'),'Use a numeric raid ID from /rr raids.')
                A.Group.ManageRun(tonumber(rest),cmd=='raidclose')
            end
        end)
    elseif cmd=='historysync' and rest=='status' then
        A.Print(A.HistorySync.run and A.SyncDebug.Brief(A.HistorySync.run) or A.HistorySync.last or 'No history sync running.');return true,true
    elseif cmd=='historysync' and rest=='cancel' then
        A.Print(A.HistorySync.StopFull('cancelled locally'));return true,true
    elseif cmd=='checkpoint' then
        A.Print(A.Gossip.Checkpoint());return true,true
    elseif cmd=='perf' then
        for line in A.Perf.Command(rest):gmatch('[^\n]+') do A.Print(line) end
        return true,true
    elseif cmd=='discord' then
        if rest=='done' then A.UI.DiscordDone() else A.UI.ShowDiscord(rest=='all') end
        return true,true
    elseif A.OfficerTools and A.OfficerTools.commands[cmd]
        -- "/rr Main +5 ep reason" and "/rr Main wiped" keep priority for Mains with these names.
        and not raw:match('^%s*.-%s+[+-]%d+%.?%d*%s+%a+%s+.-%s*$') and not raw:lower():match('%s+wiped%s*$') then
        local ok,err=pcall(A.OfficerTools.Command,cmd,rest)
        if not ok then A.Print(err) end
        return true,true
    end
    local handlesOwnConfirmation=false
    local ok=A.Safe(function()
        local d=A.Data(); local M=A.Model; local actor,stamp=A.Compat.Actor(),A.Compat.Now()
        local main,amount,currency,reason=raw:match('^%s*(.-)%s+([+-]%d+%.?%d*)%s+(%a+)%s+(.-)%s*$')
        if main then
            if A.Sync then A.Sync.Flush() end
            M.MainPoints(d,main,currency:lower(),amount,reason,actor,stamp,commandGuild())
            handlesOwnConfirmation=true -- suppress the command bar's duplicate success echo

            return
        end
        local wipedMain,action=raw:match('^%s*(.-)%s+(%a+)%s*$')
        if wipedMain and action:lower()=='wiped' then
            if A.Sync then A.Sync.Flush() end
            M.MainPoints(d,wipedMain,'ep',A.Rules.WipeEP(d),'wipnul celý raid',actor,stamp,commandGuild())
            handlesOwnConfirmation=true

            return
        end
        if cmd=='progress' or cmd=='progess' then
            local amount=rest:match('^%+?(%d+%.?%d*)$')
            assert(amount and tonumber(amount)>0,'Use /rr progress <positive EP>, e.g. /rr progress 50.')
            M.Progress(d,tonumber(amount),actor,stamp)
            handlesOwnConfirmation=true
        elseif A.Rules.RaidAwardByCommand[cmd] then
            assert(rest=='','Use /rr '..cmd..' without an amount. Change the reward in Settings.')
            M.Progress(d,nil,actor,stamp,cmd)
            handlesOwnConfirmation=true
        elseif cmd=='decay' then
            if rest:lower()=='skip' then
                A.Print(A.Sync.SkipDecayReminder())
                handlesOwnConfirmation=true
                return
            end
            assert(rest=='','Use /rr decay or /rr decay skip.')
            M.Decay(d,actor,stamp);return
        elseif cmd=='rm' then A.Print(A.UI.ToggleMonitor() and 'Raid Monitor zapnut' or 'Raid Monitor vypnut');return
        elseif cmd=='mains' and rest=='' then A.Print(A.Sync.RefreshMains());return
        elseif cmd=='historysync' and rest=='' then A.Print(A.Sync.RefreshHistory());return
        elseif cmd=='boss' then
            A.Access.RequireRaidControl(d)
            A.SyncRaid(false,false,true)
            local assessments={};for _,member in ipairs(A.currentRaidMembers or {}) do assessments[#assessments+1]={character=member.character,bossKill=true} end
            A.BossChat.Confirm(d,rest,actor,stamp,assessments);handlesOwnConfirmation=true;return
        else error('Format: /rr Main +10 ep duvod nebo /rr Main -5 gp duvod. Napoveda je v Settings.') end
    end)
    return ok,handlesOwnConfirmation
end
local frame=CreateFrame('Frame'); A.eventFrame=frame
local rosterQueued,wantGuild,observeGuild=false,false,false
local function refreshRoster()
    local request,observe=wantGuild,observeGuild
    rosterQueued,wantGuild,observeGuild=false,false,false
    A.Safe(function()
        if observe then
            A.RefreshClasses(request)
        else
            local d=A.Data()
            A.currentRaidMembers=A.Model.SyncRaid(d,A.RaidRoster(),A.GuildMembers(),A.Compat.Actor(),A.Compat.Now(),A.guildComplete,true)
        end
        local ui=A.UI
        if ui and ui.frame and ui.frame:IsVisible() and (ui.view=='Raid' or observe and ui.view=='Guild') then ui.Refresh() end
    end)
end
local function scheduleRoster(request,observe)
    observeGuild=observeGuild or observe
    wantGuild=wantGuild or request
    if rosterQueued then return end
    rosterQueued=true
    if C_Timer and C_Timer.After then C_Timer.After(.35,refreshRoster)
    else
        local elapsed=0
        frame:SetScript('OnUpdate',function(self,dt)
            elapsed=elapsed+dt;if elapsed>=.35 then self:SetScript('OnUpdate',nil);refreshRoster() end
        end)
    end
end
frame:RegisterEvent('ADDON_LOADED')
frame:SetScript('OnEvent',function(_,event,name,success)
    if event=='ADDON_LOADED' then
        if name~=addon then return end
        A.Perf.BeginLogin()
        local initStart=A.HistorySync.CPU()
        SLASH_REDOUBTRAID1='/rr'; SLASH_REDOUBTRAID2='/redoubtraid'; SLASH_REDOUBTRAID3='/redoubt'; SlashCmdList.REDOUBTRAID=A.Command
        local ok,err=pcall(function()
            A.didReset=false
            if not RedoubtRaidDB or (RedoubtRaidDB.schema~=2 and RedoubtRaidDB.season==nil and RedoubtRaidDB.dataResetId~=A.dataResetId) then
                local ui=RedoubtRaidDB and type(RedoubtRaidDB.ui)=='table' and A.Model.Copy(RedoubtRaidDB.ui) or {scale=1}
                RedoubtRaidDB={schema=2,dataResetId=A.dataResetId,profile='Default',profiles={Default=A.Model.New()},ui=ui}
                A.didReset=true
            end
            RedoubtRaidDB_Pre02=nil
            assert(RedoubtRaidDB.schema==2,'Nepodporovana verze databaze.')
            A.Model.OpenSeason(RedoubtRaidDB);RedoubtRaidDB.dataResetId=A.dataResetId
            A.db=RedoubtRaidDB; A.db.ui=A.db.ui or {scale=1}
            A.db.ui.demoSize=nil;A.db.ui.demoGuildSetup=nil -- discard obsolete local preferences
            A.db.ui.customClassIcons=nil; A.db.ui.bundledClassIcons=nil
            assert(A.db.profiles and A.db.profiles[A.db.profile],'Chybi aktivni databaze.')
            if A.LocalHistory.ApplyRequested(A.db) then
                A.Print('Local history cleared. Guild copies are unchanged. Use Full history sync to recover records, or sync at your next login.')
            end
            for _,profile in pairs(A.db.profiles) do
                profile.activeRaid=nil -- 0.9.6 guild pointer is never a local binding
                if not (profile.guildSync and profile.guildSync.startup) then A.Model.RepairRaidEnds(profile) end
                if profile.rules then A.Rules.Validate(profile.rules) end
            end
        end)
        if not ok then A.db=nil; A.Print(err); return end
        A.Sync.SelectGuild()
        if A.UI and A.UI.CreateMinimapButton then A.UI.CreateMinimapButton() end
        if A.Monitor then A.Monitor.Init() end
        if A.Buffs then A.Buffs.Init() end
        if A.Loot then A.Loot.Init() end
        if A.Sync then A.HistorySync.entered=true;A.Sync.Init() end
        if A.Drops then A.Drops.Init() end
        if A.Group then A.Group.Init() end
        for _,m in ipairs({A.TradeWindow,A.Readiness,A.Invites}) do
            local ok,e=pcall(m.Init);if not ok then A.Print(e) end
        end
        frame:RegisterEvent('GROUP_ROSTER_UPDATE'); frame:RegisterEvent('PLAYER_ENTERING_WORLD');pcall(frame.RegisterEvent,frame,'PARTY_LEADER_CHANGED')
        frame:RegisterEvent('GUILD_ROSTER_UPDATE'); frame:RegisterEvent('PLAYER_GUILD_UPDATE');frame:RegisterEvent('GET_ITEM_INFO_RECEIVED')
        frame:UnregisterEvent('ADDON_LOADED')
        A.Perf.Sample('addon init',initStart)
        if A.didReset then A.Print('Nova prazdna databaze a historie pripravena. Reset se nebude opakovat.') end
        A.Print(A.version..' pripraven. /rr')
    elseif event=='PARTY_LEADER_CHANGED' and A.db then
        if A.UI then A.UI.Refresh() end
    elseif event=='GET_ITEM_INFO_RECEIVED' and A.db then
        if A.UI and A.UI.historyRequests then
            local item='item:'..tostring(name)
            if A.UI.historyRequests[item] and success~=false then
                A.UI.historyRequests[item]=nil
                if A.UI.frame and A.UI.frame:IsShown() and A.UI.view=='History' then A.UI.RefreshHistory() end
            end
        end
        if success~=false and A.UI and A.UI.frame and A.UI.frame:IsShown() then
            if A.UI.view=='Loot' then A.UI.RefreshLoot()
            elseif A.UI.view=='Raid' and A.UI.dropShown then A.UI.RefreshDrop()
            elseif A.UI.view=='Raid' and A.UI.lootTabShown then
                local card=A.UI.lootTabPanel.card
                if card.offer and card.offer.i=='item:'..tostring(name) and card.requestedItem then
                    card.tipKey=nil;A.UI.RefreshLootTab()
                end
            end
        end
    elseif A.db then
        if event=='PLAYER_ENTERING_WORLD' or event=='PLAYER_GUILD_UPDATE' then A.Sync.SelectGuild() end
        if event=='PLAYER_ENTERING_WORLD' then A.HistorySync.World(name,success) end
        -- Coalesce roster events and refresh live identities for the UI.
        local world=event=='PLAYER_ENTERING_WORLD' or event=='PLAYER_GUILD_UPDATE'
        if world and A.UI and A.UI.CreateMinimapButton then A.UI.CreateMinimapButton() end
        scheduleRoster(world,world or event=='GUILD_ROSTER_UPDATE')
    end
end)
