-- Native numerical calculation of the legacy conditional grammar.
-- MQ forces a frame yield every few hundred Lua instructions, so this scans
-- with anchored C string searches instead of walking characters in Lua.
local find,sub,byte=string.find,string.sub,string.byte
local ops={['||']=1,['&&']=2,['==']=3,['!=']=3,['>=']=4,['<=']=4,['>']=4,['<']=4,['+']=5,['-']=5,['*']=6,['/']=6,['%']=6}
local function apply(op,a,b)
    if op=='||' then return (a~=0 or b~=0) and 1 or 0 end
    if op=='&&' then return (a~=0 and b~=0) and 1 or 0 end
    if op=='==' then return a==b and 1 or 0 end
    if op=='!=' then return a~=b and 1 or 0 end
    if op=='>' then return a>b and 1 or 0 end
    if op=='<' then return a<b and 1 or 0 end
    if op=='>=' then return a>=b and 1 or 0 end
    if op=='<=' then return a<=b and 1 or 0 end
    if op=='+' then return a+b end
    if op=='-' then return a-b end
    if op=='*' then return a*b end
    if op=='/' then return a/b end
    if op=='%' then return a%b end
    error(op)
end
local function calc(str)
    local p,len=1,#str
    local parse
    local function primary()
        p=find(str,'%S',p) or len+1
        local c=byte(str,p)
        if c==40 then
            p=p+1;local v=parse(1)
            p=find(str,'%S',p) or len+1
            if byte(str,p)~=41 then error(str) end
            p=p+1;return v
        end
        if c==33 then p=p+1;return primary()==0 and 1 or 0 end
        if c==45 then p=p+1;return -primary() end
        local a,b=find(str,'^%d+%.?%d*',p)
        if not a then a,b=find(str,'^%.%d+',p) end
        if not a then error('Invalid arithmetic: '..str..' at '..p) end
        p=b+1;return tonumber(sub(str,a,b))
    end
    parse=function(min)
        local a=primary()
        while true do
            p=find(str,'%S',p) or len+1
            local op=sub(str,p,p+1)
            local level=ops[op]
            if not level then op=sub(str,p,p);level=ops[op] end
            if not level or level<min then break end
            p=p+#op;a=apply(op,a,parse(level+1))
        end
        return a
    end
    local v=parse(1)
    if find(str,'%S',p) then error('Unparsed expression: '..str) end
    return v
end
return calc
