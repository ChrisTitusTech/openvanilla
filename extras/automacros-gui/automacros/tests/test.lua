-- Offline deterministic tests. No MQ/game process is accessed.
-- Run from the Lua directory: luajit automacros/tests/test.lua
package.path='./?.lua;./?/init.lua;'..package.path

local mock={time=100000, commands={}, ini={}, events={}, binds={}, responses={}, actorSends={}, actorSnapshots={}, class='CLR', character='Tums', values={}}
local function n(v)
    if v=='TRUE' then return 1 end
    if v=='FALSE' or v=='NULL' then return 0 end
    return tonumber(v) or 0
end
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
local function split(s)
    local out={};for v in (s..','):gmatch('(.-),') do out[#out+1]=v end;return out
end
local function data(e)
    if mock.values[e]~=nil then return tostring(mock.values[e]) end
    if e:match('^Math.Calc%[') then return tostring(calc(e:sub(11,-2))) end
    local base,method,arg=e:match('^(.*)%.(Equal)%[(.*)%]$')
    if not base then base,method,arg=e:match('^(.*)%.(NotEqual)%[(.*)%]$') end
    if base then
        local v=data(base):lower()==arg:lower()
        if method=='NotEqual' then v=not v end
        return v and 'TRUE' or 'FALSE'
    end
    if e:match('^Bool%[') then local x=e:sub(6,-2):lower();return (x~='null' and x~='false' and x~='0' and x~='') and 'TRUE' or 'FALSE' end
    if e:match('^Int%[') then return tostring(n(e:sub(5,-2))) end
    if e:match('^Select%[') then
        local t=split(e:sub(8,-2));for i=2,#t do if t[i]:lower()==t[1]:lower() then return tostring(i-1) end end;return '0'
    end
    if e:match('^If%[') then
        local t=split(e:sub(4,-2));return calc(t[1])~=0 and t[2] or t[3]
    end
    local ini, suffix=e:match('^Ini%[(.-)%](.*)$')
    if ini then
        local t=split(ini);local v=mock.ini[t[2]..'/'..t[3]] or t[4] or 'NULL'
        if suffix=='' then return v end
    end
    if e:match('^String%[') then return e:match('^String%[(.-)%]') end
    if e=='Me.Class.ShortName' then return mock.class end
    if e=='MacroQuest.GameState' then return 'INGAME' end
    if e=='Me.Class' then return mock.class end
    if e=='Me.CleanName' or e=='Me.Name' then return mock.character end
    if e=='Me.ID' then return '1' end
    if e=='Me.NumGems' then return '13' end
    if e=='Me.Level' then return '106' end
    if e=='Me.XTarget[1].TargetType' then return 'Auto Hater' end
    if e=='Me.PctMana' or e=='Me.PctEndurance' or e=='Me.PctHPs' then return '100' end
    if e=='Me.CurrentMana' then return '100000' end
    if e=='Me.Standing' then return 'TRUE' end
    if e=='Me.CombatState' then return 'ACTIVE' end
    if e=='Group' then return '3' end
    if e=='Target.ID' then return '123' end
    if e=='Target.Name' then return 'Zeakus' end
    if e=='Target.Type' then return 'PC' end
    if e=='Stick.Status' then return 'OFF' end
    if e=='EverQuest.Server' then return 'erollisi' end
    if e:match('^Group.Member%[.*%]%.PctHPs$') then return '100' end
    if e:match('^Group.Member%[.*%]%.ID$') then return '123' end
    if e:match('^Group.Member%[.*%]%.Distance$') then return '200' end
    if e:match('^Plugin%[.*%]%.IsLoaded$') then return e:find('MQ2Twist',1,true) and 'FALSE' or 'TRUE' end
    if e:match('^Spell%[.*%]%.RankName$') then return e:match('^Spell%[(.*)%]%.RankName$') end
    return 'NULL'
end
local function parse(s)
    local expr=s:match('^%$%{(.*)%}$')
    assert(expr,'Expected expanded TLO: '..s)
    return data(expr)
end
-- mq.TLO over the same fixtures: a member chain rebuilds the expression text
-- ("Me.XTarget[1].ID") and an empty call returns its natively typed value.
-- As in MacroQuest, only a bare top-level object is lazy: indexing or taking
-- a member captures the game object at that moment, so a chain kept across
-- a delay or into a later pulse is stale. That is reported as an error.
local function typed(v)
    if v==nil or v=='NULL' then return nil end
    if v=='TRUE' then return true end
    if v=='FALSE' then return false end
    return tonumber(v) or v
end
local node,fake
local function fresh(self)
    local at=rawget(self,'at')
    if at and at~=mock.time then error('Stale TLO object: '..rawget(self,'path'),3) end
end
local nodeMeta={
    __index=function(self,member)
        fresh(self)
        return node(rawget(self,'path')..'.'..member,rawget(self,'at') or mock.time)
    end,
    __call=function(self,...)
        fresh(self)
        local path=rawget(self,'path')
        if select('#',...)==0 then return typed(fake.parse('${'..path..'}')) end
        local index={...}
        for i=1,#index do index[i]=tostring(index[i]) end
        return node(path..'['..table.concat(index,',')..']',rawget(self,'at') or mock.time)
    end,
}
node=function(path,at) return setmetatable({path=path,at=at},nodeMeta) end
local TLO=setmetatable({},{__index=function(_,name) return node(name) end})
fake={configDir='/nonexistent/config',gettime=function() return mock.time end,parse=parse,
    delay=function(ms,predicate) if not predicate or not predicate() then mock.time=mock.time+ms end end,
    cmd=function(s)
        mock.commands[#mock.commands+1]=s
        local sec,key,val=s:match('^/ini "[^"]+" "([^"]+)" "([^"]+)" "(.*)"$')
        if sec then mock.ini[sec..'/'..key]=val end
    end,doevents=function() end,flushevents=function() end,
    event=function(name,pattern,f) mock.events[name]={pattern=pattern,cb=f};return true end,
    bind=function(name,f) mock.binds[name]=f;return true end,
    exit=function() error('Mock exit') end,
    TLO=TLO}
-- Mock the public Actor API, preserving addressed messages, sender identity,
-- callback routing and the payload table. Actual local handlers are exercised
-- independently below; remote replies here model the game data fixtures.
package.loaded.actors={register=function(_,handler)
    local actor={handler=handler}
    function actor:send(address,p,callback)
        mock.actorSends[#mock.actorSends+1]={address=address,payload=p}
        if not callback then return end
        local reply
        if p.kind=='buff' then
            local v=mock.responses['Me.BuffDuration['..p.spell..'].Raw']
            if v~=nil then reply={kind='buff',spell=p.spell,value=v} end
        elseif p.kind=='ping' then reply={kind='ping',character=address.character}
        elseif p.kind=='control' then reply={kind='ack',op=p.op}
        elseif p.kind=='snapshot' then
            local v=mock.actorSnapshots[address.character:lower()..'|'..p.query]
            if v and v.connected and v.fields then reply={kind='snapshot',query=p.query,fields=v.fields} end
        end
        if reply then
            reply.version=1;callback(0,{sender={character=address.character,server=address.server},content=reply})
        else callback(-3,{}) end
    end
    function actor:unregister() self.closed=true end
    return actor
end}
package.loaded.mq=fake
local R=require('automacros.runtime')
local shared=require('automacros.shared')
local function eq(a,b,label) assert(a==b,(label or '')..': expected '..tostring(b)..', got '..tostring(a)) end
local function setup(class)
    mock.class=class:upper();mock.ini={}
    local r=R.new(shared,require('automacros.'..class),mock.character)
    r.log=function(self,message) self.messages=self.messages or {};self.messages[#self.messages+1]=message end
    -- Tests assert on detail lines as well.
    r.trace=function(self,message) self:log(message) end
    r.traceAction=function(self,key,message) self:logAction(key,message) end
    r:register()
    r:call('varsetup')
    r:call('classvarsetup')
    r:call('aliassetup')
    if r.funcs.classaliassetup then r:call('classaliassetup') end
    r:call('setupspells')
    r:call('classmainloop')
    return r
end
for _,class in ipairs({'clr','brd','war'}) do
    local r=setup(class)
    eq(r:get({},'spellmisc'),13,'gem count')
    eq(r:get({},'acverbose'),0,'default config')
    r:dispatch('meleeoff')
    eq(r:get({},'UseMelee'),0,'melee off')
    r:dispatch('meleeon')
    eq(r:get({},'UseMelee'),1,'melee on')
    r:dispatch('campradius','10')
    local prev=r:get({},'AutoCampRadius')
    r:dispatch('campradius','45')
    eq(r:get({},'AutoCampRadius'),45,'camp radius')
    assert(prev~=10)
    r:call('inichanges')
    eq(mock.ini['General/UseMelee'],'1','saved melee')
    eq(mock.ini['General/AutoCampRadius'],'45','saved radius')
    -- An item on the cursor must not crash classes other than the cleric.
    local cursor,free=mock.values['Cursor.ID'],mock.values['Me.FreeInventory']
    mock.values['Cursor.ID']='1234';mock.values['Cursor']='Rusty Dagger';mock.values['Me.FreeInventory']='5'
    r:call('bagmodrods')
    eq(r:get({},'ShitOnCursor'),'Rusty Dagger','cursor item remembered for '..class)
    mock.values['Cursor.ID']=cursor;mock.values['Cursor']=nil;mock.values['Me.FreeInventory']=free
    assert(mock.binds['/autolua'])
    print('PASS '..class..' initialization, spell selection, idle cycle, binds, INI save')
end

local bard=setup('brd')
mock.values['Me.Gem[Test Song]']='4'
mock.values['Spell[Test Song].MyCastTime.Raw']='3000'
bard:call('songqueue','Test Song')
eq(mock.commands[#mock.commands],'/cast 4','bard song cast')
eq(bard:get({},'castready'),35,'bard song delay')
local field='Field Protector Rk. II'
local fieldDuration='Me.BuffDuration['..field..'].Raw'
local baseField='Me.BuffDuration[Field Protector].Raw'
local baseSong='Me.Song[Field Protector].ID'
local fieldReady='Me.CombatAbilityReady['..field..']'
local WarField=require('automacros.warrior')
mock.values[fieldReady]='TRUE'
mock.values['Me.XTarget']='0'
local function fieldSetup()
    local warrior=setup('war')
    warrior:set({},'groupac',field)
    mock.values[fieldDuration]=nil
    mock.values[baseField]=nil
    mock.values[baseSong]=nil
    return warrior
end
local function confirmField(warrior)
    mock.values[fieldReady]='FALSE'
    WarField.updateDisc(warrior)
    mock.values[fieldReady]='TRUE'
    mock.time=mock.time+1000
end
local warrior=fieldSetup()
local beforeField=#mock.commands
local startField=mock.time
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'missing Field buff cast immediately')
eq(mock.commands[#mock.commands],string.format('/doability %q',field),'warrior discipline')
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'pending refresh not duplicated')
confirmField(warrior)
mock.values[baseField]='601011'
mock.values[baseSong]='1'
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'live long-duration Field buff not recast')
mock.time=startField+30000
mock.values[baseField]='6000'
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'never refresh at 30 seconds while present')
mock.time=startField+60000
mock.values[baseField]='1'
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'never refresh with one millisecond left')
mock.values[baseField]='0'
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'visible buff with unreadable or zero timer remains protected')
mock.values[baseField]=nil
mock.values[baseSong]=nil
mock.values[fieldReady]='FALSE'
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+1,'missing buff still requires ability readiness')
mock.values[fieldReady]='TRUE'
warrior:call('downtimediscs')
eq(#mock.commands,beforeField+2,'missing and ready buff is recast')
-- A restart protects even an almost-expired buff or a rank-only match.
local restartedField=fieldSetup()
mock.values[fieldDuration]='1'
local restartBefore=#mock.commands
restartedField:call('downtimediscs')
eq(#mock.commands,restartBefore,'restart holds rank-specific existing buff')
mock.values[fieldDuration]=nil
mock.values[baseSong]='1'
mock.time=mock.time+60000
restartedField:call('downtimediscs')
eq(#mock.commands,restartBefore,'visible untimed buff is never recast')
mock.values[baseSong]=nil
restartedField:call('downtimediscs')
eq(#mock.commands,restartBefore+1,'restart recasts only after buff disappears')
-- Missing telemetry after a cast must not recreate the original spam.
local unseenField=fieldSetup()
local unseenBefore=#mock.commands
local unseenStart=mock.time
unseenField:call('downtimediscs')
confirmField(unseenField)
mock.time=unseenStart+29999
unseenField:call('downtimediscs')
eq(#mock.commands,unseenBefore+1,'unseen cast is paced rather than spammed')
mock.time=unseenStart+30000
unseenField:call('downtimediscs')
eq(#mock.commands,unseenBefore+2,'unseen and still missing buff retried after backoff')
-- MQ2Melee also has a separate Field discipline scheduler.
local exclusive=fieldSetup()
mock.values['meleemvi[fieldarm]']='20'
local fieldGuard='${If[!${Me.Song[Field Protector].ID},1,0]}'
mock.values[baseSong]=nil
local oldCondition=fake.TLO.meleemvs
local guard=fieldGuard
fake.TLO.meleemvs=function(key)
    eq(key,'fieldarmif','read the actual loaded plugin condition')
    return function() return guard end
end
local guardedBefore=#mock.commands
WarField.suspendFieldPlugin(exclusive)
eq(#mock.commands,guardedBefore,'properly guarded MQ2Melee Field automation remains enabled')
guard=''
local pluginBefore=#mock.commands
WarField.suspendFieldPlugin(exclusive)
eq(#mock.commands,pluginBefore+1,'disable only competing Field ability')
eq(mock.commands[#mock.commands],'/squelch /melee fieldarm=0','targeted MQ2Melee suppression')
WarField.suspendFieldPlugin(exclusive)
eq(#mock.commands,pluginBefore+1,'do not spam plugin setting while awaiting change')
mock.values['meleemvi[fieldarm]']='0'
WarField.suspendFieldPlugin(exclusive)
eq(#mock.commands,pluginBefore+1,'disabled setting left alone')
WarField.restoreFieldPlugin(exclusive)
eq(mock.commands[#mock.commands],'/squelch /melee fieldarm=20','restore prior setting at shutdown')
fake.TLO.meleemvs=oldCondition
mock.values['meleemvi[fieldarm]']=nil
mock.values[fieldDuration]=nil
mock.values[baseField]=nil
mock.values[baseSong]=nil
mock.values[fieldReady]=nil
print('PASS bard song timer and warrior Field Protector missing-only refresh and plugin exclusivity')
local r=setup('clr')
local s={}
r:define(s,'testTimer','timer','local','25s')
eq(r:get(s,'TestTimer'),250,'timer ticks')
mock.time=mock.time+100
eq(r:get(s,'testtimer'),249,'timer decrements')
r:define(s,'testString','string','local','Promised Rehabilitation Rk. II')
eq(r:read(s,'teststring'),'Promised Rehabilitation Rk. II','string variable')
assert(r:entry(s,'testString'),'defined')
eq(r:entry(s,'missing'),nil,'undefined')
r:set(s,'promheal','Promised Rehabilitation Rk. II')
r:set(s,'tankname','Zeakus');r:set(s,'tankid','123');r:set(s,'healpoint','70')
local q='Me.BuffDuration[Promised Rehabilitation Rk. II].Raw'
mock.values['Spawn[id 123].ID']='123'
mock.values['Spawn[id 123].PctHPs']='100'
mock.values['Me.XTarget[1].ID']='99'
mock.values['Me.SpellReady[Promised Rehabilitation Rk. II]']='TRUE'
local attempts=0
local result='CAST_SUCCESS'
r.funcs.spellqueue=function() attempts=attempts+1;return result end
mock.values['Group.Members']='1';mock.values['Group.Member[1].Name']='Zeakus'
mock.responses[q]='8500'
r:call('promisedheal')
eq(attempts,0,'active buff not recast')
eq(r:get(s,'PromisedTimer'),105,'duration-based deferral')
assert(r.messages[#r.messages]:find('source=Actors',1,true))
mock.time=mock.time+11000
mock.responses[q]='NULL'
r:call('promisedheal')
eq(attempts,1,'confirmed missing buff cast')
eq(r:get(s,'PromisedTimer'),250,'success cooldown')
r:call('promisedheal');eq(attempts,1,'no immediate retry')
mock.time=mock.time+25000
mock.responses[q]=nil
result='CAST_NOTREADY'
r:call('promisedheal')
eq(attempts,2,'offline fallback cast')
eq(r:get(s,'PromisedTimer'),50,'failure cooldown')
assert(r.messages[#r.messages]:find('source=cache',1,true))
print('PASS Actors active/absent/unavailable, success and failure cooldowns, timer and variable semantics')


for _,cmd in ipairs(mock.commands) do
    assert(not cmd:match('^/alias') and not cmd:match('^/noparse%s+/alias') and not cmd:match('^/squelch%s+/alias'),cmd)
    assert(not cmd:match('^/varset') and not cmd:match('^/varcalc') and not cmd:match('^/declare') and not cmd:match('^/macro '),cmd)
end
print('PASS no macro control or global alias commands sent to MQ')

do
    local loading=setup('war')
    local passes=0
    loading.funcs.classmainloop=function() passes=passes+1 end
    mock.values['MacroQuest.GameState']='CHARSELECT'
    loading:call('classmainloop')
    eq(passes,0,'no class pass outside the game world')
    mock.values['MacroQuest.GameState']=nil
    loading:call('classmainloop')
    eq(passes,1,'class pass resumes in game')
    print('PASS class pass skipped while not in game')
end

do
    local quiet=setup('war')
    quiet.trace=nil;quiet.traceAction=nil
    local before=#quiet.messages
    quiet:trace('detail line');quiet:traceAction('k','detail action')
    eq(#quiet.messages,before,'detail lines are not written by default')
    quiet:set({},'LogDetail',1)
    quiet:trace('detail line')
    eq(quiet.messages[#quiet.messages],'detail line','detail lines written when enabled')
    local started=mock.time
    quiet:pace();eq(mock.time-started,50,'default loop delay')
    quiet:set({},'LoopDelay',1);started=mock.time
    quiet:pace();eq(mock.time-started,10,'loop delay has a floor')
    print('PASS detail logging is opt-in and loop delay is bounded')
end

-- Actual dispatcher in read-only mode and protection against simultaneous macros.
mock.values['Macro.Name']='auto_CLR.mac'
local entry=assert(loadfile('automacros/init.lua'))
local count=#mock.commands
mock.class='MNK'
entry()
eq(#mock.commands,count,'unsupported class has no game commands')
mock.class='CLR'
entry()
eq(#mock.commands,count,'existing macro guard')
local sends=#mock.actorSends
entry('probe')
eq(#mock.commands,count,'probe issues no game commands')
eq(#mock.actorSends,sends+1,'probe issues one actor ping')
eq(mock.actorSends[#mock.actorSends].payload.kind,'ping','read-only probe')
mock.values['Macro.Name']=nil
print('PASS class dispatch, active macro guard and read-only probe')

-- Main-tank role policy: role overrides current target, fallback is class and level aware.
local Tank=require('automacros.tank')
local policy=setup('clr')
local function setMember(base,id,name,class,level,hp)
    mock.values[base..'.ID']=tostring(id)
    mock.values[base..'.Name']=name
    mock.values[base..'.Class.ShortName']=class
    mock.values[base..'.Level']=tostring(level)
    mock.values[base..'.PctHPs']=tostring(hp)
    mock.values[base..'.Hovering']='FALSE'
    mock.values[base..'.Type']='PC'
end
mock.values['Group.Members']='3'
setMember('Group.Member[1]',111,'Mildgyth','BRD',106,100)
setMember('Group.Member[2]',123,'Zeakus','WAR',106,100)
setMember('Group.Member[3]',124,'Knight','PAL',110,100)
setMember('Group.MainTank',111,'Mildgyth','BRD',106,100)
setMember('Group.MainAssist',123,'Zeakus','WAR',106,100)
local function refresh(expected,reason)
    mock.time=mock.time+1100
    Tank.update(policy,{})
    eq(policy:get({},'tankname'),expected,reason)
    eq(policy.tankReason,reason,'selection reason')
end
refresh('Mildgyth','group-main-tank')
mock.values['Group.MainTank.ID']='0'
refresh('Zeakus','tank-main-assist')
setMember('Group.MainAssist',111,'Mildgyth','BRD',106,100)
refresh('Knight','highest-level-tank-class')
mock.values['Group.Member[3].Level']='106'
refresh('Zeakus','highest-level-tank-class')
setMember('Group.MainTank',123,'Zeakus','WAR',106,100)
refresh('Zeakus','group-main-tank')
mock.values['Group.MainTank.PctHPs']='0'
mock.values['Group.Member[2].PctHPs']='0'
refresh('Knight','highest-level-tank-class')
mock.values['Group.Member[3].PctHPs']='0'
refresh('Mildgyth','group-main-assist')
mock.values['Group.MainTank.PctHPs']='100'
mock.values['Group.Member[2].PctHPs']='100'
refresh('Zeakus','group-main-tank')
print('PASS main tank role, tank-class assist, highest-level tank, unavailable tank and return')

-- A critical tank gets a direct remedy before optional heals/cures; actual cast is mocked.
mock.values['Me.XTarget[1].ID']='99'
mock.values['Spawn[id 123].PctHPs']='52'
mock.values['Spawn[id 123].Distance']='25'
mock.values['Spawn[id 123].ID']='123'
mock.values['Spawn[id 123].Type']='PC'
policy:set({},'remedyheal1','Spiritual Remedy Rk. II')
mock.values['Me.Gem[Spiritual Remedy Rk. II]']='2'
mock.values['Me.SpellReady[Spiritual Remedy Rk. II]']='TRUE'
mock.values['Spell[Spiritual Remedy Rk. II].Mana']='1203'
local chosen
policy.funcs.spellqueue=function(_,spell,id) chosen={spell,id};return 'CAST_SUCCESS' end
policy.funcs.extraheal=function() error('Optional extra heal ran before critical tank') end
policy:call('classmainloop')
eq(chosen[1],'Spiritual Remedy Rk. II','critical spell')
eq(chosen[2],123,'critical tank ID')
eq(policy.tankMinimum,52,'tracked minimum HP')
mock.values['Window[CastingWindow].Open']='TRUE'
chosen=nil
policy:call('classmainloop')
eq(chosen,nil,'busy cast yields without optional actions or another cast')
mock.values['Window[CastingWindow].Open']=nil
local successfulQueue=policy.funcs.spellqueue
policy.funcs.spellqueue=function(_,spell,id) chosen={spell,id};return 'CAST_DISTRACTED' end
policy:call('classmainloop')
eq(chosen[2],123,'distracted priority cast does not fall through to optional actions')
policy.funcs.spellqueue=successfulQueue
mock.values['Me.XTarget[1].ID']='0'
Tank.priorityHeal(policy,{})
assert(policy.messages[#policy.messages]:find('minimum_sampled_hp=52',1,true))
print('PASS critical tank priority and minimum HP logging')

-- Warrior engagement proceeds without a Main Assist and without blocking on a discipline.
local War=require('automacros.warrior')
mock.values['Me.XTarget']='0'
mock.values['Me.XTarget[1].ID']='0'
local wr=setup('war')
mock.values['Me.XTarget']='2'
mock.values['Me.XTargetSlots']='4'
mock.values['Me.XTarget[1].ID']='111'
mock.values['Me.XTarget[1].Type']='PC'
mock.values['Me.XTarget[4].ID']='999'
mock.values['Me.XTarget[4].Type']='NPC'
mock.values['Me.XTarget[4].PctHPs']='95'
mock.values['Me.XTarget[4].Distance']='25'
mock.values['Me.XTarget[4].PctAggro']='20'
mock.values['Me.GroupAssistTarget.ID']='0'
mock.values['Target.ID']='111'
mock.values['Me.Combat']='FALSE'
local threatCalls=0
wr.funcs.checkaggro=function() threatCalls=threatCalls+1 end
wr.funcs.sitcheck=function() end
local before=mock.time
War.tick(wr)
eq(mock.commands[#mock.commands],'/squelch /target id 999','acquire hostile without MA')
eq(mock.time,before,'targeting is nonblocking')
mock.values['Target.ID']='999'
mock.time=mock.time+100
before=mock.time
War.tick(wr)
eq(mock.commands[#mock.commands],'/squelch /attack on','attack immediately after target confirmation')
eq(mock.time,before,'attack is nonblocking')
eq(threatCalls,0,'optional aggro not evaluated before confirming attack')
mock.values['Me.Combat']='TRUE'
mock.values['Target.MaxRangeTo']='30'
mock.values['Stick.Status']='OFF'
War.tick(wr)
assert(table.concat(mock.commands,'\n'):match('/stick '))
eq(threatCalls,1,'aggro available immediately after attack confirmed')
eq(wr.warriorBadAggro,1,'only hostile XTarget counted')
print('PASS warrior nonblocking target/attack/stick; sparse XTarget and missing-assist fallback')

-- Reproduce the live 62.31-unit stalled Fereth procurator. A valid camp
-- encounter can be acquired beyond 60; remote or obstructed targets cannot.
do
    local saved=mock.values
    mock.values={['Zone.ID']=815,['Me.XTarget']=1,['Me.XTargetSlots']=13,
        ['Me.XTarget[1].ID']=25086,['Me.XTarget[1].Type']='NPC',
        ['Me.XTarget[1].PctHPs']=95,['Me.XTarget[1].Distance']=62.31,
        ['Me.XTarget[1].PctAggro']=50,['Me.Combat']='FALSE',['Me.Standing']='TRUE',
        ['Me.GroupAssistTarget.ID']=0,['Group.MainAssist.ID']=0,['Target.ID']=25086,
        ['Target.Y']=-1662.32,['Target.X']=-1768.75,['Target.Z']=5.35,
        ['Target.LineOfSight']='TRUE'}
    local w=setup('war');w:set({},'ReturnToCamp',1);w:set({},'AutoCampZone',815)
    w:set({},'AutoCampY',-1724.63);w:set({},'AutoCampX',-1768.75);w:set({},'AutoCampZ',5.35)
    w:set({},'AutoCampRadius',30);w:set({},'UseMelee',1);w:set({},'AutoAssistAt',100)
    w.funcs.checkaggro=function() end;w.funcs.sitcheck=function() end
    War.tick(w);eq(mock.commands[#mock.commands],'/squelch /attack on','engage the stalled in-camp NPC')
    mock.time=mock.time+600
    mock.values['Target.Y']=-1600;local count=#mock.commands
    War.tick(w);eq(#mock.commands,count,'do not chase remote hostile beyond camp')
    mock.values['Target.Y']=-1662.32;mock.values['Target.LineOfSight']='FALSE'
    War.tick(w);eq(#mock.commands,count,'do not extend engagement through geometry')
    mock.values['Target.LineOfSight']='TRUE';w:set({},'AutoCampZone',999)
    War.tick(w);eq(#mock.commands,count,'do not use an anchor from another zone')
    mock.values=saved
end
print('PASS warrior bounded camp engagement beyond sixty units')

-- A verified XTarget can be drawn into camp before melee starts. Refuse
-- a remote tag if the target's or tank's surroundings contain a third NPC.
do
    local saved=mock.values;local oldScan=fake.getFilteredSpawns
    mock.values={['Me.XTarget']=0,['Me.XTarget[1].ID']=0,['Me.Combat']='FALSE',
        ['Me.GroupAssistTarget.ID']=0,['Group.MainAssist.ID']=0}
    local w=setup('war');w:set({},'UseMelee',1);w:set({},'AutoAssistAt',100)
    w:set({},'taunt1','Cyclone Roar Rk. II');w.funcs.checkaggro=function() end
    w.funcs.sitcheck=function() end
    local function value(key,v) mock.values[key]=v end
    value('Me.XTarget',1);value('Me.XTargetSlots',13);value('Me.XTarget[1].ID',901)
    value('Me.XTarget[1].Type','NPC');value('Me.XTarget[1].PctHPs',100)
    value('Me.XTarget[1].Distance',80);value('Me.XTarget[1].PctAggro',10)
    value('Target.ID',901);value('Target.Distance3D',80);value('Target.MaxRangeTo',20)
    value('Target.LineOfSight','TRUE');value('Me.Standing','TRUE')
    value('Me.X',0);value('Me.Y',0);value('Me.Z',5)
    value('Target.X',80);value('Target.Y',0);value('Target.Z',5)
    local function spawn(id,x,y)
        return {ID=function() return id end,Type=function() return 'NPC' end,
            X=function() return x end,Y=function() return y end,Z=function() return 5 end}
    end
    local target=spawn(901,80,0);local nearby={target}
    fake.getFilteredSpawns=function(predicate)
        local out={};for _,sp in ipairs(nearby) do if predicate(sp) then out[#out+1]=sp end end;return out
    end
    local function aa(name,id,range,ready)
        value('Me.AltAbility['..name..'].ID',id)
        value('Me.AltAbility['..name..'].Spell.MyRange',range)
        value('Me.AltAbilityReady['..name..']',ready and 'TRUE' or 'FALSE')
    end
    aa("Warlord's Grasp",1234,100,true);aa('Blast of Anger',3646,80,true)
    War.tick(w);eq(mock.commands[#mock.commands],'/squelch /alt act 1234','grasp picks up distant selected XTarget before melee')
    local count=#mock.commands;mock.time=mock.time+100
    War.tick(w);eq(#mock.commands,count,'pickup requests are paced')
    aa("Warlord's Grasp",1234,100,false);mock.time=mock.time+1300
    War.tick(w);eq(mock.commands[#mock.commands],'/squelch /alt act 3646','ranged hate fallback')
    aa('Blast of Anger',3646,80,false);mock.time=mock.time+1300
    value('Me.CombatAbilityReady[Cyclone Roar Rk. II]','TRUE');value('Spell[Cyclone Roar Rk. II].Range',100)
    War.tick(w);eq(mock.commands[#mock.commands],'/doability "Cyclone Roar Rk. II"','learned targeted discipline fallback')
    value('Me.CombatAbilityReady[Cyclone Roar Rk. II]','FALSE');War.updateDisc(w)
    aa("Warlord's Grasp",1234,100,true);mock.time=mock.time+3300
    nearby={target,spawn(902,84,0),spawn(903,86,0)};count=#mock.commands
    War.tick(w);eq(#mock.commands,count,'do not remotely pull three NPCs together')
    nearby={target,spawn(902,84,0),spawn(903,5,0)};mock.time=mock.time+600
    War.tick(w);eq(#mock.commands,count,'count the union of tank and target surroundings')
    nearby={target};mock.time=mock.time+600;value('Target.LineOfSight','FALSE')
    War.tick(w);eq(#mock.commands,count,'no ranged ability through geometry')
    value('Target.LineOfSight','TRUE');aa("Warlord's Grasp",1234,70,true)
    War.tick(w);eq(#mock.commands,count,'respect actual ability range')
    -- Camp melee positioning fluctuates around the native weapon range.
    -- Do not spend forced movement whenever a mob steps a few units out.
    value('Me.Combat','TRUE');value('Stick.Status','ON')
    value('Me.XTarget[1].Distance',22);value('Target.Distance3D',22)
    value('Me.XTarget[1].PctAggro',100);value('Target.MaxRangeTo',18)
    mock.time=mock.time+3300;count=#mock.commands
    War.tick(w)
    for i=count+1,#mock.commands do
        assert(mock.commands[i]~='/squelch /alt act 1234','no grasp on a nearby mob already held by the tank')
    end
    value('Me.XTarget[1].PctAggro',10);aa('Blast of Anger',3646,80,true)
    mock.time=mock.time+3300;count=#mock.commands
    War.tick(w)
    local hate=false
    for i=count+1,#mock.commands do if mock.commands[i]=='/squelch /alt act 3646' then hate=true end end
    assert(hate,'nearby lost hate still gets a targeted pickup')
    value('Me.XTarget[1].Distance',40);value('Target.Distance3D',40)
    value('Me.XTarget[1].PctAggro',100);mock.time=mock.time+3300;count=#mock.commands
    War.tick(w)
    local grasp=false
    for i=count+1,#mock.commands do if mock.commands[i]=='/squelch /alt act 1234' then grasp=true end end
    assert(grasp,'a real straggler still gets pulled closer')
    nearby={target,spawn(902,84,0),spawn(903,86,0)};mock.time=mock.time+600
    w.warriorHostileCount=2;w.warriorXTIds={[901]=true,[902]=true}
    eq(War.safeAreaAggro(w),false,'area threat cannot acquire a neutral bystander')
    nearby={target,spawn(902,84,0)};mock.time=mock.time+600
    eq(War.safeAreaAggro(w),true,'two already engaged NPCs can receive area threat')
    nearby={target,spawn(902,84,0),spawn(903,86,0)};mock.time=mock.time+600
    w.warriorHostileCount=3;w.warriorXTIds[903]=true
    eq(War.safeAreaAggro(w),true,'continue tanking three already engaged mobs without pulling new ones')
    fake.getFilteredSpawns=oldScan;mock.values=saved
end
print('PASS warrior single-target ranged pickup and crowd-safe area threat')

-- Tank keeps the group focus published while briefly taunting an add.
do
    local saved=mock.values;local oldTLO=fake.AddTopLevelObject;local published
    fake.AddTopLevelObject=function(name,fn)
        if name=='AutoLuaWarDefense' then return true end
        eq(name,'AutoLuaKillTarget');published=fn;return true
    end
    mock.values={['Me.XTarget']=0,['Me.Combat']='FALSE',['Me.GroupAssistTarget.ID']=0,['Group.MainAssist.ID']=0}
    local w=setup('war');w:set({},'UseMelee',1);w:set({},'AutoAssistAt',100)
    w.funcs.checkaggro=function() end;w.funcs.sitcheck=function() end
    mock.values['Me.XTarget']=2;mock.values['Me.XTargetSlots']=13;mock.values['Me.Combat']='TRUE'
    mock.values['Me.PctHPs']=45;mock.values['Target.ID']=811;mock.values['Target.MaxRangeTo']=25
    mock.values['Target.Distance3D']=15;mock.values['Target.LineOfSight']='TRUE';mock.values['Me.Standing']='TRUE'
    mock.values['Stick.Status']='ON';mock.values['Me.AbilityReady[Taunt]']='TRUE'
    for _,m in ipairs({{1,811,20,100},{5,815,95,100}}) do
        local e='Me.XTarget['..m[1]..']'
        mock.values[e..'.ID']=m[2];mock.values[e..'.Type']='NPC';mock.values[e..'.PctHPs']=m[3]
        mock.values[e..'.Distance']=15;mock.values[e..'.PctAggro']=m[4]
    end
    mock.values['Spawn[id 815].TargetOfTarget.ID']=99 -- stale 100% hate, but add hits another character
    w.warrior.pickupNext={[811]=mock.time+5000}
    local before=#mock.commands;War.tick(w)
    eq(w.killTarget,811,'choose lowest HP kill target')
    eq(mock.commands[before+1],'/squelch /attack off','stop damage before switching for threat')
    eq(mock.commands[#mock.commands],'/squelch /target id 815','prioritize lost add threat despite stale hate meter and main pickup timer')
    local typ,id=published();eq(typ,'int');eq(id,811,'published kill target independent of taunt target')
    mock.values['Target.ID']=815;mock.values['Me.Combat']='FALSE';mock.values['Target.Mezzed.SpellID']=123
    War.tick(w);eq(mock.commands[#mock.commands],'/squelch /doability Taunt','non-damaging taunt on sleeping add')
    mock.time=mock.time+300;War.tick(w)
    eq(mock.commands[#mock.commands],'/squelch /target id 811','return to kill target')
    eq(w.killTarget,811,'stable published target throughout')
    -- Named status never overrides a lower HP kill target.
    mock.values['Me.XTarget[5].Named']='TRUE';mock.values['Target.ID']=811
    War.tick(w)
    eq(w.killTarget,811,'named add cannot steal lower HP focus')
    mock.values['Me.XTarget[5].PctHPs']=0;War.tick(w)
    eq(w.killTarget,815,'living zero percent named becomes lowest HP focus')
    mock.values['Spawn[id 815].Dead']='TRUE';War.tick(w)
    eq(w.killTarget,811,'confirmed death releases the kill target')
    fake.AddTopLevelObject=oldTLO;mock.values=saved
end
do
    local saved=mock.values;mock.values={}
    local warrior=setup('war')
    warrior:set({},'ReturnToCamp',1);warrior:set({},'AutoCampZone',824)
    warrior:set({},'AutoCampY',0);warrior:set({},'AutoCampX',0);warrior:set({},'AutoCampZ',0)
    mock.values['Zone.ID']=824;mock.values['Me.Y']=40;mock.values['Me.X']=0;mock.values['Me.Z']=0
    mock.values['Target.ID']=801;mock.values['Spawn[id 801].Y']=100;mock.values['Spawn[id 801].X']=0
    eq(War.returnToCamp(warrior,801),false,'forty units does not trigger recovery')
    mock.values['Me.Y']=45
    eq(War.returnToCamp(warrior,801),true,'drift past forty starts recovery')
    eq(mock.commands[#mock.commands],'/keypress back hold','back toward camp while facing mob')
    eq(mock.commands[#mock.commands-1],'/face fast id 801','face engaged mob during recovery')
    mock.values['Me.Y']=0;mock.values['Me.X']=45
    mock.values['Spawn[id 801].X']=45
    War.returnToCamp(warrior,801)
    eq(mock.commands[#mock.commands],'/keypress strafe_right hold','camp east requires right strafe while facing north')
    mock.values['Me.Y']=20;mock.values['Me.X']=0;mock.values['Spawn[id 801].X']=0
    eq(War.returnToCamp(warrior,801),true,'recovery continues inside trigger radius')
    mock.values['Me.Y']=4
    eq(War.returnToCamp(warrior,801),false,'stop within five units of camp')
    eq(mock.commands[#mock.commands],'/keypress back','release owned movement on arrival')
    mock.values['Me.Y']=45;mock.values['Me.Z']=20
    eq(War.returnToCamp(warrior,801),true,'a hillside height difference does not block recovery')
    mock.values['Me.Z']=25
    eq(War.returnToCamp(warrior,801),false,'a different floor still blocks recovery')
    mock.values['Me.Z']=0;War.returnToCamp(warrior,801)
    warrior:set({},'ReturnToCamp',0)
    eq(War.returnToCamp(warrior,801),false,'camp off cancels combat recovery')
    eq(warrior.warrior.campReturnKey,nil,'camp off releases movement')
    warrior:set({},'ReturnToCamp',1);War.returnToCamp(warrior,801)
    mock.time=mock.time+5001
    eq(War.returnToCamp(warrior,801),false,'blocked recovery stops after five seconds without progress')
    eq(warrior.warrior.campReturnKey,nil,'blocked recovery releases movement')
    local originalReturn,originalMitigate=War.returnToCamp,War.mitigate
    local mitigations=0
    War.returnToCamp=function() return true end
    War.mitigate=function() mitigations=mitigations+1;return false end
    mock.values['Me.XTarget']=1;mock.values['Me.XTarget[1].ID']=801
    mock.values['Me.XTarget[1].Type']='NPC';mock.values['Me.XTarget[1].PctHPs']=50
    mock.values['Me.XTarget[1].Distance']=10;mock.values['Me.Standing']='TRUE'
    mock.values['Me.Combat']='FALSE';mock.values['Me.PctHPs']=20
    warrior:set({},'UseMelee',1);warrior:set({},'AutoAssistAt',100)
    War.tick(warrior)
    eq(mitigations,1,'ordinary recovery still runs emergency mitigation')
    eq(mock.commands[#mock.commands],'/squelch /attack on','recovery restores attack on confirmed kill target')
    War.returnToCamp,War.mitigate=originalReturn,originalMitigate
    mock.values=saved
end
print('PASS lowest-HP group kill target and non-damaging off-target threat')

-- Discipline retry pacing and async confirmation, with engagement unaffected during pending activation.
local spell='Stout Defense Rk. II'
mock.values['Me.ActiveDisc.Name']='NULL'
mock.values['Me.CombatAbilityReady['..spell..']']='TRUE'
mock.values['Spell['..spell..'].RecastTime.Raw']='12000'
before=mock.time
eq(War.discipline(wr,spell,true),'PENDING','discipline request')
eq(mock.time,before,'discipline request no wait')
eq(War.discipline(wr,spell,true),'SKIPPED','duplicate pending request suppressed')
local countBefore=threatCalls
War.tick(wr)
assert(threatCalls>countBefore,'aggro continues while activation is pending')
mock.time=mock.time+1100
War.updateDisc(wr)
eq(War.ready(wr,spell),false,'unconfirmed discipline retry backoff')
assert(wr.messages[#wr.messages]:find('retry_ms=12000',1,true))
mock.time=mock.time+12000
eq(War.discipline(wr,spell,true),'PENDING','retry after recast')
mock.values['Me.CombatAbilityReady['..spell..']']='FALSE'
mock.values['Me.ActiveDisc.Name']=spell
War.updateDisc(wr)
assert(wr.messages[#wr.messages]:find('Discipline confirmed',1,true))
eq(War.ready(wr,spell),false,'confirmed active discipline not repeated')
print('PASS warrior async discipline activation, failure backoff, confirmed cooldown')

-- Assist opens engagement before local hostile XTargets, without accepting invalid NPCs.
mock.values['Me.XTarget']='0'
mock.values['Me.XTarget[1].ID']='0'
mock.values['Me.XTarget[4].ID']='0'
mock.values['Me.GroupAssistTarget.ID']='0'
mock.values['Me.Combat']='FALSE'
local wr2=setup('war')
wr2.funcs.checkaggro=function() end
wr2.funcs.sitcheck=function() end
wr2.funcs.downtimediscs=function() end
mock.values['Group.MainAssist.ID']='111'
mock.values['Me.GroupAssistTarget.ID']='888'
mock.values['Spawn[id 888].Type']='NPC'
mock.values['Spawn[id 888].Targetable']='TRUE'
mock.values['Spawn[id 888].LineOfSight']='TRUE'
mock.values['Spawn[id 888].PctHPs']='100'
mock.values['Spawn[id 888].Distance']='30'
mock.values['Target.ID']='111'
War.tick(wr2)
eq(mock.commands[#mock.commands],'/squelch /target id 888','assist early acquisition')
assert(wr2.messages[#wr2.messages]:find('source=group-assist',1,true))
mock.values['Target.ID']='888'
mock.time=mock.time+100
War.tick(wr2)
eq(mock.commands[#mock.commands],'/squelch /attack on','assist before local XTarget')
mock.values['Spawn[id 888].LineOfSight']='FALSE'
local noAction=#mock.commands
War.tick(wr2)
eq(#mock.commands,noAction,'invalid assist LOS ignored')
mock.values['Spawn[id 888].LineOfSight']='TRUE'
mock.values['Group.MainAssist.ID']='1'
War.tick(wr2)
eq(#mock.commands,noAction,'self-assist cannot pull alone')
print('PASS early valid group assist and LOS/self-assist guards')

-- Exact ranked ability name and endurance validation.
mock.values['Me.ActiveDisc.Name']='NULL'
mock.values['Me.CombatAbilityReady['..spell..']']='TRUE'
mock.values['Spell['..spell..'].EnduranceCost']='100'
mock.values['Me.Endurance']='50'
eq(War.discipline(wr2,spell,true),'SKIPPED','insufficient endurance')
mock.values['Me.Endurance']='1000'
eq(War.discipline(wr2,spell,true),'PENDING','exact discipline activation')
eq(mock.commands[#mock.commands],string.format('/doability %q',spell),'quoted exact name')
print('PASS exact ranked ability command and endurance guard')

-- Early direct tank heals, strong direct fallback, instant emergency AA and other-group priority.
mock.values['Me.XTarget[1].ID']='99'
mock.values['Me.PctHPs']='100'
mock.values['Group.Members']='3'
mock.values['Group.Member[1].PctHPs']='100'
mock.values['Group.Member[2].PctHPs']='100'
mock.values['Group.Member[3].PctHPs']='100'
mock.values['Spawn[id 123].PctHPs']='80'
mock.values['Spawn[id 123].Distance']='25'
mock.values['Me.SpellReady[Spiritual Remedy Rk. II]']='TRUE'
policy:set({},'healpoint',85)
policy:set({},'remedyheal1','Spiritual Remedy Rk. II')
chosen=nil
eq(Tank.priorityHeal(policy,{}),true,'tank heal at configured threshold')
eq(chosen[1],'Spiritual Remedy Rk. II','preventative remedy')
mock.values['Group.Member[1].PctHPs']='40'
chosen=nil
eq(Tank.priorityHeal(policy,{}),false,'another critical group member gets priority over moderate tank')
mock.values['Group.Member[1].PctHPs']='100'
mock.values['Spawn[id 123].PctHPs']='55'
mock.values['Me.SpellReady[Spiritual Remedy Rk. II]']='FALSE'
policy:set({},'bigheal1','Fervid Renewal Rk. II')
mock.values['Me.Gem[Fervid Renewal Rk. II]']='8'
mock.values['Me.SpellReady[Fervid Renewal Rk. II]']='TRUE'
mock.values['Spell[Fervid Renewal Rk. II].Mana']='1500'
eq(Tank.priorityHeal(policy,{}),true,'strong direct fallback')
eq(chosen[1],'Fervid Renewal Rk. II','direct before reactive ward')
mock.values['Spawn[id 123].PctHPs']='33'
mock.values['Me.AltAbilityReady[Burst of Life]']='TRUE'
policy:set({},'ClickHealTimer',0)
local aa
policy.funcs.aanow=function(_,a,id) aa={a,id} end
eq(Tank.priorityHeal(policy,{}),true,'instant emergency AA')
eq(aa[1],'7689','Burst of Life')
eq(aa[2],123,'emergency target')
print('PASS early tank heal, urgent direct fallback, emergency AA, other-member priority')

-- A triggered AA effect with time remaining is not recast; an unknown result is throttled.
local Bard=require('automacros.bard')
do
    local saved=mock.values
    mock.values={['Group.Members']=0,['Me.XTarget']=2,['Me.XTargetSlots']=13,
        ['Me.XTarget[1].ID']=811,['Me.XTarget[5].ID']=815,
        ['Me.Combat']='TRUE',['Stick.Status']='ON',['Target.ID']=811}
    local b=setup('brd');b.bardFocus=811
    for _,id in ipairs({811,815}) do
        local e='Spawn[id '..id..']'
        mock.values[e..'.Type']='NPC';mock.values[e..'.PctHPs']=id==811 and 1 or 100
        mock.values[e..'.Distance3D']=15;mock.values[e..'.Named']=id==815 and 'TRUE' or 'FALSE'
    end
    local before=#mock.commands
    local chosen=Bard.updateFocus(b)
    eq(chosen.id,811,'bard fallback retains lowest HP target')
    eq(b:get({},'autotargetid'),811,'bard damage and crowd control share lowest HP focus')
    -- Existing lowest HP focus needs no damage interruption.
    mock.values['Spawn[id 815].PctHPs']=0
    chosen=Bard.updateFocus(b)
    eq(chosen.id,815,'bard retains living zero percent named')
    mock.values['Spawn[id 815].Dead']='TRUE'
    chosen=Bard.updateFocus(b)
    eq(chosen.id,811,'bard resumes living ordinary add after named dies')
    mock.values=saved
end
print('PASS bard lowest-HP fallback focus and safe damage switch')
mock.values['Me.XTarget[1].ID']='0'
mock.values['Me.Combat']='FALSE'
mock.values['Me.AltAbilityReady[3704]']='TRUE'
mock.values['Me.Invis']='FALSE'
mock.values['Me.State']='STAND'
mock.values['Me.Casting.ID']='0'
local bard2=setup('brd')
bard2:set({},'castready',0)
bard2.seloNext=0;bard2.seloEffects=nil
mock.values['Me.AltAbility[3704].Spell.Name']="Selo's Sonata I"
mock.values['Me.AltAbility[3704].Spell.Trigger[1].Name']='Speed Effect'
mock.values['Me.BuffDuration[=Speed Effect].Raw']='30000'
noAction=#mock.commands
Bard.selo(bard2)
eq(#mock.commands,noAction,'active triggered buff not refreshed')
mock.time=mock.time+28000
mock.values['Me.BuffDuration[=Speed Effect].Raw']='0'
Bard.selo(bard2)
eq(mock.commands[#mock.commands],'/squelch /alt act 3704','expired trigger refreshed')
noAction=#mock.commands
mock.time=mock.time+5000
Bard.selo(bard2)
eq(#mock.commands,noAction,'Selo request backoff')
print('PASS bard trigger-aware speed buff and retry pacing')

-- The rank-II triggered spell may not be learned in the spellbook, so the
-- Trigger TLO can be NULL even while the real long-duration buff is active.
local savedSeloValues=mock.values
mock.values={
    ['Me.Casting.ID']='0', ['Me.Invis']='FALSE', ['Me.State']='STAND',
    ['Me.Combat']='TRUE', ['Me.XTarget[1].ID']='999',
    ["Me.AltAbilityReady[Selo's Sonata]"]='TRUE',
    ['Me.AltAbilityReady[3704]']='FALSE',
    ['Me.AltAbility[3704].Spell.Name']="Selo's Sonata II",
    ["Me.BuffDuration[=Selo's Accelerato].Raw"]='3600000',
}
bard2.seloNext=0
bard2.seloEffects=nil
noAction=#mock.commands
eq(Bard.selo(bard2),false,'rank II fallback recognizes one-hour effect')
eq(#mock.commands,noAction,'no refresh of active long-duration buff')
assert(bard2.seloNext<=mock.time+5000,'recheck long buff within five seconds')
mock.time=mock.time+5000
mock.values["Me.BuffDuration[=Selo's Accelerato].Raw"]='0'
bard2:set({},'castready','3s')
eq(Bard.selo(bard2),false,'do not interrupt pending song')
bard2:set({},'castready',0)
mock.values['Me.Casting.ID']='100'
eq(Bard.selo(bard2),false,'do not interrupt casting')
mock.values['Me.Casting.ID']='0'
mock.values['Me.Invis']='TRUE'
eq(Bard.selo(bard2),false,'do not break invisibility')
mock.values['Me.Invis']='FALSE'
mock.values['Me.State']='FEIGN'
eq(Bard.selo(bard2),false,'do not stand during feign')
mock.values['Me.State']='STAND'
eq(#mock.commands,noAction,'no AA until safe casting boundary')
-- Integration: engaged main loop requests the AA before the next song.
bard2:call('classmainloop')
eq(mock.commands[#mock.commands],'/squelch /alt act 3704','refresh early-removed buff in combat')
eq(#mock.commands,noAction+1,'return from update after AA request')
-- When continuously singing, the song queue already stops the prior song.
-- Refresh in that existing gap and then resume the planned rotation.
mock.time=mock.time+15000
mock.values['Me.Casting.ID']='100'
mock.values['Me.Gem[Test Song]']='4'
mock.values['Spell[Test Song].MyCastTime.Raw']='3000'
local previousCommand=bard2.command
bard2.command=function(self,scope,line)
    if line=='/stopcast' then mock.values['Me.Casting.ID']='0' end
    return previousCommand(self,scope,line)
end
local beforeSongCount=#mock.commands
bard2:call('songqueue','Test Song')
bard2.command=previousCommand
eq(mock.commands[beforeSongCount+1],'/stopcast','stop previous song normally')
eq(mock.commands[beforeSongCount+2],'/squelch /alt act 3704','refresh in inter-song gap')
eq(mock.commands[beforeSongCount+3],'/cast 4','resume scheduled song')
mock.values=savedSeloValues
print('PASS Selo rank fallback, early buff loss, combat refresh and song safety')

do
    -- A resting bard holding a song still answers a puller's Selo request.
    local saved=mock.values
    mock.values={["Me.AltAbilityReady[Selo's Sonata]"]='TRUE',['Me.Casting.ID']='4242',
        ['Me.Standing']='FALSE',['Me.Sitting']='TRUE'}
    local resting=setup('brd')
    local BardSelo=require('automacros.bard')
    resting.seloNext=0;resting:set({},'castready','3s')
    local before=#mock.commands
    eq(BardSelo.selo(resting),false,'held song blocks an unrequested refresh')
    eq(#mock.commands,before,'no command without a pull request')
    local mq=require('mq');local send=mq.cmd
    mq.cmd=function(line)
        send(line)
        if line=='/stand' then mock.values['Me.Standing']='TRUE';mock.values['Me.Sitting']='FALSE' end
        if line=='/stopcast' then mock.values['Me.Casting.ID']='0' end
    end
    resting.pullSeloUntil=mock.time+10000
    eq(BardSelo.selo(resting),true,'pull request refreshes Selo immediately')
    mq.cmd=send
    eq(mock.commands[#mock.commands-2],'/stand','resting bard stands')
    eq(mock.commands[#mock.commands-1],'/stopcast','held song released')
    eq(mock.commands[#mock.commands],'/squelch /alt act 3704','Selo activated')
    eq(resting:get({},'castready'),0,'songs resume without waiting out the old timer')
    mock.values=saved
    print('PASS puller Selo request interrupts a resting or singing bard')
end

-- Monitor emergency tank HP while a non-tank cast is in progress.
mock.values['Me.XTarget[1].ID']='99'
mock.values['Spawn[id 123].PctHPs']='26'
mock.values['Spawn[id 111].Type']='PC'
mock.values['Spawn[id 111].PctHPs']='60'
mock.values['Me.CastTimeLeft']='1600'
mock.values['Me.Casting.ID']='777'
mock.values['Me.AltAbilityReady[Burst of Life]']='TRUE'
policy:set({},'ClickHealTimer',0)
policy.activeCast={spell='Fervid Renewal Rk. II',targetId=111}
policy.tankWaitNext=0
policy.tankMinimum=58
eq(Tank.monitorWait(policy,true),true,'critical tank preempts lower priority long cast')
eq(policy.tankMinimum,26,'in-cast HP minimum')
policy.tankWaitNext=0
policy.activeCast={spell='Fervid Renewal Rk. II',targetId=123}
eq(Tank.monitorWait(policy,true),false,'never interrupt existing tank heal')
policy.activeCast={spell='Fervid Renewal Rk. II',targetId=111}
mock.values['Me.CastTimeLeft']='400'
policy.tankWaitNext=0
eq(Tank.monitorWait(policy,true),false,'do not interrupt near completion')
mock.values['Me.CastTimeLeft']='1600'
mock.values['Spawn[id 111].PctHPs']='30'
policy.tankWaitNext=0
eq(Tank.monitorWait(policy,true),false,'do not abandon equally critical member')
mock.values['Spawn[id 111].PctHPs']='60'
policy.tankWaitNext=0
eq(policy:waitCast(30000),'CAST_INTERRUPTED','preemption returns an interrupted result')
eq(mock.commands[#mock.commands],'/stopcast','cast stopped outside predicate')
print('PASS in-cast HP sampling and guarded emergency cast preemption')
policy.tankWaitNext=0
policy:set({},'groupheal','Group Rescue')
policy.activeCast={spell='Group Rescue',targetId=111}
eq(Tank.monitorWait(policy,true),false,'group heal is protected')
policy.activeCast={spell='Fervid Renewal Rk. II',targetId=111}
policy.tankWaitNext=0
mock.values['Me.AltAbilityReady[Burst of Life]']='FALSE'
mock.values['Me.GemTimer[Spiritual Remedy Rk. II].Raw']='3000'
eq(Tank.monitorWait(policy,true),false,'no quick heal available means no preempt')
print('PASS group-heal protection and no-available-heal guard')

-- Fresh snapshot fixtures model typed Actor replies and dropped peers.
local Obs=require('automacros.observer')
local Bus=require('automacros.transport')
local function record(peer,query)
    local key=peer:lower()..'|'..query
    mock.actorSnapshots[key]=mock.actorSnapshots[key] or {connected=true}
    return mock.actorSnapshots[key]
end
local function publish(peer,query,value)
    local o=record(peer,query);o.fields={};o.connected=true
    for field in (value..'|'):gmatch('(.-)|') do o.fields[#o.fields+1]=field end
    mock.time=mock.time+500
end
local epoch=1795672000000
mock.values['Time.MillisecondsSinceEpoch']=tostring(epoch)
local testObs=R.new(shared,require('automacros.clr'),'Tums')
testObs.log=function() end
Bus.start(testObs)
mock.values['Group.Members']=2;mock.values['Group.Member[1].Name']='Zeakus';mock.values['Group.Member[2].Name']='Dantea'
Obs.ensure(testObs,'tankHP','Zeakus',Obs.hpQuery,123)
eq(mock.actorSends[#mock.actorSends].payload.query,Obs.hpQuery,'fixed typed query over Actors')
eq(Obs.read(testObs,'tankHP'),nil,'before first response')
publish('Zeakus',Obs.hpQuery,'autolua-hp|123|42|'..epoch)
local payload=Obs.read(testObs,'tankHP')
eq(tonumber(payload[3]),42,'fresh direct health value')
mock.time=mock.time+3000
mock.values['Time.MillisecondsSinceEpoch']=tostring(epoch+3000)
eq(Obs.read(testObs,'tankHP'),nil,'stale heartbeat not used')
publish('Zeakus',Obs.hpQuery,'autolua-hp|999|20|'..(epoch+3000))
eq(Obs.read(testObs,'tankHP'),nil,'wrong character identity discarded')
publish('Zeakus',Obs.hpQuery,'autolua-hp|123|42|'..(epoch+3000))
eq(tonumber(Obs.read(testObs,'tankHP')[3]),42,'unchanged HP with fresh heartbeat')
record('Zeakus',Obs.hpQuery).connected=false
mock.time=mock.time+500
eq(Obs.read(testObs,'tankHP'),nil,'disconnected peer immediately falls back')
record('Zeakus',Obs.hpQuery).connected=true
Obs.ensure(testObs,'namedWarDefense','Zeakus',Obs.warDefenseQuery,123)
publish('Zeakus',Obs.warDefenseQuery,'autolua-war-defense|123|1|TRUE|'..(epoch+3000))
eq(Obs.read(testObs,'namedWarDefense')[4],'TRUE','fresh named defensive readiness payload')
publish('Zeakus',Obs.warDefenseQuery,'autolua-war-defense|999|1|TRUE|'..(epoch+3000))
eq(Obs.read(testObs,'namedWarDefense'),nil,'reject stale identity on defensive readiness')
Obs.drop(testObs,'namedWarDefense')
-- Travel uses simultaneous subscriptions of the same query on all peers.
-- Their XTarget and invisibility snapshots must not evict one another.
do
    publish('Zeakus',Obs.travelQuery,'autolua-travel|123|815|0|TRUE|'..(epoch+3000))
    publish('Dantea',Obs.travelQuery,'autolua-travel|111|815|0|FALSE|'..(epoch+3000))
    local before=#mock.commands
    Obs.ensure(testObs,'travel:zeakus','Zeakus',Obs.travelQuery,123,true)
    Obs.ensure(testObs,'travel:dantea','Dantea',Obs.travelQuery,111,true)
    eq(#mock.commands,before,'do not drop other travel peer subscriptions')
    publish('Zeakus',Obs.travelQuery,'autolua-travel|123|815|1|TRUE|'..(epoch+3000))
    publish('Dantea',Obs.travelQuery,'autolua-travel|111|815|0|FALSE|'..(epoch+3000))
    eq(Obs.read(testObs,'travel:zeakus')[4],'1','fresh travel XTarget count')
    eq(Obs.read(testObs,'travel:dantea')[5],'FALSE','fresh travel peer invisibility loss')
    Obs.drop(testObs,'travel:zeakus');Obs.drop(testObs,'travel:dantea')
    Obs.ensure(testObs,'quest:zeakus','Zeakus',Obs.questQuery,'Zeakus',true)
    publish('Zeakus',Obs.questQuery,'autolua-quests|Zeakus|501:2:2:3|'..(epoch+3000))
    eq(Obs.read(testObs,'quest:zeakus')[3],'501:2:2:3','quest snapshot validates character name across zones')
    publish('Zeakus',Obs.questQuery,'autolua-quests|WrongCharacter|501:2:2:3|'..(epoch+3000))
    eq(Obs.read(testObs,'quest:zeakus'),nil,'reject mismatched quest character identity')
    Obs.drop(testObs,'quest:zeakus')
end
-- A fresh tank focus is separate from its actual temporary taunt target.
do
    local saved=mock.values;mock.values={};for k,v in pairs(saved) do mock.values[k]=v end
    local Coord=require('automacros.coordination')
    mock.values['Zone.ID']=815;mock.values['Group.Members']=1
    mock.values['Group.Member[1].ID']=123;mock.values['Group.Member[1].Name']='Zeakus'
    mock.values['Group.Member[1].PctHPs']=100;mock.values['Group.Member[1].Class.ShortName']='WAR'
    mock.values['Spawn[id 444].Type']='NPC';mock.values['Spawn[id 444].PctHPs']=35
    eq(Coord.remote(testObs),nil,'wait for first kill focus heartbeat')
    publish('Zeakus',Obs.killQuery,'autolua-kill|123|815|444|'..(epoch+3000))
    eq(Coord.remote(testObs),444,'fresh same-zone tank kill focus')
    publish('Zeakus',Obs.killQuery,'autolua-kill|123|999|444|'..(epoch+3000))
    eq(Coord.remote(testObs),nil,'reject focus from previous zone')
    publish('Zeakus',Obs.killQuery,'autolua-kill|123|815|444|'..(epoch+3000))
    mock.values['Spawn[id 444].PctHPs']=0
    eq(Coord.remote(testObs),444,'retain living zero percent focus')
    mock.values['Spawn[id 444].Dead']='TRUE'
    eq(Coord.remote(testObs),nil,'reject confirmed dead focus')
    Obs.drop(testObs,'killTarget');mock.values=saved
end
Obs.drop(testObs,'tankHP')
eq(testObs.observations.tankHP,nil,'drop removes local observation')
print('PASS Actors snapshots, stale/wrong-ID/disconnect handling, scoped cleanup')

-- Direct tank HP is conservative and drives an earlier heal when the local
-- spawn cache is lagging, but a stale reading cannot force a heal.
mock.values['Me.Casting.ID']='0'
policy.observations=nil
mock.values['Me.XTarget[1].ID']='99'
mock.values['Spawn[id 123].PctHPs']='90'
mock.values['Me.SpellReady[Spiritual Remedy Rk. II]']='TRUE'
mock.values['Me.AltAbilityReady[Burst of Life]']='FALSE'
Obs.ensure(policy,'tankHP','Zeakus',Obs.hpQuery,123)
publish('Zeakus',Obs.hpQuery,'autolua-hp|123|42|'..(epoch+3000))
chosen=nil
eq(Tank.priorityHeal(policy,{}),true,'remote low HP triggers direct tank heal')
eq(chosen[2],123,'direct HP healing target')
assert(policy.messages[#policy.messages-1]:find('source=Actors',1,true) or
       policy.messages[#policy.messages]:find('hp=42',1,true))
mock.time=mock.time+3000
mock.values['Time.MillisecondsSinceEpoch']=tostring(epoch+6000)
chosen=nil
eq(Tank.priorityHeal(policy,{}),false,'stale remote low HP ignored')
print('PASS conservative direct tank HP selection and local fallback')

-- Explicit learned defensive fallback after repeated unconfirmed activations.
do
    local saved=mock.values
    mock.values={['Me.ActiveDisc.Name']='NULL',['Me.Endurance']=10000,
        ['Me.CombatAbilityReady[Stout Defense Rk. II]']='TRUE',
        ['Spell[Stout Defense Rk. II].RecastTime.Raw']=12000}
    local delayed=setup('war');delayed:set({},'defenseac','Stout Defense Rk. II')
    eq(War.discipline(delayed,'Stout Defense Rk. II',true),'PENDING','delayed AC defense request')
    mock.time=mock.time+1100;War.updateDisc(delayed)
    assert(delayed.warrior.pending,'allow AC defense client state more than one second to arrive')
    eq(delayed.warrior.failures['Stout Defense Rk. II'],nil,'latency is not an activation failure')
    mock.time=mock.time+700;mock.values['Me.ActiveDisc.Name']='Stout Defense Rk. II'
    War.updateDisc(delayed)
    eq(delayed.warrior.pending,nil,'late active defense confirms without retrying')
    eq(delayed.warrior.failures['Stout Defense Rk. II'],0,'late success clears failure counter')
    eq(delayed:get({},'defenseac'),'Stout Defense Rk. II','retain strongest learned defense')
    mock.values['Me.ActiveDisc.Name']='NULL'
    local emergency=setup('war');emergency:set({},'defenseac','Stout Defense Rk. II')
    emergency:set({},'missall','Fortitude Discipline')
    eq(War.discipline(emergency,'Stout Defense Rk. II',true),'PENDING','AC confirmation before health crash')
    mock.values['Me.PctHPs']=15
    eq(War.mitigate(emergency,true),false,'unavailable Fortitude does not discard pending AC defense')
    eq(emergency.warrior.pending.spell,'Stout Defense Rk. II','retain pending defense without emergency alternative')
    mock.values['Me.CombatAbilityReady[Fortitude Discipline]']='TRUE'
    eq(War.mitigate(emergency,true),true,'ready Fortitude preempts AC confirmation grace')
    eq(emergency.warrior.pending.spell,'Fortitude Discipline','emergency avoidance is pending immediately')
    mock.values=saved
end
print('PASS delayed warrior AC defense confirmation without false failure')

local fallback=setup('war')
fallback:set({},'defenseac','Stout Defense Rk. II')
mock.values['Me.ActiveDisc.Name']='NULL'
mock.values['Me.Casting.ID']='0'
mock.values['Me.CombatAbilityReady[Stout Defense Rk. II]']='TRUE'
mock.values['Spell[Stout Defense Rk. II].RecastTime.Raw']='12000'
mock.values['Me.Endurance']='1000'
mock.values['Spell[Steadfast Defense].RankName']='Steadfast Defense Rk. II'
mock.values['Me.CombatAbility[Steadfast Defense Rk. II]']='7'
mock.values['Me.CombatAbilityReady[Steadfast Defense Rk. II]']='TRUE'
eq(War.discipline(fallback,'Stout Defense Rk. II',true),'PENDING','first attempt')
fallback:call('event_discreject','You must meet the combat ability requirements.')
mock.time=mock.time+2600
War.updateDisc(fallback)
assert(fallback.messages[#fallback.messages]:find('You must meet',1,true))
mock.time=mock.time+12000
eq(War.discipline(fallback,'Stout Defense Rk. II',true),'PENDING','second attempt')
mock.time=mock.time+2600
War.updateDisc(fallback)
eq(fallback:get({},'defenseac'),'Steadfast Defense Rk. II','learned fallback selected')
eq(War.ready(fallback,'Stout Defense Rk. II'),false,'unconfirmed original suppressed')
eq(War.discipline(fallback,'Steadfast Defense Rk. II',true),'PENDING','fallback can be activated')
eq(mock.commands[#mock.commands],'/doability "Steadfast Defense Rk. II"','exact fallback activation')
print('PASS rejection capture, failure circuit breaker and learned defensive fallback')

-- A fresh active role peer contributes an eligible target even when local MA
-- and local XTarget have not updated. An idle peer or invalid target is ignored.
local warObs=setup('war')
warObs.funcs.checkaggro=function() end
warObs.funcs.sitcheck=function() end
warObs.funcs.downtimediscs=function() end
mock.values['Me.XTarget']='0'
mock.values['Me.XTarget[1].ID']='0'
mock.values['Me.XTarget[4].ID']='0'
mock.values['Me.GroupAssistTarget.ID']='0'
setMember('Group.MainAssist',111,'Dantea','MNK',106,100)
mock.values['Target.ID']='1'
mock.values['Me.Combat']='FALSE'
mock.values['Spawn[id 888].Type']='NPC'
mock.values['Spawn[id 888].Targetable']='TRUE'
mock.values['Spawn[id 888].LineOfSight']='TRUE'
mock.values['Spawn[id 888].PctHPs']='98'
mock.values['Spawn[id 888].Distance']='25'
warObs.observations=nil
Obs.ensure(warObs,'assistTarget','Dantea',Obs.assistQuery,111)
mock.values['Time.MillisecondsSinceEpoch']=tostring(epoch+6000)
publish('Dantea',Obs.assistQuery,'autolua-assist|111|888|FALSE|0|'..(epoch+6000))
local beforeCmd=#mock.commands
War.tick(warObs)
eq(#mock.commands,beforeCmd,'idle peer target is not an encounter')
publish('Dantea',Obs.assistQuery,'autolua-assist|111|888|TRUE|1|'..(epoch+6000))
War.tick(warObs)
eq(mock.commands[#mock.commands],'/squelch /target id 888','direct assist target acquired')
assert(warObs.messages[#warObs.messages]:find('source=actors-assist',1,true))
print('PASS live assist observation requires active combat and validated NPC')

-- Song logs contain the actual spell name and remaining duration.
local namedBard=setup('brd')
mock.values['Me.Gem[Named Song]']='3'
mock.values['Me.BuffDuration[Named Song].Raw']='1800'
mock.values['Spell[Named Song].MyCastTime.Raw']='3000'
namedBard:call('songqueue','Named Song')
assert(namedBard.messages[#namedBard.messages-1]:find('Song request=Named Song',1,true) or
       namedBard.messages[#namedBard.messages]:find('Song request=Named Song',1,true))
print('PASS named bard song diagnostics')

-- Use confirmed defensive abilities earlier, without replacing a strong
-- active defense or spending a long cooldown on a healthy warrior.
mock.values['Me.PctHPs']='100'
mock.values['Me.XTarget']='0'
mock.values['Me.XTarget[1].ID']='0'
mock.values['Me.GroupAssistTarget.ID']='0'
mock.values['Me.Combat']='FALSE'
mock.values['Me.ActiveDisc.Name']='NULL'
local mit=setup('war')
mit:set({},'absorball',"Pain Doesn't Hurt Rk. II")
mock.values["Me.CombatAbilityReady[Pain Doesn't Hurt Rk. II]"]='TRUE'
mock.values["Spell[Pain Doesn't Hurt Rk. II].RecastTime.Raw"]='300000'
mock.values['Me.Endurance']='10000'
eq(War.mitigate(mit),false,'healthy warrior preserves long cooldown')
mock.values['Me.PctHPs']='63'
eq(War.mitigate(mit),true,'proactive confirmed absorption')
eq(mock.commands[#mock.commands],string.format('/doability %q',"Pain Doesn't Hurt Rk. II"),'earlier absorption')
mock.values["Me.CombatAbilityReady[Pain Doesn't Hurt Rk. II]"]='FALSE'
War.updateDisc(mit)
mit:set({},'parryall','Flash of Anger')
mock.values['Me.CombatAbilityReady[Flash of Anger]']='TRUE'
mock.values['Me.AltAbilityReady[Brace for Impact]']='FALSE'
mock.values["Me.AltAbilityReady[Warlord's Tenacity]"]='FALSE'
mock.values['Me.PctHPs']='45'
mock.values['Me.ActiveDisc.Name']='Last Stand Discipline'
local cmds=#mock.commands
eq(War.mitigate(mit),false,'do not replace strong existing defensive discipline')
eq(#mock.commands,cmds,'no replacement request')
mock.values['Me.ActiveDisc.Name']='NULL'
eq(War.mitigate(mit),true,'emergency avoidance when no strong disc')
eq(mock.commands[#mock.commands],'/doability "Flash of Anger"','avoidance request')
print('PASS earlier confirmed mitigation, cooldown preservation, active-defense protection')
local hardMit=setup('war')
hardMit:set({},'meleemit','Last Stand Discipline Rk. II')
mock.values['Me.PctHPs']='100';mock.values['Me.ActiveDisc.Name']='Stout Defense'
mock.values['Me.CombatAbilityReady[Last Stand Discipline Rk. II]']='TRUE'
eq(War.mitigate(hardMit,true),true,'use major defense before damage on hard encounter')
eq(mock.commands[#mock.commands],'/stopdisc','replace only the lower AC defense early')
mock.values['Me.CombatAbilityReady[Last Stand Discipline Rk. II]']='FALSE'
mock.values['Me.ActiveDisc.Name']='NULL'

-- The wipe reached 2% HP while Last Stand was active. In this specific
-- critical hard-encounter state, ready Fortitude must be allowed to take over.
do
    local saved=mock.values
    mock.values={['Me.PctHPs']='20',['Me.Standing']='TRUE',['Me.ActiveDisc.Name']='Last Stand Discipline',
        ['Me.CombatAbilityReady[Fortitude Discipline]']='TRUE',['Me.Endurance']='20000'}
    local criticalWar=setup('war')
    criticalWar:set({},'missall','Fortitude Discipline')
    eq(War.mitigate(criticalWar,true),true,'hard near-death tank uses Fortitude over exhausted sustained mitigation')
    eq(mock.commands[#mock.commands],'/stopdisc','replace sustained defense only at critical hard-fight HP')
    mock.values['Me.ActiveDisc.Name']='NULL';War.updateDisc(criticalWar)
    eq(mock.commands[#mock.commands],'/doability "Fortitude Discipline"','issue complete avoidance when prior disc ends')
    mock.values=saved
end
print('PASS hard-fight emergency avoidance overrides sustained mitigation at near-death HP')

-- A single moderate dip in an ordinary encounter preserves long cooldowns.
-- The count is unique living hostile NPCs, not the number of nearby spawns.
do
    local saved=mock.values
    mock.values={['Me.PctHPs']='30',['Me.Combat']='TRUE',['Me.Standing']='TRUE',
        ['Me.ActiveDisc.Name']='NULL',['Me.Endurance']='10000',['Me.XTargetSlots']='13',
        ['Group.MainAssist.ID']='0',['Me.GroupAssistTarget.ID']='0',['Target.ID']='801',
        ['SpawnCount[NPC radius 60 zradius 50]']='12'}
    local w=setup('war')
    w.funcs.checkaggro=function() end;w.funcs.sitcheck=function() end
    w:set({},'meleemit','Last Stand Discipline Rk. II');w:set({},'missall','Fortitude Discipline')
    w:set({},'bmdisc','Dichotomic Shield')
    for _,spell in ipairs({'Last Stand Discipline Rk. II','Fortitude Discipline','Dichotomic Shield'}) do
        mock.values['Me.CombatAbilityReady['..spell..']']='TRUE'
    end
    mock.values['Me.AltAbilityReady[Brace for Impact]']='TRUE'
    mock.values["Me.AltAbilityReady[Warlord's Tenacity]"]='TRUE'
    local function enemy(slot,id,named,hp,dist)
        local e='Me.XTarget['..slot..']'
        mock.values[e..'.ID']=id;mock.values[e..'.Type']='NPC';mock.values[e..'.PctHPs']=hp
        mock.values[e..'.Distance']=dist;mock.values[e..'.Named']=named and 'TRUE' or 'FALSE'
        mock.values[e..'.PctAggro']=100
    end
    enemy(1,801,false,100,10);mock.values['Me.XTarget']=1
    War.tick(w);eq(w.warriorHardEncounter,false,'one mob with nearby bystanders is not a hard fight')
    eq(War.mitigate(w),false,'save long defense even at 30 percent on one ordinary mob')
    enemy(4,802,false,100,15);enemy(7,802,false,100,15);mock.values['Me.XTarget']=3
    War.tick(w);eq(w.warriorHostileCount,2,'duplicate NPC does not inflate count')
    eq(w.warriorHardEncounter,false,'two distinct ordinary mobs do not spend major defense')
    enemy(7,803,false,100,150);War.tick(w);eq(w.warriorHardEncounter,false,'distant NPC does not inflate count')
    enemy(7,803,false,100,20);War.tick(w);eq(w.warriorHardEncounter,true,'three distinct hostile NPCs trigger major defense')
    eq(mock.commands[#mock.commands],'/doability "Last Stand Discipline Rk. II"','three mobs start Last Stand')
    local named=setup('war');named:set({},'meleemit','Last Stand Discipline Rk. II')
    named.funcs.checkaggro=function() end;named.funcs.sitcheck=function() end
    enemy(1,801,true,100,10);mock.values['Me.XTarget']=1
    mock.values['Me.PctHPs']='100'
    War.tick(named);eq(named.warriorHardEncounter,true,'one named NPC triggers major defense')
    eq(mock.commands[#mock.commands],'/doability "Last Stand Discipline Rk. II"','named starts Last Stand')
    mock.values=saved
end
print('PASS warrior named and three-hostile long-defense policy')

-- Replay the wipe's small-encounter health collapse through the full tick:
-- recovery between critical samples must not hide a failing defense.
do
    local saved,savedTime=mock.values,mock.time
    mock.values={['Me.PctHPs']='35',['Me.Combat']='TRUE',['Me.Standing']='TRUE',
        ['Me.ActiveDisc.Name']='Courageous Defense',['Me.Endurance']='20000',
        ['Me.XTarget']='1',['Me.XTargetSlots']='13',['Target.ID']='801',
        ['Me.XTarget[1].ID']='801',['Me.XTarget[1].Type']='NPC',
        ['Me.XTarget[1].PctHPs']='100',['Me.XTarget[1].Distance']='10',
        ['Me.XTarget[1].Named']='FALSE',['Me.XTarget[1].PctAggro']='100',
        ['Me.CombatAbilityReady[Last Stand Discipline]']='TRUE',
        ['Me.CombatAbilityReady[Fortitude Discipline]']='TRUE'}
    local function fighter()
        local w=setup('war')
        w.funcs.checkaggro=function() end;w.funcs.sitcheck=function() end
        w:set({},'meleemit','Last Stand Discipline');w:set({},'missall','Fortitude Discipline')
        return w
    end
    local w=fighter()
    War.tick(w);eq(w.warriorHardEncounter,false,'first 35 percent sample preserves cooldowns')
    mock.time=mock.time+999
    War.tick(w);eq(w.warriorHardEncounter,false,'rapid pulses are not separate critical samples')
    mock.values['Me.PctHPs']='100';War.tick(w)
    mock.time=mock.time+1;mock.values['Me.PctHPs']='35'
    War.tick(w);eq(w.warriorHardEncounter,true,'second critical sample escalates one ordinary mob')
    eq(w.warrior.pending.spell,'Last Stand Discipline','escalation replaces weak AC defense')
    mock.values['Me.ActiveDisc.Name']='NULL';War.updateDisc(w)
    eq(mock.commands[#mock.commands],'/doability "Last Stand Discipline"','activate sustained mitigation after replacement')
    mock.values['Me.CombatAbilityReady[Last Stand Discipline]']='FALSE';War.updateDisc(w)
    mock.values['Me.PctHPs']='100';War.tick(w)
    eq(w.warriorHardEncounter,true,'healing does not clear escalation mid-fight')
    mock.values['Me.XTarget']='0';mock.values['Me.XTarget[1].ID']='0';War.tick(w)
    eq(w.warriorHardEncounter,false,'combat clear resets defense policy')
    eq(w.warrior.healthEscalated,nil,'combat clear resets health latch')
    eq(w.warrior.criticalSince,nil,'combat clear resets critical sampling')

    mock.values['Me.XTarget']='1';mock.values['Me.XTarget[1].ID']='801'
    mock.values['Me.CombatAbilityReady[Last Stand Discipline]']='TRUE'
    mock.values['Me.PctHPs']='30'
    local stale=fighter();War.tick(stale)
    mock.time=mock.time+10001;War.tick(stale)
    eq(stale.warriorHardEncounter,false,'old isolated critical sample expires')

    mock.values['Me.PctHPs']='15';mock.values['Me.ActiveDisc.Name']='Courageous Defense'
    local dying=fighter();War.tick(dying)
    eq(dying.warriorHardEncounter,true,'single near-death sample escalates immediately')
    eq(dying.warrior.pending.spell,'Fortitude Discipline','near-death avoidance precedes ready sustained mitigation')
    eq(mock.commands[#mock.commands],'/stopdisc','near-death replacement requested')
    mock.values['Me.ActiveDisc.Name']='NULL';War.updateDisc(dying)
    eq(mock.commands[#mock.commands],'/doability "Fortitude Discipline"','near-death avoidance activated')

    mock.values['Me.CombatAbilityReady[Fortitude Discipline]']='FALSE'
    local fallback=fighter();War.tick(fallback)
    eq(fallback.warrior.pending.spell,'Last Stand Discipline','unavailable avoidance falls back to sustained mitigation')
    mock.values=saved;mock.time=savedTime
end
print('PASS small-encounter health escalation, emergency priority, cooldown fallback and combat reset')

-- Defense family can be confirmed by its effect even if the UI label
-- and readiness report are unreliable. Record diagnostic equipment data.
local dia=setup('war')
dia:set({},'defenseac','Stout Defense Rk. II')
mock.values['Me.ActiveDisc.Name']='NULL'
mock.values['Me.CombatAbilityReady[Stout Defense Rk. II]']='TRUE'
mock.values['Me.BuffDuration[Stout Defense Rk. II].Raw']='0'
mock.values['Me.Inventory[secondary].Type']='Shield'
mock.values['Window[CombatAbilityWnd].Child[CAW_CombatEffectLabel].Text']='No Effect'
mock.values['Spell[Stout Defense Rk. II].Stacks']='TRUE'
mock.values['Spell[Stout Defense Rk. II].WillLand']='TRUE'
eq(War.discipline(dia,'Stout Defense Rk. II',true),'PENDING','diagnostic discipline request')
assert(dia.messages[#dia.messages-1]:find('secondary_type=Shield',1,true))
mock.values['Me.BuffDuration[Stout Defense Rk. II].Raw']='60000'
War.updateDisc(dia)
assert(dia.messages[#dia.messages]:find('Discipline confirmed',1,true))
eq(War.ready(dia,'Stout Defense Rk. II'),false,'already active effect is not recast')
mock.values['Target.Distance']='28'
mock.values['Target.MaxRangeTo']='18'
mock.values['Target.LineOfSight']='TRUE'
cmds=#mock.commands
War.ability(dia,'Taunt')
eq(#mock.commands,cmds,'no premature taunt outside melee distance')
mock.values['Target.Distance']='15'
War.ability(dia,'Taunt')
eq(mock.commands[#mock.commands],'/squelch /doability Taunt','in-range taunt')
print('PASS discipline diagnostics and actual effect confirmation; taunt range')

-- Emergency healing begins at 40%, with a ready instant AA preferred.
policy.observations=nil
policy:set({},'ClickHealTimer',0)
mock.values['Me.XTarget[1].ID']='99'
mock.values['Spawn[id 123].PctHPs']='39'
mock.values['Me.AltAbilityReady[Burst of Life]']='TRUE'
aa=nil
eq(Tank.priorityHeal(policy,{}),true,'emergency AA before 35%')
eq(aa[1],'7689','instant AA at 39%')
mock.values['Me.AltAbilityReady[Burst of Life]']='FALSE'
policy:set({},'patchheal2','Fifteenth Emblem Rk. II')
mock.values['Me.Gem[Fifteenth Emblem Rk. II]']='5'
mock.values['Me.SpellReady[Fifteenth Emblem Rk. II]']='TRUE'
mock.values['Spell[Fifteenth Emblem Rk. II].Mana']='900'
chosen=nil
eq(Tank.priorityHeal(policy,{}),true,'earlier patch heal without AA')
eq(chosen[1],'Fifteenth Emblem Rk. II','urgent direct patch choice')
mock.values['Me.AltAbilityReady[Burst of Life]']='TRUE'
policy:set({},'ClickHealTimer',0)
policy.activeCast={spell='Fervid Renewal Rk. II',targetId=123}
mock.values['Spawn[id 123].PctHPs']='24'
mock.values['Me.CastTimeLeft']='2000'
policy.tankWaitNext=0
eq(Tank.monitorWait(policy,true),false,'do not interrupt a tank cast for AA still paced after prior attempt')
policy.tankAANext={};policy.tankWaitNext=0
eq(Tank.monitorWait(policy,true),true,'near-death slow tank cast yields to ready instant AA')
mock.values['Me.CastTimeLeft']='800'
policy.tankWaitNext=0
eq(Tank.monitorWait(policy,true),false,'nearly completed tank heal protected')
print('PASS 40% emergency response and near-death preemption safeguards')

-- Defensive AAs during hard encounters, before critical damage, and instant
-- tank/group healing and equalization when direct heals would be too slow.
policy.tankAANext={};policy.tankMinimum=nil
policy:set({},'ClickHealTimer',0)
mock.values['Me.Casting.ID']='0'
mock.values['Me.XTarget[1].Named']='TRUE'
mock.values['Spawn[id 123].PctHPs']='96'
mock.values['Me.ID']='101';mock.values['Me.PctHPs']='100'
mock.values['Group.Member[1].ID']='111';mock.values['Group.Member[1].PctHPs']='100'
mock.values['Group.Member[2].ID']='123';mock.values['Group.Member[2].PctHPs']='95'
mock.values['Group.Member[3].ID']='124';mock.values['Group.Member[3].PctHPs']='100'
mock.values['Me.AltAbilityReady[463]']='TRUE'
mock.values['Me.AltAbilityReady[1065]']='TRUE'
local protectionCast=require('automacros.cast')
local originalProtectionAA=protectionCast.aa
protectionCast.aa=function(r,id) r.funcs.aanow(r,tostring(id),123);return 'CAST_SUCCESS' end
mock.values['Target.ID']='123';mock.values['Target.BuffsPopulated']='TRUE'
for _,id in ipairs({463,1065}) do
    mock.values['Me.AltAbility['..id..'].Spell.Name']='Protection '..id
    mock.values['Spell[Protection '..id..'].StacksTarget']='TRUE'
end
aa=nil
eq(Tank.priorityHeal(policy,{}),true,'preventive guardian before tank is hurt')
eq(aa[1],'463','Divine Guardian priority')
eq(aa[2],123,'guardian applied to tank')
eq(Tank.priorityHeal(policy,{}),true,'guardian retry paced, regen next')
eq(aa[1],'1065','Focused Celestial Regeneration priority')
protectionCast.aa=originalProtectionAA
mock.values['Spawn[id 123].PctHPs']='52'
eq(Tank.priorityHeal(policy,{}),true,'hard fight burst before critical HP')
eq(aa[1],'7689','early Burst of Life')
mock.values['Me.AltAbilityReady[Burst of Life]']='FALSE'
mock.values['Me.AltAbilityReady[Divine Arbitration]']='TRUE'
mock.values['Spawn[id 123].PctHPs']='52'
eq(Tank.priorityHeal(policy,{}),true,'arbitration when healthy allies can support tank despite burst timer')
eq(aa[1],'169','Divine Arbitration')
mock.values['Me.AltAbilityReady[Divine Arbitration]']='FALSE'
mock.values['Me.AltAbilityReady[137]']='TRUE'
mock.values['Group.Member[1].PctHPs']='60'
mock.values['Spawn[id 123].PctHPs']='65'
eq(Tank.priorityHeal(policy,{}),true,'group instant heal before slower spell')
eq(aa[1],'137','Beacon of Life')
for _,k in ipairs({'463','1065','137'}) do mock.values['Me.AltAbilityReady['..k..']']='FALSE' end
mock.values['Me.XTarget[1].Named']='FALSE'
print('PASS preventive cleric AAs, early Burst, Arbitration and Beacon priority')
-- A ready epic replaces unavailable Arbitration before direct spells,
-- without overriding a ready AA, unsafe group balance, or item cooldowns.
do
    local emergency=setup('clr')
    local saved=mock.values
    mock.values={['Me.XTarget']='3',['Me.XTarget[1].ID']='99',
        ['Me.ID']='101',['Me.PctHPs']='100',['Me.CurrentMana']='10000',
        ['Spawn[id 123].PctHPs']='52',['Spawn[id 123].Distance']='10',
        ['Group.Members']='2',['Group.Member[1].ID']='111',['Group.Member[1].PctHPs']='100',
        ['Group.Member[2].ID']='123',['Group.Member[2].PctHPs']='52',
        ['Me.Casting.ID']='0',['Me.AltAbilityReady[Burst of Life]']='FALSE',
        ['Me.AltAbilityReady[Divine Arbitration]']='FALSE',
        ['FindItem[=Aegis of Superior Divinity].ID']='1001',
        ['FindItem[=Aegis of Superior Divinity].Timer']='0',
        ['Me.ItemReady[Aegis of Superior Divinity]']='TRUE',
        ['Me.Gem[Merciful Remedy]']='2',['Me.SpellReady[Merciful Remedy]']='TRUE',
        ['Spell[Merciful Remedy].Mana']='100'}
    emergency:set({},'tankid',123);emergency:set({},'tankname','Zeakus')
    emergency:set({},'remedyheal1','Merciful Remedy')
    local item,spell,ability
    emergency.funcs.itemnow=function(_,name) item=name end
    emergency.funcs.spellqueue=function(_,name) spell=name;return 'CAST_SUCCESS' end
    emergency.funcs.aanow=function(_,id) ability=id end
    eq(Tank.priorityHeal(emergency,{}),true,'epic handles Arbitration cooldown')
    eq(item,'Aegis of Superior Divinity','prefer Aegis before ready direct heal')
    eq(spell,nil,'direct heal cannot starve epic')
    item=nil
    eq(Tank.priorityHeal(emergency,{}),true,'unconfirmed epic falls back to direct heal during retry delay')
    eq(item,nil,'do not spam unconfirmed epic')
    eq(spell,'Merciful Remedy','direct heals remain available while epic retry paced')
    emergency.tankEpicNext=nil;emergency.tankAANext={}
    mock.values['Me.AltAbilityReady[Divine Arbitration]']='TRUE'
    eq(Tank.priorityHeal(emergency,{}),true,'Arbitration takes precedence when available')
    eq(ability,'169','use ready Arbitration instead of epic')
    eq(item,nil,'do not spend epic alongside ready Arbitration')
    mock.values['Me.AltAbilityReady[Divine Arbitration]']='FALSE'
    mock.values['FindItem[=Aegis of Superior Divinity].Timer']='100'
    spell=nil;Tank.priorityHeal(emergency,{})
    eq(item,nil,'epic cooldown prevents use');eq(spell,'Merciful Remedy','cooldown retains direct healing')
    mock.values['FindItem[=Aegis of Superior Divinity].Timer']='NULL'
    Tank.priorityHeal(emergency,{})
    eq(item,nil,'unknown epic timer is not ready')
    mock.values['FindItem[=Aegis of Superior Divinity].Timer']='0'
    mock.values['Me.ItemReady[Aegis of Superior Divinity]']='FALSE'
    Tank.priorityHeal(emergency,{})
    eq(item,nil,'client item readiness required')
    mock.values['Me.ItemReady[Aegis of Superior Divinity]']='TRUE'
    mock.values['Group.Member[1].PctHPs']='25'
    Tank.priorityHeal(emergency,{})
    eq(item,nil,'do not redistribute from a critically injured ally')
    mock.values['Group.Member[1].PctHPs']='100';mock.values['Window[CastingWindow].Open']='TRUE'
    Tank.priorityHeal(emergency,{})
    eq(item,nil,'do not click epic while MQ2Cast is busy')
    mock.values['Window[CastingWindow].Open']=nil
    emergency.funcs.itemnow=function(_,name)
        item=name;mock.values['FindItem[='..name..'].Timer']='100'
    end
    eq(Tank.priorityHeal(emergency,{}),true,'available epic is retried after guards clear')
    eq(item,'Aegis of Superior Divinity','request shield')
    assert(emergency.messages[#emergency.messages]:find('activation confirmed',1,true),'confirm epic through cooldown')
    item=nil;mock.values['FindItem[=Aegis of Superior Divinity].ID']='0';emergency.tankEpicNext=nil
    mock.values['FindItem[=Harmony of the Soul].ID']='1002'
    mock.values['FindItem[=Harmony of the Soul].Timer']='0'
    mock.values['Me.ItemReady[Harmony of the Soul]']='TRUE'
    Tank.priorityHeal(emergency,{})
    eq(item,'Harmony of the Soul','support 1.5 epic when 2.0 is absent')
    mock.values=saved
end
print('PASS cleric Arbitration-to-Aegis fallback, direct-heal priority, cooldown confirmation and safety guards')
-- No optional ward or resurrection while a full pack is killing the tank
-- and a direct heal is about to recover.
do
    local saved=mock.values
    mock.values={['Me.XTarget']='4',['Me.XTarget[1].ID']='99',['Me.PctHPs']='100',
        ['Spawn[id 123].PctHPs']='55',['Spawn[id 123].Distance']='10',['Me.Casting.ID']='0',
        ['Me.Gem[Spiritual Remedy Rk. II]']='2',['Me.GemTimer[Spiritual Remedy Rk. II].Raw']='1000',
        ['Me.SpellReady[Spiritual Remedy Rk. II]']='FALSE'}
    policy:set({},'tankid',123);policy:set({},'tankname','Zeakus')
    policy:set({},'remedyheal1','Spiritual Remedy Rk. II')
    policy.tankMinimum=nil;policy.tankAANext={}
    chosen=nil
    eq(Tank.priorityHeal(policy,{}),true,'hold for soon-recovered direct heal while tank is critical')
    eq(chosen,nil,'do not choose slower optional heal')
    eq(Tank.safeRez(policy),false,'do not rez into active pack')
    mock.values['Me.XTarget']='0';mock.values['Me.XTarget[1].ID']='0'
    mock.values['Group.Members']='1';mock.values['Group.Member[1].Aggressive']='TRUE'
    eq(Tank.safeRez(policy),false,'party still fighting, no rez')
    mock.values['Group.Member[1].Aggressive']='FALSE'
    eq(Tank.safeRez(policy),true,'rez after fight clears')
    mock.values=saved
end

-- A puller with no damaged cleric XTarget still needs an urgent heal.
do
    local saved=mock.values
    mock.values={['Me.XTarget']='0',['Me.XTarget[1].ID']='0',['Me.PctHPs']='100',
        ['Me.PctMana']='100',['Me.CurrentMana']='20000',['Me.Casting.ID']='0',
        ['Group.Members']='2',['Group.Member[1].Class.ShortName']='WAR',
        ['Group.Member[1].ID']='123',['Group.Member[1].PctHPs']='100',
        ['Group.Member[2].Class.ShortName']='MNK',['Group.Member[2].ID']='124',
        ['Group.Member[2].PctHPs']='64',['Group.Member[2].Distance']='120',
        ['Spawn[id 124].LineOfSight']='TRUE',['Me.AltAbility[Burst of Life].ID']='7689',
        ['Me.AltAbilityReady[Burst of Life]']='TRUE',['Me.AltAbility[Burst of Life].Spell.Range']='200'}
    policy.pullerHealAANext=nil;aa=nil
    eq(Tank.priorityPullerHeal(policy,{}),true,'heal puller before own XTarget appears')
    eq(aa[1],'7689','Burst of Life for endangered puller')
    eq(aa[2],124,'puller receives emergency AA')
    mock.values['Me.AltAbilityReady[Burst of Life]']='FALSE'
    mock.values['Me.Gem[Spiritual Remedy Rk. II]']='2'
    mock.values['Me.SpellReady[Spiritual Remedy Rk. II]']='TRUE'
    mock.values['Spell[Spiritual Remedy Rk. II].Range']='200'
    chosen=nil
    eq(Tank.priorityPullerHeal(policy,{}),true,'quick direct heal when AA unavailable')
    mock.values['Spawn[id 124].LineOfSight']='FALSE'
    eq(Tank.priorityPullerHeal(policy,{}),false,'do not cast through unknown line of sight')
    mock.values=saved
end
print('PASS emergency puller healing without cleric XTarget or 50-unit legacy gate')

do
    local saved=mock.values
    mock.values={['Me.XTarget']='1',['Me.XTargetSlots']='13',['Me.XTarget[1].ID']='901',
        ['Me.XTarget[1].PctAggro']='10',['Spawn[id 901].Type']='NPC',
        ['Spawn[id 901].TargetOfTarget.ID']='123',['Me.ID']='101',['Me.PctHPs']='100',
        ['Me.PctMana']='90',['Me.Casting.ID']='0',['Spawn[id 123].PctHPs']='100',
        ['Spawn[id 123].Type']='PC',['Group.Members']='2',
        ['Group.Member[1].Class.ShortName']='WAR',['Group.Member[1].ID']='123',
        ['Group.Member[1].PctHPs']='100',['Group.Member[1].Name']='Zeakus',
        ['Group.Member[2].Class.ShortName']='MNK',['Group.Member[2].PctHPs']='0',
        ['Group.Member[2].Name']='Dantea',['Group.Member[2].Hovering']='TRUE',
        ['Me.AltAbility[Blessing of Resurrection].ID']='3800',
        ['Me.AltAbilityReady[Blessing of Resurrection]']='TRUE',
        ['Me.AltAbility[Blessing of Resurrection].Spell.Range']='200',
        ['Me.AltAbility[Blessing of Resurrection].Spell.ID']='12786',
        ['Spawn[pccorpse noalert 3 group radius 200 zradius 50].ID']='501',
        ['Spawn[id 501].CleanName']="Dantea's corpse",['Spawn[id 501].LineOfSight']='TRUE',
        ['Spawn[id 501].Distance3D']='150',['Target.ID']='501'}
    policy:set({},'tankid',123);policy:set({},'tankname','Zeakus')
    policy.rezPending=nil;policy.rezNextAttempt=nil;aa=nil
    eq(Tank.safeCombatRez(policy),true,'controlled ordinary fight permits non-tank rez')
    mock.values['Spawn[id 123].PctHPs']='94'
    eq(Tank.safeCombatRez(policy),false,'tank health takes precedence')
    mock.values['Spawn[id 123].PctHPs']='100'
    mock.values['Me.XTarget']='3'
    eq(Tank.safeCombatRez(policy),false,'no rez into hard pack')
    mock.values['Me.XTarget']='1'
    mock.values['Spawn[id 901].TargetOfTarget.ID']='101'
    eq(Tank.safeCombatRez(policy),false,'cleric has hostile victim')
    mock.values['Spawn[id 901].TargetOfTarget.ID']='123'
    mock.values['Spawn[id 501].CleanName']="Zeakus's corpse"
    eq(Tank.tryRezAA(policy,true),false,'never combat rez the tank')
    mock.values['Spawn[id 501].CleanName']="Dantea's corpse"
    eq(Tank.tryRezAA(policy,true),true,'offer in-range AA rez without corpse drag')
    eq(aa[1],'3800','learned resurrection AA')
    eq(aa[2],501,'target monk corpse within actual 200-unit AA range')
    eq(policy.rezPending.id,501,'unconfirmed cast not prematurely alerted')
    mock.values['Me.AltAbilityReady[Blessing of Resurrection]']='FALSE'
    eq(Tank.tryRezAA(policy,true),true,'confirm resurrection offer')
    eq(policy.rezPending,nil,'successful activation clears pending state')
    mock.values['Me.AltAbilityReady[Blessing of Resurrection]']='TRUE'
    eq(Tank.tryRezAA(policy,true),true,'second mock combat rez request')
    mock.values['Me.Casting.ID']='12786';mock.values['Spawn[id 123].PctHPs']='65'
    eq(Tank.tryRezAA(policy,true),true,'unsafe ongoing combat rez preempted')
    eq(mock.commands[#mock.commands],'/stopcast','interrupt only the owned rez cast')
    eq(policy.rezPending,nil,'aborted combat rez not falsely confirmed')
    mock.values=saved
end
print('PASS controlled combat rez, tank/pack safety, actual AA range and activation confirmation')

-- The spell remains available when a trained resurrection AA is cooling down.
do
    local saved=mock.values
    mock.values={['Me.XTarget']='0',['Me.XTarget[1].ID']='0',['Me.CombatState']='ACTIVE',
        ['Me.AltAbility[Blessing of Resurrection].ID']='3800',
        ['Me.AltAbilityReady[Blessing of Resurrection]']='FALSE',
        ['Spawn[pccorpse noalert 3 group radius 100 zradius 50].ID']='501',
        ['Target.ID']='501',['Target.Type']='Corpse',['Target.Distance']='5',
        ['Me.Book[Reviviscence]']='1',['Me.CurrentMana']='10000',['Spell[Reviviscence].Mana']='1000'}
    policy.rezPending=nil;policy.rezNextAttempt=nil;chosen=nil
    policy:call('rezcheck')
    eq(chosen[1],'Reviviscence','learned AA cooldown permits spell fallback')
    eq(chosen[2],501,'rez the confirmed group corpse')
    mock.values=saved
end
print('PASS out-of-combat 96-percent spell rez fallback on AA cooldown')

do
    local saved=mock.values
    mock.values={['Rez.Accept']='FALSE'}
    local before=#mock.commands
    setup('war')
    local enabled=false
    for i=before+1,#mock.commands do if mock.commands[i]=='/rez accept on' then enabled=true end end
    eq(enabled,true,'startup enables disabled automatic rez acceptance')
    mock.values={['Rez.Accept']='TRUE'}
    before=#mock.commands;setup('war')
    for i=before+1,#mock.commands do
        assert(mock.commands[i]~='/rez accept on','do not toggle already-enabled acceptance')
    end
    mock.values=saved
end
print('PASS startup ensures MQ2Rez acceptance without changing percent or bind policy')
print('PASS critical heal recovery reservation and safe out-of-combat resurrection')


-- Deadline-based bard scheduling selects endangered core buffs before
-- an expired secondary buff and only clicks an item with adequate slack.
mock.values['Me.XTarget[1].ID']='0'
mock.values['Me.XTarget']='0'
mock.values['Me.Combat']='FALSE'
local rotation=setup('brd')
rotation:set({},'castready',0)
rotation:set({},'UseSlow',0)
rotation:set({},'bmsong','NULL')
rotation:set({},'darksword','Test Click')
local names={song1='Arcane',song2='War March',song3='Aria',song4='Suffering',song5='Pulse'}
for key,spellName in pairs(names) do
    rotation:set({},key,spellName)
    mock.values['Me.Gem['..spellName..']']='2'
    mock.values['Me.GemTimer['..spellName..'].Raw']='0'
    mock.values['Spell['..spellName..'].MyCastTime.Raw']='2850'
    mock.values['Spell['..spellName..'].Mana']='0'
    mock.values['Me.BuffDuration['..spellName..'].Raw']='10000'
end
mock.values['Me.BuffDuration[War March].Raw']='310'
mock.values['Me.BuffDuration[Aria].Raw']='4200'
mock.values['Me.BuffDuration[Arcane].Raw']='0'
local selected
rotation.funcs.songqueue=function(_,name) selected=name end
rotation.funcs.itemnow=function(_,name) selected=name end
rotation.funcs.songitem=function(_,name) selected=name;return true end
eq(Bard.scheduleCombat(rotation),true,'choose urgent core song')
eq(selected,'War March','earliest-expiring critical song')
mock.time=mock.time+4000
mock.values['Me.BuffDuration[War March].Raw']='24000'
mock.values['Me.BuffDuration[Aria].Raw']='1500'
eq(Bard.scheduleCombat(rotation),true,'refresh next core')
eq(selected,'Aria','core before expired secondary song')
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='6000' end
mock.values['FindItem[Test Click].ID']='1'
mock.values['Me.ItemReady[Test Click]']='TRUE'
mock.values["Me.BuffDuration[Item Benefit: Doben's Spry Sonata Rk. II].Raw"]='0'
eq(Bard.scheduleCombat(rotation),true,'refresh core instead of clicking when deadlines are close')
assert(selected~='Test Click','core deadline cannot be spent on the item')
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='15000' end
eq(Bard.scheduleCombat(rotation),true,'item only when core has time')
eq(selected,'Test Click','item after core schedule')
print('PASS bard deadline ordering, core priority, safe item timing')

-- A secondary due now must not consume a core song's final safe cast.
rotation.songAttempts={};rotation:set({},'darkswordtimer',0)
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='6000' end
mock.values['Me.BuffDuration[Arcane].Raw']='0'
eq(Bard.scheduleCombat(rotation),true,'early core refresh before secondary')
eq(selected,'Aria','protect core deadline before optional cast')
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='15000' end
mock.values['Me.BuffDuration[Arcane].Raw']='0'
eq(Bard.scheduleCombat(rotation),true,'secondary if core has sufficient slack')
eq(selected,'Arcane','secondary still refreshed when safe')
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='10000' end
mock.values['FindItem[Test Click].CastTime.Raw']='8000'
eq(Bard.scheduleCombat(rotation),true,'refresh core when a long item cannot fit upcoming deadlines')
assert(selected~='Test Click','long item cast cannot consume core refresh budget')
mock.values['FindItem[Test Click].CastTime.Raw']='0'

-- Keep only essential support warm out of combat. Neither a selected
-- NPC nor an expired secondary buff should cause a downtime slow.
rotation.songAttempts={}
rotation:set({},'UseSlow',1);rotation:set({},'slowsong','Test Slow')
mock.values['Target.Type']='NPC';mock.values['Target.ID']='999'
mock.values['Target.Distance']='20';mock.values['Target.Buff[Test Slow].SpellID']='0'
mock.values['Me.Gem[Test Slow]']='9';mock.values['Me.GemTimer[Test Slow].Raw']='0'
mock.values['Spell[Test Slow].MyCastTime.Raw']='1500';mock.values['Spell[Test Slow].Mana']='0'
mock.values['Me.BuffDuration[Pulse].Raw']='0'
eq(Bard.scheduleCombat(rotation,true),true,'maintain missing core song during downtime')
eq(selected,'Pulse','do not slow selected NPC out of combat')
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='15000' end
mock.values['Me.BuffDuration[Arcane].Raw']='0'
eq(Bard.scheduleCombat(rotation,true),false,'no secondary, combat burst or item during downtime')
mock.values['Me.BuffDuration[Aria].Raw']='0'
mock.values['Me.Aura[1]']='Test Aura';mock.values['Spell[Test Aura].ID']='1234'
mock.values['Me.Moving']='FALSE';mock.values['Me.Invis']='FALSE'
mock.values['Me.Standing']='TRUE';mock.values['Me.State']='STAND'
rotation:set({},'regensong','NULL')
rotation:call('downtimesongs')
eq(selected,'Aria','bard main downtime routine runs core scheduler')
rotation.songAttempts={}
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='15000' end
rotation:set({},'darkswordtimer','15s')
print('PASS bard warm core songs, optional-cast slack and actual item cast duration')

-- A warrior with no mana pool is not a recovery deficit; a group member
-- missing endurance is, provided the core song deadline permits it.
local originalRecoveryValues=mock.values
mock.values={}
for k,v in pairs(originalRecoveryValues) do mock.values[k]=v end
rotation.songAttempts={}
rotation:set({},'regensong','Test Crescendo')
mock.values['Me.Gem[Test Crescendo]']='11'
mock.values['Me.GemTimer[Test Crescendo].Raw']='0'
mock.values['Spell[Test Crescendo].MyCastTime.Raw']='3000'
mock.values['Spell[Test Crescendo].Mana']='0'
mock.values['Me.PctMana']='100';mock.values['Me.PctEndurance']='100'
mock.values['Me.PctHPs']='100';mock.values['Group.Members']='2'
mock.values['Group.Member[1].ID']='101';mock.values['Group.Member[1].PctHPs']='100'
mock.values['Group.Member[1].MaxMana']='0';mock.values['Group.Member[1].PctMana']='0'
mock.values['Group.Member[1].MaxEndurance']='100000';mock.values['Group.Member[1].PctEndurance']='100'
mock.values['Group.Member[2].ID']='102';mock.values['Group.Member[2].PctHPs']='100'
mock.values['Group.Member[2].MaxMana']='100000';mock.values['Group.Member[2].PctMana']='100'
mock.values['Group.Member[2].MaxEndurance']='100000';mock.values['Group.Member[2].PctEndurance']='100'
eq(Bard.scheduleCombat(rotation,true),false,'no needless recovery for zero-mana warrior')
mock.values['Group.Member[1].PctEndurance']='45'
eq(Bard.scheduleCombat(rotation,true),true,'actual endurance deficit triggers recovery song')
eq(selected,'Test Crescendo','use Crescendo for group endurance')
rotation.songAttempts={}
mock.values['Me.BuffDuration[Aria].Raw']='5000'
eq(Bard.scheduleCombat(rotation,true),true,'core deadline outranks recovery')
eq(selected,'Aria','do not let recovery song expire the core buff')
rotation.songAttempts={}
mock.values=originalRecoveryValues
rotation:set({},'regensong','NULL')
print('PASS bard actual group resource recovery with core-song priority')

-- Expensive group burst: strict endurance thresholds for ordinary fights,
-- named/three-plus override, sufficient actual endurance and core deadlines.
do
    local saved=mock.values
    mock.values={}
    for k,v in pairs(saved) do mock.values[k]=v end
    local oldSlow=rotation:get({},'UseSlow')
    local oldItem=rotation:get({},'darksword')
    rotation:set({},'UseSlow',0);rotation:set({},'darksword','NULL')
    rotation:set({},'bmsong','Dichotomic Psalm')
    rotation:set({},'bmsongtimer',0)
    rotation.songAttempts={}
    for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='15000' end
    mock.values['Me.Gem[Dichotomic Psalm]']='6'
    mock.values['Me.GemTimer[Dichotomic Psalm].Raw']='0'
    mock.values['Spell[Dichotomic Psalm].MyCastTime.Raw']='2850'
    mock.values['Spell[Dichotomic Psalm].Mana']='0'
    mock.values['Spell[Dichotomic Psalm].EnduranceCost']='4441'
    mock.values['Me.PctHPs']='100';mock.values['Me.PctEndurance']='100'
    mock.values['Me.CurrentEndurance']='50000'
    mock.values['Group.Members']='3'
    for i,class in ipairs({'WAR','MNK','CLR'}) do
        local e='Group.Member['..i..']'
        mock.values[e..'.Class.ShortName']=class
        mock.values[e..'.ID']=tostring(100+i)
        mock.values[e..'.PctHPs']='100'
        mock.values[e..'.MaxEndurance']='100000'
        mock.values[e..'.PctEndurance']='80'
        mock.values[e..'.Offline']='FALSE';mock.values[e..'.OtherZone']='FALSE'
    end
    mock.values['Me.XTarget']='1';mock.values['Me.XTargetSlots']='13'
    for _,slot in ipairs({1,5,9}) do
        local id=3000+slot;local e='Spawn[id '..id..']'
        mock.values['Me.XTarget['..slot..'].ID']=tostring(slot==1 and id or 0)
        mock.values[e..'.Type']='NPC';mock.values[e..'.Distance']='25'
        mock.values[e..'.Named']='FALSE'
    end
    local function castBurst(expected,reason)
        rotation:set({},'bmsongtimer',0);rotation.songAttempts={};selected=nil
        eq(Bard.scheduleCombat(rotation),expected,reason)
        if expected then
            eq(selected,'Dichotomic Psalm',reason)
            assert(rotation:get({},'bmsongtimer')>0,'preserve burst cooldown')
        else
            eq(rotation:get({},'bmsongtimer'),0,'do not consume timer when gated')
        end
    end
    castBurst(false,'both melee at exactly 80%')
    mock.values['Group.Member[3].PctEndurance']='30'
    castBurst(false,'cleric deficit does not trigger Psalm')
    mock.values['Group.Member[1].PctEndurance']='79'
    mock.values['Me.PctEndurance']='50'
    castBurst(false,'bard must exceed 50%')
    mock.values['Me.PctEndurance']='51'
    castBurst(true,'warrior below 80% and bard above 50%')
    eq(Bard.scheduleCombat(rotation),false,'retain one-minute burst pacing')
    mock.values['Group.Member[1].PctEndurance']='80'
    mock.values['Group.Member[2].PctEndurance']='79'
    castBurst(true,'monk alone below 80%')
    mock.values['Group.Member[2].Offline']='TRUE'
    castBurst(false,'offline monk must not trigger Psalm')
    mock.values['Group.Member[2].Offline']='FALSE'
    mock.values['Group.Member[2].MaxEndurance']='0'
    mock.values['Group.Member[2].PctEndurance']='0'
    castBurst(false,'missing endurance data is not a deficit')
    mock.values['Group.Member[2].MaxEndurance']='100000'
    mock.values['Group.Member[2].PctEndurance']='80'
    mock.values['Me.PctEndurance']='30'
    mock.values['Spawn[id 3001].Named']='TRUE'
    castBurst(true,'named overrides ordinary endurance gate')
    mock.values['Me.CurrentEndurance']='4440'
    castBurst(false,'cannot afford Psalm even on named')
    mock.values['Me.CurrentEndurance']='4441'
    mock.values['Spawn[id 3001].Named']='FALSE'
    mock.values['Me.XTarget[5].ID']='3005';mock.values['Me.XTarget']='2'
    castBurst(false,'two ordinary mobs do not override gate')
    mock.values['Me.XTarget[9].ID']='3009';mock.values['Me.XTarget']='3'
    mock.values['Spawn[id 3009].Distance']='150'
    castBurst(false,'distant third mob does not override gate')
    mock.values['Spawn[id 3009].Distance']='25'
    castBurst(true,'three nearby mobs override ordinary endurance gate')
    rotation:set({},'bmsongtimer',0);rotation.songAttempts={}
    mock.values['Me.BuffDuration[Aria].Raw']='0'
    eq(Bard.scheduleCombat(rotation),true,'core buff still takes priority on hard encounter')
    eq(selected,'Aria','preserve Aria deadline')
    rotation.songAttempts={};rotation:set({},'bmsong','NULL');rotation:set({},'bmsongtimer',0)
    rotation:set({},'UseSlow',oldSlow);rotation:set({},'darksword',oldItem)
    mock.values=saved
end
print('PASS bard Psalm melee endurance gates, hard encounter override and cooldown')

-- A bard who finished resting must stand and resume core support
-- even without a new encounter; do not stand before recovery is sufficient.
local savedStandValues=mock.values
mock.values={}
for k,v in pairs(savedStandValues) do mock.values[k]=v end
mock.values['Me.Sitting']='TRUE';mock.values['Me.Standing']='FALSE';mock.values['Me.State']='SIT'
mock.values['Me.PctHPs']='100';mock.values['Me.PctMana']='100';mock.values['Me.PctEndurance']='50'
rotation.bardStandAt=0
local standCommands=#mock.commands
rotation:call('downtimesongs')
eq(#mock.commands,standCommands,'remain seated with low endurance')
mock.values['Me.PctEndurance']='100'
rotation:set({},'enablesit',1)
rotation:call('downtimesongs')
eq(mock.commands[#mock.commands],'/stand','stand after recovering without waiting for enemy')
eq(rotation:get({},'enablesit'),0,'clear legacy sit request')
standCommands=#mock.commands
rotation:call('downtimesongs')
eq(#mock.commands,standCommands,'avoid repeated stand while awaiting confirmation')
mock.values['Me.Sitting']='FALSE';mock.values['Me.Standing']='TRUE';mock.values['Me.State']='STAND'
mock.values['Me.BuffDuration[Aria].Raw']='0'
rotation.songAttempts={}
rotation:call('downtimesongs')
eq(selected,'Aria','resume core song after standing')
mock.values=savedStandValues;rotation.songAttempts={}
print('PASS bard leaves recovered sitting state and resumes core buffs')

-- Target slow is not repeated on the same target just because cached
-- data has not populated, while a genuinely new target can be slowed.
rotation:set({},'UseSlow',1)
rotation:set({},'slowsong','Test Slow')
mock.values['Target.Type']='NPC'
mock.values['Target.ID']='999'
mock.values['Target.Distance']='20'
mock.values['Target.Buff[Test Slow].SpellID']='0'
mock.values['Me.Gem[Test Slow]']='9'
mock.values['Me.GemTimer[Test Slow].Raw']='0'
mock.values['Spell[Test Slow].MyCastTime.Raw']='1500'
mock.values['Spell[Test Slow].Mana']='0'
eq(Bard.scheduleCombat(rotation),true,'initial target slow')
eq(selected,'Test Slow','slow first on new target')
eq(Bard.scheduleCombat(rotation),false,'slow retry paced')
mock.values['Target.ID']='1001'
eq(Bard.scheduleCombat(rotation),true,'different target re-evaluated')
eq(selected,'Test Slow','new target slow')
print('PASS target-specific slow pacing')

-- Learned bard AAs are scheduled between songs, with a defensive response
-- even on ordinary fights and offensive burns only for named/3+ nearby NPCs.
rotation:set({},'UseSlow',0);rotation:set({},'darksword','NULL')
rotation.songAttempts={};rotation.bardAANext={}
for _,name in pairs(names) do mock.values['Me.BuffDuration['..name..'].Raw']='15000' end
mock.values['Me.Casting.ID']='0';mock.values['Me.PctHPs']='100'
mock.values['Me.XTargetSlots']='13';mock.values['Me.XTarget']='2'
for _,slot in ipairs({1,5,9}) do
    local id=2000+slot;local e='Spawn[id '..id..']'
    mock.values['Me.XTarget['..slot..'].ID']=tostring(id)
    mock.values[e..'.Type']='NPC';mock.values[e..'.Distance']='25';mock.values[e..'.Named']='FALSE'
end
mock.values['Me.XTarget[9].ID']='0'
mock.values['Target.ID']='2001'
mock.values['Me.AltAbilityReady[Fierce Eye]']='TRUE'
mock.values['Me.AltAbilityReady[Quick Time]']='TRUE'
mock.values['Me.AltAbilityReady[Shield of Notes]']='TRUE'
local bardAA
rotation.funcs.aanow=function(_,id,target) bardAA={id,target} end
eq(Bard.scheduleCombat(rotation),false,'do not burn on two ordinary NPCs')
mock.values['Me.XTarget[9].ID']='2009';mock.values['Me.XTarget']='3'
mock.values['Spawn[id 2009].Distance']='150'
eq(Bard.scheduleCombat(rotation),false,'a distant third NPC does not trigger burn')
mock.values['Spawn[id 2009].Distance']='25'
mock.values['Me.BuffDuration[Aria].Raw']='1000'
eq(Bard.scheduleCombat(rotation),true,'urgent core buff before offensive burns')
eq(selected,'Aria','core protected before burn')
mock.values['Me.BuffDuration[Aria].Raw']='15000'
eq(Bard.scheduleCombat(rotation),true,'exactly three nearby NPCs trigger burn')
eq(bardAA[1],'3506','Fierce Eye group support first')
eq(Bard.scheduleCombat(rotation),true,'one AA per safe song slot')
eq(bardAA[1],'3702','Quick Time after Fierce Eye')
rotation.bardAANext={}
for _,id in ipairs({2001,2005,2009}) do mock.values['Spawn[id '..id..'].Distance']='150' end
eq(Bard.urgent(rotation),true,'support AA before incoming pack reaches melee')
eq(bardAA[1],'3506','early Fierce Eye')
for _,id in ipairs({2001,2005,2009}) do mock.values['Spawn[id '..id..'].Distance']='25' end
-- A close kill target can be meleeable even when spell LOS reports false.
do
    local saved=mock.values
    mock.values={['Target.ID']='2001',['Me.Combat']='FALSE',['Stick.Status']='OFF',
        ['Target.MaxRangeTo']='20'}
    local melee={get=function(_,_,key)
        return ({UseMelee=1,AutoCampRadius=60,AutoAssistAt=98})[key]
    end,command=function(_,_,line) mock.commands[#mock.commands+1]=line end}
    local close={id=2001,hp=98,dist=20,los=false}
    eq(Bard.engageFocus(melee,close),true,'nearby attack starts without spell LOS')
    eq(mock.commands[#mock.commands],'/squelch /attack on','attack enabled through false LOS')
    mock.values['Me.Combat']='TRUE'
    Bard.engageFocus(melee,close)
    eq(mock.commands[#mock.commands],'/stick 16 moveback loose uw','close to melee range through false LOS')
    mock.values['Me.Combat']='FALSE'
    local before=#mock.commands
    close.dist=81;Bard.engageFocus(melee,close)
    close.dist=20;close.hp=99;Bard.engageFocus(melee,close)
    eq(#mock.commands,before,'distance and assist threshold still prevent engagement')
    mock.values=saved
end
print('PASS bard nearby melee without spell LOS retains distance and assist limits')

-- Single-target mez on adds, no indiscriminate area mez on the kill target.
rotation:set({},'UseMez',1);rotation:set({},'mezsong','Test Mez');rotation:set({},'UseSlow',1)
rotation:set({},'slowsong','Test Slow')
mock.values['Me.Gem[Test Mez]']='7';mock.values['Me.GemTimer[Test Mez].Raw']='0';mock.values['Spell[Test Mez].Mana']='0'
mock.values['Spell[Test Mez].Range']='200';mock.values['Spell[Test Slow].Range']='150'
mock.values['Me.Standing']='TRUE';mock.values['Me.Combat']='TRUE';mock.values['Stick.Status']='ON'
rotation.bardControl={};rotation.bardCC=nil;rotation.bardFocus=2001
local focus={id=2001,hp=30,dist=20,los=true,level=105}
local add={id=2005,hp=100,dist=25,los=true,level=105}
local list={focus,add}
mock.values['Target.ID']='2001';local count=#mock.commands
eq(Bard.control(rotation,focus,list),true,'select the add for crowd control')
eq(mock.commands[count+1],'/squelch /attack off','attack off before selecting an add')
eq(mock.commands[#mock.commands],'/squelch /target id 2005','only target add for control')
mock.values['Target.ID']='2005';mock.values['Me.Combat']='FALSE';mock.values['Stick.Status']='OFF'
eq(Bard.control(rotation,focus,list),true,'cast a targeted mez')
eq(selected,'Test Mez','single-target mez on add')
mock.values['Target.ID']='2001';Bard.mezFailure(rotation) -- immune event arrives after target changes
mock.values['Target.ID']='2005';mock.time=mock.time+6000
eq(Bard.control(rotation,focus,list),true,'complete failed mez attempt')
assert(rotation.bardControl[2005].immune,'record immunity for this encounter target')
eq(Bard.control(rotation,focus,list),true,'fallback to slow on immune add')
eq(selected,'Test Slow','slow immune add')
mock.values['Target.Slowed.SpellID']='1234';mock.values['Target.Slowed.Duration.Raw']='30000';mock.time=mock.time+3000
Bard.control(rotation,focus,list)
assert(rotation.bardControl[2005].slowUntil>mock.time,'record confirmed slow')
mock.values['Target.Slowed.SpellID']='0';mock.values['Target.Slowed.Duration.Raw']='0'
Bard.control(rotation,focus,list);eq(mock.commands[#mock.commands],'/squelch /target id 2001','return to kill target to slow it')
mock.values['Target.ID']='2001';Bard.control(rotation,focus,list);eq(selected,'Test Slow','kill target is slowed, never mezzed')
rotation.bardCC=nil;rotation.bardControl={}
mock.values['Target.ID']='2005';mock.values['Target.Mezzed.SpellID']='0'
Bard.control(rotation,focus,list);eq(selected,'Test Mez','try mez on a new add')
mock.values['Target.Mezzed.SpellID']='456';mock.values['Target.Mezzed.Duration.Raw']='30000'
mock.time=mock.time+5000;Bard.control(rotation,focus,list)
assert(rotation.bardControl[2005].mezUntil>mock.time,'confirmed mez prevents repeated casting')
-- A learned AA may have a higher level cap than the available lullaby.
-- An off-screen shared focus also leaves all locally visible NPCs as adds.
rotation.bardControl={};rotation.bardCC=nil;rotation.mezCapSpell=nil
mock.values['Spell[Test Mez].Attrib[1]']='31';mock.values['Spell[Test Mez].Max[1]']='100'
mock.values['Me.AltAbility[Dirge of the Sleepwalker].ID']='123456'
mock.values['Me.AltAbility[Dirge of the Sleepwalker].Spell.Name']='Test AA Mez'
mock.values['Me.AltAbility[Dirge of the Sleepwalker].Spell.MyRange']='200'
mock.values['Spell[Test AA Mez].Attrib[1]']='31';mock.values['Spell[Test AA Mez].Max[1]']='110'
mock.values['Me.AltAbilityReady[Dirge of the Sleepwalker]']='TRUE'
mock.values['Target.Mezzed.SpellID']='0';mock.values['Target.ID']='2005'
rotation.bardAANext={}
Bard.control(rotation,nil,{add});eq(bardAA[1],'123456','AA mez despite lower song cap and offscreen focus')
eq(bardAA[2],2005,'AA aimed at add only')
mock.values['Me.AltAbilityReady[Dirge of the Sleepwalker]']='FALSE'
mock.values['Me.AltAbility[Dirge of the Sleepwalker].ID']='0'
rotation.bardCC=nil;rotation.bardControl={[2005]={immune=true}};rotation.mezCapSpell=nil
mock.values['Spell[Test Mez].Max[1]']='110';rotation:set({},'castready',30)
mock.values['Target.ID']='2009';mock.values['Me.Casting.ID']='0'
local third={id=2009,hp=100,dist=25,los=true,level=105}
eq(Bard.control(rotation,focus,{focus,add,third}),true,'preempt an ordinary song for eligible mez in dangerous pack')
eq(selected,'Test Mez','mez the eligible third mob before slowing immune add')
eq(rotation.bardCC.id,2009,'urgent mez selects eligible add')
rotation:set({},'castready',0)
rotation.bardCC=nil;rotation.bardFocus=nil;rotation.bardControl={};rotation:set({},'UseSlow',0)
mock.values['Target.Mezzed.SpellID']='0'
rotation:set({},'UseMez',0)
print('PASS targeted bard add mez, immunity fallback, main target slow and attack safety')
do
    local saved=mock.values
    mock.values={['Me.Book[Lullaby of Silisia Rk. II]']='1',
        ['Me.Book[Lullaby of Silisia]']='2',['Me.Gem[7].Name']='NULL'}
    rotation:set({},'BringYourOwnSpells',0);rotation:set({},'spellgem',7)
    local oldMem=rotation.funcs.memspells
    rotation.funcs.memspells=function(_,spell,gem)
        -- Simulate failed higher-rank memorization and confirmed base fallback.
        if spell=='Lullaby of Silisia' then
            mock.values['Me.Gem['..spell..']']=tostring(gem)
            mock.values['Me.Gem['..gem..'].Name']=spell
        end
    end
    Bard.configureMez(rotation)
    eq(rotation:get({},'mezsong'),'Lullaby of Silisia','choose actually memorized mez after unconfirmed higher rank')
    eq(rotation:get({},'spellgem'),8,'reserve verified mez gem')
    rotation.funcs.memspells=oldMem;mock.values=saved
end
print('PASS verified memorized mez rank and independent AA level cap')
-- The actual client spell data shows Lullaby of Silisia caps at 105,
-- Slumber at 108, and Slumber of Jembel at 113. Query the learned book
-- and upgrade the same gem, including a rank learned at the same level.
do
    local saved=mock.values
    mock.values={['Me.Level']='108',['Me.XTarget']='0',['Me.CombatState']='ACTIVE',
        ['Me.Book[Lullaby of Silisia]']='10',['Spell[Lullaby of Silisia].NumEffects']='1',
        ['Spell[Lullaby of Silisia].Attrib[1]']='31',['Spell[Lullaby of Silisia].Max[1]']='105',
        ['Me.Book[Slumber of Silisia Rk. II]']='11',['Spell[Slumber of Silisia Rk. II].NumEffects']='2',
        ['Spell[Slumber of Silisia Rk. II].Attrib[2]']='31',['Spell[Slumber of Silisia Rk. II].Max[2]']='108',
        ['Me.Book[Requiem of Time]']='12',['Spell[Requiem of Time].SlowPct']='45',
        ['Me.Book[Wave of Torpor]']='13',['Spell[Wave of Torpor].Attrib[1]']='31',
        ["Me.Book[Protan's Melodic Binding]"]='20',["Spell[Protan's Melodic Binding].SlowPct"]='35',
        ["Me.Book[Zuriki's Song of Shenanigans]"]='21',["Spell[Zuriki's Song of Shenanigans].SlowPct"]='45',
        ['Spell[Wave of Torpor].Max[1]']='108',['Me.Gem[7].Name']='NULL',['Me.Gem[8].Name']='NULL'}
    rotation:set({},'BringYourOwnSpells',0);rotation:set({},'spellgem',7)
    local oldMem=rotation.funcs.memspells;local mem={}
    rotation.funcs.memspells=function(_,spell,gem)
        local previous=mock.values['Me.Gem['..gem..'].Name']
        if previous and previous~='NULL' then mock.values['Me.Gem['..previous..']']='0' end
        mock.values['Me.Gem['..spell..']']=tostring(gem)
        mock.values['Me.Gem['..gem..'].Name']=spell
        mem[#mem+1]={spell,gem}
    end
    Bard.configureMez(rotation);Bard.configureControl(rotation,'slow',false);Bard.configureControl(rotation,'areaSlow',false);Bard.controlSetupComplete(rotation)
    eq(rotation:get({},'mezsong'),'Slumber of Silisia Rk. II','choose higher level cap not earlier lullaby')
    eq(rotation:get({},'slowsong'),'Requiem of Time','only learned slow is selected')
    eq(rotation:get({},'aeslowsong'), "Protan's Melodic Binding", 'follow newest learned AE slow line')
    eq(rotation.bardSpellCatalog.areaMez[1].name,'Wave of Torpor','catalog area mez without blanket cast')
    eq(rotation.bardSpellCatalog.mez[1].score,108,'catalog actual mez effect slot and level cap')
    mock.values['Me.Level']='109';mock.values['Me.Book[Slumber of Jembel Rk. II]']='14'
    mock.values["Me.Book[Dekloaz's Melodic Binding]"]='22'
    mock.values["Spell[Dekloaz's Melodic Binding].SlowPct"]='35'
    mock.values['Spell[Slumber of Jembel Rk. II].Attrib[1]']='31';mock.values['Spell[Slumber of Jembel Rk. II].Max[1]']='113'
    mock.values['Me.CombatState']='COMBAT'
    eq(Bard.refreshControl(rotation),false,'do not memorize while fighting')
    eq(#mem,3,'no spellbook changes during combat')
    mock.values['Me.CombatState']='ACTIVE'
    eq(Bard.refreshControl(rotation),true,'upgrade on level change')
    eq(rotation:get({},'mezsong'),'Slumber of Jembel Rk. II','new higher cap selected when learned')
    eq(mem[#mem-1][2],7,'reuse original mez gem')
    eq(rotation:get({},'aeslowsong'),"Dekloaz's Melodic Binding",'area slow upgrades to newly learned newer line')
    eq(mem[#mem][2],9,'reuse original area slow gem')
    mock.values['Me.Book[Slumber of Jembel Rk. III]']='15'
    mock.values['Spell[Slumber of Jembel Rk. III].Attrib[1]']='31';mock.values['Spell[Slumber of Jembel Rk. III].Max[1]']='113'
    mock.time=mock.time+60001
    eq(Bard.refreshControl(rotation),true,'same-level newly learned rank discovered periodically')
    eq(rotation:get({},'mezsong'),'Slumber of Jembel Rk. III','upgrade rank at same level')
    eq(mem[#mem][2],7,'new rank does not overwrite unrelated gems')
    rotation.funcs.memspells=oldMem;mock.values=saved
end
print('PASS bard spellbook-backed mez and slow catalog, level and learned-rank upgrades')

-- Cover group hostiles not yet on the bard's own XTarget and avoid
-- bystanders or player-owned pets.
do
    local saved=mock.values;local Coord=require('automacros.coordination');local oldRemote=Coord.remote
    Coord.remote=function() return 2001 end
    local search='npc targetable playerstate 4 radius 150 zradius 50'
    mock.values={['Me.XTarget']='0',['Group.Members']='2',['Group.Member[1].ID']='10',
        ['Group.Member[2].ID']='11',['Group.Member[1].Aggressive']='TRUE',
        ['SpawnCount['..search..']']='4'}
    for i,id in ipairs({2001,2005,2009,2011}) do
        local e='Spawn[id '..id..']'
        mock.values['NearestSpawn['..i..','..search..'].ID']=tostring(id)
        mock.values[e..'.Type']='NPC';mock.values[e..'.PctHPs']='100';mock.values[e..'.Distance3D']='20'
        mock.values[e..'.LineOfSight']='TRUE';mock.values[e..'.TargetOfTarget.ID']=i<3 and '10' or (i==3 and '42' or '11')
    end
    mock.values['Spawn[id 2011].Master.Type']='PC'
    rotation.bardNextGroupScan=nil;rotation.bardControl={}
    local chosen,groupList=Bard.updateFocus(rotation)
    eq(chosen.id,2001,'shared tank focus despite empty local XTarget')
    eq(#groupList,2,'track group lost adds but not neutral or player pet')
    eq(groupList[2].id,2005,'party victim confirms engaged add')
    Coord.remote=oldRemote;mock.values=saved
end
print('PASS bard group-victim control scan beyond local extended targets')

-- One PBAE slow for three awake, engaged mobs, then verify each
-- received the debuff rather than assuming all were affected.
do
    local saved=mock.values
    local search='npc targetable radius 32'
    mock.values={['Me.XTarget']='3',['Me.Casting.ID']='0',['Me.Standing']='TRUE',
        ['Target.ID']='2001',['Me.Gem[Test Area Slow]']='10',['Me.GemTimer[Test Area Slow].Raw']='0',
        ['Spell[Test Area Slow].TargetType']='PB AE',['Spell[Test Area Slow].AERange']='30',
        ['Spell[Test Area Slow].SlowPct']='35',['Spell[Test Area Slow].MyCastTime.Raw']='3000',
        ['SpawnCount['..search..']']='3',['Me.Gem[Test Slow]']='9',
        ['Me.GemTimer[Test Slow].Raw']='12000'}
    local pack={}
    for i,id in ipairs({2001,2005,2009}) do
        mock.values['NearestSpawn['..i..','..search..'].ID']=tostring(id)
        pack[#pack+1]={id=id,dist=20,los=true,level=109,hp=100,animation=5,name='a test mob '..id}
    end
    rotation:set({},'UseMez',1);rotation:set({},'UseSlow',1);rotation:set({},'aeslowsong','Test Area Slow')
    rotation:set({},'slowsong','Test Slow');rotation:set({},'castready',0)
    rotation.bardArea=nil;rotation.bardAreaNext=nil;rotation.bardCC=nil
    rotation.bardControl={[2005]={immune=true},[2009]={immune=true}}
    assert(Bard.areaSlowChoice(rotation,pack[1],pack),'eligible non-mezzable pack can be slowed')
    rotation.bardControl[2005].immune=nil;rotation.bardControl[2005].mezPossible=true
    eq(Bard.areaSlowChoice(rotation,pack[1],pack),nil,'prioritize a mezzable add over area slow')
    rotation.bardControl[2005].immune=true;rotation.bardControl[2005].mezPossible=nil
    mock.values['NearestSpawn[3,'..search..'].ID']='9999'
    eq(Bard.areaSlowChoice(rotation,pack[1],pack),nil,'block PBAE if a bystander is in radius')
    mock.values['NearestSpawn[3,'..search..'].ID']='2009'
    rotation.bardControl[2009].mezExpires=mock.time+10000
    eq(Bard.areaSlowChoice(rotation,pack[1],pack),nil,'never area slow over a sleeping add')
    rotation.bardControl[2009].mezExpires=nil;pack[3].animation=0
    eq(Bard.areaSlowChoice(rotation,pack[1],pack),nil,'unknown/sleeping animation blocks area slow')
    pack[3].animation=5
    eq(Bard.control(rotation,pack[1],pack),true,'safe area slow while Requiem is recovering')
    eq(selected,'Test Area Slow','queue one area slow')
    mock.time=mock.time+4500
    for i,m in ipairs(pack) do
        Bard.control(rotation,pack[1],pack)
        mock.values['Target.ID']=tostring(m.id)
        mock.values['Target.Slowed.SpellID']=i==2 and '0' or '1234'
        mock.values['Target.Slowed.Duration.Raw']='30000'
        mock.time=mock.time+1600
        Bard.control(rotation,pack[1],pack)
    end
    assert(rotation.bardControl[2001].slowUntil>mock.time,'area slow confirms focus buff')
    eq(rotation.bardControl[2005].slowUntil,nil,'failed area slow not falsely cached')
    assert(rotation.bardControl[2009].slowUntil>mock.time,'area slow confirms third mob')
    rotation.bardArea=nil;rotation.bardAreaNext=nil;rotation.bardControl={};rotation:set({},'UseSlow',0);rotation:set({},'UseMez',0)
    mock.values=saved
end
print('PASS safe multi-target area slow and individual buff verification')

-- Break notification is name-only: all same-named mobs must be rechecked.
do
    rotation.bardControl={[2005]={name='a goblin',mezUntil=mock.time+20000,mezExpires=mock.time+26000},
        [2009]={name='a goblin',mezUntil=mock.time+20000},[2010]={name='a rat',mezUntil=mock.time+20000}}
    Bard.mezBroken(rotation,'A goblin','Zeakus')
    eq(rotation.bardControl[2005].mezUntil,nil,'broken mez immediately becomes due')
    eq(rotation.bardControl[2009].mezUntil,nil,'name-only event rechecks all matching mobs')
    assert(rotation.bardControl[2010].mezUntil>mock.time,'unrelated mez remains cached')
    rotation.bardLastCC={slow={id=2005,expires=mock.time+1000}}
    Bard.slowFailure(rotation)
    assert(rotation.bardControl[2005].slowImmune,'explicit slow immune recorded against last cast target')
    rotation.bardControl={};rotation.bardLastCC=nil
end
print('PASS mez break recheck and explicit slow immunity tracking')


rotation.bardAANext={}
mock.values['Me.XTarget']='1';mock.values['Me.XTarget[5].ID']='0';mock.values['Me.XTarget[9].ID']='0'
mock.values['Spawn[id 2001].Named']='TRUE'
eq(Bard.scheduleCombat(rotation),true,'single named NPC triggers burn')
eq(bardAA[1],'3506','named Fierce Eye')
mock.values['Spawn[id 2001].Named']='FALSE';mock.values['Me.PctHPs']='65'
eq(Bard.scheduleCombat(rotation),true,'defensive AA on low health ordinary encounter')
eq(bardAA[1],'361','Shield of Notes')
print('PASS bard AA named/three-plus gates, core deadlines and low-health defense')

-- Exact group camp anchors use the same command on every class, survive
-- normal combat stick movement, and return with Z-aware navigation.
local savedCampValues=mock.values
mock.values={['Zone.ID']='101',['Me.X']='-1764.875',['Me.Y']='-1734.125',['Me.Z']='5.25',
    ['Me.XTarget[1].ID']='0',['Me.XTarget']='0',['Me.Combat']='FALSE',
    ['Me.Casting.ID']='0',['Stick.Status']='OFF',['Navigation.MeshLoaded']='TRUE'}
local Camp=require('automacros.camp')
local campWar
for _,class in ipairs({'clr','brd','war','mnk'}) do
    local r=setup(class)
    r:dispatch('campcoords','-1734.125','-1764.875','5.25','101')
    eq(r:get({},'AutoCampY'),-1734.125,class..' exact Y')
    eq(r:get({},'AutoCampX'),-1764.875,class..' exact X')
    eq(r:get({},'AutoCampZ'),5.25,class..' exact Z')
    eq(r:get({},'ReturnToCamp'),1,class..' group camp enabled')
    if class=='mnk' then
        eq(r.monk.camp.x,-1764.875,'monk pull anchor matches common X')
        eq(r.monk.camp.y,-1734.125,'monk pull anchor matches common Y')
        eq(r.monk.camp.z,5.25,'monk pull anchor matches common Z')
    elseif class=='war' then campWar=r end
end
mock.values['Group.Members']='1';mock.values['Group.Member[1].Name']='Zeakus'
campWar:dispatch('groupcamphere')
local campMessage=mock.actorSends[#mock.actorSends].payload
eq(campMessage.op,'campcoords','group broadcast typed coordinates')
eq(campMessage.args[1],-1734.125,'group broadcast exact Y');eq(campMessage.args[2],-1764.875,'group broadcast exact X');eq(campMessage.args[3],5.25,'group broadcast exact Z');eq(campMessage.args[4],101,'group broadcast exact zone')
eq(Camp.request(campWar,0,0,0,102),false,'do not apply coordinates from another zone')
mock.values['Me.XTarget[1].ID']='99'
Camp.request(campWar,-1735,-1765,6,101)
eq(campWar:get({},'AutoCampY'),-1735,'publish new camp coordinates while fighting')
assert(campWar.pendingCamp,'defer camp movement until combat clears')
mock.values['Me.XTarget[1].ID']='0'
Camp.beforePulse(campWar)
eq(campWar:get({},'AutoCampY'),-1735,'apply queued anchor after combat')
mock.values['Me.Y']='-1635'
mock.values['Stick.Status']='ON';campWar.campStickOwned=true
campWar:call('autocampcheck')
eq(mock.commands[#mock.commands],'/stick off','release old combat stick without disabling camp')
eq(campWar:get({},'ReturnToCamp'),1,'camp remains enabled after combat')
mock.values['Stick.Status']='OFF';mock.values['Stick.Active']='FALSE'
campWar:call('autocampcheck')
eq(mock.commands[#mock.commands],'/nav loc -1735.000 -1765.000 6.000 distance=5','return to shared XYZ anchor')
mock.values['Me.XTarget[1].ID']='99'
Camp.beforePulse(campWar)
eq(mock.commands[#mock.commands],'/nav stop','combat interrupts owned camp return')

for _,class in ipairs({'clr','war','brd'}) do
    local r=setup(class)
    r:dispatch('campcoords','100','200','5','101')
    mock.values['Me.XTarget[1].ID']='0';mock.values['Me.XTarget']='0'
    mock.values['Me.X']='200';mock.values['Me.Y']='120';mock.values['Me.Z']='5'
    local before=#mock.commands
    Camp.returnTick(r)
    eq(#mock.commands,before,class..' stays within 20 units')
    mock.values['Me.Y']='121'
    if class=='brd' then
        mock.values['Me.Class.ShortName']='BRD';mock.values['Me.Casting.ID']='123'
        r:set({},'castready',0)
    end
    Camp.returnTick(r)
    if class=='brd' then
        eq(mock.commands[#mock.commands-1],'/stopcast','interrupt ordinary song and navigate in same pulse')
        mock.values['Me.Casting.ID']='0';mock.values['Me.Class.ShortName']='NULL'
    end
    eq(mock.commands[#mock.commands],'/nav loc 100.000 200.000 5.000 distance=5',class..' returns beyond 20 units')
    Camp.stop(r)
end

-- Reload arguments carry the old anchor, not the character's new startup
-- position. The same path restores both the shared and monk camp state.
mock.values['Me.XTarget[1].ID']='0';mock.values['Me.XTarget']='0'
mock.values['Me.Combat']='FALSE';mock.values['Me.Zoning']='FALSE'
local restart='/timed 10 /lua run automacros reload camp=-1734.125000,-1764.875000,5.250000,101'
for _,class in ipairs({'clr','brd','war','mnk'}) do
    local old=setup(class)
    old:dispatch('campcoords','-1734.125','-1764.875','5.25','101')
    mock.values['Me.X']='-1750';mock.values['Me.Y']='-1730';mock.values['Me.Z']='7'
    local ok,err=pcall(function() old:stop(true) end)
    assert(not ok and tostring(err):find('Mock exit',1,true),'reload gracefully stops '..class)
    eq(mock.commands[#mock.commands],restart,class..' restart preserves exact camp')
    local fresh=setup(class)
    fresh.reloadCamp=assert(Camp.decodeReload(restart:match(' reload (%S+)$')))
    fresh:pump()
    eq(fresh:get({},'ReturnToCamp'),1,class..' reload enables camp')
    eq(fresh:get({},'AutoCampY'),-1734.125,class..' reload Y')
    eq(fresh:get({},'AutoCampX'),-1764.875,class..' reload X')
    eq(fresh:get({},'AutoCampZ'),5.25,class..' reload Z')
    eq(fresh.reloadCamp,nil,'reload anchor consumed once')
    if class=='mnk' then eq(fresh.monk.camp.x,-1764.875,'monk pull anchor restored') end
end
-- A paused checkbox survives reload without re-enabling return movement.
for _,class in ipairs({'clr','brd','war','mnk'}) do
    local paused=setup(class)
    paused.gui=require('automacros.gui').new(paused,class);paused.gui.ready=true
    paused:dispatch('campcoords','-1734.125','-1764.875','5.25','101')
    paused.gui:queue('ReturnToCamp',false);paused:pump()
    mock.values['Me.X']='-1600';mock.values['Me.Y']='-1600'
    local anchor=assert(Camp.reloadAnchor(paused))
    eq(anchor.enabled,0,'paused return state carried for '..class)
    local ok,err=pcall(function() paused:stop(true) end)
    assert(not ok and tostring(err):find('Mock exit',1,true))
    eq(mock.commands[#mock.commands],restart..',0',class..' reload keeps paused camp argument')
    local encoded=mock.commands[#mock.commands]:match(' reload (%S+)$')
    local fresh=setup(class)
    fresh.gui=require('automacros.gui').new(fresh,class);fresh.gui.ready=true
    fresh.reloadCamp=assert(Camp.decodeReload(encoded))
    fresh:pump()
    eq(fresh:get({},'ReturnToCamp'),0,class..' reload stays unchecked')
    eq(fresh:get({},'AutoCampX'),-1764.875,class..' reload retains saved X')
    fresh.gui:queue('ReturnToCamp',true);fresh:pump()
    eq(fresh:get({},'AutoCampX'),-1764.875,class..' recheck does not capture current position')
    if class=='mnk' then eq(fresh.monk.camp.x,-1764.875,'paused monk camp restored') end
end
local stale=setup('mnk')
mock.values['Zone.ID']='102'
stale.reloadCamp={y=-1734.125,x=-1764.875,z=5.25,zone=101}
stale:pump()
eq(stale:get({},'ReturnToCamp'),0,'do not restore camp after zone change')
eq(stale.monk.camp,nil,'wrong-zone reload has no monk camp')
eq(stale.reloadCamp,nil,'wrong-zone anchor cannot be reapplied later')
local staleWar=setup('war')
staleWar:set({},'ReturnToCamp',1) -- persisted old setting
staleWar.reloadCamp={y=-1734.125,x=-1764.875,z=5.25,zone=101}
staleWar:pump()
eq(staleWar:get({},'ReturnToCamp'),0,'wrong-zone reload disables persisted camp setting')
local off=setup('mnk')
off:dispatch('campcoords','-1734.125','-1764.875','5.25','102')
off:dispatch('campoff')
local ok,err=pcall(function() off:stop(true) end)
assert(not ok and tostring(err):find('Mock exit',1,true),'camp-off reload stops normally')
eq(mock.commands[#mock.commands],'/timed 10 /lua run automacros','disabled camp does not carry an anchor')
print('PASS four-class reload preserves camp coordinates and rejects stale-zone anchors')

-- Model the Actors peer-only broadcast from every supported GUI. Start
-- with ReturnToCamp off on every client and distinct receiver positions.
mock.values['Zone.ID']='101';mock.values['Me.XTarget']='0';mock.values['Me.XTarget[1].ID']='0'
local G=require('automacros.gui')
local group={}
for _,class in ipairs({'mnk','war','clr','brd'}) do group[#group+1]=setup(class) end
for i,origin in ipairs(group) do
    for _,client in ipairs(group) do client:dispatch('campoff') end
    local y,x,z=-1700-i,-1750-i,5+i/8
    mock.values['Me.Y']=tostring(y);mock.values['Me.X']=tostring(x);mock.values['Me.Z']=tostring(z)
    origin.gui=G.new(origin,({'mnk','war','clr','brd'})[i]);origin.gui.ready=true
    local before=#mock.actorSends
    origin.gui:queue('groupCampHere');origin:pump()
    local broadcast
    for j=before+1,#mock.actorSends do
        if mock.actorSends[j].payload.op=='campcoords' then broadcast=mock.actorSends[j].payload end
    end
    assert(broadcast,'each class GUI broadcasts group camp')
    local by,bx,bz,bzone=unpack(broadcast.args)
    mock.values['Me.Y']='-1600';mock.values['Me.X']='-1650';mock.values['Me.Z']='20'
    for _,client in ipairs(group) do
        if client~=origin then client:dispatch('campcoords',tostring(by),tostring(bx),tostring(bz),tostring(bzone)) end
        eq(client:get({},'ReturnToCamp'),1,'group camphere enables camp on every client')
        eq(client:get({},'AutoCampY'),y,'group camphere uses sender Y')
        eq(client:get({},'AutoCampX'),x,'group camphere uses sender X')
        eq(client:get({},'AutoCampZ'),z,'group camphere uses sender Z')
        if client.monk then eq(client.monk.camp.x,x,'monk actual pull anchor synchronized') end
        client:call('inichanges')
        eq(mock.ini['General/ReturnToCamp'],'1','group camphere persists camp on')
    end
end
local puller=group[1]
puller:dispatch('campoff')
mock.values['Me.XTarget']='1' -- sparse XTarget slots, not slot 1
Camp.request(puller,-1739,-1731,19,101)
eq(puller:get({},'ReturnToCamp'),1,'fighting receiver immediately enables camp')
eq(puller:get({},'AutoCampY'),-1739,'GUI immediately reflects queued group camp')
Camp.beforePulse(puller)
eq(puller.monk.camp.y,-1739,'first group camp supplies monk combat anchor immediately')
eq(puller.pendingCamp.y,-1739,'first anchor still queues safe movement reset')
Camp.request(puller,-1740,-1732,20,101)
eq(puller.monk.camp.y,-1739,'existing combat anchor preserved until safe')
mock.values['Me.XTarget']='0';Camp.beforePulse(puller)
eq(puller.monk.camp.y,-1740,'latest group anchor applies when combat clears')
eq(puller.pendingCamp,nil,'queued group anchor consumed')
print('PASS all four group-camp GUI senders synchronize and enable every receiver, including combat deferral')
mock.values=savedCampValues
print('PASS four-class group XYZ camp, broadcast, safe deferred changes and owned movement')

require('automacros.tests.test_campfire')(setup,mock,eq)

require('automacros.tests.test_gui')(setup,mock,eq)
require('automacros.tests.test_travel')(setup,mock,eq)
require('automacros.tests.test_quests')(setup,mock,eq)
require('automacros.tests.test_transport')(setup,mock,eq)
require('automacros.tests.test_kill_last')(setup,mock,eq)
require('automacros.tests.test_named')(setup,mock,eq)
require('automacros.tests.test_cleric_melee')(setup,mock,eq)
require('automacros.tests.test_activation_failures')(setup,mock,eq)
require('automacros.tests.test_healing_lock')(setup,mock,eq)
require('automacros.tests.test_buffs')(setup,mock,eq)
require('automacros.tests.test_divine')(setup,mock,eq)
require('automacros.tests.test_cleric_recovery')(setup,mock,eq)
require('automacros.tests.test_cleric_survival')(setup,mock,eq)

require('automacros.tests.test_monk')(setup,mock,eq)

require('automacros.tests.test_catalog')(setup,mock,eq)

require('automacros.tests.test_bard_safety')(setup,mock,eq)
require('automacros.tests.test_bard_deadlines')(setup,mock,eq)

require('automacros.tests.test_bard_camp_modes')(setup,mock,eq)
