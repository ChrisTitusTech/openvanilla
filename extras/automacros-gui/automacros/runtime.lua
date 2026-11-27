-- Shared Lua state, macro-compatible TLO expressions, native scheduling and commands.
-- The legacy macro interpreter is not used. MQ's expression parser is used for
-- game TLOs and arithmetic, preserving the original spell-selection semantics.
local mq = require('mq')
local Obs = require('automacros.observer')
local Camp = require('automacros.camp')
local Travel = require('automacros.travel')
local Quests = require('automacros.quests')
local calculate = require('automacros.expression')
local R = {}
R.__index = R

local function trim(v) return (tostring(v or ''):gsub('^%s+', ''):gsub('%s+$', '')) end
local function clean(v)
    v = trim(v)
    if v:sub(1,1) == '"' and v:sub(-1) == '"' then return v:sub(2,-2) end
    return v
end
local function text(v)
    if v == nil then return 'NULL' end
    if type(v) == 'boolean' then return v and 'TRUE' or 'FALSE' end
    return tostring(v)
end
local function number(v)
    local s = text(v):lower()
    if s == 'true' then return 1 end
    if s == 'false' or s == 'null' then return 0 end
    return tonumber(v) or 0
end
local function duration(v)
    local s = trim(v):lower()
    if s:sub(-2) == 'ms' then return number(s:sub(1,-3)) end
    if s:sub(-1) == 's' then return number(s:sub(1,-2))*1000 end
    if s:sub(-1) == 'm' then return number(s:sub(1,-2))*60000 end
    return number(s)*100
