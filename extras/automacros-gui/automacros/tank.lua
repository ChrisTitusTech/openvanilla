-- Cleric tank policy. No character names are hardcoded.
local mq=require('mq')
local tlo=require('automacros.tlo')
local TLO=tlo.TLO
local read,num=tlo.str,tlo.number
local Obs=require('automacros.observer')
local Cast=require('automacros.cast')
local Buffs=require('automacros.buffs')
local M={}
local tankClass={WAR=true,PAL=true,SHD=true}
local function member(r,base)
    local id=num(base.ID())
    if id<=0 or num(base.PctHPs())<=0 or read(base.Hovering())=='TRUE' or
       read(base.Type())=='Corpse' then return nil end
    local name=read(base.Name())
    if name=='NULL' or name=='' then return nil end
    return {id=id,name=name,class=read(base.Class.ShortName()),level=num(base.Level())}
end
local function choose(r)
    local mt=member(r,TLO.Group.MainTank)
    if mt then return mt,'group-main-tank' end
    local assist=member(r,TLO.Group.MainAssist)
    -- A deliberate manual selection is a fallback only, never overrides the group role.
    if r.manualTank then
        local chosen=member(r,TLO.Group.Member(r.manualTank))
        if chosen then return chosen,'manual-fallback' end
    end
    if assist and tankClass[assist.class] then return assist,'tank-main-assist' end
    local best
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local m=member(r,TLO.Group.Member(i))
        if m and tankClass[m.class] and
           (not best or m.level>best.level or (m.level==best.level and m.class=='WAR' and best.class~='WAR')) then
            best=m
        end
    end
    if best then return best,'highest-level-tank-class' end
    if assist then return assist,'group-main-assist' end
    return {name=read(TLO.Me.Name()),id=num(TLO.Me.ID()),class=read(TLO.Me.Class.ShortName()),level=num(TLO.Me.Level())},'self-fallback'
end
local function assign(r,s,m,reason)
    local old=tonumber(r:get(s,'tankid')) or 0
    local name=r:get(s,'tankname')
    if old~=m.id or name~=m.name or r.tankReason~=reason then
        r:set(s,'tankname',m.name)
        r:set(s,'tankid',m.id)
        if old~=m.id then
            -- Cooldowns belong to the previous target, not a newly assigned tank.
            if r:entry(s,'PromisedTimer') then r:set(s,'PromisedTimer',0) end
            r.tankMinimum=nil
            r.tankHealHold=nil
        end
        r.tankReason=reason
        local msg='Tank selected='..m.name..' id='..m.id..' class='..m.class..' level='..m.level..' reason='..reason
        r:log(msg);print('[AutoLua] '..msg)
    end
end
local function observeTank(r,s)
    local id=tonumber(r:get(s,'tankid')) or 0
    if id>0 and id~=num(TLO.Me.ID()) then
        Obs.ensure(r,'tankHP',r:get(s,'tankname'),Obs.hpQuery,id)
    else Obs.drop(r,'tankHP') end
end
local function tankHP(r,id)
    local localHp=num(TLO.Spawn('id '..id).PctHPs())
    if localHp<=0 then return localHp,'local',localHp,nil end
    local payload,age=Obs.read(r,'tankHP')
    local direct=payload and payload[1]=='autolua-hp' and tonumber(payload[3]) or nil
    if direct and direct>0 and direct<=100 then
        if direct<localHp then return direct,'Actors',localHp,direct,age end
        return localHp,'local',localHp,direct,age
    end
    return localHp,'local',localHp,nil
end
function M.initialize(r,s)
    r:define(s,'tankname','string','outer','NULL')
    r:define(s,'tankid','int','outer','0')
    local m,reason=choose(r);assign(r,s,m,reason)
    r.tankScanAt=mq.gettime()+1000
    r.tankMonitor=M.monitorWait
    observeTank(r,s)
end
function M.update(r,s)
    local now=mq.gettime()
    if r:get(s,'newtank')==1 then
        r:set(s,'newtank',0)
        local name=read(TLO.Target.Name())
        local m=member(r,TLO.Group.Member(name))
        if m and m.id==num(TLO.Target.ID()) then
            r.manualTank=m.name
            print('[AutoLua] Manual fallback tank='..m.name..'; assigned Main Tank still takes precedence')
        else
            print('[AutoLua] Select a living group member for the manual tank fallback')
        end
        r.tankScanAt=0
    end
    if now >= (r.tankScanAt or 0) then
        local m,reason=choose(r);assign(r,s,m,reason)
        r.tankScanAt=now+1000
        observeTank(r,s)
    end
