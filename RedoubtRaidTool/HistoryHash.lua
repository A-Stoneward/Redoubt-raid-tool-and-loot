local _,A=...
-- SHA-256 content IDs, independent of author identity.
local X={};A.HistoryHash=X
local bits=bit or bit32
local floor=math.floor
-- Only the isolated verification worker sets a deadline. WoW Lua 5.1 can
-- yield here: no pcall, metamethod or comparator is on that coroutine stack.
local function slice()
    if not X.deadline then return end
    X.steps=X.steps+1
    if X.steps>=96 or A.HistorySync.CPU()>=X.deadline then coroutine.yield() end
end
local function hex(s)return (s:gsub('.',function(c)return string.format('%02x',c:byte())end))end
local K={
0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2}
local U=4294967296
local function word(x)return string.char(floor(x/16777216)%256,floor(x/65536)%256,floor(x/256)%256,x%256)end
function X.Hash(s)
    local bx,ba,bn,sh=bits.bxor,bits.band,bits.bnot,bits.rshift
    local rr=bits.ror or bits.rrotate or function(x,n)return bits.bor(sh(x,n),bits.lshift(x,32-n))end
    local l=#s;s=s..string.char(128)..string.rep('\0',(55-l)%64)..word(floor(l/536870912))..word(l*8)
    local h={0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19}
    local w={}
    for pos=1,#s,64 do slice()
        for i=1,16 do local p=pos+(i-1)*4;local a,b,c,d=s:byte(p,p+3);w[i]=((a*256+b)*256+c)*256+d end
        for i=17,64 do local x,y=w[i-15],w[i-2];w[i]=(w[i-16]+bx(rr(x,7),rr(x,18),sh(x,3))+w[i-7]+bx(rr(y,17),rr(y,19),sh(y,10)))%U end
        local a,b,c,d,e,f,g,j=(unpack or table.unpack)(h)
        for i=1,64 do
            local t=(j+bx(rr(e,6),rr(e,11),rr(e,25))+bx(ba(e,f),ba(bn(e),g))+K[i]+w[i])%U
            local v=(bx(rr(a,2),rr(a,13),rr(a,22))+bx(ba(a,b),ba(b,c),ba(a,c)))%U
            j,g,f,e,d,c,b,a=g,f,e,(d+t)%U,c,b,a,(t+v)%U
        end
        local z={a,b,c,d,e,f,g,j};for i=1,8 do h[i]=(h[i]+z[i])%U end
    end
    for i=1,8 do h[i]=word(h[i])end;return hex(table.concat(h))
end
function X.ValidHex(x,n)return type(x)=='string' and #x==n and not x:find('[^0-9a-f]')end