end
local function args(line)
    local out, i = {}, 1
    while i <= #line do
        while i <= #line and line:sub(i,i):match('%s') do i=i+1 end
        if i > #line then break end
        if line:sub(i,i) == '"' then
            local j = line:find('"', i+1, true)
            assert(j, 'Unterminated quoted argument: '..line)
            out[#out+1] = line:sub(i+1,j-1); i=j+1
        else
            local j = line:find('%s',i) or (#line+1)
            out[#out+1] = line:sub(i,j-1); i=j
        end
    end
    return out
end

-- Cache parsed interpolation templates, not game values.
local templates = {}
local function compile(str)
    if templates[str] then return templates[str] end
    local parts, pos = {}, 1
    while pos <= #str do
        local a = str:find('${', pos, true)
        if not a then parts[#parts+1]=str:sub(pos); break end
        if a>pos then parts[#parts+1]=str:sub(pos,a-1) end
        local d,i=1,a+2
        while i<=#str and d>0 do
            local c=str:sub(i,i)
            if str:sub(i,i+1)=='${' then d=d+1; i=i+2
            elseif c=='}' then d=d-1; i=i+1
            else i=i+1 end
        end
        assert(d==0,'Unbalanced TLO expression: '..str)
        parts[#parts+1]={parts=compile(str:sub(a+2,i-2))}
        pos=i
    end
    templates[str]=parts
    return parts
end
local function numericExpression(s)
    return (s:gsub('%f[%a][Tt][Rr][Uu][Ee]%f[%A]','1')
             :gsub('%f[%a][Ff][Aa][Ll][Ss][Ee]%f[%A]','0')
             :gsub('%f[%a][Nn][Uu][Ll][Ll]%f[%A]','0'))
end

function R.new(shared, class, character)
    local self=setmetatable({vars={}, funcs={}, aliases={}, binds={}, events={}, chat={},
        queue={}, scheduled={}, last='NULL', running=true, queryResults={}, character=character,
        counts={queries=0, queryTimeouts=0, castRequests=0}, logThrottle={}}, R)
    for _,module in ipairs({shared,class}) do
        for k,v in pairs(module) do
            if type(v)=='function' then self.funcs[k]=v end
        end
        for _,event in ipairs(module.events or {}) do self.events[#self.events+1]=event end
        for k,v in pairs(module.binds or {}) do self.binds[k]=v end
        for _,v in ipairs(module.chat or {}) do self.chat[#self.chat+1]=v end
    end
    local root=(mq.configDir or '.'):gsub('[^/\\]+[/\\]?$','')
    self.logPath=root..'Logs/automacros/auto_LUA_'..character..'.log'
    self.fallbackLog=(mq.configDir or '.')..'/automacros/auto_LUA_'..character..'.log'
    return self
end

function R:log(message)
    local f=io.open(self.logPath,'a') or io.open(self.fallbackLog,'a')
    if not f then print('[AutoLua] Unable to open log: '..message); return end
    f:write(os.date('[%Y/%m/%d %H:%M:%S] '),message,'\n')
    f:close()
end

function R:logAction(key,message)
    local now=mq.gettime()
    if not self.logThrottle[key] or now-self.logThrottle[key]>=2000 then
        self.logThrottle[key]=now
        self:log(message)
    end
end

function R:frame(params,...)
    local values={...}
    local scope={}
    for i,p in ipairs(params) do
        self:store(scope,p[1],p[2],values[i] or (p[2]=='int' and '0' or 'NULL'))
    end
    return scope
end
function R:store(tab,name,typ,value)
    typ=typ:lower()
    local v
    if typ=='timer' then v=mq.gettime()+math.max(0,duration(value))
    elseif typ=='int' then local n=number(value);v=n<0 and math.ceil(n) or math.floor(n)
    elseif typ=='float' or typ=='double' then v=number(value)
    elseif typ=='bool' then v=number(value)~=0
    else v=clean(value);if v=='' then v='NULL' end end
    tab[name:lower()]={typ=typ,value=v}
end
function R:entry(s,name)
    name=name:lower()
    return s[name] or self.vars[name]
end
function R:get(s,name)
    local v=self:entry(s,name)
    if not v then return nil end
    if v.typ=='timer' then return math.max(0,math.ceil((v.value-mq.gettime())/100)) end
    return v.value
end
function R:set(s,name,value)
    local key=name:lower()
    local tab=s[key] and s or self.vars
    local entry=tab[key]
    assert(entry,'Undefined Lua migration variable: '..name)
    self:store(tab,name,entry.typ,value)
end
function R:declare(s,line)
    local expanded=self:expand(s,line)
    local name,typ,scope,value=expanded:match('^(%S+)%s+(%S+)%s+(%S+)%s*(.*)$')
    assert(name and (scope=='local' or scope=='outer' or scope=='global'),'Unsupported declaration: '..expanded)
    local tab=scope=='local' and s or self.vars
    if value=='' then value=typ=='string' and 'NULL' or '0' end
    self:store(tab,name,typ,value)
end
function R:assign(s,line,calculate)
    local expanded=self:expand(s,line)
    local name,value=expanded:match('^(%S+)%s*(.*)$')
    assert(name,'Invalid assignment: '..expanded)
    if calculate then value=self:calc(value) end
    self:set(s,name,value)
end

function R:calc(expr)
    expr=numericExpression(trim(expr))
    local n=tonumber(expr)
    if n then return n end
    local ok,value=pcall(calculate,expr)
    if ok then return value end
    -- Keep uncommon MQ operators compatible; invalid expressions fail closed.
    local result=mq.parse('${Math.Calc['..expr..']}')
    if tonumber(result) then return tonumber(result) end
    self.badExpressions=self.badExpressions or {}
    if not self.badExpressions[expr] then
        self.badExpressions[expr]=true
        self:log('Invalid condition: '..expr)
    end
    return number(result)
end
function R:resolve(s,expr)
    local lower=expr:lower()
    if lower=='macro.return' then return self.last end
    local defined=expr:match('^[Dd]efined%[(.*)%]$')
    if defined then return self:entry(s,defined) and 'TRUE' or 'FALSE' end
    local direct=self:entry(s,expr)
    if direct then return text(self:get(s,expr)) end
    local name,member=expr:match('^([%w_]+)%.(.+)$')
    if name and self:entry(s,name) then
        local v=text(self:get(s,name))
        local kind,arg=member:match('^(%w+)%[(.*)%]$')
        kind=kind and kind:lower()
        if member:lower()=='length' then return tostring(#v) end
        if kind=='equal' then return text(v:lower()==arg:lower()) end
        if kind=='notequal' then return text(v:lower()~=arg:lower()) end
        if kind=='find' then return tostring(v:lower():find(arg:lower(),1,true) or 0) end
        return mq.parse('${String['..v..'].'..member..'}')
    end
    -- DanNet query results are cached by our native, bounded Lua request only.
    local peer,field,query=expr:match('^[Dd]an[Nn]et%[(.-)%]%.(%w+)%[(.*)%]$')
    if peer and (field:lower()=='qreceived' or field:lower()=='q') then
        local result=self.queryResults[peer:lower()..'\0'..query]
        if field:lower()=='qreceived' then return result and '1' or '0' end
        return result and result.value or 'NULL'
    end
    local disc=expr:match('^Me%.CombatAbilityReady%[(.*)%]$')
    if disc and self.warriorReady then return text(self.warriorReady(disc)) end
    local calc=expr:match('^[Mm]ath%.[Cc]alc%[(.*)%]$')
    if calc then return text(self:calc(calc)) end
    return mq.parse('${'..expr..'}')
end
function R:render(s,parts)
    local out={}
    for i,part in ipairs(parts) do
        out[i]=type(part)=='string' and part or text(self:resolve(s,self:render(s,part.parts)))
    end
    return table.concat(out)
end
function R:expand(s,line) return self:render(s,compile(line)) end
function R:number(s,line) return number(self:expand(s,line)) end
function R:condition(s,line) return self:calc(self:expand(s,line))~=0 end
function R:delay(s,t,expr)
    local ms=math.min(3600000,math.max(0,duration(self:expand(s,t))))
    if self.tankMonitor and self.activeCast and expr=='${Cast.Status.Equal[I]}' then
        local preempt=false
        mq.delay(ms,function()
            local idle=mq.parse('${Cast.Status}')=='I'
            if self.tankMonitor(self,not idle) then preempt=true;return true end
            return idle
        end)
        if preempt then
            self:command({},'/interrupt')
            mq.delay(1000,function() return mq.parse('${Cast.Status}')=='I' end)
        end
    elseif expr=='' then mq.delay(ms)
    else mq.delay(ms,function() return self:condition(s,expr) end) end
end
local startupPhases={
    varsetup='Loading shared settings and plugins',
    classvarsetup='Loading class settings',
    setupspells='Preparing spells and abilities',
    zoning='Waiting for zone to settle',
}

function R:call(name,...)
    local key=name:lower()
    local f=assert(self.funcs[key],'Missing routine '..name)
    if key=='classmainloop' then
        if Travel.tick(self) then return end
        Camp.beforePulse(self)
    end
    local startup=self.gui and not self.gui.ready and startupPhases[key]
    if startup then self.gui:setPhase(startup) end
    local cast=name:lower()=='autocastmemorized'
    local discipline=name:lower()=='discqueue' or name:lower()=='discnow'
    local target,hp
    if cast then
        target=self:expand({},'${Target.CleanName}')
        hp=self:expand({},'${Target.PctHPs}')
        self.activeCast={spell=tostring((...)),targetId=tonumber(mq.parse('${Target.ID}')) or 0}
    end
    local result=f(self,...)
    if startup and key=='classvarsetup' then
        self.gui.loaded=true
        self.gui:setPhase('Settings loaded; preparing controls')
    elseif startup and key=='setupspells' then
        self.gui:setPhase('Spell and ability setup complete')
    end
    if cast then
        local spell=tostring((...))
        local after=self:expand({},'${Target.PctHPs}')
        self.activeCast=nil
        self:logAction('cast:'..spell..':'..text(result)..':'..target,
            'Cast result='..text(result)..' spell='..spell..' target='..target..
            ' hp_before='..hp..' hp_after='..after)
    end
    if discipline and result~="PENDING" and result~="SKIPPED" then
        local spell=tostring((...))
        local active=self:expand({},'${Me.ActiveDisc.Name}')
        local ready=self:expand({},'${Me.CombatAbilityReady['..spell..']}')
        local hpNow=self:expand({},'${Me.PctHPs}')
        self:logAction('disc:'..spell,'Discipline check spell='..spell..' active='..active..
            ' ready_after='..ready..' hp='..hpNow)
    end
    self.last=text(result)
    return result
end
function R:invoke(s,name,arguments)
    return self:call(name,unpack(args(self:expand(s,arguments))))
end

function R:query(peer,query,timeout)
    local key=peer:lower()..'\0'..query
    self.queryResults[key]=nil
    self.counts.queries=self.counts.queries+1
    local function stamp()
        local ok,value=pcall(function() return mq.TLO.DanNet(peer).QReceived(query)() end)
        return ok and number(value) or 0
    end
    local before=stamp()
    local function received()
        local current=stamp()
        return current>0 and current~=before
    end
    -- The tank is local or a connected DanNet peer. This is a read-only query.
    mq.cmd('/dquery '..peer..' -q "'..query..'" -t '..timeout)
    mq.delay(math.max(100,math.min(2000,duration(timeout))),received)
    if received() then
        local ok,value=pcall(function() return mq.TLO.DanNet(peer).Q(query)() end)
        if ok then
            self.queryResults[key]={value=text(value)}
            return
        end
    end
    self.counts.queryTimeouts=self.counts.queryTimeouts+1
    self:log('DanNet query unavailable peer='..peer..' query='..query)
end

function R:stop(reload)
    local anchor=reload and Camp.reloadAnchor(self)
    self.running=false
    Quests.shutdown(self)
    if Travel.shutdown(self) and self:get({},'changetoini')==1 and self.funcs.inichanges then self:call('inichanges') end
    Camp.shutdown(self)
    if self.funcs.onstop then self:call('onstop') end
    Obs.dropAll(self)
    self:log('Stopped')
    if reload then
        -- MQ's native timer survives this runtime. Schedule only after
        -- cleanup, which may yield across several frames in a slow client.
        local restart='/timed 10 /lua run automacros'
        if anchor then
            -- Prefix the coordinates so negative values cannot be parsed
            -- as command-line options by MQ's /lua run parser.
            restart=restart..string.format(' reload camp=%.6f,%.6f,%.6f,%d',anchor.y,anchor.x,anchor.z,anchor.zone)
        end
        mq.cmd(restart)
    end
    mq.exit()
end
function R:enqueue(name,...)
    self.queue[#self.queue+1]={name=name,args={...}}
end
function R:pump()
    if self.reloadCamp then
        local anchor=self.reloadCamp;self.reloadCamp=nil
        Camp.restoreReload(self,anchor)
    end
    if self.gui and not self.gui.ready then
        self.gui.loaded=true
        self.gui.ready=true
        self.gui:setPhase('Ready')
    end
    mq.doevents()
    local pending=self.queue
    self.queue={}
    for _,job in ipairs(pending) do
        if job.name=='@command' then self:dispatch(unpack(job.args))
        elseif job.name=='@gui' then self.gui:apply(unpack(job.args))
        else self:call(job.name,unpack(job.args)) end
    end
    Quests.tick(self)
    local now=mq.gettime()
    for i=#self.scheduled,1,-1 do
        local job=self.scheduled[i]
        if job.due<=now then
            table.remove(self.scheduled,i)
            self:command(job.scope,job.command)
        end
    end
end
function R:dispatch(name,...)
    name=(name or 'help'):lower():gsub('^/','')
    local rest=table.concat({...},' ')
    if name=='gui' then
        if self.gui then self.gui.open=true
        else print('[AutoLua] GUI unavailable') end
        return
    end
    if name=='stop' then return self:stop() end
    if name=='status' then
        print('[AutoLua] '..self.character..' DanNet queries='..self.counts.queries..' timeouts='..self.counts.queryTimeouts..' castRequests='..self.counts.castRequests)
        return
    end
    if name=='help' then
        local names={'stop','status','gui'}
        for n in pairs(self.aliases) do names[#names+1]=n end
        for n in pairs(self.binds) do names[#names+1]=n end
        table.sort(names);print('[AutoLua] /autolua '..table.concat(names,', '));return
    end
    if self.aliases[name] then
        self:command({},self.aliases[name]..(rest~='' and ' '..rest or ''))
    elseif self.binds[name] then
        self:call(self.binds[name],...)
    else print('[AutoLua] Unknown command; /autolua help') end
end

function R:command(s,line)
    line=trim(line)
    if line:match('^/squelch%s+/alias%s') or line:match('^/noparse%s+/alias%s') then
        local name,body=line:match('/alias%s+/(%S+)%s+(.*)$')
        assert(name and body,'Invalid alias: '..line)
        self.aliases[name:lower()]=body
        return
    end
    if line:match('^/multiline%s+;') then
        for command in line:gmatch('[^;]+') do
            command=trim(command)
            if command~='/multiline' and command~='' then self:command(s,command) end
        end
        return
    end
    if line:match('^/docommand%s+') then return self:command(s,line:gsub('^/docommand%s+','')) end
    local expanded=self:expand(s,line)
    local cmd,rest=expanded:match('^/(%S+)%s*(.*)$')
    assert(cmd,'Invalid expanded command: '..expanded)
    cmd=cmd:lower()
    if cmd=='varset' or cmd=='varcalc' then
        -- Already expanded; do not reparse substituted strings.
        local name,value=rest:match('^(%S+)%s*(.*)$')
        self:set(s,name,cmd=='varcalc' and self:calc(value) or value)
    elseif cmd=='declare' then self:declare(s,rest)
    elseif cmd=='docommand' then self:command(s,rest)
    elseif cmd=='endmacro' then self:stop()
    elseif cmd=='doevents' then
        if rest=='flush' then mq.flushevents();self.queue={} else self:pump() end
    elseif cmd=='echo' then print('[AutoLua] '..rest)
    elseif cmd=='mqlog' then self:log(rest)
    elseif cmd=='timed' then
        local t,command=rest:match('^(%S+)%s+(.+)$')
        self.scheduled[#self.scheduled+1]={due=mq.gettime()+duration(t),scope=s,command=command}
    elseif cmd=='dquery' then
        local a=args(rest)
        assert(a[2]=='-q' and a[4]=='-t','Unsupported DanNet query shape')
        self:query(a[1],a[3],a[5])
    elseif self.binds[cmd] then self:call(self.binds[cmd],unpack(args(rest)))
    elseif cmd=='if' or cmd=='call' or cmd=='goto' or cmd=='return' or cmd=='macro' or cmd=='delay' or cmd=='for' or cmd=='next' then
        error('Unconverted macro command: '..expanded)
    else
        local action=expanded:gsub('^/squelch%s+','')
        if action:match('^/stick%s') then
            self.campStickOwned=not action:match('^/stick%s+off%s*$')
        end
        if action:match('^/cast%s') or action:match('^/casting%s') or action:match('^/disc%s') or
           action:match('^/alt%s+act%s') or action:match('^/doability%s') or action:match('^/useitem%s') then
            self.counts.castRequests=self.counts.castRequests+1
            self:logAction('request:'..action,'Action request='..action)
        end
        mq.cmd(expanded)
    end
end

function R:register()
    for i,event in ipairs(self.events) do
        local name,pattern=event[1],event[2]
        assert(mq.event('autolua_'..name..'_'..i,pattern,function(...) self:enqueue('event_'..name,...) end),
            'Unable to register AutoLua event '..name)
    end
    local patterns={tell="#1# tells you, '#2#'",group="#1# tells the group, '#2#'",raid="#1# tells the raid, '#2#'"}
    for _,kind in ipairs(self.chat) do
        local channel=kind
        local function chat(_,sender,message)
            self:enqueue('event_chat',channel,sender,message)
        end
        assert(mq.event('autolua_chat_'..channel,patterns[channel],chat),'Unable to register chat event')
        if channel=='tell' then
            assert(mq.event('autolua_chat_told',"#1# told you, '#2#'",chat),'Unable to register tell event')
        end
    end
    assert(mq.bind('/autolua',function(...) self:enqueue('@command',...) end),'Unable to register /autolua')
end

R.duration=duration
R.args=args
return R