end
-- While a cast is in progress, sample tank HP and optionally preempt a long
-- non-tank cast only if the tank is much worse off and an urgent heal is ready.
local function hardEncounter(r)
    if num(TLO.Me.XTarget())>=3 or read(TLO.Me.XTarget(1).Named())=='TRUE' then return true end
    for i=2,math.min(40,num(TLO.Me.XTargetSlots())) do
        local e=TLO.Me.XTarget(i)
        if num(e.ID())>0 and read(e.Type())=='NPC' and read(e.Named())=='TRUE' then return true end
    end
    return false
end
function M.hardEncounter(r) return hardEncounter(r) end
-- Multiple named opponents are an emergency even before the tank drops.
-- The bard separately identifies explicit mez immunity on these spawns.
function M.namedCount()
    local seen,count={},0
    local party={[num(TLO.Me.ID())]=true}
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local member=TLO.Group.Member(i)
        local id=num(member.ID())
        if id>0 and read(member.Offline())~='TRUE' and read(member.OtherZone())~='TRUE' then party[id]=true end
    end
    party[0]=nil
    for i=1,math.min(40,math.max(1,num(TLO.Me.XTargetSlots()),num(TLO.Me.XTarget()))) do
        local slot=TLO.Me.XTarget(i)
        local id=num(slot.ID())
        if id>0 and not seen[id] then
            local mob=TLO.Spawn('id '..id)
            local engaged=read(slot.TargetType())=='Auto Hater' or
                (read(mob.Aggressive())=='TRUE' and party[num(mob.TargetOfTarget.ID())])
            if engaged and read(mob.Type())=='NPC' and read(mob.Dead())~='TRUE' and
                (read(mob.Named())=='TRUE' or read(slot.Named())=='TRUE') then
                seen[id]=true;count=count+1
            end
        end
    end
    return count
end
-- Independent of tankHealHold: an expired cooldown wait is never permission
-- to cast upkeep while a critical tank/group is still waiting for healing.
function M.healingLock(r)
    local combat=num(TLO.Me.XTarget())>0 or num(TLO.Me.XTarget(1).ID())>0 or read(TLO.Me.CombatState())=='COMBAT'
    local reason
    if combat then
        local id=tonumber(r:get({},'tankid')) or 0
        local hp=id>0 and tankHP(r,id) or 0
        local threshold=r:get({},'healpoint') or 80
        if hardEncounter(r) then threshold=math.max(threshold,95) end
        local critical=math.min(threshold,math.max(70,(r:get({},'bighealpoint') or 60)+10))
        if M.namedCount()>=2 then reason='multiple-named'
        elseif hp>0 and hp<=critical then reason='critical-tank'
        elseif r.clericHealingLocked and hp>0 and hp<=threshold then reason='recovering-tank' end
        local groupThreshold=r:get({},'grouphealpoint') or 75
        local function group(h)
            if h>0 and h<=45 then reason=reason or 'critical-group'
            elseif r.clericHealingLocked and h>0 and h<=groupThreshold then reason=reason or 'recovering-group' end
        end
        group(num(TLO.Me.PctHPs()))
        for i=1,math.min(5,num(TLO.Group.Members())) do
            local member=TLO.Group.Member(i)
            if num(member.ID())~=id and read(member.Offline())~='TRUE' and read(member.OtherZone())~='TRUE' then
                group(num(member.PctHPs()))
            end
        end
    end
    r.clericHealingLocked=reason~=nil
    r.clericHealingReason=reason
    if reason then r:logAction('healing-lock','Cleric healing-only lock reason='..reason) end
    return reason~=nil,reason
