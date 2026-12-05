-- Shared Lua state: script variables, routine dispatch, scheduling and commands.
-- Game data is read through mq.TLO (see automacros.tlo); no macro text is
-- interpreted here.
local mq = require('mq')
local Obs = require('automacros.observer')
local Bus = require('automacros.transport')
local Camp = require('automacros.camp')
local Travel = require('automacros.travel')
local Quests = require('automacros.quests')
local tlo = require('automacros.tlo')
local Cast = require('automacros.cast')
local Coord=require('automacros.coordination')
local TLO = tlo.TLO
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
    local n = tonumber(v)
    if n then return n end
    local s = text(v):lower()
    if s == 'true' then return 1 end
    return 0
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
    if not line:find('"',1,true) then
        for word in line:gmatch('%S+') do out[i]=word;i=i+1 end
        return out
    end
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

function R.new(shared, class, character)
    local self=setmetatable({vars={}, funcs={}, aliases={}, binds={}, events={}, chat={},
        queue={}, scheduled={}, last='NULL', running=true, character=character,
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

-- The log stays open and is flushed per line. It is reopened once a minute
-- so a rotated or deleted file is picked up again.
function R:log(message)
    local now=mq.gettime()
    local f=self.logFile
    if not f or now>=(self.logReopenAt or 0) then
        if f then f:close() end
        f=io.open(self.logPath,'a') or io.open(self.fallbackLog,'a')
        self.logFile=f;self.logReopenAt=now+60000
    end
    if not f then print('[AutoLua] Unable to open log: '..message); return end
    f:write(os.date('[%Y/%m/%d %H:%M:%S] '),message,'\n')
    f:flush()
end
-- High-volume detail (every request, sample and confirmation) is written
-- only when the Detailed log setting is on.
function R:trace(message)
    if self:read(nil,'logdetail')==1 then self:log(message) end
end
function R:traceAction(key,message)
    if self:read(nil,'logdetail')==1 then self:logAction(key,message) end
end
-- Wait between main-loop passes, from the Loop delay setting.
function R:pace()
    local ms=tonumber(self:read(nil,'loopdelay')) or 50
    mq.delay(math.max(10,math.min(100,ms)))
end
function R:closeLog()
    if self.logFile then self.logFile:close();self.logFile=nil end
end

function R:logAction(key,message)
    local now=mq.gettime()
    local throttle=self.logThrottle
    if not throttle[key] or now-throttle[key]>=2000 then
        -- Keys embed spawn IDs and names; drop expired ones in long sessions.
        self.logThrottleCount=(self.logThrottleCount or 0)+(throttle[key] and 0 or 1)
        if self.logThrottleCount>512 then
            local kept=0
            for k,at in pairs(throttle) do
                if now-at>=2000 then throttle[k]=nil else kept=kept+1 end
            end
            self.logThrottleCount=kept+1
        end
        throttle[key]=now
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
local function value(v)
    if v.typ=='timer' then return math.max(0,math.ceil((v.value-mq.gettime())/100)) end
    return v.value
end
function R:entry(s,name)
    name=name:lower()
    return s[name] or self.vars[name]
end
function R:get(s,name)
    local v=self:entry(s,name)
    if not v then return nil end
    return value(v)
end
-- Entry points for native routines: a variable by its lower-case name, a
-- declaration with its parts already separated, and a bounded wait.
function R:read(s,key)
    local v=(s and s[key]) or self.vars[key]
    if v then return value(v) end
end
function R:define(s,name,typ,scope,initial)
    assert(scope=='local' or scope=='outer' or scope=='global','Unsupported declaration: '..name)
    if initial==nil or initial=='' then initial=typ=='string' and 'NULL' or '0' end
    self:store(scope=='local' and s or self.vars,name,typ,initial)
end
function R:wait(t,predicate)
    local ms=math.min(3600000,math.max(0,type(t)=='number' and t or duration(t)))
    if predicate then mq.delay(ms,predicate) else mq.delay(ms) end
end
function R:abilityReady(name)
    if self.warriorReady then return self.warriorReady(name) end
    return TLO.Me.CombatAbilityReady(name)()
end
-- Wait for the current cast to end. While the cleric is casting, the tank monitor
-- may interrupt the spell for a more urgent heal. The monitor runs on the
-- script between short waits; delay predicates stay one-line state checks.
-- Drain only Kill Last controls while casting. A full pump here could
-- reenter healing, movement, or stop/reload routines in the middle of a cast.
function R:pumpCombatControls()
    local pending=self.queue
    self.queue={}
    for _,job in ipairs(pending) do
        if job.name=='@killlast' then Coord.killLast(self,unpack(job.args))
        elseif job.name=='@gui' and job.args[1]=='killLast' then self.gui:apply(unpack(job.args))
        elseif job.name=='@command' and job.args[1]=='killlast' then self:dispatch(unpack(job.args))
        else self.queue[#self.queue+1]=job end
    end
end
function R:waitCast(ms)
    local function idle() return not Cast.busy() end
    local deadline=mq.gettime()+ms
    while mq.gettime()<deadline do
        self:pumpCombatControls()
        local done=idle()
        if self.clericDPSCast and not require('automacros.cleric_melee').healthy(self) then
            require('automacros.cleric_melee').stop(self)
            Cast.stop(self);mq.delay(1000,idle);return 'CAST_INTERRUPTED'
        end
        if self.casting and self.casting.outcome=='CAST_INTERRUPTED' then
            mq.delay(1000,idle)
            return 'CAST_INTERRUPTED'
        end
        if self.tankMonitor and self.activeCast and self.tankMonitor(self,not done) then
            Cast.stop(self)
            mq.delay(1000,idle)
            return 'CAST_INTERRUPTED'
        end
        if done then return end
        mq.delay(20)
    end
end
function R:set(s,name,value)
    local key=name:lower()
    local tab=s[key] and s or self.vars
    local entry=tab[key]
    assert(entry,'Undefined Lua migration variable: '..name)
    self:store(tab,name,entry.typ,value)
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
        -- Character select, loading and zoning: game data is not usable.
        if TLO.MacroQuest.GameState()~='INGAME' then return end
        if self.travel and self.clericMelee then require('automacros.cleric_melee').stop(self) end
        if Travel.tick(self) then return end
        Coord.refresh(self)
        Camp.beforePulse(self)
    end
    local startup=self.gui and not self.gui.ready and startupPhases[key]
    if startup then self.gui:setPhase(startup) end
    local cast=key=='autocastmemorized'
    local discipline=key=='discqueue' or key=='discnow'
    local target,hp
    if cast then
        target=tlo.str(TLO.Target.CleanName())
        hp=tlo.str(TLO.Target.PctHPs())
        self.activeCast={spell=tostring((...)),targetId=tonumber(TLO.Target.ID()) or 0}
    end
    local result
    if self.contained and key=='classmainloop' then
        -- A failed pass must not end the script mid-fight; report and retry.
        local ok,err=xpcall(f,debug.traceback,self,...)
        if ok then result=err
        else
            self.activeCast=nil
            local now=mq.gettime()
            if now>=(self.nextErrorReport or 0) then
                self.nextErrorReport=now+30000
                self:log('ERROR '..tostring(err))
                print('[AutoLua] ERROR (continuing): '..tostring(err):match('^[^\n]*'))
            end
        end
    else result=f(self,...) end
    if startup and key=='classvarsetup' then
        self.gui.loaded=true
        self.gui:setPhase('Settings loaded; preparing controls')
    elseif startup and key=='setupspells' then
        self.gui:setPhase('Spell and ability setup complete')
    end
    if cast then
        local spell=tostring((...))
        local after=tlo.str(TLO.Target.PctHPs())
        self.activeCast=nil
        self:logAction('cast:'..spell..':'..text(result)..':'..target,
            'Cast result='..text(result)..' spell='..spell..' target='..target..
            ' hp_before='..hp..' hp_after='..after)
    end
    if discipline and result~="PENDING" and result~="SKIPPED" then
        local spell=tostring((...))
        local active=tlo.str(TLO.Me.ActiveDisc.Name())
        local ready=tlo.str(self:abilityReady(spell))
        local hpNow=tlo.str(TLO.Me.PctHPs())
        self:logAction('disc:'..spell,'Discipline check spell='..spell..' active='..active..
            ' ready_after='..ready..' hp='..hpNow)
    end
    self.last=text(result)
    return result
end
function R:queryBuff(peer,spell,timeout)
    self.counts.queries=self.counts.queries+1
    local result=Bus.buff(self,peer,spell,timeout)
    if result==nil then
        self.counts.queryTimeouts=self.counts.queryTimeouts+1
        self:log('Actors buff query unavailable peer='..peer..' spell='..spell)
    end
    return result
end

function R:stop(reload)
    local anchor=reload and Camp.reloadAnchor(self)
    self.running=false
    if self.clericMelee then require('automacros.cleric_melee').shutdown(self) end
    if self.warrior then require('automacros.warrior').stopCampReturn(self) end
    Quests.shutdown(self)
    if Travel.shutdown(self) and self:get({},'changetoini')==1 and self.funcs.inichanges then self:call('inichanges') end
    Camp.shutdown(self)
    if self.funcs.onstop then self:call('onstop') end
    if self.killTLORegistered and type(mq.RemoveTopLevelObject)=='function' then
        mq.RemoveTopLevelObject('AutoLuaKillTarget');self.killTLORegistered=false
    end
    Obs.dropAll(self)
    Bus.stop(self)
    self:log('Stopped')
    self:closeLog()
    if reload then
        -- MQ's native timer survives this runtime. Schedule only after
        -- cleanup, which may yield across several frames in a slow client.
        local restart='/timed 10 /lua run automacros'
        if anchor then
            -- Prefix the coordinates so negative values cannot be parsed
            -- as command-line options by MQ's /lua run parser.
            restart=restart..string.format(' reload camp=%.6f,%.6f,%.6f,%d',anchor.y,anchor.x,anchor.z,anchor.zone)
            if anchor.enabled==0 then restart=restart..',0' end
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
        elseif job.name=='@killlast' then require('automacros.coordination').killLast(self,unpack(job.args))
        elseif job.name=='@traveloff' then Travel.off(self)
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
        print('[AutoLua] '..self.character..' Actors queries='..self.counts.queries..' timeouts='..self.counts.queryTimeouts..' castRequests='..self.counts.castRequests)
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
    if self.clericMelee then require('automacros.cleric_melee').beforeCommand(self,line) end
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
    if line:match('^/docommand%s+') then return self:command(s,(line:gsub('^/docommand%s+',''))) end
    local cmd,rest=line:match('^/(%S+)%s*(.*)$')
    assert(cmd,'Invalid command: '..line)
    cmd=cmd:lower()
    if cmd=='varset' then
        local name,value=rest:match('^(%S+)%s*(.*)$')
        self:set(s,name,value)
    elseif cmd=='endmacro' then self:stop()
    elseif cmd=='doevents' then
        if rest=='flush' then mq.flushevents();self.queue={} else self:pump() end
    elseif cmd=='echo' then print('[AutoLua] '..rest)
    elseif cmd=='mqlog' then self:log(rest)
    elseif cmd=='timed' then
        local t,command=rest:match('^(%S+)%s+(.+)$')
        self.scheduled[#self.scheduled+1]={due=mq.gettime()+duration(t),scope=s,command=command}
    elseif self.binds[cmd] then self:call(self.binds[cmd],unpack(args(rest)))
    elseif cmd=='if' or cmd=='call' or cmd=='goto' or cmd=='return' or cmd=='macro' or cmd=='delay' or cmd=='for' or cmd=='next' or
        cmd=='varcalc' or cmd=='declare' then
        error('Unsupported macro command: '..line)
    else
        local action=line:gsub('^/squelch%s+','')
        if action:match('^/stick%s') then
            self.campStickOwned=not action:match('^/stick%s+off%s*$')
        end
        if action:match('^/cast%s') or action:match('^/casting%s') or action:match('^/disc%s') or
           action:match('^/alt%s+act%s') or action:match('^/doability%s') or action:match('^/useitem%s') then
            self.counts.castRequests=self.counts.castRequests+1
            self:traceAction('request:'..action,'Action request='..action)
        end
        mq.cmd(line)
    end
end

function R:register()
    Bus.start(self)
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
