-- AutoLua monk: one pull at a time, navigate back to an explicitly set camp.
local mq = require('mq')
local tlo=require('automacros.tlo')
local Named=require('automacros.named')
local TLO=tlo.TLO
local read,num,yes=tlo.str,tlo.number,tlo.yes
local Health = require('automacros.health')
local Buffs = require('automacros.buffs')
local shared = require('automacros.shared')
local Obs = require('automacros.observer')
local Coord = require('automacros.coordination')
local Catalog = require('automacros.ability_catalog')
local M = {events={{'pullfadecast','#1# begins casting Chokidai Fade.'},
    {'pullfadeescape','You escape from combat and evade your opponents.'},
    {'pullfadeend','The mystical power fades.'}}, binds={pullon='bind_pullon', pulloff='bind_pulloff',
    pullstatus='bind_pullstatus', pullradius='bind_pullradius',namedstatus='bind_namedstatus'}, chat={}}

for _,pattern in ipairs({'You cannot #*#','You can not #*#','You do not seem to have ability #*#',
    'You have not recovered #*#','Your discipline #*#','You must #*#','You are too #*#'}) do
    M.events[#M.events+1]={'abilityreject',pattern}
end
function M.event_abilityreject(r,line)
    local p=r.monk and r.monk.abilityPending
    if p and p.ability.kind=='disc' then
        p.rejection=tostring(line)
        r:log('Monk discipline client message pending='..p.ability.name..' line='..p.rejection)
    end
end

M.events[#M.events+1]={'abilityactivated','You activate #1#.'}
M.events[#M.events+1]={'discended','Your discipline ends.'}
function M.event_abilityactivated(r,line,name)
    name=tostring(line):match('^You activate (.+)%.$') or name
    local p=r.monk and r.monk.abilityPending
    if p and p.ability.kind=='disc' and p.ability.name==name then
        p.activationObserved=true
    end
end
function M.event_discended(r)
    if r.monk then r.monk.observedDisc=nil end
end

local maxPullPath=1000 -- Recommended maximum MQ2Nav path length, in units.
local settings = {
    {'acverbose','int',0}, {'UseMelee','int',1}, {'ReturnToCamp','int',0},
    {'AutoCampRadius','int',30}, {'AutoAssistAt','int',100},
    {'FollowToonName','string','NULL'}, {'UseFellowship','int',0},
    {'InstantRelease','int',0}, {'AutoPull','int',0},
    {'PullRadius','int',350}, {'PullZRadius','int',90},
    {'PullMinHP','int',80}, {'PullMinEndurance','int',50},
    {'PullMinHealerMana','int',50}, {'PullMinTankEndurance','int',30},
    {'PullExcludeNames','string','__MIGRATE__'},
    {'PullRequireNamedDefense','int',1},
    {'PullBlockedStandoff','int',100},
    {'MonkUseAbilities','int',1}, {'MonkAutoFD','int',1}, {'MonkEmergencyFDHP','int',50},
}
local function sitting() return yes(TLO.Me.Sitting()) or read(TLO.Me.State())=='SIT' end
local function cfg(r,key) return r:get({},key) end
local function clamp(v,low,high) return math.max(low,math.min(high,v)) end
local function command(r,line) r:command({},line) end
local function now() return mq.gettime() end
local function state(r)
    if not r.monk then
        local s={phase='idle',status='Set Group Camp Here first',rejected={},nextPull=0,pullImmune={},stickByName={}}
        r.monk=s
        -- Client rejections the TLOs cannot predict.
        mq.event('autolua_mnk_toofar','Your target is too far away, get closer!',function()
            -- Only a sustained run counts; stray rejections happen while a mob repositions.
            local t=mq.gettime()
            if t-(s.tooFarStart or 0)>3000 then s.tooFarStart=t;s.tooFar=0 end
            s.tooFar=(s.tooFar or 0)+1
        end)
        mq.event('autolua_mnk_pullimmune','#1# is immune to pull spells.',function(_,name)
            name=tostring(name or ''):lower()
            if name~='' and not s.pullImmune[name] then
                s.pullImmune[name]=true
                r:log('Monk camp pickup: '..name..' is immune to Moving Mountains; skipping it this session')
            end
        end)
    end
    return r.monk
end
-- Keep one character INI entry. Percent-encode punctuation that could
-- interfere with the list separator or MQ's command / TLO parser.
local function encodeExclusions(names)
    local parts={'v1'}
    for _,name in ipairs(names) do
        parts[#parts+1]=name:gsub("[^%w _%.%-%']",function(c) return string.format('%%%02X',c:byte()) end)
    end
    return table.concat(parts,'|')
end
local function decodeExclusions(value)
    local names={}
    for part in tostring(value):gmatch('|([^|]+)') do
        names[#names+1]=part:gsub('%%(%x%x)',function(hex) return string.char(tonumber(hex,16)) end)
    end
    return names
end
function M.editpullexclusions(r,operation,value)
    if type(value)~='string' then return 'Enter an NPC name.' end
    local names=state(r).excludedNames or {}
    value=value:match('^%s*(.-)%s*$')
    if operation=='add' and (value=='' or #value>200 or value:find('%c')) then
        return 'Enter an NPC name of 1-200 printable characters.'
    end
    local updated,found={},false
    for _,name in ipairs(names) do
        if name:lower()==value:lower() then found=true end
        if operation~='remove' or name:lower()~=value:lower() then updated[#updated+1]=name end
    end
    if operation=='add' then
        if found then return 'That NPC name is already excluded.' end
        updated[#updated+1]=value
    elseif operation~='remove' or not found then return 'NPC name is not in the exclusion list.' end
    local encoded=encodeExclusions(updated)
    -- Leave room for the INI filename and command syntax in MQ's 2048-byte buffer.
    if #encoded>1500 then return 'NPC exclusion list is full.' end
    r:set({},'PullExcludeNames',encoded)
    state(r).excludedNames=updated
    r:set({},'changetoini',1)
end
local function status(r,s,message)
    if s.status~=message then s.status=message;r:log('Monk: '..message) end
end
local function position(base)
    local x,y,z=tonumber(base.X()),tonumber(base.Y()),tonumber(base.Z())
    if x and y and z then return {x=x,y=y,z=z} end
end
local function distance(a,b)
    if not a or not b then return math.huge end
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
end
local function horizontalDistance(a,b)
    if not a or not b then return math.huge end
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
local function spawn(id) return TLO.Spawn('id '..id) end
local function npc(id)
    if not id or id<=0 then return false end
    local e=spawn(id)
    return num(e.ID())==id and read(e.Type())=='NPC' and yes(e.Targetable()) and not yes(e.Dead())
end
-- Some damage traps are exposed by the client as targetable NPCs.
local function trap(id)
    return tostring(read(spawn(id).CleanName()) or ''):lower():find('%f[%a]trap%f[%A]')~=nil
end
local function feigning() return yes(TLO.Me.Feigning()) or read(TLO.Me.State())=='FEIGN' end
local function dead() return Health.dead() end
local function stunned() return yes(TLO.Me.Stunned()) or read(TLO.Me.State())=='STUN' end
local function followName(r)
    local name=cfg(r,'FollowToonName') or ''
    if name=='' or name:lower()=='null' or name:lower()=='nullnullnullnullnull' then return nil end
    return name
end
local function stopNav(r,s)
    if s.navOwned then
        -- A completed path no longer needs stopping. Allow cancellation of
        -- a just-requested path that has not appeared in Navigation.Active.
        if yes(TLO.Navigation.Active()) or now()-(s.navStarted or now())<1000 then
            command(r,'/nav stop')
        end
        s.navOwned=false
    end
end
-- Keep the plugin disabled for the entire monk session. Remember the
-- original runtime setting once, without changing the plugin's INI.
local function suspendMelee(r,s)
    if not yes(TLO.Plugin('MQ2Melee').IsLoaded()) then return end
    local enabled=read(TLO.Melee.Enable())
    if enabled~='TRUE' and enabled~='FALSE' then return end
    if s.meleeWasEnabled==nil then s.meleeWasEnabled=enabled=='TRUE' end
    if enabled=='TRUE' then
        -- Disabling the plugin alone does not release an existing stick or
        -- attack state. Clear only an engagement the plugin already owns.
        if yes(TLO.Melee.Combat()) then command(r,'/melee reset') end
        command(r,'/melee off')
        r:log('Monk: MQ2Melee disabled while AutoLua is running')
    end
end
local function resumeMelee(r,s)
    if s.meleeWasEnabled and yes(TLO.Plugin('MQ2Melee').IsLoaded()) and not yes(TLO.Melee.Enable()) then
        command(r,'/melee on')
        r:log('Monk: previous MQ2Melee state restored')
    end
    s.meleeWasEnabled=nil
end
local function stopCombat(r,s)
    if s.attackOwned then command(r,'/squelch /attack off') end
    if s.stickOwned then command(r,'/stick off') end
    s.attackOwned=nil;s.stickOwned=nil;s.combatId=nil;s.nextAttack=nil;s.nextStick=nil;s.tooFar=nil
    s.normalTarget=nil;s.normalUsed=nil
end
local function reset(r,s,message)
    stopNav(r,s);stopCombat(r,s)
    s.phase='idle';s.pullId=nil;s.pullName=nil;s.nextPull=now()+1000;s.nextCrowdCheck=nil;s.reacquireAttempts=nil;s.reacquireDeadline=nil
    s.action=nil;s.engageDeadline=nil;s.navApproachRange=nil;s.waitMobId=nil;s.pausedAt=nil;s.feign=nil;s.restOwned=nil;s.nextRestCommand=nil
    s.pullTagAt=nil;s.pullFadeCast=nil;s.pullFadeAt=nil;s.pullFadeEnded=nil;s.abortPullUntil=nil;s.abilityPending=nil
    s.campPickupUntil=nil;s.campPickupFor=nil
    if message then status(r,s,message) end
end
local function invalidateCamp(r,s,message)
    reset(r,s,message);s.camp=nil;s.rejected={};s.lostPulls={}
    if cfg(r,'ReturnToCamp')==1 then
        r:set({},'ReturnToCamp',0);r:set({},'changetoini',1)
    end
end
function M.pausereturntocamp(r)
    local s=state(r)
    stopNav(r,s)
    -- Cancel pulling/returning without interrupting attack, stick or an
    -- active combat ability. Keep the exact group camp for later resumption.
    s.phase='idle';s.pullId=nil;s.pullName=nil;s.waitMobId=nil
    s.action=nil;s.engageDeadline=nil;s.navApproachRange=nil;s.reacquireDeadline=nil
    s.pullTagAt=nil;s.pullFadeCast=nil;s.pullFadeAt=nil;s.pullFadeEnded=nil;s.campPickupUntil=nil;s.campPickupFor=nil
end
local function rememberCamp(r,s)
    local p=position(TLO.Me)
    local zone=num(TLO.Zone.ID())
    if not p or zone<=0 then
        invalidateCamp(r,s,'Cannot set camp: position unavailable')
        return
    end
    reset(r,s)
    p.zone=zone;s.camp=p;s.rejected={};s.lostPulls={}
    if yes(TLO.AdvPath.Following()) then command(r,'/afollow off') end
    r:set({},'FollowToonName','NULL')
    r:set({},'ChaseAssist',0)
    status(r,s,string.format('Camp set at %.1f, %.1f, %.1f',p.y,p.x,p.z))
end
function M.applycampanchor(r,y,x,z,zone,deferred)
    local s=state(r)
    -- A first camp must allow assisting the current encounter immediately.
    -- Preserve active combat/pull state until the queued change is safe.
    if deferred then
        if not s.camp then s.camp={x=x,y=y,z=z,zone=zone} end
        return
    end
    reset(r,s)
    s.camp={x=x,y=y,z=z,zone=zone};s.rejected={};s.lostPulls={}
    status(r,s,string.format('Camp set at %.3f, %.3f, %.3f',y,x,z))
end
local function campDistance(s) return distance(position(TLO.Me),s.camp) end
-- NPCs can stop a few units beyond the camp boundary when the tank catches
-- them. A small combat-only margin avoids leaving the tank fighting alone.
local function combatCampRadius(r) return cfg(r,'AutoCampRadius')+20 end
local function campCommand(s)
    return string.format('loc %.3f %.3f %.3f',s.camp.y,s.camp.x,s.camp.z)
end
local function pathExists(dest) return yes(TLO.Navigation.MeshLoaded()) and yes(TLO.Navigation.PathExists(dest)()) end
local function startNav(r,s,dest,range,sight)
    if yes(TLO.Navigation.Active()) and not s.navOwned then
        status(r,s,'Waiting for manual navigation to finish')
        return false
    end
    if not pathExists(dest) then return false end
    if sitting() then command(r,'/stand') end
    command(r,'/nav '..dest..' distance='..range..(dest:sub(1,3)=='id ' and (sight and ' lineofsight=on' or ' lineofsight=off') or ''))
    s.navOwned=true;s.navStarted=now()
    return true
end
local function returnHome(r,s,reason,waitMobId)
    stopNav(r,s);stopCombat(r,s)
    s.phase='returning';s.nextNav=0;s.waitMobId=waitMobId;s.returnDeadline=now()+120000
    s.returnPos=position(TLO.Me);s.returnProgressAt=now()
    s.action=nil;s.engageDeadline=nil;s.navApproachRange=nil
    s.campPickupUntil=nil;s.campPickupFor=nil
    status(r,s,'Returning to camp: '..reason)
end

local function hostiles()
    local list,hate={},{byId={},max=0}
    local count=num(TLO.Me.XTarget())
    local slots=math.min(40,math.max(1,num(TLO.Me.XTargetSlots()),count))
    local seen,occupied={},0
    for i=1,slots do
        local e=TLO.Me.XTarget(i)
        local id=num(e.ID())
        if id>0 then occupied=occupied+1 end
        -- Sparse slots and non-Auto-Hater roles are valid encounter NPCs.
        if not seen[id] and npc(id) and not trap(id) then
            seen[id]=true;list[#list+1]=id
            local pct=num(e.PctAggro())
            if pct>=0 and pct<=100 then hate.byId[id]=pct end
        end
        if count>0 and occupied>=count then break end
    end
    return list,hate
end
local function assistTarget(r)
    local focus=Coord.remote(r)
    if focus then return focus end
    local id=num(TLO.Me.GroupAssistTarget.ID())
    local hp=num(spawn(id).PctHPs())
    if npc(id) and not trap(id) and hp<100 then return Coord.preferred(r,id) end
end
local function aggroSnapshot(hate,assist)
    local target,me=num(TLO.Target.ID()),num(TLO.Me.ID())
    if target>0 and (hate.byId[target]~=nil or target==assist) then
        local pct=num(TLO.Me.PctAggro())
        if pct>=0 and pct<=100 then
            hate.byId[target]=math.max(hate.byId[target] or 0,pct)
        end
        local victim=num(TLO.Me.TargetOfTarget.ID())
        if victim>0 and me>0 then
            -- The actual target of our current NPC is more direct than
            -- a stale 100% aggro meter following a taunt or feign.
            if victim==me then hate.byId[target]=100
            elseif hate.byId[target]==100 then hate.byId[target]=99 end
        end
    end
    for id,pct in pairs(hate.byId) do
        hate.max=math.max(hate.max,pct)
        if pct>=100 then hate.top=true end
    end
    return hate
end
local function groupTank(maxDistance)
    local assigned=num(TLO.Group.MainTank.ID())
    local me=num(TLO.Me.ID())
    local fallback
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        local id=num(e.ID())
        if id>0 and id~=me and not yes(e.Offline()) and not yes(e.OtherZone()) and not yes(e.Hovering()) and
            read(e.Type())~='Corpse' and num(e.PctHPs())>0 then
            local class=read(e.Class.ShortName())
            local dist=tonumber(e.Distance()) or distance(position(spawn(id)),position(TLO.Me))
            if dist<=(maxDistance or 100) and (id==assigned or class=='WAR' or class=='PAL' or class=='SHD') then
                local tank={id=id,hp=num(e.PctHPs()),endu=tonumber(e.PctEndurance()),
                    fighting=yes(e.Aggressive()) or yes(spawn(id).Aggressive())}
                if id==assigned then return tank end
                fallback=fallback or tank
            end
        end
    end
    return fallback
end
local function hasGroupTank()
    if num(TLO.Group.MainTank.ID())>0 then return true end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local class=read(TLO.Group.Member(i).Class.ShortName())
        if class=='WAR' or class=='PAL' or class=='SHD' then return true end
    end
    return false
end
local function livingGroupTank()
    local assigned=num(TLO.Group.MainTank.ID())
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i);local class=read(e.Class.ShortName())
        local id=num(e.ID())
        if id>0 and (id==assigned or class=='WAR' or class=='PAL' or class=='SHD') and
            num(e.PctHPs())>0 and not yes(e.Hovering()) and read(e.Type())~='Corpse' and
            not yes(e.Offline()) and not yes(e.OtherZone()) then return true end
    end
    return false
end
local function combatTargetInCamp(r,s,id)
    local p=position(spawn(id))
    if cfg(r,'ReturnToCamp')~=1 then
        return distance(p,position(TLO.Me))<=combatCampRadius(r)
    end
    return distance(p,s.camp)<=cfg(r,'AutoCampRadius')+40
end
local function tankHoldingCamp(r,s,hostile,assist,tank)
    if not tank or not s.camp then return false end
    if npc(assist) and combatTargetInCamp(r,s,assist) then return true end
    -- Recover even during a Actors interruption when a local extended
    -- target is visibly fighting the living tank at the camp.
    for _,id in ipairs(hostile) do
        if npc(id) and combatTargetInCamp(r,s,id) and
            (tank.fighting or num(spawn(id).TargetOfTarget.ID())==tank.id) then return true end
    end
    return false
end
local function groupReady(r)
    if (Health.percent() or 0)<cfg(r,'PullMinHP') then return false,'Waiting for monk health' end
    local endu=num(TLO.Me.PctEndurance())
    if endu<cfg(r,'PullMinEndurance') then
        return false,string.format('Waiting for endurance (%d%% / %d%% required)',endu,cfg(r,'PullMinEndurance'))
    end
    local manaMin=cfg(r,'PullMinHealerMana')
    local tankEndMin=cfg(r,'PullMinTankEndurance')
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i)
        if yes(e.Mercenary()) and num(e.ID())<=0 then
            return false,'Waiting for group mercenary revival'
        end
        if yes(e.Offline()) or yes(e.OtherZone()) or num(e.ID())<=0 then
            return false,'Waiting for group member to be present'
        end
        local hp=num(e.PctHPs())
        if not yes(e.Mercenary()) then
            local key='pullHealth'..i
            Obs.ensure(r,key,read(e.Name()),Obs.hpQuery,num(e.ID()))
            local snapshot=Obs.read(r,key)
            local peerHP=snapshot and tonumber(snapshot[3])
            -- Prefer the member's own health over the cached group display.
            -- Observer enforces identity and freshness; retain local fallback
            -- for clients without AutoLua and for mercenaries.
            if peerHP and peerHP>=0 and peerHP<=100 then hp=peerHP end
        end
        if hp<cfg(r,'PullMinHP') then return false,'Waiting for group health' end
        if yes(e.Aggressive()) then return false,'Waiting for group combat to finish' end
        local class=read(e.Class.ShortName())
        if tankEndMin>0 and (class=='WAR' or class=='PAL' or class=='SHD') then
            local tankEnd=tonumber(e.PctEndurance())
            if tankEnd and tankEnd>=0 and tankEnd<tankEndMin then
                return false,string.format('Waiting for tank endurance (%d%% / %d%% required)',tankEnd,tankEndMin)
            end
        end
        if manaMin>0 and (class=='CLR' or class=='DRU' or class=='SHM') and num(e.PctMana())<manaMin then
            return false,'Waiting for healer mana'
        end
    end
    -- Keep new pulls clear of other players. The native spawn filter
    -- checks living PCs within 1000 units of the puller, excludes party
    -- members, and excludes self even if the monk is solo.
    local me=num(TLO.Me.ID())
    local players=me>0 and tonumber(TLO.SpawnCount('pc nogroup notid '..me..' radius 1000')())
    if not players then return false,'Waiting for nearby player check' end
    if players>0 then return false,'Waiting: non-party player within 1000 units' end
    return true
end
local function pullMethod(r)
    local aa=TLO.Me.AltAbility('Distant Strike')
    -- Readiness is read again on every use; a stored TLO result would be stale.
    local function aaReady() return TLO.Me.AltAbilityReady('Distant Strike')() end
    if yes(aaReady()) then
        local id=num(aa.ID())
        local range=num(aa.Spell.MyRange())
        if range<=0 then range=num(aa.Spell.Range()) end
        range=math.min(range,300)
        if id>0 and range>0 then
            return {name='Distant Strike',range=range,
                command='/alt act '..id,ready=aaReady,castTime=num(aa.Spell.MyCastTime.Raw()),spellId=num(aa.Spell.ID())}
        end
    end
end
local function canTag(r,id,method)
    if not method or not npc(id) then return false end
    local dist=tonumber(spawn(id).Distance3D())
    return dist and dist>=0 and dist<=method.range
        and yes(spawn(id).LineOfSight())
end
-- On equal-distance candidates, prefer one that can be tagged immediately.
-- Visibility never outranks distance.
local function pullPriority(r,id,method)
    return canTag(r,id,method) and 1 or 0
end
local function candidateReason(r,s,id)
    if not id or id<=0 then return 'missing spawn' end
    local e=spawn(id)
    if num(e.ID())~=id or read(e.Type())~='NPC' then return 'not NPC' end
    if trap(id) then return 'trap' end
    if not yes(e.Targetable()) then return 'untargetable' end
    if yes(e.Dead()) then return 'dead' end
    if num(e.Master.ID())>0 then return 'pet' end
    if read(e.CanEngage())=='FALSE' then return 'encounter locked' end
    local p=position(e)
    if not p then return 'unknown position' end
    if math.abs(p.z-s.camp.z)>cfg(r,'PullZRadius') then return 'vertical range' end
    if horizontalDistance(p,s.camp)>cfg(r,'PullRadius') then return 'camp range' end
    -- NPC HP is not always populated before targeting. Type/Dead, rather
    -- than an exact 100% HP reading, identify a living pull candidate.
    -- Unknown class (0) is possible; exclude known service classes.
    local class=num(e.Class.ID())
    if class>16 then return 'service class' end
    local name=tostring(read(e.CleanName()) or ''):lower()
    for _,excluded in ipairs(s.excludedNames or {}) do
        if name:find(excluded:lower(),1,true) then return 'excluded name' end
    end
end
local function eligible(r,s,id) return candidateReason(r,s,id)==nil end
function M.namedPullReady(r,id,diagnostic)
    if not diagnostic and (cfg(r,'PullRequireNamedDefense')~=1 or not Named.isNamed(spawn(id))) then return true end
    local roles={WAR={key='namedWarDefense',query=Obs.warDefenseQuery,label='warrior sustained defense'},
        CLR={key='namedClrDefense',query=Obs.clrDefenseQuery,label='cleric emergency heal'},
        BRD={key='namedBrdDefense',query=Obs.brdDefenseQuery,label='bard group support'}}
    local checked={}
    local waitReason
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i);local class=read(e.Class.ShortName());local role=roles[class]
        local name=read(e.Name())
        if role and not checked[class] and not yes(e.Mercenary()) and name:match('^[%w_%-]+$') and name~='NULL' then
            checked[class]=true
            local memberId=num(e.ID())
            Obs.ensure(r,role.key,name,role.query,memberId)
            local payload=Obs.read(r,role.key)
            local ready=false
            if payload and class=='WAR' then
                -- Require the strongest learned sustained defense, not a
                -- weaker obsolete discipline on a separate ready timer.
                for j=3,#payload-2,2 do
                    if (tonumber(payload[j]) or 0)>0 then ready=payload[j+1]=='TRUE';break end
                end
            elseif payload then
                for j=3,#payload-1 do if payload[j]=='TRUE' then ready=true;break end end
            end
            if diagnostic then r:log('Named pull readiness class='..class..' member='..name..' ready='..tostring(ready)..' data='..(payload and table.concat(payload,'|') or 'unavailable')) end
            if not ready and not waitReason then
                waitReason='Waiting for named pull: '..role.label..(payload and ' cooldown' or ' readiness data')
            end
        end
    end
    return not waitReason,waitReason
end
-- Enumerate loaded spawns directly, rather than depending on NearestSpawn's
-- 3D radius / ordering. Filter horizontal camp radius and Z independently.
local function scanIds(r,s)
    local radius=clamp(cfg(r,'PullRadius'),50,10000)
    local ids={}
    if type(mq.getFilteredSpawns)=='function' then
        local cx,cy=s.camp.x,s.camp.y
        local spawns=mq.getFilteredSpawns(function(sp)
            local id=sp.ID()
            if not id or id<=0 or sp.Type()~='NPC' then return false end
            local x,y=sp.X(),sp.Y()
            return x and y and (x-cx)^2+(y-cy)^2<=radius^2
        end)
        for _,sp in ipairs(spawns) do
            local id=sp.ID()
            if id and id>0 then ids[#ids+1]=id end
        end
    else
        -- Keep compatibility with previous MQ Lua versions.
        local searchRadius=math.ceil(math.sqrt(radius^2+cfg(r,'PullZRadius')^2)+campDistance(s))
        local search='npc radius '..searchRadius
        for i=1,num(TLO.SpawnCount(search)()) do ids[#ids+1]=num(TLO.NearestSpawn(i..','..search).ID()) end
    end
    return ids,radius
end
local function crowdedTarget(id)
    local p=position(spawn(id))
    if not p then return false end
    local z=p.z==0 and 0.001 or p.z -- 'loc' treats zero Z as unspecified
    return num(TLO.SpawnCount(string.format('npc loc %.3f %.3f %.3f radius 45 zradius 25',p.x,p.y,z))())>=3
end
local function selectTarget(r,s,method)
    local ids,radius=scanIds(r,s)
    local t=now();local rejected={};local samples={}
    local best,bestPath,bestPriority,bestDistance
    s.lostPulls=s.lostPulls or {}
    for id,entry in pairs(s.lostPulls) do if t>=entry.expires then s.lostPulls[id]=nil end end
    for _,id in ipairs(ids) do
        local reason=candidateReason(r,s,id)
        local losOpened = s.rejectedReasons and
            s.rejectedReasons[id]=='Pull target has blocked line of sight' and canTag(r,id,method)
        if not reason and (s.rejected[id] or 0)>t and not losOpened then reason='retry cooldown' end
        if not reason then
            local p=position(spawn(id))
            for _,entry in pairs(s.lostPulls) do
                if distance(p,entry.pos)<=60 then reason='recently lost pull cluster';break end
            end
        end
        if not reason and crowdedTarget(id) then reason="crowded target" end
        local dist=tonumber(spawn(id).Distance3D())
        local path
        if not reason then
            -- Travel distance decides the order, as a mob that is close in a
            -- straight line can be a long walk behind terrain. One that can
            -- be tagged from here needs no walk at all.
            path=canTag(r,id,method) and dist or num(TLO.Navigation.PathLength('id '..id)())
            if path<=0 then reason='no nav path'
            elseif path>maxPullPath then reason='path too long' end
        end
        if not reason and not dist then reason='unknown distance' end
        if not reason then
            -- The shortest walk wins; a mob taggable from here breaks ties.
            local priority=pullPriority(r,id,method)
            if not best or path<bestPath or (path==bestPath and
                (priority>bestPriority or (priority==bestPriority and id<best))) then
                best,bestPath,bestPriority,bestDistance=id,path,priority,dist
            end
        else
            rejected[reason]=(rejected[reason] or 0)+1
            if #samples<6 and id>0 then
                samples[#samples+1]=string.format('%s (%d): %s',tostring(read(spawn(id).CleanName())),id,reason)
            end
        end
    end
    if best then
        local ready,reason=M.namedPullReady(r,best)
        if not ready then
            s.scanSummary=reason..' ('..tostring(read(spawn(best).CleanName()))..')'
            return nil
        end
        s.scanSummary=string.format('Found %d NPCs; selected ID %d (path %.0f%s)',#ids,best,bestPath,
            bestPriority==1 and ', tag in range and LOS' or ', shortest path')
        return best,bestPath,bestPriority
    end
    local counts={}
    for reason,n in pairs(rejected) do counts[#counts+1]=reason..'='..n end
    table.sort(counts)
    if #ids==0 then
        s.scanSummary='No NPCs within '..radius..' units of camp'
    else
        s.scanSummary='Found '..#ids..' NPCs; rejected: '..table.concat(counts,', ')
    end
    local detail=s.scanSummary..(#samples>0 and ' | '..table.concat(samples,'; ') or '')
    if s.lastScan~=detail or t>=(s.nextScanLog or 0) then
        r:log('Monk pull scan: '..detail)
        s.lastScan=detail;s.nextScanLog=t+10000
    end
end
local function setPullTarget(r,s,id,path)
    if s.rejectedReasons then s.rejectedReasons[id]=nil end
    s.pullId=id;s.pullName=tostring(read(spawn(id).CleanName()))
    s.approachDistance=nil;s.approachProgressAt=now()
    s.deadline=now()+clamp(math.ceil((path or 0)/15)*1000+10000,15000,90000)
    s.pathLength=path;s.nextRescan=now()+1000;s.faceId=nil;s.navApproachRange=nil;s.nextCrowdCheck=nil;s.navStage=nil
    s.pullTagAt=nil;s.pullFadeCast=nil;s.pullFadeAt=nil;s.pullFadeEnded=nil
    s.reacquireAttempts=0;s.reacquireDeadline=nil
    status(r,s,string.format('Pulling %s (ID %d, path %.0f)',s.pullName,id,path or 0))
end
local function reject(r,s,reason)
    local t=now()
    s.pullFailures=s.pullFailures or {}
    s.rejectedReasons=s.rejectedReasons or {}
    if s.pullId then
        s.rejectedReasons[s.pullId]=reason
        r:log('Monk pull rejected id='..s.pullId..' reason='..reason)
        local n=(s.pullFailures[s.pullId] or 0)+1
        s.pullFailures[s.pullId]=n
        -- A mob still hidden after the full approach is usually standing
        -- somewhere unreachable by sight; wait longer before walking out again.
        local step=reason:find('Navigation ended',1,true) and n+1 or n-1
        s.rejected[s.pullId]=t+math.min(300000,30000*2^math.min(step,4))
    end
    if s.phase=='outbound' and t<(s.tripDeadline or 0) then
        local id,path=selectTarget(r,s,pullMethod(r))
        if id then
            stopNav(r,s);setPullTarget(r,s,id,path)
            s.action=nil;s.engageDeadline=nil
            return
        end
    end
    returnHome(r,s,reason)
end
local function rejectCrowded(r,s)
    local p=position(spawn(s.pullId))
    if p then
        s.lostPulls=s.lostPulls or {}
        s.lostPulls[s.pullId]={pos=p,expires=now()+30000}
    end
    reject(r,s,'Unsafe crowded pull target')
end
-- Losing the actual extended target is not a completed pull. Stop the
-- return route at once and retain the same NPC, instead of running home
-- empty and making a second trip. An explicit safety abort still returns.
local function beginReacquire(r,s,id,reason)
    stopNav(r,s);stopCombat(r,s)
    if s.pullId~=id then
        s.pullTagAt=nil;s.pullFadeAt=nil;s.pullFadeEnded=nil;s.pullFadeCast=nil
        s.reacquireAttempts=0
    end
    s.pullId=id;s.pullName=tostring(read(spawn(id).CleanName()))
    s.waitMobId=id;s.phase='reacquire';s.reacquireDeadline=now()+45000
    s.action=nil;s.engageDeadline=nil;s.navApproachRange=nil
    s.nextCrowdCheck=nil;s.faceId=nil
    status(r,s,reason..'; holding position for '..s.pullName)
end
local function requestTag(r,s,method,t)
    stopNav(r,s)
    -- Do not fire on a previous target or while navigation is still stopping.
    if num(TLO.Target.ID())~=s.pullId then
        command(r,'/squelch /target id '..s.pullId);status(r,s,'Targeting '..s.pullName);return
    end
    if stunned() then status(r,s,'Stunned; waiting before tagging');return end
    if not yes(TLO.Me.Standing()) then command(r,'/stand');status(r,s,'Standing to pull');return end
    -- An instant tag fires on the move; only a cast time needs a full stop.
    if method.castTime>0 and (yes(TLO.Navigation.Active()) or yes(TLO.Me.Moving())) then status(r,s,'Waiting for movement to stop before tagging');return end
    if s.abilityPending or num(TLO.Me.Casting.ID())>0 then status(r,s,'Waiting for current ability before tagging');return end
    if not yes(method.ready()) then status(r,s,'Waiting for '..method.name..' readiness');return end
    if not canTag(r,s.pullId,method) then return end
    if crowdedTarget(s.pullId) then rejectCrowded(r,s);return end
    if s.faceId~=s.pullId then command(r,'/face fast');s.faceId=s.pullId end
    local ping=math.max(0,num(TLO.EverQuest.Ping()))
    -- Native readiness can lag an instant tag by more than one pulse.
    -- Do not warn or send another tag while that update is still arriving.
    local confirmWindow=math.max(1000,3*ping)
    s.engageDeadline=s.engageDeadline or (t+5000)
    s.pullTagAt=t
    command(r,method.command)
    s.navApproachRange=nil
    s.action={name=method.name,ready=method.ready,spellId=method.spellId,requested=t,confirmed=false,
        confirmAt=t+method.castTime+confirmWindow}
    s.nextAction=t+math.max(500,method.castTime+confirmWindow)
    s.phase='awaitAggro'
    r:log(string.format('Monk pull request: %s target=%d distance=%.1f range=%.1f ready=TRUE command=%s',
        method.name,s.pullId,num(spawn(s.pullId).Distance3D()),method.range,method.command))
    status(r,s,'Requested '..method.name..' on '..s.pullName..'; waiting for activation')
end
local function observeAction(r,s,t)
    local a=s.action
    if not a or a.confirmed then return end
    -- Self-protection (for example Purify Body) may cast while awaiting
    -- the tag. Only the tag's own spell can prove pull activation.
    if read(a.ready())=='FALSE' or ((a.spellId or 0)>0 and num(TLO.Me.Casting.ID())==a.spellId) then
        a.confirmed=true;a.aggroGrace=t+2000
        r:log('Monk pull activation confirmed: '..a.name..' target='..s.pullId..' elapsed_ms='..(t-a.requested))
        status(r,s,'Activated '..a.name..'; waiting for aggro')
    elseif t>=a.confirmAt and not a.reported then
        a.reported=true
        r:log('Monk pull activation not confirmed: '..a.name..' target='..s.pullId..' readiness='..tostring(read(a.ready())))
    end
end

-- Highest learned discipline in each family. Order is newest to oldest,
-- not cooldown order. The client is authoritative for rank and ownership.
local discFamilies={
    aura={"Master's Aura","Disciple's Aura"},
    recovery={"Breather","Rest","Reprieve","Respite"},
    combatRecovery={"Hiatus V","Convalesce","Night's Calming","Relax","Hiatus"},
    wind={"Seventh Wind","Sixth Wind","Fifth Wind","Fourth Wind","Third Wind","Second Wind"},
    breaths={"Moment of Stillness","Breath of Stillness","Breath of Tranquility","Nine Breaths","Eight Breaths","Seven Breaths","Six Breaths","Five Breaths"},
    form={"Diametric Form","Reciprocal Form","Ecliptic Form","Composite Form","Dissident Form","Dichotomic Form"},
    drunken={"Drunken Monkey Style"},
    curse={"Curse of Eighteen Desires","Curse of Seventeen Facets","Curse of Sixteen Shadows","Curse of Fifteen Strikes","Curse of Fourteen Fists","Curse of the Thirteen Fingers"},
    fang={"Uncia's Fang","Zlexak's Fang","Hoshkar's Fang","Zalikor's Fang","Dragon Fang"},
    fists={"Wheel of Fists XII","Flurry of Fists","Buffeting of Fists","Barrage of Fists","Firestorm of Fists","Torrent of Fists","Eight-Step Pattern","Seven-Step Pattern","Six-Step Pattern","Whorl of Fists","Wheel of Fists","Clawstriker Flurry","Leopard Claw"},
    phantom={"Phantom Afterimage","Phantom Fisticuffs","Phantom Pummeling","Phantom Partisan","Cloud of Fists"},
    precision={"Lifewalker's Precision Strike","Fatewalker's Precision Strike","Bloodwalker's Precision Strike","Icewalker's Precision Strike","Firewalker's Precision Strike","Doomwalker's Precision Strike"},
    shuriken={"Vigorous Shuriken"},
    sting=Catalog.names("mnk","ref_Sting"),
    reflexes=Catalog.names("mnk","ref_Reflexes"),
    counterforce=Catalog.names("mnk","ref_Counterforce"),
    technique=Catalog.names("mnk","ref_Technique"),
    synergy={"Lifewalker's Synergy","Fatewalker's Synergy","Bloodwalker's Synergy","Icewalker's Synergy","Firewalker's Synergy","Doomwalker's Synergy","Shadewalker's Synergy","Veilwalker's Synergy","Dreamwalker's Synergy","Calanin's Synergy"},
    storm={"Eye of the Storm"},
    wu={"Fists of Wu"},
    earth={"Earthforce Discipline","Earthwalk Discipline"},
    shade={"Shaded Step","Void Step"},
    death={"Delay Death XI","Defy Death","Repeal Death","Rescind Death","Reject Death","Refuse Death","Forestall Death","Decry Death","Deny Death","Defer Death","Delay Death"},
    dodge={"Veiled Body","Void Body"},
    iron={"Ironfist Discipline","Scaledfist Discipline","Ashenhand Discipline"},
    heel={"Heel of Zagali","Heel of Kojai","Heel of Kai","Rapid Kick Discipline","Heel of Kanji"},
    speed={"Speed Focus Discipline","Hundred Fists Discipline"},
    palm={"Terrorpalm Discipline","Diamondpalm Discipline","Crystalpalm Discipline","Innerflame Discipline"},
    stance={"Heron Stance","Crane Stance"},
    balance={"Eagle's Symmetry","Tiger's Symmetry","Dragon's Poise","Eagle's Poise","Tiger's Poise","Dragon's Balance"},
}
local aaNames={"Imitate Death","Purify Body","Zan Fi's Whistle","Two-Finger Wasp Touch","Five Point Palm",
    "Ton Po's Stance","Spire of the Sensei","Infusion of Thunder","Focused Destructive Force","Silent Strikes","Swift Tails' Chant","Moving Mountains"}
local skillNames={"Feign Death","Mend","Flying Kick","Round Kick","Kick","Tiger Claw","Eagle Strike","Dragon Punch","Tail Rake","Intimidation"}
local function present(value) return value and value~='' and value~='NULL' end
local function baseName(name) return (name:gsub(' Rk%. I+$','')) end
local function discoverAbilities(r,s)
    local learned,disc,aa,skill={},{},{},{}
    -- CombatAbility[n] returns the learned spell (whereas [name] returns
    -- its index). Enumerate once, not a full name/rank scan every pulse.
    for i=1,400 do
        local name=read(TLO.Me.CombatAbility(i).Name())
        if present(name) then
            local base=baseName(name):lower()
            local rank=name:match(' Rk%. III$') and 3 or (name:match(' Rk%. II$') and 2 or 1)
            if not learned[base] or rank>learned[base].rank then learned[base]={name=name,rank=rank} end
        end
    end
    local summary,classified={},{}
    for family,names in pairs(discFamilies) do
        for _,base in ipairs(names) do
            local spell=learned[base:lower()]
            if spell then
                classified[base:lower()]=true
                if not disc[family] then
                    local name=spell.name
                    disc[family]={kind='disc',name=name,ready=function() return TLO.Me.CombatAbilityReady(name)() end,
                        line=string.format('/disc %q',name),spell=name,
                        cost=num(TLO.Spell(name).EnduranceCost()),
                        cast=num(TLO.Spell(name).MyCastTime.Raw()),
                        trigger=read(TLO.Spell(name).Trigger(1).Name())}
                    if family=='recovery' or family=='combatRecovery' then
                        -- The recovery line's third effect is its endurance
                        -- activation cap (Dantea's Breather III is 29%).
                        local cap=num(TLO.Spell(name).Base(3)())
                        disc[family].enduCap=(cap>0 and cap<=100) and cap or 15
                    end
                    summary[#summary+1]=family..'='..name..(disc[family].enduCap and ' (endurance cap '..disc[family].enduCap..'%)' or '')
                end
            end
        end
    end
    for _,name in ipairs(aaNames) do
        local e=TLO.Me.AltAbility(name)
        local id=num(e.ID())
        if id>0 then
            aa[name]={kind='aa',name=name,ready=function() return TLO.Me.AltAbilityReady(name)() end,
                line='/alt act '..id,spell=read(e.Spell.Name()),cast=num(e.Spell.MyCastTime.Raw()),
                trigger=read(e.Spell.Trigger(1).Name())}
            summary[#summary+1]='AA='..name
        end
    end
    for _,name in ipairs(skillNames) do
        if num(TLO.Me.Skill(name)())>0 then
            skill[name]={kind='skill',name=name,ready=function() return TLO.Me.AbilityReady(name)() end,
                line='/doability '..name,cast=0}
            summary[#summary+1]='skill='..name
        end
    end
    table.sort(summary)
    s.abilities={disc=disc,aa=aa,skill=skill};s.abilityRetry={};s.abilityPending=nil
    s.abilityLevel=num(TLO.Me.Level());s.nextAbilityScan=now()+60000
    local unclassified={}
    for base,entry in pairs(learned) do
        if not classified[base] then unclassified[#unclassified+1]=entry.name end
    end
    table.sort(unclassified)
    local resolved=#summary>0 and table.concat(summary,'; ') or 'no classified abilities learned'
    local unused=table.concat(unclassified,'; ')
    local signature=resolved..'\n'..unused
    if s.abilitySummary~=signature then
        s.abilitySummary=signature
        r:log('Monk abilities resolved: '..resolved)
        if unused~='' then r:log('Monk learned disciplines not auto-used: '..unused) end
    end
end
local function discActive(s)
    if num(TLO.Me.ActiveDisc.ID())>0 or present(read(TLO.Me.ActiveDisc.Name())) then return true end
    return s.observedDisc and now()<s.observedDisc.expires or false
end
local function buffActive(name)
    return present(name) and (num(TLO.Me.Buff(name).ID())>0 or num(TLO.Me.Song(name).ID())>0)
end
local function observeAbility(r,s,t)
    local p=s.abilityPending
    if not p then return end
    local a=p.ability
    local evidence
    if p.activationObserved then evidence='client-activation'
    elseif a.kind=='disc' and read(TLO.Me.ActiveDisc.Name())==a.name then evidence='active-disc'
    elseif read(a.ready())=='FALSE' then evidence='cooldown'
    elseif a.buff and (buffActive(a.spell) or buffActive(a.trigger)) then evidence='buff'
    elseif a.cast>0 and num(TLO.Me.Casting.ID())>0 then evidence='cast-start' end
    if evidence then
        s.abilityPending=nil;s.lastAbility=a.name
        if a.kind=='disc' then
            local recast=num(TLO.Spell(a.spell or a.name).RecastTime.Raw())
            if p.activationObserved and read(a.ready())~='FALSE' then
                -- Reserve a timer only when the client activation arrived
                -- but native cooldown data did not. Real readiness remains
                -- authoritative for focused/hastened reuse.
                s.abilityRetry[a.name]=math.max(s.abilityRetry[a.name] or 0,t+math.max(500,recast))
            end
            local duration=num(TLO.Spell(a.spell or a.name).Duration.TotalSeconds())
            if p.slot and p.activationObserved and duration>0 then
                s.observedDisc={name=a.name,expires=t+duration*1000}
            end
            r:log('Monk discipline activation observed: '..a.name..' evidence='..evidence..
                ' active='..read(TLO.Me.ActiveDisc.Name())..' ready='..read(a.ready())..
                ' elapsed_ms='..(t-p.requested))
        else r:trace('Monk ability confirmed: '..a.name) end
    elseif t>=p.deadline then
        s.abilityPending=nil;s.abilityRetry[a.name]=t+(p.retry or (p.slot and 12000 or 3000))
        r:log('Monk activation not observed: '..a.name..'; retry deferred (not proof of failure)'..
            ' active='..read(TLO.Me.ActiveDisc.Name())..' ready='..read(a.ready())..
            ' endurance='..num(TLO.Me.CurrentEndurance())..' elapsed_ms='..(t-p.requested)..
            ' rejection='..tostring(p.rejection or 'not captured'))
    end
end
local function useAbility(r,s,a,options)
    if not a or s.abilityPending or not yes(a.ready()) or now()<(s.abilityRetry[a.name] or 0) then return false end
    options=options or {}
    if (a.cast or 0)>0 and (yes(TLO.Me.Moving()) or options.instant) then return false end
    if a.cost and a.cost>0 and num(TLO.Me.CurrentEndurance())<a.cost then return false end
    if a.enduCap and num(TLO.Me.PctEndurance())>a.enduCap then return false end
    if options.slot and discActive(s) and not (options.defensive and read(TLO.Spell(a.spell).StacksWithDiscs())=='TRUE') then return false end
    if options.buff and (buffActive(a.spell) or buffActive(a.trigger) or not Buffs.selfStacks(a.spell)) then return false end
    a.buff=options.buff
    command(r,a.line)
    local t=now()
    s.abilityPending={ability=a,requested=t,slot=options.slot,
        deadline=t+math.max(options.slot and 2500 or 1000,(a.cast or 0)+500)}
    s.abilityRetry[a.name]=t+500
    r:trace('Monk ability request: '..a.name..' ('..a.kind..')')
    return true
end
-- Pull the confirmed incoming mob to the monk, not an unengaged roamer
-- or a different NPC the tank is already fighting.
local function campPickup(r,s,hostile,assist,t)
    local id=s.waitMobId
    if s.phase~='waitingMob' or not s.camp or t>=(s.waitMobDeadline or 0) or
        campDistance(s)>math.min(12,cfg(r,'AutoCampRadius')) or cfg(r,'MonkUseAbilities')~=1 or
        not npc(id) or trap(id) or #hostile>=3 or (assist and assist~=id) or
        not yes(TLO.Me.Standing()) or stunned() or
        num(TLO.Me.Casting.ID())>0 then return false end
    local listed=false
    for _,other in ipairs(hostile) do
        if other==id then listed=true
        elseif combatTargetInCamp(r,s,other) then return false end
    end
    if not listed then return false end
    if t<(s.campPickupUntil or 0) then return true end
    local a=s.abilities and s.abilities.aa['Moving Mountains']
    if s.pullImmune[read(spawn(id).CleanName()):lower()] then return false end
    if not a or s.abilityPending or not yes(a.ready()) or t<(s.abilityRetry[a.name] or 0) then return false end
    local e=spawn(id)
    local dist=tonumber(e.Distance3D())
    local melee=num(e.MaxRangeTo())
    local range=num(TLO.Me.AltAbility('Moving Mountains').Spell.MyRange())
    if range<=0 then range=num(TLO.Me.AltAbility('Moving Mountains').Spell.Range()) end
    if not dist or melee<=0 or dist<=melee or range<=0 or dist>range or
        not yes(e.LineOfSight()) or read(e.CanEngage())=='FALSE' or crowdedTarget(id) then return false end
    -- Keep the pickup opportunity while the return movement settles.
    if yes(TLO.Navigation.Active()) or yes(TLO.Me.Moving()) or yes(TLO.MoveTo.Moving()) then return true end
    if num(TLO.Target.ID())~=id then
        command(r,'/squelch /target id '..id)
        return true
    end
    if num(TLO.Target.Mezzed.SpellID())>0 then return false end
    -- A failed activation is retried once while the mob is still inbound.
    -- Further failures mean the mob cannot be moved; fight it normally.
    if s.campPickupFor~=id then s.campPickupFor=id;s.campPickupTries=0 end
    if s.campPickupTries>=2 then return false end
    if useAbility(r,s,a) then
        s.campPickupTries=s.campPickupTries+1
        s.abilityPending.retry=250
        s.campPickupUntil=now()+1500
        r:log(string.format('Monk camp pickup: Moving Mountains target=%d distance=%.1f range=%.1f',id,dist,range))
        return true
    end
    return false
end
-- Recovery and defensives can fire during an emergency return, but
-- only instant abilities are allowed while navigating.
local function selfProtection(r,s,mode)
    if cfg(r,'MonkUseAbilities')~=1 or not s.abilities or s.abilityPending or
       num(TLO.Me.Casting.ID())>0 or not yes(TLO.Me.Standing()) or feigning() or yes(TLO.Me.Stunned()) then return false end
    local kit=s.abilities
    local hp=(Health.percent() or 0)
    local moving=mode=='pull'
    local function use(a,options)
        options=options or {};options.instant=moving
        return useAbility(r,s,a,options)
    end
    if hp>0 and hp<=(moving and 75 or 70) and use(kit.skill.Mend) then return true end
    if kit.aa['Purify Body'] and yes(kit.aa['Purify Body'].ready()) then
        local detrimental=num(TLO.Me.CountersDisease())+num(TLO.Me.CountersPoison())+num(TLO.Me.CountersCurse())+num(TLO.Me.CountersCorruption())>0
        if not detrimental then
            for _,effect in ipairs({'Dotted','Rooted','Snared','Slowed','Silenced'}) do
                if num(TLO.Me[effect].ID())>0 then detrimental=true;break end
            end
        end
        if detrimental and use(kit.aa['Purify Body']) then return true end
    end
    if mode=='pull' or mode=='combat' or mode=='recovery' then
        if hp>0 and hp<=35 and use(kit.disc.death,{slot=true,defensive=true}) then return true end
        if hp>0 and hp<=65 then
            for _,key in ipairs({'counterforce','earth','shade','dodge','reflexes'}) do
                if use(kit.disc[key],{slot=true,defensive=true}) then return true end
            end
        end
    end
    return false
end
-- An automatic feign is owned by the macro. Never stand a player who
-- manually feigned or resume attacking before the hate has dropped.
local function requestFeign(r,s,mode,reason)
    if cfg(r,'MonkAutoFD')~=1 or not s.abilities or now()<(s.nextFeign or 0) or
       feigning() or yes(TLO.Me.Stunned()) or not yes(TLO.Me.Standing()) then return false end
    s.fdRetry=s.fdRetry or {}
    local kit=s.abilities
    local function ready(a)
        return a and yes(a.ready()) and now()>=(s.fdRetry[a.name] or 0)
    end
    local aa=kit.aa['Imitate Death']
    local skill=kit.skill['Feign Death']
    local a=ready(aa) and aa or (ready(skill) and skill)
    if not a then
        r:logAction('monk-fd-unavailable','Monk emergency feign unavailable: '..reason)
        return false
    end
    if num(TLO.Me.Casting.ID())>0 then
        -- Actual top hate or critical HP takes priority over a cast;
        -- even a previously observed cast may still be in progress.
        command(r,'/stopcast');s.abilityPending=nil
        s.nextFeign=now()+250
        return true
    end
    local wasInvis=yes(TLO.Me.Invis())
    local ownedAttack,ownedStick=s.attackOwned,s.stickOwned
    stopNav(r,s);stopCombat(r,s)
    -- Native attack can still be on if the player initiated it manually.
    if not ownedAttack and yes(TLO.Me.Combat()) then command(r,'/squelch /attack off') end
    if not ownedStick and yes(TLO.Stick.Active()) then command(r,'/stick off') end
    s.abilityPending=nil
    command(r,a.line)
    local t=now()
    s.feign={mode=mode,stage='requested',name=a.name,deadline=t+math.max(750,(a.cast or 0)+500,3*num(TLO.EverQuest.Ping())),wasInvis=wasInvis}
    s.feign.clearInvis=a.name=='Imitate Death' and not wasInvis
    status(r,s,'Emergency feign: '..a.name..' ('..reason..')')
    r:log('Monk FD request: '..a.name..' mode='..mode..' hp='..(Health.percent() or 0)..' reason='..reason)
    return true
end
-- Quarantine every observed member of an accidental pack, not just its
-- original target. A second tag seconds later can reacquire the same pack.
local function quarantinePack(s,hostile)
    local untilTime=now()+30000
    s.abortPullUntil=math.max(s.abortPullUntil or 0,untilTime)
    s.lostPulls=s.lostPulls or {}
    for _,id in ipairs(hostile) do
        s.rejected[id]=untilTime
        local p=position(spawn(id))
        if p then s.lostPulls[id]={pos=p,expires=untilTime} end
    end
    if s.pullId then s.rejected[s.pullId]=untilTime end
end
local function finishFeign(r,s,p)
    s.feign = nil
    s.nextFeign = now() + 1500
    s.nextPull = now() + 1500
    s.pausedAt = nil
    if p.mode=='pull' then
        if p.abortAdds then s.abortPullUntil=math.max(s.abortPullUntil or 0,now()+30000) end
        if s.pullId then s.rejected[s.pullId]=now()+30000 end
        returnHome(r,s,'Recovering from emergency feign')
    else
        s.phase='idle';s.pullId=nil;s.pullName=nil;s.waitMobId=nil
        status(r,s,'Aggro dumped; resuming camp combat')
    end
    r:log('Monk FD recovery complete: '..p.name..' mode='..p.mode)
end
local function handleFeign(r,s,hostile,hate,assist)
    local p=s.feign
    if not p then return false end
    local t=now()
    -- The death animation may clear Me.Feigning before Me.Hovering is set.
    -- Never interpret that transition as successful recovery.
    if dead() then invalidateCamp(r,s,'Died during feign; waiting for resurrection');return true end
    local hp=(Health.percent() or 0)
    local underHate=hate.top or hate.max>=80
    if p.abortAdds and #hostile>0 then quarantinePack(s,hostile) end
    local function failedEscape(reason)
        p.stage='escapeStand';p.nextStand=0
        s.fdRetry=s.fdRetry or {};s.fdRetry[p.name]=t+5000
        r:log('Monk FD failed to clear aggro: '..p.name..' hp='..hp..' aggro='..hate.max..' reason='..reason)
        status(r,s,'Feign failed; escaping toward group')
    end
    if p.stage=='requested' then
        if feigning() then
            p.stage='down';p.downAt=t;p.lastHP=hp
            status(r,s,'Feign confirmed; waiting for aggro to clear')
            r:log('Monk FD confirmed: '..p.name)
        elseif t>=p.deadline then
            s.fdRetry[p.name]=t+5000;s.feign=nil;s.nextNav=0
            r:log('Monk FD unconfirmed: '..p.name..'; will try alternate if ready')
            if p.name=='Imitate Death' and not p.wasInvis and yes(TLO.Me.Invis()) then command(r,'/makemevisible') end
        end
        return true
    end
    if p.stage=='down' then
        if not feigning() then
            if underHate then failedEscape('feign ended with hostile hate')
            else p.stage='standing';p.nextStand=0 end
        elseif underHate and #hostile>0 and p.lastHP and hp>0 and hp<p.lastHP then
            -- FD pose is not an aggro-dump acknowledgement. If mobs are
            -- actually damaging us, stand for another escape or self-save.
            failedEscape('health fell while feigned')
        else
            if hp>0 then p.lastHP=hp end
            -- Mend is usable from the feigned position. Do not stand just
            -- to heal, and confirm a requested Mend before recovering.
            if cfg(r,'MonkUseAbilities')==1 and s.abilities and hp>0 and
                hp<=(p.mode=='pull' and 75 or 70) and not stunned() and
                num(TLO.Me.Casting.ID())==0 and useAbility(r,s,s.abilities.skill.Mend) then return true end
            if s.abilityPending and s.abilityPending.ability.name=='Mend' then return true end
            local healthy=hp>=math.max(60,cfg(r,'MonkEmergencyFDHP')+10)
            -- A puller with a complete hate reset can return to the healer
            -- even if Mend is unavailable or did not restore enough HP.
            local safeReturn=p.mode=='pull' and s.camp and #hostile==0 and hate.max==0
            local tank=groupTank(math.huge)
            local groupReset=p.mode=='camp' or p.abortAdds
            local noTank=groupReset and hasGroupTank() and not tank
            if noTank then p.waitTankRecovery=true end
            local recoveringTank=groupReset and p.waitTankRecovery and tank and
                (tank.hp<70 or (tank.endu and tank.endu>=0 and tank.endu<20))
            -- An aborted pack may already be fighting the tank. XTargets
            -- persist even after our own hate is gone; rejoin that fight
            -- instead of waiting until every other character is dead.
            local tankHasPack=tankHoldingCamp(r,s,hostile,assist,tank)
            local unsafePack=p.mode=='pull' and p.abortAdds and #hostile>0 and not tankHasPack
            if noTank or recoveringTank then status(r,s,'Feigning until the group tank is alive and recovered') end
            if t-p.downAt<1000 or hate.top or hate.max>=80 or (not healthy and not safeReturn) or noTank or recoveringTank or unsafePack then
                r:logAction('monk-fd-wait','Monk FD waiting: hp='..hp..' aggro='..hate.max..' hostile='..#hostile)
                return true
            end
            if tankHasPack and p.abortAdds then r:log('Monk: Tank has pack in camp; rejoining from feign') end
            command(r,'/stand');p.stage='standing';p.nextStand=t+1000
            return true
        end
    end
    if p.stage=='escapeStand' then
        if feigning() then
            if not stunned() and t>=(p.nextStand or 0) then command(r,'/stand');p.nextStand=t+500 end
            return true
        end
        if not yes(TLO.Me.Standing()) or stunned() then return true end
        s.feign=nil;s.nextFeign=0
        if requestFeign(r,s,p.mode,'previous feign failed under damage') then
            if s.feign then
                s.feign.abortAdds=p.abortAdds
                -- A fallback skill must still clean up the first AA's invisibility.
                s.feign.clearInvis=s.feign.clearInvis or p.clearInvis or
                    (p.name=='Imitate Death' and not p.wasInvis)
            end
            return true
        end
        -- No alternate FD ready. Do not wait helplessly under damage.
        selfProtection(r,s,'recovery')
        if p.mode=='pull' and s.camp then
            returnHome(r,s,'Feign failed under fire; seeking tank support')
        else
            s.phase='idle';s.pullId=nil;s.pullName=nil;s.waitMobId=nil
        end
        return true
    end
    if feigning() then
        if t>=(p.nextStand or 0) then command(r,'/stand');p.nextStand=t+1000 end
        return true
    end
    if not yes(TLO.Me.Standing()) then return true end
    -- Imitate Death supplies its own temporary invisibility. Remove only
    -- invisibility created by this automated escape, not a manual buff.
    if (p.clearInvis or (p.name=='Imitate Death' and not p.wasInvis)) and yes(TLO.Me.Invis()) then
        if t>=(p.nextVisible or 0) then command(r,'/makemevisible');p.nextVisible=t+1000 end
        return true
    end
    finishFeign(r,s,p)
    return true
end
-- One nonblocking ability request at a time. Offensive abilities are
-- restricted to confirmed camp fights, not the pulling state machine.
local function abilityTick(r,s,mode,hostile)
    if cfg(r,'MonkUseAbilities')~=1 or cfg(r,'UseMelee')~=1 or not s.abilities or
       s.abilityPending or num(TLO.Me.Casting.ID())>0 or yes(TLO.Navigation.Active()) or
       not yes(TLO.Me.Standing()) or yes(TLO.Me.Invis()) or feigning() or stunned() then return false end
    if selfProtection(r,s,mode) then return true end
    local kit=s.abilities
    local hp,endu=(Health.percent() or 0),num(TLO.Me.PctEndurance())
    local function d(key,options) return useAbility(r,s,kit.disc[key],options) end
    local function aa(name,options) return useAbility(r,s,kit.aa[name],options) end
    local function skill(name) return useAbility(r,s,kit.skill[name]) end
    local slot={slot=true};local buff={buff=true}
    if mode=='idle' then
        if endu<cfg(r,'PullMinEndurance') then
            -- Let a regeneration buff work instead of chaining recovery
            -- discs, especially the 12-second Breaths cast.
            local regenActive=false
            for _,key in ipairs({'combatRecovery','recovery','wind'}) do
                local a=kit.disc[key]
                if a and (not a.enduCap or endu<a.enduCap) and (buffActive(a.spell) or buffActive(a.trigger)) then regenActive=true;break end
            end
            if not regenActive and (d('combatRecovery',buff) or d('recovery',buff) or
               aa("Swift Tails' Chant",buff) or d('wind',buff) or (endu<=25 and d('breaths'))) then return true end
            return false -- sit before spending time on incidental aura refreshes
        end
        if not present(read(TLO.Me.Aura(1).Name())) and d('aura') then return true end
        return false
    end
    if mode~='combat' then return false end
    if endu<=25 and (d('combatRecovery',buff) or aa("Swift Tails' Chant",buff) or d('wind',buff)) then return true end
    local e=spawn(s.combatId)
    local range=num(TLO.Target.MaxRangeTo())
    local dist=tonumber(e.Distance3D())
    local los=yes(e.LineOfSight())
    if range<=0 or not dist or dist>range*0.95 or not los then
        local reason=(range<=0 or not dist) and 'range-unavailable' or
            (dist>range*0.95 and 'outside-ability-range' or 'line-of-sight')
        r:traceAction('monk-offense-blocked','Monk offensive abilities deferred target='..s.combatId..
            ' reason='..reason..' distance='..tostring(dist)..' melee_range='..range..' los='..tostring(los))
        return false
    end
    local targetHP=num(e.PctHPs())
    -- Shed hate before spending more endurance or starting damage burns.
    if math.max(s.maxAggro or 0,num(TLO.Me.PctAggro()))>=80 and aa('Silent Strikes',buff) then return true end
    -- Count only live encounter NPCs physically inside the anchored camp.
    -- Extended targets still on the way or elsewhere in the zone are not adds.
    local named=Named.isNamed(e)
    local inCamp,includesTarget=0,false
    for _,id in ipairs(hostile) do
        if id==s.combatId then includesTarget=true end
        if combatTargetInCamp(r,s,id) then
            inCamp=inCamp+1
        end
    end
    if not includesTarget and combatTargetInCamp(r,s,s.combatId) then inCamp=inCamp+1 end
    local burn=named or inCamp>=3
    local hard=named or inCamp>=2
    if s.normalTarget~=s.combatId then s.normalTarget=s.combatId;s.normalUsed={} end
    local reserve=math.min(100,cfg(r,'PullMinEndurance')+5)
    local function normalDisc(key,options,once)
        if hard then return d(key,options) end
        local a=kit.disc[key]
        if not a or endu<=reserve or (once and s.normalUsed[key]) then return false end
        local maxEnd=num(TLO.Me.MaxEndurance())
        if maxEnd>0 and a.cost and a.cost>0 and num(TLO.Me.CurrentEndurance())-a.cost<maxEnd*reserve/100 then return false end
        if d(key,options) then if once then s.normalUsed[key]=true end;return true end
        return false
    end
    if aa("Zan Fi's Whistle",buff) or ((hard or endu>=math.min(100,reserve+10)) and d('drunken',buff)) or normalDisc('wu',buff) then return true end
    if burn and hp>65 and (targetHP==0 or targetHP>20) then
        if d('form') or (endu>=70 and aa("Ton Po's Stance",buff)) or
           d('heel',slot) or d('speed',slot) or d('iron',slot) or d('palm',slot) or
           aa('Spire of the Sensei',buff) or aa('Infusion of Thunder',buff) or
           d('stance') or d('balance') or d('technique') or (endu<85 and aa("Swift Tails' Chant",buff)) then return true end
        -- Single-target version only, and only with Speed Focus. Do not
        -- break mez or pull extra nearby mobs with Destructive Force.
        if kit.disc.speed and read(TLO.Me.ActiveDisc.Name())==kit.disc.speed.name and aa('Focused Destructive Force',buff) then return true end
    end
    -- Heel and Eye compete for the active discipline slot. Use Heel first
    -- on the same hard-fight gate, including two ordinary camp mobs.
    if hard and hp>65 and (d('heel',slot) or d('storm',slot)) then return true end
    -- Synergy and curse are valuable once per normal target; repeated
    -- expensive damage disciplines are reserved for hard engagements.
    if normalDisc('synergy',nil,true) or (targetHP>25 and (normalDisc('curse',nil,true) or aa('Two-Finger Wasp Touch'))) or
       (hard and (d('fists') or d('phantom') or d('fang') or d('sting'))) or normalDisc('precision') or normalDisc('shuriken') or
       (hp>=80 and targetHP>20 and aa('Five Point Palm')) then return true end
    if num(TLO.Me.AltAbility('Intimidation').Rank())>1 and skill('Intimidation') then return true end
    return skill('Flying Kick') or skill('Round Kick') or skill('Kick') or
        (endu<25 and skill('Eagle Strike')) or skill('Tiger Claw') or skill('Dragon Punch') or skill('Tail Rake')
end

-- Basic camp combat uses the same attack and stick primitives as the
-- bard/warrior; trained monk abilities are scheduled after engagement.
local function engageCombat(r,s,hostile,assist)
    if cfg(r,'UseMelee')~=1 or yes(TLO.Navigation.Active()) or
        (cfg(r,'ReturnToCamp')==1 and not s.camp) then return end
    if cfg(r,'ReturnToCamp')==1 and campDistance(s)>cfg(r,'AutoCampRadius')+40 then
        stopCombat(r,s);return
    end
    local function inSavedCamp(id)
        local radius=cfg(r,'AutoCampRadius')+40
        return s.camp and campDistance(s)<=radius and distance(position(spawn(id)),s.camp)<=radius
    end
    local function valid(id)
        if not npc(id) or trap(id) then return false end
        local e=spawn(id)
        local hp=num(e.PctHPs())
        local threshold=cfg(r,'AutoAssistAt')
        -- Camp melee can engage through a false spell LOS report, like the
        -- tank. Outside the saved camp, retain the existing LOS requirement.
        return read(e.CanEngage())~='FALSE' and (inSavedCamp(id) or yes(e.LineOfSight())) and
            hp<=threshold and
            combatTargetInCamp(r,s,id)
    end
    -- A published kill target is authoritative, even while the tank is
    -- targeting an add to taunt. If it is blocked, wait instead of splitting DPS.
    local id = valid(assist) and assist or nil
    if not assist then
        local candidates, seen = {}, {}
        local function addCandidate(candidateId)
            if candidateId and not seen[candidateId] and valid(candidateId) then
                seen[candidateId] = true
                candidates[#candidates + 1] = {
                    id = candidateId,
                    hp = num(spawn(candidateId).PctHPs()),
                }
            end
        end
        for _, candidateId in ipairs(hostile) do
            addCandidate(candidateId)
        end
        addCandidate(s.combatId)
        local lowest = Coord.choose(candidates, s.combatId,r)
        id = lowest and lowest.id
    end
    if s.combatId and s.combatId~=id then stopCombat(r,s) end
    if not id then
        local details={}
        for _,candidate in ipairs(hostile) do
            local e=spawn(candidate)
            details[#details+1]=string.format('%d hp=%d campdist=%.0f los=%s',candidate,
                num(e.PctHPs()),distance(position(e),s.camp),read(e.LineOfSight()))
            if #details>=5 then break end
        end
        r:logAction('monk-no-camp-target','Monk combat waiting: no eligible NPC inside camp (XTargets='..#hostile..') '..table.concat(details,'; '))
        return
    end
    if num(TLO.Target.ID())~=id then
        command(r,'/squelch /target id '..id)
        r:logAction('monk-target:'..id,'Monk combat target request id='..id)
        return true
    end
    if stunned() then return true end
    if not yes(TLO.Me.Standing()) then command(r,'/stand');return true end
    local t=now()
    s.combatId=id
    local maxRange=num(TLO.Target.MaxRangeTo())
    local targetDistance=tonumber(spawn(id).Distance3D())
    local inRange=maxRange>0 and targetDistance and targetDistance<=maxRange*0.95
    local name=read(spawn(id).CleanName()):lower()
    -- The client can report a longer reach than the server allows on
    -- large NPCs. When swings are rejected as too far, stick closer and
    -- remember the working distance for that NPC type.
    if (s.tooFar or 0)>=3 and t>=(s.nextTighten or 0) and yes(TLO.Me.Combat()) and maxRange>0 then
        local base=maxRange*0.8
        local current=s.stickByName[name] or (base>29 and 25 or base)
        local closer=math.max(8,current*0.7)
        s.tooFar=0;s.nextTighten=t+2000
        if closer<current-0.5 then
            s.stickByName[name]=closer
            if yes(TLO.Plugin('MQ2MoveUtils').IsLoaded()) then
                command(r,string.format('/stick %.1f moveback loose uw',closer))
                s.stickOwned=true;s.nextStick=t+500
            end
            r:log(string.format('Monk combat: target too far; stick tightened to %.1f for %s',closer,name))
            return true
        end
    end
    local function approach()
        if (not yes(TLO.Stick.Active()) or read(TLO.Stick.Status())=='PAUSED') and yes(TLO.Plugin('MQ2MoveUtils').IsLoaded()) and t>=(s.nextStick or 0) then
            local range=maxRange*0.8
            if range>0 then
                command(r,string.format('/stick %.1f moveback loose uw',s.stickByName[name] or (range>29 and 25 or range)))
                s.stickOwned=true;s.nextStick=t+500
                return true
            end
        end
        return false
    end
    if not yes(TLO.Me.Combat()) then
        -- Start movement before attack when the tank has caught a mob
        -- outside melee reach. Native attack otherwise immediately emits
        -- several out-of-range swings on every engagement.
        if not inRange then
            approach()
            r:logAction('monk-approach:'..id,'Monk combat closing to melee range id='..id..' distance='..tostring(targetDistance))
            return true
        end
        if t>=(s.nextAttack or 0) then
            command(r,'/squelch /attack on')
            s.attackOwned=true;s.nextAttack=t+500
            r:log('Monk combat: attack target '..id)
        end
        return true
    end
    if approach() then return true end
    abilityTick(r,s,'combat',hostile)
    return true
end

local function maintainCombat(r,s,hostile,assist)
    if not s.combatId then return end
    local listed=s.combatId==assist
    for _,id in ipairs(hostile) do if id==s.combatId then listed=true;break end end
    local outsideCamp=cfg(r,'ReturnToCamp')==1 and
        (campDistance(s)>cfg(r,'AutoCampRadius')+40 or not combatTargetInCamp(r,s,s.combatId))
    if outsideCamp or cfg(r,'UseMelee')~=1 or not listed or not npc(s.combatId) or num(TLO.Target.ID())~=s.combatId then
        stopCombat(r,s)
    end
end

function M.classvarsetup(r)
    for _,f in ipairs(settings) do r:call('loadini','General',f[1],f[2],tostring(f[3])) end
    local encoded=cfg(r,'PullExcludeNames')
    if encoded=='__MIGRATE__' then
        local legacy=read(TLO.Ini(tostring(cfg(r,'IniFileName'))..',General,PullExcludeName,NULL')())
        legacy=legacy:match('^%s*(.-)%s*$')
        local names={}
        if legacy~='' and legacy:lower()~='null' then names[1]=legacy end
        encoded=encodeExclusions(names)
        r:set({},'PullExcludeNames',encoded)
        r:call('setini','General','PullExcludeNames','string',encoded)
    end
    state(r).excludedNames=decodeExclusions(encoded)
    -- A persisted toggle cannot safely restore an old coordinate in a new zone.
    r:set({},'ReturnToCamp',0)
end
function M.setupspells(r)
    local s=state(r)
    suspendMelee(r,s)
    discoverAbilities(r,s)
    if not yes(TLO.Plugin('MQ2Nav').IsLoaded()) then command(r,'/plugin MQ2Nav load noauto') end
end
function M.inichanges(r)
    r:set({},'changetoini',0)
    for _,f in ipairs(settings) do r:call('setini','General',f[1],f[2],tostring(cfg(r,f[1]))) end
end
function M.classaliassetup(r)
    -- Unlike the old toggle alias, repeated camphere always re-anchors camp.
    r.aliases.camphere='/togglevariable ReturnToCamp 1'
end
function M.bind_togglevariable(r,key,value,...)
    local s=state(r);local k=tostring(key):lower()
    if k=='usemelee' then
        -- Toggle only AutoLua's basic combat; MQ2Melee stays disabled.
        local v=tostring(value or ''):lower()
        local enabled
        if v=='1' or v=='on' then enabled=1
        elseif v=='0' or v=='off' then enabled=0
        elseif v=='' or v=='null' then enabled=cfg(r,'UseMelee')==1 and 0 or 1
        else return end
        r:set({},'UseMelee',enabled);r:set({},'changetoini',1)
        if enabled==0 then stopCombat(r,s) end
        print('[AutoLua] Auto melee: '..(enabled==1 and 'On' or 'Off'))
        return
    end
    shared.bind_togglevariable(r,key,value,...)
    if k=='returntocamp' then
        if cfg(r,'ReturnToCamp')==1 then rememberCamp(r,s)
        else invalidateCamp(r,s,'Camp disabled') end
    elseif k=='autopull' and cfg(r,'AutoPull')~=1 then
        if s.camp and (s.phase=='outbound' or s.phase=='awaitAggro' or s.phase=='reacquire') then
            returnHome(r,s,'Auto pull disabled')
        end
    end
end
function M.bind_pullon(r) M.bind_togglevariable(r,'AutoPull','1') end
function M.bind_pulloff(r) M.bind_togglevariable(r,'AutoPull','0') end
function M.bind_pullradius(r,value)
    local n=tonumber(value)
    if n and n==math.floor(n) and n>=50 and n<=10000 then
        r:set({},'PullRadius',n);r:set({},'changetoini',1)
        print('[AutoLua] Pull radius '..n)
    else print('[AutoLua] Pull radius must be 50-10000') end
end
function M.bind_pullstatus(r) print('[AutoLua] Monk: '..state(r).status) end
function M.bind_namedstatus(r)
    local ready,reason=M.namedPullReady(r,nil,true)
    local msg=ready and 'Named pull defense ready' or reason
    r:log(msg);print('[AutoLua] '..msg)
end
function M.bind_backoff(r)
    r:set({},'AutoPull',0);r:set({},'UseMelee',0);r:set({},'changetoini',1)
    local s=state(r);reset(r,s,'Back off: auto pull and auto melee disabled')
end
function M.event_zoned(r,line)
    local s=state(r)
    if s.camp and (tostring(line):find('LOADING, PLEASE WAIT',1,true) or
        s.camp.zone~=num(TLO.Zone.ID()) or yes(TLO.Me.Zoning())) then
        invalidateCamp(r,s,'Zone changed; set a new camp')
    end
end
-- Chokidai Fade clears hate. Associate the explicit escape with the
-- current tagged matching NPC, including a fade during the return.
function M.event_pullfadecast(r,line,name)
    local s=state(r)
    if s.pullId and s.pullTagAt and
        (s.phase=='awaitAggro' or s.phase=='returning' or s.phase=='waitingMob' or s.phase=='reacquire') and
        tostring(name):lower()==tostring(s.pullName):lower() and num(TLO.Target.ID())==s.pullId then
        s.pullFadeCast=now()
    end
end
function M.event_pullfadeescape(r)
    local s=state(r)
    if s.pullId and s.pullFadeCast and now()-s.pullFadeCast<=1500 then
        s.pullFadeAt=now();s.pullFadeEnded=nil;s.pullFadeCast=nil
        r:log('Monk: Confirmed Chokidai Fade on pull ID '..s.pullId)
    end
end
function M.event_pullfadeend(r)
    local s=state(r)
    if s.pullFadeAt and now()-s.pullFadeAt<=12000 then s.pullFadeEnded=true end
end
function M.onstop(r)
    local s=state(r)
    reset(r,s,'Stopped');resumeMelee(r,s)
    if cfg(r,'changetoini')==1 then M.inichanges(r) end
end

function M.classmainloop(r)
    local s=state(r);local t=now()
    if dead() then
        if s.feign then r:log('Monk: death interrupted owned feign; cancelling pull') end
        invalidateCamp(r,s,'Died; waiting for resurrection')
        return
    end
    -- Unknown health must not erase camp or trigger abilities as if it were zero.
    if not Health.percent() then
        stopNav(r,s)
        stopCombat(r,s)
        status(r,s,'Waiting for valid health or confirmed death')
        return
    end
    suspendMelee(r,s)
    Catalog.inventoryTick(r,'mnk')
    observeAbility(r,s,t)
    if yes(TLO.Me.Zoning()) or (s.camp and s.camp.zone~=num(TLO.Zone.ID())) or yes(TLO.Me.Hovering()) then
        invalidateCamp(r,s,'Zone or respawn changed; set a new camp')
        return
    end
    if cfg(r,'ReturnToCamp')~=1 and s.camp and s.phase~='idle' then M.pausereturntocamp(r) end
    local hostile,hate=hostiles()
    local assist=assistTarget(r)
    hate=aggroSnapshot(hate,assist);s.maxAggro=hate.max
    if handleFeign(r,s,hostile,hate,assist) then return end
    if yes(TLO.Me.Invis()) or feigning() then
        stopNav(r,s);stopCombat(r,s)
        s.pausedAt=s.pausedAt or t
        status(r,s,'Paused: invisible or feigned (pull state retained)')
        return
    end
    if s.pausedAt then
        local elapsed=t-s.pausedAt
        -- Keep the original camp and pull, without counting time spent feigned.
        for _,key in ipairs({'deadline','engageDeadline','returnDeadline','waitMobDeadline','waitMobGrace','reacquireDeadline'}) do
            if s[key] then s[key]=s[key]+elapsed end
        end
        s.pausedAt=nil;s.nextNav=0;s.returnProgressAt=t;s.returnPos=position(TLO.Me)
    end
    if followName(r) then
        if s.camp then invalidateCamp(r,s,'Following; camp disabled') end
        if not yes(TLO.Me.Combat()) and #hostile==0 and num(TLO.Spawn('pc '..followName(r)).ID())>0 then r:call('followtoon') end
        return
    end
    maintainCombat(r,s,hostile,assist)
    local engaged=#hostile>0 or read(TLO.Me.CombatState())=='COMBAT' or yes(TLO.Me.Combat())
    -- A dead owned mercenary retains a group slot with ID 0. Revive it
    -- when safely idle instead of blocking all subsequent pulls forever.
    if not engaged and not assist and read(TLO.Mercenary.State())=='DEAD' and
       not yes(TLO.Me.Moving()) and not yes(TLO.Navigation.Active()) and not yes(TLO.MoveTo.Moving()) and
       num(TLO.Me.Casting.ID())==0 and t>=(s.nextMercRevive or 0) then
        s.nextMercRevive=t+15000
        command(r,'/notify MMGW_ManageWnd MMGW_SuspendButton LeftMouseUp')
        r:log('Monk: Requested revival of own dead mercenary')
        return
    end
    -- Stand on incoming aggro before any attempt to fight or feign.
    if (engaged or assist) and s.restOwned and sitting() then
        if t>=(s.nextRestCommand or 0) then
            command(r,'/stand');s.nextRestCommand=t+500
        end
        return
    end
    if s.restOwned and not sitting() and yes(TLO.Me.Standing()) and t>=(s.nextRestCommand or 0) then s.restOwned=nil end
    if not s.camp and (cfg(r,'ReturnToCamp')==1 or not engaged and not assist) then
        -- Out-of-combat recovery is useful after a death or before camp is
        -- established, too. Do not require an active pull or camp to sit.
        local endu=num(TLO.Me.PctEndurance())
        if not engaged and not assist and endu<cfg(r,'PullMinEndurance') and
           not yes(TLO.Me.Moving()) and not yes(TLO.Navigation.Active()) and not yes(TLO.MoveTo.Moving()) and
           not yes(TLO.Stick.Active()) and num(TLO.Me.Casting.ID())==0 and not s.abilityPending then
            status(r,s,string.format('Recovering endurance (%d%% / %d%%)',endu,cfg(r,'PullMinEndurance')))
            if read(TLO.Me.CombatState())~='DEBUFFED' and yes(TLO.Me.Standing()) and t>=(s.nextRestCommand or 0) then
                command(r,'/sit');s.restOwned=true;s.nextRestCommand=t+500
            end
        else status(r,s,'Set Group Camp Here first') end
        return
    end
    -- A return route is valid only while there is an actual encounter.
    -- CombatState and the current target's hate meter may lag a fade or
    -- leash. Preserve a real group fight and intentional safety returns.
    if cfg(r,'AutoPull')==1 and #hostile==0 and not assist then
        if s.phase=='returning' and s.waitMobId and npc(s.waitMobId) then
            beginReacquire(r,s,s.waitMobId,'Pull dropped off XTarget')
            return
        elseif s.phase=='awaitAggro' and s.pullFadeAt and npc(s.pullId) then
            beginReacquire(r,s,s.pullId,'Chokidai Fade cleared XTarget')
            return
        end
    end
    -- If the monk is already home when the fade arrives, retain the
    -- existing travel wait until the effect clears; then retag in place.
    if s.pullFadeAt and (s.pullFadeEnded or t-s.pullFadeAt>=12000) then
        if #hostile>0 or assist then
            s.pullFadeAt=nil;s.pullFadeEnded=nil
        elseif s.phase=='waitingMob' and cfg(r,'AutoPull')==1 and npc(s.pullId) then
            beginReacquire(r,s,s.pullId,'Chokidai Fade ended at camp')
            return
        end
    end
    local pullPhase=s.phase=='outbound' or s.phase=='awaitAggro' or s.phase=='returning' or s.phase=='reacquire'
    local hp=(Health.percent() or 0)
    local stuckReturn=false
    if s.phase=='returning' then
        local pos=position(TLO.Me)
        if not s.returnPos or distance(pos,s.returnPos)>3 then s.returnPos=pos;s.returnProgressAt=t end
        stuckReturn=s.navOwned and yes(TLO.Navigation.Active()) and t-(s.returnProgressAt or t)>=3000
        if stuckReturn then
            r:logAction('monk-return-stuck','Monk return stalled: hp='..hp..' campdist='..string.format('%.0f',campDistance(s)))
        end
    end
    if hp>0 and hp<=75 and (engaged or pullPhase) then
        r:logAction('monk-survival','Monk survival: phase='..s.phase..' hp='..hp..' aggro='..hate.max..' hostiles='..#hostile)
    end
    local emergencyHP=cfg(r,'MonkEmergencyFDHP')
    if stuckReturn and engaged then emergencyHP=math.max(emergencyHP,65) end
    -- Do not repeatedly feign on a low-health safety return with no hate.
    -- CombatState can remain COMBAT after the last XTarget was cleared.
    local safeReturn=s.phase=='returning' and not s.waitMobId and #hostile==0 and hate.max==0
    -- Abort a three-plus accidental pull away from camp rather than hand
    -- the whole pack to a tank expecting a single mob.
    local tankHasPack=pullPhase and tankHoldingCamp(r,s,hostile,assist,groupTank(math.huge))
    if pullPhase and #hostile>=3 and campDistance(s)>combatCampRadius(r) and not tankHasPack then
        quarantinePack(s,hostile)
        if requestFeign(r,s,'pull','accidental three-plus pull outside camp') then
            if s.feign then s.feign.abortAdds=true end
            return
        end
    end
    if not pullPhase and engaged and hasGroupTank() and not livingGroupTank() then
        stopCombat(r,s)
        if requestFeign(r,s,'camp','group tank unavailable') then return end
        selfProtection(r,s,'recovery');status(r,s,'Holding combat: group tank unavailable');return
    end
    if not safeReturn and (engaged or pullPhase) and hp>0 and hp<=emergencyHP and
        (pullPhase and not tankHasPack or
            not hasGroupTank() and (hate.top or hp<=30)) then
        if requestFeign(r,s,pullPhase and 'pull' or 'camp',stuckReturn and 'stalled return under attack' or 'critical health') then return end
    end
    if pullPhase then
        -- Self-only instant actions may protect a returning puller without
        -- stopping its path. Routine aggro during a healthy pull is expected.
        selfProtection(r,s,'pull')
    elseif hate.top and not s.combatId and not assist then
        local tank=groupTank()
        if tank and not tank.fighting then
            if campPickup(r,s,hostile,assist,t) then return end
            -- Only the initial handoff waits; once the tank is engaged,
            -- keep assisting even with top hate. Silent Strikes and
            -- self-protection reduce risk without removing group DPS.
            selfProtection(r,s,'recovery')
            status(r,s,'Waiting for tank to take aggro')
            return
        end
    end
    if cfg(r,'ReturnToCamp')~=1 then
        if (engaged or assist) and engageCombat(r,s,hostile,assist) then
            status(r,s,'Fighting extended target; return to camp off')
        else
            status(r,s,s.camp and 'Return to camp off; camp location retained' or 'Return to camp off')
        end
        return
    end
    if cfg(r,'AutoPull')~=1 and (s.phase=='outbound' or s.phase=='awaitAggro' or s.phase=='reacquire') then
        returnHome(r,s,'Auto pull disabled')
    end
    if s.phase=='reacquire' then
        if #hostile>0 then returnHome(r,s,'XTarget reacquired',hostile[1]);return end
        if assist then returnHome(r,s,'Group already fighting');return end
        if not eligible(r,s,s.pullId) or t>=(s.reacquireDeadline or 0) or (s.reacquireAttempts or 0)>=2 then
            reject(r,s,'Unable to reacquire the same pull safely');return
        end
        local ready,reason=groupReady(r)
        if not ready then returnHome(r,s,reason);return end
        if s.pullFadeAt and not s.pullFadeEnded and t-s.pullFadeAt<12000 then
            status(r,s,'Waiting for Chokidai Fade to wear off before retagging')
            return
        end
        if not pullMethod(r) then status(r,s,'Waiting for pull ability to reacquire XTarget');return end
        if sitting() then
            if t>=(s.nextRestCommand or 0) then command(r,'/stand');s.nextRestCommand=t+500 end
            return
        end
        stopNav(r,s)
        s.reacquireAttempts=(s.reacquireAttempts or 0)+1
        s.pullFadeAt=nil;s.pullFadeEnded=nil;s.pullFadeCast=nil
        s.phase='outbound';s.deadline=t+45000;s.nextRescan=s.deadline
        s.waitMobId=nil;s.nextCrowdCheck=nil
        status(r,s,'Reacquiring '..s.pullName..' before returning to camp')
        return
    end
    if s.phase=='returning' then
        if campDistance(s)<=math.min(12,cfg(r,'AutoCampRadius')) then
            stopNav(r,s);s.nextPull=t+1500
            local waitId=s.waitMobId
            if npc(waitId) then
                s.phase='waitingMob';s.waitMobDeadline=t+120000
                -- Hate may temporarily disappear while an NPC paths around
                -- geometry. Budget travel time before declaring it lost.
                s.waitMobGrace=t+clamp(math.ceil((s.pathLength or 0)/15)*1000+8000,40000,60000)
                s.waitMobDistance=distance(position(spawn(waitId)),s.camp);s.waitMobProgressAt=t
                status(r,s,'Back at camp; waiting for '..tostring(read(spawn(waitId).CleanName())))
            else
                s.phase='idle';s.pullId=nil;s.pullName=nil;s.waitMobId=nil
                status(r,s,'Back at camp')
            end
        elseif t>=(s.returnDeadline or math.huge) then
            invalidateCamp(r,s,'Return to camp timed out; set camp again')
        elseif stuckReturn and t-(s.returnProgressAt or t)>=5000 and not yes(TLO.Me.Stunned()) and num(TLO.Me.Rooted.ID())==0 then
            stopNav(r,s);s.nextNav=0;s.returnProgressAt=t
            status(r,s,'Replanning stalled return to camp')
        elseif t>=(s.nextNav or 0) and (not s.navOwned or (not yes(TLO.Navigation.Active()) and t-(s.navStarted or 0)>1000)) then
            stopNav(r,s);s.nextNav=t+2000
            if not startNav(r,s,campCommand(s),8) then status(r,s,'Waiting for a navigable path back to camp') end
        end
        return
    end
    if s.phase=='waitingMob' then
        local id=s.waitMobId
        local living=npc(id)
        local dist=living and distance(position(spawn(id)),s.camp) or math.huge
        local remote=living and dist>cfg(r,'AutoCampRadius')
        if living and dist<(s.waitMobDistance or math.huge)-5 then
            s.waitMobDistance=dist;s.waitMobProgressAt=t
        end
        local lost=living and not engaged and not assist and t>=s.waitMobGrace and
            t-(s.waitMobProgressAt or 0)>=5000
        if lost then
            -- Avoid immediately pulling the same mob over and over when
            -- it loses hate or leashes before reaching camp.
            s.rejected[id]=t+15000
            s.lostPulls=s.lostPulls or {}
            local p=position(spawn(id))
            if p then s.lostPulls[id]={pos=p,expires=t+30000} end
            r:log('Monk incoming mob lost aggro: ID '..id..'; retry after 15 seconds')
        end
        if not lost and campPickup(r,s,hostile,assist,t) then return end
        if engageCombat(r,s,hostile,assist) or not living or (not remote and (engaged or assist)) or t>=s.waitMobDeadline or lost then
            s.phase='idle';s.pullId=nil;s.pullName=nil;s.waitMobId=nil;s.nextPull=t+1500
            status(r,s,lost and 'Mob lost aggro before arriving; temporarily skipping' or 'Mob arrival wait complete')
        elseif campDistance(s)<=cfg(r,'AutoCampRadius') then
            if not engaged and not assist and num(TLO.Me.PctEndurance())<cfg(r,'PullMinEndurance') and
                not yes(TLO.Me.Moving()) and not yes(TLO.Navigation.Active()) and not yes(TLO.MoveTo.Moving()) and
                not yes(TLO.Stick.Active()) and num(TLO.Me.Casting.ID())==0 and not s.abilityPending then
                if not abilityTick(r,s,'idle',hostile) and read(TLO.Me.CombatState())~='DEBUFFED' and
                    yes(TLO.Me.Standing()) and t>=(s.nextRestCommand or 0) then
                    command(r,'/sit');s.restOwned=true;s.nextRestCommand=t+500
                    r:logAction('monk-arrival-rest','Monk: Recovering endurance while awaiting incoming mob')
                end
            else abilityTick(r,s,'recovery',hostile) end
        end
        return
    end
    if s.phase=='outbound' then
        if #hostile>0 then returnHome(r,s,'Aggro acquired on approach',hostile[1]);return end
        if assist then returnHome(r,s,'Group already fighting');return end
        local ready,reason=groupReady(r)
        if not ready then returnHome(r,s,reason);return end
        if not eligible(r,s,s.pullId) or t>=s.deadline or t>=(s.tripDeadline or math.huge) or (s.engageDeadline and t>=s.engageDeadline) then
            reject(r,s,'Pull target unavailable, unreachable or timed out');return
        end
        local namedReady,namedReason=M.namedPullReady(r,s.pullId)
        if not namedReady then returnHome(r,s,namedReason);return end
        local method=pullMethod(r)
        local dist=tonumber(spawn(s.pullId).Distance3D())
        if not dist then
            reject(r,s,'Pull target distance unavailable');return
        end
        if not method then
            stopNav(r,s);status(r,s,'Waiting for Distant Strike');return
        end
        if not s.approachDistance or dist<s.approachDistance-5 then
            s.approachDistance=dist;s.approachProgressAt=t
        elseif not canTag(r,s.pullId,method) and t-(s.approachProgressAt or t)>=8000 then
            reject(r,s,'Pull approach stalled');return
        end
        local taggable=canTag(r,s.pullId,method)
        if t>=(s.nextRescan or 0) then
            s.nextRescan=t+1000
            local id,path=selectTarget(r,s,method)
            if id and id~=s.pullId and num(spawn(id).Distance3D())<dist then
                stopNav(r,s);setPullTarget(r,s,id,path);return
            end
        end
        -- Give the closest mob a real LOS approach before skipping it, but
        -- never close inside the standoff on a mob that still cannot be seen.
        local standoff=clamp(cfg(r,'PullBlockedStandoff') or 100,50,250)
        if dist<=standoff and not yes(spawn(s.pullId).LineOfSight()) then
            reject(r,s,'Pull target has blocked line of sight');return
        end
        if t>=(s.nextCrowdCheck or 0) then
            s.nextCrowdCheck=t+1000
            if crowdedTarget(s.pullId) then rejectCrowded(r,s);return end
        end
        -- Target during the approach so the tag can fire the moment the
        -- mob is in range and visible.
        if not taggable and num(TLO.Target.ID())~=s.pullId and t>=(s.nextPullTarget or 0) then
            command(r,'/squelch /target id '..s.pullId);s.nextPullTarget=t+250
        end
        if taggable then
            requestTag(r,s,method,t)
        elseif not s.navOwned or (not yes(TLO.Navigation.Active()) and t-(s.navStarted or 0)>1000) then
            if yes(TLO.Navigation.Active()) and not s.navOwned then status(r,s,'Waiting for navigation to stop');return end
            -- MQ2Nav stops itself at the first point inside tag range with
            -- a clear line to the mob. If the mob still cannot be tagged
            -- there, one more leg closes to half range, and no further. That
            -- leg ignores MQ2Nav's own sight test, which can stop early while
            -- the mob is still hidden; the tag fires on the move once visible.
            local first=math.max(standoff,math.floor(method.range*0.9))
            local second=math.max(standoff,math.floor(method.range/2))
            local stage=not s.navOwned and 1 or (s.navStage==1 and dist>second+10 and 2) or nil
            if not stage then
                r:log(string.format('Monk pull approach ended id=%d distance=%.1f los=%s stage=%s range=%s',s.pullId,dist,
                    read(spawn(s.pullId).LineOfSight()),tostring(s.navStage),tostring(s.navApproachRange)))
                reject(r,s,'Navigation ended without a safe visible tag position');return
            end
            local range=stage==1 and first or second
            s.navStage=stage;s.navApproachRange=range
            if not startNav(r,s,'id '..s.pullId,range,stage==1) then reject(r,s,'No path to pull target') end
        end
        return
    end
    if s.phase=='awaitAggro' then
        observeAction(r,s,t)
        if num(TLO.Me.Casting.ID())>0 and t<s.engageDeadline then return end
        if #hostile>0 then
            returnHome(r,s,'Aggro confirmed',hostile[1]);return
        end
        -- A damaging AA can flip CombatState before the mob is actually
        -- on our hate list. Keep waiting for concrete evidence.
        if t>=s.engageDeadline or not eligible(r,s,s.pullId) then
            reject(r,s,'Pull not confirmed before timeout');return
        end
        local ready,reason=groupReady(r)
        -- After a confirmed tag the mob is coming; keep tracking it.
        if not ready then returnHome(r,s,reason,s.action and s.action.confirmed and s.pullId or nil);return end
        if assist then returnHome(r,s,'Group already fighting');return end
        if t<(s.nextAction or 0) or (s.action and s.action.aggroGrace and t<s.action.aggroGrace) then return end
        local method=pullMethod(r)
        if not method then return end
        if not canTag(r,s.pullId,method) then
            reject(r,s,'Pull target moved outside safe range or line of sight');return
        end
        -- Retry without closing distance until XTarget confirmation or timeout.
        requestTag(r,s,method,t)
        return
    end
    local busyMovement=yes(TLO.Navigation.Active()) or yes(TLO.MoveTo.Moving()) or yes(TLO.Stick.Active()) or yes(TLO.Me.Combat()) or yes(TLO.Me.Moving())
    if engaged or assist then s.nextPull=t+1500 end
    if s.combatId then
        status(r,s,'Fighting extended target')
        engageCombat(r,s,hostile,assist)
        return
    end
    if (engaged or assist) and engageCombat(r,s,hostile,assist) then
        status(r,s,'Fighting extended target')
        return
    end
    if campDistance(s)>cfg(r,'AutoCampRadius') then
        if busyMovement then
            status(r,s,'Waiting for movement or attack to finish');return
        end
        returnHome(r,s,'Outside camp radius');return
    end
    if engaged or assist then
        status(r,s,'Fighting extended target')
        abilityTick(r,s,'recovery',hostile)
        return
    end
    if not busyMovement and num(TLO.Me.Casting.ID())==0 then
        if not s.abilityPending and (s.abilityLevel~=num(TLO.Me.Level()) or t>=(s.nextAbilityScan or 0)) then
            discoverAbilities(r,s)
        end
        if s.abilityPending or abilityTick(r,s,'idle',hostile) then return end
    end
    -- Rest only when safely in camp and no cast, movement or encounter
    -- needs attention. Sitting permits fast out-of-combat regeneration.
    if not busyMovement and num(TLO.Me.Casting.ID())==0 and not s.abilityPending then
        local endu=num(TLO.Me.PctEndurance())
        local health=(Health.percent() or 0)
        local endGoal,hpGoal=cfg(r,'PullMinEndurance'),cfg(r,'PullMinHP')
        if endu<endGoal or (health>0 and health<hpGoal) then
            local message=endu<endGoal and string.format('Recovering endurance (%d%% / %d%%)',endu,endGoal)
                or string.format('Recovering health (%d%% / %d%%)',health,hpGoal)
            status(r,s,message)
            if read(TLO.Me.CombatState())~='DEBUFFED' and yes(TLO.Me.Standing()) and t>=(s.nextRestCommand or 0) then
                command(r,'/sit');s.restOwned=true;s.nextRestCommand=t+500
            end
            return
        elseif cfg(r,'AutoPull')==1 and sitting() then
            if t>=(s.nextRestCommand or 0) then
                command(r,'/stand');s.nextRestCommand=t+500
                status(r,s,'Recovered; standing to pull')
            end
            return
        end
    end
    if cfg(r,'AutoPull')~=1 then status(r,s,'Camp active; auto pull off');return end
    if r.campfireHold then status(r,s,'Waiting for fellowship campfire creation');return end
    if not yes(TLO.Navigation.MeshLoaded()) then status(r,s,'Waiting for MQ2Nav zone mesh');return end
    if busyMovement then status(r,s,'Waiting for manual movement or attack to finish');return end
    if t<(s.abortPullUntil or 0) then status(r,s,'Waiting for accidental pull pack to reset');return end
    if t<s.nextPull then return end
    if num(TLO.Me.Casting.ID())>0 then return end
    local ready,reason=groupReady(r)
    if not ready then status(r,s,reason);s.nextPull=t+1000;return end
    local method=pullMethod(r)
    if not method then status(r,s,'Waiting for Distant Strike');s.nextPull=t+1000;return end
    local id,path=selectTarget(r,s,method)
    if not id then status(r,s,s.scanSummary or 'No eligible reachable NPC in pull radius');s.nextPull=t+1000;return end
    local selo=math.max(num(TLO.Me.BuffDuration('=Selo\'s Accelerando').Raw()),
        num(TLO.Me.BuffDuration('=Selo\'s Accelerato').Raw()),num(TLO.Me.BuffDuration('=Selo\'s Sonata').Raw()))
    if selo<30000 then
        for i=1,math.min(5,num(TLO.Group.Members())) do
            local e=TLO.Group.Member(i)
            if read(e.Class.ShortName())=='BRD' and num(e.ID())>0 and
                not yes(e.Offline()) and not yes(e.OtherZone()) then
                if t>=(s.nextSeloRequest or 0) then
                    require('automacros.transport').send(r,read(e.Name()),{kind='control',op='pullselo'})
                    s.nextSeloRequest=t+5000
                end
                status(r,s,'Waiting for bard Selo refresh before pulling');return
            end
        end
    end
    s.phase='outbound';s.deadline=t+45000;s.tripDeadline=t+120000
    s.action=nil;s.engageDeadline=nil;s.waitMobId=nil
    setPullTarget(r,s,id,path)
end

function M.main(r)
    suspendMelee(r,state(r))
    command(r,'/doevents flush')
    r:call('autoversioncheck','9')
    r:call('varsetup');r:call('classvarsetup');r:call('aliassetup');r:call('classaliassetup');r:call('setupspells')
    while r.running do
        r:pump()
        if cfg(r,'changetoini')==1 then r:call('inichanges') end
        r:call('classmainloop')
        if yes(TLO.Me.Hovering()) then r:call('deathsub') end
        r:pace()
    end
end
return M