end
-- Only direct or group healing may fill a locked pass. No ward/HoT,
-- promised heal, damage spell, resurrection, or mana/Yaulp upkeep here.
function M.lockedHeal(r)
    if Cast.busy() then return true end
    local tank=tonumber(r:get({},'tankid')) or 0
    local tankThreshold=math.max(r:get({},'healpoint') or 80,hardEncounter(r) and 95 or 0)
    local target,hp,injured
    injured=0
    local seen={}
    local function add(id,h,distance)
        if id<=0 or seen[id] or not distance or distance>(r:get({},'healspellrange') or 200) then return end
        seen[id]=true
        if h>0 and h<=(r:get({},'grouphealpoint') or 75) then injured=injured+1 end
        local threshold=id==tank and tankThreshold or (r:get({},'grouphealpoint') or 75)
        if h>0 and h<=threshold and (not hp or h<hp) then target,hp=id,h end
    end
    add(num(TLO.Me.ID()),num(TLO.Me.PctHPs()),0)
    if tank>0 then add(tank,tankHP(r,tank),tonumber(TLO.Spawn('id '..tank).Distance())) end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local member=TLO.Group.Member(i)
        if read(member.Offline())~='TRUE' and read(member.OtherZone())~='TRUE' and read(member.Hovering())~='TRUE' then
            add(num(member.ID()),num(member.PctHPs()),tonumber(member.Distance()))
        end
    end
    if not target then return false end
    local order={'patchheal2','patchheal','remedyheal1','remedyheal2'}
    if r:get({},'NoCures')~=1 then order[#order+1]='bigheal1';order[#order+1]='bigheal2' end
    if injured>=2 then table.insert(order,1,'groupfastheal') end
    local attempted={}
    for _,key in ipairs(order) do
        local spell=r:get({},key)
        if spell and spell~='NULL' and spell~='Complete Heal' and not attempted[spell] and
            num(TLO.Me.Gem(spell)())>0 and read(TLO.Me.SpellReady(spell)())=='TRUE' and
            num(TLO.Me.CurrentMana())>=num(TLO.Spell(spell).Mana()) then
            attempted[spell]=true
            local id=key=='groupfastheal' and num(TLO.Me.ID()) or target
            r:log('Healing-only direct request spell='..spell..' target='..id..' hp='..hp)
            local result=r:call('spellqueue',spell,id)
            if result~='CAST_NOTREADY' then return true end
        end
    end
    r:logAction('healing-lock-wait','Healing-only waiting for direct heal recovery; optional actions suppressed')
    return false
end
-- Combat resurrection of a tank with zero endurance into the same pack
-- caused a second death. Recover corpses only after the encounter clears.
function M.safeRez(r)
    if num(TLO.Me.XTarget())>0 or num(TLO.Me.XTarget(1).ID())>0 or read(TLO.Me.CombatState())=='COMBAT' then return false end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        if read(TLO.Group.Member(i).Aggressive())=='TRUE' then return false end
    end
    return true
end
-- A controlled, ordinary encounter can offer a non-tank resurrection
-- before the five-minute bind timer expires. Fail closed on unknown hate,
-- named mobs, a large pack, an injured tank or any injured living ally.
function M.safeCombatRez(r,allowCasting)
    local count=num(TLO.Me.XTarget())
    local tank=tonumber(r:get({},'tankid')) or 0
    if count<1 or count>2 or hardEncounter(r) or tank<=0 or tank==num(TLO.Me.ID()) or
       num(TLO.Spawn('id '..tank).PctHPs())<95 or read(TLO.Spawn('id '..tank).Type())~='PC' or
       num(TLO.Me.PctHPs())<95 or num(TLO.Me.PctMana())<35 or (not allowCasting and num(TLO.Me.Casting.ID())>0) or
       read(TLO.Me.Moving())=='TRUE' or read(TLO.Me.Invis())=='TRUE' or read(TLO.Me.Hovering())=='TRUE' then return false end
    local seen=0
    for i=1,math.min(40,math.max(count,num(TLO.Me.XTargetSlots()))) do
        local e=TLO.Me.XTarget(i)
        local id=num(e.ID())
        if id>0 then
            local mob=TLO.Spawn('id '..id)
            local hate=tonumber(e.PctAggro())
            if read(mob.Type())~='NPC' or read(mob.Named())=='TRUE' or
               num(mob.TargetOfTarget.ID())~=tank or not hate or hate<0 or hate>50 then return false end
            seen=seen+1
        end
    end
    if seen~=count then return false end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local hp=num(TLO.Group.Member(i).PctHPs())
        if hp>0 and hp<90 then return false end
    end
    return true
end

local function combatRezRecipient(r,corpse)
    local name=read(corpse.CleanName())
    if not name or name=='NULL' then return false end
    name=name:lower():gsub("'s corpse.*$",'')
    local tankName=tostring(r:get({},'tankname') or ''):lower()
    local assigned=tostring(read(TLO.Group.MainTank.Name()) or ''):lower()
    if name==tankName or name==assigned then return false end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local m=TLO.Group.Member(i)
        local memberName=read(m.Name())
        local class=read(m.Class.ShortName())
        if memberName and memberName:lower()==name and class and class~='NULL' and
           not tankClass[class] and (read(m.Hovering())=='TRUE' or
             read(m.Type())=='Corpse' or tonumber(m.PctHPs())==0) then return true end
    end
    return false
end

-- Prefer the learned resurrection AA's real range, without dragging a
-- corpse through mobs. Alert only after activation is confirmed.
function M.tryRezAA(r,combat)
    local t=mq.gettime()
    local aa=TLO.Me.AltAbility('Blessing of Resurrection')
    local function ready() return TLO.Me.AltAbilityReady('Blessing of Resurrection')() end
    if r.rezPending then
        local pending=r.rezPending
        local casting=num(TLO.Me.Casting.ID())
        if pending.combat and pending.spellId>0 and casting==pending.spellId and not M.safeCombatRez(r,true) then
            r:command({},'/stopcast')
            r:log('Combat resurrection interrupted: tank/group no longer safe')
            r.rezPending=nil;r.rezNextAttempt=t+3000
        elseif read(ready())=='FALSE' and casting==0 then
            r:command({},'/alert add 3 id '..pending.id)
            r:set({},'reztimer','30s')
            r:log('Resurrection AA confirmed corpse='..pending.id)
            r.rezPending=nil
        elseif t>=pending.deadline then
            r:log('Resurrection AA unconfirmed corpse='..pending.id)
            r.rezPending=nil;r.rezNextAttempt=t+3000
        end
        return true
    end
    if t<(r.rezNextAttempt or 0) then return true end
    if num(aa.ID())<=0 or read(ready())~='TRUE' or num(TLO.Me.Casting.ID())>0 or
       Cast.busy() or (combat and not M.safeCombatRez(r)) then return false end
    local range=num(aa.Spell.MyRange())
    if range<=0 then range=num(aa.Spell.Range()) end
    if range<=0 then return false end
    range=math.floor(range)
    local id=num(TLO.Spawn('pccorpse noalert 3 group radius '..range..' zradius 50').ID())
    if id<=0 then return false end
    local corpse=TLO.Spawn('id '..id)
    if read(corpse.LineOfSight())~='TRUE' or num(corpse.Distance3D())>range or
       (combat and not combatRezRecipient(r,corpse)) then return false end
    if num(TLO.Target.ID())~=id then
        r:command({},'/squelch /target id '..id)
        r:wait(500,function() return num(TLO.Target.ID())==id end)
    end
    if num(TLO.Target.ID())~=id or (combat and not M.safeCombatRez(r)) or (not combat and not M.safeRez(r)) or
       read(ready())~='TRUE' or num(TLO.Me.Casting.ID())>0 then
        r.rezNextAttempt=t+2000;return true
    end
    r:log('Resurrection AA request corpse='..id..' combat_window='..tostring(combat)..' range='..range)
    r.rezPending={id=id,deadline=t+8000,combat=combat,spellId=num(aa.Spell.ID())}
    r:call('aanow',tostring(num(aa.ID())),id)
    return true
end

local function arbitrationSafe(r,id,hp)
    local healthy,critical,seen=0,false,{}
    local function sample(mid,mhp)
        if mid~=id and mid>0 and mhp>0 and not seen[mid] then
            seen[mid]=true
            if mhp>=hp+25 then healthy=healthy+1 end
            if mhp<=35 then critical=true end
        end
    end
    sample(num(TLO.Me.ID()),num(TLO.Me.PctHPs()))
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local e=TLO.Group.Member(i);sample(num(e.ID()),num(e.PctHPs()))
    end
    return healthy>=2 and not critical
end
function M.monitorWait(r,canPreempt)
    local now=mq.gettime()
    if now<(r.tankWaitNext or 0) then return false end
    r.tankWaitNext=now+200
    local id=tonumber(r:get({},'tankid')) or 0
    if id<=0 or num(TLO.Me.XTarget(1).ID())<=0 then return false end
    local hp,source,localHp,peerHp,age=tankHP(r,id)
    if hp<=0 then return false end
    if not r.tankMinimum or hp<r.tankMinimum then
        r.tankMinimum=hp
        r:trace('Tank sample tank='..tostring(r:get({},'tankname'))..' hp='..hp..' source='..source..' local_hp='..localHp..' peer_hp='..tostring(peerHp)..' during_cast=true new_minimum=true')
    end
    -- A stale-low remote sample can drive conservative healing, but never
    -- preempts a cast unless the direct heartbeat is especially fresh.
    if source=='Actors' and (age or 9999)>1500 and localHp>40 then return false end
    local cast=r.activeCast
    local hard=hardEncounter(r)
    local protection=cast and (cast.protection or cast.spell==r:get({},'DivineBuff'))
    local limit=protection and math.max(r:get({},'healpoint') or 80,hard and 95 or 0) or (hard and 65 or 40)
    if not canPreempt or not cast or hp>limit or Cast.remaining()<=1000 or cast.targetId<=0 then return false end
    local retry=r.tankAANext or {}
    local emergency=(hard or (r:get({},'ClickHealTimer') or 0)==0) and
        ((now>=(retry['Burst of Life'] or 0) and read(TLO.Me.AltAbilityReady('Burst of Life')())=='TRUE') or
         (hard and now>=(retry['Divine Arbitration'] or 0) and read(TLO.Me.AltAbilityReady('Divine Arbitration')())=='TRUE' and arbitrationSafe(r,id,hp)))
    -- A nearly finished or quick tank heal is never interrupted. Only an
    -- extended tank cast at near-death HP may give way to a ready instant AA.
    if cast.targetId==id and not protection and not (hp<=(hard and 55 or 25) and Cast.remaining()>(hard and 1000 or 1500) and emergency) then return false end
    -- Group heals can aid the tank; do not interrupt them.
    if cast.spell==r:get({},'groupheal') or cast.spell==r:get({},'groupfastheal') then return false end
    local target=TLO.Spawn('id '..cast.targetId)
    if cast.targetId~=id and read(target.Type())~='NPC' and num(target.PctHPs())<hp+15 then return false end
    if not emergency then
        for _,key in ipairs({'patchheal2','patchheal','remedyheal1','remedyheal2'}) do
            local spell=r:get({},key)
            if spell and spell~='NULL' and spell~='Complete Heal' and num(TLO.Me.Gem(spell)())>0 and
               read(TLO.Me.GemTimer(spell).Raw())=='0' and num(TLO.Me.CurrentMana())>=num(TLO.Spell(spell).Mana()) then
                emergency=true;break
            end
        end
    end
    if emergency then
        r:log('Cast preempt spell='..cast.spell..' target_id='..cast.targetId..' tank_hp='..hp..' remaining_ms='..Cast.remaining())
        return true
    end
    return false
end
local function castBusy(r)
    return Cast.busy(),'casting'
end
function M.protectionSafe(r)
    local id=tonumber(r:get({},'tankid')) or 0
    if id<=0 then return false end
    if read(TLO.Spawn('id '..id).Hovering())=='TRUE' or read(TLO.Spawn('id '..id).Type())=='Corpse' then return false end
    local threshold=math.max(r:get({},'healpoint') or 80,hardEncounter(r) and 95 or 0)
    if tankHP(r,id)<=threshold then return false end
    local groupThreshold=r:get({},'grouphealpoint') or 75
    local hp=num(TLO.Me.PctHPs())
    if hp>0 and hp<=groupThreshold then return false end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local m=TLO.Group.Member(i)
        local mhp=num(m.PctHPs())
        if num(m.ID())~=id and mhp>0 and mhp<=groupThreshold then return false end
    end
    return true
end
-- A puller can be under attack before the cleric acquires an XTarget.
-- Do not require a damaged XTarget or the legacy 50-unit group-heal gate.
function M.priorityPullerHeal(r,s)
    if num(TLO.Me.Casting.ID())>0 or read(TLO.Me.Moving())=='TRUE' or read(TLO.Me.Invis())=='TRUE' or
       read(TLO.Me.Hovering())=='TRUE' or castBusy(r) then return false end
    local chosen
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local member=TLO.Group.Member(i)
        local id=num(member.ID());local hp=num(member.PctHPs())
        local d=tonumber(member.Distance())
        if read(member.Class.ShortName())=='MNK' and id>0 and hp>0 and hp<=75 and d and
           d<=(r:get(s,'healspellrange') or 200) and read(member.Hovering())~='TRUE' and
           read(member.Type())~='Corpse' and read(TLO.Spawn('id '..id).LineOfSight())=='TRUE' and
           (not chosen or hp<chosen.hp) then chosen={id=id,hp=hp,distance=d} end
    end
    if not chosen then return false end
    -- Do not steal a heal from a more critically injured living ally.
    local selfHp=num(TLO.Me.PctHPs())
    if selfHp>0 and selfHp<chosen.hp then return false end
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local m=TLO.Group.Member(i)
        local hp=num(m.PctHPs())
        local dist=tonumber(m.Distance())
        if num(m.ID())~=chosen.id and hp>0 and hp<chosen.hp and dist and
           dist<=(r:get(s,'healspellrange') or 200) then return false end
    end
    local function range(spell)
        local v=num(spell.MyRange());if v<=0 then v=num(spell.Range()) end
        return v>0 and chosen.distance<=v
    end
    local aa=TLO.Me.AltAbility('Burst of Life')
    local now=mq.gettime()
    if chosen.hp<=65 and now>=(r.pullerHealAANext or 0) and num(aa.ID())>0 and
       read(TLO.Me.AltAbilityReady('Burst of Life')())=='TRUE' and range(aa.Spell) then
        r.pullerHealAANext=now+2000
        r:log('Priority puller AA id='..chosen.id..' hp='..chosen.hp..' Burst of Life')
        r:call('aanow',tostring(num(aa.ID())),chosen.id);return true
    end
    for _,key in ipairs({'remedyheal1','remedyheal2','patchheal','patchheal2'}) do
        local spell=r:get(s,key)
        if spell and spell~='NULL' and spell~='Complete Heal' and num(TLO.Me.Gem(spell)())>0 and
           read(TLO.Me.SpellReady(spell)())=='TRUE' and range(TLO.Spell(spell)) and
           num(TLO.Me.CurrentMana())>=num(TLO.Spell(spell).Mana()) then
            r:log('Priority puller heal id='..chosen.id..' hp='..chosen.hp..' spell='..spell)
            r:call('spellqueue',spell,chosen.id);return true
        end
    end
    return false
end

local function priorityAA(r,s,id,name,hp,threshold,encounterHard)
    local hard=encounterHard or
        (r.tankMinimum or 100)<=55
    local now=mq.gettime()
    r.tankAANext=r.tankAANext or {}
    local function ready(key,aa)
        return now>=(r.tankAANext[key] or 0) and read(TLO.Me.AltAbilityReady(aa)())=='TRUE'
    end
    local function activate(key,aa,target,label)
        if castBusy(r) then return true end
        r.tankAANext[key]=now+3000 -- only pace rejected/unconfirmed activations
        r:log('Priority '..label..' AA tank='..name..' hp='..hp..' ability='..key)
        r:call('aanow',tostring(aa),target)
        return true
    end
    -- On a hard fight, use instant lifesaving AAs while there is still room
    -- to survive another hit, rather than waiting for near-death health.
    if hp<=math.max(encounterHard and 75 or (hard and 55 or 40),r:get(s,'clickhealpoint') or 35) and
       (hard or (r:get(s,'ClickHealTimer') or 0)==0) and ready('Burst of Life','Burst of Life') then
        if castBusy(r) then return true end
        r:set(s,'ClickHealTimer','2s')
        return activate('Burst of Life',7689,id,'emergency')
    end
    if hp>75 and not hard then return false end
    local selfHp=num(TLO.Me.PctHPs())
    local hurt,otherNeedsHeal=0,false
    local function sample(memberId,memberHp)
        if memberId~=id and memberId>0 and memberHp>0 then
            if memberHp<=75 then hurt=hurt+1 end
            if memberHp<=(r:get(s,'grouphealpoint') or 75) then otherNeedsHeal=true end
        end
    end
    sample(num(TLO.Me.ID()),selfHp)
    for i=1,math.min(5,num(TLO.Group.Members())) do
        local m=TLO.Group.Member(i)
        sample(num(m.ID()),num(m.PctHPs()))
    end
    if hp<=(encounterHard and 60 or 35) and arbitrationSafe(r,id,hp) and
       (hard or (r:get(s,'ClickHealTimer') or 0)==0) then
        if ready('Divine Arbitration','Divine Arbitration') then
            if castBusy(r) then return true end
            r:set(s,'ClickHealTimer','2s')
            return activate('Divine Arbitration',169,num(TLO.Me.ID()),'emergency')
        elseif read(TLO.Me.AltAbilityReady('Divine Arbitration')())~='TRUE' and now>=(r.tankEpicNext or 0) then
            -- The epic must get a turn before direct heals consume this pulse.
            -- Prefer the 2.0 shield if both epic versions are carried.
            for _,item in ipairs({'Aegis of Superior Divinity','Harmony of the Soul'}) do
                local e=TLO.FindItem('='..item)
                if num(e.ID())>0 and read(e.Timer())=='0' and
                   read(TLO.Me.ItemReady(item)())=='TRUE' then
                    if castBusy(r) then return true end
                    r.tankEpicNext=now+3000
                    r:set(s,'ClickHealTimer','2s')
                    r:log('Priority emergency item tank='..name..' hp='..hp..' item='..item..
                        ' fallback=Divine Arbitration unavailable')
                    r:call('itemnow',item)
                    local confirmed=num(TLO.FindItem('='..item).Timer())>0 or read(TLO.Me.ItemReady(item)())=='FALSE'
                    r:log('Cleric epic '..(confirmed and 'activation confirmed' or 'activation not confirmed')..' item='..item)
                    if not confirmed then r.tankEpicNext=mq.gettime()+3000 end
                    return true
                end
            end
        end
    end
    if hp<=(hard and 85 or 75) and hurt>=1 and ready('Beacon of Life',137) then
        return activate('Beacon of Life',137,num(TLO.Me.ID()),'group heal')
    end
    -- Protective/regen AAs must get a turn before a hard fight's tank is
    -- critical. Do not spend that time on cooldowns when a direct heal is urgent.
    if hard and hp>threshold and not otherNeedsHeal then
        for _,aa in ipairs({{'Divine Guardian',463},{'Focused Celestial Regeneration',1065}}) do
            if ready(aa[1],aa[2]) then
                local spell=read(TLO.Me.AltAbility(aa[2]).Spell.Name())
                if spell~='NULL' and spell~='' and not castBusy(r) then
                    if num(TLO.Target.ID())~=id then
                        r:command({},'/target id '..id)
                        r:wait(1000,function() return num(TLO.Target.ID())==id end)
                    end
                    -- Unknown target buffs defer protection; heals never depend on this cache.
                    if M.protectionSafe(r) and Buffs.needed(spell,id) then
                        if read(TLO.Me.Standing())~='TRUE' then r:command({},'/stand');return true end
                        if read(TLO.Window('SpellBookWnd').Open())=='TRUE' then r:command({},'/book');return true end
                        r.tankAANext[aa[1]]=mq.gettime()+30000
                        r:log('Priority preventive AA tank='..name..' hp='..hp..' ability='..aa[1])
                        r.activeCast={spell=spell,targetId=id,protection=true}
                        local result=Cast.aa(r,aa[2])
                        r.activeCast=nil
                        local confirmed=result=='CAST_SUCCESS' and read(TLO.Me.AltAbilityReady(aa[2])())=='FALSE'
                        r.tankAANext[aa[1]]=mq.gettime()+(confirmed and 3000 or 30000)
                        r:log('Preventive AA result='..result..' ability='..aa[1]..' confirmed='..tostring(confirmed)..
                            ' retry_ms='..math.max(0,r.tankAANext[aa[1]]-mq.gettime()))
                        return true
                    end
                end
            end
        end
    end
    return false
end
function M.priorityHeal(r,s)
    local id=tonumber(r:get(s,'tankid')) or 0
    local name=r:get(s,'tankname')
    local combat=num(TLO.Me.XTarget(1).ID())>0
    if not combat then
        r.tankHealHold=nil
        if r.tankMinimum then
            r:log('Tank combat end tank='..tostring(name)..' minimum_sampled_hp='..r.tankMinimum)
            r.tankMinimum=nil
        end
        return false
    end
    if id<=0 then return false end
    local base=TLO.Spawn('id '..id)
    local hp,source,localHp,peerHp,age=tankHP(r,id)
    if hp<=0 then return false end
    local low=not r.tankMinimum or hp<r.tankMinimum
    if low then r.tankMinimum=hp end
    local sample='Tank sample tank='..tostring(name)..' hp='..hp..' heal_threshold='..tostring(r:get(s,'healpoint'))..' mana='..read(TLO.Me.PctMana())..' source='..source..' local_hp='..localHp..' peer_hp='..tostring(peerHp)..' peer_age_ms='..tostring(age)
    if low then r:trace(sample..' new_minimum=true')
    else r:traceAction('tank-sample',sample) end
    local threshold=r:get(s,'healpoint') or 80
    local encounterHard=hardEncounter(r)
    if encounterHard then threshold=math.max(threshold,95) end
    local critical=math.min(threshold,math.max(70,(r:get(s,'bighealpoint') or 60)+10))
    if hp>critical then r.tankHealHold=nil end
    if num(TLO.Me.Casting.ID())>0 or read(base.Hovering())=='TRUE' or
       read(base.Type())=='Corpse' or num(base.Distance())>(r:get(s,'healspellrange') or 200) then return false end
    if priorityAA(r,s,id,name,hp,threshold,encounterHard) then return true end
    if hp>threshold then return false end
    if Cast.busy() then return true end -- includes a lingering casting window
    -- Prevent moderate tank damage from starving a critically injured group member.
    if hp>critical then
        local selfHp=num(TLO.Me.PctHPs())
        if selfHp>0 and selfHp<=critical then return false end
        for i=1,math.min(5,num(TLO.Group.Members())) do
            local member=TLO.Group.Member(i)
            local memberHp=num(member.PctHPs())
            if num(member.ID())~=id and memberHp>0 and memberHp<=critical then return false end
        end
    end
    local order={}
    if hp<=math.max(40,r:get(s,'patchheal2point') or 34) then order[#order+1]='patchheal2' end
    if hp<=(r:get(s,'patchhealpoint') or 44) then order[#order+1]='patchheal' end
    order[#order+1]='remedyheal1'; order[#order+1]='remedyheal2'
    -- The pack was dealing a full heal's worth of damage in one round.
    -- Use a ready patch heal instead of falling into a slow ward or nuke.
    if encounterHard and hp<=critical then
        order[#order+1]='patchheal2';order[#order+1]='patchheal'
    end
    -- If both quick remedies are recovering, use an available big direct heal
    -- before the old reactive Ward or intervention/nuke path at critical HP.
    if hp<=critical and r:get(s,'NoCures')~=1 then
        order[#order+1]='bigheal1';order[#order+1]='bigheal2'
    end
    local attempted={}
    for _,key in ipairs(order) do
        local spell=r:get(s,key)
        if spell and spell~='NULL' and spell~='Complete Heal' and not attempted[spell] and
           num(TLO.Me.Gem(spell)())>0 and read(TLO.Me.SpellReady(spell)())=='TRUE' and
           num(TLO.Me.CurrentMana())>=num(TLO.Spell(spell).Mana()) then
            attempted[spell]=true
            local busy,castStatus=castBusy(r)
            -- An AA may still be casting even when the spell gem is ready.
            -- Do not fall through to optional actions while a priority heal is pending.
            if busy then
                r:logAction('priority-cast-busy','Priority tank heal waiting for current cast')
                return true
            end
            r:log('Priority tank heal tank='..name..' hp='..hp..' spell='..spell)
            local result=r:call('spellqueue',spell,id)
            if result=='CAST_SUCCESS' then r.tankHealHold=nil;return true end
            if result=='CAST_DISTRACTED' then return true end
            r:logAction('priority-heal-result:'..spell,'Priority heal not activated spell='..spell..' result='..tostring(result))
            -- A gem can become unready between selection and activation.
            -- Try another ready direct heal rather than discarding the pass.
            if result~='CAST_NOTREADY' then break end
        end
    end
    if hp<=40 then
        local readiness={}
        for _,key in ipairs({'patchheal2','patchheal','remedyheal1','remedyheal2','bigheal1','bigheal2'}) do
            local spell=r:get(s,key)
            if spell and spell~='NULL' then
                readiness[#readiness+1]=spell..':'..read(TLO.Me.SpellReady(spell)())..
                    '/'..read(TLO.Me.GemTimer(spell).Raw())
            end
        end
        r:logAction('critical-no-heal','Emergency tank no ready direct heal hp='..hp..
            ' burst='..read(TLO.Me.AltAbilityReady('Burst of Life')())..' choices='..table.concat(readiness,';'))
    end
    -- Ordinary fights can also become lethal between fast-heal cooldowns.
    -- Hold optional casts briefly, but never wait indefinitely on a stuck gem.
    local recovering=false
    if hp<=critical then
        for _,key in ipairs({'patchheal2','patchheal','remedyheal1','remedyheal2'}) do
            local spell=r:get(s,key)
            local timer=spell and tonumber(TLO.Me.GemTimer(spell).Raw())
            if spell and spell~='NULL' and num(TLO.Me.Gem(spell)())>0 and timer and timer>0 and timer<=1800 and
                num(TLO.Me.CurrentMana())>=num(TLO.Spell(spell).Mana()) then
                recovering=true
                local now=mq.gettime()
                if not r.tankHealHold or r.tankHealHold.id~=id then r.tankHealHold={id=id,deadline=now+1800} end
                if now<r.tankHealHold.deadline then
                    r:logAction('priority-heal-recovery','Holding optional casts for imminent direct heal tank='..name..' hp='..hp..' spell='..spell..' timer_ms='..timer)
                    return true
                end
            end
        end
    end
    -- Zero timers with SpellReady false are not evidence of imminent recovery.
    if not recovering then r.tankHealHold=nil end
    -- Retain an expired positive-timer hold until recovery/combat resets it;
    -- otherwise each pulse could open another 1.8-second wait forever.
    -- Original group and emergency-AA routine handles unavailable direct heals.
    return false
end
return M
