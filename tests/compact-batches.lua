-- End-to-end codec coverage for gaps, multi-officer dependencies and fractional GP.
local A={};for _,f in ipairs({'Compat','Rules','Model','Backup','HistoryHash','Journal','Wire','Deflate','Compact'}) do
 assert(loadfile('RedoubtRaidTool/'..f..'.lua'))('RRT',A)
end
local me,other=string.rep('f',64),string.rep('a',64)
local function hash(x)return A.HistoryHash.Hash(A.Backup.Encode(x))end
local rows={}
for i=1,20 do
 local pk=i<12 and me or other;local seq=i+(i>8 and 2 or 0)
 local parent=rows[i-1] and rows[i-1].id
 local body={proto=9,v=3,season=A.season,g='Example Guild',seq=seq,clock=seq+11,by=pk==me and 'first' or 'second',pk=pk,deps={[pk]=parent,[pk==me and other or me]=i<9 and other or me}}
 body.op={events={{kind='points',scope='main',currency=i%2==0 and 'ep' or 'gp',delta=i%2==0 and -.25 or 25,
 season=A.season,actor=body.by,actorMain='Guildie',main='Test'..i%5,reason='test '..i%2,manual=1,manualRank='Member',time=i,id=i+200,syncExplicitScope=true}}}
 rows[i]={body=body,id=hash(body)}
end
local q=A.Compact84;local payload,n=q.Batch(rows);assert(payload:sub(1,1)=='m');assert(A.Journal.Equal(rows,q.Unbatch(payload,n)))
rows[2].body.op={rules={rank='test'}};rows[2].id=hash(rows[2].body)
payload,n=q.Batch(rows);assert(payload:sub(1,1)=='g');assert(A.Journal.Equal(rows,q.Unbatch(payload,n)))
local def=A.Deflate;local oversized=def:EncodeForPrint(def:CompressDeflate(string.rep('X',32000)))
assert(not pcall(q.Unbatch,'g'..oversized,50))
print('PASS: ledger batches with mixed writers and gaps; generic fallback; bounded decompression')

local first,nn=q.Batch85(rows);assert(first:sub(1,1)=='c')
assert(A.Journal.Equal(rows,q.Unbatch85(first,nn)))
rows[2].body.op={unknown={bytes=string.char(1,2,127,254,255)..'|',value=false,[5]='sparse'}}
rows[2].id=hash(rows[2].body);first,nn=q.Batch85(rows)
assert(A.Journal.Equal(rows,q.Unbatch85(first,nn)))
assert(not pcall(q.Unbatch85,first,nn+1))
assert(not pcall(q.Unbatch85,first:sub(1,math.floor(#first/2)),nn))
print('PASS: mixed column batches, unknown fields, binary payload and damaged transfer')
