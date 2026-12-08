-- Lua 5.3 (texlua); prove all 256 bits survive for new peers and legacy encoding stays readable.
local A={};assert(loadfile('RedoubtRaidTool/Wire.lua'))('RRT',A)
for i=0,255 do
 local parts={};for j=0,31 do parts[#parts+1]=('%02x'):format((i+j*53)%256) end
 local id=table.concat(parts);local m={id,id,{[id]=id},'!'..id,id:sub(1,63)}
 local old=A.Wire.Encode(m);local new=A.Wire.Encode(m,nil,true)
 local d=A.Wire.Decode(new);assert(d[1]==id and d[2]==id and d[3][id]==id and d[4]=='!'..id and d[5]==m[5])
 assert(A.Wire.Decode(old)[3][id]==id and #new<#old)
end
assert(not pcall(A.Wire.Decode,'!'..string.rep('A',42)..'B'))
print('PASS: 256 complete identifier round trips including dictionary keys/repeats and legacy format')
