local _,A=...
-- Text LZ with a 4 KiB window. Literal '~' is doubled; ~abc encodes a
-- back-reference. Wire strings remain printable without a binary dependency.
local Z={rows=20,rawMax=24576,packedMax=6144};A.HistoryBatch=Z
local abc='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
local en,de={},{};for i=0,63 do en[i]=abc:sub(i+1,i+1);de[abc:byte(i+1)]=i end
function Z.Pack(s,step)
    local checkpoint=1;local dict,out={},{};local i,n,first=1,#s,1
    while i<=n do
        if step and i>=checkpoint then step();checkpoint=i+256 end
        local k=s:sub(i,i+3);local p=dict[k];dict[k]=i
        if p and #k==4 and i-p<=4096 then
            local l=4;while l<67 and i+l<=n and s:byte(p+l)==s:byte(i+l) do l=l+1 end
            if l>=5 then
                if first<i then out[#out+1]=(s:sub(first,i-1):gsub('~','~~')) end
                local d=i-p-1;out[#out+1]='~'..en[math.floor(d/64)]..en[d%64]..en[l-4]
                for j=i+1,i+l-1 do dict[s:sub(j,j+3)]=j end
                i=i+l;first=i
            else i=i+1 end
        else i=i+1 end
    end
    if first<=n then out[#out+1]=(s:sub(first):gsub('~','~~')) end
    return table.concat(out)
end
function Z.Unpack(s,n,step)
    assert(type(s)=='string' and #s<=Z.packedMax and type(n)=='number' and n>=1 and n<=Z.rawMax and n%1==0)
    local out,i,used={},1,0
    local checkpoint=1;while i<=#s do
        if step and i>=checkpoint then step();checkpoint=i+256 end
        local k=s:find('~',i,true) or (#s+1)
        assert(used+k-i<=n)
        for j=i,k-1 do used=used+1;out[used]=s:sub(j,j) end
        if k>#s then break end
        if s:sub(k+1,k+1)=='~' then used=used+1;assert(used<=n);out[used]='~';i=k+2
        else
            local a,b,c=s:byte(k+1,k+3);a,b,c=de[a],de[b],de[c];assert(a and b and c)
            local d,l=1+64*a+b,c+4;assert(d<=used and used+l<=n)
            for _=1,l do used=used+1;out[used]=out[used-d] end;i=k+4
        end
    end
    assert(used==n);return table.concat(out)
end
