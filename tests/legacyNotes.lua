-- Build a protocol 9, v5 journal entry exactly as a legacy officer would.
-- Use the real validation, storage and projection paths, independent of how
-- the current client publishes directory changes.
local function resumeWriter(c,e)
 local s,pk,by=c.Sync,e.body.pk,e.body.by
 assert(by==c.Compat.FullNameKey(c.Compat.Actor()) and s.high[pk].id==e.id)
 -- Only the fixture writer resumes an old session. Network clients retain
 -- normal stream rotation, including after a simulated reload.
 s.own={pk=pk,by=by,tip=e.id,tag=tonumber(pk:sub(1,8),16)}
end
return function(c,rows,clockOffset)
 local s,C=c.Sync,c.Compat
 local by=C.FullNameKey(C.Actor())
 local key=s.scope..'\031protocol9\031'..by
 local streams=c.db.historyWriterStreams or {}
 c.db.historyWriterStreams=streams
 local pk=streams[key] or c.HistoryHash.Hash(c.Backup.Encode({'legacy fixture',key}))
 streams[key]=pk
 local deps={}
 for writer,head in pairs(s.high) do deps[writer]=head.id end
 local body={proto=9,v=5,season=c.season,g=s.scope,pk=pk,by=by,
    seq=s.high[pk] and s.high[pk].n+1 or 1,
    clock=math.max(s.maxClock,s.noteClock or 0)+1+(clockOffset or 0),
    deps=deps,op={mainNotes=c.Model.Copy(rows)}}
 local e={body=body,id=c.HistoryHash.Hash(c.Backup.Encode(body))}
 s.FullCheck(e)
 assert(s.FullPut(e)=='add')
 s.FullRebuild(true)
 while s.projectJob do s.StepProjection(math.huge) end
 assert(not s.store.needsProjection and s.lastEntry.id==e.id)
 resumeWriter(c,e)
 return e
end,resumeWriter
