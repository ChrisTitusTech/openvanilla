-- Native numerical calculation of the legacy conditional grammar.
local function calc(str)
    local ops={['||']=1,['&&']=2,['==']=3,['!=']=3,['>=']=4,['<=']=4,['>']=4,['<']=4,['+']=5,['-']=5,['*']=6,['/']=6,['%']=6}
    local p=1
    local function skip() while str:sub(p,p):match('%s') do p=p+1 end end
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
    local parse
    local function primary()
        skip()
        local c=str:sub(p,p)
        if c=='(' then p=p+1;local v=parse(1);skip();assert(str:sub(p,p)==')',str);p=p+1;return v end
        if c=='!' then p=p+1;return primary()==0 and 1 or 0 end
        if c=='-' then p=p+1;return -primary() end
        local token=str:sub(p):match('^%d+%.?%d*') or str:sub(p):match('^%.%d+')
        assert(token,'Mock invalid arithmetic: '..str..' at '..p)
        p=p+#token;return tonumber(token)
    end
    parse=function(min)
        local a=primary()
        while true do
            skip();local op=str:sub(p,p+1)
            if not ops[op] then op=str:sub(p,p) end
            if not ops[op] or ops[op]<min then break end
            p=p+#op;a=apply(op,a,parse(ops[op]+1))
        end
        return a
    end
    local v=parse(1);skip();assert(p>#str,'Unparsed mock expression: '..str);return v
end
return calc
