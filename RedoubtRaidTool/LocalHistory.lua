local _,A=...
local L={};A.LocalHistory=L

function L.Recovery(d)
    local db=A.db
    local lock=db and db.localHistoryRecovery and db.localHistoryRecovery[db.profile]
    if lock and d and d==db.profiles[db.profile] and lock.season==d.season then return lock end
end

-- Keep only sequence high-water marks: reusing an existing officer key at
-- sequence 1 after a local reset would create a fork in other guild members' journals.
local function watermark(heads,e)
    local b=type(e)=='table' and e.body
    if type(b)=='table' and A.HistoryHash.ValidHex(b.pk,64) and type(b.seq)=='number'
        and b.seq>=1 and b.seq<=9007199254740991 and b.seq%1==0 then
        heads[b.pk]=math.max(heads[b.pk] or 0,b.seq)
    end
end

-- Only a local button can queue this operation. Execute on next addon load,
-- before any roster, history, trade, timer or sync handler can reuse old state.
function L.Request(expected,word)
    assert(word=='DELETE','Type DELETE to clear local history.')
    local db=A.db
    assert(db and A.Data()==expected and db.profiles[db.profile]==expected and not db.pendingLocalHistoryClear,'Profile changed. Reopen Settings.')
    local s=A.Sync
    assert(not (s and s.d==expected and next(s.created or {})),
        'A local change is still being saved. Try again after it completes.')
    assert(not (InCombatLockdown and InCombatLockdown()),'Leave combat before reloading the interface.')
    local reload=ReloadUI or (C_UI and C_UI.Reload)
    assert(type(reload)=='function','UI reload is unavailable. Nothing was cleared.')
    db.pendingLocalHistoryClear={profile=db.profile,season=expected.season}
    local ok,err=pcall(reload)
    if not ok then db.pendingLocalHistoryClear=nil;error(err) end
end

function L.ApplyRequested(db)
    local req=db.pendingLocalHistoryClear;if not req then return false end
    local name=db.profile;local d=db.profiles and db.profiles[name]
    if type(req)~='table' or req.profile~=name or type(name)~='string' or not d
        or req.season~=d.season or req.season~=A.season then db.pendingLocalHistoryClear=nil;return false end
    local g=d.guildSync
    local fresh=A.Model.New();fresh.guildSnapshot=d.guildSnapshot
    if g and g.guild then fresh.guildSync={v=3,guild=g.guild,scope=g.scope,season=d.season,entries={},mainLabels=A.MainDirectory.Keep(g,d.season)} end
    local guards=db.localHistoryRecovery or {};local old=guards[name]
    if old and old.season~=d.season then guards[name]=nil;old=nil end
    local heads=old and old.heads or {};local highClock=old and old.clock or 0
    for _,e in pairs(g and g.entries or {}) do watermark(heads,e);highClock=math.max(highClock,tonumber(e.body and e.body.clock) or 0) end
    local hadHistory=next(heads) or (g and (next(g.entries or {}) or g.damaged or g.inbox)) or next(d.ledger or {})
        or next(d.raids or {}) or next(d.lootSessions or {}) or next(d.players or {})
    if hadHistory or old then
        guards[name]={season=d.season,heads=heads,clock=highClock,rules=d.rules or (old and old.rules)}
        db.localHistoryRecovery=guards
    end
    -- Group raid memories contain replicated drops/bids. Remove only keys for
    -- this profile; a different profile may share the same local SavedVariables.
    for _,map in ipairs({'groupRuns','localBreaks'}) do
        for key in pairs(db[map] or {}) do
            local profile=type(key)=='string' and key:match('^(.*):[^:]*$')
            if profile==name then db[map][key]=nil end
        end
    end
    db.lootCountdown=nil -- singleton for the active profile
    if db.preImportBackup and db.preImportBackup.profile==name then db.preImportBackup=nil end
    -- Start a fresh writer stream after an explicit wipe, without reusing sequence 1.
    -- journalIDs (business event IDs) deliberately retain their high-water marks.
    if db.historyWriterStreams and g and g.scope then
        local prefix=g.scope..'\031'
        for k in pairs(db.historyWriterStreams) do if k:sub(1,#prefix)==prefix then db.historyWriterStreams[k]=nil end end
    end
    db.profiles[name]=fresh;db.pendingLocalHistoryClear=nil
    return true
end

-- Called after a successful history comparison, never on a timeout or during
-- discovery. Stream heads cover contiguous, linked, applied records.
function L.Reconciled()
    local s=A.Sync;local lock=L.Recovery(s.d);if not lock then return end
    local g=s.store
    if not s.bound or not g or g.damaged or g.needsProjection or g.inbox or g.openReceipts or
        next(s.staged or {}) or next(s.verifying or {}) or not next(g.entries or {}) then return end
    for pk,n in pairs(lock.heads) do if not s.head[pk] or s.head[pk].n<n then return end end
    A.db.localHistoryRecovery[A.db.profile]=nil
    s.notesScanned=nil;s.scanAt=nil;A.MainDirectory.observed=nil;A.MainDirectory.observedStore=nil;s.displayView=nil
end
L.readOnly='Local history was cleared. Sync with a guild member who has the missing history before making guild changes.'
