-- Native MacroQuest Actors transport. Only group members can exchange the
-- explicitly supported AutoLua messages; never execute remote command text.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read=tlo.str
local M={}
local function validName(s) return type(s)=='string' and s:match('^[%w_%-]+$') and s:lower()~='null' end
local function same(a,b) return type(a)=='string' and type(b)=='string' and a:lower()==b:lower() end
local function server() local s=read(TLO.EverQuest.Server());return validName(s) and s or nil end
local function roster(r)
    local names={}
    for i=1,math.min(5,tonumber(TLO.Group.Members()) or 0) do
        local e=TLO.Group.Member(i)
        local name=read(e.Name())
        if validName(name) and not same(name,r.character) and read(e.Mercenary())~='TRUE' then names[name:lower()]=name end
    end
    return names
end
local function member(r,name) return validName(name) and (same(name,r.character) or roster(r)[name:lower()]~=nil) end
local function senderMatches(r,s,name)
    return s and same(s.character,name) and same(s.server,server()) and member(r,name)
end
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<10000000 end
local function control(r,p,sender)
    if same(sender,r.character) then return false end
    if p.op=='pullselo' and read(TLO.Me.Class.ShortName())=='BRD' and
        (p.args==nil or (type(p.args)=='table' and next(p.args)==nil)) then
        r.pullSeloUntil=mq.gettime()+10000;r.seloNext=0
        return true
    end
    local op,a=p.op,p.args
    -- Actors serializes an empty Lua table as nil. Accept that wire form
    -- only for the explicitly supported argument-free controls.
    if op=='campoff' or op=='traveloff' or op=='mimicoff' then
        if a==nil or (type(a)=='table' and next(a)==nil) then
            -- Received travel stops are local; redispatching the public
            -- group-wide command would rebroadcast between every client.
            if op=='traveloff' then r:enqueue('@traveloff')
            else r:enqueue('@command',op) end
            return true
        end
        return false
    end
    if type(a)~='table' then return false end
    if op=='campcoords' and #a==4 and finite(a[1]) and finite(a[2]) and finite(a[3]) and finite(a[4]) and a[4]>0 and a[4]%1==0 then
        r:enqueue('@command',op,tostring(a[1]),tostring(a[2]),tostring(a[3]),tostring(a[4]));return true
    elseif op=='killlast' and #a==2 and finite(a[1]) and a[1]>0 and a[1]%1==0 and
        finite(a[2]) and a[2]>0 and a[2]%1==0 then
        r:enqueue('@killlast',a[1],a[2]);return true
    elseif op=='travelon' and #a==1 and same(a[1],sender) then
        r:enqueue('@command',op,sender);return true
    end
    return false
end
local function handle(r,m)
    local p,s=m.content,m.sender
    if type(p)~='table' or p.version~=1 then return end
    if not s or not senderMatches(r,s,s.character) then
        if p.kind~='notice' then m:reply({version=1,kind='unavailable'}) end
        return
    end
    if p.kind=='snapshot' then
        local snapshot=require('automacros.observer').snapshot(r,p.query)
        if snapshot then m:reply({version=1,kind='snapshot',query=p.query,fields=snapshot});return end
    elseif p.kind=='buff' then
        local spell=p.spell
        if type(spell)=='string' and #spell<=120 and spell:match("^[%w '%-%.]+$") and
            read(TLO.Me.Zoning())~='TRUE' and read(TLO.Me.Hovering())~='TRUE' then
            local value=read(TLO.Me.BuffDuration(spell).Raw()) or 'NULL'
            m:reply({version=1,kind='buff',spell=spell,value=value});return
        end
    elseif p.kind=='ping' then
        m:reply({version=1,kind='ping',character=r.character});return
    elseif p.kind=='control' then
        if control(r,p,s.character) then m:reply({version=1,kind='ack',op=p.op});return end
    elseif p.kind=='notice' then
        if type(p.text)=='string' and #p.text<=1000 then print('[AutoLua] '..p.text) end
        return
    end
    -- A negative application reply frees request callbacks even when the
    -- recipient is zoning, hasn't initialized its data or rejects a request.
    m:reply({version=1,kind='unavailable'})
end
function M.start(r)
    if r.actor then return true end
    local ok,actors=pcall(require,'actors')
    if not ok then r:log('Actors unavailable: '..tostring(actors));return false end
    local registered,a=pcall(actors.register,'autolua',function(m) handle(r,m) end)
    if not registered or not a then r:log('Actors mailbox unavailable: '..tostring(a));return false end
    r.actor=a;r:log('Actors mailbox registered')
    return true
end
function M.stop(r)
    if r.actor then r.actor:unregister();r.actor=nil end
end
function M.send(r,peer,p,callback)
    if not r.actor or not member(r,peer) then return false end
    local srv=server();if not srv then return false end
    p.version=1
    local address={character=peer,server=srv}
    if callback then
        local ok=pcall(function()
            r.actor:send(address,p,function(status,m)
                if status==0 and m and senderMatches(r,m.sender,peer) and type(m.content)=='table' and m.content.version==1 then
                    callback(m.content)
                else callback(nil) end
            end)
        end)
        return ok
    end
    return pcall(function() r.actor:send(address,p) end)
end
function M.broadcast(r,op,args)
    for _,peer in pairs(roster(r)) do
        local name=peer
        local sent=M.send(r,name,{kind='control',op=op,args=args},function(reply)
            if not reply or reply.kind~='ack' or reply.op~=op then r:log('Actors control unconfirmed op='..op..' peer='..name) end
        end)
        if not sent then r:log('Actors control unavailable op='..op..' peer='..name) end
    end
end
function M.notice(r,message)
    print('[AutoLua] '..message)
    for _,peer in pairs(roster(r)) do M.send(r,peer,{kind='notice',text=message}) end
end
function M.buff(r,peer,spell,timeout)
    local response,done
    if not M.send(r,peer,{kind='buff',spell=spell},function(p)
        if p and p.kind=='buff' and p.spell==spell and type(p.value)=='string' and (p.value=='NULL' or tonumber(p.value)) then response=p.value end
        done=true
    end) then return nil end
    mq.delay(timeout,function() return done==true end)
    return response
end
return M
